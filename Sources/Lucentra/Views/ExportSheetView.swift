import SwiftUI
import LucentraCore

public struct ExportSheetView: View {
    @ObservedObject public var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var formatNamespace

    @State private var hoveredID: String?

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    private var smoothSpring: Animation? {
        reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.88)
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            headerSection
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 16)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            // Body Content
            VStack(alignment: .leading, spacing: 14) {
                if vm.mediaKind == .photo {
                    photoExportControls
                } else {
                    movieExportControls
                }

                // Progress & Completion Status
                if vm.isExporting {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            HStack(spacing: 7) {
                                ProgressView().controlSize(.mini)
                                Text("Rendering & Encoding…")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            Spacer()
                            Text("\(Int(vm.exportProgress * 100))%")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
                        }
                        ProgressView(value: vm.exportProgress)
                            .tint(.orange)
                    }
                    .padding(12)
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.28), lineWidth: 1)
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else if let exported = vm.lastExportedURL {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Exported Successfully")
                                .font(.system(size: 12, weight: .bold))
                            Text(exported.lastPathComponent)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        sheetSecondaryButton(id: "revealFinder", title: "Reveal in Finder", height: 28) {
                            vm.revealLastExportInFinder()
                        }
                    }
                    .padding(12)
                    .background(Color.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.green.opacity(0.32), lineWidth: 1)
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
            .padding(20)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: vm.isExporting)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: vm.photoExportOptions.format)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: vm.photoExportOptions.resizePreset)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            // Footer Bar
            HStack(spacing: 10) {
                if vm.isExporting {
                    sheetSecondaryButton(id: "cancelExport", title: "Cancel Export", tint: .red, height: 34) {
                        vm.cancelExport()
                    }
                } else {
                    sheetSecondaryButton(id: "closeSheet", title: "Close", height: 34) {
                        dismiss()
                    }
                    .keyboardShortcut(.cancelAction)
                }

                Spacer()

                let exportHovered = hoveredID == "exportPrimary" && !vm.isExporting
                Button {
                    vm.performExport()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12.5, weight: .bold))
                        Text(vm.isExporting ? "Exporting…" : "Export File…")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 34)
                    .background(
                        Color.orange.opacity(vm.isExporting ? 0.45 : (exportHovered ? 1.0 : 0.9)),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.white.opacity(exportHovered ? 0.28 : 0.16), lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(ExportSheetPressButtonStyle(reduceMotion: reduceMotion))
                .disabled(vm.isExporting)
                .keyboardShortcut(.defaultAction)
                .onHover { hovering in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                        hoveredID = hovering ? "exportPrimary" : (hoveredID == "exportPrimary" ? nil : hoveredID)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(Color(red: 0.082, green: 0.088, blue: 0.108))
        }
        .frame(width: 560)
        .background(Color(red: 0.098, green: 0.104, blue: 0.126))
        .preferredColorScheme(.dark)
    }

    // MARK: - Header with Live Preview Thumbnail & Output Badges

    private var headerSection: some View {
        HStack(spacing: 14) {
            // Thumbnail Preview
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.black.opacity(0.45))

                if vm.mediaKind == .photo, let cg = vm.previewCGImage {
                    Image(decorative: cg, scale: 1.0)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: vm.mediaKind == .movie ? "film.stack" : "photo")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.orange.opacity(0.85))
                }
            }
            .frame(width: 58, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(vm.mediaKind == .movie ? "Export Edited Movie" : "Export Edited Photo")
                    .font(.system(size: 16, weight: .bold))

                HStack(spacing: 6) {
                    if let meta = vm.metadata {
                        Text(meta.fileName)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    if vm.mediaKind == .photo {
                        specBadge(".\(vm.photoExportOptions.format.fileExtension.uppercased())", tint: .orange)
                        if let meta = vm.metadata {
                            specBadge(meta.dimensionsText)
                        }
                    } else {
                        specBadge(".\(vm.videoExportOptions.format.fileExtension.uppercased())", tint: .orange)
                    }
                }
            }

            Spacer(minLength: 8)

            let closeHovered = hoveredID == "headerClose"
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(closeHovered ? Color.primary : Color.secondary)
                    .frame(width: 28, height: 28)
                    .background(
                        Color.white.opacity(closeHovered ? 0.14 : 0.06),
                        in: Circle()
                    )
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(ExportSheetPressButtonStyle(reduceMotion: reduceMotion))
            .onHover { hovering in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                    hoveredID = hovering ? "headerClose" : (hoveredID == "headerClose" ? nil : hoveredID)
                }
            }
            .help("Close")
        }
    }

    private func specBadge(_ text: String, tint: Color? = nil) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(tint ?? Color.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                (tint ?? Color.white).opacity(tint == nil ? 0.07 : 0.15),
                in: Capsule()
            )
            .fixedSize()
    }

    // MARK: - Photo Export Controls

    private var photoExportControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Card 1: Format & Quality
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Output Format")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if vm.photoExportOptions.format.supportsAlpha {
                            specBadge("Alpha Channel")
                        }
                    }

                    // 7-Format Smooth Segmented Pill Bar
                    HStack(spacing: 4) {
                        ForEach(PhotoExportFormat.allCases) { fmt in
                            let selected = vm.photoExportOptions.format == fmt
                            let hoverKey = "fmt-\(fmt.id)"
                            let hovered = hoveredID == hoverKey && !selected
                            Button {
                                withAnimation(smoothSpring) {
                                    vm.photoExportOptions.format = fmt
                                }
                            } label: {
                                Text(fmt.rawValue)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(
                                        selected
                                            ? Color.orange
                                            : (hovered ? Color.primary : Color.secondary)
                                    )
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 30)
                                    .background {
                                        if selected {
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(Color.orange.opacity(0.18))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                        .strokeBorder(Color.orange.opacity(0.50), lineWidth: 1)
                                                )
                                                .matchedGeometryEffect(id: "activePhotoFormat", in: formatNamespace)
                                        } else if hovered {
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(Color.white.opacity(0.06))
                                        }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(ExportSheetPressButtonStyle(reduceMotion: reduceMotion))
                            .onHover { hovering in
                                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                                    hoveredID = hovering ? hoverKey : (hoveredID == hoverKey ? nil : hoveredID)
                                }
                            }
                        }
                    }
                    .padding(3)
                    .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    )
                    .animation(smoothSpring, value: vm.photoExportOptions.format)

                    Text(vm.photoExportOptions.format.summary)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                if vm.photoExportOptions.format.supportsLossyQuality {
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(height: 1)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Compression Quality")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(vm.photoExportOptions.quality * 100))%")
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                        Slider(value: $vm.photoExportOptions.quality, in: 0.2...1.0)
                            .tint(.orange)
                        HStack {
                            Text("Smaller file")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                            Spacer()
                            Text("Best quality")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )

            // Card 2: Color, Resolution & Metadata
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Color Profile")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        StudioDropdown(
                            selection: $vm.photoExportOptions.colorSpace,
                            options: ExportColorSpace.allCases.map {
                                StudioDropdownOption(title: $0.rawValue, value: $0)
                            },
                            height: 34,
                            fontSize: 12.5
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Resolution")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        StudioDropdown(
                            selection: $vm.photoExportOptions.resizePreset,
                            options: PhotoResizePreset.allCases.map {
                                StudioDropdownOption(title: $0.rawValue, value: $0)
                            },
                            height: 34,
                            fontSize: 12.5
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if vm.photoExportOptions.resizePreset == .custom {
                    HStack {
                        Text("Max Edge (px)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        TextField("2048", value: $vm.photoExportOptions.customMaxEdge, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(width: 100)
                    }
                    .padding(.top, 2)
                }

                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 1)

                HStack(spacing: 18) {
                    Toggle("Preserve EXIF Metadata", isOn: $vm.photoExportOptions.preserveMetadata)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 12, weight: .medium))

                    Spacer()

                    Toggle("Strip GPS Location", isOn: $vm.photoExportOptions.stripGPS)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 12, weight: .medium))
                        .disabled(!vm.photoExportOptions.preserveMetadata)
                        .opacity(vm.photoExportOptions.preserveMetadata ? 1.0 : 0.45)
                }
                .tint(.orange)
            }
            .padding(14)
            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )
        }
    }

    // MARK: - Movie Export Controls

    private var movieExportControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Container & Codec")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    StudioDropdown(
                        selection: $vm.videoExportOptions.format,
                        options: VideoExportFormat.allCases.map {
                            StudioDropdownOption(
                                title: "\($0.rawValue) (.\($0.fileExtension))",
                                subtitle: $0.summary,
                                value: $0
                            )
                        },
                        height: 34,
                        fontSize: 12.5,
                        minPopoverWidth: 320
                    )

                    Text(vm.videoExportOptions.format.summary)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                if !vm.videoExportOptions.format.isAudioOnly && !vm.videoExportOptions.format.isGIF {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Resolution")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            StudioDropdown(
                                selection: $vm.videoExportOptions.resolution,
                                options: VideoResolutionPreset.allCases.map {
                                    StudioDropdownOption(title: $0.rawValue, value: $0)
                                },
                                height: 34,
                                fontSize: 12.5
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Frame Rate")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            StudioDropdown(
                                selection: $vm.videoExportOptions.frameRate,
                                options: VideoFrameRatePreset.allCases.map {
                                    StudioDropdownOption(title: $0.rawValue, value: $0)
                                },
                                height: 34,
                                fontSize: 12.5
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(height: 1)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Encoding Quality / Bitrate")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(vm.videoExportOptions.quality * 100))%")
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                        Slider(value: $vm.videoExportOptions.quality, in: 0.25...1.0)
                            .tint(.orange)
                    }

                    Toggle("Include Edited Audio Mix", isOn: $vm.videoExportOptions.includeAudio)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 12, weight: .medium))
                        .tint(.orange)
                }

                if vm.videoExportOptions.format.isGIF {
                    HStack(spacing: 16) {
                        Stepper("GIF FPS: \(vm.videoExportOptions.gifFPS)", value: $vm.videoExportOptions.gifFPS, in: 6...24)
                            .font(.system(size: 12))
                        Stepper("Max Width: \(vm.videoExportOptions.gifMaxWidth)px", value: $vm.videoExportOptions.gifMaxWidth, in: 240...1080, step: 80)
                            .font(.system(size: 12))
                    }
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )

            HStack(spacing: 8) {
                Image(systemName: "film.stack")
                    .font(.system(size: 12))
                    .foregroundStyle(.orange.opacity(0.85))
                Text("Timeline: \(vm.settings.timeline.segments.count) clip(s) · Total \(StudioViewModel.formatTimecode(vm.totalDuration))")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
            )
        }
    }

    // MARK: - Reusable Darkroom Controls

    private func sheetSecondaryButton(
        id: String,
        title: String,
        tint: Color? = nil,
        height: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = hoveredID == id
        return Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(
                    tint != nil
                        ? (hovered ? tint! : tint!.opacity(0.9))
                        : (hovered ? Color.primary : Color.primary.opacity(0.84))
                )
                .padding(.horizontal, 14)
                .frame(height: height)
                .background(
                    (tint ?? Color.white).opacity(hovered ? (tint == nil ? 0.12 : 0.20) : (tint == nil ? 0.065 : 0.12)),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(
                            (tint ?? Color.white).opacity(hovered ? 0.26 : 0.12),
                            lineWidth: 1
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(ExportSheetPressButtonStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                hoveredID = hovering ? id : (hoveredID == id ? nil : hoveredID)
            }
        }
    }
}

private struct ExportSheetPressButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
