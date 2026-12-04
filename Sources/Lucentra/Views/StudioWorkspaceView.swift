import SwiftUI
import UniformTypeIdentifiers
import LucentraCore

public struct StudioWorkspaceView: View {
    @ObservedObject public var vm: StudioViewModel
    @ObservedObject public var updater: AppUpdateManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var toolRailNamespace
    @State private var isDropTargeted = false
    @State private var hoveredTool: StudioToolMode?
    @State private var hoveredQuickAction: String?
    @State private var hoveredToolbarItem: String?

    public init(vm: StudioViewModel, updater: AppUpdateManager) {
        self.vm = vm
        self.updater = updater
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topStudioToolbar

                if vm.hasMediaLoaded {
                    HStack(spacing: 0) {
                        leftToolRail

                        VStack(spacing: 0) {
                            CanvasViewportView(vm: vm)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)

                            if vm.mediaKind == .movie {
                                VideoTimelineView(vm: vm)
                            }
                        }

                        Divider()

                        InspectorPanelView(vm: vm)
                            .frame(width: 340)
                            .clipped()
                    }
                } else {
                    welcomeLobbyView
                }
            }

            // Drag & Drop Highlight Ring
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(Color.orange, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                    .background(Color.orange.opacity(0.08))
                    .overlay(
                        VStack(spacing: 8) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 40))
                                .foregroundStyle(.orange)
                            Text("Drop Photo, Movie, or .lucentra Project to Open")
                                .font(.headline)
                        }
                        .padding(22)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    )
                    .padding(16)
                    .allowsHitTesting(false)
            }

            // Floating Toast Pill
            if let toast = vm.toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.orange.opacity(0.45), lineWidth: 1))
                        .shadow(color: .black.opacity(0.4), radius: 10)
                        .padding(.bottom, vm.mediaKind == .movie ? 160 : 28)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .background(Color(red: 0.08, green: 0.086, blue: 0.105))
        .preferredColorScheme(.dark)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedProviders(providers)
        }
        .sheet(isPresented: $vm.showExportSheet) {
            ExportSheetView(vm: vm)
        }
        .sheet(isPresented: $vm.showUpdateSheet) {
            UpdateCenterView(updater: updater)
        }
        .alert("Lucentra Studio", isPresented: Binding(
            get: { vm.errorMessage != nil },
            set: { if !$0 { vm.errorMessage = nil } }
        )) {
            Button("OK") { vm.errorMessage = nil }
        } message: {
            Text(vm.errorMessage ?? "")
        }
    }

    // MARK: - Top Studio Toolbar

    private var topStudioToolbar: some View {
        HStack(spacing: 8) {
            // Brand Badge
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.orange, Color.pink, Color.cyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 26, height: 26)
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                Text("LUCENTRA")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .tracking(1.4)
            }
            .padding(.trailing, 2)

            toolbarDivider

            toolbarPillButton(
                id: "open",
                title: "Open",
                icon: "folder",
                help: "Open Photo, Movie, or Project (⌘O)"
            ) {
                vm.presentOpenPanel()
            }

            if vm.hasMediaLoaded {
                toolbarIconButton(
                    id: "save",
                    icon: "square.and.arrow.down",
                    help: "Save .lucentra Non-Destructive Project (⌘S)"
                ) {
                    vm.saveProjectPanel()
                }

                toolbarDivider

                // Undo / Redo grouped pair
                HStack(spacing: 2) {
                    toolbarIconButton(
                        id: "undo",
                        icon: "arrow.uturn.backward",
                        isDisabled: !vm.history.canUndo,
                        help: vm.history.undoLabel.map { "Undo \($0) (⌘Z)" } ?? "Undo (⌘Z)"
                    ) {
                        vm.undo()
                    }

                    toolbarIconButton(
                        id: "redo",
                        icon: "arrow.uturn.forward",
                        isDisabled: !vm.history.canRedo,
                        help: vm.history.redoLabel.map { "Redo \($0) (⇧⌘Z)" } ?? "Redo (⇧⌘Z)"
                    ) {
                        vm.redo()
                    }
                }

                toolbarDivider

                // Before/After Compare & Histogram HUD toggles
                if vm.mediaKind == .photo {
                    toolbarPillButton(
                        id: "split",
                        title: "Split",
                        icon: "rectangle.split.2x1",
                        isActive: vm.showBeforeAfterSplit,
                        activeTint: .orange,
                        help: "Before / After Split-Screen Comparison (⌘\\)"
                    ) {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                            vm.showBeforeAfterSplit.toggle()
                        }
                    }

                    toolbarPillButton(
                        id: "compare",
                        title: vm.isHoldingCompareOriginal ? "Original" : "Compare",
                        icon: "eye",
                        isActive: vm.isHoldingCompareOriginal,
                        activeTint: .orange,
                        help: "Toggle Original vs Edited Comparison"
                    ) {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                            vm.isHoldingCompareOriginal.toggle()
                        }
                    }
                }

                toolbarIconButton(
                    id: "histogram",
                    icon: "chart.bar.xaxis",
                    isActive: vm.showHistogramOverlay,
                    activeTint: .cyan,
                    help: "Toggle Live RGB Histogram HUD (⌥⌘H)"
                ) {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                        vm.showHistogramOverlay.toggle()
                    }
                }

                if let meta = vm.metadata {
                    Text("\(meta.fileName) · \(meta.dimensionsText)")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.leading, 4)
                }
            }

            Spacer(minLength: 8)

            // Auto-Update Status Button
            toolbarPillButton(
                id: "update",
                title: updater.status.hasUpdateBadge ? "Update Ready" : "v\(updater.currentVersion.description)",
                icon: updater.status.hasUpdateBadge ? "arrow.down.circle.fill" : "arrow.triangle.2.circlepath",
                isActive: updater.status.hasUpdateBadge,
                activeTint: .orange,
                isMonospaced: !updater.status.hasUpdateBadge,
                help: "Check GitHub Releases for Updates"
            ) {
                vm.showUpdateSheet = true
            }

            if vm.hasMediaLoaded {
                let exportHovered = hoveredToolbarItem == "export"
                Button {
                    vm.showExportSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12, weight: .bold))
                        Text("Export")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(
                        Color.orange.opacity(exportHovered ? 1.0 : 0.9),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.white.opacity(exportHovered ? 0.28 : 0.16), lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(ToolRailPressButtonStyle(reduceMotion: reduceMotion))
                .onHover { hovering in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                        hoveredToolbarItem = hovering ? "export" : (hoveredToolbarItem == "export" ? nil : hoveredToolbarItem)
                    }
                }
                .help("Export Edited Photo or Movie (⇧⌘E)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(red: 0.092, green: 0.098, blue: 0.120))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
        }
    }

    private var toolbarDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.10))
            .frame(width: 1, height: 18)
            .padding(.horizontal, 2)
    }

    private func toolbarPillButton(
        id: String,
        title: String,
        icon: String,
        isActive: Bool = false,
        activeTint: Color = .orange,
        isMonospaced: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = hoveredToolbarItem == id
        return Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(
                        isMonospaced
                            ? .system(size: 11.5, weight: .medium, design: .monospaced)
                            : .system(size: 12, weight: isActive ? .semibold : .medium)
                    )
            }
            .foregroundStyle(
                isActive
                    ? activeTint
                    : (hovered ? Color.primary : Color.primary.opacity(0.84))
            )
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(
                isActive
                    ? activeTint.opacity(hovered ? 0.24 : 0.17)
                    : Color.white.opacity(hovered ? 0.12 : 0.065),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isActive
                            ? activeTint.opacity(0.55)
                            : Color.white.opacity(hovered ? 0.18 : 0.10),
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(ToolRailPressButtonStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                hoveredToolbarItem = hovering ? id : (hoveredToolbarItem == id ? nil : hoveredToolbarItem)
            }
        }
        .help(help)
    }

    private func toolbarIconButton(
        id: String,
        icon: String,
        isActive: Bool = false,
        activeTint: Color = .orange,
        isDisabled: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = hoveredToolbarItem == id && !isDisabled
        return Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(
                    isDisabled
                        ? Color.secondary.opacity(0.32)
                        : (isActive ? activeTint : (hovered ? Color.primary : Color.primary.opacity(0.84)))
                )
                .frame(width: 32, height: 30)
                .background(
                    isActive
                        ? activeTint.opacity(hovered ? 0.24 : 0.17)
                        : Color.white.opacity(isDisabled ? 0.035 : (hovered ? 0.12 : 0.065)),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isActive
                                ? activeTint.opacity(0.55)
                                : Color.white.opacity(isDisabled ? 0.05 : (hovered ? 0.18 : 0.10)),
                            lineWidth: 1
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(ToolRailPressButtonStyle(reduceMotion: reduceMotion))
        .disabled(isDisabled)
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                hoveredToolbarItem = hovering ? id : (hoveredToolbarItem == id ? nil : hoveredToolbarItem)
            }
        }
        .help(help)
    }

    // MARK: - Left Quick Tool Rail

    private var toolRailAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.88)
    }

    private var leftToolRail: some View {
        VStack(spacing: 6) {
            // Mode Tools
            VStack(spacing: 4) {
                ForEach(StudioToolMode.allCases) { tool in
                    let active = vm.activeTool == tool
                    let hovered = hoveredTool == tool && !active

                    Button {
                        selectTool(tool)
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tool.icon)
                                .font(.system(size: 14.5, weight: active ? .semibold : .medium))
                                .symbolRenderingMode(.hierarchical)
                            Text(tool.rawValue)
                                .font(.system(size: 9.5, weight: active ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .frame(width: 48, height: 44)
                        .foregroundStyle(
                            active
                                ? Color.orange
                                : (hovered ? Color.primary.opacity(0.92) : Color.secondary)
                        )
                        .background {
                            if active {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.orange.opacity(0.16))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(Color.orange.opacity(0.38), lineWidth: 1)
                                    )
                                    .matchedGeometryEffect(id: "activeToolPill", in: toolRailNamespace)
                            } else if hovered {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                            }
                        }
                        .overlay(alignment: .leading) {
                            if active {
                                Capsule()
                                    .fill(Color.orange)
                                    .frame(width: 2.5, height: 18)
                                    .offset(x: -5)
                                    .matchedGeometryEffect(id: "activeToolIndicator", in: toolRailNamespace)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(ToolRailPressButtonStyle(reduceMotion: reduceMotion))
                    .onHover { isHovering in
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                            hoveredTool = isHovering ? tool : (hoveredTool == tool ? nil : hoveredTool)
                        }
                    }
                    .help(tool.rawValue)
                    .accessibilityLabel(tool.rawValue)
                    .accessibilityAddTraits(active ? [.isSelected] : [])
                }
            }
            .animation(toolRailAnimation, value: vm.activeTool)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)

            // Quick Actions
            VStack(spacing: 4) {
                quickRailButton(
                    id: "auto",
                    title: "Auto",
                    icon: "wand.and.stars",
                    help: "Smart Auto-Enhance (⇧⌘A)",
                    hoverTint: .orange
                ) {
                    vm.autoEnhance()
                }

                quickRailButton(
                    id: "copy",
                    title: "Copy",
                    icon: "doc.on.doc",
                    help: "Copy Edit Adjustments (⌥⌘C)"
                ) {
                    vm.copyAdjustments()
                }

                quickRailButton(
                    id: "paste",
                    title: "Paste",
                    icon: "doc.on.clipboard",
                    help: "Paste Edit Adjustments (⌥⌘V)",
                    isDisabled: vm.clipboardSettings == nil
                ) {
                    vm.pasteAdjustments()
                }
            }

            Spacer(minLength: 8)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 10)
                .padding(.vertical, 2)

            quickRailButton(
                id: "reset",
                title: "Reset",
                icon: "arrow.counterclockwise",
                help: "Reset All Visual Adjustments",
                hoverTint: .red
            ) {
                vm.resetAllEdits()
            }
        }
        .padding(.vertical, 10)
        .frame(width: 62)
        .background(Color(red: 0.082, green: 0.088, blue: 0.108))
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 1)
        }
    }

    private func selectTool(_ tool: StudioToolMode) {
        let prevWasCrop = vm.activeTool == .crop
        withAnimation(toolRailAnimation) {
            vm.activeTool = tool
            if tool == .crop {
                vm.activeInspectorTab = .transform
            } else if tool == .region || tool == .draw || tool == .text {
                vm.activeInspectorTab = .layers
            }
        }
        if tool == .crop || prevWasCrop {
            vm.triggerRenderForCurrentMedia(immediate: true)
        }
    }

    private func quickRailButton(
        id: String,
        title: String,
        icon: String,
        help: String,
        isDisabled: Bool = false,
        hoverTint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = hoveredQuickAction == id && !isDisabled
        let fg: Color = {
            if isDisabled { return Color.secondary.opacity(0.32) }
            if hovered { return hoverTint?.opacity(0.92) ?? Color.primary.opacity(0.92) }
            return Color.secondary
        }()
        let bg: Color = {
            if !hovered { return Color.clear }
            return (hoverTint ?? Color.white).opacity(hoverTint == nil ? 0.06 : 0.14)
        }()

        return Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                Text(title)
                    .font(.system(size: 9.5, weight: .medium))
                    .lineLimit(1)
            }
            .frame(width: 48, height: 42)
            .foregroundStyle(fg)
            .background(bg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(ToolRailPressButtonStyle(reduceMotion: reduceMotion))
        .disabled(isDisabled)
        .onHover { isHovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                hoveredQuickAction = isHovering ? id : (hoveredQuickAction == id ? nil : hoveredQuickAction)
            }
        }
        .help(help)
        .accessibilityLabel(title)
    }

    // MARK: - Welcome Studio Lobby

    private var welcomeLobbyView: some View {
        VStack(spacing: 26) {
            Spacer()

            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color.orange.opacity(0.32), Color.cyan.opacity(0.14), Color.clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: 96
                            )
                        )
                        .frame(width: 170, height: 170)

                    RoundedRectangle(cornerRadius: 24)
                        .fill(
                            LinearGradient(
                                colors: [Color.orange, Color.pink, Color.cyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 78, height: 78)
                        .shadow(color: Color.orange.opacity(0.45), radius: 18)

                    Image(systemName: "camera.aperture")
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundStyle(.white)
                }

                Text("Lucentra Studio")
                    .font(.system(size: 32, weight: .bold, design: .rounded))

                Text("Native macOS Metal-Accelerated Photo & Cinema Editor")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            // Primary Action Cards
            HStack(spacing: 14) {
                welcomeCard(
                    title: "Open Photo or Movie",
                    subtitle: "RAW, HEIC, PNG, JPEG, TIFF, WebP, MOV, MP4, M4V, .lucentra",
                    icon: "photo.on.rectangle.angled",
                    accent: .orange
                ) {
                    vm.presentOpenPanel()
                }

                welcomeCard(
                    title: "Try Sample Studio Canvas",
                    subtitle: "Launch immediately with a calibrated 16-bit Display P3 test photo",
                    icon: "wand.and.stars.inverse",
                    accent: .cyan
                ) {
                    vm.createAndOpenSamplePhoto()
                }
            }
            .frame(maxWidth: 640)

            // Capabilities Strip
            HStack(spacing: 18) {
                featureBadge("3-Way Color Wheels", icon: "paintpalette")
                featureBadge("Custom .cube 3D LUTs", icon: "cube.transparent")
                featureBadge("AI Subject Bokeh", icon: "person.crop.rectangle")
                featureBadge("Multi-Clip NLE & ProRes", icon: "film.stack")
                featureBadge("GitHub Auto-Update", icon: "arrow.triangle.2.circlepath")
            }
            .foregroundStyle(.secondary)

            Text("Tip: Drag & drop any photo, RAW image, movie clip, or .lucentra project anywhere in this window.")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Spacer()
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func welcomeCard(title: String, subtitle: String, icon: String, accent: Color, action: @escaping () -> Void) -> some View {
        WelcomeActionCard(
            title: title,
            subtitle: subtitle,
            icon: icon,
            accent: accent,
            action: action
        )
    }

    private func featureBadge(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption2.weight(.medium))
    }

    // MARK: - Drag & Drop Handler

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else {
                url = item as? URL
            }
            if let url {
                Task { @MainActor in
                    await vm.openURL(url)
                }
            }
        }
        return true
    }
}

// MARK: - Tactile Tool Rail Button Style

private struct ToolRailPressButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Interactive Welcome Action Card

private struct WelcomeActionCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let accent: Color
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var hoverLocation: CGPoint? = nil
    @State private var shimmerProgress: CGFloat = -1.2

    private let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 11) {
                cardHeader

                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isHovered ? Color.primary : Color.primary.opacity(0.92))

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(isHovered ? Color.primary.opacity(0.72) : Color.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .background(cardBackground)
            .overlay(shimmerOverlay)
            .overlay(cardBorder)
            .clipShape(cardShape)
            .contentShape(cardShape)
            .shadow(
                color: isHovered ? accent.opacity(0.24) : Color.black.opacity(0.22),
                radius: isHovered ? 20 : 8,
                x: 0,
                y: isHovered ? 9 : 4
            )
            .scaleEffect(isHovered && !reduceMotion ? 1.018 : 1.0)
            .offset(y: isHovered && !reduceMotion ? -2.5 : 0)
            .animation(hoverAnimation, value: isHovered)
        }
        .buttonStyle(WelcomeCardButtonStyle(reduceMotion: reduceMotion))
        .onContinuousHover(coordinateSpace: .local) { phase in
            handleHoverPhase(phase)
        }
    }

    private var hoverAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78)
    }

    private var cardHeader: some View {
        let badgeShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let badgeFill: Color = accent.opacity(isHovered ? 0.22 : 0.12)
        let badgeStroke: Color = accent.opacity(isHovered ? 0.55 : 0.24)
        let arrowColor: Color = isHovered ? accent : Color.secondary.opacity(0.55)

        return HStack(alignment: .top) {
            ZStack {
                badgeShape.fill(badgeFill)
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(accent)
                    .scaleEffect(isHovered && !reduceMotion ? 1.09 : 1.0)
                    .shadow(color: isHovered ? accent.opacity(0.55) : Color.clear, radius: 7)
            }
            .frame(width: 40, height: 40)
            .overlay(badgeShape.strokeBorder(badgeStroke, lineWidth: 1))

            Spacer(minLength: 8)

            Image(systemName: "arrow.up.right")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(arrowColor)
                .frame(width: 24, height: 24)
                .background(
                    Circle().fill(isHovered ? accent.opacity(0.14) : Color.white.opacity(0.04))
                )
                .offset(
                    x: isHovered && !reduceMotion ? 2 : 0,
                    y: isHovered && !reduceMotion ? -2 : 0
                )
        }
    }

    private var cardBackground: some View {
        ZStack {
            cardShape.fill(Color.white.opacity(isHovered ? 0.075 : 0.045))

            cardShape.fill(
                LinearGradient(
                    colors: [
                        accent.opacity(isHovered ? 0.12 : 0.03),
                        Color.clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            GeometryReader { geo in
                let center = spotlightUnitPoint(in: geo.size)
                RadialGradient(
                    colors: [
                        accent.opacity(isHovered ? 0.22 : 0.0),
                        accent.opacity(isHovered ? 0.07 : 0.0),
                        Color.clear
                    ],
                    center: center,
                    startRadius: 6,
                    endRadius: max(geo.size.width * 0.72, 160)
                )
                .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var shimmerOverlay: some View {
        if !reduceMotion {
            GeometryReader { geo in
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color.white.opacity(0.09),
                        Color.clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: geo.size.width * 0.55)
                .rotationEffect(.degrees(18))
                .offset(x: shimmerProgress * geo.size.width)
                .allowsHitTesting(false)
            }
            .clipShape(cardShape)
        }
    }

    private var cardBorder: some View {
        let topColor: Color = isHovered ? accent.opacity(0.85) : accent.opacity(0.34)
        let midColor: Color = isHovered ? accent.opacity(0.42) : accent.opacity(0.18)
        let bottomColor: Color = isHovered ? Color.white.opacity(0.22) : Color.white.opacity(0.08)

        return cardShape.strokeBorder(
            LinearGradient(
                colors: [topColor, midColor, bottomColor],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            lineWidth: isHovered ? 1.25 : 1.0
        )
    }

    private func spotlightUnitPoint(in size: CGSize) -> UnitPoint {
        guard let loc = hoverLocation, size.width > 0, size.height > 0 else {
            return .topLeading
        }
        let x = min(max(loc.x / size.width, 0), 1)
        let y = min(max(loc.y / size.height, 0), 1)
        return UnitPoint(x: x, y: y)
    }

    private func handleHoverPhase(_ phase: HoverPhase) {
        switch phase {
        case .active(let location):
            let wasHovered = isHovered
            hoverLocation = location
            if !wasHovered {
                isHovered = true
                if !reduceMotion {
                    shimmerProgress = -0.85
                    withAnimation(.easeOut(duration: 0.62)) {
                        shimmerProgress = 1.65
                    }
                }
            }
        case .ended:
            isHovered = false
            hoverLocation = nil
            shimmerProgress = -1.2
        }
    }
}

private struct WelcomeCardButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .scaleEffect(pressed && !reduceMotion ? 0.975 : 1.0)
            .brightness(pressed ? -0.04 : 0.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.72),
                value: pressed
            )
    }
}
