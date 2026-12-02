import Foundation
import SwiftUI
import AppKit
import AVFoundation
import CoreImage
import UniformTypeIdentifiers
import LucentraCore

public enum StudioToolMode: String, CaseIterable, Identifiable {
    case select = "Inspect"
    case crop = "Crop"
    case region = "Region"
    case draw = "Draw"
    case text = "Text"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .select: return "cursorarrow"
        case .crop: return "crop"
        case .region: return "viewfinder"
        case .draw: return "pencil.tip.crop.circle"
        case .text: return "textformat"
        }
    }
}

public enum InspectorTab: String, CaseIterable, Identifiable {
    case light = "Light"
    case color = "Color"
    case looks = "Looks"
    case optics = "Optics"
    case transform = "Crop"
    case layers = "Layers"
    case timelineAudio = "Audio"
    case scopes = "Info"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .light: return "sun.max"
        case .color: return "paintpalette"
        case .looks: return "film"
        case .optics: return "sparkles"
        case .transform: return "crop.rotate"
        case .layers: return "square.3.layers.3d"
        case .timelineAudio: return "waveform"
        case .scopes: return "chart.bar.xaxis"
        }
    }
}

@MainActor
public final class StudioViewModel: ObservableObject {
    // Loaded media state
    @Published public var mediaURL: URL?
    @Published public var mediaKind: MediaKind?
    @Published public var metadata: MediaMetadata?
    @Published public var settings: EditSettings = .identity
    @Published public var history: EditHistoryStack = EditHistoryStack()
    @Published public var clipboardSettings: EditSettings?

    // Preview & Scopes
    @Published public var previewCGImage: CGImage?
    @Published public var originalPreviewCGImage: CGImage?
    @Published public var histogram: HistogramData = .empty
    @Published public var isRenderingPreview: Bool = false

    // AI Subject Mask
    @Published public var subjectMask: CIImage?
    @Published public var isGeneratingMask: Bool = false

    // Tool & Viewport UI state
    @Published public var activeTool: StudioToolMode = .select
    @Published public var activeInspectorTab: InspectorTab = .light
    @Published public var cropGridGuide: CropGridGuide = .ruleOfThirds
    @Published public var showBeforeAfterSplit: Bool = false
    @Published public var splitPosition: Double = 0.5
    @Published public var isHoldingCompareOriginal: Bool = false
    @Published public var zoomScale: Double = 1.0
    @Published public var showHistogramOverlay: Bool = false

    // Drawing, Region Mask & Text interaction state
    @Published public var brushStyle: BrushStyle = .blurBrush
    @Published public var brushColor: RGBAColor = .crimson
    @Published public var brushWidthRatio: Double = 0.016
    @Published public var brushOpacity: Double = 0.95
    @Published public var brushOnlyCurrentFrame: Bool = true
    @Published public var activeDrawingStroke: DrawingStroke?
    @Published public var selectedRegionID: UUID?
    @Published public var selectedTextOverlayID: UUID?

    // Video Player & Timeline state
    @Published public var player: AVPlayer = AVPlayer()
    @Published public var isPlaying: Bool = false
    @Published public var currentTime: Double = 0
    @Published public var totalDuration: Double = 0
    @Published public var selectedSegmentID: UUID?
    @Published public var filmstripThumbnails: [CGImage] = []
    @Published public var audioWaveform: [Float] = []
    @Published public var isRebuildingVideo: Bool = false
    @Published public var shuttleSpeed: Double = 1.0

    // Sheets & Export state
    @Published public var showExportSheet: Bool = false
    @Published public var showUpdateSheet: Bool = false
    @Published public var photoExportOptions: PhotoExportOptions = PhotoExportOptions()
    @Published public var videoExportOptions: VideoExportOptions = VideoExportOptions()
    @Published public var isExporting: Bool = false
    @Published public var exportProgress: Double = 0
    @Published public var lastExportedURL: URL?
    @Published public var toastMessage: String?
    @Published public var errorMessage: String?

    private var originalFullCIImage: CIImage?
    private var workingPreviewCIImage: CIImage?
    private var previewRenderTask: Task<Void, Never>?
    private var videoRebuildTask: Task<Void, Never>?
    private var exportTask: Task<Void, Never>?
    private var timeObserverToken: Any?
    private var playerEndObserver: NSObjectProtocol?
    private let renderEngine = LucentraRenderEngine.shared

    public init() {
        setupPlayerObservers()
    }

    public var hasMediaLoaded: Bool {
        mediaURL != nil && mediaKind != nil
    }

    public var selectedSegment: TimelineClipSegment? {
        if let id = selectedSegmentID {
            return settings.timeline.segments.first(where: { $0.id == id })
        }
        return settings.timeline.segments.first
    }

    // MARK: - Opening Media & Projects

    public func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = "Open Photo, Movie, or Lucentra Project"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = MediaFormatRegistry.openableContentTypes
        if panel.runModal() == .OK, let url = panel.url {
            Task { await openURL(url) }
        }
    }

    public func openURL(_ url: URL) async {
        errorMessage = nil
        if url.pathExtension.lowercased() == MediaFormatRegistry.projectExtension {
            await loadProjectFile(from: url)
            return
        }

        guard let kind = MediaFormatRegistry.mediaKind(for: url) else {
            errorMessage = "Unsupported file extension '.\(url.pathExtension)'."
            return
        }

        switch kind {
        case .photo:
            await loadPhoto(from: url, initialSettings: .identity)
        case .movie:
            await loadMovie(from: url, initialSettings: nil)
        }
    }

    public func loadPhoto(from url: URL, initialSettings: EditSettings) async {
        stopPlayback()
        previewRenderTask?.cancel()
        videoRebuildTask?.cancel()
        do {
            let fullImage = try await Task.detached(priority: .userInitiated) {
                try PhotoExportService.loadCIImage(from: url)
            }.value
            let meta = await Task.detached(priority: .utility) {
                MediaMetadata.inspectPhoto(at: url)
            }.value

            self.mediaURL = url
            self.mediaKind = .photo
            self.metadata = meta
            self.originalFullCIImage = fullImage
            self.workingPreviewCIImage = Self.makeWorkingPreview(from: fullImage, maxEdge: 1800)
            self.subjectMask = nil
            self.selectedRegionID = nil
            self.selectedTextOverlayID = nil
            self.selectedSegmentID = nil
            self.activeDrawingStroke = nil
            self.settings = initialSettings
            self.history.reset(to: initialSettings, label: "Opened \(url.lastPathComponent)")
            self.activeTool = .select
            if activeInspectorTab == .timelineAudio {
                activeInspectorTab = .light
            }
            self.zoomScale = 1.0
            self.filmstripThumbnails = []
            self.audioWaveform = []

            if let working = self.workingPreviewCIImage {
                self.originalPreviewCGImage = renderEngine.makeCGImage(from: working, colorSpace: .displayP3)
            }
            schedulePreviewRender(immediate: true)
            showToast("Loaded photo: \(url.lastPathComponent)")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func loadMovie(from url: URL, initialSettings: EditSettings?) async {
        stopPlayback()
        previewRenderTask?.cancel()
        videoRebuildTask?.cancel()
        let meta = await MediaMetadata.inspectMovie(at: url)
        let duration = max(0.1, meta.durationSeconds ?? 1.0)

        var nextSettings = initialSettings ?? EditSettings()
        if nextSettings.timeline.segments.isEmpty {
            let seg = TimelineClipSegment(
                sourcePath: url.path,
                displayName: url.lastPathComponent,
                sourceDuration: duration,
                trimStart: 0,
                trimEnd: duration,
                speed: 1.0
            )
            nextSettings.timeline = VideoTimelineSettings(segments: [seg])
        }

        self.mediaURL = url
        self.mediaKind = .movie
        self.metadata = meta
        self.originalFullCIImage = nil
        self.workingPreviewCIImage = nil
        self.previewCGImage = nil
        self.originalPreviewCGImage = nil
        self.subjectMask = nil
        self.selectedRegionID = nil
        self.selectedTextOverlayID = nil
        self.activeDrawingStroke = nil
        self.filmstripThumbnails = []
        self.audioWaveform = []
        self.settings = nextSettings
        self.selectedSegmentID = nextSettings.timeline.segments.first?.id
        self.history.reset(to: nextSettings, label: "Opened \(url.lastPathComponent)")
        self.activeTool = .select
        self.currentTime = 0
        self.zoomScale = 1.0

        scheduleVideoCompositionRebuild(immediate: true)
        showToast("Loaded movie: \(url.lastPathComponent)")

        // Async filmstrip & waveform generation in background
        Task {
            async let thumbs = VideoCompositionBuilder.generateFilmstrip(for: url, count: 14, thumbnailHeight: 56)
            async let wave = VideoCompositionBuilder.extractAudioWaveform(for: url, sampleCount: 110)
            let (t, w) = await (thumbs, wave)
            if self.mediaURL == url {
                self.filmstripThumbnails = t
                self.audioWaveform = w
            }
        }
    }

    // MARK: - Sample Studio Media Generator (Zero-Friction Demo & Testing)

    public func createAndOpenSamplePhoto() {
        Task {
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("LucentraSamples", isDirectory: true)
            try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            let url = tmpDir.appendingPathComponent("Lucentra-Studio-Sample.png")
            do {
                try Self.generateStudioTestPhoto(to: url)
                await loadPhoto(from: url, initialSettings: .identity)
            } catch {
                errorMessage = "Could not create sample photo: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Edit Mutations & History

    public func updateSettings(_ label: String, coalesce: Bool = true, _ mutate: (inout EditSettings) -> Void) {
        var next = settings
        mutate(&next)
        guard next != settings else { return }
        settings = next
        history.record(next, label: label, coalesceWindow: coalesce ? 0.65 : 0.0)
        triggerRenderForCurrentMedia()
    }

    public func commitDirectSettings(_ label: String, coalesce: Bool = true) {
        history.record(settings, label: label, coalesceWindow: coalesce ? 0.65 : 0.0)
        triggerRenderForCurrentMedia()
    }

    public func undo() {
        guard let previous = history.undo() else { return }
        settings = previous
        triggerRenderForCurrentMedia(immediate: true)
    }

    public func redo() {
        guard let next = history.redo() else { return }
        settings = next
        triggerRenderForCurrentMedia(immediate: true)
    }

    public func jumpToHistory(index: Int) {
        guard let target = history.jump(to: index) else { return }
        settings = target
        triggerRenderForCurrentMedia(immediate: true)
    }

    public func applyPreset(_ preset: StudioLookPreset) {
        let next = preset.applying(to: settings)
        settings = next
        history.record(next, label: "Preset: \(preset.name)", coalesceWindow: 0)
        triggerRenderForCurrentMedia(immediate: true)
        showToast("Applied look: \(preset.name)")
    }

    public func autoEnhance() {
        guard mediaKind == .photo, let source = workingPreviewCIImage else {
            // For movie, inspect current frame if available
            if mediaKind == .movie {
                Task {
                    if let frame = await captureRawVideoFrame() {
                        let auto = renderEngine.computeAutoEnhance(for: frame)
                        updateSettings("Auto Enhance", coalesce: false) { s in
                            s.exposure = auto.exposure
                            s.contrast = auto.contrast
                            s.highlights = auto.highlights
                            s.shadows = auto.shadows
                            s.vibrance = auto.vibrance
                            s.clarity = auto.clarity
                        }
                        showToast("Auto-Enhanced video frame")
                    }
                }
            }
            return
        }

        let auto = renderEngine.computeAutoEnhance(for: source)
        updateSettings("Auto Enhance", coalesce: false) { s in
            s.exposure = auto.exposure
            s.contrast = auto.contrast
            s.highlights = auto.highlights
            s.shadows = auto.shadows
            s.vibrance = auto.vibrance
            s.clarity = auto.clarity
        }
        showToast("Applied Smart Auto-Enhance")
    }

    public func copyAdjustments() {
        clipboardSettings = settings
        showToast("Copied edit adjustments")
    }

    public func pasteAdjustments() {
        guard var copied = clipboardSettings else { return }
        copied.timeline = settings.timeline
        settings = copied
        history.record(copied, label: "Paste Adjustments", coalesceWindow: 0)
        triggerRenderForCurrentMedia(immediate: true)
        showToast("Pasted edit adjustments")
    }

    public func resetAllEdits() {
        updateSettings("Reset All Adjustments", coalesce: false) { s in
            s.resetAllPreservingTimeline()
        }
        showToast("Reset all visual adjustments")
    }

    // MARK: - Custom .cube 3D LUT Import

    public func importCubeLUT() {
        let panel = NSOpenPanel()
        panel.title = "Import 3D LUT (.cube)"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = MediaFormatRegistry.lutContentTypes
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let lut = try CubeLUTParser.shared.loadCached(from: url)
                updateSettings("Load 3D LUT: \(lut.title)", coalesce: false) { s in
                    s.customLUTPath = url.path
                    s.customLUTName = lut.title
                    s.lutIntensity = 1.0
                }
                showToast("Loaded \(lut.dimension)³ LUT: \(lut.title)")
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    public func clearCustomLUT() {
        updateSettings("Remove 3D LUT", coalesce: false) { s in
            s.customLUTPath = nil
            s.customLUTName = nil
        }
    }

    // MARK: - AI Subject Isolation (Apple Vision)

    public func applySubjectEffect(_ mode: SubjectEffectMode) {
        if mode == .off {
            updateSettings("Disable Subject Mask", coalesce: false) { s in
                s.subjectIsolation.mode = .off
            }
            return
        }

        if mediaKind == .photo, let base = workingPreviewCIImage {
            if subjectMask != nil {
                updateSettings("Subject Mode: \(mode.rawValue)", coalesce: false) { s in
                    s.subjectIsolation.mode = mode
                }
                return
            }
            isGeneratingMask = true
            Task {
                do {
                    let mask = try await Task.detached(priority: .userInitiated) {
                        try SubjectMaskEngine.generateMask(for: base)
                    }.value
                    self.subjectMask = mask
                    self.isGeneratingMask = false
                    self.updateSettings("AI Subject Mask: \(mode.rawValue)", coalesce: false) { s in
                        s.subjectIsolation.mode = mode
                    }
                    self.showToast("Subject isolated via Apple Vision")
                } catch {
                    self.isGeneratingMask = false
                    self.errorMessage = error.localizedDescription
                }
            }
        } else {
            // Movie mode evaluates mask per frame
            updateSettings("AI Subject Mask: \(mode.rawValue)", coalesce: false) { s in
                s.subjectIsolation.mode = mode
            }
        }
    }

    // MARK: - Frame-Specific Region Edits (Blur, Mosaic, Local Color/Light, Redact)

    public var videoFrameRate: Double {
        max(1.0, metadata?.frameRate ?? 30.0)
    }

    public var currentFrameNumber: Int {
        max(0, Int(floor(max(0, currentTime) * videoFrameRate + 1e-4)))
    }

    public var snappedCurrentFrameTime: Double {
        FrameTimeScope.snapToFrameTime(currentTime, frameRate: videoFrameRate)
    }

    public var visibleRegionEditsAtPlayhead: [RegionEditLayer] {
        let time: Double? = (mediaKind == .movie) ? currentTime : nil
        return settings.regionEdits.filter { $0.isVisible(at: time) }
    }

    public func addRegionEdit(
        effect: RegionEditEffect = .gaussianBlur,
        rect: NormalizedRect? = nil,
        singleFrameOnly: Bool = true
    ) {
        let scope: FrameTimeScope
        let name: String
        if mediaKind == .movie {
            stopPlayback()
            let snapped = snappedCurrentFrameTime
            seek(to: snapped)
            if singleFrameOnly {
                scope = .singleFrame(timeSeconds: snapped, frameRate: videoFrameRate)
                let frameNum = max(0, Int((snapped * videoFrameRate).rounded()))
                name = "\(effect.rawValue) · Frame #\(frameNum)"
            } else {
                scope = .allFrames
                name = "\(effect.rawValue) · All Frames"
            }
        } else {
            scope = .allFrames
            name = "\(effect.rawValue) Region"
        }

        let region = RegionEditLayer(
            name: name,
            rect: rect ?? NormalizedRect(x: 0.30, y: 0.30, width: 0.38, height: 0.32),
            shape: .rectangle,
            feather: 0.05,
            effect: effect,
            blurRadius: 26.0,
            mosaicScale: 18.0,
            scope: scope
        )

        updateSettings("Add \(name)", coalesce: false) { s in
            s.regionEdits.append(region)
        }
        selectedRegionID = region.id
        activeTool = .region
        activeInspectorTab = .layers
        if case .singleFrame = scope {
            showToast("Added \(effect.rawValue) on \(scope.shortLabel) only")
        } else {
            showToast("Added \(name)")
        }
    }

    public func removeRegionEdit(id: UUID) {
        updateSettings("Delete Region Edit", coalesce: false) { s in
            s.regionEdits.removeAll(where: { $0.id == id })
        }
        if selectedRegionID == id {
            selectedRegionID = settings.regionEdits.first?.id
        }
    }

    public func duplicateRegionToCurrentFrame(id: UUID) {
        guard mediaKind == .movie,
              let source = settings.regionEdits.first(where: { $0.id == id }) else { return }
        stopPlayback()
        let snapped = snappedCurrentFrameTime
        seek(to: snapped)
        let frameNum = max(0, Int((snapped * videoFrameRate).rounded()))
        var copy = source
        copy.id = UUID()
        copy.scope = .singleFrame(timeSeconds: snapped, frameRate: videoFrameRate)
        copy.name = "\(source.effect.rawValue) · Frame #\(frameNum)"

        updateSettings("Copy Region to Frame #\(frameNum)", coalesce: false) { s in
            s.regionEdits.append(copy)
        }
        selectedRegionID = copy.id
        activeTool = .region
        showToast("Copied region to Frame #\(frameNum)")
    }

    public func jumpToRegionFrame(_ region: RegionEditLayer) {
        selectedRegionID = region.id
        activeTool = .region
        if mediaKind == .movie, let anchor = region.scope.anchorTimeSeconds {
            stopPlayback()
            seek(to: anchor)
        }
    }

    // MARK: - Overlays & Freehand Drawing

    public func addTextOverlay() {
        var item = TextOverlayItem()
        if mediaKind == .movie {
            item.startTimeSeconds = max(0, currentTime)
            item.endTimeSeconds = min(max(totalDuration, currentTime + 3.0), currentTime + 4.0)
        }
        updateSettings("Add Text Layer", coalesce: false) { s in
            s.textOverlays.append(item)
        }
        selectedTextOverlayID = item.id
        activeTool = .text
        activeInspectorTab = .layers
    }

    public func removeTextOverlay(id: UUID) {
        updateSettings("Delete Text Layer", coalesce: false) { s in
            s.textOverlays.removeAll(where: { $0.id == id })
        }
        if selectedTextOverlayID == id {
            selectedTextOverlayID = settings.textOverlays.first?.id
        }
    }

    public func beginStroke(at point: NormalizedPoint) {
        var strokeScope: FrameTimeScope? = nil
        if mediaKind == .movie && brushOnlyCurrentFrame {
            stopPlayback()
            let snapped = snappedCurrentFrameTime
            seek(to: snapped)
            strokeScope = .singleFrame(timeSeconds: snapped, frameRate: videoFrameRate)
        }
        activeDrawingStroke = DrawingStroke(
            style: brushStyle,
            color: brushColor,
            widthRatio: brushWidthRatio,
            opacity: brushOpacity,
            points: [point],
            timeScope: strokeScope
        )
    }

    public func appendStrokePoint(_ point: NormalizedPoint) {
        activeDrawingStroke?.points.append(point)
    }

    public func finishStroke() {
        guard let stroke = activeDrawingStroke, !stroke.points.isEmpty else {
            activeDrawingStroke = nil
            return
        }
        activeDrawingStroke = nil
        let scopeSuffix = stroke.timeScope.map { " (\($0.shortLabel))" } ?? ""
        updateSettings("Brush Stroke (\(stroke.style.rawValue))\(scopeSuffix)", coalesce: false) { s in
            s.drawingStrokes.append(stroke)
        }
    }

    public func clearAllStrokes() {
        updateSettings("Clear Drawing Strokes", coalesce: false) { s in
            s.drawingStrokes.removeAll()
        }
    }

    // MARK: - Crop & Geometry Helpers

    public func applyCropAspectPreset(_ preset: CropAspectPreset) {
        updateSettings("Crop Aspect \(preset.rawValue)", coalesce: false) { s in
            s.cropAspectPreset = preset
            if preset == .free || preset == .original {
                s.cropRect = .full
                return
            }
            guard let targetRatio = preset.ratio else { return }
            let imgW = Double(metadata?.pixelWidth ?? 16)
            let imgH = Double(metadata?.pixelHeight ?? 9)
            let turns = ((s.quarterTurns % 4) + 4) % 4
            let effectiveW = (turns == 1 || turns == 3) ? imgH : imgW
            let effectiveH = (turns == 1 || turns == 3) ? imgW : imgH
            let sourceRatio = effectiveW / max(1, effectiveH)

            let normW: Double
            let normH: Double
            if targetRatio > sourceRatio {
                normW = 1.0
                normH = max(0.08, min(1.0, sourceRatio / targetRatio))
            } else {
                normH = 1.0
                normW = max(0.08, min(1.0, targetRatio / sourceRatio))
            }
            s.cropRect = NormalizedRect(
                x: (1.0 - normW) / 2.0,
                y: (1.0 - normH) / 2.0,
                width: normW,
                height: normH
            )
        }
    }

    public func rotate90(clockwise: Bool) {
        updateSettings(clockwise ? "Rotate 90° CW" : "Rotate 90° CCW", coalesce: false) { s in
            s.quarterTurns = (s.quarterTurns + (clockwise ? 1 : 3)) % 4
        }
    }

    // MARK: - Movie Timeline Editing (Split, Trim, Delete, Merge, Audio, Capture Frame)

    public func togglePlayPause() {
        guard mediaKind == .movie else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
            shuttleSpeed = 1.0
        } else {
            if totalDuration > 0 && currentTime >= totalDuration - 0.05 {
                seek(to: 0)
            }
            player.rate = Float(shuttleSpeed)
            isPlaying = true
        }
    }

    public func stopPlayback() {
        player.pause()
        isPlaying = false
        shuttleSpeed = 1.0
    }

    public func seek(to seconds: Double) {
        let clamped = max(0, min(max(0.01, totalDuration), seconds))
        currentTime = clamped
        let cm = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    public func stepFrame(forward: Bool) {
        guard mediaKind == .movie else { return }
        stopPlayback()
        let fps = videoFrameRate
        let nextFrame = max(0, currentFrameNumber + (forward ? 1 : -1))
        let targetSec = min(max(0, totalDuration - (0.25 / fps)), Double(nextFrame) / fps)
        seek(to: targetSec)
    }

    public func shuttleJ() {
        guard mediaKind == .movie else { return }
        seek(to: max(0, currentTime - 1.5))
    }

    public func shuttleK() {
        stopPlayback()
    }

    public func shuttleL() {
        guard mediaKind == .movie else { return }
        if !isPlaying {
            shuttleSpeed = 1.0
            player.rate = 1.0
            isPlaying = true
        } else {
            shuttleSpeed = shuttleSpeed < 2.0 ? 2.0 : (shuttleSpeed < 4.0 ? 4.0 : 1.0)
            player.rate = Float(shuttleSpeed)
        }
    }

    public func splitTimelineAtPlayhead() {
        guard mediaKind == .movie, !settings.timeline.segments.isEmpty else { return }
        var cursor = 0.0
        for (idx, seg) in settings.timeline.segments.enumerated() {
            let segDur = seg.playbackDuration
            if currentTime > cursor + 0.08 && currentTime < cursor + segDur - 0.08 {
                let offsetInPlayback = currentTime - cursor
                let splitSourceTime = seg.trimStart + offsetInPlayback * seg.speed
                let firstHalf = TimelineClipSegment(
                    sourcePath: seg.sourcePath,
                    displayName: "\(seg.displayName) A",
                    sourceDuration: seg.sourceDuration,
                    trimStart: seg.trimStart,
                    trimEnd: splitSourceTime,
                    speed: seg.speed
                )
                let secondHalf = TimelineClipSegment(
                    sourcePath: seg.sourcePath,
                    displayName: "\(seg.displayName) B",
                    sourceDuration: seg.sourceDuration,
                    trimStart: splitSourceTime,
                    trimEnd: seg.trimEnd,
                    speed: seg.speed
                )
                updateSettings("Split Clip at \(Self.formatTimecode(currentTime))", coalesce: false) { s in
                    s.timeline.segments.replaceSubrange(idx...idx, with: [firstHalf, secondHalf])
                }
                selectedSegmentID = secondHalf.id
                showToast("Split clip into two segments")
                return
            }
            cursor += segDur
        }
        showToast("Move playhead inside a clip to split")
    }

    public func setMarkInAtPlayhead() {
        guard let (idx, seg, cursor) = segmentContaining(time: currentTime) else { return }
        let localSource = seg.trimStart + (currentTime - cursor) * seg.speed
        guard localSource < seg.trimEnd - 0.1 else { return }
        updateSettings("Trim In", coalesce: false) { s in
            s.timeline.segments[idx].trimStart = max(0, localSource)
        }
        seek(to: cursor)
    }

    public func setMarkOutAtPlayhead() {
        guard let (idx, seg, cursor) = segmentContaining(time: currentTime) else { return }
        let localSource = seg.trimStart + (currentTime - cursor) * seg.speed
        guard localSource > seg.trimStart + 0.1 else { return }
        updateSettings("Trim Out", coalesce: false) { s in
            s.timeline.segments[idx].trimEnd = min(seg.sourceDuration, localSource)
        }
    }

    public func deleteSelectedSegment() {
        guard settings.timeline.segments.count > 1,
              let id = selectedSegmentID,
              let idx = settings.timeline.segments.firstIndex(where: { $0.id == id }) else {
            showToast("Keep at least one clip segment on the timeline")
            return
        }
        updateSettings("Delete Timeline Segment", coalesce: false) { s in
            s.timeline.segments.remove(at: idx)
        }
        selectedSegmentID = settings.timeline.segments.first?.id
        showToast("Removed clip segment")
    }

    public func moveSelectedSegment(delta: Int) {
        guard let id = selectedSegmentID,
              let idx = settings.timeline.segments.firstIndex(where: { $0.id == id }) else { return }
        let newIdx = idx + delta
        guard settings.timeline.segments.indices.contains(newIdx) else { return }
        updateSettings("Reorder Timeline Clip", coalesce: false) { s in
            let item = s.timeline.segments.remove(at: idx)
            s.timeline.segments.insert(item, at: newIdx)
        }
    }

    public func appendMovieClipPanel() {
        let panel = NSOpenPanel()
        panel.title = "Append Movie Clip to Timeline"
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie, .video]
        if panel.runModal() == .OK, let url = panel.url {
            Task {
                let meta = await MediaMetadata.inspectMovie(at: url)
                let dur = max(0.1, meta.durationSeconds ?? 1.0)
                let seg = TimelineClipSegment(
                    sourcePath: url.path,
                    displayName: url.lastPathComponent,
                    sourceDuration: dur
                )
                updateSettings("Append Clip: \(url.lastPathComponent)", coalesce: false) { s in
                    s.timeline.segments.append(seg)
                }
                selectedSegmentID = seg.id
                showToast("Appended \(url.lastPathComponent) to timeline")
            }
        }
    }

    public func importBackgroundAudioPanel() {
        let panel = NSOpenPanel()
        panel.title = "Select Background Audio Track"
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = MediaFormatRegistry.audioContentTypes
        if panel.runModal() == .OK, let url = panel.url {
            updateSettings("Add Background Audio", coalesce: false) { s in
                s.timeline.backgroundAudioPath = url.path
            }
            showToast("Added background music: \(url.lastPathComponent)")
        }
    }

    public func extractCurrentVideoFrameToPhoto() {
        guard mediaKind == .movie else { return }
        Task {
            do {
                let built = try await VideoCompositionBuilder.build(settings: settings, includeAudio: false)
                let gen = AVAssetImageGenerator(asset: built.composition)
                gen.videoComposition = built.videoComposition
                gen.appliesPreferredTrackTransform = true
                gen.requestedTimeToleranceBefore = .zero
                gen.requestedTimeToleranceAfter = .zero
                let cmTime = CMTime(seconds: currentTime, preferredTimescale: 600)
                let cg = try await gen.image(at: cmTime).image

                let tmp = FileManager.default.temporaryDirectory
                    .appendingPathComponent("Lucentra-Frame-\(Int(Date().timeIntervalSince1970)).png")
                guard let dest = CGImageDestinationCreateWithURL(tmp as CFURL, UTType.png.identifier as CFString, 1, nil) else {
                    return
                }
                CGImageDestinationAddImage(dest, cg, nil)
                CGImageDestinationFinalize(dest)

                await loadPhoto(from: tmp, initialSettings: .identity)
                showToast("Captured graded frame into Photo Studio")
            } catch {
                errorMessage = "Frame capture failed: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - .lucentra Sidecar Project Save & Load

    public func saveProjectPanel() {
        guard let url = mediaURL, let kind = mediaKind else { return }
        let panel = NSSavePanel()
        panel.title = "Save Lucentra Project"
        panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + ".lucentra"
        if let ut = UTType(filenameExtension: MediaFormatRegistry.projectExtension) {
            panel.allowedContentTypes = [ut]
        }
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                let project = LucentraProjectFile(
                    mediaKind: kind,
                    primaryMediaPath: url.path,
                    settings: settings
                )
                let data = try project.encodeJSON()
                try data.write(to: dest, options: .atomic)
                showToast("Saved project: \(dest.lastPathComponent)")
            } catch {
                errorMessage = "Failed to save project: \(error.localizedDescription)"
            }
        }
    }

    private func loadProjectFile(from url: URL) async {
        do {
            let data = try Data(contentsOf: url)
            let project = try LucentraProjectFile.decodeJSON(data)
            let media = URL(fileURLWithPath: project.primaryMediaPath)
            guard FileManager.default.fileExists(atPath: media.path) else {
                errorMessage = "Referenced media file not found at \(media.path)."
                return
            }
            switch project.mediaKind {
            case .photo:
                await loadPhoto(from: media, initialSettings: project.settings)
            case .movie:
                await loadMovie(from: media, initialSettings: project.settings)
            }
            showToast("Loaded project: \(url.lastPathComponent)")
        } catch {
            errorMessage = "Failed to open .lucentra project: \(error.localizedDescription)"
        }
    }

    // MARK: - Exporting Photo & Movie

    public func performExport() {
        guard let srcURL = mediaURL, let kind = mediaKind else { return }

        let panel = NSSavePanel()
        let baseName = srcURL.deletingPathExtension().lastPathComponent + "_edited"
        if kind == .photo {
            panel.title = "Export Edited Photo"
            panel.nameFieldStringValue = "\(baseName).\(photoExportOptions.format.fileExtension)"
            panel.allowedContentTypes = [photoExportOptions.format.utType]
        } else {
            panel.title = "Export Edited Movie"
            panel.nameFieldStringValue = "\(baseName).\(videoExportOptions.format.fileExtension)"
            panel.allowedContentTypes = [videoExportOptions.format.utType]
        }

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        isExporting = true
        exportProgress = 0.02
        lastExportedURL = nil
        errorMessage = nil

        let currentSettings = settings
        let pOpts = photoExportOptions
        let vOpts = videoExportOptions
        let fullPhoto = originalFullCIImage
        let mask = subjectMask

        exportTask?.cancel()
        exportTask = Task {
            do {
                if kind == .photo {
                    guard let sourceImage = fullPhoto else {
                        throw PhotoPipelineError.failedToRenderOutput
                    }
                    try await Task.detached(priority: .userInitiated) {
                        // Recompute high-res subject mask on full-res image if needed
                        var fullResMask: CIImage? = mask
                        if currentSettings.subjectIsolation.mode != .off {
                            if let hiResMask = try? SubjectMaskEngine.generateMask(for: sourceImage) {
                                fullResMask = hiResMask
                            }
                        }
                        try PhotoExportService.export(
                            sourceImage: sourceImage,
                            sourceURL: srcURL,
                            settings: currentSettings,
                            subjectMask: fullResMask,
                            options: pOpts,
                            destinationURL: destinationURL
                        )
                    }.value
                    self.exportProgress = 1.0
                } else {
                    try await VideoExportService.export(
                        settings: currentSettings,
                        options: vOpts,
                        destinationURL: destinationURL,
                        progress: { value in
                            Task { @MainActor in
                                self.exportProgress = value
                            }
                        }
                    )
                }

                self.isExporting = false
                self.lastExportedURL = destinationURL
                self.showToast("Export complete: \(destinationURL.lastPathComponent)")
            } catch {
                self.isExporting = false
                if !Task.isCancelled {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    public func cancelExport() {
        exportTask?.cancel()
        exportTask = nil
        isExporting = false
        exportProgress = 0
    }

    public func revealLastExportInFinder() {
        if let url = lastExportedURL {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    // MARK: - Render Scheduling

    public func triggerRenderForCurrentMedia(immediate: Bool = false) {
        switch mediaKind {
        case .photo:
            schedulePreviewRender(immediate: immediate)
        case .movie:
            scheduleVideoCompositionRebuild(immediate: immediate)
        case .none:
            break
        }
    }

    private func schedulePreviewRender(immediate: Bool) {
        guard let working = workingPreviewCIImage else { return }
        let capturedSettings = settings
        let capturedMask = subjectMask
        let skipGeom = (activeTool == .crop)
        let engine = renderEngine

        previewRenderTask?.cancel()
        isRenderingPreview = true

        previewRenderTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 28_000_000) // ~35fps smooth debounce
            }
            guard !Task.isCancelled else { return }

            let result: (CGImage?, HistogramData) = await Task.detached(priority: .userInitiated) {
                let rendered = engine.render(
                    source: working,
                    settings: capturedSettings,
                    subjectMask: capturedMask,
                    skipGeometry: skipGeom
                )
                let cg = engine.makeCGImage(from: rendered, colorSpace: .displayP3)
                let hist = HistogramAnalyzer.compute(from: rendered, context: engine.context)
                return (cg, hist)
            }.value

            guard !Task.isCancelled else { return }
            self.previewCGImage = result.0
            self.histogram = result.1
            self.isRenderingPreview = false
        }
    }

    private func scheduleVideoCompositionRebuild(immediate: Bool) {
        let capturedSettings = settings
        let resumeTime = currentTime
        let wasPlaying = isPlaying

        videoRebuildTask?.cancel()
        isRebuildingVideo = true

        videoRebuildTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 140_000_000)
            }
            guard !Task.isCancelled else { return }

            do {
                let built = try await VideoCompositionBuilder.build(settings: capturedSettings)
                guard !Task.isCancelled else { return }

                let item = AVPlayerItem(asset: built.composition)
                item.videoComposition = built.videoComposition
                item.audioMix = built.audioMix

                self.totalDuration = built.durationSeconds
                self.player.replaceCurrentItem(with: item)

                let endGuard = 0.25 / max(1.0, built.frameRate)
                let targetTime = min(max(0, resumeTime), max(0, built.durationSeconds - endGuard))
                await self.player.seek(
                    to: CMTime(seconds: targetTime, preferredTimescale: 600),
                    toleranceBefore: .zero,
                    toleranceAfter: .zero
                )
                self.currentTime = targetTime

                if wasPlaying {
                    self.player.rate = Float(self.shuttleSpeed)
                }
                self.isRebuildingVideo = false

                // Refresh live histogram from current video frame
                Task.detached(priority: .utility) { [renderEngine] in
                    let gen = AVAssetImageGenerator(asset: built.composition)
                    gen.videoComposition = built.videoComposition
                    gen.maximumSize = CGSize(width: 240, height: 240)
                    if let cg = try? await gen.image(at: CMTime(seconds: targetTime, preferredTimescale: 600)).image {
                        let hist = HistogramAnalyzer.compute(from: CIImage(cgImage: cg), context: renderEngine.context)
                        await MainActor.run {
                            self.histogram = hist
                        }
                    }
                }
            } catch {
                self.isRebuildingVideo = false
                if !Task.isCancelled {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func captureRawVideoFrame() async -> CIImage? {
        guard let url = mediaURL else { return nil }
        let asset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        let cm = CMTime(seconds: currentTime, preferredTimescale: 600)
        guard let cg = try? await gen.image(at: cm).image else { return nil }
        return CIImage(cgImage: cg)
    }

    private func segmentContaining(time: Double) -> (Int, TimelineClipSegment, Double)? {
        var cursor = 0.0
        for (idx, seg) in settings.timeline.segments.enumerated() {
            let end = cursor + seg.playbackDuration
            if time >= cursor - 0.01 && time <= end + 0.01 {
                return (idx, seg, cursor)
            }
            cursor = end
        }
        return nil
    }

    private func setupPlayerObservers() {
        let interval = CMTime(seconds: 1.0 / 30.0, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            Task { @MainActor in
                if time.isNumeric {
                    self.currentTime = max(0, time.seconds)
                }
            }
        }

        playerEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
                self?.shuttleSpeed = 1.0
            }
        }
    }

    private func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    private static func makeWorkingPreview(from image: CIImage, maxEdge: CGFloat) -> CIImage {
        let ext = image.extent
        let longest = max(ext.width, ext.height)
        guard longest > maxEdge, longest > 0 else { return image }
        let scale = maxEdge / longest
        return image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }

    public static func formatTimecode(_ seconds: Double) -> String {
        let safe = max(0, seconds)
        let mins = Int(safe) / 60
        let secs = Int(safe) % 60
        let hundredths = Int((safe - floor(safe)) * 100)
        return String(format: "%02d:%02d.%02d", mins, secs, hundredths)
    }

    private static func generateStudioTestPhoto(to url: URL) throws {
        let w = 1600
        let h = 1000
        let cs = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }

        // Sunset mountain twilight gradient
        let colors = [
            CGColor(srgbRed: 0.08, green: 0.11, blue: 0.24, alpha: 1),
            CGColor(srgbRed: 0.42, green: 0.18, blue: 0.36, alpha: 1),
            CGColor(srgbRed: 0.94, green: 0.52, blue: 0.28, alpha: 1),
            CGColor(srgbRed: 0.99, green: 0.84, blue: 0.52, alpha: 1)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.38, 0.72, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 260), options: [.drawsAfterEndLocation])
        }

        // Glowing sun disc
        if let sunGrad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(srgbRed: 1.0, green: 0.98, blue: 0.88, alpha: 1),
                CGColor(srgbRed: 1.0, green: 0.74, blue: 0.30, alpha: 0.45),
                CGColor(srgbRed: 1.0, green: 0.48, blue: 0.18, alpha: 0.0)
            ] as CFArray,
            locations: [0.0, 0.45, 1.0]
        ) {
            let sunCenter = CGPoint(x: Double(w) * 0.62, y: Double(h) * 0.56)
            ctx.drawRadialGradient(sunGrad, startCenter: sunCenter, startRadius: 10, endCenter: sunCenter, endRadius: 230, options: [])
        }

        // Distant mountain ridge
        ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.13, blue: 0.24, alpha: 1))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 0, y: 0))
        ctx.addLine(to: CGPoint(x: 0, y: 420))
        ctx.addLine(to: CGPoint(x: 290, y: 590))
        ctx.addLine(to: CGPoint(x: 610, y: 430))
        ctx.addLine(to: CGPoint(x: 980, y: 640))
        ctx.addLine(to: CGPoint(x: 1320, y: 480))
        ctx.addLine(to: CGPoint(x: w, y: 570))
        ctx.addLine(to: CGPoint(x: w, y: 0))
        ctx.closePath()
        ctx.fillPath()

        // Foreground silhouette peaks
        ctx.setFillColor(CGColor(srgbRed: 0.07, green: 0.08, blue: 0.13, alpha: 1))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 0, y: 0))
        ctx.addLine(to: CGPoint(x: 0, y: 310))
        ctx.addLine(to: CGPoint(x: 380, y: 450))
        ctx.addLine(to: CGPoint(x: 780, y: 260))
        ctx.addLine(to: CGPoint(x: 1180, y: 420))
        ctx.addLine(to: CGPoint(x: w, y: 290))
        ctx.addLine(to: CGPoint(x: w, y: 0))
        ctx.closePath()
        ctx.fillPath()

        // Color reference swatches in corner for calibration feel
        let swatches: [(Double, Double, Double)] = [
            (0.92, 0.24, 0.28), (0.96, 0.68, 0.20), (0.24, 0.78, 0.48),
            (0.18, 0.68, 0.92), (0.58, 0.36, 0.90), (0.94, 0.94, 0.96)
        ]
        for (i, sw) in swatches.enumerated() {
            ctx.setFillColor(CGColor(srgbRed: sw.0, green: sw.1, blue: sw.2, alpha: 0.92))
            ctx.fill(CGRect(x: 56 + i * 52, y: 44, width: 38, height: 22))
        }

        guard let cg = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return
        }
        CGImageDestinationAddImage(dest, cg, nil)
        CGImageDestinationFinalize(dest)
    }
}
