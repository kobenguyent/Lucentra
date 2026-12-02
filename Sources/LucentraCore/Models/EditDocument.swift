import Foundation
import CoreGraphics

// MARK: - Normalized Primitives

public struct RGBAColor: Codable, Equatable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public static let white = RGBAColor(red: 1, green: 1, blue: 1, alpha: 1)
    public static let black = RGBAColor(red: 0, green: 0, blue: 0, alpha: 1)
    public static let clear = RGBAColor(red: 0, green: 0, blue: 0, alpha: 0)
    public static let amber = RGBAColor(red: 0.98, green: 0.72, blue: 0.25, alpha: 1)
    public static let cyan = RGBAColor(red: 0.18, green: 0.78, blue: 0.92, alpha: 1)
    public static let crimson = RGBAColor(red: 0.95, green: 0.26, blue: 0.34, alpha: 1)

    public var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

public struct NormalizedRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public static let full = NormalizedRect(x: 0, y: 0, width: 1, height: 1)

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = max(0, min(1, x))
        self.y = max(0, min(1, y))
        self.width = max(0.05, min(1 - self.x, width))
        self.height = max(0.05, min(1 - self.y, height))
    }

    public var isFull: Bool {
        abs(x) < 0.0005 && abs(y) < 0.0005 && abs(width - 1.0) < 0.0005 && abs(height - 1.0) < 0.0005
    }

    public func clamped() -> NormalizedRect {
        let clampedX = max(0, min(0.95, x))
        let clampedY = max(0, min(0.95, y))
        let clampedW = max(0.05, min(1.0 - clampedX, width))
        let clampedH = max(0.05, min(1.0 - clampedY, height))
        return NormalizedRect(x: clampedX, y: clampedY, width: clampedW, height: clampedH)
    }
}

public struct ColorWheelOffset: Codable, Equatable, Hashable, Sendable {
    /// Chromatic offset X in [-1, 1] (cos(angle) * radius)
    public var x: Double = 0
    /// Chromatic offset Y in [-1, 1] (sin(angle) * radius)
    public var y: Double = 0
    /// Luminance offset in [-1, 1]
    public var luminance: Double = 0

    public static let zero = ColorWheelOffset()

    public init(x: Double = 0, y: Double = 0, luminance: Double = 0) {
        self.x = x
        self.y = y
        self.luminance = luminance
    }

    public var isZero: Bool {
        abs(x) < 0.001 && abs(y) < 0.001 && abs(luminance) < 0.001
    }

    /// Maps 2D color wheel coordinates to RGB deltas (Red @ 0°, Green @ 120°, Blue @ 240°).
    public var rgbDelta: (r: Double, g: Double, b: Double) {
        let r = x
        let g = -0.5 * x + 0.8660254 * y
        let b = -0.5 * x - 0.8660254 * y
        return (r, g, b)
    }
}

public struct ToneCurveSettings: Codable, Equatable, Hashable, Sendable {
    // 5-point parametric spline control Y values at X = [0.0, 0.25, 0.5, 0.75, 1.0]
    public var blacksY: Double = 0.0
    public var shadowsY: Double = 0.25
    public var midtonesY: Double = 0.50
    public var highlightsY: Double = 0.75
    public var whitesY: Double = 1.0

    public static let linear = ToneCurveSettings()

    public init(
        blacksY: Double = 0.0,
        shadowsY: Double = 0.25,
        midtonesY: Double = 0.50,
        highlightsY: Double = 0.75,
        whitesY: Double = 1.0
    ) {
        self.blacksY = blacksY
        self.shadowsY = shadowsY
        self.midtonesY = midtonesY
        self.highlightsY = highlightsY
        self.whitesY = whitesY
    }

    public var isLinear: Bool {
        abs(blacksY - 0.0) < 0.001 &&
        abs(shadowsY - 0.25) < 0.001 &&
        abs(midtonesY - 0.50) < 0.001 &&
        abs(highlightsY - 0.75) < 0.001 &&
        abs(whitesY - 1.0) < 0.001
    }
}

public enum CropAspectPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case free = "Free"
    case original = "Original"
    case square = "1:1"
    case fourThree = "4:3"
    case threeTwo = "3:2"
    case sixteenNine = "16:9"
    case nineSixteen = "9:16"
    case fourFive = "4:5"
    case cinemaScope = "2.39:1"

    public var id: String { rawValue }

    public var ratio: Double? {
        switch self {
        case .free, .original: return nil
        case .square: return 1.0
        case .fourThree: return 4.0 / 3.0
        case .threeTwo: return 3.0 / 2.0
        case .sixteenNine: return 16.0 / 9.0
        case .nineSixteen: return 9.0 / 16.0
        case .fourFive: return 4.0 / 5.0
        case .cinemaScope: return 2.39
        }
    }
}

public enum CropGridGuide: String, Codable, CaseIterable, Identifiable, Sendable {
    case ruleOfThirds = "Rule of Thirds"
    case goldenRatio = "Golden Ratio"
    case centerCrosshair = "Center Crosshair"
    case diagonal = "Diagonal"
    case none = "None"

    public var id: String { rawValue }
}

// MARK: - Overlays, Drawing & Subject Isolation

public struct TextOverlayItem: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var text: String
    public var fontName: String
    public var fontSize: Double // relative to 1080p height
    public var isBold: Bool
    public var textColor: RGBAColor
    public var backgroundColor: RGBAColor
    public var hasBackground: Bool
    public var hasShadow: Bool
    public var opacity: Double
    /// Normalized center X/Y in [0, 1] (top-left origin in UI)
    public var positionX: Double
    public var positionY: Double
    public var rotationDegrees: Double
    /// Optional time range for movie titles/lower-thirds (nil = always visible)
    public var startTimeSeconds: Double?
    public var endTimeSeconds: Double?

    public init(
        id: UUID = UUID(),
        text: String = "LUCENTRA STUDIO",
        fontName: String = "Helvetica Neue",
        fontSize: Double = 54,
        isBold: Bool = true,
        textColor: RGBAColor = .white,
        backgroundColor: RGBAColor = RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.55),
        hasBackground: Bool = false,
        hasShadow: Bool = true,
        opacity: Double = 1.0,
        positionX: Double = 0.5,
        positionY: Double = 0.85,
        rotationDegrees: Double = 0,
        startTimeSeconds: Double? = nil,
        endTimeSeconds: Double? = nil
    ) {
        self.id = id
        self.text = text
        self.fontName = fontName
        self.fontSize = fontSize
        self.isBold = isBold
        self.textColor = textColor
        self.backgroundColor = backgroundColor
        self.hasBackground = hasBackground
        self.hasShadow = hasShadow
        self.opacity = opacity
        self.positionX = positionX
        self.positionY = positionY
        self.rotationDegrees = rotationDegrees
        self.startTimeSeconds = startTimeSeconds
        self.endTimeSeconds = endTimeSeconds
    }

    public func isVisible(at seconds: Double?) -> Bool {
        guard let t = seconds else { return true }
        if let start = startTimeSeconds, t < start { return false }
        if let end = endTimeSeconds, t > end { return false }
        return true
    }
}

public enum FrameTimeScope: Codable, Equatable, Hashable, Sendable {
    case allFrames
    case singleFrame(timeSeconds: Double, frameRate: Double)
    case timeRange(startSeconds: Double, endSeconds: Double)

    /// Returns true if an edit with this scope should render at `timeSeconds`.
    /// When `timeSeconds` is nil (photo mode), every scope matches.
    public func matches(timeSeconds: Double?) -> Bool {
        guard let t = timeSeconds else { return true }
        switch self {
        case .allFrames:
            return true
        case .singleFrame(let target, let fps):
            // Window width = 0.96 / fps (< 1 frame interval), guaranteeing strictly ONE frame matches.
            let halfFrameTolerance = 0.48 / max(1.0, fps)
            return abs(t - target) <= halfFrameTolerance
        case .timeRange(let start, let end):
            let lo = min(start, end)
            let hi = max(start, end)
            return t >= lo - 0.0005 && t <= hi + 0.0005
        }
    }

    public var isSingleFrame: Bool {
        if case .singleFrame = self { return true }
        return false
    }

    public var anchorTimeSeconds: Double? {
        switch self {
        case .allFrames: return nil
        case .singleFrame(let target, _): return target
        case .timeRange(let start, _): return start
        }
    }

    public var frameNumber: Int? {
        guard case .singleFrame(let target, let fps) = self else { return nil }
        return max(0, Int((target * max(1.0, fps)).rounded()))
    }

    public var shortLabel: String {
        switch self {
        case .allFrames:
            return "All Frames"
        case .singleFrame(let target, let fps):
            let idx = max(0, Int((target * max(1.0, fps)).rounded()))
            return "Frame #\(idx)"
        case .timeRange(let start, let end):
            return String(format: "%.2fs–%.2fs", min(start, end), max(start, end))
        }
    }

    public static func snapToFrameTime(_ seconds: Double, frameRate: Double) -> Double {
        let fps = max(1.0, frameRate)
        let frameIdx = floor(max(0, seconds) * fps + 1e-4)
        return frameIdx / fps
    }
}

public enum RegionShape: String, Codable, CaseIterable, Identifiable, Sendable {
    case rectangle = "Rectangle"
    case ellipse = "Ellipse"

    public var id: String { rawValue }
}

public enum RegionEditEffect: String, Codable, CaseIterable, Identifiable, Sendable {
    case gaussianBlur = "Blur"
    case pixelateMosaic = "Mosaic"
    case colorAdjust = "Color & Light"
    case solidRedact = "Solid Redact"
    case invert = "Invert"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .gaussianBlur: return "aqi.medium"
        case .pixelateMosaic: return "checkerboard.rectangle"
        case .colorAdjust: return "slider.horizontal.3"
        case .solidRedact: return "rectangle.fill"
        case .invert: return "circle.lefthalf.filled"
        }
    }
}

public struct RegionEditLayer: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var rect: NormalizedRect
    public var shape: RegionShape
    public var feather: Double
    public var effect: RegionEditEffect
    public var opacity: Double
    public var blurRadius: Double
    public var mosaicScale: Double
    // Localized color & light adjustments (used when effect == .colorAdjust)
    public var exposure: Double
    public var brightness: Double
    public var contrast: Double
    public var saturation: Double
    public var temperature: Double
    // Solid redaction fill (used when effect == .solidRedact)
    public var redactColor: RGBAColor
    // Frame / Time scoping (defaults to .singleFrame when added on a video!)
    public var scope: FrameTimeScope
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String = "Blur Region",
        rect: NormalizedRect = NormalizedRect(x: 0.30, y: 0.30, width: 0.40, height: 0.35),
        shape: RegionShape = .rectangle,
        feather: Double = 0.05,
        effect: RegionEditEffect = .gaussianBlur,
        opacity: Double = 1.0,
        blurRadius: Double = 24.0,
        mosaicScale: Double = 18.0,
        exposure: Double = 0.0,
        brightness: Double = 0.0,
        contrast: Double = 1.0,
        saturation: Double = 1.0,
        temperature: Double = 6500.0,
        redactColor: RGBAColor = .black,
        scope: FrameTimeScope = .allFrames,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.rect = rect.clamped()
        self.shape = shape
        self.feather = max(0, min(0.35, feather))
        self.effect = effect
        self.opacity = max(0, min(1, opacity))
        self.blurRadius = max(1, min(80, blurRadius))
        self.mosaicScale = max(4, min(80, mosaicScale))
        self.exposure = exposure
        self.brightness = brightness
        self.contrast = contrast
        self.saturation = saturation
        self.temperature = temperature
        self.redactColor = redactColor
        self.scope = scope
        self.isEnabled = isEnabled
    }

    public func isVisible(at seconds: Double?) -> Bool {
        isEnabled && scope.matches(timeSeconds: seconds)
    }
}

public enum BrushStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case pen = "Pen"
    case highlighter = "Highlighter"
    case blurBrush = "Blur Brush"
    case mosaicCensor = "Mosaic Censor"

    public var id: String { rawValue }
}

public struct NormalizedPoint: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct DrawingStroke: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var style: BrushStyle
    public var color: RGBAColor
    /// Relative stroke width (fraction of image short edge, e.g. 0.012)
    public var widthRatio: Double
    public var opacity: Double
    public var points: [NormalizedPoint]
    /// Optional frame/time scope for movie editing (nil = all frames).
    public var timeScope: FrameTimeScope?

    public init(
        id: UUID = UUID(),
        style: BrushStyle = .pen,
        color: RGBAColor = .crimson,
        widthRatio: Double = 0.012,
        opacity: Double = 0.95,
        points: [NormalizedPoint] = [],
        timeScope: FrameTimeScope? = nil
    ) {
        self.id = id
        self.style = style
        self.color = color
        self.widthRatio = widthRatio
        self.opacity = opacity
        self.points = points
        self.timeScope = timeScope
    }

    public func isVisible(at seconds: Double?) -> Bool {
        (timeScope ?? .allFrames).matches(timeSeconds: seconds)
    }
}

public enum SubjectEffectMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case portraitBokeh = "DSLR Bokeh Blur"
    case transparentCutout = "Transparent Cutout"
    case solidBackdrop = "Studio Backdrop"
    case monochromeBackdrop = "Color Pop (B&W Background)"

    public var id: String { rawValue }
}

public struct SubjectIsolationSettings: Codable, Equatable, Hashable, Sendable {
    public var mode: SubjectEffectMode = .off
    public var blurRadius: Double = 18.0
    public var backdropColor: RGBAColor = RGBAColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1)

    public static let off = SubjectIsolationSettings()

    public init(
        mode: SubjectEffectMode = .off,
        blurRadius: Double = 18.0,
        backdropColor: RGBAColor = RGBAColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1)
    ) {
        self.mode = mode
        self.blurRadius = blurRadius
        self.backdropColor = backdropColor
    }
}

// MARK: - Movie Timeline & Audio

public struct TimelineClipSegment: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var sourcePath: String
    public var displayName: String
    public var sourceDuration: Double
    public var trimStart: Double
    public var trimEnd: Double
    public var speed: Double // 0.25 ... 4.0

    public init(
        id: UUID = UUID(),
        sourcePath: String,
        displayName: String,
        sourceDuration: Double,
        trimStart: Double = 0,
        trimEnd: Double? = nil,
        speed: Double = 1.0
    ) {
        self.id = id
        self.sourcePath = sourcePath
        self.displayName = displayName
        self.sourceDuration = max(0.05, sourceDuration)
        self.trimStart = max(0, trimStart)
        self.trimEnd = max(self.trimStart + 0.05, min(self.sourceDuration, trimEnd ?? self.sourceDuration))
        self.speed = max(0.25, min(4.0, speed))
    }

    public var sourceTrimmedDuration: Double {
        max(0.05, trimEnd - trimStart)
    }

    public var playbackDuration: Double {
        sourceTrimmedDuration / max(0.25, speed)
    }

    public var sourceURL: URL {
        URL(fileURLWithPath: sourcePath)
    }
}

public enum ClipTransitionStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case cut = "Hard Cut"
    case fadeToBlack = "Dip to Black"

    public var id: String { rawValue }
}

public struct VideoTimelineSettings: Codable, Equatable, Hashable, Sendable {
    public var segments: [TimelineClipSegment] = []
    public var transitionStyle: ClipTransitionStyle = .cut
    public var transitionDuration: Double = 0.5
    public var volume: Double = 1.0 // 0.0 ... 2.0
    public var isMuted: Bool = false
    public var fadeInDuration: Double = 0.0
    public var fadeOutDuration: Double = 0.0
    public var backgroundAudioPath: String? = nil
    public var backgroundAudioVolume: Double = 0.45

    public static let empty = VideoTimelineSettings()

    public init(
        segments: [TimelineClipSegment] = [],
        transitionStyle: ClipTransitionStyle = .cut,
        transitionDuration: Double = 0.5,
        volume: Double = 1.0,
        isMuted: Bool = false,
        fadeInDuration: Double = 0.0,
        fadeOutDuration: Double = 0.0,
        backgroundAudioPath: String? = nil,
        backgroundAudioVolume: Double = 0.45
    ) {
        self.segments = segments
        self.transitionStyle = transitionStyle
        self.transitionDuration = transitionDuration
        self.volume = volume
        self.isMuted = isMuted
        self.fadeInDuration = fadeInDuration
        self.fadeOutDuration = fadeOutDuration
        self.backgroundAudioPath = backgroundAudioPath
        self.backgroundAudioVolume = backgroundAudioVolume
    }

    public var totalPlaybackDuration: Double {
        segments.reduce(0) { $0 + $1.playbackDuration }
    }
}

// MARK: - Unified Non-Destructive Edit Settings

public struct EditSettings: Codable, Equatable, Hashable, Sendable {
    // 1. Light & Tone
    public var exposure: Double = 0.0          // -5.0 ... 5.0 EV
    public var contrast: Double = 1.0          // 0.25 ... 2.0
    public var brightness: Double = 0.0        // -0.5 ... 0.5
    public var highlights: Double = 0.0        // -1.0 ... 1.0
    public var shadows: Double = 0.0           // -1.0 ... 1.0
    public var whites: Double = 0.0            // -1.0 ... 1.0
    public var blacks: Double = 0.0            // -1.0 ... 1.0
    public var gamma: Double = 1.0             // 0.35 ... 2.5
    public var toneCurve: ToneCurveSettings = .linear

    // 2. Color & Cinema Grading
    public var temperature: Double = 6500.0    // 2000 ... 12000 K (6500 neutral)
    public var tint: Double = 0.0              // -150 ... 150
    public var vibrance: Double = 0.0          // -1.0 ... 1.0
    public var saturation: Double = 1.0        // 0.0 ... 2.0
    public var hueDegrees: Double = 0.0        // -180 ... 180
    public var liftWheel: ColorWheelOffset = .zero
    public var gammaWheel: ColorWheelOffset = .zero
    public var gainWheel: ColorWheelOffset = .zero

    // Split Toning & Stylized Color
    public var splitHighlightHue: Double = 40.0    // 0...360 deg
    public var splitHighlightAmount: Double = 0.0  // 0...1
    public var splitShadowHue: Double = 210.0      // 0...360 deg
    public var splitShadowAmount: Double = 0.0     // 0...1
    public var monochromeAmount: Double = 0.0      // 0...1
    public var sepiaAmount: Double = 0.0           // 0...1
    public var fadeFilm: Double = 0.0              // 0...0.35 lifted matte blacks

    // 3. 3D LUT & Presets
    public var activePresetID: String? = nil
    public var customLUTPath: String? = nil
    public var customLUTName: String? = nil
    public var lutIntensity: Double = 1.0          // 0...1

    // 4. Detail, Optics & Finishing
    public var sharpen: Double = 0.0               // 0...2.0
    public var clarity: Double = 0.0               // -1.0...1.0
    public var dehaze: Double = 0.0                // -1.0...1.0
    public var noiseReduction: Double = 0.0        // 0...1.0
    public var vignetteIntensity: Double = 0.0     // -1.0...2.0
    public var vignetteRadius: Double = 1.4        // 0.4...3.0
    public var filmGrain: Double = 0.0             // 0...1.0
    public var bloomIntensity: Double = 0.0        // 0...1.0
    public var gaussianBlur: Double = 0.0          // 0...30.0 px

    // 5. Geometry & Transform
    public var cropRect: NormalizedRect = .full
    public var cropAspectPreset: CropAspectPreset = .free
    public var straightenDegrees: Double = 0.0     // -45...45
    public var quarterTurns: Int = 0               // 0, 1, 2, 3 (90° CW increments)
    public var flipHorizontal: Bool = false
    public var flipVertical: Bool = false
    public var perspectiveHorizontal: Double = 0.0 // -0.35...0.35
    public var perspectiveVertical: Double = 0.0   // -0.35...0.35

    // 6. AI Subject Isolation, Regional Frame Edits, Overlays & Freehand Drawing
    public var subjectIsolation: SubjectIsolationSettings = .off
    public var regionEdits: [RegionEditLayer] = []
    public var textOverlays: [TextOverlayItem] = []
    public var drawingStrokes: [DrawingStroke] = []

    // 7. Movie Timeline & Audio
    public var timeline: VideoTimelineSettings = .empty

    public static let identity = EditSettings()

    public init() {}

    public mutating func resetLight() {
        exposure = 0
        contrast = 1
        brightness = 0
        highlights = 0
        shadows = 0
        whites = 0
        blacks = 0
        gamma = 1
        toneCurve = .linear
    }

    public mutating func resetColor() {
        temperature = 6500
        tint = 0
        vibrance = 0
        saturation = 1
        hueDegrees = 0
        liftWheel = .zero
        gammaWheel = .zero
        gainWheel = .zero
        splitHighlightAmount = 0
        splitShadowAmount = 0
        monochromeAmount = 0
        sepiaAmount = 0
        fadeFilm = 0
        activePresetID = nil
        customLUTPath = nil
        customLUTName = nil
        lutIntensity = 1.0
    }

    public mutating func resetDetail() {
        sharpen = 0
        clarity = 0
        dehaze = 0
        noiseReduction = 0
        vignetteIntensity = 0
        vignetteRadius = 1.4
        filmGrain = 0
        bloomIntensity = 0
        gaussianBlur = 0
    }

    public mutating func resetGeometry() {
        cropRect = .full
        cropAspectPreset = .free
        straightenDegrees = 0
        quarterTurns = 0
        flipHorizontal = false
        flipVertical = false
        perspectiveHorizontal = 0
        perspectiveVertical = 0
    }

    public mutating func resetAllPreservingTimeline() {
        let savedTimeline = timeline
        self = EditSettings()
        self.timeline = savedTimeline
    }

    public var hasVisualEdits: Bool {
        var copyA = self
        copyA.timeline = .empty
        return copyA != EditSettings.identity
    }
}

// MARK: - .lucentra Sidecar Project File

public struct LucentraProjectFile: Codable, Sendable {
    public var schemaVersion: Int
    public var savedAt: Date
    public var mediaKind: MediaKind
    public var primaryMediaPath: String
    public var settings: EditSettings

    public init(
        schemaVersion: Int = 1,
        savedAt: Date = Date(),
        mediaKind: MediaKind,
        primaryMediaPath: String,
        settings: EditSettings
    ) {
        self.schemaVersion = schemaVersion
        self.savedAt = savedAt
        self.mediaKind = mediaKind
        self.primaryMediaPath = primaryMediaPath
        self.settings = settings
    }

    public func encodeJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public static func decodeJSON(_ data: Data) throws -> LucentraProjectFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LucentraProjectFile.self, from: data)
    }
}
