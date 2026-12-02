import XCTest
@testable import LucentraCore

final class MediaFormatTests: XCTestCase {
    func testPhotoAndMovieExtensionRecognition() {
        let photoExts = ["jpg", "jpeg", "png", "heic", "heif", "tiff", "webp", "gif", "bmp", "exr", "dng", "cr3", "nef", "arw", "raf"]
        for ext in photoExts {
            let url = URL(fileURLWithPath: "/tmp/sample.\(ext)")
            XCTAssertEqual(MediaFormatRegistry.mediaKind(for: url), .photo, "Expected .\(ext) to be photo")
        }

        let movieExts = ["mov", "mp4", "m4v", "mpeg", "mpg", "3gp", "ts", "mts", "avi"]
        for ext in movieExts {
            let url = URL(fileURLWithPath: "/tmp/sample.\(ext)")
            XCTAssertEqual(MediaFormatRegistry.mediaKind(for: url), .movie, "Expected .\(ext) to be movie")
        }

        XCTAssertTrue(MediaFormatRegistry.isRAWPhoto(URL(fileURLWithPath: "/tmp/shot.dng")))
        XCTAssertTrue(MediaFormatRegistry.isRAWPhoto(URL(fileURLWithPath: "/tmp/shot.CR3")))
        XCTAssertFalse(MediaFormatRegistry.isRAWPhoto(URL(fileURLWithPath: "/tmp/shot.jpg")))
        XCTAssertNil(MediaFormatRegistry.mediaKind(for: URL(fileURLWithPath: "/tmp/notes.txt")))
    }

    func testVideoResolutionPresetsProduceEvenDimensions() {
        let oddSource = CGSize(width: 1921, height: 1081)
        for preset in VideoResolutionPreset.allCases {
            let out = preset.targetSize(for: oddSource)
            XCTAssertEqual(Int(out.width) % 2, 0, "Width must be even for \(preset.rawValue)")
            XCTAssertEqual(Int(out.height) % 2, 0, "Height must be even for \(preset.rawValue)")
            XCTAssertGreaterThanOrEqual(out.width, 16)
            XCTAssertGreaterThanOrEqual(out.height, 16)
        }
        XCTAssertEqual(VideoResolutionPreset.verticalReels.targetSize(for: oddSource), CGSize(width: 1080, height: 1920))
        XCTAssertEqual(VideoResolutionPreset.square.targetSize(for: oddSource), CGSize(width: 1080, height: 1080))
    }

    func testProjectFileJSONRoundTrip() throws {
        var settings = EditSettings()
        settings.exposure = 0.85
        settings.contrast = 1.25
        settings.liftWheel = ColorWheelOffset(x: -0.2, y: 0.15, luminance: -0.05)
        settings.toneCurve = ToneCurveSettings(blacksY: 0.04, shadowsY: 0.28, midtonesY: 0.55, highlightsY: 0.77, whitesY: 0.96)
        settings.textOverlays = [TextOverlayItem(text: "Lucentra Film", fontSize: 64)]
        settings.timeline.segments = [
            TimelineClipSegment(sourcePath: "/tmp/a.mp4", displayName: "a.mp4", sourceDuration: 10, trimStart: 1, trimEnd: 8, speed: 1.5)
        ]

        let project = LucentraProjectFile(
            mediaKind: .movie,
            primaryMediaPath: "/tmp/a.mp4",
            settings: settings
        )
        let data = try project.encodeJSON()
        let decoded = try LucentraProjectFile.decodeJSON(data)

        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertEqual(decoded.mediaKind, .movie)
        XCTAssertEqual(decoded.primaryMediaPath, "/tmp/a.mp4")
        XCTAssertEqual(decoded.settings, settings)
    }

    func testStudioPresetsExistAndApplyCleanly() {
        XCTAssertGreaterThanOrEqual(StudioPresetLibrary.all.count, 16)
        var base = EditSettings()
        base.quarterTurns = 1
        base.textOverlays = [TextOverlayItem(text: "Keep Me")]

        for preset in StudioPresetLibrary.all {
            let applied = preset.applying(to: base)
            XCTAssertEqual(applied.activePresetID, preset.id)
            // Preserves geometry & overlays
            XCTAssertEqual(applied.quarterTurns, 1)
            XCTAssertEqual(applied.textOverlays.count, 1)
        }
    }
}
