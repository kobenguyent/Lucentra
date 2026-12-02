import XCTest
import AVFoundation
import CoreGraphics
@testable import LucentraCore

final class VideoPipelineTests: XCTestCase {
    private func createSyntheticTestMovie(at url: URL, frameCount: Int = 24, fps: Int32 = 24) async throws {
        let width = 320
        let height = 180
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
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
        for i in 0..<frameCount {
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
                let t = CGFloat(i) / CGFloat(max(1, frameCount - 1))
                ctx.setFillColor(CGColor(srgbRed: 0.1 + t * 0.7, green: 0.25, blue: 0.85 - t * 0.5, alpha: 1))
                ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
            let pts = CMTime(value: CMTimeValue(i), timescale: fps)
            adaptor.append(pixelBuffer, withPresentationTime: pts)
        }

        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed)
    }

    func testVideoTrimRetimeGradeAndMultiFormatExport() async throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LucentraVideoTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let srcURL = tmpDir.appendingPathComponent("source.mp4")
        try await createSyntheticTestMovie(at: srcURL, frameCount: 30, fps: 30)

        let meta = await MediaMetadata.inspectMovie(at: srcURL)
        XCTAssertEqual(meta.kind, .movie)
        XCTAssertEqual(meta.pixelWidth, 320)
        XCTAssertEqual(meta.pixelHeight, 180)
        XCTAssertGreaterThan(meta.durationSeconds ?? 0, 0.8)

        // Trim + split into 2 segments with dip-to-black transition & grading
        var settings = EditSettings()
        settings.exposure = 0.25
        settings.saturation = 1.2
        settings.textOverlays = [TextOverlayItem(text: "CINEMA", startTimeSeconds: 0, endTimeSeconds: 2.0)]
        settings.timeline = VideoTimelineSettings(
            segments: [
                TimelineClipSegment(sourcePath: srcURL.path, displayName: "Part 1", sourceDuration: 1.0, trimStart: 0.0, trimEnd: 0.5, speed: 1.0),
                TimelineClipSegment(sourcePath: srcURL.path, displayName: "Part 2", sourceDuration: 1.0, trimStart: 0.5, trimEnd: 1.0, speed: 2.0)
            ],
            transitionStyle: .fadeToBlack,
            transitionDuration: 0.2
        )

        // 1. Export MP4 (H.264)
        let outMP4 = tmpDir.appendingPathComponent("edited.mp4")
        try await VideoExportService.export(
            settings: settings,
            options: VideoExportOptions(format: .mp4H264, resolution: .source, frameRate: .fps24, quality: 0.8, includeAudio: false),
            destinationURL: outMP4,
            progress: { _ in }
        )
        let mp4Meta = await MediaMetadata.inspectMovie(at: outMP4)
        XCTAssertEqual(mp4Meta.pixelWidth, 320)
        XCTAssertEqual(mp4Meta.pixelHeight, 180)
        // 0.5s at 1x + 0.5s at 2x = ~0.75s
        XCTAssertEqual(mp4Meta.durationSeconds ?? 0, 0.75, accuracy: 0.2)

        // 2. Export Animated GIF
        let outGIF = tmpDir.appendingPathComponent("edited.gif")
        try await VideoExportService.export(
            settings: settings,
            options: VideoExportOptions(format: .animatedGIF, gifFPS: 8, gifMaxWidth: 240),
            destinationURL: outGIF,
            progress: { _ in }
        )
        let gifAttrs = try FileManager.default.attributesOfItem(atPath: outGIF.path)
        XCTAssertGreaterThan((gifAttrs[.size] as? NSNumber)?.intValue ?? 0, 500)

        // 3. Filmstrip thumbnails generation
        let thumbs = await VideoCompositionBuilder.generateFilmstrip(for: srcURL, count: 4, thumbnailHeight: 40)
        XCTAssertGreaterThanOrEqual(thumbs.count, 2)
    }
}
