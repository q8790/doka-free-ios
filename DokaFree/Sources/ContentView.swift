import PhotosUI
import SwiftUI

extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @State private var showAlbum = false
    @State private var showSettings = false
    @State private var showAngleGuide = true
    @State private var pickedItem: PhotosPickerItem?
    @State private var focusPoint: CGPoint?
    @State private var pressStarted = false
    @State private var pressLocation: CGPoint?
    @State private var pressTime: CFAbsoluteTime = 0
    @State private var draggingBox = false
    @State private var lastMagnify: Double = 1.0

    private let accent = Color(hex: 0x34D399)
    private let cyan = Color(hex: 0x4DE0FA)
    private let amber = Color(hex: 0xFBBF24)
    private let bg = Color(hex: 0x08080A)
    private let zoomSteps: [Double] = [0.5, 1.0, 2.0, 3.0]

    var body: some View {
        ZStack {
            bg.ignoresSafeArea()

            VStack(spacing: 10) {
                topBar
                viewfinderSection
                controlDock
            }

            if let toast = camera.toastMessage {
                VStack {
                    Text(toast)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color(hex: 0x16161C).opacity(0.92))
                        .overlay(Capsule().stroke(accent.opacity(0.5), lineWidth: 1))
                        .clipShape(Capsule())
                        .padding(.top, 56)
                    Spacer()
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                .animation(.easeOut(duration: 0.2), value: camera.toastMessage)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
        .onChange(of: pickedItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    camera.processImportedImage(img)
                }
                await MainActor.run { pickedItem = nil }
            }
        }
        .sheet(isPresented: $showAlbum) {
            AlbumSheetView(camera: camera)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheetView(camera: camera, showAngleGuide: $showAngleGuide)
        }
    }

    // MARK: - Top Minimalist Bar
    private var topBar: some View {
        HStack {
            HStack(spacing: 7) {
                Circle()
                    .fill(accent)
                    .frame(width: 9, height: 9)
                    .shadow(color: accent, radius: 6)
                Text("Doka Free")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
            }

            Spacer()

            HStack(spacing: 8) {
                pillButton(title: "自动缩放", active: camera.autoZoomEnabled) {
                    camera.autoZoomEnabled.toggle()
                    camera.savePrefs()
                    camera.showToast(camera.autoZoomEnabled ? "自动缩放优化构图已开启" : "自动缩放已关闭")
                }

                pillButton(title: camera.aspectRatio.rawValue, active: false) {
                    camera.aspectRatio = camera.aspectRatio.next()
                }

                PhotosPicker(selection: $pickedItem, matching: .images) {
                    Text("导入")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Capsule())
                }

                pillButton(title: "⋯", active: false) { showSettings = true }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }

    // MARK: - Live Metal Viewfinder + AR HUD
    private var viewfinderSection: some View {
        GeometryReader { geo in
            let ratio = CGFloat(camera.aspectRatio.widthOverHeight)
            let maxW = geo.size.width - 14
            let maxH = geo.size.height
            let fitW = min(maxW, maxH * ratio)
            let fitH = fitW / ratio

            ZStack {
                // 手势层：预览 + AR 叠加 + 对焦圈（按钮层在上方独立）
                ZStack {
                    if camera.isAuthorized {
                        MetalPreviewView(camera: camera)
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "camera.aperture")
                                .font(.system(size: 40))
                                .foregroundColor(accent)
                            Text(camera.permissionDenied ? "请在系统设置中开启相机权限" : "正在启动相机…")
                                .font(.system(size: 13.5))
                                .foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(hex: 0x111116))
                    }

                    AROverlayView(
                        state: camera.composition,
                        manualBox: camera.manualSubjectBox,
                        showGrid: camera.showGrid,
                        showAR: camera.showAR,
                        showAngleGuide: showAngleGuide
                    )

                    if let pt = focusPoint {
                        Circle()
                            .stroke(amber, lineWidth: 1.5)
                            .frame(width: 58, height: 58)
                            .position(pt)
                    }

                    if camera.shutterFlash {
                        Color.white.opacity(0.82)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .simultaneously(
                            with: MagnificationGesture()
                                .onChanged { value in
                                    guard camera.manualSubjectBox != nil else { return }
                                    let delta = value / max(0.01, lastMagnify)
                                    lastMagnify = value
                                    camera.adjustManualSubject(sizeScale: delta)
                                }
                                .onEnded { _ in lastMagnify = 1.0 }
                        )
                        .onChanged { value in
                            guard let drag = value.first else { return }
                            if !pressStarted {
                                pressStarted = true
                                pressLocation = drag.startLocation
                                pressTime = CFAbsoluteTimeGetCurrent()
                                if let box = camera.manualSubjectBox,
                                   drag.startLocation.x >= (box.cx - box.w * 0.5) * fitW,
                                   drag.startLocation.x <= (box.cx + box.w * 0.5) * fitW,
                                   drag.startLocation.y >= (box.cy - box.h * 0.5) * fitH,
                                   drag.startLocation.y <= (box.cy + box.h * 0.5) * fitH {
                                    draggingBox = true
                                }
                            }
                            if draggingBox, let start = pressLocation {
                                let cx = (start.x + drag.translation.width) / max(1, fitW)
                                let cy = (start.y + drag.translation.height) / max(1, fitH)
                                camera.adjustManualSubject(center: NormalizedPoint(x: cx, y: cy))
                            }
                        }
                        .onEnded { value in
                            defer {
                                pressStarted = false
                                pressLocation = nil
                                draggingBox = false
                            }
                            if draggingBox { return }
                            guard let drag = value.first else { return }
                            let moved = hypot(drag.translation.width, drag.translation.height)
                            guard moved < 16 else { return }
                            let loc = drag.startLocation
                            let norm = NormalizedPoint(
                                x: min(1, max(0, loc.x / max(1, fitW))),
                                y: min(1, max(0, loc.y / max(1, fitH)))
                            )
                            focusPoint = loc
                            camera.focus(at: CGPoint(x: norm.x, y: 1.0 - norm.y))
                            // 点按 / 长按画面即可选定主体
                            camera.pickSubject(at: norm)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                                focusPoint = nil
                            }
                        }
                )

                // HUD 层
                VStack {
                    hudTop
                    Spacer()
                    hudBottom
                }

                // 拍完滤镜推荐浮层
                if camera.showRecommendations && !camera.filterRecommendations.isEmpty {
                    recommendationCard
                }
            }
            .frame(width: fitW, height: fitH)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var modeIcon: String {
        switch camera.compositionMode {
        case .landscape: return "mountain.2"
        case .portrait: return "person.crop.rectangle"
        case .food: return "fork.knife"
        case .animal: return "pawprint"
        case .free: return "square.dashed"
        case .auto: return "sparkles"
        }
    }

    private var hudTop: some View {
        VStack(spacing: 8) {
            HStack {
                // 构图模式下拉：适用于风景构图 / 适用于人像构图 / 自动 / 自由
                Menu {
                    ForEach(CompositionMode.allCases) { m in
                        Button {
                            camera.selectCompositionMode(m)
                        } label: {
                            HStack {
                                Text(m.menuTitle)
                                if m == camera.compositionMode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: modeIcon)
                            .font(.system(size: 11))
                        Text(camera.compositionMode.menuTitle)
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.72))
                    .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                    .clipShape(Capsule())
                }

                Spacer()

                HStack(spacing: 6) {
                    Text(camera.composition.scene.rawValue)
                    Text("\(camera.composition.score)分")
                        .fontWeight(.bold)
                        .foregroundColor(camera.composition.locked ? accent : amber)
                }
                .font(.system(size: 11.5))
                .foregroundColor(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background((camera.composition.locked ? Color(hex: 0x103024) : Color.black).opacity(0.72))
                .overlay(Capsule().stroke(camera.composition.locked ? accent.opacity(0.6) : Color.white.opacity(0.14), lineWidth: 1))
                .clipShape(Capsule())
            }

            // 阶段一：距离建议卡（识别到主体且未进入对齐）
            if showAngleGuide && camera.showAR && camera.compositionMode != .free,
               !camera.alignmentActive, !camera.dismissedDistanceCard, !camera.composition.locked,
               let advice = camera.composition.distanceAdvice {
                let badgeColor: Color = advice.status == "距离合适" ? accent :
                    (advice.status == "再退一点" ? Color(hex: 0xF87171) : amber)
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        Text(AIPhotographer.byId(camera.selectedPhotographerId).initial)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.black)
                            .frame(width: 26, height: 26)
                            .background(Color(hex: AIPhotographer.byId(camera.selectedPhotographerId).accentHex))
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(AIPhotographer.byId(camera.selectedPhotographerId).name)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(.gray)
                            Text(advice.status)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                        }
                        Spacer()
                        Text(advice.badge)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(badgeColor)
                            .clipShape(Capsule())
                    }
                    Text(advice.detail)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.86))

                    HStack {
                        Text("最近建议距离")
                            .font(.system(size: 9.5))
                            .foregroundColor(.gray)
                        Spacer()
                        Text("最远建议距离")
                            .font(.system(size: 9.5))
                            .foregroundColor(.gray)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14)).frame(height: 4)
                            Capsule().fill(badgeColor).frame(width: g.size.width * advice.progress, height: 4)
                            Circle().fill(Color.white).frame(width: 9, height: 9)
                                .offset(x: g.size.width * advice.progress - 4.5)
                        }
                    }
                    .frame(height: 10)

                    Button {
                        camera.startAlignment()
                    } label: {
                        Text("开始构图")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Color.white)
                            .clipShape(Capsule())
                    }
                    Button {
                        camera.keepCurrentComposition()
                    } label: {
                        Text("无法后退，就这样构图")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Capsule())
                    }
                }
                .padding(12)
                .background(Color(hex: 0x17130E).opacity(0.93))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.14), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .onTapGesture { showAngleGuide = false }
            }

            // 阶段二：进框对齐引导（开始构图后，未到位）
            if showAngleGuide && camera.showAR && camera.compositionMode != .free,
               camera.alignmentActive, !camera.composition.locked {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 10))
                                .foregroundColor(cyan)
                            Text("构图对齐 · \(Int(camera.composition.alignProgress * 100))%")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(.gray)
                        }
                        Text("手机位置别动，移动取景")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                        Text("让主体进入青色构图框")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    VStack(spacing: 3) {
                        Image(systemName: "arrow.triangle.merge")
                            .font(.system(size: 18))
                            .foregroundColor(cyan)
                        Text(camera.composition.angleCue)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.8))
                            .frame(width: 120)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color.black.opacity(0.74))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(cyan.opacity(0.4), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .onTapGesture { showAngleGuide = false }
            }

            // 阶段三：构图到位 · 拍法推荐
            if camera.composition.locked && !camera.composition.shotPlans.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(AIPhotographer.byId(camera.selectedPhotographerId).initial)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.black)
                            .frame(width: 26, height: 26)
                            .background(Color(hex: AIPhotographer.byId(camera.selectedPhotographerId).accentHex))
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(AIPhotographer.byId(camera.selectedPhotographerId).name) 的 \(camera.composition.shotPlans.count) 种拍法")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Text("可以逐个试拍，多拍几种更容易出片")
                                .font(.system(size: 10.5))
                                .foregroundColor(.gray)
                        }
                        Spacer()
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 16))
                            .foregroundColor(accent)
                    }
                    HStack(spacing: 8) {
                        ForEach(Array(camera.composition.shotPlans.enumerated()), id: \.element.id) { idx, plan in
                            Button {
                                camera.applyShotPlan(plan)
                            } label: {
                                VStack(spacing: 3) {
                                    Text("\(idx == 0 ? "①" : "②") \(plan.name)")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundColor(.white)
                                    Text(String(format: "%.1fx", plan.zoom))
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(accent)
                                    Text(plan.compLabel)
                                        .font(.system(size: 9.5))
                                        .foregroundColor(.gray)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.07))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.16), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }
                .padding(12)
                .background(Color(hex: 0x0E1712).opacity(0.94))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(accent.opacity(0.5), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }

            // AI 实时滤镜推荐芯片
            if camera.composition.recommendedFilterId != camera.selectedFilterId {
                let rec = FilmPreset.byId(camera.composition.recommendedFilterId)
                HStack {
                    Spacer()
                    Button {
                        camera.selectedFilterId = rec.id
                        camera.showToast("已应用构图推荐：\(rec.name)")
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 10))
                            Text("AI 推荐")
                            Text(rec.name).fontWeight(.semibold)
                        }
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xD1FAE5))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.74))
                        .overlay(Capsule().stroke(accent.opacity(0.45), lineWidth: 1))
                        .clipShape(Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
    }

    private var hudBottom: some View {
        VStack(spacing: 8) {
            HStack {
                Spacer()
                VStack(spacing: 4) {
                    Text("EV")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.gray)
                    Slider(value: $camera.exposureEV, in: -0.6...0.6)
                        .tint(amber)
                        .frame(width: 96)
                        .rotationEffect(.degrees(-90))
                        .frame(width: 24, height: 96)
                    Text(String(format: "%+.1f", camera.exposureEV))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundColor(.gray)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 4)
                .background(Color.black.opacity(0.45))
                .clipShape(Capsule())
                .padding(.trailing, 10)
            }

            // 引导文案
            if camera.showAR {
                Text(camera.composition.angleCue)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(camera.composition.locked ? Color(hex: 0xA7F3D0) : .white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 5)
                    .background((camera.composition.locked ? accent.opacity(0.24) : Color.black.opacity(0.72)))
                    .overlay(Capsule().stroke(camera.composition.locked ? accent.opacity(0.75) : Color.white.opacity(0.14), lineWidth: 1))
                    .clipShape(Capsule())
            }

            // 主体选择提示（截图 1 / 3 交互）
            HStack(spacing: 8) {
                if let box = camera.manualSubjectBox {
                    Image(systemName: "hand.draw")
                        .font(.system(size: 13))
                        .foregroundColor(amber)
                    Text("拍照主体 · 拖动移动 / 捏合缩放")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white)
                    Button("清除") { camera.clearManualSubject() }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(amber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Capsule())
                    Text(String(format: "%.0f%%", max(box.h, sqrt(box.area)) * 100))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.gray)
                } else {
                    Image(systemName: "hand.tap")
                        .font(.system(size: 14))
                        .foregroundColor(amber)
                    Text("想重点拍什么？长按画面选择主体")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color(hex: 0x0F2E25).opacity(0.84))
            .overlay(Capsule().stroke(amber.opacity(0.35), lineWidth: 1))
            .clipShape(Capsule())

            // 物理变焦档位
            HStack(spacing: 4) {
                ForEach(zoomSteps, id: \.self) { z in
                    let active = abs(camera.zoomDisplayFactor - z) < 0.05
                    let rec = abs(camera.composition.recommendedZoom - z) < 0.05
                    Button {
                        camera.applyZoom(z)
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Text(z == 0.5 ? ".5" : "\(Int(z))")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(active ? .white : .gray)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(active ? Color.white.opacity(0.18) : Color.clear)
                                .clipShape(Capsule())
                            if rec {
                                Circle()
                                    .fill(accent)
                                    .frame(width: 4.5, height: 4.5)
                                    .offset(x: -4, y: 3)
                            }
                        }
                    }
                }
            }
            .padding(3)
            .background(Color.black.opacity(0.66))
            .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
            .clipShape(Capsule())
        }
        .padding(.bottom, 10)
    }

    // MARK: - 拍完推荐滤镜卡片
    private var recommendationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "sparkles")
                    .foregroundColor(accent)
                    .font(.system(size: 12))
                Text("拍完推荐滤镜 · \(camera.composition.scene.rawValue)构图")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button("跳过") { camera.showRecommendations = false }
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
            }
            ForEach(camera.filterRecommendations) { rec in
                let preset = FilmPreset.byId(rec.id)
                let isCurrent = rec.id == camera.selectedFilterId
                Button {
                    if let pid = camera.lastCapturedPhotoId {
                        camera.regradePhoto(id: pid, newFilterId: rec.id, saveToLibrary: true)
                        camera.showToast("已应用 \(rec.name) 并更新相册")
                    }
                    camera.showRecommendations = false
                } label: {
                    HStack(spacing: 9) {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(LinearGradient(
                                colors: [Color(hex: preset.swatchHex.0), Color(hex: preset.swatchHex.1)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ))
                            .frame(width: 26, height: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(rec.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                            Text(rec.reason)
                                .font(.system(size: 10))
                                .foregroundColor(.gray)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(isCurrent ? "当前" : "应用")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(isCurrent ? accent : .black)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(isCurrent ? accent.opacity(0.16) : accent)
                            .clipShape(Capsule())
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding(12)
        .background(Color(hex: 0x101218).opacity(0.95))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(accent.opacity(0.35), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .animation(.easeOut(duration: 0.22), value: camera.showRecommendations)
    }

    // MARK: - Bottom Control Dock
    private var controlDock: some View {
        VStack(spacing: 10) {
            // AI Photographers Row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AIPhotographer.all) { p in
                        let active = p.id == camera.selectedPhotographerId
                        Button {
                            camera.selectPhotographer(p.id)
                        } label: {
                            HStack(spacing: 7) {
                                Text(p.initial)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(.black)
                                    .frame(width: 24, height: 24)
                                    .background(Color(hex: p.accentHex))
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.white)
                                    Text(p.role)
                                        .font(.system(size: 9.5))
                                        .foregroundColor(active ? accent : .gray)
                                }
                            }
                            .padding(.leading, 6)
                            .padding(.trailing, 11)
                            .padding(.vertical, 5)
                            .background(active ? accent.opacity(0.14) : Color(hex: 0x141418))
                            .overlay(
                                Capsule().stroke(active ? accent.opacity(0.6) : Color.white.opacity(0.1), lineWidth: 1)
                            )
                            .clipShape(Capsule())
                        }
                    }
                }
                .padding(.horizontal, 14)
            }

            // Classic Film Filter Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(FilmPreset.all) { f in
                        let active = f.id == camera.selectedFilterId
                        let aiPick = f.id == camera.composition.recommendedFilterId
                        Button {
                            camera.selectedFilterId = f.id
                        } label: {
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [Color(hex: f.swatchHex.0), Color(hex: f.swatchHex.1)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 28, height: 16)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.2), lineWidth: 0.7)
                                    )
                                Text(f.name)
                                    .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                                    .foregroundColor(active ? .white : .gray)
                            }
                            .frame(minWidth: 64)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 7)
                            .background(active ? Color(hex: 0x1E1E26) : Color(hex: 0x141418))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(active ? Color.white.opacity(0.72) : Color.clear, lineWidth: 1)
                            )
                            .overlay(alignment: .topTrailing) {
                                if aiPick {
                                    Text("AI")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundColor(accent)
                                        .padding(.top, 3)
                                        .padding(.trailing, 5)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding(.horizontal, 14)
            }

            // Shutter Row
            HStack {
                Button { showAlbum = true } label: {
                    ZStack(alignment: .bottomTrailing) {
                        if let latest = camera.album.first {
                            Image(uiImage: latest.finalImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 46, height: 46)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            Text("\(camera.album.count)")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 4)
                                .background(Color.black.opacity(0.75))
                                .clipShape(Capsule())
                                .padding(3)
                        } else {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(hex: 0x1A1A22))
                                .frame(width: 46, height: 46)
                                .overlay(
                                    Text("相册")
                                        .font(.system(size: 11))
                                        .foregroundColor(.gray)
                                )
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.22), lineWidth: 1.2))
                }

                Spacer()

                Button {
                    camera.capturePhoto()
                } label: {
                    ZStack {
                        Circle()
                            .stroke(camera.composition.locked ? accent : .white, lineWidth: 3.2)
                            .frame(width: 72, height: 72)
                            .shadow(color: camera.composition.locked ? accent.opacity(0.55) : .clear, radius: 14)
                        Circle()
                            .fill(camera.composition.locked ? Color(hex: 0xECFDF5) : .white)
                            .frame(width: 58, height: 58)
                    }
                }

                Spacer()

                Button {
                    camera.flipCamera()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Color(hex: 0x141418))
                        .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 8)
        }
    }

    private func pillButton(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(active ? accent : .white)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(active ? accent.opacity(0.16) : Color.white.opacity(0.1))
                .overlay(Capsule().stroke(active ? accent.opacity(0.55) : Color.white.opacity(0.1), lineWidth: 1))
                .clipShape(Capsule())
        }
    }
}

// MARK: - Built-in Album & AI Retouch Studio Sheet
struct AlbumSheetView: View {
    @ObservedObject var camera: CameraManager
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhotoId: String?
    @State private var comparingOriginal = false

    private let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: 0x08080A).ignoresSafeArea()
                if let id = selectedPhotoId, let photo = camera.album.first(where: { $0.id == id }) {
                    studioView(photo)
                } else if camera.album.isEmpty {
                    Text("还没有照片，快去拍一张吧")
                        .foregroundColor(.gray)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(camera.album) { photo in
                                Button {
                                    selectedPhotoId = photo.id
                                } label: {
                                    ZStack(alignment: .bottomLeading) {
                                        Image(uiImage: photo.finalImage)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(height: 150)
                                            .clipped()
                                        Text("\(AIPhotographer.byId(photo.photographerId).name) · \(FilmPreset.byId(photo.filterId).name)")
                                            .font(.system(size: 9.5))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Color.black.opacity(0.72))
                                            .clipShape(RoundedRectangle(cornerRadius: 4))
                                            .padding(4)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                        .padding(12)
                    }
                }
            }
            .navigationTitle(selectedPhotoId == nil ? "内置相册 (\(camera.album.count))" : "AI 精修工作台")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if selectedPhotoId != nil {
                        Button("返回") { selectedPhotoId = nil }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func studioView(_ photo: CapturedPhoto) -> some View {
        VStack(spacing: 12) {
            ZStack(alignment: .topLeading) {
                Image(uiImage: comparingOriginal ? photo.originalImage : photo.finalImage)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .onLongPressGesture(minimumDuration: 0.05, pressing: { pressing in
                        comparingOriginal = pressing
                    }, perform: {})

                Text(comparingOriginal ? "原图（对比中）" : "长按画面对比原图")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Color(hex: 0x34D399))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.72))
                    .clipShape(Capsule())
                    .padding(10)
            }
            .frame(maxHeight: .infinity)

            HStack {
                Text("\(photo.sceneLabel) · 构图 \(photo.score)分")
                Spacer()
                Text("\(AIPhotographer.byId(photo.photographerId).name) · \(FilmPreset.byId(photo.filterId).name)")
            }
            .font(.system(size: 12))
            .foregroundColor(.gray)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FilmPreset.all) { f in
                        Button {
                            camera.regradePhoto(id: photo.id, newFilterId: f.id)
                        } label: {
                            Text(f.name)
                                .font(.system(size: 12, weight: f.id == photo.filterId ? .semibold : .regular))
                                .foregroundColor(f.id == photo.filterId ? .black : .white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(f.id == photo.filterId ? Color(hex: 0x34D399) : Color(hex: 0x1A1A22))
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    camera.saveToPhotosLibrary(photo.finalImage)
                } label: {
                    Text("再次保存到系统相册")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: 0x34D399))
                        .clipShape(Capsule())
                }

                Button(role: .destructive) {
                    camera.album.removeAll { $0.id == photo.id }
                    selectedPhotoId = nil
                } label: {
                    Text("删除")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.red)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(Color(hex: 0x1A1A22))
                        .clipShape(Capsule())
                }
            }
        }
        .padding(14)
    }
}

// MARK: - Settings Sheet
struct SettingsSheetView: View {
    @ObservedObject var camera: CameraManager
    @Binding var showAngleGuide: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("拍摄与直出") {
                    Toggle("拍完自动 AI 摄影师精修", isOn: $camera.autoRetouch)
                    Toggle("自动添加轻量胶片水印（默认关闭）", isOn: $camera.enableWatermark)
                }
                Section("构图与识别") {
                    Toggle("自动缩放优化构图", isOn: $camera.autoZoomEnabled)
                    Toggle("显示拍照角度引导卡片", isOn: $showAngleGuide)
                    Toggle("显示三分构图参考网格", isOn: $camera.showGrid)
                    Toggle("显示 AR 圆环与准星", isOn: $camera.showAR)
                    Toggle("绿圈锁定与快门触觉震动", isOn: $camera.enableHaptics)
                }
                Section("关于") {
                    Text("Doka Free · 纯本地运行 · 无订阅无内购\nVision 人像/人物/动物/风景识别、美食构图、主体点选、距离建议、进框式构图引导与 19 款胶片滤镜渲染均在 iPhone 本地完成。")
                        .font(.footnote)
                        .foregroundColor(.gray)
                }
            }
            .onChange(of: camera.autoRetouch) { _ in camera.savePrefs() }
            .onChange(of: camera.autoZoomEnabled) { _ in camera.savePrefs() }
            .onChange(of: camera.enableWatermark) { _ in camera.savePrefs() }
            .onChange(of: camera.showGrid) { _ in camera.savePrefs() }
            .onChange(of: camera.showAR) { _ in camera.savePrefs() }
            .onChange(of: camera.enableHaptics) { _ in camera.savePrefs() }
            .navigationTitle("拍照设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
