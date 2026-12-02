import Foundation
import AVFoundation
import CoreImage
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum VideoExportError: LocalizedError, Sendable {
    case unsupportedFormat
    case writerSetupFailed(String)
    case encodingFailed(String)
    case noAudioToExport
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            return "Selected video export format is not supported."
        case .writerSetupFailed(let reason):
            return "Could not configure video encoder: \(reason)"
        case .encodingFailed(let reason):
            return "Video export failed: \(reason)"
        case .noAudioToExport:
            return "This timeline does not contain an audio track to export."
        case .cancelled:
            return "Export was cancelled."
        }
    }
}

private final class SendableBox<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}

public enum VideoExportService {
    public static func export(
        settings: EditSettings,
        options: VideoExportOptions,
        destinationURL: URL,
        progress: @escaping @Sendable (Double) -> Void,
        engine: LucentraRenderEngine = .shared
    ) async throws {
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }

        // First inspect source dimensions to resolve resolution presets cleanly
        let initialBuilt = try await VideoCompositionBuilder.build(
            settings: settings,
            targetRenderSize: nil,
            targetFrameRate: options.frameRate.value,
            includeAudio: options.includeAudio || options.format.isAudioOnly,
            engine: engine
        )

        if options.format.isGIF {
            try await exportAnimatedGIF(
                built: initialBuilt,
                options: options,
                destinationURL: destinationURL,
                progress: progress
            )
            return
        }

        if options.format.isAudioOnly {
            try await exportAudioOnly(
                built: initialBuilt,
                format: options.format,
                destinationURL: destinationURL,
                progress: progress
            )
            return
        }

        let targetSize = options.resolution.targetSize(for: initialBuilt.renderSize)
        let built: BuiltVideoComposition
        if targetSize != initialBuilt.renderSize {
            built = try await VideoCompositionBuilder.build(
                settings: settings,
                targetRenderSize: targetSize,
                targetFrameRate: options.frameRate.value,
                includeAudio: options.includeAudio,
                engine: engine
            )
        } else {
            built = initialBuilt
        }

        try await exportVideoFile(
            built: built,
            options: options,
            destinationURL: destinationURL,
            progress: progress
        )
    }

    // MARK: - Full Video + Audio Export (H.264 / HEVC / Apple ProRes 422 / ProRes 422 HQ)

    private static func exportVideoFile(
        built: BuiltVideoComposition,
        options: VideoExportOptions,
        destinationURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        guard let fileType = options.format.avFileType,
              let codec = options.format.videoCodec else {
            throw VideoExportError.unsupportedFormat
        }

        let reader = try AVAssetReader(asset: built.composition)
        let writer = try AVAssetWriter(outputURL: destinationURL, fileType: fileType)

        // Video Reader Output (runs our full CoreImage AVVideoComposition pipeline!)
        let videoTracks = try await built.composition.loadTracks(withMediaType: .video)
        guard !videoTracks.isEmpty else {
            throw VideoExportError.writerSetupFailed("Composition contains no video tracks.")
        }

        let videoReaderOutput = AVAssetReaderVideoCompositionOutput(
            videoTracks: videoTracks,
            videoSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
        )
        videoReaderOutput.videoComposition = built.videoComposition
        videoReaderOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoReaderOutput) else {
            throw VideoExportError.writerSetupFailed("Cannot attach video reader output.")
        }
        reader.add(videoReaderOutput)

        // Video Writer Input
        let width = Int(built.renderSize.width)
        let height = Int(built.renderSize.height)
        var videoSettings: [String: Any] = [
            AVVideoCodecKey: codec,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]

        if codec == .h264 || codec == .hevc {
            let pixelsPerSec = Double(width * height) * built.frameRate
            let qualityFactor = 0.08 + max(0.1, min(1.0, options.quality)) * 0.24
            let bitrate = max(1_200_000, Int(pixelsPerSec * qualityFactor))
            var compression: [String: Any] = [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoExpectedSourceFrameRateKey: Int(round(built.frameRate))
            ]
            if codec == .h264 {
                compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel
            }
            videoSettings[AVVideoCompressionPropertiesKey] = compression
        }

        let videoWriterInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoWriterInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(videoWriterInput) else {
            throw VideoExportError.writerSetupFailed("Cannot configure video encoder for \(options.format.rawValue).")
        }
        writer.add(videoWriterInput)

        // Optional Audio Pipeline
        var audioReaderOutput: AVAssetReaderAudioMixOutput?
        var audioWriterInput: AVAssetWriterInput?

        if options.includeAudio && built.hasAudio {
            let audioTracks = try await built.composition.loadTracks(withMediaType: .audio)
            if !audioTracks.isEmpty {
                let aOut = AVAssetReaderAudioMixOutput(
                    audioTracks: audioTracks,
                    audioSettings: [
                        AVFormatIDKey: kAudioFormatLinearPCM,
                        AVLinearPCMBitDepthKey: 16,
                        AVLinearPCMIsBigEndianKey: false,
                        AVLinearPCMIsFloatKey: false,
                        AVLinearPCMIsNonInterleaved: false,
                        AVSampleRateKey: 48000,
                        AVNumberOfChannelsKey: 2
                    ]
                )
                aOut.audioMix = built.audioMix
                aOut.alwaysCopiesSampleData = false

                let aIn = AVAssetWriterInput(
                    mediaType: .audio,
                    outputSettings: [
                        AVFormatIDKey: kAudioFormatMPEG4AAC,
                        AVNumberOfChannelsKey: 2,
                        AVSampleRateKey: 48000,
                        AVEncoderBitRateKey: 192_000
                    ]
                )
                aIn.expectsMediaDataInRealTime = false

                if reader.canAdd(aOut) && writer.canAdd(aIn) {
                    reader.add(aOut)
                    writer.add(aIn)
                    audioReaderOutput = aOut
                    audioWriterInput = aIn
                }
            }
        }

        guard writer.startWriting() else {
            throw VideoExportError.writerSetupFailed(writer.error?.localizedDescription ?? "Unknown writer error")
        }
        guard reader.startReading() else {
            writer.cancelWriting()
            throw VideoExportError.writerSetupFailed(reader.error?.localizedDescription ?? "Unknown reader error")
        }
        writer.startSession(atSourceTime: .zero)

        let totalDur = max(0.05, built.durationSeconds)
        let readerBox = SendableBox(reader)
        let writerBox = SendableBox(writer)
        let videoOutBox = SendableBox(videoReaderOutput)
        let videoInBox = SendableBox(videoWriterInput)
        let audioOutBox = audioReaderOutput.map(SendableBox.init)
        let audioInBox = audioWriterInput.map(SendableBox.init)

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let videoQueue = DispatchQueue(label: "com.lucentra.export.video")
            let audioQueue = DispatchQueue(label: "com.lucentra.export.audio")
            let group = DispatchGroup()

            group.enter()
            videoInBox.value.requestMediaDataWhenReady(on: videoQueue) {
                while videoInBox.value.isReadyForMoreMediaData {
                    if Task.isCancelled {
                        readerBox.value.cancelReading()
                        videoInBox.value.markAsFinished()
                        group.leave()
                        return
                    }
                    if let sample = videoOutBox.value.copyNextSampleBuffer() {
                        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
                        if pts.isNumeric {
                            let frac = max(0.0, min(0.98, pts.seconds / totalDur))
                            progress(frac)
                        }
                        if !videoInBox.value.append(sample) {
                            videoInBox.value.markAsFinished()
                            group.leave()
                            return
                        }
                    } else {
                        videoInBox.value.markAsFinished()
                        group.leave()
                        return
                    }
                }
            }

            if let aOut = audioOutBox, let aIn = audioInBox {
                group.enter()
                aIn.value.requestMediaDataWhenReady(on: audioQueue) {
                    while aIn.value.isReadyForMoreMediaData {
                        if Task.isCancelled {
                            aIn.value.markAsFinished()
                            group.leave()
                            return
                        }
                        if let sample = aOut.value.copyNextSampleBuffer() {
                            if !aIn.value.append(sample) {
                                aIn.value.markAsFinished()
                                group.leave()
                                return
                            }
                        } else {
                            aIn.value.markAsFinished()
                            group.leave()
                            return
                        }
                    }
                }
            }

            group.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                if Task.isCancelled {
                    readerBox.value.cancelReading()
                    writerBox.value.cancelWriting()
                    try? FileManager.default.removeItem(at: destinationURL)
                    continuation.resume(throwing: VideoExportError.cancelled)
                    return
                }
                writerBox.value.finishWriting {
                    if writerBox.value.status == .completed {
                        progress(1.0)
                        continuation.resume()
                    } else if readerBox.value.status == .failed {
                        continuation.resume(throwing: VideoExportError.encodingFailed(readerBox.value.error?.localizedDescription ?? "Reader failed"))
                    } else {
                        continuation.resume(throwing: VideoExportError.encodingFailed(writerBox.value.error?.localizedDescription ?? "Writer failed"))
                    }
                }
            }
        }
    }

    // MARK: - Animated GIF Export

    private static func exportAnimatedGIF(
        built: BuiltVideoComposition,
        options: VideoExportOptions,
        destinationURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let fps = max(4, min(24, options.gifFPS))
        let maxW = CGFloat(max(160, min(1280, options.gifMaxWidth)))
        let totalDur = max(0.1, min(30.0, built.durationSeconds))
        let frameCount = max(2, Int(ceil(totalDur * Double(fps))))
        let frameDelay = 1.0 / Double(fps)

        let generator = AVAssetImageGenerator(asset: built.composition)
        generator.videoComposition = built.videoComposition
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: frameDelay * 0.4, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: frameDelay * 0.4, preferredTimescale: 600)
        let aspect = built.renderSize.height / max(1, built.renderSize.width)
        generator.maximumSize = CGSize(width: maxW, height: maxW * aspect)

        guard let destination = CGImageDestinationCreateWithURL(
            destinationURL as CFURL,
            UTType.gif.identifier as CFString,
            frameCount,
            nil
        ) else {
            throw VideoExportError.writerSetupFailed("Could not initialize GIF destination.")
        }

        let fileProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
        ]
        CGImageDestinationSetProperties(destination, fileProps as CFDictionary)

        let frameProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: frameDelay,
                kCGImagePropertyGIFUnclampedDelayTime: frameDelay
            ]
        ]

        for i in 0..<frameCount {
            if Task.isCancelled {
                try? FileManager.default.removeItem(at: destinationURL)
                throw VideoExportError.cancelled
            }
            let t = CMTime(seconds: min(totalDur - 0.005, Double(i) * frameDelay), preferredTimescale: 600)
            if let cg = try? await generator.image(at: t).image {
                CGImageDestinationAddImage(destination, cg, frameProps as CFDictionary)
            }
            progress(Double(i + 1) / Double(frameCount) * 0.95)
        }

        guard CGImageDestinationFinalize(destination) else {
            throw VideoExportError.encodingFailed("Failed to finalize GIF archive.")
        }
        progress(1.0)
    }

    // MARK: - Audio-Only Extraction (M4A AAC / WAV PCM)

    private static func exportAudioOnly(
        built: BuiltVideoComposition,
        format: VideoExportFormat,
        destinationURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let audioTracks = try await built.composition.loadTracks(withMediaType: .audio)
        guard !audioTracks.isEmpty else {
            throw VideoExportError.noAudioToExport
        }

        let fileType: AVFileType = (format == .audioWAV) ? .wav : .m4a
        let reader = try AVAssetReader(asset: built.composition)
        let writer = try AVAssetWriter(outputURL: destinationURL, fileType: fileType)

        let readerOutput = AVAssetReaderAudioMixOutput(
            audioTracks: audioTracks,
            audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsNonInterleaved: false,
                AVSampleRateKey: 48000,
                AVNumberOfChannelsKey: 2
            ]
        )
        readerOutput.audioMix = built.audioMix
        guard reader.canAdd(readerOutput) else {
            throw VideoExportError.writerSetupFailed("Could not initialize audio mix reader.")
        }
        reader.add(readerOutput)

        let writerSettings: [String: Any]
        if format == .audioWAV {
            writerSettings = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsNonInterleaved: false,
                AVSampleRateKey: 48000,
                AVNumberOfChannelsKey: 2
            ]
        } else {
            writerSettings = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 2,
                AVSampleRateKey: 48000,
                AVEncoderBitRateKey: 256_000
            ]
        }

        let writerInput = AVAssetWriterInput(mediaType: .audio, outputSettings: writerSettings)
        writerInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(writerInput) else {
            throw VideoExportError.writerSetupFailed("Could not configure audio writer.")
        }
        writer.add(writerInput)

        guard writer.startWriting(), reader.startReading() else {
            throw VideoExportError.writerSetupFailed("Could not start audio extraction.")
        }
        writer.startSession(atSourceTime: .zero)

        let totalDur = max(0.05, built.durationSeconds)
        let readerOutBox = SendableBox(readerOutput)
        let writerBox = SendableBox(writer)
        let writerInBox = SendableBox(writerInput)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let queue = DispatchQueue(label: "com.lucentra.export.audioonly")
            writerInBox.value.requestMediaDataWhenReady(on: queue) {
                while writerInBox.value.isReadyForMoreMediaData {
                    if let sample = readerOutBox.value.copyNextSampleBuffer() {
                        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
                        if pts.isNumeric {
                            progress(max(0, min(0.98, pts.seconds / totalDur)))
                        }
                        if !writerInBox.value.append(sample) {
                            writerInBox.value.markAsFinished()
                            writerBox.value.finishWriting {
                                continuation.resume(throwing: VideoExportError.encodingFailed("Failed to append audio samples."))
                            }
                            return
                        }
                    } else {
                        writerInBox.value.markAsFinished()
                        writerBox.value.finishWriting {
                            if writerBox.value.status == .completed {
                                progress(1.0)
                                continuation.resume()
                            } else {
                                continuation.resume(throwing: VideoExportError.encodingFailed(writerBox.value.error?.localizedDescription ?? "Audio export failed"))
                            }
                        }
                        return
                    }
                }
            }
        }
    }
}
