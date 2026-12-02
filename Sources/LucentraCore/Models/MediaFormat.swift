import Foundation
import UniformTypeIdentifiers
import AVFoundation
import ImageIO

public enum MediaKind: String, Codable, Sendable, CaseIterable {
    case photo
    case movie
}

public enum MediaFormatRegistry {
    public static let photoExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff",
        "webp", "gif", "bmp", "exr", "jp2", "ico", "psd", "pdf",
        // Camera RAW formats natively supported by Apple CoreImage / ImageIO
        "dng", "cr2", "cr3", "nef", "nrw", "arw", "srf", "sr2",
        "raf", "orf", "rw2", "pef", "srw", "raw"
    ]

    public static let rawPhotoExtensions: Set<String> = [
        "dng", "cr2", "cr3", "nef", "nrw", "arw", "srf", "sr2",
        "raf", "orf", "rw2", "pef", "srw", "raw"
    ]

    public static let movieExtensions: Set<String> = [
        "mov", "mp4", "m4v", "mpeg", "mpg", "3gp", "3g2", "ts", "mts", "m2ts", "avi"
    ]

    public static let audioExtensions: Set<String> = [
        "m4a", "mp3", "wav", "aac", "aiff", "aif", "flac", "caf"
    ]

    public static let lutExtensions: Set<String> = ["cube"]
    public static let projectExtension: String = "lucentra"

    public static var allMediaExtensions: Set<String> {
        photoExtensions.union(movieExtensions)
    }

    public static func mediaKind(for url: URL) -> MediaKind? {
        let ext = url.pathExtension.lowercased()
        if photoExtensions.contains(ext) { return .photo }
        if movieExtensions.contains(ext) { return .movie }
        if let type = UTType(filenameExtension: ext) {
            if type.conforms(to: .image) || type.conforms(to: .rawImage) {
                return .photo
            }
            if type.conforms(to: .movie) || type.conforms(to: .video) || type.conforms(to: .audiovisualContent) {
                return .movie
            }
        }
        return nil
    }

    public static func isRAWPhoto(_ url: URL) -> Bool {
        rawPhotoExtensions.contains(url.pathExtension.lowercased())
    }

    public static var openableContentTypes: [UTType] {
        var types: [UTType] = [
            .image, .jpeg, .png, .heic, .heif, .tiff, .gif, .bmp, .webP, .rawImage, .pdf,
            .movie, .mpeg4Movie, .quickTimeMovie, .video, .audiovisualContent
        ]
        for ext in ["m4v", "exr", "dng", "cr2", "cr3", "nef", "arw", "raf", "orf", "rw2", "mts", "ts", "3gp", "lucentra"] {
            if let t = UTType(filenameExtension: ext), !types.contains(t) {
                types.append(t)
            }
        }
        return types
    }

    public static var audioContentTypes: [UTType] {
        var types: [UTType] = [.audio, .mp3, .mpeg4Audio, .wav, .aiff]
        for ext in ["m4a", "aac", "flac", "caf"] {
            if let t = UTType(filenameExtension: ext), !types.contains(t) {
                types.append(t)
            }
        }
        return types
    }

    public static var lutContentTypes: [UTType] {
        var types: [UTType] = [.plainText, .data]
        if let cube = UTType(filenameExtension: "cube") {
            types.insert(cube, at: 0)
        }
        return types
    }
}

public enum ExportColorSpace: String, Codable, CaseIterable, Identifiable, Sendable {
    case sRGB = "sRGB"
    case displayP3 = "Display P3"
    case adobeRGB = "Adobe RGB (1998)"

    public var id: String { rawValue }

    public var cgColorSpace: CGColorSpace {
        switch self {
        case .sRGB:
            return CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        case .displayP3:
            return CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        case .adobeRGB:
            return CGColorSpace(name: CGColorSpace.adobeRGB1998) ?? CGColorSpaceCreateDeviceRGB()
        }
    }
}

public enum PhotoExportFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case jpeg = "JPEG"
    case png = "PNG"
    case heic = "HEIC"
    case tiff = "TIFF"
    case bmp = "BMP"
    case gif = "GIF"
    case pdf = "PDF"

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .heic: return "heic"
        case .tiff: return "tiff"
        case .bmp: return "bmp"
        case .gif: return "gif"
        case .pdf: return "pdf"
        }
    }

    public var utType: UTType {
        switch self {
        case .jpeg: return .jpeg
        case .png: return .png
        case .heic: return .heic
        case .tiff: return .tiff
        case .bmp: return .bmp
        case .gif: return .gif
        case .pdf: return .pdf
        }
    }

    public var supportsLossyQuality: Bool {
        switch self {
        case .jpeg, .heic: return true
        default: return false
        }
    }

    public var supportsAlpha: Bool {
        switch self {
        case .png, .heic, .tiff, .gif: return true
        default: return false
        }
    }

    public var summary: String {
        switch self {
        case .jpeg: return "Universal web & print delivery"
        case .png: return "Lossless with full transparency"
        case .heic: return "High efficiency Apple hardware format"
        case .tiff: return "Archival print & studio mastering"
        case .bmp: return "Uncompressed bitmap raster"
        case .gif: return "Compact indexed graphics"
        case .pdf: return "Vector-wrapped print document"
        }
    }
}

public enum PhotoResizePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case original = "Original"
    case uhd4K = "4K (3840px)"
    case qhd2K = "2K (2560px)"
    case fullHD = "Full HD (1920px)"
    case webLarge = "Web (1280px)"
    case custom = "Custom Max Edge"

    public var id: String { rawValue }

    public var maxDimension: CGFloat? {
        switch self {
        case .original: return nil
        case .uhd4K: return 3840
        case .qhd2K: return 2560
        case .fullHD: return 1920
        case .webLarge: return 1280
        case .custom: return nil
        }
    }
}

public struct PhotoExportOptions: Codable, Sendable, Equatable {
    public var format: PhotoExportFormat = .jpeg
    public var quality: Double = 0.92
    public var colorSpace: ExportColorSpace = .displayP3
    public var resizePreset: PhotoResizePreset = .original
    public var customMaxEdge: Int = 2048
    public var preserveMetadata: Bool = true
    public var stripGPS: Bool = false

    public init(
        format: PhotoExportFormat = .jpeg,
        quality: Double = 0.92,
        colorSpace: ExportColorSpace = .displayP3,
        resizePreset: PhotoResizePreset = .original,
        customMaxEdge: Int = 2048,
        preserveMetadata: Bool = true,
        stripGPS: Bool = false
    ) {
        self.format = format
        self.quality = quality
        self.colorSpace = colorSpace
        self.resizePreset = resizePreset
        self.customMaxEdge = customMaxEdge
        self.preserveMetadata = preserveMetadata
        self.stripGPS = stripGPS
    }
}

public enum VideoExportFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case mp4H264 = "MP4 (H.264)"
    case mp4HEVC = "MP4 (H.265 HEVC)"
    case movProRes422 = "MOV (Apple ProRes 422)"
    case movProRes422HQ = "MOV (Apple ProRes 422 HQ)"
    case movH264 = "MOV (H.264)"
    case movHEVC = "MOV (H.265 HEVC)"
    case m4v = "M4V (Apple Video)"
    case animatedGIF = "Animated GIF"
    case audioM4A = "Audio Only (M4A AAC)"
    case audioWAV = "Audio Only (WAV PCM)"

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .mp4H264, .mp4HEVC: return "mp4"
        case .movProRes422, .movProRes422HQ, .movH264, .movHEVC: return "mov"
        case .m4v: return "m4v"
        case .animatedGIF: return "gif"
        case .audioM4A: return "m4a"
        case .audioWAV: return "wav"
        }
    }

    public var avFileType: AVFileType? {
        switch self {
        case .mp4H264, .mp4HEVC: return .mp4
        case .movProRes422, .movProRes422HQ, .movH264, .movHEVC: return .mov
        case .m4v: return .m4v
        case .audioM4A: return .m4a
        case .audioWAV: return .wav
        case .animatedGIF: return nil
        }
    }

    public var videoCodec: AVVideoCodecType? {
        switch self {
        case .mp4H264, .movH264, .m4v: return .h264
        case .mp4HEVC, .movHEVC: return .hevc
        case .movProRes422: return .proRes422
        case .movProRes422HQ: return .proRes422HQ
        case .animatedGIF, .audioM4A, .audioWAV: return nil
        }
    }

    public var isAudioOnly: Bool {
        self == .audioM4A || self == .audioWAV
    }

    public var isGIF: Bool {
        self == .animatedGIF
    }

    public var utType: UTType {
        switch self {
        case .mp4H264, .mp4HEVC: return .mpeg4Movie
        case .movProRes422, .movProRes422HQ, .movH264, .movHEVC: return .quickTimeMovie
        case .m4v: return UTType(filenameExtension: "m4v") ?? .mpeg4Movie
        case .animatedGIF: return .gif
        case .audioM4A: return .mpeg4Audio
        case .audioWAV: return .wav
        }
    }

    public var summary: String {
        switch self {
        case .mp4H264: return "Maximum compatibility across web & devices"
        case .mp4HEVC: return "Smaller file size, high efficiency 10-bit ready"
        case .movProRes422: return "Cinema post-production broadcast master"
        case .movProRes422HQ: return "Highest fidelity cinema mastering codec"
        case .movH264: return "QuickTime container with H.264"
        case .movHEVC: return "QuickTime container with H.265 HEVC"
        case .m4v: return "Apple ecosystem & QuickTime delivery"
        case .animatedGIF: return "Looping animated GIF from trimmed timeline"
        case .audioM4A: return "Extract edited audio mix as compressed AAC"
        case .audioWAV: return "Extract edited audio mix as uncompressed PCM"
        }
    }
}

public enum VideoResolutionPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case source = "Match Source"
    case uhd4K = "4K UHD (3840×2160)"
    case fullHD = "1080p Full HD (1920×1080)"
    case hd720 = "720p HD (1280×720)"
    case verticalReels = "Vertical 9:16 (1080×1920)"
    case square = "Square 1:1 (1080×1080)"

    public var id: String { rawValue }

    public func targetSize(for sourceSize: CGSize) -> CGSize {
        let safeW = max(16, sourceSize.width)
        let safeH = max(16, sourceSize.height)
        switch self {
        case .source:
            return Self.evenSize(CGSize(width: safeW, height: safeH))
        case .uhd4K:
            return Self.fitSize(source: CGSize(width: safeW, height: safeH), maxBounds: CGSize(width: 3840, height: 2160))
        case .fullHD:
            return Self.fitSize(source: CGSize(width: safeW, height: safeH), maxBounds: CGSize(width: 1920, height: 1080))
        case .hd720:
            return Self.fitSize(source: CGSize(width: safeW, height: safeH), maxBounds: CGSize(width: 1280, height: 720))
        case .verticalReels:
            return CGSize(width: 1080, height: 1920)
        case .square:
            return CGSize(width: 1080, height: 1080)
        }
    }

    private static func fitSize(source: CGSize, maxBounds: CGSize) -> CGSize {
        let scale = min(maxBounds.width / source.width, maxBounds.height / source.height)
        return evenSize(CGSize(width: source.width * scale, height: source.height * scale))
    }

    private static func evenSize(_ size: CGSize) -> CGSize {
        let w = max(16, Int(round(size.width / 2.0)) * 2)
        let h = max(16, Int(round(size.height / 2.0)) * 2)
        return CGSize(width: w, height: h)
    }
}

public enum VideoFrameRatePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case source = "Match Source"
    case fps24 = "24 fps (Cinema)"
    case fps30 = "30 fps (Standard)"
    case fps60 = "60 fps (Smooth)"

    public var id: String { rawValue }

    public var value: Double? {
        switch self {
        case .source: return nil
        case .fps24: return 24
        case .fps30: return 30
        case .fps60: return 60
        }
    }
}

public struct VideoExportOptions: Codable, Sendable, Equatable {
    public var format: VideoExportFormat = .mp4H264
    public var resolution: VideoResolutionPreset = .source
    public var frameRate: VideoFrameRatePreset = .source
    public var quality: Double = 0.85
    public var includeAudio: Bool = true
    public var gifFPS: Int = 12
    public var gifMaxWidth: Int = 640

    public init(
        format: VideoExportFormat = .mp4H264,
        resolution: VideoResolutionPreset = .source,
        frameRate: VideoFrameRatePreset = .source,
        quality: Double = 0.85,
        includeAudio: Bool = true,
        gifFPS: Int = 12,
        gifMaxWidth: Int = 640
    ) {
        self.format = format
        self.resolution = resolution
        self.frameRate = frameRate
        self.quality = quality
        self.includeAudio = includeAudio
        self.gifFPS = gifFPS
        self.gifMaxWidth = gifMaxWidth
    }
}

public struct MediaMetadata: Sendable, Equatable {
    public var fileName: String
    public var fileExtension: String
    public var fileSizeBytes: Int64
    public var kind: MediaKind
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var colorProfile: String?
    public var durationSeconds: Double?
    public var frameRate: Double?
    public var videoCodec: String?
    public var audioSummary: String?
    public var cameraMake: String?
    public var cameraModel: String?
    public var lensModel: String?
    public var iso: String?
    public var aperture: String?
    public var shutterSpeed: String?
    public var captureDate: String?
    public var isRAW: Bool

    public init(
        fileName: String = "",
        fileExtension: String = "",
        fileSizeBytes: Int64 = 0,
        kind: MediaKind = .photo,
        pixelWidth: Int = 0,
        pixelHeight: Int = 0,
        colorProfile: String? = nil,
        durationSeconds: Double? = nil,
        frameRate: Double? = nil,
        videoCodec: String? = nil,
        audioSummary: String? = nil,
        cameraMake: String? = nil,
        cameraModel: String? = nil,
        lensModel: String? = nil,
        iso: String? = nil,
        aperture: String? = nil,
        shutterSpeed: String? = nil,
        captureDate: String? = nil,
        isRAW: Bool = false
    ) {
        self.fileName = fileName
        self.fileExtension = fileExtension
        self.fileSizeBytes = fileSizeBytes
        self.kind = kind
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.colorProfile = colorProfile
        self.durationSeconds = durationSeconds
        self.frameRate = frameRate
        self.videoCodec = videoCodec
        self.audioSummary = audioSummary
        self.cameraMake = cameraMake
        self.cameraModel = cameraModel
        self.lensModel = lensModel
        self.iso = iso
        self.aperture = aperture
        self.shutterSpeed = shutterSpeed
        self.captureDate = captureDate
        self.isRAW = isRAW
    }

    public var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)
    }

    public var dimensionsText: String {
        "\(pixelWidth) × \(pixelHeight)"
    }

    public static func inspectPhoto(at url: URL) -> MediaMetadata {
        let attrs = (try? FileManager.default.attributesOfItem(atPath: url.path)) ?? [:]
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        var meta = MediaMetadata(
            fileName: url.lastPathComponent,
            fileExtension: url.pathExtension.uppercased(),
            fileSizeBytes: size,
            kind: .photo,
            isRAW: MediaFormatRegistry.isRAWPhoto(url)
        )

        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return meta
        }

        meta.pixelWidth = props[kCGImagePropertyPixelWidth] as? Int ?? 0
        meta.pixelHeight = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        meta.colorProfile = props[kCGImagePropertyProfileName] as? String

        if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            meta.cameraMake = tiff[kCGImagePropertyTIFFMake] as? String
            meta.cameraModel = tiff[kCGImagePropertyTIFFModel] as? String
            meta.captureDate = tiff[kCGImagePropertyTIFFDateTime] as? String
        }
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            meta.lensModel = exif[kCGImagePropertyExifLensModel] as? String
            if let isoArr = exif[kCGImagePropertyExifISOSpeedRatings] as? [Int], let first = isoArr.first {
                meta.iso = "ISO \(first)"
            }
            if let fNumber = exif[kCGImagePropertyExifFNumber] as? Double {
                meta.aperture = String(format: "f/%.1f", fNumber)
            }
            if let exp = exif[kCGImagePropertyExifExposureTime] as? Double, exp > 0 {
                if exp < 1.0 {
                    meta.shutterSpeed = "1/\(Int(round(1.0 / exp)))s"
                } else {
                    meta.shutterSpeed = String(format: "%.1fs", exp)
                }
            }
            if meta.captureDate == nil {
                meta.captureDate = exif[kCGImagePropertyExifDateTimeOriginal] as? String
            }
        }
        return meta
    }

    public static func inspectMovie(at url: URL) async -> MediaMetadata {
        let attrs = (try? FileManager.default.attributesOfItem(atPath: url.path)) ?? [:]
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        var meta = MediaMetadata(
            fileName: url.lastPathComponent,
            fileExtension: url.pathExtension.uppercased(),
            fileSizeBytes: size,
            kind: .movie
        )

        let asset = AVURLAsset(url: url)
        if let duration = try? await asset.load(.duration), duration.isNumeric {
            meta.durationSeconds = max(0, duration.seconds)
        }
        if let videoTrack = try? await asset.loadTracks(withMediaType: .video).first {
            let natural = (try? await videoTrack.load(.naturalSize)) ?? .zero
            let transform = (try? await videoTrack.load(.preferredTransform)) ?? .identity
            let oriented = natural.applying(transform)
            meta.pixelWidth = Int(abs(oriented.width).rounded())
            meta.pixelHeight = Int(abs(oriented.height).rounded())
            if let fps = try? await videoTrack.load(.nominalFrameRate), fps > 0 {
                meta.frameRate = Double(fps)
            }
            if let descs = try? await videoTrack.load(.formatDescriptions), let first = descs.first {
                let sub = CMFormatDescriptionGetMediaSubType(first)
                meta.videoCodec = fourCCString(sub)
            }
        }
        if let audioTracks = try? await asset.loadTracks(withMediaType: .audio), !audioTracks.isEmpty {
            if let first = audioTracks.first,
               let descs = try? await first.load(.formatDescriptions),
               let desc = descs.first,
               let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee {
                let khz = String(format: "%.1f kHz", asbd.mSampleRate / 1000.0)
                let ch = asbd.mChannelsPerFrame == 1 ? "Mono" : (asbd.mChannelsPerFrame == 2 ? "Stereo" : "\(asbd.mChannelsPerFrame)ch")
                meta.audioSummary = "\(ch) · \(khz)"
            } else {
                meta.audioSummary = "\(audioTracks.count) track(s)"
            }
        } else {
            meta.audioSummary = "No Audio"
        }
        return meta
    }

    private static func fourCCString(_ code: FourCharCode) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ]
        let raw = String(bytes: bytes, encoding: .macOSRoman)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch raw.lowercased() {
        case "avc1": return "H.264 (AVC)"
        case "hvc1", "hev1": return "H.265 (HEVC)"
        case "apcn": return "Apple ProRes 422"
        case "apch": return "Apple ProRes 422 HQ"
        case "ap4h": return "Apple ProRes 4444"
        case "mp4v": return "MPEG-4"
        default: return raw.isEmpty ? "Unknown" : raw
        }
    }
}
