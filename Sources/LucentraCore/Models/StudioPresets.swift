import Foundation

public enum PresetCategory: String, CaseIterable, Identifiable, Sendable {
    case cinema = "Cinema"
    case film = "Analog Film"
    case portrait = "Portrait"
    case monochrome = "Monochrome"
    case stylized = "Stylized"

    public var id: String { rawValue }
}

public struct StudioLookPreset: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let category: PresetCategory
    public let accentHex: String
    public let apply: @Sendable (inout EditSettings) -> Void

    public init(
        id: String,
        name: String,
        subtitle: String,
        category: PresetCategory,
        accentHex: String,
        apply: @escaping @Sendable (inout EditSettings) -> Void
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.category = category
        self.accentHex = accentHex
        self.apply = apply
    }

    public func applying(to base: EditSettings) -> EditSettings {
        var next = base
        // Reset previous color grading look cleanly while keeping geometry, overlays, and timeline intact
        next.resetColor()
        next.resetLight()
        next.vignetteIntensity = 0
        next.filmGrain = 0
        next.bloomIntensity = 0
        next.clarity = 0
        next.dehaze = 0
        apply(&next)
        next.activePresetID = id
        return next
    }
}

public enum StudioPresetLibrary {
    public static let all: [StudioLookPreset] = [
        // Cinema
        StudioLookPreset(
            id: "cinema-teal-orange",
            name: "Blockbuster T&O",
            subtitle: "Teal shadows & warm amber skin",
            category: .cinema,
            accentHex: "#1E90A8"
        ) { s in
            s.contrast = 1.16
            s.highlights = -0.18
            s.shadows = 0.14
            s.saturation = 1.12
            s.vibrance = 0.18
            s.liftWheel = ColorWheelOffset(x: -0.22, y: 0.08, luminance: -0.02)
            s.gainWheel = ColorWheelOffset(x: 0.20, y: 0.08, luminance: 0.03)
            s.splitShadowHue = 198
            s.splitShadowAmount = 0.28
            s.splitHighlightHue = 34
            s.splitHighlightAmount = 0.24
            s.vignetteIntensity = 0.35
        },
        StudioLookPreset(
            id: "cinema-anamorphic-dusk",
            name: "Anamorphic Dusk",
            subtitle: "Deep indigo shadows & halation glow",
            category: .cinema,
            accentHex: "#4D5BD8"
        ) { s in
            s.exposure = -0.15
            s.contrast = 1.18
            s.temperature = 5800
            s.tint = 8
            s.liftWheel = ColorWheelOffset(x: -0.18, y: -0.16, luminance: -0.04)
            s.gainWheel = ColorWheelOffset(x: 0.14, y: 0.06, luminance: 0.02)
            s.bloomIntensity = 0.28
            s.vignetteIntensity = 0.45
            s.fadeFilm = 0.04
        },
        StudioLookPreset(
            id: "cinema-nordic-slate",
            name: "Nordic Slate",
            subtitle: "Muted desaturated thriller palette",
            category: .cinema,
            accentHex: "#627A8A"
        ) { s in
            s.temperature = 5600
            s.contrast = 1.14
            s.saturation = 0.72
            s.clarity = 0.25
            s.dehaze = 0.18
            s.liftWheel = ColorWheelOffset(x: -0.12, y: 0.02, luminance: -0.03)
            s.vignetteIntensity = 0.40
        },
        StudioLookPreset(
            id: "cinema-golden-hour",
            name: "Golden Hour",
            subtitle: "Luminous sunset warmth & soft bloom",
            category: .cinema,
            accentHex: "#E89C3C"
        ) { s in
            s.exposure = 0.12
            s.temperature = 7850
            s.tint = 6
            s.contrast = 1.08
            s.highlights = -0.15
            s.shadows = 0.22
            s.vibrance = 0.24
            s.bloomIntensity = 0.22
            s.splitHighlightHue = 42
            s.splitHighlightAmount = 0.25
        },

        // Analog Film
        StudioLookPreset(
            id: "film-portra-400",
            name: "Portra 400",
            subtitle: "Creamy highlights & natural film skin",
            category: .film,
            accentHex: "#D4A373"
        ) { s in
            s.exposure = 0.15
            s.contrast = 1.04
            s.highlights = -0.22
            s.shadows = 0.24
            s.temperature = 6900
            s.tint = 4
            s.saturation = 0.94
            s.vibrance = 0.14
            s.fadeFilm = 0.05
            s.filmGrain = 0.18
            s.toneCurve = ToneCurveSettings(blacksY: 0.03, shadowsY: 0.27, midtonesY: 0.52, highlightsY: 0.76, whitesY: 0.96)
        },
        StudioLookPreset(
            id: "film-kodachrome-64",
            name: "Kodachrome 64",
            subtitle: "Rich vintage reds, crisp contrast",
            category: .film,
            accentHex: "#C94A38"
        ) { s in
            s.contrast = 1.22
            s.temperature = 7100
            s.saturation = 1.16
            s.clarity = 0.20
            s.gainWheel = ColorWheelOffset(x: 0.14, y: 0.04, luminance: 0)
            s.liftWheel = ColorWheelOffset(x: -0.06, y: -0.05, luminance: -0.02)
            s.filmGrain = 0.22
            s.vignetteIntensity = 0.30
        },
        StudioLookPreset(
            id: "film-fuji-velvia",
            name: "Velvia Vivid",
            subtitle: "Punchy landscape greens & magenta skies",
            category: .film,
            accentHex: "#2E9E6B"
        ) { s in
            s.contrast = 1.20
            s.saturation = 1.28
            s.vibrance = 0.28
            s.dehaze = 0.16
            s.clarity = 0.18
            s.tint = 8
        },
        StudioLookPreset(
            id: "film-cinestill-800t",
            name: "Tungsten 800T",
            subtitle: "Cool neon nights & warm halation",
            category: .film,
            accentHex: "#E05263"
        ) { s in
            s.temperature = 4900
            s.tint = 10
            s.contrast = 1.15
            s.shadows = 0.12
            s.saturation = 1.12
            s.bloomIntensity = 0.36
            s.filmGrain = 0.28
            s.splitHighlightHue = 12
            s.splitHighlightAmount = 0.20
        },

        // Portrait
        StudioLookPreset(
            id: "portrait-editorial-soft",
            name: "Editorial Matte",
            subtitle: "Low-contrast fashion magazine polish",
            category: .portrait,
            accentHex: "#B59E8C"
        ) { s in
            s.exposure = 0.10
            s.contrast = 0.94
            s.highlights = -0.20
            s.shadows = 0.25
            s.saturation = 0.88
            s.clarity = -0.08
            s.fadeFilm = 0.08
        },
        StudioLookPreset(
            id: "portrait-studio-crisp",
            name: "Studio Crisp",
            subtitle: "Balanced neutral skin & micro-detail",
            category: .portrait,
            accentHex: "#7C9CBF"
        ) { s in
            s.contrast = 1.10
            s.highlights = -0.10
            s.shadows = 0.16
            s.vibrance = 0.12
            s.sharpen = 0.35
            s.clarity = 0.14
        },
        StudioLookPreset(
            id: "portrait-warm-glow",
            name: "Sunlit Portrait",
            subtitle: "Warm skin luminance & silky highlight roll",
            category: .portrait,
            accentHex: "#E6A972"
        ) { s in
            s.exposure = 0.18
            s.temperature = 7200
            s.highlights = -0.25
            s.shadows = 0.20
            s.bloomIntensity = 0.16
            s.vignetteIntensity = 0.20
        },

        // Monochrome
        StudioLookPreset(
            id: "mono-tri-x-noir",
            name: "Tri-X Noir",
            subtitle: "Punchy street photography B&W grain",
            category: .monochrome,
            accentHex: "#8A8A8A"
        ) { s in
            s.monochromeAmount = 1.0
            s.contrast = 1.35
            s.blacks = -0.18
            s.whites = 0.16
            s.clarity = 0.32
            s.filmGrain = 0.32
            s.vignetteIntensity = 0.45
        },
        StudioLookPreset(
            id: "mono-silver-gelatin",
            name: "Silver Gelatin",
            subtitle: "Gallery-grade fine-art tonal range",
            category: .monochrome,
            accentHex: "#B8BCC2"
        ) { s in
            s.monochromeAmount = 1.0
            s.contrast = 1.18
            s.highlights = -0.14
            s.shadows = 0.18
            s.sharpen = 0.30
            s.toneCurve = ToneCurveSettings(blacksY: 0.02, shadowsY: 0.22, midtonesY: 0.50, highlightsY: 0.78, whitesY: 0.98)
        },
        StudioLookPreset(
            id: "mono-sepia-archive",
            name: "Archival Sepia",
            subtitle: "Warm darkroom selenium & sepia wash",
            category: .monochrome,
            accentHex: "#9C7854"
        ) { s in
            s.monochromeAmount = 0.45
            s.sepiaAmount = 0.78
            s.contrast = 1.12
            s.fadeFilm = 0.07
            s.filmGrain = 0.22
            s.vignetteIntensity = 0.50
        },

        // Stylized
        StudioLookPreset(
            id: "stylized-tokyo-neon",
            name: "Tokyo Neon",
            subtitle: "Electric magenta-cyan night cinema",
            category: .stylized,
            accentHex: "#D9369A"
        ) { s in
            s.temperature = 5100
            s.tint = 28
            s.contrast = 1.24
            s.saturation = 1.26
            s.splitShadowHue = 195
            s.splitShadowAmount = 0.34
            s.splitHighlightHue = 315
            s.splitHighlightAmount = 0.26
            s.bloomIntensity = 0.35
        },
        StudioLookPreset(
            id: "stylized-bleach-bypass",
            name: "Bleach Bypass",
            subtitle: "Harsh silver-retention metallic grit",
            category: .stylized,
            accentHex: "#7A827A"
        ) { s in
            s.contrast = 1.34
            s.saturation = 0.48
            s.clarity = 0.42
            s.dehaze = 0.22
            s.shadows = -0.12
            s.filmGrain = 0.24
            s.vignetteIntensity = 0.42
        }
    ]

    public static func preset(id: String?) -> StudioLookPreset? {
        guard let id else { return nil }
        return all.first(where: { $0.id == id })
    }
}
