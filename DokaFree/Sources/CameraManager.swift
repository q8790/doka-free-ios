import AVFoundation
import CoreImage
import MetalKit
import Photos
import SwiftUI
import UIKit

struct CapturedPhoto: Identifiable {
    let id: String
    let createdAt: Date
    let originalImage: UIImage
    var finalImage: UIImage
    var filterId: String
    let photographerId: String
    let sceneLabel: String
    let score: Int
}

final class CameraManager: NSObject, ObservableObject {
    // Published UI State
    @Published var isAuthorized = false
    @Published var permissionDenied = false
    @Published var selectedFilterId: String = "doka_portrait"
    @Published var selectedPhotographerId: String = "romy"
    @Published var compositionMode: CompositionMode = .auto
    @Published var aspectRatio: AspectRatioMode = .threeFour
    @Published var zoomDisplayFactor: Double = 1.0
    @Published var exposureEV: Double = 0.0
    @Published var showAR: Bool = true
    @Published var showGrid: Bool = true
    @Published var autoRetouch: Bool = true
    @Published var autoZoomEnabled: Bool = true
    @Published var enableWatermark: Bool = false
    @Published var enableHaptics: Bool = true
    @Published var flashMode: AVCaptureDevice.FlashMode = .off
    @Published var composition: CompositionState = .initial
    @Published var manualSubjectBox: SubjectBox? = nil
    @Published var alignmentActive: Bool = false      // 「开始构图」后进入青色框进框引导
    @Published var dismissedDistanceCard: Bool = false // 「无法后退，就这样构图」后隐藏距离卡
    @Published var filterRecommendations: [FilterRecommendation] = []
    @Published var showRecommendations: Bool = false
    @Published var lastCapturedPhotoId: String?
    @Published var shutterFlash: Bool = false
    @Published var toastMessage: String?
    @Published var album: [CapturedPhoto] = []

    // Core engines
    let pipeline = FilmPipeline()
    private let analyzer = VisionAnalyzer()
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.dokafree.camera.session")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()

    private var activeDevice: AVCaptureDevice?
    private var currentPosition: AVCaptureDevice.Position = .back
    private var wideReferenceZoom: CGFloat = 1.0
    private var wasLocked = false
    private let lockHaptic = UIImpactFeedbackGenerator(style: .light)
    private let shutterHaptic = UIImpactFeedbackGenerator(style: .medium)

    // 手动主体待选择点（video 回调线程读取，主线程写入）
    private let pickLock = NSLock()
    private var _pendingPickPoint: NormalizedPoint?
    private var pendingPickPoint: NormalizedPoint? {
        get { pickLock.lock(); defer { pickLock.unlock() }; return _pendingPickPoint }
        set { pickLock.lock(); _pendingPickPoint = newValue; pickLock.unlock() }
    }
    private var lastManualZoomAt: CFAbsoluteTime = 0
    private var lastAutoZoomAt: CFAbsoluteTime = 0
    private var currentZoomDisplay: Double = 1.0

    // Latest GPU image consumed by MetalPreviewView
    private let frameLock = NSLock()
    private var _latestCIImage: CIImage?
    var latestCIImage: CIImage? {
        frameLock.lock()
        defer { frameLock.unlock() }
        return _latestCIImage
    }

    override init() {
        super.init()
        loadPrefs()
        lockHaptic.prepare()
        shutterHaptic.prepare()
    }

    private func loadPrefs() {
        let d = UserDefaults.standard
        if d.object(forKey: "doka_auto_retouch") != nil { autoRetouch = d.bool(forKey: "doka_auto_retouch") }
        if d.object(forKey: "doka_watermark") != nil { enableWatermark = d.bool(forKey: "doka_watermark") }
        if d.object(forKey: "doka_grid") != nil { showGrid = d.bool(forKey: "doka_grid") }
        if d.object(forKey: "doka_haptics") != nil { enableHaptics = d.bool(forKey: "doka_haptics") }
        if d.object(forKey: "doka_auto_zoom") != nil { autoZoomEnabled = d.bool(forKey: "doka_auto_zoom") }
        if let raw = d.string(forKey: "doka_composition_mode"),
           let mode = CompositionMode(rawValue: raw) {
            compositionMode = mode
        }
    }

    func savePrefs() {
        let d = UserDefaults.standard
        d.set(autoRetouch, forKey: "doka_auto_retouch")
        d.set(enableWatermark, forKey: "doka_watermark")
        d.set(showGrid, forKey: "doka_grid")
        d.set(enableHaptics, forKey: "doka_haptics")
        d.set(autoZoomEnabled, forKey: "doka_auto_zoom")
        d.set(compositionMode.rawValue, forKey: "doka_composition_mode")
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isAuthorized = true
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isAuthorized = granted
                    self?.permissionDenied = !granted
                    if granted { self?.configureAndRun() }
                }
            }
        default:
            permissionDenied = true
        }
    }

    func stop() {
        analyzer.stopMotionUpdates()
        sessionQueue.async { [weak self] in
            if self?.session.isRunning == true {
                self?.session.stopRunning()
            }
        }
    }

    private func configureAndRun() {
        analyzer.startMotionUpdates()
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.inputs.isEmpty {
                self.configureSession(position: self.currentPosition)
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    private func bestDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        if position == .back {
            let types: [AVCaptureDevice.DeviceType] = [
                .builtInTripleCamera,
                .builtInDualWideCamera,
                .builtInDualCamera,
                .builtInWideAngleCamera
            ]
            let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .back)
            return discovery.devices.first
        } else {
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        }
    }

    private func configureSession(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        session.sessionPreset = .photo

        for input in session.inputs { session.removeInput(input) }

        guard let device = bestDevice(for: position),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }
        session.addInput(input)
        activeDevice = device

        // Virtual multi-camera devices start at ultra-wide (0.5x = factor 1.0, so 1x wide = factor 2.0)
        if let switchOver = device.virtualDeviceSwitchOverVideoZoomFactors.first,
           (device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera) {
            wideReferenceZoom = CGFloat(truncating: switchOver)
        } else {
            wideReferenceZoom = 1.0
        }

        if session.outputs.isEmpty {
            videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "com.dokafree.video.frames", qos: .userInteractive))
            if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
            if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        }

        if let conn = videoOutput.connection(with: .video) {
            if conn.isVideoOrientationSupported { conn.videoOrientation = .portrait }
            if conn.isVideoMirroringSupported { conn.isVideoMirrored = (position == .front) }
        }
        if let pConn = photoOutput.connection(with: .video), pConn.isVideoOrientationSupported {
            pConn.videoOrientation = .portrait
        }

        session.commitConfiguration()
        applyZoom(zoomDisplayFactor, manual: false)
    }

    func flipCamera() {
        currentPosition = (currentPosition == .back) ? .front : .back
        zoomDisplayFactor = 1.0
        currentZoomDisplay = 1.0
        clearManualSubject(silent: true)
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.configureSession(position: self.currentPosition)
        }
    }

    func applyZoom(_ displayFactor: Double, manual: Bool = true) {
        let clamped = min(3.0, max(0.5, displayFactor))
        currentZoomDisplay = clamped
        if manual {
            lastManualZoomAt = CFAbsoluteTimeGetCurrent()
        }
        DispatchQueue.main.async { self.zoomDisplayFactor = clamped }
        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            let rawFactor = CGFloat(clamped) * self.wideReferenceZoom
            let bounded = max(device.minAvailableVideoZoomFactor, min(device.maxAvailableVideoZoomFactor, rawFactor))
            try? device.lockForConfiguration()
            device.ramp(toVideoZoomFactor: bounded, withRate: 8.0)
            device.unlockForConfiguration()
        }
    }

    func focus(at normalizedPoint: CGPoint) {
        sessionQueue.async { [weak self] in
            guard let device = self?.activeDevice else { return }
            try? device.lockForConfiguration()
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = normalizedPoint
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = normalizedPoint
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
        }
    }

    // MARK: - 构图模式 & 手动主体

    func selectCompositionMode(_ mode: CompositionMode) {
        compositionMode = mode
        savePrefs()
        analyzer.resetTracking()
        alignmentActive = false
        dismissedDistanceCard = false
        if mode == .free {
            manualSubjectBox = nil
            pendingPickPoint = nil
        }
        showToast("已切换：\(mode.menuTitle)")
    }

    /// 开始构图：显示青色目标框与进框引导
    func startAlignment() {
        alignmentActive = true
        dismissedDistanceCard = false
        showToast("移动手机，让主体进入青色构图框")
    }

    /// 无法后退，就这样构图：隐藏距离卡，保留当前构图直接拍
    func keepCurrentComposition() {
        alignmentActive = false
        dismissedDistanceCard = true
        showToast("保持当前构图，直接按快门即可")
    }

    /// 应用拍法推荐：切换变焦
    func applyShotPlan(_ plan: ShotPlan) {
        applyZoom(plan.zoom)
        showToast("已切换拍法：\(plan.name) · \(String(format: "%.1f", plan.zoom))x · \(plan.compLabel)")
    }

    func pickSubject(at point: NormalizedPoint) {
        guard compositionMode != .free else {
            showToast("自由构图下不启用主体识别")
            return
        }
        pendingPickPoint = point
        manualSubjectBox = nil
        analyzer.resetTracking()
        showToast("已选中拍照主体 · 拖动黄框可缩放")
    }

    func clearManualSubject(silent: Bool = false) {
        pendingPickPoint = nil
        manualSubjectBox = nil
        analyzer.resetTracking()
        if !silent { showToast("已恢复自动识别主体") }
    }

    /// 拖动黄框中心 / 双指或滑块缩放主体框
    func adjustManualSubject(center: NormalizedPoint? = nil, sizeScale: Double = 1.0) {
        guard var box = manualSubjectBox else { return }
        if let center { box.cx = center.x; box.cy = center.y }
        box.w = box.w * sizeScale
        box.h = box.h * sizeScale
        box = box.clamped()
        manualSubjectBox = box
        composition.subjectBox = box
        composition.subject = NormalizedPoint(x: box.cx, y: box.cy)
        composition.subjectFillRatio = max(box.h, sqrt(box.area))
    }

    func selectPhotographer(_ id: String) {
        selectedPhotographerId = id
        let p = AIPhotographer.byId(id)
        selectedFilterId = p.defaultFilterId
        // 摄影师与构图模式联动，但用户后续仍可手动切换构图模式
        let linkedMode: CompositionMode = (id == "romy") ? .portrait : (id == "nick" ? .landscape : (id == "mina" ? .food : .auto))
        compositionMode = linkedMode
        savePrefs()
        showToast("已切换 AI 摄影师 \(p.name)（\(p.role)）· \(linkedMode.menuTitle)")
    }

    func capturePhoto() {
        if enableHaptics { shutterHaptic.impactOccurred() }
        withAnimation(.easeOut(duration: 0.14)) { shutterFlash = true }
        showRecommendations = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.easeOut(duration: 0.18)) { self.shutterFlash = false }
        }

        sessionQueue.async { [weak self] in
            guard let self else { return }
            let settings = AVCapturePhotoSettings()
            if self.photoOutput.supportedFlashModes.contains(self.flashMode) {
                settings.flashMode = self.flashMode
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    func processImportedImage(_ uiImage: UIImage) {
        guard let oriented = normalizeOrientation(uiImage),
              let ci = CIImage(image: oriented) else { return }
        processAndStorePhoto(rawCI: ci, saveToSystemLibrary: true)
    }

    func regradePhoto(id: String, newFilterId: String, saveToLibrary: Bool = false) {
        guard let idx = album.firstIndex(where: { $0.id == id }),
              let ci = CIImage(image: album[idx].originalImage) else { return }
        let photo = album[idx]
        let retouch = autoRetouch ? pipeline.computeAutoRetouch(for: ci, photographerId: photo.photographerId) : nil
        let preset = FilmPreset.byId(newFilterId)
        let merged = CompositionSolver.merge(base: preset.params, extraEV: 0, retouch: retouch)
        let graded = pipeline.apply(to: ci, params: merged, includeGrain: true)
        let wm = enableWatermark ? (preset.name, AIPhotographer.byId(photo.photographerId).name) : nil
        if let rendered = pipeline.renderUIImage(graded, watermark: wm) {
            album[idx].filterId = newFilterId
            album[idx].finalImage = rendered
            selectedFilterId = newFilterId
            if saveToLibrary { saveToPhotosLibrary(rendered) }
        }
    }

    func saveToPhotosLibrary(_ image: UIImage) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { self?.showToast("请在设置中开启相册写入权限") }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { ok, _ in
                DispatchQueue.main.async {
                    if ok { self?.showToast("已保存高清成片到系统相册") }
                }
            }
        }
    }

    func showToast(_ msg: String) {
        DispatchQueue.main.async {
            self.toastMessage = msg
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                if self.toastMessage == msg { self.toastMessage = nil }
            }
        }
    }

    private func processAndStorePhoto(rawCI: CIImage, saveToSystemLibrary: Bool) {
        let ratio = aspectRatio
        let filterId = selectedFilterId
        let photographerId = selectedPhotographerId
        let mode = compositionMode
        let ev = exposureEV
        let doRetouch = autoRetouch
        let doWatermark = enableWatermark
        let compScore = composition.score
        let compScene = composition.scene
        let stats = FilterRecommender.computeStats(from: rawCI, context: pipeline.context)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let cropped = self.pipeline.cropToAspect(rawCI, ratio: ratio)
            guard let origImg = self.pipeline.renderUIImage(cropped, watermark: nil) else { return }

            let retouch = doRetouch ? self.pipeline.computeAutoRetouch(for: cropped, photographerId: photographerId) : nil
            let preset = FilmPreset.byId(filterId)
            let merged = CompositionSolver.merge(base: preset.params, extraEV: ev, retouch: retouch)
            let graded = self.pipeline.apply(to: cropped, params: merged, includeGrain: true)
            let photographer = AIPhotographer.byId(photographerId)
            let wm = doWatermark ? (preset.name, photographer.name) : nil
            guard let finalImg = self.pipeline.renderUIImage(graded, watermark: wm) else { return }

            let item = CapturedPhoto(
                id: "doka_\(Int(Date().timeIntervalSince1970 * 1000))",
                createdAt: Date(),
                originalImage: origImg,
                finalImage: finalImg,
                filterId: filterId,
                photographerId: photographerId,
                sceneLabel: compScene.rawValue,
                score: compScore
            )

            let recs = FilterRecommender.recommend(
                stats: stats,
                scene: compScene,
                mode: mode,
                photographerId: photographerId
            )

            DispatchQueue.main.async {
                self.album.insert(item, at: 0)
                self.filterRecommendations = recs
                self.lastCapturedPhotoId = item.id
                self.showRecommendations = true
                if saveToSystemLibrary {
                    self.saveToPhotosLibrary(finalImg)
                }
                self.showToast(doRetouch ? "\(photographer.name) 已精修直出 · 已存相册" : "成片已存入系统相册")
            }
        }
    }

    private func normalizeOrientation(_ image: UIImage) -> UIImage? {
        if image.imageOrientation == .up { return image }
        UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
        image.draw(in: CGRect(origin: .zero, size: image.size))
        let normalized = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return normalized
    }
}

// MARK: - Live Video Stream Delegate
extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let raw = CIImage(cvPixelBuffer: pixelBuffer)
        let cropped = pipeline.cropToAspect(raw, ratio: aspectRatio)

        let preset = FilmPreset.byId(selectedFilterId)
        let merged = CompositionSolver.merge(base: preset.params, extraEV: exposureEV, retouch: nil)
        let preview = pipeline.apply(to: cropped, params: merged, includeGrain: false)

        frameLock.lock()
        _latestCIImage = preview
        frameLock.unlock()

        let req = AnalyzeRequest(
            photographerId: selectedPhotographerId,
            mode: compositionMode,
            currentZoom: currentZoomDisplay,
            autoZoomEnabled: autoZoomEnabled,
            manualBox: manualSubjectBox,
            pickPoint: pendingPickPoint
        )

        analyzer.analyzeIfReady(ciImage: cropped, request: req) { [weak self] outcome in
            guard let self else { return }
            if let picked = outcome.pickedBox {
                self.pendingPickPoint = nil
                self.manualSubjectBox = picked
                self.analyzer.resetTracking()
            }
            let newState = outcome.state
            if newState.locked && !self.wasLocked && self.enableHaptics {
                self.lockHaptic.impactOccurred()
            }
            // 构图到位瞬间：自动应用 AI 推荐滤镜（对齐 Doka「已应用 F CC」体验）
            if newState.locked && !self.wasLocked,
               newState.recommendedFilterId != self.selectedFilterId {
                let rec = FilmPreset.byId(newState.recommendedFilterId)
                self.selectedFilterId = rec.id
                self.showToast("已应用 \(rec.name) · \(rec.tag)")
            }
            self.wasLocked = newState.locked
            self.composition = newState

            // 自动缩放优化构图：手动变焦后 4s 冷却，自动缩放之间 0.9s 冷却，单次限幅
            if self.autoZoomEnabled,
               self.compositionMode != .free,
               let targetZoom = newState.autoZoomTarget,
               CFAbsoluteTimeGetCurrent() - self.lastManualZoomAt > 4.0,
               CFAbsoluteTimeGetCurrent() - self.lastAutoZoomAt > 0.9 {
                let cur = self.currentZoomDisplay
                let ratio = targetZoom / max(0.1, cur)
                let step = min(1.45, max(0.69, ratio))
                let next = min(3.0, max(0.5, cur * step))
                if abs(next - cur) > 0.04 {
                    self.lastAutoZoomAt = CFAbsoluteTimeGetCurrent()
                    self.applyZoom(next, manual: false)
                }
            }
        }
    }
}

// MARK: - Full-Res Photo Capture Delegate
extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation(), let uiImg = UIImage(data: data) else {
            showToast("拍照失败，请重试")
            return
        }
        guard let normalized = normalizeOrientation(uiImg), var ci = CIImage(image: normalized) else { return }
        if currentPosition == .front {
            ci = ci.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -ci.extent.width, y: 0))
        }
        processAndStorePhoto(rawCI: ci, saveToSystemLibrary: true)
    }
}

// MARK: - 60fps Metal Viewfinder View
struct MetalPreviewView: UIViewRepresentable {
    @ObservedObject var camera: CameraManager

    func makeCoordinator() -> Coordinator { Coordinator(camera: camera) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = camera.pipeline.device
        view.framebufferOnly = false
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        view.preferredFramesPerSecond = 60
        view.clearColor = MTLClearColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1)
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}

    final class Coordinator: NSObject, MTKViewDelegate {
        let camera: CameraManager
        let commandQueue: MTLCommandQueue?

        init(camera: CameraManager) {
            self.camera = camera
            self.commandQueue = camera.pipeline.device?.makeCommandQueue()
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let ciImage = camera.latestCIImage,
                  let drawable = view.currentDrawable,
                  let queue = commandQueue,
                  let cmd = queue.makeCommandBuffer() else { return }

            let dstSize = view.drawableSize
            guard dstSize.width > 0, dstSize.height > 0, ciImage.extent.width > 0, ciImage.extent.height > 0 else { return }

            let scaleX = dstSize.width / ciImage.extent.width
            let scaleY = dstSize.height / ciImage.extent.height
            let scale = max(scaleX, scaleY)
            let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let dx = (dstSize.width - scaled.extent.width) * 0.5 - scaled.extent.origin.x
            let dy = (dstSize.height - scaled.extent.height) * 0.5 - scaled.extent.origin.y
            let centered = scaled.transformed(by: CGAffineTransform(translationX: dx, y: dy))

            camera.pipeline.context.render(
                centered,
                to: drawable.texture,
                commandBuffer: cmd,
                bounds: CGRect(origin: .zero, size: dstSize),
                colorSpace: CGColorSpaceCreateDeviceRGB()
            )
            cmd.present(drawable)
            cmd.commit()
        }
    }
}
