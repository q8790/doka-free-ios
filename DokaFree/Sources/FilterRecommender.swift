import CoreImage
import Foundation

/// 拍完滤镜推荐：依据成片真实像素统计 + 构图场景 + 色彩互补关系排序
public enum FilterRecommender {
    private static let sceneWeights: [SceneKind: [String: Double]] = [
        .portrait: ["doka_portrait": 26, "kodak_portra": 18, "agfa_vista": 9, "fuji_chrome": 4],
        .landscape: ["agfa_vista": 24, "fuji_chrome": 20, "kodak_gold": 12, "kodak_portra": 5],
        .food: ["kodak_gold": 26, "kodak_portra": 17, "superia": 12, "agfa_vista": 8],
        .animal: ["fuji_velvia": 20, "ektar": 16, "kodak_portra": 12, "leica_m": 8],
        .street: ["fuji_neg": 24, "ilford_hp5": 16, "trix": 10, "fuji_chrome": 12, "cinestill_800t": 7],
        .night: ["cinestill_800t": 30, "fuji_neg": 9, "ilford_hp5": 8],
        .still: ["kodak_portra": 16, "fuji_chrome": 16, "agfa_vista": 12, "kodak_gold": 8]
    ]

    /// 取景阶段实时推荐（兼容原有核心测试）
    public static func pickLiveFilter(
        scene: SceneKind,
        stats: PhotoStats,
        photographerId: String,
        meanLuminance: Double,
        meanWarmth: Double
    ) -> String {
        let l = stats.meanL > 0 ? stats.meanL : meanLuminance
        let w = abs(stats.meanWarm) > 0.001 ? stats.meanWarm : meanWarmth
        switch scene {
        case .night:
            return "cinestill_800t"
        case .portrait:
            return photographerId == "romy" ? "doka_portrait" : "kodak_portra"
        case .food:
            return "kodak_gold"
        case .animal:
            return "fuji_velvia"
        case .landscape:
            return w > 0.08 ? "kodak_gold" : "agfa_vista"
        case .street:
            return photographerId == "koji" ? "fuji_neg" : "fuji_chrome"
        case .still:
            return l < 0.18 ? "cinestill_800t" : "kodak_portra"
        }
    }

    /// 基于成片统计给出 Top 3 推荐滤镜与推荐理由
    public static func recommend(
        stats: PhotoStats,
        scene: SceneKind,
        mode: CompositionMode,
        photographerId: String
    ) -> [FilterRecommendation] {
        let l = stats.meanL
        let warm = stats.meanWarm
        let contrast = stats.contrast

        var scored: [(preset: FilmPreset, score: Double, reason: String)] = []

        for preset in FilmPreset.all {
            let p = preset.params
            var s = 48.0
            var reason = preset.tag

            // 1. 场景先验
            if let w = sceneWeights[scene]?[preset.id] {
                s += w
                if w >= 16 {
                    switch preset.id {
                    case "doka_portrait": reason = "人像肤色通透，保留柔和光晕"
                    case "kodak_portra": reason = "暖调人像与胶片颗粒更耐看"
                    case "agfa_vista": reason = "天空与远景清透，青绿层次更分明"
                    case "fuji_chrome": reason = "高反差正片，风景层次更立体"
                    case "kodak_gold": reason = "暖金高光，食物与落日更有氛围"
                    case "cinestill_800t": reason = "暗光冷调光晕，夜景电影感"
                    case "fuji_neg": reason = "街头负片，高反差青红层次"
                    case "ilford_hp5": reason = "黑白银盐，强化线条与纪实感"
                    default: reason = preset.tag
                    }
                }
            }

            // 2. 手动构图模式加权
            if mode == .portrait && (preset.id == "doka_portrait" || preset.id == "kodak_portra") { s += 6 }
            if mode == .landscape && (preset.id == "agfa_vista" || preset.id == "fuji_chrome") { s += 6 }
            if mode == .food && (preset.id == "kodak_gold" || preset.id == "superia") { s += 6 }
            if mode == .animal && (preset.id == "fuji_velvia" || preset.id == "ektar") { s += 6 }

            // 3. 曝光互补
            let idealEV = (0.48 - l) * 0.55
            if idealEV * p.exposure > 0.01 {
                s += min(12, abs(idealEV - p.exposure) * -14 + 10)
                if p.exposure > 0.10 && l < 0.38 && reason == preset.tag {
                    reason = "画面偏暗，提亮曝光保留暗部"
                } else if p.exposure < -0.02 && l > 0.62 && reason == preset.tag {
                    reason = "高光偏强，压低曝光更稳"
                }
            }

            // 4. 色温互补（暖画面配冷片，冷画面配暖片）
            if warm * p.warmth < -0.004 {
                s += min(9, abs(warm) * 28 + 3)
                if reason == preset.tag {
                    reason = warm > 0 ? "暖光偏黄，冷调中和更干净" : "冷光偏蓝，暖调补回通透感"
                }
            } else if warm * p.warmth > 0.01 {
                s -= 3
            }

            // 5. 对比度与饱和度匹配
            if contrast > 0.22 && p.contrast >= 1.12 { s += 5 }
            if contrast < 0.14 && p.contrast <= 1.06 { s += 4 }

            // 6. 像素语义特征
            if stats.skinRatio > 0.16 && (preset.id == "doka_portrait" || preset.id == "kodak_portra" || preset.id == "kodak_portra800") {
                s += 7
                if preset.id == "doka_portrait" { reason = "检测到肤色区域，柔化高光更显气色" }
            }
            if stats.greenRatio > 0.24 && (preset.id == "agfa_vista" || preset.id == "fuji_chrome" || preset.id == "fuji_velvia" || preset.id == "ektar") {
                s += 6
                if preset.id == "agfa_vista" { reason = "植被与远景占比高，通透青绿更出片" }
                if preset.id == "fuji_velvia" { reason = "植被浓郁，Velvia 浓艳色彩最对味" }
            }
            if stats.blueRatio > 0.24 && (preset.id == "cinestill_800t" || preset.id == "fuji_chrome") {
                s += 5
            }
            if stats.upperSkyRatio > 0.28 && (preset.id == "agfa_vista" || preset.id == "fuji_chrome") {
                s += 6
                reason = "天空占比高，正片色彩更通透"
            }
            if l < 0.20 && preset.id == "cinestill_800t" {
                s += 10
                reason = "低照度场景，800T 冷调光晕最对味"
            }
            if scene == .street && contrast > 0.20 && preset.id == "ilford_hp5" {
                s += 7
                reason = "明暗反差强，黑白银盐更有故事感"
            }
            // 摄影师偏好小幅加权
            if AIPhotographer.byId(photographerId).defaultFilterId == preset.id { s += 3 }

            scored.append((preset, s, reason))
        }

        return scored
            .sorted { $0.score > $1.score }
            .prefix(3)
            .map { FilterRecommendation(id: $0.preset.id, name: $0.preset.name, reason: $0.reason, score: $0.score) }
    }

    /// 从 CIImage 快速统计色彩特征（64×64 采样，UI 顶部原点）
    public static func computeStats(from image: CIImage, context: CIContext) -> PhotoStats {
        let w = 64
        let h = 64
        var extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return PhotoStats() }

        let tiny = image
            .transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
            .transformed(by: CGAffineTransform(scaleX: CGFloat(w) / extent.width, y: CGFloat(h) / extent.height))
            .transformed(by: CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: CGFloat(h)))
        extent = tiny.extent

        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        context.render(
            tiny,
            toBitmap: &pixels,
            rowBytes: w * 4,
            bounds: CGRect(x: 0, y: 0, width: w, height: h),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        var sumL = 0.0
        var sumL2 = 0.0
        var sumWarm = 0.0
        var sky = 0
        var brightUpper = 0
        var skin = 0
        var green = 0
        var blue = 0
        let upperRows = Int(Double(h) * 0.4)
        let total = w * h

        for y in 0..<h {
            for x in 0..<w {
                let p = (y * w + x) * 4
                let r = Double(pixels[p]) / 255.0
                let g = Double(pixels[p + 1]) / 255.0
                let b = Double(pixels[p + 2]) / 255.0
                let l = 0.299 * r + 0.587 * g + 0.114 * b
                sumL += l
                sumL2 += l * l
                sumWarm += (r - b)
                let mx = max(r, g, b)
                let mn = min(r, g, b)
                let sat = mx > 0 ? (mx - mn) / mx : 0
                if y < upperRows {
                    if b > r + 0.06 && b > 0.30 && l > 0.32 { sky += 1 }
                    if l > 0.72 { brightUpper += 1 }
                }
                if r > 0.34 && g > 0.20 && b > 0.12 && r > g && r > b && (r - b) > 0.05 && sat > 0.10 && sat < 0.58 {
                    skin += 1
                }
                if g > r + 0.04 && g > b + 0.02 && g > 0.20 { green += 1 }
                if b > r + 0.06 && b > g + 0.02 && b > 0.24 { blue += 1 }
            }
        }
        let meanL = sumL / Double(total)
        let variance = max(0, sumL2 / Double(total) - meanL * meanL)

        var stats = PhotoStats()
        stats.meanL = meanL
        stats.contrast = sqrt(variance)
        stats.meanWarm = sumWarm / Double(total)
        stats.upperSkyRatio = Double(sky) / Double(max(1, upperRows * w))
        stats.upperBrightRatio = Double(brightUpper) / Double(max(1, upperRows * w))
        stats.skinRatio = Double(skin) / Double(total)
        stats.greenRatio = Double(green) / Double(total)
        stats.blueRatio = Double(blue) / Double(total)
        return stats
    }
}
