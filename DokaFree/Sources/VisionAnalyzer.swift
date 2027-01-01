import CoreImage
import CoreMotion
import Foundation
import Vision

struct AnalyzeRequest: Sendable {
    var photographerId: String
    var mode: CompositionMode
    var currentZoom: Double
    var autoZoomEnabled: Bool
    var manualBox: SubjectBox?
    var pickPoint: NormalizedPoint?
}

struct AnalysisOutcome: Sendable {
    let state: CompositionState
    let stats: PhotoStats
    let pickedBox: SubjectBox?
}

/// 双通道识别引擎（对齐 Doka 本尊节奏）：
/// - 全量检测（低频 ~2.5Hz）：人脸/人体/动物/显著性/地平线 + 色彩统计，负责"发现主体"
/// - 轻量跟踪（高频 ~20Hz）：VNTrackObjectRequest 单请求，负责"实时跟随主体"
/// 青色构图框因此逐帧贴合主体，不再每轮都跑 5 个串行 Vision 请求导致迟滞。
final class VisionAnalyzer {
    private let motionManager = CMMotionManager()
    private let queue = DispatchQueue(label: "com.dokafree.vision", qos: .userInitiated)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private var isBusy = false            // 全量检测在途
    private var isTracking = false        // 轻量跟踪在途
    private var lastFullTime: CFAbsoluteTime = 0
    private var lastTrackTime: CFAbsoluteTime = 0
    private var latestRollDeg: Double = 0

    // 全量检测缓存（跟踪路径复用，避免重复算像素统计）
    private var cachedStats = PhotoStats()
    private var cachedHorizonY: Double? = nil
    private var cachedHorizonConf: Float = 0
    private var cachedHorizonDeg: Double = 0
    private var hasHorizonDeg = false
    private var lastHorizonTarget: Double = 1.0 / 3.0

    // 跟踪目标（Vision 坐标：左下角原点，归一化）
    private var trackRect: CGRect?
    private var trackKind: String = "object"
    private var trackLabel: String = "主体"

    // 跟踪防抖：EMA（位置用大系数，贴帧跟随）
    private var smoothSubX: Double = 0.5
    private var smoothSubY: Double = 0.5
    private var smoothTilt: Double = 0
    private var lastBox: SubjectBox?

    func startMotionUpdates() {
        guard motionManager.isDeviceMotionAvailable, !motionManager.isDeviceMotionActive else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let gravity = motion?.gravity else { return }
            let rad = atan2(gravity.x, -gravity.y)
            let deg = rad * 180.0 / .pi
            if abs(deg) < 55 {
                self.latestRollDeg = deg
            }
        }
    }

    func stopMotionUpdates() {
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
    }

    func resetTracking() {
        lastBox = nil
        trackRect = nil
        trackKind = "object"
        trackLabel = "主体"
    }

    func analyzeIfReady(
        ciImage: CIImage,
        request: AnalyzeRequest,
        completion: @escaping (AnalysisOutcome) -> Void
    ) {
        let now = CFAbsoluteTimeGetCurrent()
        let manualActive = (request.pickPoint != nil || request.manualBox != nil)

        // ── 通道 1：轻量跟踪（~20Hz，仅一个 VNTrackObjectRequest，毫秒级）──
        if !isTracking, !manualActive,
           let rect = trackRect, (now - lastTrackTime) >= 0.05 {
            isTracking = true
            lastTrackTime = now
            let sensorRoll = latestRollDeg
            let kind = trackKind
            let label = trackLabel
            let req = request
            queue.async { [weak self] in
                guard let self else { return }
                defer { self.isTracking = false }
                let small = self.downscale(ciImage, maxDim: 224)
                let handler = VNImageRequestHandler(ciImage: small, options: [:])
                let track = VNTrackObjectRequest(
                    handler: handler,
                    trackedObservation: VNDetectedObjectObservation(boundingBox: rect)
                )
                track.trackingLevel = .fast
                try? handler.perform([track])
                guard let result = track.results?.first as? VNDetectedObjectObservation else {
                    self.trackRect = nil
                    return
                }
                if result.confidence < 0.22 {
                    // 跟丢了 → 立即回落到低频检测通道重新捕获
                    self.trackRect = nil
                    return
                }
                self.trackRect = result.boundingBox
                let box = self.expandedBox(from: result.boundingBox, kind: kind, label: label)
                self.emitState(
                    candidate: self.smoothBox(box),
                    sensorRoll: sensorRoll,
                    request: req,
                    horizonY: self.cachedHorizonY,
                    horizonConf: self.cachedHorizonConf,
                    pickedBox: nil,
                    completion: completion
                )
            }
        }

        // ── 通道 2：全量检测（自适应频率：无主体 0.12s 快捕获，有主体 0.45s 校准）──
        // 点选瞬间立即响应（0.05s 节流）；已有手动框仅按常规节奏校准
        let forceFull = request.pickPoint != nil && (now - lastFullTime) >= 0.05
        let interval: Double = (trackRect != nil || request.manualBox != nil) ? 0.45 : 0.12
        guard !isBusy, forceFull || (now - lastFullTime) >= interval else { return }
        isBusy = true
        lastFullTime = now
        let sensorRoll = latestRollDeg

        queue.async { [weak self] in
            guard let self else { return }
            defer { self.isBusy = false }
            let extent = ciImage.extent
            guard extent.width > 0, extent.height > 0 else { return }

            let small = self.downscale(ciImage, maxDim: 256)

            let faceReq = VNDetectFaceRectanglesRequest()
            let humanReq = VNDetectHumanRectanglesRequest()
            let animalReq = VNRecognizeAnimalsRequest()
            let horizonReq = VNDetectHorizonRequest()

            let handler = VNImageRequestHandler(ciImage: small, options: [:])
            // 显著性模型最重：只在快通道一无所获时才跑（发现物体 / 风景兜底）
            try? handler.perform([faceReq, humanReq, animalReq, horizonReq])

            var candidates: [SubjectBox] = []
            var rawRects: [String: CGRect] = [:]   // SubjectBox id -> Vision 原始框（供跟踪）

            if let faces = faceReq.results {
                for face in faces.prefix(2) {
                    let bb = face.boundingBox
                    let id = "face_\(candidates.count)"
                    rawRects[id] = bb
                    candidates.append(self.expandedBox(from: bb, kind: "face", label: "人像",
                                                       priority: 100 + Double(face.confidence), rawId: id))
                }
            }

            if let humans = humanReq.results {
                for human in humans.prefix(3) {
                    let bb = human.boundingBox
                    let id = "person_\(candidates.count)"
                    rawRects[id] = bb
                    candidates.append(self.expandedBox(from: bb, kind: "person", label: "人物",
                                                       priority: 88 + Double(human.confidence), rawId: id))
                }
            }

            if let animals = animalReq.results {
                for animal in animals.prefix(2) {
                    guard let top = animal.labels.first else { continue }
                    let bb = animal.boundingBox
                    let id = "animal_\(candidates.count)"
                    rawRects[id] = bb
                    let zhName = top.identifier == "cat" ? "猫咪" : (top.identifier == "dog" ? "狗狗" : "动物")
                    candidates.append(self.expandedBox(from: bb, kind: "animal", label: zhName,
                                                       priority: 94 + Double(animal.confidence) * Double(top.confidence),
                                                       rawId: id))
                }
            }

            // 显著性兜底：仅当前面全无所获
            if candidates.isEmpty {
                let saliencyReq = VNGenerateAttentionBasedSaliencyImageRequest()
                try? handler.perform([saliencyReq])
                if let sal = saliencyReq.results?.first, let objects = sal.salientObjects {
                    for (idx, obj) in objects.prefix(4).enumerated() {
                        let bb = obj.boundingBox
                        let id = "object_\(candidates.count)"
                        rawRects[id] = bb
                        let w = min(0.92, max(0.08, Double(bb.width)))
                        let h = min(0.92, max(0.08, Double(bb.height)))
                        candidates.append(SubjectBox(
                            cx: Double(bb.midX), cy: 1.0 - Double(bb.midY),
                            w: w, h: h,
                            kind: "object", label: "主体",
                            priority: 66 - Double(idx) * 7 + Double(obj.confidence) * 5
                        ))
                    }
                }
            }

            // 色彩统计与地平线：全量通道更新并缓存
            let stats = FilterRecommender.computeStats(from: small, context: self.ciContext)
            let horizonRows = self.rowLuminance(from: small)
            let horizonY = self.estimateHorizonY(rows: horizonRows, stats: stats)
            self.cachedStats = stats
            self.cachedHorizonY = horizonY

            var horizonConfidence: Float = 0
            var horizonDeg = 0.0
            if let horizon = horizonReq.results?.first {
                horizonConfidence = horizon.confidence
                horizonDeg = Double(horizon.angle) * 180.0 / .pi
                if abs(horizonDeg) < 28 { self.cachedHorizonDeg = horizonDeg }
            }
            self.cachedHorizonConf = horizonConfidence
            self.hasHorizonDeg = abs(horizonDeg) < 28

            // ── 主体选择 ──
            var pickedBox: SubjectBox? = nil
            var activeBox: SubjectBox? = nil
            var manualLocked = false
            var activeRawId: String? = nil

            if let pick = request.pickPoint {
                if let best = self.pickBest(candidates, near: pick) {
                    pickedBox = best
                    activeRawId = best.rawId
                } else {
                    let manual = SubjectBox(
                        cx: pick.x, cy: pick.y, w: 0.24, h: 0.24,
                        kind: "manual", label: "拍照主体", manual: true, priority: 200
                    )
                    pickedBox = manual
                }
                activeBox = pickedBox
                manualLocked = true
            } else if let manual = request.manualBox {
                activeBox = manual
                manualLocked = true
            } else {
                let best = candidates.max { $0.priority < $1.priority }
                // 保持现有主体：跟踪健康时只有显著更优的候选才切换，避免目标乱跳
                if let last = self.lastBox, let best, best.kind != last.kind,
                   best.priority < last.priority + 28 {
                    activeBox = last
                } else {
                    activeBox = best ?? self.lastBox
                    activeRawId = best?.rawId
                }
            }

            // 跟踪目标更新：手动框也转为跟踪矩形，松手后可无缝接管
            if let rawId = activeRawId, let rect = rawRects[rawId] {
                self.trackRect = rect
                self.trackKind = activeBox?.kind ?? "object"
                self.trackLabel = activeBox?.label ?? "主体"
            } else if let box = activeBox, manualLocked {
                self.trackRect = CGRect(x: box.cx - box.w / 2, y: 1.0 - (box.cy + box.h / 2),
                                        width: box.w, height: box.h)
                self.trackKind = box.kind
                self.trackLabel = box.label
            }

            var smoothed: SubjectBox? = nil
            if let active = activeBox, active.kind != "none" {
                smoothed = manualLocked ? active : self.smoothBox(active)
            }

            self.emitState(
                candidate: smoothed,
                sensorRoll: sensorRoll,
                request: request,
                horizonY: horizonY,
                horizonConf: horizonConfidence,
                pickedBox: pickedBox,
                completion: completion
            )
        }
    }

    // MARK: - 状态合成（跟踪/检测两通道共用出口）

    private func emitState(
        candidate: SubjectBox?,
        sensorRoll: Double,
        request: AnalyzeRequest,
        horizonY: Double?,
        horizonConf: Float,
        pickedBox: SubjectBox?,
        completion: @escaping (AnalysisOutcome) -> Void
    ) {
        let isManual = request.pickPoint != nil || request.manualBox != nil
        let validCandidate = candidate?.kind != "none" ? candidate : nil

        // 主体位置平滑：大系数贴帧（对齐视频中黄框即时跟随）
        smoothSubX += ((validCandidate?.cx ?? 0.5) - smoothSubX) * 0.5
        smoothSubY += ((validCandidate?.cy ?? (horizonY ?? 0.5)) - smoothSubY) * 0.5
        var tiltDeg = sensorRoll
        if hasHorizonDeg, abs(cachedHorizonDeg) < 28 {
            tiltDeg = sensorRoll * 0.7 + cachedHorizonDeg * 0.3
        }
        smoothTilt += (tiltDeg - smoothTilt) * 0.45

        var subject = NormalizedPoint(x: smoothSubX, y: smoothSubY)
        var fillRatio = validCandidate.map { max($0.h, sqrt($0.area)) } ?? 0.38
        var visionStats = cachedStats
        var finalBox = validCandidate
        visionStats.horizonY = horizonY ?? cachedHorizonY

        let isLandscapeLikely = request.mode == .landscape ||
            (request.mode == .auto && !isManual &&
             finalBox?.kind != "face" && finalBox?.kind != "person" && finalBox?.kind != "animal" &&
             (visionStats.upperSkyRatio > 0.14 || (horizonY != nil && horizonConf > 0.28)))

        if isLandscapeLikely && !isManual {
            let hy = horizonY ?? (visionStats.upperSkyRatio > 0.12 ? 0.36 : 0.5)
            let targetThird: Double
            if lastHorizonTarget < 0.5 && hy > 0.62 { targetThird = 2.0 / 3.0 }
            else if lastHorizonTarget > 0.5 && hy < 0.38 { targetThird = 1.0 / 3.0 }
            else { targetThird = lastHorizonTarget }
            lastHorizonTarget = targetThird

            visionStats.horizonY = hy
            subject = NormalizedPoint(x: 0.5, y: min(0.82, max(0.18, hy)))
            fillRatio = 0.55
            finalBox = nil
        }

        let hasFace = finalBox?.kind == "face"
        let state = CompositionSolver.evaluate(CompositionInput(
            photographerId: request.photographerId,
            subject: subject,
            subjectFillRatio: fillRatio,
            hasFace: hasFace,
            tiltDeg: smoothTilt,
            meanLuminance: visionStats.meanL,
            meanWarmth: visionStats.meanWarm,
            upperSkyRatio: visionStats.upperSkyRatio,
            mode: request.mode,
            subjectBox: finalBox,
            stats: visionStats,
            manualLocked: isManual,
            currentZoom: request.currentZoom,
            autoZoomEnabled: request.autoZoomEnabled
        ))

        let outcome = AnalysisOutcome(state: state, stats: visionStats, pickedBox: pickedBox)
        DispatchQueue.main.async { completion(outcome) }
    }

    // MARK: - 候选框与防抖

    /// Vision 原始框（左下原点）→ UI 主体框（左上原点），按类型外扩
    private func expandedBox(from bb: CGRect, kind: String, label: String,
                             priority: Double = 0, rawId: String? = nil) -> SubjectBox {
        var box: SubjectBox
        switch kind {
        case "face":
            let w = min(0.85, Double(bb.width) * 1.45)
            let h = min(0.85, Double(bb.height) * 1.90)
            let cy = min(0.92, 1.0 - Double(bb.midY) + Double(bb.height) * 0.16)
            box = SubjectBox(cx: Double(bb.midX), cy: cy, w: w, h: h, kind: kind, label: label, priority: priority)
        case "animal":
            let w = min(0.92, Double(bb.width) * 1.18)
            let h = min(0.92, Double(bb.height) * 1.18)
            box = SubjectBox(cx: Double(bb.midX), cy: 1.0 - Double(bb.midY), w: w, h: h, kind: kind, label: label, priority: priority)
        default:
            let w = min(0.92, max(0.08, Double(bb.width)))
            let h = min(0.92, max(0.08, Double(bb.height)))
            box = SubjectBox(cx: Double(bb.midX), cy: 1.0 - Double(bb.midY), w: w, h: h, kind: kind, label: label, priority: priority)
        }
        box.rawId = rawId
        return box
    }

    /// 框级 EMA：位置大系数快跟，尺寸小系数防抖
    private func smoothBox(_ candidate: SubjectBox, alpha: Double = 0.62) -> SubjectBox {
        guard let last = lastBox, last.kind == candidate.kind else {
            lastBox = candidate
            return candidate
        }
        let posA = alpha
        let sizeA = 0.42
        let smooth = SubjectBox(
            cx: last.cx + (candidate.cx - last.cx) * posA,
            cy: last.cy + (candidate.cy - last.cy) * posA,
            w: last.w + (candidate.w - last.w) * sizeA,
            h: last.h + (candidate.h - last.h) * sizeA,
            kind: candidate.kind,
            label: candidate.label,
            priority: candidate.priority
        )
        smooth.rawId = candidate.rawId
        lastBox = smooth
        return smooth
    }

    private func pickBest(_ candidates: [SubjectBox], near point: NormalizedPoint) -> SubjectBox? {
        guard !candidates.isEmpty else { return nil }
        var best: SubjectBox? = nil
        var bestCost = Double.greatestFiniteMagnitude
        for box in candidates {
            let d = hypot(box.cx - point.x, box.cy - point.y)
            let inside = box.contains(point)
            let cost = d + (inside ? -0.18 : 0) - min(0.06, box.priority / 3000.0)
            if cost < bestCost {
                bestCost = cost
                best = box
            }
        }
        return bestCost <= 0.30 ? best : nil
    }

    // MARK: - 像素统计辅助

    private func downscale(_ image: CIImage, maxDim: Double) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return image }
        let scale = min(1.0, maxDim / max(extent.width, extent.height))
        guard scale < 1.0 else { return image }
        return image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }

    private func rowLuminance(from image: CIImage) -> [Double] {
        let w = 16
        let h = 32
        let extent = image.extent
        let tiny = image
            .transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
            .transformed(by: CGAffineTransform(scaleX: CGFloat(w) / extent.width, y: CGFloat(h) / extent.height))
            .transformed(by: CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: CGFloat(h)))
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        ciContext.render(
            tiny,
            toBitmap: &pixels,
            rowBytes: w * 4,
            bounds: CGRect(x: 0, y: 0, width: w, height: h),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        var rows = [Double](repeating: 0, count: h)
        for y in 0..<h {
            var sum = 0.0
            for x in 0..<w {
                let p = (y * w + x) * 4
                sum += (0.299 * Double(pixels[p]) + 0.587 * Double(pixels[p + 1]) + 0.114 * Double(pixels[p + 2])) / 255.0
            }
            rows[y] = sum / Double(w)
        }
        return rows
    }

    private func estimateHorizonY(rows: [Double], stats: PhotoStats) -> Double? {
        guard stats.upperSkyRatio > 0.08 || stats.upperBrightRatio > 0.22 else { return nil }
        let lo = Int(Double(rows.count) * 0.18)
        let hi = Int(Double(rows.count) * 0.78)
        var bestY = 0
        var bestDelta = 0.0
        for y in lo..<hi {
            let delta = abs(rows[y] - rows[y + 1])
            if delta > bestDelta {
                bestDelta = delta
                bestY = y
            }
        }
        guard bestDelta > 0.045 else { return nil }
        return (Double(bestY) + 0.5) / Double(rows.count)
    }
}
