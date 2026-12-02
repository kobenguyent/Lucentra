import SwiftUI
import UniformTypeIdentifiers
import LucentraCore

public struct StudioWorkspaceView: View {
    @ObservedObject public var vm: StudioViewModel
    @ObservedObject public var updater: AppUpdateManager
    @State private var isDropTargeted = false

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
                        Divider()

                        VStack(spacing: 0) {
                            CanvasViewportView(vm: vm)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)

                            if vm.mediaKind == .movie {
                                VideoTimelineView(vm: vm)
                            }
                        }

                        Divider()

                        InspectorPanelView(vm: vm)
                            .frame(width: 320)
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
        HStack(spacing: 10) {
            // Brand Badge
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(
                            LinearGradient(
                                colors: [Color.orange, Color.pink, Color.cyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 24, height: 24)
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                }
                Text("LUCENTRA")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .tracking(1.4)
            }

            Divider().frame(height: 18)

            Button {
                vm.presentOpenPanel()
            } label: {
                Label("Open", systemImage: "folder")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if vm.hasMediaLoaded {
                Button {
                    vm.saveProjectPanel()
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Save .lucentra Non-Destructive Project (⌘S)")

                Divider().frame(height: 18)

                // Undo / Redo
                Button { vm.undo() } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!vm.history.canUndo)
                .help(vm.history.undoLabel.map { "Undo \($0) (⌘Z)" } ?? "Undo (⌘Z)")

                Button { vm.redo() } label: {
                    Image(systemName: "arrow.uturn.forward")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!vm.history.canRedo)
                .help(vm.history.redoLabel.map { "Redo \($0) (⇧⌘Z)" } ?? "Redo (⇧⌘Z)")

                Divider().frame(height: 18)

                // Before/After Compare & Histogram HUD toggles
                if vm.mediaKind == .photo {
                    Toggle(isOn: $vm.showBeforeAfterSplit) {
                        Label("Split", systemImage: "rectangle.split.2x1")
                            .font(.caption)
                    }
                    .toggleStyle(.button)
                    .controlSize(.small)
                    .tint(.orange)
                    .help("Before / After Split-Screen Comparison")

                    Button {
                        vm.isHoldingCompareOriginal.toggle()
                    } label: {
                        Label(vm.isHoldingCompareOriginal ? "Original" : "Compare", systemImage: "eye")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(vm.isHoldingCompareOriginal ? .orange : nil)
                }

                Toggle(isOn: $vm.showHistogramOverlay) {
                    Image(systemName: "chart.bar.xaxis")
                }
                .toggleStyle(.button)
                .controlSize(.small)
                .tint(.cyan)
                .help("Toggle Live RGB Histogram HUD")

                if let meta = vm.metadata {
                    Text("\(meta.fileName) · \(meta.dimensionsText)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer()

            // Auto-Update Status Button
            Button {
                vm.showUpdateSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: updater.status.hasUpdateBadge ? "arrow.down.circle.fill" : "arrow.triangle.2.circlepath")
                        .foregroundStyle(updater.status.hasUpdateBadge ? Color.orange : Color.secondary)
                    if updater.status.hasUpdateBadge {
                        Text("Update Ready")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.orange)
                    } else {
                        Text("v\(updater.currentVersion.description)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Check GitHub Releases for Updates")

            if vm.hasMediaLoaded {
                Button {
                    vm.showExportSheet = true
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.bold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.small)
                .help("Export Edited Photo or Movie (⇧⌘E)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color(red: 0.11, green: 0.118, blue: 0.145))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
        }
    }

    // MARK: - Left Quick Tool Rail

    private var leftToolRail: some View {
        VStack(spacing: 8) {
            ForEach(StudioToolMode.allCases) { tool in
                let active = vm.activeTool == tool
                Button {
                    let prevWasCrop = vm.activeTool == .crop
                    vm.activeTool = tool
                    if tool == .crop {
                        vm.activeInspectorTab = .transform
                        vm.triggerRenderForCurrentMedia(immediate: true)
                    } else if prevWasCrop {
                        vm.triggerRenderForCurrentMedia(immediate: true)
                    }
                    if tool == .region || tool == .draw || tool == .text {
                        vm.activeInspectorTab = .layers
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tool.icon)
                            .font(.system(size: 15, weight: .medium))
                        Text(tool.rawValue)
                            .font(.system(size: 9))
                    }
                    .frame(width: 46, height: 46)
                    .background(active ? Color.orange.opacity(0.24) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
                    .foregroundStyle(active ? Color.orange : Color.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider().padding(.horizontal, 8)

            Button {
                vm.autoEnhance()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 14))
                    Text("Auto")
                        .font(.system(size: 9))
                }
                .frame(width: 46, height: 44)
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Smart Auto-Enhance")

            Button {
                vm.copyAdjustments()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 13))
                    Text("Copy")
                        .font(.system(size: 9))
                }
                .frame(width: 46, height: 42)
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Copy Edit Adjustments")

            Button {
                vm.pasteAdjustments()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 13))
                    Text("Paste")
                        .font(.system(size: 9))
                }
                .frame(width: 46, height: 42)
                .foregroundStyle(vm.clipboardSettings == nil ? .quaternary : .secondary)
            }
            .buttonStyle(.plain)
            .disabled(vm.clipboardSettings == nil)
            .help("Paste Edit Adjustments")

            Spacer()

            Button {
                vm.resetAllEdits()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13))
                    Text("Reset")
                        .font(.system(size: 9))
                }
                .frame(width: 46, height: 44)
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Reset All Visual Adjustments")
        }
        .padding(.vertical, 10)
        .frame(width: 58)
        .background(Color(red: 0.095, green: 0.102, blue: 0.125))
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
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(accent)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(accent.opacity(0.35), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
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
