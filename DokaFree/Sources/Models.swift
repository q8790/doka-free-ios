import Foundation

public struct FilmParams: Equatable, Sendable {
    public var exposure: Double
    public var contrast: Double
    public var saturation: Double
    public var warmth: Double      // Kelvin offset normalized (-0.3..0.3)
    public var tint: Double        // Magenta/green offset (-0.2..0.2)
    public var fade: Double        // Shadow lift (0..0.1)
    public var grain: Double       // Organic grain intensity (0..0.12)
    public var vignette: Double    // Lens vignette (0..0.5)
    public var halation: Double    // Highlight bloom (0..0.35)
    public var mono: Bool
    public var shadowRGB: (Double, Double, Double)
    public var highlightRGB: (Double, Double, Double)

    public static func == (lhs: FilmParams, rhs: FilmParams) -> Bool {
        lhs.exposure == rhs.exposure &&
        lhs.contrast == rhs.contrast &&
        lhs.saturation == rhs.saturation &&
        lhs.warmth == rhs.warmth &&
        lhs.mono == rhs.mono
    }
}

public struct FilmPreset: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let tag: String
    public let swatchHex: (UInt32, UInt32)
    public let params: FilmParams

    public static let all: [FilmPreset] = [
        FilmPreset(
            id: "doka_portrait", name: "Doka 人像", tag: "清透肤色",
            swatchHex: (0xF3D5C0, 0xC89680),
            params: FilmParams(
                exposure: 0.14, contrast: 1.04, saturation: 0.96, warmth: 0.08, tint: 0.03,
                fade: 0.025, grain: 0.025, vignette: 0.18, halation: 0.14, mono: false,
                shadowRGB: (0.015, 0.01, 0.03), highlightRGB: (0.04, 0.025, 0.01)
            )
        ),
        FilmPreset(
            id: "kodak_portra", name: "Kodak 400", tag: "暖调胶片",
            swatchHex: (0xE7C294, 0x9F6B49),
            params: FilmParams(
                exposure: 0.10, contrast: 1.07, saturation: 0.94, warmth: 0.14, tint: 0.02,
                fade: 0.045, grain: 0.045, vignette: 0.24, halation: 0.12, mono: false,
                shadowRGB: (0.02, 0.02, 0.01), highlightRGB: (0.06, 0.04, 0.01)
            )
        ),
        FilmPreset(
            id: "fuji_chrome", name: "Fuji CC", tag: "经典正片",
            swatchHex: (0x648C8A, 0x2D444D),
            params: FilmParams(
                exposure: 0.0, contrast: 1.14, saturation: 0.84, warmth: -0.05, tint: -0.02,
                fade: 0.03, grain: 0.04, vignette: 0.26, halation: 0.06, mono: false,
                shadowRGB: (0.0, 0.03, 0.04), highlightRGB: (0.025, 0.02, 0.01)
            )
        ),
        FilmPreset(
            id: "fuji_neg", name: "Fuji NC", tag: "街头负片",
            swatchHex: (0x52796F, 0xB56576),
            params: FilmParams(
                exposure: -0.05, contrast: 1.18, saturation: 0.92, warmth: -0.02, tint: 0.05,
                fade: 0.035, grain: 0.06, vignette: 0.30, halation: 0.09, mono: false,
                shadowRGB: (0.0, 0.04, 0.035), highlightRGB: (0.05, 0.02, 0.02)
            )
        ),
        FilmPreset(
            id: "agfa_vista", name: "Agfa 400", tag: "通透日系",
            swatchHex: (0x74B9D8, 0xF2B880),
            params: FilmParams(
                exposure: 0.16, contrast: 1.06, saturation: 1.08, warmth: -0.06, tint: 0.03,
                fade: 0.04, grain: 0.04, vignette: 0.16, halation: 0.10, mono: false,
                shadowRGB: (0.01, 0.02, 0.05), highlightRGB: (0.035, 0.03, 0.015)
            )
        ),
        FilmPreset(
            id: "kodak_gold", name: "Gold 200", tag: "落日复古",
            swatchHex: (0xF4A261, 0x7F4F24),
            params: FilmParams(
                exposure: 0.06, contrast: 1.11, saturation: 1.05, warmth: 0.22, tint: -0.01,
                fade: 0.045, grain: 0.055, vignette: 0.26, halation: 0.16, mono: false,
                shadowRGB: (0.03, 0.015, 0.0), highlightRGB: (0.08, 0.05, 0.0)
            )
        ),
        FilmPreset(
            id: "cinestill_800t", name: "Cine 800T", tag: "电影夜景",
            swatchHex: (0x2B6CB0, 0xE53E3E),
            params: FilmParams(
                exposure: 0.04, contrast: 1.16, saturation: 1.04, warmth: -0.18, tint: 0.04,
                fade: 0.025, grain: 0.065, vignette: 0.32, halation: 0.28, mono: false,
                shadowRGB: (0.0, 0.04, 0.075), highlightRGB: (0.08, 0.02, 0.01)
            )
        ),
        FilmPreset(
            id: "ilford_hp5", name: "HP5 黑白", tag: "纪实银盐",
            swatchHex: (0xD4D4D8, 0x18181B),
            params: FilmParams(
                exposure: 0.04, contrast: 1.24, saturation: 0.0, warmth: 0.0, tint: 0.0,
                fade: 0.045, grain: 0.075, vignette: 0.34, halation: 0.06, mono: true,
                shadowRGB: (0.01, 0.01, 0.01), highlightRGB: (0.02, 0.02, 0.018)
            )
        ),
        FilmPreset(
            id: "leica_m", name: "Leica M", tag: "德味浓郁",
            swatchHex: (0x8C9BAB, 0x2E3440),
            params: FilmParams(
                exposure: 0.0, contrast: 1.22, saturation: 0.86, warmth: -0.06, tint: -0.03,
                fade: 0.015, grain: 0.05, vignette: 0.34, halation: 0.05, mono: false,
                shadowRGB: (0.0, 0.02, 0.045), highlightRGB: (0.015, 0.01, 0.0)
            )
        ),
        FilmPreset(
            id: "kodak_portra800", name: "Portra 800", tag: "暖调厚润",
            swatchHex: (0xE8B48F, 0x8A5A3C),
            params: FilmParams(
                exposure: 0.08, contrast: 1.10, saturation: 1.0, warmth: 0.17, tint: 0.04,
                fade: 0.05, grain: 0.07, vignette: 0.24, halation: 0.14, mono: false,
                shadowRGB: (0.025, 0.018, 0.008), highlightRGB: (0.07, 0.045, 0.015)
            )
        ),
        FilmPreset(
            id: "fuji_velvia", name: "Velvia 50", tag: "风景浓艳",
            swatchHex: (0x2F9E6E, 0x1D3557),
            params: FilmParams(
                exposure: 0.0, contrast: 1.24, saturation: 1.22, warmth: 0.02, tint: -0.01,
                fade: 0.01, grain: 0.03, vignette: 0.22, halation: 0.04, mono: false,
                shadowRGB: (0.0, 0.02, 0.02), highlightRGB: (0.02, 0.03, 0.01)
            )
        ),
        FilmPreset(
            id: "fuji_provia", name: "Provia 100", tag: "清丽正片",
            swatchHex: (0xA8DADC, 0x457B9D),
            params: FilmParams(
                exposure: 0.06, contrast: 1.12, saturation: 1.02, warmth: -0.03, tint: 0.0,
                fade: 0.02, grain: 0.025, vignette: 0.18, halation: 0.05, mono: false,
                shadowRGB: (0.005, 0.015, 0.025), highlightRGB: (0.02, 0.025, 0.02)
            )
        ),
        FilmPreset(
            id: "kodachrome", name: "Kodachrome 64", tag: "时代色彩",
            swatchHex: (0xD95D39, 0x3D405B),
            params: FilmParams(
                exposure: 0.02, contrast: 1.18, saturation: 0.92, warmth: 0.06, tint: 0.01,
                fade: 0.02, grain: 0.045, vignette: 0.28, halation: 0.07, mono: false,
                shadowRGB: (0.015, 0.01, 0.02), highlightRGB: (0.05, 0.035, 0.015)
            )
        ),
        FilmPreset(
            id: "trix", name: "Tri-X 400", tag: "高反黑白",
            swatchHex: (0xEDEDED, 0x0A0A0A),
            params: FilmParams(
                exposure: 0.05, contrast: 1.30, saturation: 0.0, warmth: 0.0, tint: 0.0,
                fade: 0.03, grain: 0.09, vignette: 0.30, halation: 0.05, mono: true,
                shadowRGB: (0.008, 0.008, 0.008), highlightRGB: (0.02, 0.02, 0.02)
            )
        ),
        FilmPreset(
            id: "polaroid_600", name: "Polaroid 600", tag: "拍立得",
            swatchHex: (0xF4E1D2, 0x7A9E9F),
            params: FilmParams(
                exposure: 0.18, contrast: 0.94, saturation: 0.82, warmth: 0.10, tint: 0.06,
                fade: 0.09, grain: 0.05, vignette: 0.36, halation: 0.18, mono: false,
                shadowRGB: (0.04, 0.035, 0.03), highlightRGB: (0.06, 0.05, 0.04)
            )
        ),
        FilmPreset(
            id: "superia", name: "Superia 400", tag: "日系日常",
            swatchHex: (0xBEE3DB, 0xF6BD60),
            params: FilmParams(
                exposure: 0.10, contrast: 1.05, saturation: 1.04, warmth: 0.03, tint: 0.04,
                fade: 0.035, grain: 0.05, vignette: 0.20, halation: 0.08, mono: false,
                shadowRGB: (0.01, 0.02, 0.02), highlightRGB: (0.04, 0.035, 0.02)
            )
        ),
        FilmPreset(
            id: "ektar", name: "Ektar 100", tag: "细腻风光",
            swatchHex: (0xE76F51, 0x2A9D8F),
            params: FilmParams(
                exposure: 0.04, contrast: 1.16, saturation: 1.14, warmth: 0.01, tint: 0.0,
                fade: 0.015, grain: 0.02, vignette: 0.16, halation: 0.05, mono: false,
                shadowRGB: (0.005, 0.008, 0.012), highlightRGB: (0.03, 0.03, 0.02)
            )
        ),
        FilmPreset(
            id: "lomo", name: "Lomo 复古", tag: "暗角玩具",
            swatchHex: (0xFFB703, 0x623005),
            params: FilmParams(
                exposure: 0.06, contrast: 1.20, saturation: 1.18, warmth: 0.12, tint: 0.05,
                fade: 0.03, grain: 0.07, vignette: 0.48, halation: 0.15, mono: false,
                shadowRGB: (0.03, 0.01, 0.0), highlightRGB: (0.08, 0.055, 0.0)
            )
        ),
        FilmPreset(
            id: "natural", name: "原图直出", tag: "真实还原",
            swatchHex: (0xE5E7EB, 0x6B7280),
            params: FilmParams(
                exposure: 0.0, contrast: 1.0, saturation: 1.0, warmth: 0.0, tint: 0.0,
                fade: 0.0, grain: 0.0, vignette: 0.0, halation: 0.0, mono: false,
                shadowRGB: (0, 0, 0), highlightRGB: (0, 0, 0)
            )
        )
    ]

    public static func byId(_ id: String) -> FilmPreset {
        all.first { $0.id == id } ?? all[0]
    }
}

public struct RetouchRecipe: Sendable {
    public let exposureBias: Double
    public let contrastBoost: Double
    public let saturationBoost: Double
    public let warmthBias: Double
    public let halationBoost: Double
}

public struct AIPhotographer: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let role: String
    public let initial: String
    public let accentHex: UInt32
    public let defaultFilterId: String
    public let preferredZoom: Double
    public let retouch: RetouchRecipe

    public static let all: [AIPhotographer] = [
        AIPhotographer(
            id: "romy", name: "Romy", role: "AI 人像", initial: "R", accentHex: 0xF5B895,
            defaultFilterId: "doka_portrait", preferredZoom: 2.0,
            retouch: RetouchRecipe(exposureBias: 0.12, contrastBoost: 0.04, saturationBoost: -0.02, warmthBias: 0.04, halationBoost: 0.06)
        ),
        AIPhotographer(
            id: "nick", name: "Nick", role: "AI 风景", initial: "N", accentHex: 0x6EE7B7,
            defaultFilterId: "fuji_chrome", preferredZoom: 1.0,
            retouch: RetouchRecipe(exposureBias: 0.0, contrastBoost: 0.10, saturationBoost: 0.06, warmthBias: 0.01, halationBoost: 0.02)
        ),
        AIPhotographer(
            id: "mina", name: "Mina", role: "美食静物", initial: "M", accentHex: 0xFCD34D,
            defaultFilterId: "kodak_gold", preferredZoom: 2.0,
            retouch: RetouchRecipe(exposureBias: 0.08, contrastBoost: 0.08, saturationBoost: 0.08, warmthBias: 0.07, halationBoost: 0.04)
        ),
        AIPhotographer(
            id: "koji", name: "Koji", role: "扫街人文", initial: "K", accentHex: 0x93C5FD,
            defaultFilterId: "fuji_neg", preferredZoom: 1.0,
            retouch: RetouchRecipe(exposureBias: -0.04, contrastBoost: 0.14, saturationBoost: -0.04, warmthBias: -0.02, halationBoost: 0.05)
        )
    ]

    public static func byId(_ id: String) -> AIPhotographer {
        all.first { $0.id == id } ?? all[0]
    }
}

public enum AspectRatioMode: String, CaseIterable, Sendable {
    case threeFour = "3:4"
    case fourThree = "4:3"
    case square = "1:1"
    case sixteenNine = "16:9"

    public var widthOverHeight: Double {
        switch self {
        case .threeFour: return 3.0 / 4.0
        case .fourThree: return 4.0 / 3.0
        case .square: return 1.0
        case .sixteenNine: return 9.0 / 16.0
        }
    }

    public func next() -> AspectRatioMode {
        let items = Self.allCases
        guard let idx = items.firstIndex(of: self) else { return .threeFour }
        return items[(idx + 1) % items.count]
    }
}

// MARK: - Composition Mode (手动切换构图模式)

public enum CompositionMode: String, CaseIterable, Identifiable, Sendable {
    case auto = "自动识别构图"
    case landscape = "适用于风景构图"
    case portrait = "适用于人像构图"
    case food = "适用于美食构图"
    case animal = "适用于动物构图"
    case free = "自由构图"

    public var id: String { rawValue }

    public var menuTitle: String {
        switch self {
        case .auto: return "自动识别构图"
        case .landscape: return "适用于风景构图"
        case .portrait: return "适用于人像构图"
        case .food: return "适用于美食构图"
        case .animal: return "适用于动物构图"
        case .free: return "自由构图"
        }
    }

    public var sceneHint: String {
        switch self {
        case .auto: return "自动"
        case .landscape: return "风景"
        case .portrait: return "人像"
        case .food: return "美食"
        case .animal: return "动物"
        case .free: return "自由"
        }
    }
}

public enum SceneKind: String, Sendable {
    case portrait = "人像"
    case landscape = "风景"
    case food = "美食"
    case animal = "动物"
    case street = "街拍"
    case night = "夜景"
    case still = "静物"
}

public struct NormalizedPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// 归一化主体框，坐标系为左上角原点（x/y 0..1，宽高 0..1）
public struct SubjectBox: Equatable, Sendable {
    public var cx: Double
    public var cy: Double
    public var w: Double
    public var h: Double
    public var kind: String       // face / person / object / manual
    public var label: String
    public var manual: Bool
    public var priority: Double
    public var rawId: String? = nil   // 对应 Vision 原始框的跟踪标识

    public init(cx: Double, cy: Double, w: Double, h: Double,
                kind: String, label: String, manual: Bool = false, priority: Double = 0) {
        self.cx = cx
        self.cy = cy
        self.w = w
        self.h = h
        self.kind = kind
        self.label = label
        self.manual = manual
        self.priority = priority
    }

    public var area: Double { max(0.001, min(1.0, w * h)) }

    public func contains(_ p: NormalizedPoint) -> Bool {
        abs(p.x - cx) <= max(0.06, w * 0.5 + 0.04) &&
        abs(p.y - cy) <= max(0.06, h * 0.5 + 0.04)
    }

    public func clamped() -> SubjectBox {
        var b = self
        b.w = min(0.96, max(0.06, b.w))
        b.h = min(0.96, max(0.06, b.h))
        b.cx = min(1.0 - b.w * 0.5, max(b.w * 0.5, b.cx))
        b.cy = min(1.0 - b.h * 0.5, max(b.h * 0.5, b.cy))
        return b
    }
}

/// 画面色彩与几何统计，供构图与滤镜推荐共用
public struct PhotoStats: Equatable, Sendable {
    public var meanL: Double = 0.45
    public var meanWarm: Double = 0
    public var contrast: Double = 0.18
    public var upperSkyRatio: Double = 0
    public var upperBrightRatio: Double = 0
    public var skinRatio: Double = 0
    public var greenRatio: Double = 0
    public var blueRatio: Double = 0
    public var horizonY: Double? = nil

    public init() {}
}

public struct CompositionInput: Sendable {
    public var photographerId: String
    public var subject: NormalizedPoint
    public var subjectFillRatio: Double
    public var hasFace: Bool
    public var tiltDeg: Double
    public var meanLuminance: Double
    public var meanWarmth: Double
    public var upperSkyRatio: Double

    // 新增能力（均有默认值，保持既有调用兼容）
    public var mode: CompositionMode = .auto
    public var subjectBox: SubjectBox? = nil
    public var stats: PhotoStats = PhotoStats()
    public var manualLocked: Bool = false
    public var currentZoom: Double = 1.0
    public var autoZoomEnabled: Bool = true

    public init(
        photographerId: String,
        subject: NormalizedPoint,
        subjectFillRatio: Double,
        hasFace: Bool,
        tiltDeg: Double,
        meanLuminance: Double,
        meanWarmth: Double,
        upperSkyRatio: Double = 0,
        mode: CompositionMode = .auto,
        subjectBox: SubjectBox? = nil,
        stats: PhotoStats = PhotoStats(),
        manualLocked: Bool = false,
        currentZoom: Double = 1.0,
        autoZoomEnabled: Bool = true
    ) {
        self.photographerId = photographerId
        self.subject = subject
        self.subjectFillRatio = subjectFillRatio
        self.hasFace = hasFace
        self.tiltDeg = tiltDeg
        self.meanLuminance = meanLuminance
        self.meanWarmth = meanWarmth
        self.upperSkyRatio = upperSkyRatio
        self.mode = mode
        self.subjectBox = subjectBox
        self.stats = stats
        self.manualLocked = manualLocked
        self.currentZoom = currentZoom
        self.autoZoomEnabled = autoZoomEnabled
    }
}

/// 距离建议（对齐 Doka：再退一点 / 距离合适 / 可以近一点 + 最近最远建议距离）
public struct DistanceAdvice: Equatable, Sendable {
    public var status: String        // 再退一点 / 距离合适 / 可以近一点
    public var badge: String         // 需后退 / 距离合适 / 可近一点
    public var detail: String        // 补充说明
    public var estMeters: Double     // 估算当前距离
    public var minMeters: Double     // 最近建议距离
    public var maxMeters: Double     // 最远建议距离
    public var progress: Double      // 0=太近 1=太远

    public init(status: String, badge: String, detail: String,
                estMeters: Double, minMeters: Double, maxMeters: Double, progress: Double) {
        self.status = status
        self.badge = badge
        self.detail = detail
        self.estMeters = estMeters
        self.minMeters = minMeters
        self.maxMeters = maxMeters
        self.progress = progress
    }
}

/// 拍法推荐（对齐 Doka：① 全身 1.4x · 右三分法 ② 七分身 2.2x · 中心构图）
public struct ShotPlan: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String          // 全身 / 七分身 / 半身 / 特写 / 广角…
    public var zoom: Double
    public var compLabel: String     // 右三分法 / 中心构图 / 三分法…

    public init(id: String, name: String, zoom: Double, compLabel: String) {
        self.id = id
        self.name = name
        self.zoom = zoom
        self.compLabel = compLabel
    }
}

public struct CompositionState: Equatable, Sendable {
    public var mode: CompositionMode
    public var scene: SceneKind
    public var subject: NormalizedPoint
    public var subjectBox: SubjectBox?
    public var subjectFillRatio: Double
    public var target: NormalizedPoint          // 彩色目标圆环位置
    public var tiltDeg: Double
    public var levelOk: Bool
    public var score: Int
    public var locked: Bool
    public var cue: String
    public var angleCue: String                 // 拍照角度引导短句
    public var angleDelta: NormalizedPoint      // 准星 -> 圆环的方向向量
    public var recommendedZoom: Double
    public var autoZoomTarget: Double?          // 自动缩放建议倍率
    public var recommendedFilterId: String
    public var horizonY: Double?
    public var detectionSource: String
    // 进框式构图引导（新增，均有默认值保持兼容）
    public var targetFrame: SubjectBox? = nil   // 青色目标框
    public var alignProgress: Double = 0        // 0..1 进框进度
    public var distanceAdvice: DistanceAdvice? = nil
    public var shotPlans: [ShotPlan] = []

    public static let initial = CompositionState(
        mode: .auto,
        scene: .still,
        subject: NormalizedPoint(x: 0.5, y: 0.5),
        subjectBox: nil,
        subjectFillRatio: 0.38,
        target: NormalizedPoint(x: 0.5, y: 0.35),
        tiltDeg: 0,
        levelOk: true,
        score: 72,
        locked: false,
        cue: "正在扫描画面构图…",
        angleCue: "正在识别主体…",
        angleDelta: NormalizedPoint(x: 0, y: 0),
        recommendedZoom: 1.0,
        autoZoomTarget: nil,
        recommendedFilterId: "doka_portrait",
        horizonY: nil,
        detectionSource: "扫描中"
    )
}

public struct FilterRecommendation: Identifiable, Equatable, Sendable {
    public let id: String          // FilterPreset id
    public let name: String
    public let reason: String
    public let score: Double

    public init(id: String, name: String, reason: String, score: Double) {
        self.id = id
        self.name = name
        self.reason = reason
        self.score = score
    }
}

public enum CompositionSolver {
    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }

    public static func evaluate(_ input: CompositionInput) -> CompositionState {
        let stats = input.stats
        let skyRatio = max(input.upperSkyRatio, stats.upperSkyRatio)
        let hasPerson = input.hasFace || input.subjectBox?.kind == "face" || input.subjectBox?.kind == "person"

        // 1. 场景识别：手动模式优先；自动模式以 Vision 人像/人体/动物 + 天空/地平线为准
        let scene: SceneKind
        switch input.mode {
        case .landscape:
            scene = .landscape
        case .portrait:
            scene = .portrait
        case .food:
            scene = .food
        case .animal:
            scene = .animal
        case .free:
            scene = .still
        case .auto:
            if input.meanLuminance < 0.14 {
                scene = .night
            } else if hasPerson {
                scene = .portrait
            } else if input.subjectBox?.kind == "animal" {
                scene = .animal
            } else if skyRatio > 0.14 || stats.horizonY != nil {
                scene = .landscape
            } else if input.meanLuminance < 0.24 {
                scene = .night
            } else if input.meanWarmth > 0.08 && input.subjectFillRatio > 0.24 && input.subjectFillRatio < 0.72 {
                scene = .food
            } else if input.photographerId == "koji" {
                scene = .street
            } else {
                scene = .still
            }
        }

        // 2. 构图目标点与青色目标框尺寸
        let target = chooseTarget(
            mode: input.mode,
            photographerId: input.photographerId,
            scene: scene,
            subject: input.subject,
            horizonY: stats.horizonY
        )
        let frameSize = idealFrameSize(for: scene)
        let targetFrame = SubjectBox(
            cx: target.x, cy: target.y,
            w: frameSize.w, h: frameSize.h,
            kind: "target", label: "构图框"
        )
        let dx = target.x - input.subject.x
        let dy = target.y - input.subject.y
        let dist = hypot(dx, dy)

        // 3. 进框式对齐判定：主体中心靠近目标框中心 + 主体大小接近目标框
        let centerScore = clamp(1.0 - dist / 0.13, 0, 1)
        let sizeScore: Double
        let sizeRatio: Double
        if let box = input.subjectBox {
            sizeRatio = max(0.1, box.h / frameSize.h)
            sizeScore = clamp(1.0 - abs(sizeRatio - 1.0) / 0.55, 0, 1)
        } else {
            let idealFill = idealFillRatio(for: scene)
            sizeRatio = input.subjectFillRatio / max(0.05, idealFill * frameSize.h * 2.2)
            sizeScore = clamp(1.0 - abs(input.subjectFillRatio - idealFill) / 0.5, 0, 1)
        }
        let alignProgress = clamp(0.62 * centerScore + 0.38 * sizeScore, 0, 1)
        let levelOk = abs(input.tiltDeg) <= 2.5
        let aligned = alignProgress >= 0.86
        let locked = input.mode != .free && aligned && levelOk

        // 4. 评分：进框进度 + 水平
        let levelBonus = levelOk ? 5.0 : 0.0
        let score = Int(clamp(18 + alignProgress * 77 + levelBonus, 15, 100).rounded())

        // 5. 文字引导（移动手机让主体进框，不再依赖转手腕）
        let angleCue: String
        if locked {
            angleCue = "构图到位 · 按下快门"
        } else if abs(input.tiltDeg) > 3.2 {
            angleCue = input.tiltDeg > 0 ? "手机向左倾斜过大，向右调平" : "手机向右倾斜过大，向左调平"
        } else if centerScore < 0.94 {
            if abs(dx) >= abs(dy) {
                angleCue = dx > 0 ? "主体偏左 · 手机向左平移" : "主体偏右 · 手机向右平移"
            } else {
                angleCue = dy > 0 ? "主体偏上 · 手机向上平移" : "主体偏下 · 手机向下平移"
            }
        } else if sizeScore < 0.9 {
            angleCue = sizeRatio > 1.0 ? "主体偏大 · 后退或缩小变焦" : "主体偏小 · 靠近或开启自动缩放"
        } else {
            angleCue = "移动手机 · 让主体进入青色框"
        }

        let cue: String
        if locked {
            cue = "构图完美 · 按下快门"
        } else if abs(input.tiltDeg) > 3.2 {
            cue = input.tiltDeg > 0 ? "逆时针调平手机" : "顺时针调平手机"
        } else if centerScore < 0.94 {
            cue = "移动手机，让主体对准青色构图框"
        } else if sizeScore < 0.9 {
            cue = sizeRatio > 1.0 ? "主体偏大，后退一点更从容" : "主体偏小，靠近一点更突出"
        } else {
            cue = "保持稳定，主体即将进入构图框"
        }

        // 6. 推荐变焦 & AI 主体自动缩放
        let recommendedZoom = chooseZoom(
            mode: input.mode,
            scene: scene,
            photographerId: input.photographerId,
            fillRatio: input.subjectFillRatio,
            skyRatio: skyRatio,
            manualBox: input.manualLocked ? input.subjectBox : nil
        )

        var autoZoomTarget: Double? = nil
        if input.autoZoomEnabled && input.mode != .free && !locked {
            let desiredFill: Double
            if input.manualLocked, let box = input.subjectBox {
                desiredFill = clamp(max(box.h, sqrt(box.area)), 0.18, 0.52)
            } else {
                switch scene {
                case .portrait: desiredFill = 0.34
                case .animal: desiredFill = 0.30
                case .food: desiredFill = 0.36
                case .still, .street, .night: desiredFill = 0.30
                case .landscape: desiredFill = 0.0   // 风景保留广角
                }
            }
            if desiredFill > 0.01 {
                let currentFill = max(0.06, input.subjectFillRatio)
                let raw = input.currentZoom * sqrt(desiredFill / currentFill)
                let clamped = clamp(raw, 0.5, 3.0)
                let ratio = clamped / max(0.1, input.currentZoom)
                if ratio > 1.22 || ratio < 0.82 {
                    autoZoomTarget = clamped
                }
            }
        }

        // 7. 距离建议（人像 / 动物 / 美食，主体框可见时）
        var advice: DistanceAdvice? = nil
        if scene == .portrait || scene == .animal || scene == .food {
            let ideal = idealFillRatio(for: scene)
            let fill = max(0.08, input.subjectFillRatio)
            let base: Double
            let label: String
            switch scene {
            case .portrait: base = 1.05; label = "人物"
            case .animal: base = 0.85; label = "动物"
            default: base = 0.36; label = "美食"
            }
            let est = base / fill
            let idealEst = base / ideal
            let minM = idealEst * 0.70
            let maxM = idealEst * 1.60
            let status: String
            let badge: String
            let detail: String
            if fill > ideal * 1.20 {
                status = "再退一点"
                badge = "需后退"
                detail = "约\(String(format: "%.1f", est))米 · 给\(label)周围多留些空间，能准备更多拍法"
            } else if fill < ideal * 0.80 {
                status = "可以近一点"
                badge = "可近一点"
                detail = "约\(String(format: "%.1f", est))米 · 靠近一些，\(label)会更突出"
            } else {
                status = "距离合适"
                badge = "距离合适"
                detail = "约\(String(format: "%.1f", est))米 · 可继续后退，\(label)会更完整"
            }
            advice = DistanceAdvice(
                status: status, badge: badge, detail: detail,
                estMeters: est, minMeters: minM, maxMeters: maxM,
                progress: clamp((est - minM) / max(0.01, maxM - minM), 0, 1)
            )
        }

        // 8. 拍法推荐（对齐后逐个试拍）
        let plans = shotPlans(for: scene)

        // 9. 实时推荐滤镜
        let recFilter = FilterRecommender.pickLiveFilter(
            scene: scene,
            stats: stats,
            photographerId: input.photographerId,
            meanLuminance: input.meanLuminance,
            meanWarmth: input.meanWarmth
        )

        let source: String
        if input.manualLocked { source = "手动主体" }
        else if input.subjectBox?.kind == "face" { source = "Vision 人像" }
        else if input.subjectBox?.kind == "person" { source = "Vision 人物" }
        else if input.subjectBox?.kind == "animal" { source = "Vision 动物" }
        else if input.subjectBox?.kind == "object" { source = "Vision 主体" }
        else { source = "本地识别" }

        var state = CompositionState(
            mode: input.mode,
            scene: scene,
            subject: NormalizedPoint(x: clamp(input.subject.x, 0.06, 0.94), y: clamp(input.subject.y, 0.06, 0.94)),
            subjectBox: input.subjectBox?.clamped(),
            subjectFillRatio: input.subjectFillRatio,
            target: target,
            tiltDeg: (input.tiltDeg * 10).rounded() / 10,
            levelOk: levelOk,
            score: score,
            locked: locked,
            cue: cue,
            angleCue: angleCue,
            angleDelta: NormalizedPoint(x: dx, y: dy),
            recommendedZoom: recommendedZoom,
            autoZoomTarget: autoZoomTarget,
            recommendedFilterId: recFilter,
            horizonY: stats.horizonY,
            detectionSource: source
        )
        state.targetFrame = targetFrame
        state.alignProgress = alignProgress
        state.distanceAdvice = advice
        state.shotPlans = plans
        return state
    }

    /// 各场景构图框理想尺寸（归一化宽高）
    private static func idealFrameSize(for scene: SceneKind) -> (w: Double, h: Double) {
        switch scene {
        case .portrait: return (0.46, 0.62)
        case .animal: return (0.54, 0.54)
        case .food: return (0.54, 0.54)
        case .landscape: return (0.74, 0.34)
        case .street: return (0.44, 0.48)
        case .night: return (0.44, 0.48)
        case .still: return (0.46, 0.46)
        }
    }

    private static func idealFillRatio(for scene: SceneKind) -> Double {
        switch scene {
        case .portrait: return 0.40
        case .animal: return 0.38
        case .food: return 0.48
        case .street, .night: return 0.32
        case .still: return 0.38
        case .landscape: return 0.55
        }
    }

    /// 场景拍法推荐（与 Doka「N 种拍法」一致）
    private static func shotPlans(for scene: SceneKind) -> [ShotPlan] {
        switch scene {
        case .portrait:
            return [
                ShotPlan(id: "p_full", name: "全身", zoom: 1.4, compLabel: "右三分法"),
                ShotPlan(id: "p_seven", name: "七分身", zoom: 2.2, compLabel: "中心构图")
            ]
        case .animal:
            return [
                ShotPlan(id: "a_close", name: "特写", zoom: 2.2, compLabel: "三分法"),
                ShotPlan(id: "a_half", name: "半身", zoom: 1.4, compLabel: "中心构图")
            ]
        case .food:
            return [
                ShotPlan(id: "f_top", name: "45° 俯拍", zoom: 1.5, compLabel: "中心构图"),
                ShotPlan(id: "f_close", name: "平拍特写", zoom: 2.2, compLabel: "中心构图")
            ]
        case .landscape:
            return [
                ShotPlan(id: "l_wide", name: "广角三分", zoom: 1.0, compLabel: "三分地平线"),
                ShotPlan(id: "l_tele", name: "长焦压缩", zoom: 2.0, compLabel: "居中构图")
            ]
        case .street:
            return [
                ShotPlan(id: "s_env", name: "环境人景", zoom: 1.0, compLabel: "三分法"),
                ShotPlan(id: "s_close", name: "人文特写", zoom: 2.0, compLabel: "中心构图")
            ]
        case .night:
            return [
                ShotPlan(id: "n_amb", name: "夜景氛围", zoom: 1.0, compLabel: "三分法"),
                ShotPlan(id: "n_light", name: "灯光特写", zoom: 2.0, compLabel: "中心构图")
            ]
        case .still:
            return [
                ShotPlan(id: "st_c", name: "中心静物", zoom: 1.5, compLabel: "中心构图"),
                ShotPlan(id: "st_flat", name: "俯拍平铺", zoom: 1.8, compLabel: "居中构图")
            ]
        }
    }

    private static func chooseTarget(
        mode: CompositionMode,
        photographerId: String,
        scene: SceneKind,
        subject: NormalizedPoint,
        horizonY: Double?
    ) -> NormalizedPoint {
        if mode == .portrait || photographerId == "romy" || scene == .portrait {
            let tx = subject.x < 0.45 ? (1.0 / 3.0) : (subject.x > 0.55 ? (2.0 / 3.0) : 0.5)
            return NormalizedPoint(x: tx, y: 0.35)
        }
        if scene == .animal || mode == .animal {
            let tx = subject.x < 0.42 ? (1.0 / 3.0) : (subject.x > 0.58 ? (2.0 / 3.0) : 0.5)
            return NormalizedPoint(x: tx, y: 0.42)
        }
        if mode == .landscape || photographerId == "nick" || scene == .landscape {
            let ty: Double
            if let h = horizonY {
                // 地平线目标：优先落在上三分线，若当前已接近下三分线则保持下三分线
                ty = h > 0.56 ? (2.0 / 3.0) : (1.0 / 3.0)
            } else {
                ty = subject.y < 0.5 ? (1.0 / 3.0) : (2.0 / 3.0)
            }
            return NormalizedPoint(x: 0.5, y: ty)
        }
        if scene == .food || photographerId == "mina" {
            return NormalizedPoint(x: 0.5, y: 0.48)
        }
        let candidates = [
            NormalizedPoint(x: 1.0 / 3.0, y: 1.0 / 3.0),
            NormalizedPoint(x: 2.0 / 3.0, y: 1.0 / 3.0),
            NormalizedPoint(x: 1.0 / 3.0, y: 2.0 / 3.0),
            NormalizedPoint(x: 2.0 / 3.0, y: 2.0 / 3.0)
        ]
        return candidates.min { hypot($0.x - subject.x, $0.y - subject.y) < hypot($1.x - subject.x, $1.y - subject.y) } ?? candidates[0]
    }

    private static func chooseZoom(
        mode: CompositionMode,
        scene: SceneKind,
        photographerId: String,
        fillRatio: Double,
        skyRatio: Double,
        manualBox: SubjectBox?
    ) -> Double {
        if let box = manualBox {
            let desired = clamp(max(box.h, sqrt(box.area)), 0.20, 0.50)
            let raw = sqrt(desired / max(0.06, fillRatio))
            return clamp(raw, 0.5, 3.0)
        }
        if mode == .landscape || (mode == .auto && (scene == .landscape || photographerId == "nick")) {
            return skyRatio > 0.35 ? 0.5 : 1.0
        }
        if mode == .portrait || (mode == .auto && (scene == .portrait || photographerId == "romy")) {
            return clamp(sqrt(0.42 / max(0.06, fillRatio)), 1.0, 3.0)
        }
        if scene == .animal || mode == .animal {
            return clamp(sqrt(0.38 / max(0.06, fillRatio)), 1.0, 3.0)
        }
        if scene == .food || photographerId == "mina" {
            return clamp(sqrt(0.48 / max(0.06, fillRatio)), 1.0, 3.0)
        }
        return fillRatio < 0.22 ? 2.0 : 1.0
    }

    public static func computeRetouchAdjustments(
        meanR: Double,
        meanG: Double,
        meanB: Double,
        photographerId: String
    ) -> FilmParams {
        let p = AIPhotographer.byId(photographerId)
        let meanL = 0.299 * meanR + 0.587 * meanG + 0.114 * meanB
        let autoExposure = clamp((0.48 - meanL) * 0.75, -0.35, 0.42) + p.retouch.exposureBias
        let autoWarmth = clamp((meanB - meanR) * 0.25, -0.09, 0.09) + p.retouch.warmthBias
        let avgRB = (meanR + meanB) * 0.5
        let autoTint = clamp((avgRB - meanG) * 0.18, -0.05, 0.05)

        return FilmParams(
            exposure: autoExposure,
            contrast: clamp(1.0 + p.retouch.contrastBoost, 0.95, 1.28),
            saturation: clamp(1.0 + p.retouch.saturationBoost, 0.85, 1.2),
            warmth: autoWarmth,
            tint: autoTint,
            fade: 0,
            grain: 0,
            vignette: 0,
            halation: p.retouch.halationBoost,
            mono: false,
            shadowRGB: (0, 0, 0),
            highlightRGB: (0, 0, 0)
        )
    }

    public static func merge(base: FilmParams, extraEV: Double, retouch: FilmParams?) -> FilmParams {
        var out = base
        out.exposure = clamp(base.exposure + extraEV + (retouch?.exposure ?? 0), -1.0, 1.0)
        if let r = retouch {
            out.contrast = clamp(base.contrast * r.contrast, 0.75, 1.45)
            out.saturation = base.mono ? 0 : clamp(base.saturation * r.saturation, 0, 1.4)
            out.warmth = clamp(base.warmth + r.warmth, -0.35, 0.4)
            out.tint = clamp(base.tint + r.tint, -0.18, 0.18)
            out.halation = clamp(base.halation + r.halation, 0, 0.4)
        }
        return out
    }
}
