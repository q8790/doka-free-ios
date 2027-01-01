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

                        // 4. 手动主体黄色四角框
                        if let box = manualBox {
                            let bw = box.w * w
                            let bh = box.h * h
                            let bx = box.cx * w - bw * 0.5
                            let by = box.cy * h - bh * 0.5
                            let corner = min(26, max(14, min(bw, bh) * 0.22))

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
                            ctx.stroke(corners, with: .color(amber), lineWidth: 3.0)

                            let dotRect = CGRect(x: box.cx * w - 4, y: box.cy * h - 4, width: 8, height: 8)
                            ctx.fill(Path(ellipseIn: dotRect), with: .color(amber))
                            let labelY = min(h - 46, by + bh + 12)
                            var stem = Path()
                            stem.move(to: CGPoint(x: box.cx * w, y: box.cy * h + 5))
                            stem.addLine(to: CGPoint(x: box.cx * w, y: labelY))
                            ctx.stroke(stem, with: .color(amber.opacity(0.85)), lineWidth: 1.2)
                            ctx.fill(Path(ellipseIn: CGRect(x: box.cx * w - 2.5, y: labelY - 2.5, width: 5, height: 5)), with: .color(amber))
                        }

                        guard showAR, state.mode != .free else { return }

                        let tx = state.target.x * w
                        let ty = state.target.y * h
                        let sx = state.subject.x * w
                        let sy = state.subject.y * h

                        // 5. 角度引导：彩色目标圆环 + 准星 + 指向箭头
                        let dist = hypot(tx - sx, ty - sy)
                        let pulse = sin(t * 4.5) * 2.0
                        let radius: CGFloat = state.locked ? (26 + pulse * 0.5) : 24

                        if state.locked {
                            let haloR = radius + 7
                            ctx.stroke(
                                Path(ellipseIn: CGRect(x: tx - haloR, y: ty - haloR, width: haloR * 2, height: haloR * 2)),
                                with: .color(emerald.opacity(0.30)), lineWidth: 3
                            )
                        }

                        let ringColor: Color = state.locked ? emerald : (showAngleGuide ? cyan : Color.white.opacity(0.86))
                        ctx.stroke(
                            Path(ellipseIn: CGRect(x: tx - radius, y: ty - radius, width: radius * 2, height: radius * 2)),
                            with: .color(ringColor), lineWidth: state.locked ? 2.8 : 2.2
                        )

                        var cross = Path()
                        let tick: CGFloat = 6
                        cross.move(to: CGPoint(x: tx - radius - tick, y: ty))
                        cross.addLine(to: CGPoint(x: tx - radius + 2, y: ty))
                        cross.move(to: CGPoint(x: tx + radius - 2, y: ty))
                        cross.addLine(to: CGPoint(x: tx + radius + tick, y: ty))
                        cross.move(to: CGPoint(x: tx, y: ty - radius - tick))
                        cross.addLine(to: CGPoint(x: tx, y: ty - radius + 2))
                        cross.move(to: CGPoint(x: tx, y: ty + radius - 2))
                        cross.addLine(to: CGPoint(x: tx, y: ty + radius + tick))
                        ctx.stroke(cross, with: .color(ringColor.opacity(0.9)), lineWidth: 1.5)

                        if !state.locked && dist > 14 {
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
                            let ax = tx - ux * (radius + 3)
                            let ay = ty - uy * (radius + 3)
                            var arrow = Path()
                            arrow.move(to: CGPoint(x: ax - ux * headLen - uy * wing, y: ay - uy * headLen + ux * wing))
                            arrow.addLine(to: CGPoint(x: ax, y: ay))
                            arrow.addLine(to: CGPoint(x: ax - ux * headLen + uy * wing, y: ay - uy * headLen - ux * wing))
                            ctx.stroke(arrow, with: .color(cyan), lineWidth: 2)
                        }

                        // 主体准星
                        let dotR: CGFloat = state.locked ? 4.5 : 5.5
                        let dotRect = CGRect(x: sx - dotR, y: sy - dotR, width: dotR * 2, height: dotR * 2)
                        ctx.fill(Path(ellipseIn: dotRect), with: .color(state.locked ? emerald : amber))
                        ctx.stroke(
                            Path(ellipseIn: CGRect(x: sx - dotR - 4, y: sy - dotR - 4, width: (dotR + 4) * 2, height: (dotR + 4) * 2)),
                            with: .color(.white.opacity(0.7)), lineWidth: 1
                        )
                    }
                }

                // 主体拖动缩放标签（SwiftUI 文本，避免 Canvas 文本推断问题）
                if let box = manualBox {
                    let w = geo.size.width
                    let h = geo.size.height
                    let labelY = min(h - 48, (box.cy + box.h * 0.5) * h + 14)
                    Text("拍照主体 · 拖动缩放")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(Color(red: 0.984, green: 0.749, blue: 0.141))
                        .clipShape(Capsule())
                        .position(
                            x: min(w - 80, max(80, box.cx * w)),
                            y: labelY
                        )
                }
            }
        }
        .allowsHitTesting(false)
    }
}
