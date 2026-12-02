import SwiftUI
import LucentraCore

public struct ExportSheetView: View {
    @ObservedObject public var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(vm.mediaKind == .movie ? "Export Edited Movie" : "Export Edited Photo")
                        .font(.title3.weight(.bold))
                    if let meta = vm.metadata {
                        Text("Source: \(meta.fileName) · \(meta.dimensionsText)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider()

            if vm.mediaKind == .photo {
                photoExportControls
            } else {
                movieExportControls
            }

            // Progress & Completion Status
            if vm.isExporting {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Rendering & Encoding…")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Text("\(Int(vm.exportProgress * 100))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.orange)
                    }
                    ProgressView(value: vm.exportProgress)
                        .tint(.orange)
                }
                .padding(10)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            } else if let exported = vm.lastExportedURL {
                HStack {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Exported Successfully")
                            .font(.caption.weight(.bold))
                        Text(exported.lastPathComponent)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Reveal in Finder") {
                        vm.revealLastExportInFinder()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(10)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }

            Divider()

            HStack {
                if vm.isExporting {
                    Button("Cancel Export", role: .destructive) {
                        vm.cancelExport()
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button("Close") { dismiss() }
                        .buttonStyle(.bordered)
                }

                Spacer()

                Button {
                    vm.performExport()
                } label: {
                    Label(vm.isExporting ? "Exporting…" : "Export File…", systemImage: "square.and.arrow.up")
                        .fontWeight(.semibold)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(vm.isExporting)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background(Color(red: 0.11, green: 0.12, blue: 0.145))
    }

    // MARK: - Photo Export Controls

    private var photoExportControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Output Format")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Format", selection: $vm.photoExportOptions.format) {
                    ForEach(PhotoExportFormat.allCases) { fmt in
                        Text("\(fmt.rawValue) (.\(fmt.fileExtension))").tag(fmt)
                    }
                }
                .labelsHidden()
                Text(vm.photoExportOptions.format.summary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if vm.photoExportOptions.format.supportsLossyQuality {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Compression Quality")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(vm.photoExportOptions.quality * 100))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.orange)
                    }
                    Slider(value: $vm.photoExportOptions.quality, in: 0.2...1.0)
                        .tint(.orange)
                }
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Color Profile")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Picker("Color Space", selection: $vm.photoExportOptions.colorSpace) {
                        ForEach(ExportColorSpace.allCases) { cs in
                            Text(cs.rawValue).tag(cs)
                        }
                    }
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Resolution")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Picker("Resize", selection: $vm.photoExportOptions.resizePreset) {
                        ForEach(PhotoResizePreset.allCases) { r in
                            Text(r.rawValue).tag(r)
                        }
                    }
                    .labelsHidden()
                }
            }

            if vm.photoExportOptions.resizePreset == .custom {
                HStack {
                    Text("Max Edge (px)")
                        .font(.caption)
                    Spacer()
                    TextField("2048", value: $vm.photoExportOptions.customMaxEdge, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                }
            }

            HStack(spacing: 20) {
                Toggle("Preserve EXIF Metadata", isOn: $vm.photoExportOptions.preserveMetadata)
                    .font(.caption)
                Toggle("Strip GPS Location", isOn: $vm.photoExportOptions.stripGPS)
                    .font(.caption)
                    .disabled(!vm.photoExportOptions.preserveMetadata)
            }
            .tint(.orange)
        }
    }

    // MARK: - Movie Export Controls

    private var movieExportControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Container & Codec")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Video Format", selection: $vm.videoExportOptions.format) {
                    ForEach(VideoExportFormat.allCases) { fmt in
                        Text("\(fmt.rawValue) (.\(fmt.fileExtension))").tag(fmt)
                    }
                }
                .labelsHidden()
                Text(vm.videoExportOptions.format.summary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if !vm.videoExportOptions.format.isAudioOnly && !vm.videoExportOptions.format.isGIF {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Resolution")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Picker("Resolution", selection: $vm.videoExportOptions.resolution) {
                            ForEach(VideoResolutionPreset.allCases) { r in
                                Text(r.rawValue).tag(r)
                            }
                        }
                        .labelsHidden()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Frame Rate")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Picker("FPS", selection: $vm.videoExportOptions.frameRate) {
                            ForEach(VideoFrameRatePreset.allCases) { f in
                                Text(f.rawValue).tag(f)
                            }
                        }
                        .labelsHidden()
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Encoding Quality / Bitrate")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(vm.videoExportOptions.quality * 100))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.orange)
                    }
                    Slider(value: $vm.videoExportOptions.quality, in: 0.25...1.0)
                        .tint(.orange)
                }

                Toggle("Include Edited Audio Mix", isOn: $vm.videoExportOptions.includeAudio)
                    .font(.caption)
                    .tint(.orange)
            }

            if vm.videoExportOptions.format.isGIF {
                HStack(spacing: 16) {
                    Stepper("GIF FPS: \(vm.videoExportOptions.gifFPS)", value: $vm.videoExportOptions.gifFPS, in: 6...24)
                        .font(.caption)
                    Stepper("Max Width: \(vm.videoExportOptions.gifMaxWidth)px", value: $vm.videoExportOptions.gifMaxWidth, in: 240...1080, step: 80)
                        .font(.caption)
                }
            }

            HStack {
                Image(systemName: "film.stack")
                    .foregroundStyle(.secondary)
                Text("Timeline: \(vm.settings.timeline.segments.count) clip(s) · Total \(StudioViewModel.formatTimecode(vm.totalDuration))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
