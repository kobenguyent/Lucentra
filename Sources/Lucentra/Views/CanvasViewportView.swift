import SwiftUI
import AVKit
import LucentraCore

public struct NativeVideoPlayerView: NSViewRepresentable {
    public let player: AVPlayer

    public init(player: AVPlayer) {
        self.player = player
    }

    public func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.showsFullScreenToggleButton = false
        view.player = player
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
        return view
    }

    public func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}

public struct CheckerboardBackground: View {
    public var squareSize: CGFloat = 12

    public var body: some View {
        Canvas { ctx, size in
            let cols = Int(ceil(size.width / squareSize))
            let rows = Int(ceil(size.height / squareSize))
            for r in 0..<rows {
                for c in 0..<cols {
                    let isLight = (r + c) % 2 == 0
                    let rect = CGRect(
                        x: CGFloat(c) * squareSize,
                        y: CGFloat(r) * squareSize,
                        width: squareSize,
                        height: squareSize
                    )
                    ctx.fill(Path(rect), with: .color(isLight ? Color(white: 0.22) : Color(white: 0.16)))
                }
            }
        }
    }
}

public struct CanvasViewportView: View {
    @ObservedObject public var vm: StudioViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var dragStartCropRect: NormalizedRect?
    @State private var dragStartRegionRect: NormalizedRect?
    @State private var newRegionDragOrigin: CGPoint?
    @State private var newRegionDragCurrent: CGPoint?
    @State private var hoveredHUDAction: String?

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        GeometryReader { outer in
            ZStack {
                // Darkroom obsidian background
                Color(red: 0.065, green: 0.07, blue: 0.085)

                if vm.mediaKind == .photo {
                    photoCanvas(in: outer.size)
                } else if vm.mediaKind == .movie {
                    movieCanvas(in: outer.size)
                }

                // Floating live histogram HUD when toggled
                if vm.showHistogramOverlay && vm.hasMediaLoaded {
                    VStack {
                        HStack {
                            Spacer()
                            HistogramView(data: vm.histogram, height: 74)
                                .frame(width: 220)
                                .padding(10)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                                .padding(14)
                        }
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }

                // Bottom active mode & zoom HUD
                if vm.hasMediaLoaded {
                    VStack {
                        Spacer()
                        HStack(spacing: 10) {
                            if vm.isRenderingPreview || vm.isRebuildingVideo || vm.isGeneratingMask {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text(vm.isGeneratingMask ? "Isolating Subject…" : "Rendering…")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.primary.opacity(0.9))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                                .shadow(color: .black.opacity(0.42), radius: 12, y: 4)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            }

                            if vm.activeTool == .crop {
                                HStack(spacing: 10) {
                                    Image(systemName: "crop")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.orange)
                                    Text("Drag crop box handles")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.primary.opacity(0.92))
                                    hudCapsuleActionButton(
                                        id: "applyCrop",
                                        title: "Apply Crop",
                                        tint: .orange
                                    ) {
                                        withAnimation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.88)) {
                                            vm.activeTool = .select
                                        }
                                        vm.triggerRenderForCurrentMedia(immediate: true)
                                    }
                                }
                                .padding(.leading, 14)
                                .padding(.trailing, 5)
                                .padding(.vertical, 5)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                                .shadow(color: .black.opacity(0.45), radius: 14, y: 5)
                                .transition(.opacity.combined(with: .offset(y: 6)))
                            }

                            if vm.activeTool == .region {
                                HStack(spacing: 10) {
                                    Image(systemName: "viewfinder")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(.cyan)
                                    Text(vm.mediaKind == .movie
                                         ? "Drag on canvas to edit Frame #\(vm.currentFrameNumber) only"
                                         : "Drag on canvas to add Blur / Regional Edit")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.primary.opacity(0.92))
                                    hudCapsuleActionButton(
                                        id: "regionDone",
                                        title: "Done",
                                        tint: .cyan
                                    ) {
                                        withAnimation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.88)) {
                                            vm.activeTool = .select
                                        }
                                    }
                                }
                                .padding(.leading, 14)
                                .padding(.trailing, 5)
                                .padding(.vertical, 5)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                                .shadow(color: .black.opacity(0.45), radius: 14, y: 5)
                                .transition(.opacity.combined(with: .offset(y: 6)))
                            }

                            Spacer()

                            // Zoom pill
                            if vm.mediaKind == .photo {
                                HStack(spacing: 4) {
                                    hudZoomIconButton(
                                        id: "zoomOut",
                                        icon: "minus.magnifyingglass",
                                        help: "Zoom Out"
                                    ) {
                                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                                            vm.zoomScale = max(0.25, vm.zoomScale - 0.25)
                                        }
                                    }

                                    Text("\(Int(vm.zoomScale * 100))%")
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .monospacedDigit()
                                        .foregroundStyle(.primary.opacity(0.92))
                                        .frame(minWidth: 48)

                                    hudZoomIconButton(
                                        id: "zoomIn",
                                        icon: "plus.magnifyingglass",
                                        help: "Zoom In"
                                    ) {
                                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                                            vm.zoomScale = min(4.0, vm.zoomScale + 0.25)
                                        }
                                    }

                                    Rectangle()
                                        .fill(Color.white.opacity(0.14))
                                        .frame(width: 1, height: 16)
                                        .padding(.horizontal, 4)

                                    let fitHovered = hoveredHUDAction == "zoomFit"
                                    Button {
                                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                                            vm.zoomScale = 1.0
                                        }
                                    } label: {
                                        Text("Fit")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.orange)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 5)
                                            .background(
                                                Color.orange.opacity(fitHovered ? 0.24 : 0.14),
                                                in: Capsule()
                                            )
                                            .overlay(
                                                Capsule()
                                                    .strokeBorder(Color.orange.opacity(fitHovered ? 0.45 : 0.25), lineWidth: 1)
                                            )
                                            .contentShape(Capsule())
                                    }
                                    .buttonStyle(CanvasHUDPressButtonStyle(reduceMotion: reduceMotion))
                                    .onHover { hovering in
                                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                                            hoveredHUDAction = hovering ? "zoomFit" : (hoveredHUDAction == "zoomFit" ? nil : hoveredHUDAction)
                                        }
                                    }
                                    .help("Reset Zoom to Fit")
                                }
                                .padding(.leading, 6)
                                .padding(.trailing, 5)
                                .padding(.vertical, 5)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                                .shadow(color: .black.opacity(0.45), radius: 14, y: 5)
                            }
                        }
                        .padding(16)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: vm.activeTool)
                    }
                }
            }
        }
    }

    // MARK: - Photo Viewport

    @ViewBuilder
    private func photoCanvas(in containerSize: CGSize) -> some View {
        let displayCG = vm.isHoldingCompareOriginal ? (vm.originalPreviewCGImage ?? vm.previewCGImage) : vm.previewCGImage
        if let cg = displayCG {
            let imgSize = CGSize(width: cg.width, height: cg.height)
            let fit = aspectFitSize(content: imgSize, container: CGSize(width: max(80, containerSize.width - 48), height: max(80, containerSize.height - 64)))
            let scaledSize = CGSize(width: fit.width * vm.zoomScale, height: fit.height * vm.zoomScale)

            ScrollView([.horizontal, .vertical], showsIndicators: vm.zoomScale > 1.02) {
                ZStack {
                    CheckerboardBackground()
                        .frame(width: scaledSize.width, height: scaledSize.height)

                    if vm.showBeforeAfterSplit, let origCG = vm.originalPreviewCGImage, vm.activeTool != .crop {
                        beforeAfterView(original: origCG, edited: cg, size: scaledSize)
                    } else {
                        Image(decorative: cg, scale: 1.0)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: scaledSize.width, height: scaledSize.height)
                    }

                    // Interactive Region Edit Overlay (Blur, Mosaic, Color, Redact)
                    if vm.activeTool == .region {
                        regionEditOverlay(size: scaledSize)
                    }

                    // Live drawing preview overlay when drawing tool active
                    if vm.activeTool == .draw {
                        drawingInteractionOverlay(size: scaledSize)
                    }

                    // Interactive text drag handles when text tool active
                    if vm.activeTool == .text {
                        textDragOverlay(size: scaledSize)
                    }

                    // Interactive Crop Overlay
                    if vm.activeTool == .crop {
                        cropOverlay(size: scaledSize)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .shadow(color: .black.opacity(0.65), radius: 22, y: 10)
                .frame(
                    minWidth: max(containerSize.width, scaledSize.width + 48),
                    minHeight: max(containerSize.height, scaledSize.height + 64)
                )
            }
        } else {
            ProgressView("Decoding Photo…")
        }
    }

    // MARK: - Movie Viewport

    @ViewBuilder
    private func movieCanvas(in containerSize: CGSize) -> some View {
        let videoAspect: CGFloat = {
            if let meta = vm.metadata, meta.pixelWidth > 0, meta.pixelHeight > 0 {
                let turns = ((vm.settings.quarterTurns % 4) + 4) % 4
                let w = (turns == 1 || turns == 3) ? CGFloat(meta.pixelHeight) : CGFloat(meta.pixelWidth)
                let h = (turns == 1 || turns == 3) ? CGFloat(meta.pixelWidth) : CGFloat(meta.pixelHeight)
                let crop = vm.settings.cropRect.clamped()
                return (w * CGFloat(crop.width)) / max(1, h * CGFloat(crop.height))
            }
            return 16.0 / 9.0
        }()

        let maxBox = CGSize(width: max(120, containerSize.width - 48), height: max(120, containerSize.height - 56))
        let fitted = aspectFitSize(content: CGSize(width: videoAspect * 1000, height: 1000), container: maxBox)

        ZStack {
            NativeVideoPlayerView(player: vm.player)
                .frame(width: fitted.width, height: fitted.height)
                .background(Color.black)

            if vm.activeTool == .region {
                regionEditOverlay(size: fitted)
            }

            if vm.activeTool == .draw {
                drawingInteractionOverlay(size: fitted)
            }

            if vm.activeTool == .text {
                textDragOverlay(size: fitted)
            }

            if vm.activeTool == .crop {
                cropOverlay(size: fitted)
            }
        }
        .frame(width: fitted.width, height: fitted.height)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .shadow(color: .black.opacity(0.7), radius: 24, y: 10)
    }

    // MARK: - Before / After Split-Screen Comparison

    private func beforeAfterView(original: CGImage, edited: CGImage, size: CGSize) -> some View {
        let splitX = max(0, min(size.width, CGFloat(vm.splitPosition) * size.width))

        return ZStack(alignment: .leading) {
            Image(decorative: edited, scale: 1.0)
                .resizable()
                .frame(width: size.width, height: size.height)

            Image(decorative: original, scale: 1.0)
                .resizable()
                .frame(width: size.width, height: size.height)
                .mask(
                    HStack(spacing: 0) {
                        Rectangle().frame(width: splitX)
                        Spacer(minLength: 0)
                    }
                )

            // Vertical divider line + handle
            Rectangle()
                .fill(Color.white.opacity(0.9))
                .frame(width: 2, height: size.height)
                .shadow(color: .black.opacity(0.8), radius: 3)
                .offset(x: splitX - 1)

            Circle()
                .fill(Color.white)
                .frame(width: 26, height: 26)
                .overlay(
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.black)
                )
                .shadow(color: .black.opacity(0.6), radius: 4)
                .offset(x: splitX - 13)

            // Labels
            VStack {
                HStack {
                    Text("BEFORE")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.black.opacity(0.65), in: Capsule())
                    Spacer()
                    Text("AFTER")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.orange.opacity(0.85), in: Capsule())
                }
                .padding(10)
                Spacer()
            }
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { val in
                    vm.splitPosition = max(0.02, min(0.98, Double(val.location.x / max(1, size.width))))
                }
        )
    }

    // MARK: - Freehand Drawing & Mosaic Censor Overlay

    private func drawingInteractionOverlay(size: CGSize) -> some View {
        ZStack {
            // Render in-progress stroke smoothly before committing to CoreImage
            if let stroke = vm.activeDrawingStroke, stroke.points.count >= 1 {
                Canvas { ctx, sz in
                    var path = Path()
                    let first = CGPoint(x: stroke.points[0].x * sz.width, y: stroke.points[0].y * sz.height)
                    path.move(to: first)
                    for pt in stroke.points.dropFirst() {
                        path.addLine(to: CGPoint(x: pt.x * sz.width, y: pt.y * sz.height))
                    }
                    let lw = max(4, CGFloat(stroke.widthRatio) * min(sz.width, sz.height) * (stroke.style == .pen ? 1.0 : 2.2))
                    let drawColor: Color
                    switch stroke.style {
                    case .mosaicCensor:
                        drawColor = Color.white.opacity(0.55)
                    case .blurBrush:
                        drawColor = Color.cyan.opacity(0.50)
                    case .highlighter:
                        drawColor = Color(red: stroke.color.red, green: stroke.color.green, blue: stroke.color.blue).opacity(0.45)
                    case .pen:
                        drawColor = Color(red: stroke.color.red, green: stroke.color.green, blue: stroke.color.blue).opacity(stroke.opacity)
                    }
                    ctx.stroke(path, with: .color(drawColor), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let nx = max(0, min(1, Double(value.location.x / max(1, size.width))))
                    let ny = max(0, min(1, Double(value.location.y / max(1, size.height))))
                    let pt = NormalizedPoint(x: nx, y: ny)
                    if vm.activeDrawingStroke == nil {
                        vm.beginStroke(at: pt)
                    } else {
                        vm.appendStrokePoint(pt)
                    }
                }
                .onEnded { _ in
                    vm.finishStroke()
                }
        )
    }

    // MARK: - Interactive Frame-Specific Region Edit Overlay

    private func regionEditOverlay(size: CGSize) -> some View {
        let visible = vm.visibleRegionEditsAtPlayhead

        return ZStack(alignment: .topLeading) {
            // Drag on empty area to draw a new blur region directly on this exact frame
            Color.white.opacity(0.001)
                .frame(width: size.width, height: size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { val in
                            if newRegionDragOrigin == nil {
                                if vm.mediaKind == .movie { vm.stopPlayback() }
                                newRegionDragOrigin = val.startLocation
                            }
                            newRegionDragCurrent = val.location
                        }
                        .onEnded { val in
                            defer {
                                newRegionDragOrigin = nil
                                newRegionDragCurrent = nil
                            }
                            guard let origin = newRegionDragOrigin else { return }
                            let end = val.location
                            let minX = max(0, min(origin.x, end.x)) / max(1, size.width)
                            let minY = max(0, min(origin.y, end.y)) / max(1, size.height)
                            let maxX = min(size.width, max(origin.x, end.x)) / max(1, size.width)
                            let maxY = min(size.height, max(origin.y, end.y)) / max(1, size.height)
                            let w = maxX - minX
                            let h = maxY - minY
                            guard w >= 0.04 && h >= 0.04 else { return }
                            vm.addRegionEdit(
                                effect: .gaussianBlur,
                                rect: NormalizedRect(x: minX, y: minY, width: w, height: h),
                                singleFrameOnly: true
                            )
                        }
                )

            // Live marquee box while drawing a new region
            if let origin = newRegionDragOrigin, let cur = newRegionDragCurrent {
                let bx = min(origin.x, cur.x)
                let by = min(origin.y, cur.y)
                let bw = abs(cur.x - origin.x)
                let bh = abs(cur.y - origin.y)
                Rectangle()
                    .fill(Color.cyan.opacity(0.18))
                    .overlay(
                        Rectangle()
                            .stroke(Color.cyan, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    )
                    .frame(width: max(2, bw), height: max(2, bh))
                    .offset(x: bx, y: by)
                    .allowsHitTesting(false)
            }

            // Existing regions active on the current frame
            ForEach(visible) { region in
                let isSelected = vm.selectedRegionID == region.id
                let r = region.rect.clamped()
                let box = CGRect(
                    x: CGFloat(r.x) * size.width,
                    y: CGFloat(r.y) * size.height,
                    width: CGFloat(r.width) * size.width,
                    height: CGFloat(r.height) * size.height
                )
                let accent: Color = isSelected ? .cyan : .orange

                Group {
                    if region.shape == .ellipse {
                        Ellipse()
                            .stroke(accent, style: StrokeStyle(lineWidth: isSelected ? 2 : 1.5, dash: [6, 4]))
                            .background(Ellipse().fill(Color.white.opacity(0.001)))
                    } else {
                        Rectangle()
                            .stroke(accent, style: StrokeStyle(lineWidth: isSelected ? 2 : 1.5, dash: [6, 4]))
                            .background(Color.white.opacity(0.001))
                    }
                }
                .frame(width: box.width, height: box.height)
                .offset(x: box.minX, y: box.minY)
                .gesture(
                    DragGesture()
                        .onChanged { val in
                            vm.selectedRegionID = region.id
                            guard let idx = vm.settings.regionEdits.firstIndex(where: { $0.id == region.id }) else { return }
                            if dragStartRegionRect == nil { dragStartRegionRect = vm.settings.regionEdits[idx].rect }
                            guard let base = dragStartRegionRect else { return }
                            let dx = Double(val.translation.width / max(1, size.width))
                            let dy = Double(val.translation.height / max(1, size.height))
                            let newX = max(0, min(1 - base.width, base.x + dx))
                            let newY = max(0, min(1 - base.height, base.y + dy))
                            vm.settings.regionEdits[idx].rect = NormalizedRect(x: newX, y: newY, width: base.width, height: base.height)
                            vm.triggerRenderForCurrentMedia()
                        }
                        .onEnded { _ in
                            dragStartRegionRect = nil
                            vm.commitDirectSettings("Move Region Edit", coalesce: false)
                        }
                )

                // Floating label tag above region
                HStack(spacing: 4) {
                    Image(systemName: region.effect.icon)
                        .font(.system(size: 8.5))
                    Text("\(region.effect.rawValue) · \(region.scope.shortLabel)")
                        .font(.system(size: 9.5, weight: .bold))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(accent.opacity(0.9), in: Capsule())
                .foregroundStyle(.black)
                .offset(x: box.minX, y: max(2, box.minY - 20))
                .allowsHitTesting(false)

                // 4 Corner resize handles for the selected region
                if isSelected {
                    regionCornerHandle(regionID: region.id, at: CGPoint(x: box.minX, y: box.minY), size: size, corner: .topLeft)
                    regionCornerHandle(regionID: region.id, at: CGPoint(x: box.maxX, y: box.minY), size: size, corner: .topRight)
                    regionCornerHandle(regionID: region.id, at: CGPoint(x: box.minX, y: box.maxY), size: size, corner: .bottomLeft)
                    regionCornerHandle(regionID: region.id, at: CGPoint(x: box.maxX, y: box.maxY), size: size, corner: .bottomRight)
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func regionCornerHandle(regionID: UUID, at pt: CGPoint, size: CGSize, corner: CropCorner) -> some View {
        Circle()
            .fill(Color.white)
            .frame(width: 13, height: 13)
            .overlay(Circle().stroke(Color.cyan, lineWidth: 2.5))
            .shadow(color: .black.opacity(0.6), radius: 2)
            .position(pt)
            .gesture(
                DragGesture()
                    .onChanged { val in
                        guard let idx = vm.settings.regionEdits.firstIndex(where: { $0.id == regionID }) else { return }
                        if dragStartRegionRect == nil { dragStartRegionRect = vm.settings.regionEdits[idx].rect }
                        guard let base = dragStartRegionRect else { return }
                        let dx = Double(val.translation.width / max(1, size.width))
                        let dy = Double(val.translation.height / max(1, size.height))

                        var x = base.x
                        var y = base.y
                        var w = base.width
                        var h = base.height

                        switch corner {
                        case .topLeft:
                            let nx = max(0, min(base.x + base.width - 0.05, base.x + dx))
                            let ny = max(0, min(base.y + base.height - 0.05, base.y + dy))
                            w = (base.x + base.width) - nx
                            h = (base.y + base.height) - ny
                            x = nx
                            y = ny
                        case .topRight:
                            let ny = max(0, min(base.y + base.height - 0.05, base.y + dy))
                            w = max(0.05, min(1 - base.x, base.width + dx))
                            h = (base.y + base.height) - ny
                            y = ny
                        case .bottomLeft:
                            let nx = max(0, min(base.x + base.width - 0.05, base.x + dx))
                            w = (base.x + base.width) - nx
                            h = max(0.05, min(1 - base.y, base.height + dy))
                            x = nx
                        case .bottomRight:
                            w = max(0.05, min(1 - base.x, base.width + dx))
                            h = max(0.05, min(1 - base.y, base.height + dy))
                        }

                        vm.settings.regionEdits[idx].rect = NormalizedRect(x: x, y: y, width: w, height: h)
                        vm.triggerRenderForCurrentMedia()
                    }
                    .onEnded { _ in
                        dragStartRegionRect = nil
                        vm.commitDirectSettings("Resize Region Edit", coalesce: false)
                    }
            )
    }

    // MARK: - Interactive Draggable Text Positioning Overlay

    private func textDragOverlay(size: CGSize) -> some View {
        ZStack {
            ForEach(vm.settings.textOverlays) { overlay in
                let isSelected = vm.selectedTextOverlayID == overlay.id
                let px = CGFloat(overlay.positionX) * size.width
                let py = CGFloat(overlay.positionY) * size.height

                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                        .font(.system(size: 9))
                    Text(overlay.text.prefix(18))
                        .font(.system(size: 10, weight: .semibold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(isSelected ? Color.orange.opacity(0.85) : Color.black.opacity(0.65), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.75), lineWidth: isSelected ? 1.5 : 0.8))
                .position(x: px, y: py)
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { val in
                            vm.selectedTextOverlayID = overlay.id
                            let nx = max(0.02, min(0.98, Double(val.location.x / max(1, size.width))))
                            let ny = max(0.02, min(0.98, Double(val.location.y / max(1, size.height))))
                            if let idx = vm.settings.textOverlays.firstIndex(where: { $0.id == overlay.id }) {
                                vm.settings.textOverlays[idx].positionX = nx
                                vm.settings.textOverlays[idx].positionY = ny
                                vm.triggerRenderForCurrentMedia()
                            }
                        }
                        .onEnded { _ in
                            vm.commitDirectSettings("Move Text Layer", coalesce: false)
                        }
                )
            }
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: - Interactive Crop Box Overlay with Handles & Guides

    private func cropOverlay(size: CGSize) -> some View {
        let r = vm.settings.cropRect.clamped()
        let box = CGRect(
            x: CGFloat(r.x) * size.width,
            y: CGFloat(r.y) * size.height,
            width: CGFloat(r.width) * size.width,
            height: CGFloat(r.height) * size.height
        )

        return ZStack(alignment: .topLeading) {
            // Dimmed outside region
            Path { p in
                p.addRect(CGRect(origin: .zero, size: size))
                p.addRect(box)
            }
            .fill(Color.black.opacity(0.58), style: FillStyle(eoFill: true))

            // Composition Guide Lines inside Crop Box
            cropGuidePath(in: box, style: vm.cropGridGuide)
                .stroke(Color.white.opacity(0.45), lineWidth: 0.8)

            // Crop box border & body drag (reposition box)
            Rectangle()
                .stroke(Color.orange, lineWidth: 2)
                .background(Color.white.opacity(0.001))
                .frame(width: box.width, height: box.height)
                .offset(x: box.minX, y: box.minY)
                .gesture(
                    DragGesture()
                        .onChanged { val in
                            if dragStartCropRect == nil { dragStartCropRect = vm.settings.cropRect }
                            guard let base = dragStartCropRect else { return }
                            let dx = Double(val.translation.width / max(1, size.width))
                            let dy = Double(val.translation.height / max(1, size.height))
                            let newX = max(0, min(1 - base.width, base.x + dx))
                            let newY = max(0, min(1 - base.height, base.y + dy))
                            vm.settings.cropRect = NormalizedRect(x: newX, y: newY, width: base.width, height: base.height)
                        }
                        .onEnded { _ in
                            dragStartCropRect = nil
                            vm.commitDirectSettings("Reposition Crop", coalesce: false)
                        }
                )

            // 4 Corner resize handles
            cropCornerHandle(at: CGPoint(x: box.minX, y: box.minY), size: size, corner: .topLeft)
            cropCornerHandle(at: CGPoint(x: box.maxX, y: box.minY), size: size, corner: .topRight)
            cropCornerHandle(at: CGPoint(x: box.minX, y: box.maxY), size: size, corner: .bottomLeft)
            cropCornerHandle(at: CGPoint(x: box.maxX, y: box.maxY), size: size, corner: .bottomRight)
        }
        .frame(width: size.width, height: size.height)
    }

    private enum CropCorner { case topLeft, topRight, bottomLeft, bottomRight }

    private func cropCornerHandle(at pt: CGPoint, size: CGSize, corner: CropCorner) -> some View {
        Circle()
            .fill(Color.white)
            .frame(width: 14, height: 14)
            .overlay(Circle().stroke(Color.orange, lineWidth: 2.5))
            .shadow(color: .black.opacity(0.6), radius: 2)
            .position(pt)
            .gesture(
                DragGesture()
                    .onChanged { val in
                        if dragStartCropRect == nil { dragStartCropRect = vm.settings.cropRect }
                        guard let base = dragStartCropRect else { return }
                        let dx = Double(val.translation.width / max(1, size.width))
                        let dy = Double(val.translation.height / max(1, size.height))

                        var x = base.x
                        var y = base.y
                        var w = base.width
                        var h = base.height

                        switch corner {
                        case .topLeft:
                            let nx = max(0, min(base.x + base.width - 0.08, base.x + dx))
                            let ny = max(0, min(base.y + base.height - 0.08, base.y + dy))
                            w = (base.x + base.width) - nx
                            h = (base.y + base.height) - ny
                            x = nx
                            y = ny
                        case .topRight:
                            let ny = max(0, min(base.y + base.height - 0.08, base.y + dy))
                            w = max(0.08, min(1 - base.x, base.width + dx))
                            h = (base.y + base.height) - ny
                            y = ny
                        case .bottomLeft:
                            let nx = max(0, min(base.x + base.width - 0.08, base.x + dx))
                            w = (base.x + base.width) - nx
                            h = max(0.08, min(1 - base.y, base.height + dy))
                            x = nx
                        case .bottomRight:
                            w = max(0.08, min(1 - base.x, base.width + dx))
                            h = max(0.08, min(1 - base.y, base.height + dy))
                        }

                        vm.settings.cropRect = NormalizedRect(x: x, y: y, width: w, height: h)
                    }
                    .onEnded { _ in
                        dragStartCropRect = nil
                        vm.commitDirectSettings("Adjust Crop Bounds", coalesce: false)
                    }
            )
    }

    private func cropGuidePath(in box: CGRect, style: CropGridGuide) -> Path {
        var p = Path()
        switch style {
        case .none:
            break
        case .ruleOfThirds:
            for i in 1...2 {
                let x = box.minX + box.width * CGFloat(i) / 3.0
                let y = box.minY + box.height * CGFloat(i) / 3.0
                p.move(to: CGPoint(x: x, y: box.minY))
                p.addLine(to: CGPoint(x: x, y: box.maxY))
                p.move(to: CGPoint(x: box.minX, y: y))
                p.addLine(to: CGPoint(x: box.maxX, y: y))
            }
        case .goldenRatio:
            let phi: CGFloat = 0.382
            let xs = [box.minX + box.width * phi, box.minX + box.width * (1 - phi)]
            let ys = [box.minY + box.height * phi, box.minY + box.height * (1 - phi)]
            for x in xs {
                p.move(to: CGPoint(x: x, y: box.minY)); p.addLine(to: CGPoint(x: x, y: box.maxY))
            }
            for y in ys {
                p.move(to: CGPoint(x: box.minX, y: y)); p.addLine(to: CGPoint(x: box.maxX, y: y))
            }
        case .centerCrosshair:
            p.move(to: CGPoint(x: box.midX, y: box.minY)); p.addLine(to: CGPoint(x: box.midX, y: box.maxY))
            p.move(to: CGPoint(x: box.minX, y: box.midY)); p.addLine(to: CGPoint(x: box.maxX, y: box.midY))
        case .diagonal:
            p.move(to: CGPoint(x: box.minX, y: box.minY)); p.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
            p.move(to: CGPoint(x: box.maxX, y: box.minY)); p.addLine(to: CGPoint(x: box.minX, y: box.maxY))
        }
        return p
    }

    private func hudCapsuleActionButton(
        id: String,
        title: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = hoveredHUDAction == id
        return Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint == .cyan ? Color.black.opacity(0.9) : Color.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background(tint.opacity(hovered ? 1.0 : 0.9), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(hovered ? 0.28 : 0.14), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(CanvasHUDPressButtonStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                hoveredHUDAction = hovering ? id : (hoveredHUDAction == id ? nil : hoveredHUDAction)
            }
        }
    }

    private func hudZoomIconButton(
        id: String,
        icon: String,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = hoveredHUDAction == id
        return Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovered ? Color.primary : Color.primary.opacity(0.82))
                .frame(width: 28, height: 28)
                .background(hovered ? Color.white.opacity(0.12) : Color.clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(CanvasHUDPressButtonStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                hoveredHUDAction = hovering ? id : (hoveredHUDAction == id ? nil : hoveredHUDAction)
            }
        }
        .help(help)
    }

    private func aspectFitSize(content: CGSize, container: CGSize) -> CGSize {
        guard content.width > 0, content.height > 0 else { return container }
        let scale = min(container.width / content.width, container.height / content.height)
        return CGSize(width: max(40, content.width * scale), height: max(40, content.height * scale))
    }
}

private struct CanvasHUDPressButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
