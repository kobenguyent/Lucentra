import XCTest
import CoreImage
import ImageIO
@testable import LucentraCore

final class RenderAndExportTests: XCTestCase {
    private func makeTestImage(width: Int = 240, height: Int = 160) -> CIImage {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let grad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(srgbRed: 0.15, green: 0.25, blue: 0.65, alpha: 1),
                CGColor(srgbRed: 0.92, green: 0.55, blue: 0.22, alpha: 1)
            ] as CFArray,
            locations: [0, 1]
        )!
        ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: width, y: height), options: [])
        return CIImage(cgImage: ctx.makeImage()!)
    }

    func testFullNonDestructiveRenderPipeline() {
        let engine = LucentraRenderEngine()
        let src = makeTestImage(width: 240, height: 160)

        var s = EditSettings()
        s.exposure = 0.45
        s.contrast = 1.18
        s.highlights = -0.2
        s.shadows = 0.25
        s.temperature = 7400
        s.vibrance = 0.3
        s.liftWheel = ColorWheelOffset(x: -0.15, y: 0.1, luminance: -0.02)
        s.gammaWheel = ColorWheelOffset(x: 0.05, y: 0.05, luminance: 0.02)
        s.gainWheel = ColorWheelOffset(x: 0.18, y: 0.04, luminance: 0.03)
        s.splitShadowAmount = 0.25
        s.splitHighlightAmount = 0.22
        s.toneCurve = ToneCurveSettings(blacksY: 0.03, shadowsY: 0.26, midtonesY: 0.52, highlightsY: 0.77, whitesY: 0.97)
        s.sharpen = 0.4
        s.clarity = 0.25
        s.dehaze = 0.15
        s.vignetteIntensity = 0.4
        s.filmGrain = 0.2
        s.bloomIntensity = 0.15
        s.quarterTurns = 1 // 240x160 -> 160x240
        s.cropRect = NormalizedRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
        s.textOverlays = [TextOverlayItem(text: "LUCENTRA TEST", hasBackground: true)]
        s.drawingStrokes = [
            DrawingStroke(style: .pen, points: [NormalizedPoint(x: 0.2, y: 0.2), NormalizedPoint(x: 0.8, y: 0.8)]),
            DrawingStroke(style: .mosaicCensor, points: [NormalizedPoint(x: 0.4, y: 0.4), NormalizedPoint(x: 0.6, y: 0.6)])
        ]

        let rendered = engine.render(source: src, settings: s)
        guard let cg = engine.makeCGImage(from: rendered) else {
            return XCTFail("Expected rendered CGImage")
        }
        // Rotated 90° (160x240) then cropped 80% -> ~128x192
        XCTAssertEqual(cg.width, 128, accuracy: 2)
        XCTAssertEqual(cg.height, 192, accuracy: 2)

        let hist = HistogramAnalyzer.compute(from: rendered, context: engine.context)
        XCTAssertEqual(hist.red.count, 256)
        XCTAssertEqual(hist.luminance.count, 256)
        XCTAssertGreaterThan(hist.meanLuminance, 0.01)
    }

    func testAutoEnhanceProducesValidAdjustments() {
        let engine = LucentraRenderEngine()
        let darkImage = CIImage(color: CIColor(red: 0.12, green: 0.12, blue: 0.14))
            .cropped(to: CGRect(x: 0, y: 0, width: 120, height: 120))
        let enhanced = engine.computeAutoEnhance(for: darkImage)
        XCTAssertGreaterThan(enhanced.exposure, 0.1)
    }

    func testPhotoExportAcrossMultipleFormats() throws {
        let src = makeTestImage(width: 200, height: 120)
        var settings = EditSettings()
        settings.contrast = 1.15
        settings.textOverlays = [TextOverlayItem(text: "Export Check")]

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LucentraPhotoExportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let formats: [PhotoExportFormat] = [.jpeg, .png, .heic, .tiff, .bmp, .gif, .pdf]
        for fmt in formats {
            let outURL = tmpDir.appendingPathComponent("out.\(fmt.fileExtension)")
            let opts = PhotoExportOptions(
                format: fmt,
                quality: 0.88,
                colorSpace: .displayP3,
                resizePreset: .custom,
                customMaxEdge: 160
            )
            try PhotoExportService.export(
                sourceImage: src,
                sourceURL: nil,
                settings: settings,
                options: opts,
                destinationURL: outURL
            )

            let attrs = try FileManager.default.attributesOfItem(atPath: outURL.path)
            let bytes = (attrs[.size] as? NSNumber)?.intValue ?? 0
            XCTAssertGreaterThan(bytes, 100, "Exported \(fmt.rawValue) should be non-empty")

            if fmt != .pdf {
                let reloaded = try PhotoExportService.loadCIImage(from: outURL)
                XCTAssertEqual(Int(reloaded.extent.width), 160, accuracy: 2, "Resized width for \(fmt.rawValue)")
            }
        }
    }
}
