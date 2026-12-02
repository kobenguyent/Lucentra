import Foundation
import AVFoundation
import CoreImage
import CoreGraphics

public enum VideoPipelineError: LocalizedError, Sendable {
    case emptyTimeline
    case noVideoTrack(String)
    case compositionFailed(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .emptyTimeline:
            return "Timeline contains no video segments."
        case .noVideoTrack(let name):
            return "No playable video track found in \(name)."
        case .compositionFailed(let reason):
            return "Video composition failed: \(reason)"
        case .cancelled:
            return "Video operation was cancelled."
        }
    }
}

public struct BuiltVideoComposition: @unchecked Sendable {
    public let composition: AVMutableComposition
    public let videoComposition: AVVideoComposition
    public let audioMix: AVAudioMix?
    public let renderSize: CGSize
    public let frameRate: Double
    public let durationSeconds: Double
    public let hasAudio: Bool
    public let segmentBoundaryTimes: [Double]

    public init(
        composition: AVMutableComposition,
        videoComposition: AVVideoComposition,
        audioMix: AVAudioMix?,
        renderSize: CGSize,
        frameRate: Double,
        durationSeconds: Double,
        hasAudio: Bool,
        segmentBoundaryTimes: [Double]
    ) {
        self.composition = composition
        self.videoComposition = videoComposition
        self.audioMix = audioMix
        self.renderSize = renderSize
        self.frameRate = frameRate
        self.durationSeconds = durationSeconds
        self.hasAudio = hasAudio
        self.segmentBoundaryTimes = segmentBoundaryTimes
    }
}

public enum VideoCompositionBuilder {
    /// Builds a live playable & exportable AVFoundation composition with full CoreImage grading,
    /// multi-segment trim/cut/merge/retime, audio volume/fade ramps, and optional background music track.
    public static func build(
        settings: EditSettings,
        targetRenderSize: CGSize? = nil,
        targetFrameRate: Double? = nil,
        includeAudio: Bool = true,
        engine: LucentraRenderEngine = .shared
    ) async throws -> BuiltVideoComposition {
        let timeline = settings.timeline
        guard !timeline.segments.isEmpty else {
            throw VideoPipelineError.emptyTimeline
        }

        let composition = AVMutableComposition()
        guard let compVideoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw VideoPipelineError.compositionFailed("Could not allocate video composition track.")
        }

        let compAudioTrack: AVMutableCompositionTrack? = includeAudio
            ? composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            : nil

        var cursor = CMTime.zero
        var primaryOrientedSize = CGSize(width: 1920, height: 1080)
        var detectedFPS: Double = 30.0
        var hasInsertedVideo = false
        var hasInsertedAudio = false
        var boundaryTimes: [Double] = []
        var segmentTransforms: [(timeRange: CMTimeRange, transform: CGAffineTransform)] = []

        for (index, seg) in timeline.segments.enumerated() {
            let asset = AVURLAsset(url: seg.sourceURL)
            guard let srcVideo = try await asset.loadTracks(withMediaType: .video).first else {
                throw VideoPipelineError.noVideoTrack(seg.displayName)
            }

            let assetDuration = try await asset.load(.duration)
            let naturalSize = try await srcVideo.load(.naturalSize)
            let preferredTransform = try await srcVideo.load(.preferredTransform)
            let oriented = naturalSize.applying(preferredTransform)
            let orientedSize = CGSize(width: abs(oriented.width), height: abs(oriented.height))

            if !hasInsertedVideo {
                primaryOrientedSize = orientedSize
                let fps = (try? await srcVideo.load(.nominalFrameRate)) ?? 30
                detectedFPS = fps > 1 ? Double(fps) : 30.0
                compVideoTrack.preferredTransform = preferredTransform
                hasInsertedVideo = true
            }

            let maxSeconds = assetDuration.isNumeric ? assetDuration.seconds : seg.sourceDuration
            let clampedStart = max(0, min(maxSeconds - 0.05, seg.trimStart))
            let clampedEnd = max(clampedStart + 0.05, min(maxSeconds, seg.trimEnd))
            let srcStart = CMTime(seconds: clampedStart, preferredTimescale: 600)
            let srcDuration = CMTime(seconds: clampedEnd - clampedStart, preferredTimescale: 600)
            let srcRange = CMTimeRange(start: srcStart, duration: srcDuration)

            try compVideoTrack.insertTimeRange(srcRange, of: srcVideo, at: cursor)

            let speed = max(0.25, min(4.0, seg.speed))
            let scaledDuration = CMTime(seconds: srcDuration.seconds / speed, preferredTimescale: 600)
            let insertedRange = CMTimeRange(start: cursor, duration: srcDuration)
            if abs(speed - 1.0) > 0.001 {
                compVideoTrack.scaleTimeRange(insertedRange, toDuration: scaledDuration)
            }

            if includeAudio,
               let compAudio = compAudioTrack,
               let srcAudio = try? await asset.loadTracks(withMediaType: .audio).first {
                do {
                    try compAudio.insertTimeRange(srcRange, of: srcAudio, at: cursor)
                    if abs(speed - 1.0) > 0.001 {
                        compAudio.scaleTimeRange(insertedRange, toDuration: scaledDuration)
                    }
                    hasInsertedAudio = true
                } catch {
                    // Some clips have malformed audio ranges; continue gracefully without aborting video
                }
            }

            let finalRange = CMTimeRange(start: cursor, duration: scaledDuration)
            segmentTransforms.append((finalRange, preferredTransform))
            cursor = CMTimeAdd(cursor, scaledDuration)

            if index < timeline.segments.count - 1 {
                boundaryTimes.append(cursor.seconds)
            }
        }

        if !hasInsertedAudio, let unusedAudio = compAudioTrack {
            composition.removeTrack(unusedAudio)
        }

        // Optional Background Audio / Music Track
        var bgAudioTrack: AVMutableCompositionTrack?
        if includeAudio, let bgPath = timeline.backgroundAudioPath, !bgPath.isEmpty {
            let bgURL = URL(fileURLWithPath: bgPath)
            let bgAsset = AVURLAsset(url: bgURL)
            if let srcBG = try? await bgAsset.loadTracks(withMediaType: .audio).first,
               let bgDur = try? await bgAsset.load(.duration),
               bgDur.isNumeric, bgDur.seconds > 0.05,
               let addedTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                var bgCursor = CMTime.zero
                while CMTimeCompare(bgCursor, cursor) < 0 {
                    let remaining = CMTimeSubtract(cursor, bgCursor)
                    let chunk = CMTimeMinimum(bgDur, remaining)
                    if chunk.seconds <= 0.02 { break }
                    try? addedTrack.insertTimeRange(CMTimeRange(start: .zero, duration: chunk), of: srcBG, at: bgCursor)
                    bgCursor = CMTimeAdd(bgCursor, chunk)
                }
                bgAudioTrack = addedTrack
                hasInsertedAudio = true
            }
        }

        // Audio Mix: Master Volume, Mute, Fade In/Out, Background Music Level
        var audioInputParams: [AVMutableAudioMixInputParameters] = []
        let totalDurationSec = max(0.05, cursor.seconds)

        if let mainAudio = compAudioTrack, hasInsertedAudio && composition.tracks(withMediaType: .audio).contains(mainAudio) {
            let params = AVMutableAudioMixInputParameters(track: mainAudio)
            let baseVol: Float = timeline.isMuted ? 0.0 : Float(max(0.0, min(2.0, timeline.volume)))
            applyAudioEnvelope(
                params: params,
                baseVolume: baseVol,
                fadeIn: timeline.fadeInDuration,
                fadeOut: timeline.fadeOutDuration,
                totalDuration: totalDurationSec
            )
            audioInputParams.append(params)
        }

        if let bgTrack = bgAudioTrack {
            let params = AVMutableAudioMixInputParameters(track: bgTrack)
            let bgVol = Float(max(0.0, min(1.5, timeline.backgroundAudioVolume)))
            applyAudioEnvelope(
                params: params,
                baseVolume: bgVol,
                fadeIn: min(timeline.fadeInDuration, totalDurationSec * 0.4),
                fadeOut: min(timeline.fadeOutDuration, totalDurationSec * 0.4),
                totalDuration: totalDurationSec
            )
            audioInputParams.append(params)
        }

        let audioMix: AVAudioMix?
        if !audioInputParams.isEmpty {
            let mix = AVMutableAudioMix()
            mix.inputParameters = audioInputParams
            audioMix = mix
        } else {
            audioMix = nil
        }

        // Compute target output render size (accounting for 90° turns and crop aspect ratio)
        let transformedSize = computePostGeometrySize(sourceSize: primaryOrientedSize, settings: settings)
        let finalRenderSize: CGSize
        if let explicit = targetRenderSize {
            finalRenderSize = evenSize(explicit)
        } else {
            finalRenderSize = evenSize(transformedSize)
        }

        let finalFPS = targetFrameRate ?? detectedFPS
        let capturedSettings = settings
        let capturedBoundaries = boundaryTimes
        let capturedTransition = timeline.transitionStyle
        let capturedTransitionDur = max(0.1, min(2.0, timeline.transitionDuration))
        let capturedFadeIn = timeline.fadeInDuration
        let capturedFadeOut = timeline.fadeOutDuration
        let capturedTotalDur = totalDurationSec

        let videoComp = AVMutableVideoComposition(asset: composition) { request in
            let currentTime = request.compositionTime.seconds
            let source = request.sourceImage

            var processed = engine.render(
                source: source,
                settings: capturedSettings,
                currentTimeSeconds: currentTime
            )

            // Fit processed output cleanly into finalRenderSize (aspect-fit centered on black canvas)
            processed = Self.fitToCanvas(processed, canvasSize: finalRenderSize)

            // Apply Dip-to-Black transitions at clip boundaries & optional video fade-in/out
            var opacity: CGFloat = 1.0
            if capturedTransition == .fadeToBlack {
                let halfDur = capturedTransitionDur / 2.0
                for boundary in capturedBoundaries {
                    let dist = abs(currentTime - boundary)
                    if dist < halfDur {
                        opacity = min(opacity, CGFloat(dist / halfDur))
                    }
                }
            }
            if capturedFadeIn > 0.05 && currentTime < capturedFadeIn {
                opacity = min(opacity, CGFloat(max(0, currentTime / capturedFadeIn)))
            }
            if capturedFadeOut > 0.05 && currentTime > (capturedTotalDur - capturedFadeOut) {
                let remaining = max(0, capturedTotalDur - currentTime)
                opacity = min(opacity, CGFloat(remaining / capturedFadeOut))
            }

            if opacity < 0.999 {
                let black = CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: finalRenderSize))
                let dim = CIFilter.colorMatrix()
                dim.inputImage = processed
                dim.rVector = CIVector(x: opacity, y: 0, z: 0, w: 0)
                dim.gVector = CIVector(x: 0, y: opacity, z: 0, w: 0)
                dim.bVector = CIVector(x: 0, y: 0, z: opacity, w: 0)
                dim.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
                processed = (dim.outputImage ?? processed).composited(over: black).cropped(to: CGRect(origin: .zero, size: finalRenderSize))
            }

            request.finish(with: processed, context: engine.context)
        }

        videoComp.renderSize = finalRenderSize
        videoComp.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(12, Int(round(finalFPS)))))

        return BuiltVideoComposition(
            composition: composition,
            videoComposition: videoComp,
            audioMix: audioMix,
            renderSize: finalRenderSize,
            frameRate: finalFPS,
            durationSeconds: totalDurationSec,
            hasAudio: hasInsertedAudio,
            segmentBoundaryTimes: boundaryTimes
        )
    }

    // MARK: - Filmstrip Thumbnails & Audio Waveform Analysis

    public static func generateFilmstrip(
        for url: URL,
        count: Int = 14,
        thumbnailHeight: CGFloat = 64
    ) async -> [CGImage] {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration), duration.isNumeric, duration.seconds > 0.05 else {
            return []
        }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: thumbnailHeight * 2.2, height: thumbnailHeight * 2)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

        let safeCount = max(2, min(32, count))
        var images: [CGImage] = []
        images.reserveCapacity(safeCount)

        for i in 0..<safeCount {
            let frac = Double(i) / Double(max(1, safeCount - 1))
            let sec = min(duration.seconds - 0.01, max(0, frac * duration.seconds))
            let time = CMTime(seconds: sec, preferredTimescale: 600)
            if let cg = try? await generator.image(at: time).image {
                images.append(cg)
            }
        }
        return images
    }

    public static func extractAudioWaveform(for url: URL, sampleCount: Int = 100) async -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first,
              let reader = try? AVAssetReader(asset: asset) else {
            return []
        }

        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsNonInterleaved: false,
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: 8000
        ]

        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: outputSettings)
        guard reader.canAdd(output) else { return [] }
        reader.add(output)
        guard reader.startReading() else { return [] }

        var allAbsSamples: [Float] = []
        while reader.status == .reading {
            guard let sampleBuffer = output.copyNextSampleBuffer(),
                  let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                break
            }
            var length = 0
            var dataPointer: UnsafeMutablePointer<Int8>?
            let status = CMBlockBufferGetDataPointer(
                blockBuffer,
                atOffset: 0,
                lengthAtOffsetOut: nil,
                totalLengthOut: &length,
                dataPointerOut: &dataPointer
            )
            if status == kCMBlockBufferNoErr, let ptr = dataPointer, length >= 2 {
                let int16Count = length / 2
                let typed = UnsafeRawPointer(ptr).bindMemory(to: Int16.self, capacity: int16Count)
                // Downsample aggressively inside buffer so memory stays tiny
                let strideStep = max(1, int16Count / 16)
                var peak: Float = 0
                for i in stride(from: 0, to: int16Count, by: strideStep) {
                    let v = abs(Float(typed[i])) / 32768.0
                    if v > peak { peak = v }
                }
                allAbsSamples.append(peak)
            }
        }

        guard !allAbsSamples.isEmpty else { return [] }
        let bins = max(8, sampleCount)
        var result = [Float](repeating: 0, count: bins)
        let bucketSize = Double(allAbsSamples.count) / Double(bins)
        for b in 0..<bins {
            let start = Int(Double(b) * bucketSize)
            let end = min(allAbsSamples.count, max(start + 1, Int(Double(b + 1) * bucketSize)))
            var maxVal: Float = 0
            for idx in start..<end {
                maxVal = max(maxVal, allAbsSamples[idx])
            }
            result[b] = maxVal
        }
        let maxPeak = max(0.05, result.max() ?? 1.0)
        return result.map { min(1.0, $0 / maxPeak) }
    }

    // MARK: - Helpers

    private static func applyAudioEnvelope(
        params: AVMutableAudioMixInputParameters,
        baseVolume: Float,
        fadeIn: Double,
        fadeOut: Double,
        totalDuration: Double
    ) {
        params.setVolume(baseVolume, at: .zero)
        if baseVolume <= 0.001 { return }

        if fadeIn > 0.05 {
            let dur = min(fadeIn, totalDuration * 0.45)
            params.setVolumeRamp(
                fromStartVolume: 0.0,
                toEndVolume: baseVolume,
                timeRange: CMTimeRange(
                    start: .zero,
                    duration: CMTime(seconds: dur, preferredTimescale: 600)
                )
            )
        }
        if fadeOut > 0.05 {
            let dur = min(fadeOut, totalDuration * 0.45)
            let start = max(0, totalDuration - dur)
            params.setVolumeRamp(
                fromStartVolume: baseVolume,
                toEndVolume: 0.0,
                timeRange: CMTimeRange(
                    start: CMTime(seconds: start, preferredTimescale: 600),
                    duration: CMTime(seconds: dur, preferredTimescale: 600)
                )
            )
        }
    }

    private static func computePostGeometrySize(sourceSize: CGSize, settings: EditSettings) -> CGSize {
        let turns = ((settings.quarterTurns % 4) + 4) % 4
        var size = (turns == 1 || turns == 3)
            ? CGSize(width: sourceSize.height, height: sourceSize.width)
            : sourceSize
        if !settings.cropRect.isFull {
            let r = settings.cropRect.clamped()
            size = CGSize(width: size.width * CGFloat(r.width), height: size.height * CGFloat(r.height))
        }
        return size
    }

    private static func fitToCanvas(_ image: CIImage, canvasSize: CGSize) -> CIImage {
        let ext = image.extent
        guard ext.width > 0, ext.height > 0 else { return image }
        let targetRect = CGRect(origin: .zero, size: canvasSize)
        if abs(ext.width - canvasSize.width) < 1.5 && abs(ext.height - canvasSize.height) < 1.5 && ext.origin == .zero {
            return image.cropped(to: targetRect)
        }

        let scale = min(canvasSize.width / ext.width, canvasSize.height / ext.height)
        let scaledW = ext.width * scale
        let scaledH = ext.height * scale
        let tx = (canvasSize.width - scaledW) / 2.0
        let ty = (canvasSize.height - scaledH) / 2.0

        let transform = CGAffineTransform(translationX: -ext.origin.x, y: -ext.origin.y)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: tx / scale, y: ty / scale)

        let placed = image.transformed(by: transform)
        let bg = CIImage(color: .black).cropped(to: targetRect)
        return placed.composited(over: bg).cropped(to: targetRect)
    }

    private static func evenSize(_ size: CGSize) -> CGSize {
        let w = max(16, Int(round(size.width / 2.0)) * 2)
        let h = max(16, Int(round(size.height / 2.0)) * 2)
        return CGSize(width: w, height: h)
    }
}
