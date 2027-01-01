import SwiftUI

struct AROverlayView: View {
    let state: CompositionState
    let manualBox: SubjectBox?
    let showGrid: Bool
    let showAR: Bool
    let showAngleGuide: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                TimelineView(.animation(minimumInterval: Double(1.0 / 30.0))) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { ctx, size in
                        let w = size.width
                        let h = size.height

                        // 1. 三分构图网格
                        if showGrid {
                            var grid = Path()
                            grid.move(to: CGPoint(x: w / 3, y: 0))
                            grid.addLine(to: CGPoint(x: w / 3, y: h))
                            grid.move(to: CGPoint(x: w * 2 / 3, y: 0))
                            grid.addLine(to: CGPoint(x: w * 2 / 3, y: h))
                            grid.move(to: CGPoint(x: 0, y: h / 3))
                            grid.addLine(to: CGPoint(x: w, y: h / 3))
                            grid.move(to: CGPoint(x: 0, y: h * 2 / 3))
                            grid.addLine(to: CGPoint(x: w, y: h * 2 / 3))
                            ctx.stroke(grid, with: .color(.white.opacity(0.15)), lineWidth: 0.75)
                        }

                        let emerald = Color(red: 0.204, green: 0.827, blue: 0.600)
                        let cyan = Color(red: 0.30, green: 0.88, blue: 0.98)
                        let amber = Color(red: 0.984, green: 0.749, blue: 0.141)

                        // 2. 中央光轴小十字
                        let cx = w * 0.5
                        let cy = h * 0.5
                        var axis = Path()
                        axis.move(to: CGPoint(x: cx - 6, y: cy))
                        axis.addLine(to: CGPoint(x: cx - 2, y: cy))
                        axis.move(to: CGPoint(x: cx + 2, y: cy))
                        axis.addLine(to: CGPoint(x: cx + 6, y: cy))
                        axis.move(to: CGPoint(x: cx, y: cy - 6))
                        axis.addLine(to: CGPoint(x: cx, y: cy - 2))
                        axis.move(to: CGPoint(x: cx, y: cy + 2))
                        axis.addLine(to: CGPoint(x: cx, y: cy + 6))
                        ctx.stroke(axis, with: .color(.white.opacity(0.45)), lineWidth: 1.2)

                        // 3. 水平仪
                        if showAR {
                            let halfLen = min(w, h) * 0.13
                            var ticks = Path()
                            ticks.move(to: CGPoint(x: cx - halfLen - 12, y: cy))
                            ticks.addLine(to: CGPoint(x: cx - halfLen - 4, y: cy))
                            ticks.move(to: CGPoint(x: cx + halfLen + 4, y: cy))
                            ticks.addLine(to: CGPoint(x: cx + halfLen + 12, y: cy))
                            ctx.stroke(ticks, with: .color(.white.opacity(0.28)), lineWidth: 1.3)

                            var levelCtx = ctx
                            levelCtx.translateBy(x: cx, y: cy)
                            levelCtx.rotate(by: .degrees(state.tiltDeg))
                            var bar = Path()
                            bar.move(to: CGPoint(x: -halfLen, y: 0))
                            bar.addLine(to: CGPoint(x: halfLen, y: 0))
                            levelCtx.stroke(
                                bar,
                                with: .color(state.levelOk ? emerald : .white.opacity(0.72)),
                                lineWidth: state.levelOk ? 2.0 : 1.4
                            )
                        }

                        // 4. 主体框（手动拖动优先，其次自动识别），黄色四角框
                        let activeBox = manualBox ?? state.subjectBox
                        if let box = activeBox {
                            let bw = box.w * w
                            let bh = box.h * h
                            let bx = box.cx * w - bw * 0.5
                            let by = box.cy * h - bh * 0.5
                            let corner = min(26, max(14, min(bw, bh) * 0.22))
                            let lineWidth: CGFloat = manualBox != nil ? 3.0 : 2.2

                            var corners = Path()
                            corners.move(to: CGPoint(x: bx, y: by + corner))
                            corners.addLine(to: CGPoint(x: bx, y: by))
                            corners.addLine(to: CGPoint(x: bx + corner, y: by))
                            corners.move(to: CGPoint(x: bx + bw - corner, y: by))
                            corners.addLine(to: CGPoint(x: bx + bw, y: by))
                            corners.addLine(to: CGPoint(x: bx + bw, y: by + corner))
                            corners.move(to: CGPoint(x: bx, y: by + bh - corner))
                            corners.addLine(to: CGPoint(x: bx, y: by + bh))
                            corners.addLine(to: CGPoint(x: bx + corner, y: by + bh))
                            corners.move(to: CGPoint(x: bx + bw - corner, y: by + bh))
                            corners.addLine(to: CGPoint(x: bx + bw, y: by + bh))
                            corners.addLine(to: CGPoint(x: bx + bw, y: by + bh - corner))
                            ctx.stroke(corners, with: .color(amber), lineWidth: lineWidth)

                            let dotRect = CGRect(x: box.cx * w - 4, y: box.cy * h - 4, width: 8, height: 8)
                            ctx.fill(Path(ellipseIn: dotRect), with: .color(amber))
                        }

                        guard showAR, state.mode != .free else { return }

                        let tx = state.target.x * w
                        let ty = state.target.y * h
                        let sx = state.subject.x * w
                        let sy = state.subject.y * h

                        // 5. 青色构图目标框（圆角矩形，随场景大小变化）+ 进框进度
                        if let frame = state.targetFrame {
                            let fw = frame.w * w
                            let fh = frame.h * h
                            let fx = frame.cx * w - fw * 0.5
                            let fy = frame.cy * h - fh * 0.5
                            let radius = min(30, min(fw, fh) * 0.24)
                            let rect = CGRect(x: fx, y: fy, width: fw, height: fh)
                            let rectPath = Path(roundedRect: rect, cornerRadius: radius)
                            let pulse = sin(t * 4.5) * 1.5

                            if state.locked {
                                // 到位：翠绿发光框
                                let halo = rect.insetBy(dx: -7 - pulse, dy: -7 - pulse)
                                ctx.stroke(
                                    Path(roundedRect: halo, cornerRadius: radius + 7),
                                    with: .color(emerald.opacity(0.32)), lineWidth: 3.5
                                )
                                ctx.stroke(rectPath, with: .color(emerald), lineWidth: 3.0)
                            } else {
                                // 引导中：青色底框 + 进度弧
                                ctx.stroke(rectPath, with: .color(cyan.opacity(0.28)), lineWidth: 2.4)
                                let perimeter = 2.0 * (fw + fh)
                                let progress = max(0.0, min(1.0, state.alignProgress))
                                if progress > 0.02 {
                                    ctx.stroke(
                                        rectPath,
                                        with: .color(cyan),
                                        style: StrokeStyle(lineWidth: 3.2, lineCap: .round, dash: [perimeter * progress, perimeter])
                                    )
                                }
                                // 四角刻度
                                var ticks = Path()
                                let tick: CGFloat = 10
                                ticks.move(to: CGPoint(x: fx, y: fy + tick))
                                ticks.addLine(to: CGPoint(x: fx, y: fy))
                                ticks.addLine(to: CGPoint(x: fx + tick, y: fy))
                                ticks.move(to: CGPoint(x: fx + fw - tick, y: fy))
                                ticks.addLine(to: CGPoint(x: fx + fw, y: fy))
                                ticks.addLine(to: CGPoint(x: fx + fw, y: fy + tick))
                                ticks.move(to: CGPoint(x: fx + fw, y: fy + fh - tick))
                                ticks.addLine(to: CGPoint(x: fx + fw, y: fy + fh))
                                ticks.addLine(to: CGPoint(x: fx + fw - tick, y: fy + fh))
                                ticks.move(to: CGPoint(x: fx + tick, y: fy + fh))
                                ticks.addLine(to: CGPoint(x: fx, y: fy + fh))
                                ticks.addLine(to: CGPoint(x: fx, y: fy + fh - tick))
                                ctx.stroke(ticks, with: .color(cyan.opacity(0.9)), lineWidth: 2.0)
                            }

                            // 主体 -> 目标框 引导虚线与箭头
                            let dist = hypot(tx - sx, ty - sy)
                            if !state.locked && dist > 12 {
                                var guide = Path()
                                guide.move(to: CGPoint(x: sx, y: sy))
                                guide.addLine(to: CGPoint(x: tx, y: ty))
                                ctx.stroke(
                                    guide,
                                    with: .color(.white.opacity(0.62)),
                                    style: StrokeStyle(lineWidth: 1.5, dash: [4, 5])
                                )
                                let ux = (tx - sx) / dist
                                let uy = (ty - sy) / dist
                                let headLen: CGFloat = 10
                                let wing: CGFloat = 5
                                let ax = tx - ux * 8
                                let ay = ty - uy * 8
                                var arrow = Path()
                                arrow.move(to: CGPoint(x: ax - ux * headLen - uy * wing, y: ay - uy * headLen + ux * wing))
                                arrow.addLine(to: CGPoint(x: ax, y: ay))
                                arrow.addLine(to: CGPoint(x: ax - ux * headLen + uy * wing, y: ay - uy * headLen - ux * wing))
                                ctx.stroke(arrow, with: .color(cyan), lineWidth: 2)
                            }
                        }

                        // 6. 主体准星点
                        let dotR: CGFloat = state.locked ? 4.5 : 5.5
                        let dotRect = CGRect(x: sx - dotR, y: sy - dotR, width: dotR * 2, height: dotR * 2)
                        ctx.fill(Path(ellipseIn: dotRect), with: .color(state.locked ? emerald : amber))
                    }
                }

                // SwiftUI 文本层：拍照主体标签（自动/手动主体通用，标签在框顶上方）
                if let box = manualBox ?? state.subjectBox {
                    let w = geo.size.width
                    let h = geo.size.height
                    let topY = (box.cy - box.h * 0.5) * h
                    let labelY = max(18, topY - 16)
                    Text("拍照主体")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(Color(red: 0.984, green: 0.749, blue: 0.141))
                        .clipShape(Capsule())
                        .position(
                            x: min(w - 60, max(60, box.cx * w)),
                            y: labelY
                        )
                }
            }
        }
        .allowsHitTesting(false)
    }
}
