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

final class VisionAnalyzer {
    private let motionManager = CMMotionManager()
    private let queue = DispatchQueue(label: "com.dokafree.vision", qos: .userInitiated)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private var isBusy = false
    private var lastAnalysisTime: CFAbsoluteTime = 0
    private var latestRollDeg: Double = 0

    // 跟踪防抖：EMA + 换主体需连续两次一致
    private var smoothSubX: Double = 0.5
    private var smoothSubY: Double = 0.5
    private var smoothTilt: Double = 0
    private var lastBox: SubjectBox?
    private var pendingBox: SubjectBox?
    private var pendingCount = 0
    private var lastHorizonTarget: Double = 1.0 / 3.0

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
        pendingBox = nil
        pendingCount = 0
    }

    func analyzeIfReady(
        ciImage: CIImage,
        request: AnalyzeRequest,
        completion: @escaping (AnalysisOutcome) -> Void
    ) {
        let now = CFAbsoluteTimeGetCurrent()
        guard !isBusy, (now - lastAnalysisTime) >= 0.10 else { return }
        isBusy = true
        lastAnalysisTime = now
        let sensorRoll = latestRollDeg

        queue.async { [weak self] in
            guard let self else { return }
            defer { self.isBusy = false }
            let extent = ciImage.extent
            guard extent.width > 0, extent.height > 0 else { return }

            // 缩放到 ~320px 做 Vision 与色彩统计
            let scale = min(1.0, 320.0 / max(extent.width, extent.height))
            let small = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

            let faceReq = VNDetectFaceRectanglesRequest()
            let humanReq = VNDetectHumanRectanglesRequest()
            let animalReq = VNRecognizeAnimalsRequest()
            let saliencyReq = VNGenerateAttentionBasedSaliencyImageRequest()
            let horizonReq = VNDetectHorizonRequest()

            let handler = VNImageRequestHandler(ciImage: small, options: [:])
            try? handler.perform([faceReq, humanReq, animalReq, saliencyReq, horizonReq])

            let stats = FilterRecommender.computeStats(from: small, context: self.ciContext)
            let horizonRows = self.rowLuminance(from: small)
            let horizonY = self.estimateHorizonY(rows: horizonRows, stats: stats)

            // 1. 收集候选主体框（UI 左上角原点）
            var candidates: [SubjectBox] = []

            if let faces = faceReq.results {
                for face in faces.prefix(2) {
                    let bb = face.boundingBox
                    // 人脸框外扩到头肩，定位点仍以脸部中心为准
                    let w = min(0.85, Double(bb.width) * 1.45)
                    let h = min(0.85, Double(bb.height) * 1.90)
                    let cx = Double(bb.midX)
                    let cy = min(0.92, 1.0 - Double(bb.midY) + Double(bb.height) * 0.16)
                    candidates.append(SubjectBox(
                        cx: cx, cy: cy, w: w, h: h,
                        kind: "face", label: "人像", priority: 100 + Double(face.confidence)
                    ))
                    // 附加原脸框以便精确眼睛对齐
                    candidates.append(SubjectBox(
                        cx: Double(bb.midX), cy: 1.0 - Double(bb.midY),
                        w: Double(bb.width), h: Double(bb.height),
                        kind: "face", label: "人脸", priority: 99 + Double(face.confidence)
                    ))
                }
            }

            if let humans = humanReq.results {
                for human in humans.prefix(3) {
                    let bb = human.boundingBox
                    candidates.append(SubjectBox(
                        cx: Double(bb.midX),
                        cy: 1.0 - Double(bb.midY),
                        w: Double(bb.width),
                        h: Double(bb.height),
                        kind: "person", label: "人物",
                        priority: 88 + Double(human.confidence)
                    ))
                }
            }

            if let animals = animalReq.results {
                for animal in animals.prefix(2) {
                    guard let top = animal.labels.first else { continue }
                    let bb = animal.boundingBox
                    // 动物框外扩一点，保证头尾完整
                    let w = min(0.92, Double(bb.width) * 1.18)
                    let h = min(0.92, Double(bb.height) * 1.18)
                    let cx = Double(bb.midX)
                    let cy = 1.0 - Double(bb.midY)
                    let zhName = top.identifier == "cat" ? "猫咪" : (top.identifier == "dog" ? "狗狗" : "动物")
                    candidates.append(SubjectBox(
                        cx: cx, cy: cy, w: w, h: h,
                        kind: "animal", label: zhName,
                        priority: 94 + Double(animal.confidence) * Double(top.confidence)
                    ))
                }
            }

            if let sal = saliencyReq.results?.first, let objects = sal.salientObjects {
                for (idx, obj) in objects.prefix(4).enumerated() {
                    let bb = obj.boundingBox
                    let w = min(0.92, max(0.08, Double(bb.width)))
                    let h = min(0.92, max(0.08, Double(bb.height)))
                    candidates.append(SubjectBox(
                        cx: Double(bb.midX),
                        cy: 1.0 - Double(bb.midY),
                        w: w, h: h,
                        kind: "object", label: "主体",
                        priority: 66 - Double(idx) * 7 + Double(obj.confidence) * 5
                    ))
                }
            }

            // 2. 手动主体选择：优先使用用户点击位置，其次使用已保存手动框
            var pickedBox: SubjectBox? = nil
            var activeBox: SubjectBox? = nil
            var manualLocked = false

            if let pick = request.pickPoint {
                if let best = self.pickBest(candidates, near: pick) {
                    pickedBox = best
                } else {
                    pickedBox = SubjectBox(
                        cx: pick.x, cy: pick.y, w: 0.24, h: 0.24,
                        kind: "manual", label: "拍照主体", manual: true, priority: 200
                    )
                }
                activeBox = pickedBox
                manualLocked = true
            } else if let manual = request.manualBox {
                activeBox = manual
                manualLocked = true
            } else {
                // 自动识别：按优先级 + 防抖选择
                let best = candidates.max { $0.priority < $1.priority }
                activeBox = self.stabilize(best)
            }

            // 3. 水平倾角：CoreMotion + Vision Horizon 融合
            var tiltDeg = sensorRoll
            var horizonConfidence: Float = 0
            if let horizon = horizonReq.results?.first {
                horizonConfidence = horizon.confidence
                let visionDeg = Double(horizon.angle) * 180.0 / .pi
                if abs(visionDeg) < 28 {
                    tiltDeg = sensorRoll * 0.7 + visionDeg * 0.3
                }
            }

            self.smoothSubX += ((activeBox?.cx ?? 0.5) - self.smoothSubX) * 0.32
            self.smoothSubY += ((activeBox?.cy ?? (horizonY ?? 0.5)) - self.smoothSubY) * 0.32
            self.smoothTilt += (tiltDeg - self.smoothTilt) * 0.30

            // 4. 风景模式：以地平线为中心，不追单个显著性小物体
            var subject = NormalizedPoint(x: self.smoothSubX, y: self.smoothSubY)
            var fillRatio = activeBox.map { max($0.h, sqrt($0.area)) } ?? 0.38
            var visionStats = stats
            var finalBox = activeBox

            let isLandscapeLikely = request.mode == .landscape ||
                (request.mode == .auto && !manualLocked &&
                 activeBox?.kind != "face" && activeBox?.kind != "person" && activeBox?.kind != "animal" &&
                 (visionStats.upperSkyRatio > 0.14 || (horizonY != nil && horizonConfidence > 0.28)))

            if isLandscapeLikely && !manualLocked {
                let hy = horizonY ?? (visionStats.upperSkyRatio > 0.12 ? 0.36 : 0.5)
                // 地平线目标锚点滞回，避免上下三分来回切换
                let targetThird: Double
                if self.lastHorizonTarget < 0.5 && hy > 0.62 { targetThird = 2.0 / 3.0 }
                else if self.lastHorizonTarget > 0.5 && hy < 0.38 { targetThird = 1.0 / 3.0 }
                else { targetThird = self.lastHorizonTarget }
                self.lastHorizonTarget = targetThird

                visionStats.horizonY = hy
                subject = NormalizedPoint(x: 0.5, y: min(0.82, max(0.18, hy)))
                fillRatio = 0.55
                finalBox = nil
            } else if let hy = horizonY, horizonConfidence > 0.35 {
                visionStats.horizonY = hy
            }

            let hasFace = finalBox?.kind == "face"
            let state = CompositionSolver.evaluate(CompositionInput(
                photographerId: request.photographerId,
                subject: subject,
                subjectFillRatio: fillRatio,
                hasFace: hasFace,
                tiltDeg: self.smoothTilt,
                meanLuminance: visionStats.meanL,
                meanWarmth: visionStats.meanWarm,
                upperSkyRatio: visionStats.upperSkyRatio,
                mode: request.mode,
                subjectBox: finalBox,
                stats: visionStats,
                manualLocked: manualLocked,
                currentZoom: request.currentZoom,
                autoZoomEnabled: request.autoZoomEnabled
            ))

            let outcome = AnalysisOutcome(state: state, stats: visionStats, pickedBox: pickedBox)
            DispatchQueue.main.async { completion(outcome) }
        }
    }

    // MARK: - 候选选择 & 防抖

    private func pickBest(_ candidates: [SubjectBox], near point: NormalizedPoint) -> SubjectBox? {
        guard !candidates.isEmpty else { return nil }
        // 命中框内部加分，否则按距离排序；同距离优先人像/人物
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

    private func stabilize(_ candidate: SubjectBox?) -> SubjectBox? {
        guard let candidate else {
            pendingBox = nil
            pendingCount = 0
            return lastBox
        }
        guard let last = lastBox, last.kind == candidate.kind else {
            // 换主体需连续两次一致
            if pendingBox?.kind == candidate.kind {
                pendingCount += 1
            } else {
                pendingBox = candidate
                pendingCount = 1
            }
            if pendingCount >= 2 {
                lastBox = candidate
                pendingBox = nil
                pendingCount = 0
                return candidate
            }
            return lastBox
        }
        let a = 0.38
        let smooth = SubjectBox(
            cx: last.cx + (candidate.cx - last.cx) * a,
            cy: last.cy + (candidate.cy - last.cy) * a,
            w: last.w + (candidate.w - last.w) * a,
            h: last.h + (candidate.h - last.h) * a,
            kind: candidate.kind,
            label: candidate.label,
            manual: false,
            priority: candidate.priority
        )
        lastBox = smooth
        return smooth
    }

    // MARK: - 像素统计辅助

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
        // 仅在具备天空/地平线线索时估计，避免室内误判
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
