import Foundation
import CoreGraphics

struct GRRecipeParams: Codable, Equatable {
    var ev: Double = 0.0
    var contrast: Double = 0.0
    var highlights: Double = 0.0
    var shadows: Double = 0.0
    var clarity: Double = 0.0
    var saturation: Double = 0.0
    var vibrance: Double = 0.0
    var temperature: Double = 0.0
    var tint: Double = 0.0
    var fade: Double = 0.0
    var grain: Double = 0.0
    var grainSize: Double = 1.35
    var vignette: Double = 0.0
    var halation: Double = 0.0
    var hueShift: Double = 0.0
    var mono: Double = 0.0
    var monoR: Double = 0.30
    var monoG: Double = 0.59
    var monoB: Double = 0.11
    var shadowTint: [Double] = [0.0, 0.0, 0.0]
    var shadowTintAmt: Double = 0.0
    var highlightTint: [Double] = [0.0, 0.0, 0.0]
    var highlightTintAmt: Double = 0.0
    var colorMatrix: [Double] = [1, 0, 0, 0, 1, 0, 0, 0, 1]
    var lutStrength: Double = 1.0
}

struct GRFilmPreset: Identifiable, Codable, Equatable {
    let id: String
    var code: String
    var name: String
    var nameZh: String
    var desc: String
    var params: GRRecipeParams
    var isCustom: Bool = false

    static let defaults: [GRFilmPreset] = [
        GRFilmPreset(
            id: "pos", code: "POS", name: "Positive Film", nameZh: "正片",
            desc: "深沉暗部、飽滿高對比、微微青冷暗部與醇厚琥珀高光，理光最具代表性的街拍靈魂。",
            params: GRRecipeParams(
                ev: -0.05, contrast: 0.34, highlights: -0.18, shadows: -0.22,
                clarity: 0.28, saturation: 0.22, vibrance: 0.14, temperature: 0.06,
                tint: -0.04, fade: 0.04, grain: 0.16, vignette: 0.26, halation: 0.14,
                shadowTint: [0.0, 0.32, 0.45], shadowTintAmt: 0.16,
                highlightTint: [1.0, 0.72, 0.38], highlightTintAmt: 0.10,
                colorMatrix: [1.06, -0.04, -0.02, -0.02, 1.02, 0.0, -0.03, 0.01, 1.04]
            )
        ),
        GRFilmPreset(
            id: "neg", code: "NEG", name: "Negative Film", nameZh: "負片",
            desc: "溫潤低反差、微提暗部階調與柔和褪色感，還原日本經典負片街景空氣感。",
            params: GRRecipeParams(
                ev: 0.12, contrast: -0.08, highlights: -0.32, shadows: 0.30,
                clarity: -0.08, saturation: -0.12, vibrance: 0.10, temperature: 0.10,
                tint: -0.08, fade: 0.18, grain: 0.24, vignette: 0.16, halation: 0.18,
                shadowTint: [0.08, 0.38, 0.36], shadowTintAmt: 0.15,
                highlightTint: [1.0, 0.85, 0.62], highlightTintAmt: 0.14,
                colorMatrix: [1.01, 0.03, -0.02, 0.01, 1.0, 0.01, -0.04, 0.04, 0.96]
            )
        ),
        GRFilmPreset(
            id: "hbw", code: "Hi-BW", name: "Hi-Contrast B&W", nameZh: "高對比黑白",
            desc: "致敬森山大道「粗糙、搖晃、失焦」，極致黑白反差、濃郁顆粒與戲劇性暗角。",
            params: GRRecipeParams(
                ev: -0.08, contrast: 0.78, highlights: 0.28, shadows: -0.58,
                clarity: 0.65, fade: 0.06, grain: 0.52, grainSize: 1.65,
                vignette: 0.44, halation: 0.08, mono: 1.0, monoR: 0.48, monoG: 0.42, monoB: 0.10
            )
        ),
        GRFilmPreset(
            id: "blb", code: "BLB", name: "Bleach Bypass", nameZh: "漂白效果",
            desc: "保留銀鹽顆粒的電影沖印風格，低飽和、冷硬金屬質感與銳利光影結構。",
            params: GRRecipeParams(
                ev: -0.05, contrast: 0.44, highlights: 0.16, shadows: -0.28,
                clarity: 0.42, saturation: -0.58, temperature: -0.10, tint: -0.04,
                fade: 0.08, grain: 0.30, vignette: 0.32,
                shadowTint: [0.18, 0.28, 0.34], shadowTintAmt: 0.16,
                highlightTint: [0.85, 0.88, 0.82], highlightTintAmt: 0.08
            )
        ),
        GRFilmPreset(
            id: "ret", code: "RET", name: "Retro", nameZh: "復古底片",
            desc: "溫暖懷舊的黃褐色高光、柔和微褪黑階，彷彿八零年代老相機留下的午後記憶。",
            params: GRRecipeParams(
                ev: 0.08, contrast: 0.06, highlights: -0.26, shadows: 0.20,
                clarity: -0.10, saturation: -0.22, temperature: 0.36, tint: 0.06,
                fade: 0.24, grain: 0.34, vignette: 0.30, halation: 0.24,
                shadowTint: [0.35, 0.24, 0.12], shadowTintAmt: 0.18,
                highlightTint: [1.0, 0.84, 0.56], highlightTintAmt: 0.20
            )
        ),
        GRFilmPreset(
            id: "cny", code: "CN-Y", name: "Cinema Yellow", nameZh: "電影黃",
            desc: "琥珀金黃高光搭配微青陰影，營造夜間霓虹與黃昏街角的戲劇電影氛圍。",
            params: GRRecipeParams(
                ev: -0.04, contrast: 0.24, highlights: -0.20, shadows: -0.10,
                clarity: 0.18, saturation: 0.08, temperature: 0.22, tint: -0.14,
                fade: 0.12, grain: 0.22, vignette: 0.28, halation: 0.32,
                shadowTint: [0.05, 0.30, 0.36], shadowTintAmt: 0.24,
                highlightTint: [1.0, 0.82, 0.28], highlightTintAmt: 0.24
            )
        ),
        GRFilmPreset(
            id: "cng", code: "CN-G", name: "Cinema Green", nameZh: "電影綠",
            desc: "王家衛式雨夜港味翡翠色調，沉鬱暗部綠意與溫潤霓虹暈光交織。",
            params: GRRecipeParams(
                ev: -0.06, contrast: 0.26, highlights: -0.22, shadows: -0.12,
                clarity: 0.14, saturation: -0.04, temperature: -0.06, tint: -0.26,
                fade: 0.14, grain: 0.28, vignette: 0.34, halation: 0.36,
                shadowTint: [0.04, 0.42, 0.32], shadowTintAmt: 0.28,
                highlightTint: [0.95, 0.86, 0.56], highlightTintAmt: 0.14
            )
        ),
        GRFilmPreset(
            id: "crp", code: "CRP", name: "Cross Process", nameZh: "負沖正片",
            desc: "Lomo 實驗室交叉沖洗效果，偏移的青綠暗部與洋紅高光，個性鮮明。",
            params: GRRecipeParams(
                ev: 0.04, contrast: 0.38, highlights: 0.08, shadows: -0.18,
                clarity: 0.20, saturation: 0.32, temperature: 0.04, tint: 0.14,
                fade: 0.10, grain: 0.28, vignette: 0.32, halation: 0.22,
                shadowTint: [0.0, 0.45, 0.46], shadowTintAmt: 0.26,
                highlightTint: [1.0, 0.58, 0.72], highlightTintAmt: 0.20,
                colorMatrix: [1.10, -0.06, 0.02, 0.04, 0.96, 0.04, -0.06, 0.08, 1.06]
            )
        ),
        GRFilmPreset(
            id: "hmn", code: "HMN", name: "Hard Monotone", nameZh: "硬調單色",
            desc: "紮實銳利的傳統銀鹽黑白，保留豐富灰階過渡與俐落邊緣反差。",
            params: GRRecipeParams(
                contrast: 0.46, highlights: 0.06, shadows: -0.26, clarity: 0.36,
                fade: 0.04, grain: 0.26, vignette: 0.22, mono: 1.0, monoR: 0.38, monoG: 0.48, monoB: 0.14
            )
        ),
        GRFilmPreset(
            id: "smn", code: "SMN", name: "Soft Monotone", nameZh: "柔調單色",
            desc: "細膩柔順的高階灰黑白影調，適合人像、陰天街道與靜謐建築光影。",
            params: GRRecipeParams(
                ev: 0.12, contrast: -0.10, highlights: -0.22, shadows: 0.24,
                clarity: -0.12, fade: 0.16, grain: 0.18, vignette: 0.14,
                mono: 1.0, monoR: 0.26, monoG: 0.56, monoB: 0.18,
                highlightTint: [0.95, 0.92, 0.86], highlightTintAmt: 0.06
            )
        ),
        GRFilmPreset(
            id: "viv", code: "VIV", name: "Vivid", nameZh: "鮮豔",
            desc: "通透清脆的色彩飽滿度，特別強化雨夜燈火與晴朗藍天層次。",
            params: GRRecipeParams(
                ev: 0.02, contrast: 0.22, highlights: -0.10, shadows: -0.06,
                clarity: 0.22, saturation: 0.42, vibrance: 0.26, temperature: 0.04, vignette: 0.14
            )
        ),
        GRFilmPreset(
            id: "std", code: "STD", name: "Standard", nameZh: "標準",
            desc: "忠實還原鏡頭光學層次與自然白平衡，適合作為自訂配方與 LUT 調色基礎。",
            params: GRRecipeParams()
        )
    ]
}

struct GRRecipeExportPayload: Codable {
    var schema: String = "gr-camera-recipe-v1"
    var name: String
    var code: String
    var params: GRRecipeParams
    var exportedAt: String
}

/// Represents an actual optical lens (or lossless 2× 48MP sensor crop) discovered on the iPhone hardware.
struct GRHardwareLens: Identifiable, Equatable {
    let id: String
    let label: String              // e.g. "0.5×", "1×", "2×", "3×", "5×"
    let focalMM: Int               // 35mm equivalent focal length from device optics, e.g. 13, 24, 48, 77, 120
    let deviceUniqueID: String
    let zoomFactor: CGFloat        // hardware videoZoomFactor on that physical device
    let maxWidth: Int32
    let maxHeight: Int32
    let aperture: Float
    let isLosslessSensorCrop: Bool

    var megapixels: Int {
        Int((Double(maxWidth) * Double(maxHeight) / 1_000_000.0).rounded())
    }

    var resolutionText: String {
        "\(megapixels)MP · \(maxWidth)×\(maxHeight)"
    }

    var apertureText: String {
        String(format: "f/%.1f", aperture)
    }

    var focalText: String {
        "\(focalMM)mm"
    }

    static let demoFallback = GRHardwareLens(
        id: "demo_1x",
        label: "1×",
        focalMM: 28,
        deviceUniqueID: "demo",
        zoomFactor: 1.0,
        maxWidth: 8064,
        maxHeight: 6048,
        aperture: 1.8,
        isLosslessSensorCrop: false
    )
}

enum GRAspectRatio: String, CaseIterable, Identifiable {
    case native4x3 = "4:3"
    case full = "FULL"
    case threeTwo = "3:2"
    case square = "1:1"
    case wide = "16:9"
    case xpan = "XPAN"

    var id: String { rawValue }

    /// nil means keep native full-screen or uncropped source aspect.
    var ratio: CGFloat? {
        switch self {
        case .native4x3: return 4.0 / 3.0
        case .full: return nil
        case .threeTwo: return 3.0 / 2.0
        case .square: return 1.0
        case .wide: return 16.0 / 9.0
        case .xpan: return 65.0 / 24.0
        }
    }

    var note: String {
        switch self {
        case .native4x3: return "原生 48MP 滿畫素"
        case .full: return "全螢幕滿版"
        case .threeTwo: return "GR 經典比例"
        case .square: return "方正街拍"
        case .wide: return "電影寬銀幕"
        case .xpan: return "寬景全景"
        }
    }
}

enum GRSnapDistance: String, CaseIterable, Identifiable {
    case auto = "AF"
    case m1 = "1m"
    case m1_5 = "1.5m"
    case m2 = "2m"
    case m2_5 = "2.5m"
    case m5 = "5m"
    case inf = "∞"

    var id: String { rawValue }

    /// Approximate normalized lensPosition (0.0 = macro, 1.0 = infinity) for AVCaptureDevice
    var lensPosition: Float? {
        switch self {
        case .auto: return nil
        case .m1: return 0.62
        case .m1_5: return 0.72
        case .m2: return 0.79
        case .m2_5: return 0.84
        case .m5: return 0.92
        case .inf: return 1.0
        }
    }
}

enum GRGridMode: String, CaseIterable, Identifiable {
    case off = "關閉"
    case thirds = "九宮格"
    case golden = "黃金比例"
    case cross = "十字準星"

    var id: String { rawValue }
}

enum GRFrameStyle: String, CaseIterable, Identifiable {
    case none = "無邊框"
    case classicWhite = "經典白框"
    case darkroomBlack = "暗房黑框"
    case galleryBottom = "策展資訊欄"
    case filmBorder = "底片日期框"

    var id: String { rawValue }
}
