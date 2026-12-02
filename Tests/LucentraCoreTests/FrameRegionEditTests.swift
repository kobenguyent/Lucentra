import XCTest
import AVFoundation
import CoreImage
import CoreGraphics
@testable import LucentraCore

final class FrameRegionEditTests: XCTestCase {
    private func samplePixel(in cgImage: CGImage, normX: Double, normY: Double) -> (r: UInt8, g: UInt8, b: UInt8) {
        let w = cgImage.width
        let h = cgImage.height
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(
            data: &buf,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

        let px = max(0, min(w - 1, Int(normX * Double(w))))
        let py = max(0, min(h - 1, Int(normY * Double(h))))
        let offset = (py * w + px) * 4
        return (buf[offset], buf[offset + 1], buf[offset + 2])
    }

    private func makeCheckerboardCIImage(width: Int = 200, height: Int = 200) -> CIImage {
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
        let cell = 10
        for y in stride(from: 0, to: height, by: cell) {
            for x in stride(from: 0, to: width, by: cell) {
                let isWhite = ((x / cell) + (y / cell)) % 2 == 0
                ctx.setFillColor(isWhite ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1) : CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
                ctx.fill(CGRect(x: x, y: y, width: cell, height: cell))
            }
        }
        return CIImage(cgImage: ctx.makeImage()!)
    }

    func testSingleFrameScopeMatchesOnlyTargetFrame() {
        let fps = 30.0
        // User pauses mid-way through frame #10 (e.g. 0.348s) -> snaps to exact frame #10 start (10/30s)
        let snapped = FrameTimeScope.snapToFrameTime(0.348, frameRate: fps)
        XCTAssertEqual(snapped, 10.0 / 30.0, accuracy: 0.0001)

        let scope = FrameTimeScope.singleFrame(timeSeconds: snapped, frameRate: fps)
        XCTAssertEqual(scope.frameNumber, 10)
        XCTAssertFalse(scope.matches(timeSeconds: 9.0 / 30.0), "Frame #9 must NOT match Frame #10 scope")
        XCTAssertTrue(scope.matches(timeSeconds: 10.0 / 30.0), "Frame #10 MUST match Frame #10 scope")
        XCTAssertFalse(scope.matches(timeSeconds: 11.0 / 30.0), "Frame #11 must NOT match Frame #10 scope")
    }

    func testRegionBlurAndColorAdjustAffectOnlyTargetRegionOnTargetFrame() {
        let engine = LucentraRenderEngine()
        let src = makeCheckerboardCIImage(width: 200, height: 200)
        let fps = 30.0
        let targetTime = 5.0 / fps

        var settings = EditSettings()
        settings.regionEdits = [
            RegionEditLayer(
                name: "Blur Frame #5",
                rect: NormalizedRect(x: 0.25, y: 0.25, width: 0.50, height: 0.50),
                shape: .rectangle,
                feather: 0.0,
                effect: .gaussianBlur,
                blurRadius: 18.0,
                scope: .singleFrame(timeSeconds: targetTime, frameRate: fps)
            )
        ]

        // Frame #4 (untouched): crisp white/black checkerboard cell at center-ish (0.52, 0.52) is near 0 or 255
        let cgBefore = engine.makeCGImage(from: engine.render(source: src, settings: settings, currentTimeSeconds: 4.0 / fps))!
        let cgTarget = engine.makeCGImage(from: engine.render(source: src, settings: settings, currentTimeSeconds: 5.0 / fps))!
        let cgAfter  = engine.makeCGImage(from: engine.render(source: src, settings: settings, currentTimeSeconds: 6.0 / fps))!

        // Inside the region (center white cell at ~0.525, 0.525):
        let pBeforeInside = samplePixel(in: cgBefore, normX: 0.525, normY: 0.525)
        let pTargetInside = samplePixel(in: cgTarget, normX: 0.525, normY: 0.525)
        let pAfterInside  = samplePixel(in: cgAfter,  normX: 0.525, normY: 0.525)

        // Unblurred checkerboard pixel is extreme (near 0 or 255); linear-light Gaussian blur of 50/50 B&W averages to 0.5 linear (~187 sRGB)
        XCTAssertTrue(pBeforeInside.r < 20 || pBeforeInside.r > 235, "Frame #4 inside region must stay crisp, got \(pBeforeInside.r)")
        XCTAssertTrue(pAfterInside.r < 20 || pAfterInside.r > 235, "Frame #6 inside region must stay crisp, got \(pAfterInside.r)")
        XCTAssertTrue((60...215).contains(Int(pTargetInside.r)), "Frame #5 inside region must be blurred away from pure black/white, got \(pTargetInside.r)")

        // Outside the region (corner 0.025, 0.025) on Frame #5 must remain completely unblurred!
        let pTargetOutside = samplePixel(in: cgTarget, normX: 0.025, normY: 0.025)
        XCTAssertTrue(pTargetOutside.r < 20 || pTargetOutside.r > 235, "Frame #5 outside region must remain sharp, got \(pTargetOutside.r)")
    }

    func testExportedVideoContainsRegionEditStrictlyOnSingleFrame() async throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LucentraSingleFrameVideo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // 1. Create a 15-frame 30fps solid-BLUE source video
        let srcURL = tmpDir.appendingPathComponent("blue_source.mp4")
        let width = 240
        let height = 160
        let fps: Int32 = 30
        let writer = try AVAssetWriter(outputURL: srcURL, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        for i in 0..<15 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            var pb: CVPixelBuffer?
            CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, nil, &pb)
            guard let pixelBuffer = pb else { continue }
            CVPixelBufferLockBaseAddress(pixelBuffer, [])
            if let ctx = CGContext(
                data: CVPixelBufferGetBaseAddress(pixelBuffer),
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ) {
                ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.10, blue: 0.92, alpha: 1))
                ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
            adaptor.append(pixelBuffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
        }
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed)

        // 2. Apply a bright RED region edit ONLY on Frame #6 (center region [0.3..0.7, 0.3..0.7])
        let targetTime = 6.0 / Double(fps)
        var settings = EditSettings()
        settings.regionEdits = [
            RegionEditLayer(
                name: "Redact Frame #6",
                rect: NormalizedRect(x: 0.30, y: 0.30, width: 0.40, height: 0.40),
                shape: .rectangle,
                feather: 0.0,
                effect: .solidRedact,
                redactColor: RGBAColor(red: 0.95, green: 0.08, blue: 0.08, alpha: 1.0),
                scope: .singleFrame(timeSeconds: targetTime, frameRate: Double(fps))
            )
        ]
        settings.timeline = VideoTimelineSettings(segments: [
            TimelineClipSegment(sourcePath: srcURL.path, displayName: "blue_source.mp4", sourceDuration: 0.5)
        ])

        let outURL = tmpDir.appendingPathComponent("single_frame_edited.mp4")
        try await VideoExportService.export(
            settings: settings,
            options: VideoExportOptions(format: .mp4H264, resolution: .source, frameRate: .fps30, quality: 0.95, includeAudio: false),
            destinationURL: outURL,
            progress: { _ in }
        )

        // 3. Inspect Frame #5, Frame #6, and Frame #7 from the exported MP4!
        let asset = AVURLAsset(url: outURL)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero

        let f5 = try await gen.image(at: CMTime(value: 5, timescale: fps)).image
        let f6 = try await gen.image(at: CMTime(value: 6, timescale: fps)).image
        let f7 = try await gen.image(at: CMTime(value: 7, timescale: fps)).image

        let f5Center = samplePixel(in: f5, normX: 0.5, normY: 0.5)
        let f6Center = samplePixel(in: f6, normX: 0.5, normY: 0.5)
        let f6Corner = samplePixel(in: f6, normX: 0.08, normY: 0.08)
        let f7Center = samplePixel(in: f7, normX: 0.5, normY: 0.5)

        // Frame #5 must remain BLUE
        XCTAssertGreaterThan(f5Center.b, 180, "Frame #5 center must stay blue")
        XCTAssertLessThan(f5Center.r, 60, "Frame #5 center must not be red")

        // Frame #6 center MUST be RED, while corner MUST stay BLUE
        XCTAssertGreaterThan(f6Center.r, 180, "Frame #6 center must have the red region edit")
        XCTAssertLessThan(f6Center.b, 60, "Frame #6 center must not stay blue")
        XCTAssertGreaterThan(f6Corner.b, 180, "Frame #6 outside region must stay blue")

        // Frame #7 must remain BLUE
        XCTAssertGreaterThan(f7Center.b, 180, "Frame #7 center must stay blue")
        XCTAssertLessThan(f7Center.r, 60, "Frame #7 center must not be red")
    }
}
