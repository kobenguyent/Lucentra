import SwiftUI
import LucentraCore

public struct VideoTimelineView: View {
    @ObservedObject public var vm: StudioViewModel

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        VStack(spacing: 8) {
            // Transport & Quick NLE Editing Bar
            HStack(spacing: 12) {
                // Playback Transport Controls
                HStack(spacing: 4) {
                    Button { vm.seek(to: 0) } label: {
                        Image(systemName: "backward.end.fill")
                    }
                    .buttonStyle(.borderless)
                    .help("Jump to Start")

                    Button { vm.stepFrame(forward: false) } label: {
                        Image(systemName: "backward.frame.fill")
                    }
                    .buttonStyle(.borderless)
                    .help("Step Back 1 Frame (←)")

                    Button { vm.togglePlayPause() } label: {
                        Image(systemName: vm.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)
                    .help("Play / Pause (Space)")

                    Button { vm.stepFrame(forward: true) } label: {
                        Image(systemName: "forward.frame.fill")
                    }
                    .buttonStyle(.borderless)
                    .help("Step Forward 1 Frame (→)")

                    Button { vm.shuttleL() } label: {
                        HStack(spacing: 2) {
                            Image(systemName: "forward.fill")
                            if vm.shuttleSpeed > 1.0 {
                                Text("\(Int(vm.shuttleSpeed))×")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                            }
                        }
                    }
                    .buttonStyle(.borderless)
                    .help("Fast Forward Shuttle (L)")
                }

                // Live Timecode & Frame # Readout
                HStack(spacing: 6) {
                    Text("\(StudioViewModel.formatTimecode(vm.currentTime)) / \(StudioViewModel.formatTimecode(vm.totalDuration))")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.primary)
                    Text("F#\(vm.currentFrameNumber)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.cyan)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.cyan.opacity(0.18), in: Capsule())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 6))

                Divider().frame(height: 18)

                // Non-Linear Editing (NLE) Actions
                Button {
                    vm.setMarkInAtPlayhead()
                } label: {
                    Label("In", systemImage: "bracket.square.left")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Trim Selected Clip Start to Playhead (I)")

                Button {
                    vm.splitTimelineAtPlayhead()
                } label: {
                    Label("Split", systemImage: "scissors")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Split Clip at Playhead (S)")

                Button {
                    vm.setMarkOutAtPlayhead()
                } label: {
                    Label("Out", systemImage: "bracket.square.right")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Trim Selected Clip End to Playhead (O)")

                if vm.settings.timeline.segments.count > 1 {
                    Button(role: .destructive) {
                        vm.deleteSelectedSegment()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Remove Selected Clip Segment")
                }

                Spacer()

                Button {
                    vm.addRegionEdit(effect: .gaussianBlur, singleFrameOnly: true)
                } label: {
                    Label("Blur Frame", systemImage: "viewfinder")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .controlSize(.small)
                .help("Add a Blur / Edit Region strictly on this single stopped frame (⇧⌘R)")

                Button {
                    vm.appendMovieClipPanel()
                } label: {
                    Label("Add Clip", systemImage: "plus.rectangle.on.rectangle")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Append Another Movie Clip to Merge")

                Button {
                    vm.extractCurrentVideoFrameToPhoto()
                } label: {
                    Label("Capture Frame", systemImage: "camera.aperture")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Snapshot Graded Frame into Photo Studio")
            }

            // Filmstrip + Audio Waveform + Multi-Segment Scrubber Track
            GeometryReader { geo in
                let totalDur = max(0.05, vm.totalDuration)
                let width = max(1, geo.size.width)
                let playheadX = CGFloat(min(1.0, max(0.0, vm.currentTime / totalDur))) * width

                ZStack(alignment: .leading) {
                    // Filmstrip Backdrop
                    HStack(spacing: 0) {
                        if vm.filmstripThumbnails.isEmpty {
                            LinearGradient(
                                colors: [Color.white.opacity(0.06), Color.white.opacity(0.03)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        } else {
                            ForEach(Array(vm.filmstripThumbnails.enumerated()), id: \.offset) { _, cg in
                                Image(decorative: cg, scale: 1.0)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: width / CGFloat(vm.filmstripThumbnails.count), height: 52)
                                    .clipped()
                                    .opacity(0.55)
                            }
                        }
                    }
                    .frame(width: width, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    // Multi-Segment Track Blocks
                    HStack(spacing: 2) {
                        ForEach(vm.settings.timeline.segments) { seg in
                            let frac = seg.playbackDuration / totalDur
                            let segW = max(24, width * CGFloat(frac) - 2)
                            let isSelected = vm.selectedSegmentID == seg.id

                            ZStack(alignment: .topLeading) {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(isSelected ? Color.orange.opacity(0.24) : Color.cyan.opacity(0.14))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(isSelected ? Color.orange : Color.white.opacity(0.28), lineWidth: isSelected ? 2 : 1)
                                    )

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 4) {
                                        Text(seg.displayName)
                                            .font(.system(size: 10, weight: .semibold))
                                            .lineLimit(1)
                                        if abs(seg.speed - 1.0) > 0.01 {
                                            Text(String(format: "%.2g×", seg.speed))
                                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 4)
                                                .background(Color.orange.opacity(0.85), in: Capsule())
                                        }
                                    }
                                    Spacer()
                                    Text(StudioViewModel.formatTimecode(seg.playbackDuration))
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                            }
                            .frame(width: segW, height: 52)
                            .onTapGesture {
                                vm.selectedSegmentID = seg.id
                            }
                        }
                    }

                    // Audio Waveform Strip along bottom of track
                    if !vm.audioWaveform.isEmpty && !vm.settings.timeline.isMuted {
                        VStack {
                            Spacer()
                            Canvas { ctx, sz in
                                let count = vm.audioWaveform.count
                                guard count > 0 else { return }
                                let barW = sz.width / CGFloat(count)
                                for (i, peak) in vm.audioWaveform.enumerated() {
                                    let h = max(2, CGFloat(peak) * sz.height * 0.9)
                                    let rect = CGRect(
                                        x: CGFloat(i) * barW,
                                        y: sz.height - h,
                                        width: max(1, barW - 1),
                                        height: h
                                    )
                                    ctx.fill(Path(rect), with: .color(Color.cyan.opacity(0.65)))
                                }
                            }
                            .frame(height: 16)
                            .padding(.horizontal, 2)
                            .padding(.bottom, 2)
                        }
                        .allowsHitTesting(false)
                    }

                    // Frame-Specific Region Edit Keyframe Markers on Timeline
                    ForEach(vm.settings.regionEdits) { region in
                        if let anchor = region.scope.anchorTimeSeconds {
                            let mx = CGFloat(min(1.0, max(0.0, anchor / totalDur))) * width
                            let isSelected = vm.selectedRegionID == region.id
                            Button {
                                vm.jumpToRegionFrame(region)
                            } label: {
                                Rectangle()
                                    .fill(isSelected ? Color.white : Color.cyan)
                                    .frame(width: 8, height: 8)
                                    .rotationEffect(.degrees(45))
                                    .overlay(
                                        Rectangle()
                                            .stroke(Color.black.opacity(0.7), lineWidth: 1)
                                            .rotationEffect(.degrees(45))
                                    )
                            }
                            .buttonStyle(.plain)
                            .offset(x: mx - 4, y: -22)
                            .help("Jump to \(region.name) (\(region.scope.shortLabel))")
                        }
                    }

                    // Playhead Indicator Needle
                    VStack(spacing: 0) {
                        Image(systemName: "arrowtriangle.down.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                        Rectangle()
                            .fill(Color.orange)
                            .frame(width: 2, height: 56)
                    }
                    .offset(x: playheadX - 5, y: -4)
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            let frac = max(0, min(1, Double(val.location.x / width)))
                            vm.seek(to: frac * totalDur)
                        }
                )
            }
            .frame(height: 60)

            // Fine Segment Trim & Speed Strip for Active Segment
            if let seg = vm.selectedSegment,
               let idx = vm.settings.timeline.segments.firstIndex(where: { $0.id == seg.id }) {
                let segID = seg.id
                let segMaxDuration = seg.sourceDuration
                HStack(spacing: 14) {
                    Text("Segment: \(seg.displayName)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text("Start \(StudioViewModel.formatTimecode(seg.trimStart))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                        StudioSlider(
                            value: Binding(
                                get: {
                                    vm.settings.timeline.segments.first(where: { $0.id == segID })?.trimStart ?? seg.trimStart
                                },
                                set: { newVal in
                                    guard let i = vm.settings.timeline.segments.firstIndex(where: { $0.id == segID }) else { return }
                                    let maxStart = max(0, vm.settings.timeline.segments[i].trimEnd - 0.1)
                                    vm.settings.timeline.segments[i].trimStart = min(maxStart, max(0, newVal))
                                }
                            ),
                            in: 0...max(0.1, segMaxDuration - 0.1),
                            compact: true,
                            onEditingChanged: { editing in
                                if !editing { vm.commitDirectSettings("Trim Segment Start", coalesce: false) }
                            }
                        )
                        .frame(width: 110)
                    }

                    HStack(spacing: 6) {
                        Text("End \(StudioViewModel.formatTimecode(seg.trimEnd))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                        StudioSlider(
                            value: Binding(
                                get: {
                                    vm.settings.timeline.segments.first(where: { $0.id == segID })?.trimEnd ?? seg.trimEnd
                                },
                                set: { newVal in
                                    guard let i = vm.settings.timeline.segments.firstIndex(where: { $0.id == segID }) else { return }
                                    let minEnd = vm.settings.timeline.segments[i].trimStart + 0.1
                                    vm.settings.timeline.segments[i].trimEnd = max(minEnd, min(segMaxDuration, newVal))
                                }
                            ),
                            in: 0.1...max(0.2, segMaxDuration),
                            compact: true,
                            onEditingChanged: { editing in
                                if !editing { vm.commitDirectSettings("Trim Segment End", coalesce: false) }
                            }
                        )
                        .frame(width: 110)
                    }

                    HStack(spacing: 6) {
                        Text("Speed \(String(format: "%.2g×", seg.speed))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                        StudioSlider(
                            value: Binding(
                                get: {
                                    vm.settings.timeline.segments.first(where: { $0.id == segID })?.speed ?? seg.speed
                                },
                                set: { newVal in
                                    guard let i = vm.settings.timeline.segments.firstIndex(where: { $0.id == segID }) else { return }
                                    vm.settings.timeline.segments[i].speed = newVal
                                }
                            ),
                            in: 0.25...4.0,
                            step: 0.25,
                            defaultValue: 1.0,
                            compact: true,
                            onEditingChanged: { editing in
                                if !editing { vm.commitDirectSettings("Retime Speed", coalesce: false) }
                            }
                        )
                        .frame(width: 90)
                    }

                    Spacer()

                    if vm.settings.timeline.segments.count > 1 {
                        HStack(spacing: 4) {
                            Button { vm.moveSelectedSegment(delta: -1) } label: {
                                Image(systemName: "chevron.left")
                            }
                            .buttonStyle(.bordered).controlSize(.mini)
                            .disabled(idx == 0)

                            Button { vm.moveSelectedSegment(delta: 1) } label: {
                                Image(systemName: "chevron.right")
                            }
                            .buttonStyle(.bordered).controlSize(.mini)
                            .disabled(idx == vm.settings.timeline.segments.count - 1)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(red: 0.10, green: 0.11, blue: 0.135))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
        }
    }
}
