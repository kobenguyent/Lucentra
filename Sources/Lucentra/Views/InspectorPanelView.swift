import SwiftUI
import LucentraCore

public struct InspectorPanelView: View {
    @ObservedObject public var vm: StudioViewModel
    @State private var selectedPresetCategory: PresetCategory = .cinema

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    private var visibleTabs: [InspectorTab] {
        if vm.mediaKind == .movie {
            return InspectorTab.allCases
        } else {
            return InspectorTab.allCases.filter { $0 != .timelineAudio }
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Inspector Tab Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(visibleTabs) { tab in
                        let selected = vm.activeInspectorTab == tab
                        Button {
                            vm.activeInspectorTab = tab
                            if tab == .transform {
                                vm.activeTool = .crop
                                vm.triggerRenderForCurrentMedia(immediate: true)
                            } else if vm.activeTool == .crop {
                                vm.activeTool = .select
                                vm.triggerRenderForCurrentMedia(immediate: true)
                            }
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(tab.rawValue)
                                    .font(.system(size: 9.5, weight: .medium))
                            }
                            .frame(width: 44, height: 40)
                            .background(selected ? Color.orange.opacity(0.22) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(selected ? Color.orange : Color.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .background(Color.black.opacity(0.22))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch vm.activeInspectorTab {
                    case .light:
                        lightSection
                    case .color:
                        colorSection
                    case .looks:
                        looksSection
                    case .optics:
                        opticsSection
                    case .transform:
                        transformSection
                    case .layers:
                        layersSection
                    case .timelineAudio:
                        audioAndMovieSection
                    case .scopes:
                        scopesAndHistorySection
                    }
                }
                .padding(14)
            }
        }
        .background(Color(red: 0.11, green: 0.118, blue: 0.145))
    }

    // MARK: - 1. Light & Tone Curve

    private var lightSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Light & Tone", onReset: {
                vm.updateSettings("Reset Light", coalesce: false) { $0.resetLight() }
            })

            Button {
                vm.autoEnhance()
            } label: {
                HStack {
                    Image(systemName: "wand.and.stars")
                    Text("Smart Auto-Enhance")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)

            studioSlider("Exposure", value: binding(\.exposure), range: -4.0...4.0, defaultVal: 0.0, format: "%+.2f EV", label: "Exposure")
            studioSlider("Contrast", value: binding(\.contrast), range: 0.35...1.85, defaultVal: 1.0, format: "%.2f", label: "Contrast")
            studioSlider("Brightness", value: binding(\.brightness), range: -0.4...0.4, defaultVal: 0.0, format: "%+.2f", label: "Brightness")
            studioSlider("Highlights", value: binding(\.highlights), range: -1.0...1.0, defaultVal: 0.0, format: "%+.2f", label: "Highlights")
            studioSlider("Shadows", value: binding(\.shadows), range: -1.0...1.0, defaultVal: 0.0, format: "%+.2f", label: "Shadows")
            studioSlider("Whites", value: binding(\.whites), range: -1.0...1.0, defaultVal: 0.0, format: "%+.2f", label: "Whites")
            studioSlider("Blacks", value: binding(\.blacks), range: -1.0...1.0, defaultVal: 0.0, format: "%+.2f", label: "Blacks")
            studioSlider("Gamma", value: binding(\.gamma), range: 0.45...2.2, defaultVal: 1.0, format: "%.2f", label: "Gamma")

            Divider().opacity(0.4)

            ToneCurveEditorView(
                curve: Binding(
                    get: { vm.settings.toneCurve },
                    set: {
                        vm.settings.toneCurve = $0
                        vm.triggerRenderForCurrentMedia()
                    }
                ),
                onCommit: { vm.commitDirectSettings("Adjust Tone Curve") }
            )
        }
    }

    // MARK: - 2. Color & 3-Way Wheels

    private var colorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Color & Cinema Grade", onReset: {
                vm.updateSettings("Reset Color", coalesce: false) { $0.resetColor() }
            })

            studioSlider("Temperature", value: binding(\.temperature), range: 2500...11500, defaultVal: 6500, format: "%.0f K", label: "White Balance Temp")
            studioSlider("Tint", value: binding(\.tint), range: -120...120, defaultVal: 0, format: "%+.0f", label: "White Balance Tint")
            studioSlider("Vibrance", value: binding(\.vibrance), range: -1.0...1.0, defaultVal: 0, format: "%+.2f", label: "Vibrance")
            studioSlider("Saturation", value: binding(\.saturation), range: 0.0...2.0, defaultVal: 1.0, format: "%.2f", label: "Saturation")
            studioSlider("Hue Shift", value: binding(\.hueDegrees), range: -180...180, defaultVal: 0, format: "%+.0f°", label: "Hue Shift")

            Divider().opacity(0.4)

            Text("3-Way Cinema Color Wheels")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                ColorWheelControl(
                    title: "Lift",
                    offset: Binding(
                        get: { vm.settings.liftWheel },
                        set: { vm.settings.liftWheel = $0; vm.triggerRenderForCurrentMedia() }
                    ),
                    onCommit: { vm.commitDirectSettings("Lift Color Wheel") }
                )
                ColorWheelControl(
                    title: "Gamma",
                    offset: Binding(
                        get: { vm.settings.gammaWheel },
                        set: { vm.settings.gammaWheel = $0; vm.triggerRenderForCurrentMedia() }
                    ),
                    onCommit: { vm.commitDirectSettings("Gamma Color Wheel") }
                )
                ColorWheelControl(
                    title: "Gain",
                    offset: Binding(
                        get: { vm.settings.gainWheel },
                        set: { vm.settings.gainWheel = $0; vm.triggerRenderForCurrentMedia() }
                    ),
                    onCommit: { vm.commitDirectSettings("Gain Color Wheel") }
                )
            }

            Divider().opacity(0.4)

            Text("Split Toning & Film Stylization")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            studioSlider("Shadow Hue", value: binding(\.splitShadowHue), range: 0...360, defaultVal: 210, format: "%.0f°", label: "Split Shadow Hue")
            studioSlider("Shadow Tint", value: binding(\.splitShadowAmount), range: 0...1, defaultVal: 0, format: "%.0f%%", multiplier: 100, label: "Split Shadow Amount")
            studioSlider("Highlight Hue", value: binding(\.splitHighlightHue), range: 0...360, defaultVal: 40, format: "%.0f°", label: "Split Highlight Hue")
            studioSlider("Highlight Tint", value: binding(\.splitHighlightAmount), range: 0...1, defaultVal: 0, format: "%.0f%%", multiplier: 100, label: "Split Highlight Amount")
            studioSlider("Monochrome", value: binding(\.monochromeAmount), range: 0...1, defaultVal: 0, format: "%.0f%%", multiplier: 100, label: "Monochrome")
            studioSlider("Sepia", value: binding(\.sepiaAmount), range: 0...1, defaultVal: 0, format: "%.0f%%", multiplier: 100, label: "Sepia")
            studioSlider("Matte Fade", value: binding(\.fadeFilm), range: 0...0.28, defaultVal: 0, format: "%.2f", label: "Matte Film Fade")
        }
    }

    // MARK: - 3. Studio Looks & Custom .cube 3D LUTs

    private var looksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("3D LUTs & Cinema Looks", onReset: {
                vm.updateSettings("Clear Look", coalesce: false) { s in
                    s.resetColor()
                    s.resetLight()
                }
            })

            // Custom .cube LUT Loader Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Custom .cube 3D LUT", systemImage: "cube.transparent")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button("Import .cube") {
                        vm.importCubeLUT()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                if let lutName = vm.settings.customLUTName {
                    HStack {
                        Text(lutName)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.orange)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            vm.clearCustomLUT()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    studioSlider("LUT Intensity", value: binding(\.lutIntensity), range: 0...1, defaultVal: 1.0, format: "%.0f%%", multiplier: 100, label: "LUT Intensity")
                } else {
                    Text("Load any DaVinci Resolve, Premiere, or Adobe standard .cube 3D LUT file.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))

            Divider().opacity(0.4)

            // Preset Category Picker
            Picker("Category", selection: $selectedPresetCategory) {
                ForEach(PresetCategory.allCases) { cat in
                    Text(cat.rawValue).tag(cat)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            let filtered = StudioPresetLibrary.all.filter { $0.category == selectedPresetCategory }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(filtered) { preset in
                    let isActive = vm.settings.activePresetID == preset.id
                    Button {
                        vm.applyPreset(preset)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Circle()
                                    .fill(Color(hex: preset.accentHex))
                                    .frame(width: 9, height: 9)
                                Spacer()
                                if isActive {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                }
                            }
                            Text(preset.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(preset.subtitle)
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            isActive ? Color.orange.opacity(0.18) : Color.white.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: 9)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(isActive ? Color.orange : Color.white.opacity(0.08), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 4. Detail, Optics & Finishing

    private var opticsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Detail & Optics", onReset: {
                vm.updateSettings("Reset Optics", coalesce: false) { $0.resetDetail() }
            })

            studioSlider("Sharpen", value: binding(\.sharpen), range: 0...2.0, defaultVal: 0, format: "%.2f", label: "Sharpen")
            studioSlider("Clarity", value: binding(\.clarity), range: -1.0...1.0, defaultVal: 0, format: "%+.2f", label: "Clarity")
            studioSlider("Dehaze", value: binding(\.dehaze), range: -1.0...1.0, defaultVal: 0, format: "%+.2f", label: "Dehaze")
            studioSlider("Noise Reduction", value: binding(\.noiseReduction), range: 0...1.0, defaultVal: 0, format: "%.0f%%", multiplier: 100, label: "Noise Reduction")

            Divider().opacity(0.4)

            studioSlider("Vignette", value: binding(\.vignetteIntensity), range: -1.0...1.5, defaultVal: 0, format: "%+.2f", label: "Vignette Intensity")
            studioSlider("Vignette Radius", value: binding(\.vignetteRadius), range: 0.4...2.8, defaultVal: 1.4, format: "%.2f", label: "Vignette Radius")
            studioSlider("Analog Film Grain", value: binding(\.filmGrain), range: 0...1.0, defaultVal: 0, format: "%.0f%%", multiplier: 100, label: "Film Grain")
            studioSlider("Halation / Bloom", value: binding(\.bloomIntensity), range: 0...1.0, defaultVal: 0, format: "%.0f%%", multiplier: 100, label: "Bloom")
            studioSlider("Gaussian Blur", value: binding(\.gaussianBlur), range: 0...25.0, defaultVal: 0, format: "%.1f px", label: "Gaussian Blur")
        }
    }

    // MARK: - 5. Crop, Geometry & Perspective

    private var transformSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Crop & Geometry", onReset: {
                vm.updateSettings("Reset Geometry", coalesce: false) { $0.resetGeometry() }
            })

            Toggle(isOn: Binding(
                get: { vm.activeTool == .crop },
                set: { on in
                    vm.activeTool = on ? .crop : .select
                    vm.triggerRenderForCurrentMedia(immediate: true)
                }
            )) {
                Label("Interactive Crop Mode", systemImage: "crop")
                    .font(.caption.weight(.semibold))
            }
            .toggleStyle(.switch)
            .tint(.orange)

            // Aspect Ratio Presets Grid
            Text("Aspect Ratio")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                ForEach(CropAspectPreset.allCases) { preset in
                    let active = vm.settings.cropAspectPreset == preset
                    Button(preset.rawValue) {
                        vm.applyCropAspectPreset(preset)
                    }
                    .buttonStyle(.bordered)
                    .tint(active ? .orange : .secondary)
                    .controlSize(.small)
                }
            }

            Picker("Composition Guide", selection: $vm.cropGridGuide) {
                ForEach(CropGridGuide.allCases) { guide in
                    Text(guide.rawValue).tag(guide)
                }
            }
            .font(.caption)

            Divider().opacity(0.4)

            // Rotate & Flip Quick Actions
            HStack(spacing: 8) {
                Button { vm.rotate90(clockwise: false) } label: {
                    Image(systemName: "rotate.left").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .help("Rotate 90° CCW")

                Button { vm.rotate90(clockwise: true) } label: {
                    Image(systemName: "rotate.right").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .help("Rotate 90° CW")

                Button {
                    vm.updateSettings("Flip Horizontal", coalesce: false) { $0.flipHorizontal.toggle() }
                } label: {
                    Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(vm.settings.flipHorizontal ? .orange : nil)
                .help("Flip Horizontal")

                Button {
                    vm.updateSettings("Flip Vertical", coalesce: false) { $0.flipVertical.toggle() }
                } label: {
                    Image(systemName: "arrow.up.and.down.righttriangle.up.righttriangle.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(vm.settings.flipVertical ? .orange : nil)
                .help("Flip Vertical")
            }

            studioSlider("Straighten", value: binding(\.straightenDegrees), range: -45...45, defaultVal: 0, format: "%+.1f°", label: "Straighten")
            studioSlider("Perspective H", value: binding(\.perspectiveHorizontal), range: -0.35...0.35, defaultVal: 0, format: "%+.2f", label: "Horizontal Keystone")
            studioSlider("Perspective V", value: binding(\.perspectiveVertical), range: -0.35...0.35, defaultVal: 0, format: "%+.2f", label: "Vertical Keystone")
        }
    }

    // MARK: - 6. Frame-Specific Regions, AI Subject Isolation, Text & Drawing Layers

    private var layersSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Frame-Specific Region Blur & Regional Edits
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(vm.mediaKind == .movie ? "Frame Region Edits" : "Region Edits", systemImage: "viewfinder")
                        .font(.caption.weight(.bold))
                    Spacer()
                    if vm.mediaKind == .movie {
                        Text("F#\(vm.currentFrameNumber)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.cyan)
                    }
                    Toggle("Edit", isOn: Binding(
                        get: { vm.activeTool == .region },
                        set: { vm.activeTool = $0 ? .region : .select }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(.cyan)
                }

                // Quick-Add Regional Edit Buttons (defaults to THIS FRAME ONLY on movies!)
                HStack(spacing: 6) {
                    Button {
                        vm.addRegionEdit(effect: .gaussianBlur, singleFrameOnly: true)
                    } label: {
                        Label("Blur", systemImage: "aqi.medium")
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                    .controlSize(.mini)

                    Button {
                        vm.addRegionEdit(effect: .pixelateMosaic, singleFrameOnly: true)
                    } label: {
                        Label("Mosaic", systemImage: "checkerboard.rectangle")
                            .font(.caption2)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button {
                        vm.addRegionEdit(effect: .colorAdjust, singleFrameOnly: true)
                    } label: {
                        Label("Color", systemImage: "slider.horizontal.3")
                            .font(.caption2)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button {
                        vm.addRegionEdit(effect: .solidRedact, singleFrameOnly: true)
                    } label: {
                        Label("Redact", systemImage: "rectangle.fill")
                            .font(.caption2)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                if vm.settings.regionEdits.isEmpty {
                    Text(vm.mediaKind == .movie
                         ? "Pause on any video frame and click Blur/Mosaic/Color or drag on canvas — edits apply ONLY to that single frame."
                         : "Draw a region mask on canvas to blur, pixelate, redact, or adjust lighting locally.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(vm.settings.regionEdits) { region in
                        regionEditCard(region)
                    }
                }
            }
            .padding(10)
            .background(Color.cyan.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.cyan.opacity(0.22), lineWidth: 1))

            // AI Subject Masking (Apple Vision)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("AI Subject Isolation", systemImage: "person.crop.rectangle.badge.plus")
                        .font(.caption.weight(.bold))
                    Spacer()
                    if vm.isGeneratingMask {
                        ProgressView().controlSize(.mini)
                    }
                }

                Picker("Effect", selection: Binding(
                    get: { vm.settings.subjectIsolation.mode },
                    set: { vm.applySubjectEffect($0) }
                )) {
                    ForEach(SubjectEffectMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .labelsHidden()

                if vm.settings.subjectIsolation.mode == .portraitBokeh {
                    studioSlider(
                        "Bokeh Blur",
                        value: Binding(
                            get: { vm.settings.subjectIsolation.blurRadius },
                            set: { vm.settings.subjectIsolation.blurRadius = $0; vm.triggerRenderForCurrentMedia() }
                        ),
                        range: 2...50,
                        defaultVal: 18,
                        format: "%.0f px",
                        label: "Portrait Bokeh Radius"
                    )
                }

                if vm.settings.subjectIsolation.mode == .solidBackdrop {
                    ColorPicker(
                        "Studio Backdrop Color",
                        selection: Binding(
                            get: { Color(rgba: vm.settings.subjectIsolation.backdropColor) },
                            set: {
                                vm.settings.subjectIsolation.backdropColor = $0.toRGBA()
                                vm.commitDirectSettings("Backdrop Color")
                            }
                        )
                    )
                    .font(.caption)
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))

            // Text / Titles / Watermarks
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Titles & Watermarks", systemImage: "textformat")
                        .font(.caption.weight(.bold))
                    Spacer()
                    Button {
                        vm.addTextOverlay()
                    } label: {
                        Label("Add Text", systemImage: "plus")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.mini)
                }

                if vm.settings.textOverlays.isEmpty {
                    Text("Add cinema titles, lower-thirds, or watermarks. Drag them directly on canvas.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(vm.settings.textOverlays) { item in
                        textOverlayEditorCard(item)
                    }
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))

            // Drawing & Mosaic Censor Brush
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Brush & Censor Tool", systemImage: "pencil.tip")
                        .font(.caption.weight(.bold))
                    Spacer()
                    Toggle("Draw", isOn: Binding(
                        get: { vm.activeTool == .draw },
                        set: { vm.activeTool = $0 ? .draw : .select }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(.orange)
                }

                Picker("Brush Style", selection: $vm.brushStyle) {
                    ForEach(BrushStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .labelsHidden()

                if vm.mediaKind == .movie {
                    Toggle("This Frame Only (Frame #\(vm.currentFrameNumber))", isOn: $vm.brushOnlyCurrentFrame)
                        .font(.caption2)
                        .tint(.cyan)
                }

                if vm.brushStyle != .mosaicCensor && vm.brushStyle != .blurBrush {
                    ColorPicker(
                        "Ink Color",
                        selection: Binding(
                            get: { Color(rgba: vm.brushColor) },
                            set: { vm.brushColor = $0.toRGBA() }
                        )
                    )
                    .font(.caption)
                }

                HStack {
                    Text("Size")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(value: $vm.brushWidthRatio, in: 0.004...0.05)
                        .controlSize(.mini)
                }

                if !vm.settings.drawingStrokes.isEmpty {
                    HStack {
                        Text("\(vm.settings.drawingStrokes.count) stroke(s)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Clear Strokes", role: .destructive) {
                            vm.clearAllStrokes()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func regionBinding<T>(
        id: UUID,
        fallback: T,
        _ keyPath: WritableKeyPath<RegionEditLayer, T>,
        commitLabel: String? = nil,
        coalesce: Bool = true
    ) -> Binding<T> {
        Binding(
            get: {
                vm.settings.regionEdits.first(where: { $0.id == id })?[keyPath: keyPath] ?? fallback
            },
            set: { newValue in
                guard let i = vm.settings.regionEdits.firstIndex(where: { $0.id == id }) else { return }
                vm.settings.regionEdits[i][keyPath: keyPath] = newValue
                if let label = commitLabel {
                    vm.commitDirectSettings(label, coalesce: coalesce)
                } else {
                    vm.triggerRenderForCurrentMedia()
                }
            }
        )
    }

    private func textOverlayBinding<T>(
        id: UUID,
        fallback: T,
        _ keyPath: WritableKeyPath<TextOverlayItem, T>,
        commitLabel: String? = nil,
        coalesce: Bool = true
    ) -> Binding<T> {
        Binding(
            get: {
                vm.settings.textOverlays.first(where: { $0.id == id })?[keyPath: keyPath] ?? fallback
            },
            set: { newValue in
                guard let i = vm.settings.textOverlays.firstIndex(where: { $0.id == id }) else { return }
                vm.settings.textOverlays[i][keyPath: keyPath] = newValue
                if let label = commitLabel {
                    vm.commitDirectSettings(label, coalesce: coalesce)
                } else {
                    vm.triggerRenderForCurrentMedia()
                }
            }
        )
    }

    @ViewBuilder
    private func regionEditCard(_ item: RegionEditLayer) -> some View {
        if let current = vm.settings.regionEdits.first(where: { $0.id == item.id }) {
            let regionID = current.id
            let isSelected = vm.selectedRegionID == regionID
            let isActiveNow = current.isVisible(at: vm.mediaKind == .movie ? vm.currentTime : nil)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Button {
                        vm.jumpToRegionFrame(current)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: current.effect.icon)
                                .font(.caption2)
                                .foregroundStyle(isActiveNow ? .cyan : .secondary)
                            Text(current.name)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        vm.jumpToRegionFrame(current)
                    } label: {
                        Text(current.scope.shortLabel)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(isActiveNow ? Color.cyan.opacity(0.28) : Color.white.opacity(0.08), in: Capsule())
                            .foregroundStyle(isActiveNow ? .cyan : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Jump playhead to this frame")

                    Button {
                        guard let i = vm.settings.regionEdits.firstIndex(where: { $0.id == regionID }) else { return }
                        vm.settings.regionEdits[i].isEnabled.toggle()
                        vm.commitDirectSettings("Toggle Region Edit", coalesce: false)
                    } label: {
                        Image(systemName: current.isEnabled ? "eye" : "eye.slash")
                            .font(.caption2)
                            .foregroundStyle(current.isEnabled ? .primary : .tertiary)
                    }
                    .buttonStyle(.plain)

                    Button(role: .destructive) {
                        vm.removeRegionEdit(id: regionID)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption2)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }

                // Effect & Shape pickers
                HStack(spacing: 6) {
                    Picker("Effect", selection: regionBinding(
                        id: regionID,
                        fallback: current.effect,
                        \.effect,
                        commitLabel: "Change Region Effect",
                        coalesce: false
                    )) {
                        ForEach(RegionEditEffect.allCases) { eff in
                            Text(eff.rawValue).tag(eff)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.mini)

                    Picker("Shape", selection: regionBinding(
                        id: regionID,
                        fallback: current.shape,
                        \.shape,
                        commitLabel: "Change Region Shape",
                        coalesce: false
                    )) {
                        ForEach(RegionShape.allCases) { sh in
                            Text(sh.rawValue).tag(sh)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.mini)
                }

                // Video Frame Scope controls (Single Frame Only vs Time Range vs All Frames)
                if vm.mediaKind == .movie {
                    Picker("Apply To", selection: Binding(
                        get: {
                            let scope = vm.settings.regionEdits.first(where: { $0.id == regionID })?.scope ?? current.scope
                            switch scope {
                            case .singleFrame: return 0
                            case .timeRange: return 1
                            case .allFrames: return 2
                            }
                        },
                        set: { newMode in
                            guard let i = vm.settings.regionEdits.firstIndex(where: { $0.id == regionID }) else { return }
                            let snapped = vm.snappedCurrentFrameTime
                            let effectName = vm.settings.regionEdits[i].effect.rawValue
                            switch newMode {
                            case 0:
                                vm.settings.regionEdits[i].scope = .singleFrame(timeSeconds: snapped, frameRate: vm.videoFrameRate)
                                vm.settings.regionEdits[i].name = "\(effectName) · Frame #\(vm.currentFrameNumber)"
                            case 1:
                                let end = min(max(vm.totalDuration, snapped + 0.5), snapped + 1.0)
                                vm.settings.regionEdits[i].scope = .timeRange(startSeconds: snapped, endSeconds: end)
                            default:
                                vm.settings.regionEdits[i].scope = .allFrames
                            }
                            vm.commitDirectSettings("Change Region Frame Scope", coalesce: false)
                        }
                    )) {
                        Text("This Frame Only").tag(0)
                        Text("Range").tag(1)
                        Text("All Frames").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.mini)

                    if case .singleFrame = current.scope {
                        HStack(spacing: 6) {
                            Button("Lock to F#\(vm.currentFrameNumber)") {
                                guard let i = vm.settings.regionEdits.firstIndex(where: { $0.id == regionID }) else { return }
                                let snapped = vm.snappedCurrentFrameTime
                                let effectName = vm.settings.regionEdits[i].effect.rawValue
                                vm.settings.regionEdits[i].scope = .singleFrame(timeSeconds: snapped, frameRate: vm.videoFrameRate)
                                vm.settings.regionEdits[i].name = "\(effectName) · Frame #\(vm.currentFrameNumber)"
                                vm.commitDirectSettings("Move Region to Frame #\(vm.currentFrameNumber)", coalesce: false)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)

                            Button("Copy to F#\(vm.currentFrameNumber)") {
                                vm.duplicateRegionToCurrentFrame(id: regionID)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    } else if case .timeRange(let startSec, let endSec) = current.scope {
                        HStack(spacing: 6) {
                            Button("In: \(StudioViewModel.formatTimecode(startSec))") {
                                guard let i = vm.settings.regionEdits.firstIndex(where: { $0.id == regionID }) else { return }
                                vm.settings.regionEdits[i].scope = .timeRange(
                                    startSeconds: vm.snappedCurrentFrameTime,
                                    endSeconds: max(vm.snappedCurrentFrameTime + 0.05, endSec)
                                )
                                vm.commitDirectSettings("Set Region Range Start", coalesce: false)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)

                            Button("Out: \(StudioViewModel.formatTimecode(endSec))") {
                                guard let i = vm.settings.regionEdits.firstIndex(where: { $0.id == regionID }) else { return }
                                vm.settings.regionEdits[i].scope = .timeRange(
                                    startSeconds: min(startSec, vm.snappedCurrentFrameTime),
                                    endSeconds: vm.snappedCurrentFrameTime
                                )
                                vm.commitDirectSettings("Set Region Range End", coalesce: false)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                }

                // Effect-Specific Sliders
                switch current.effect {
                case .gaussianBlur:
                    studioSlider(
                        "Blur Radius",
                        value: regionBinding(id: regionID, fallback: current.blurRadius, \.blurRadius),
                        range: 2...70,
                        defaultVal: 26,
                        format: "%.0f px",
                        label: "Region Blur Radius"
                    )

                case .pixelateMosaic:
                    studioSlider(
                        "Mosaic Size",
                        value: regionBinding(id: regionID, fallback: current.mosaicScale, \.mosaicScale),
                        range: 6...64,
                        defaultVal: 18,
                        format: "%.0f px",
                        label: "Region Mosaic Size"
                    )

                case .colorAdjust:
                    studioSlider(
                        "Exposure",
                        value: regionBinding(id: regionID, fallback: current.exposure, \.exposure),
                        range: -3.0...3.0,
                        defaultVal: 0,
                        format: "%+.2f EV",
                        label: "Region Exposure"
                    )
                    studioSlider(
                        "Contrast",
                        value: regionBinding(id: regionID, fallback: current.contrast, \.contrast),
                        range: 0.3...2.0,
                        defaultVal: 1.0,
                        format: "%.2f",
                        label: "Region Contrast"
                    )
                    studioSlider(
                        "Saturation",
                        value: regionBinding(id: regionID, fallback: current.saturation, \.saturation),
                        range: 0.0...2.0,
                        defaultVal: 1.0,
                        format: "%.2f",
                        label: "Region Saturation"
                    )
                    studioSlider(
                        "Temp",
                        value: regionBinding(id: regionID, fallback: current.temperature, \.temperature),
                        range: 2500...11000,
                        defaultVal: 6500,
                        format: "%.0f K",
                        label: "Region Temperature"
                    )

                case .solidRedact:
                    ColorPicker(
                        "Redact Color",
                        selection: Binding(
                            get: {
                                let c = vm.settings.regionEdits.first(where: { $0.id == regionID })?.redactColor ?? current.redactColor
                                return Color(rgba: c)
                            },
                            set: { newColor in
                                guard let i = vm.settings.regionEdits.firstIndex(where: { $0.id == regionID }) else { return }
                                vm.settings.regionEdits[i].redactColor = newColor.toRGBA()
                                vm.commitDirectSettings("Region Redact Color")
                            }
                        )
                    )
                    .font(.caption2)

                case .invert:
                    EmptyView()
                }

                // Feather & Opacity
                studioSlider(
                    "Edge Feather",
                    value: regionBinding(id: regionID, fallback: current.feather, \.feather),
                    range: 0...0.35,
                    defaultVal: 0.05,
                    format: "%.0f%%",
                    multiplier: 100,
                    label: "Region Edge Feather"
                )
                studioSlider(
                    "Opacity",
                    value: regionBinding(id: regionID, fallback: current.opacity, \.opacity),
                    range: 0...1.0,
                    defaultVal: 1.0,
                    format: "%.0f%%",
                    multiplier: 100,
                    label: "Region Opacity"
                )
            }
            .padding(8)
            .background(isSelected ? Color.cyan.opacity(0.14) : Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isSelected ? Color.cyan.opacity(0.55) : Color.clear, lineWidth: 1))
        }
    }

    @ViewBuilder
    private func textOverlayEditorCard(_ item: TextOverlayItem) -> some View {
        if let current = vm.settings.textOverlays.first(where: { $0.id == item.id }) {
            let overlayID = current.id
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TextField("Text", text: textOverlayBinding(id: overlayID, fallback: current.text, \.text))
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)

                    Button(role: .destructive) {
                        vm.removeTextOverlay(id: overlayID)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Picker("Font", selection: textOverlayBinding(id: overlayID, fallback: current.fontName, \.fontName, commitLabel: "Change Text Font")) {
                        ForEach(["Helvetica Neue", "Avenir Next", "Georgia", "Futura", "Menlo", "Didot"], id: \.self) { font in
                            Text(font).tag(font)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.mini)

                    ColorPicker("", selection: Binding(
                        get: {
                            let c = vm.settings.textOverlays.first(where: { $0.id == overlayID })?.textColor ?? current.textColor
                            return Color(rgba: c)
                        },
                        set: { newColor in
                            guard let i = vm.settings.textOverlays.firstIndex(where: { $0.id == overlayID }) else { return }
                            vm.settings.textOverlays[i].textColor = newColor.toRGBA()
                            vm.commitDirectSettings("Text Color")
                        }
                    ))
                    .labelsHidden()
                }

                HStack {
                    Text("Size \(Int(current.fontSize))")
                        .font(.caption2).foregroundStyle(.secondary)
                    Slider(
                        value: textOverlayBinding(id: overlayID, fallback: current.fontSize, \.fontSize),
                        in: 18...160
                    ) { editing in
                        if !editing { vm.commitDirectSettings("Resize Text") }
                    }
                    .controlSize(.mini)
                }

                HStack(spacing: 10) {
                    Toggle("Pill", isOn: textOverlayBinding(id: overlayID, fallback: current.hasBackground, \.hasBackground, commitLabel: "Toggle Text Pill"))
                        .font(.caption2)

                    Toggle("Shadow", isOn: textOverlayBinding(id: overlayID, fallback: current.hasShadow, \.hasShadow, commitLabel: "Toggle Text Shadow"))
                        .font(.caption2)

                    Toggle("Bold", isOn: textOverlayBinding(id: overlayID, fallback: current.isBold, \.isBold, commitLabel: "Toggle Text Bold"))
                        .font(.caption2)
                }
            }
            .padding(8)
            .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    // MARK: - 7. Movie Audio, Transitions & Background Music

    private var audioAndMovieSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Audio & Transitions", onReset: {
                vm.updateSettings("Reset Audio", coalesce: false) { s in
                    s.timeline.volume = 1.0
                    s.timeline.isMuted = false
                    s.timeline.fadeInDuration = 0
                    s.timeline.fadeOutDuration = 0
                    s.timeline.backgroundAudioPath = nil
                }
            })

            Toggle("Mute Original Track", isOn: Binding(
                get: { vm.settings.timeline.isMuted },
                set: { vm.settings.timeline.isMuted = $0; vm.commitDirectSettings("Toggle Mute", coalesce: false) }
            ))
            .font(.caption)
            .tint(.orange)

            studioSlider(
                "Master Volume",
                value: Binding(
                    get: { vm.settings.timeline.volume },
                    set: { vm.settings.timeline.volume = $0; vm.triggerRenderForCurrentMedia() }
                ),
                range: 0...2.0,
                defaultVal: 1.0,
                format: "%.0f%%",
                multiplier: 100,
                label: "Master Volume"
            )

            studioSlider(
                "Fade In",
                value: Binding(
                    get: { vm.settings.timeline.fadeInDuration },
                    set: { vm.settings.timeline.fadeInDuration = $0; vm.triggerRenderForCurrentMedia() }
                ),
                range: 0...5.0,
                defaultVal: 0.0,
                format: "%.1fs",
                label: "Fade In"
            )

            studioSlider(
                "Fade Out",
                value: Binding(
                    get: { vm.settings.timeline.fadeOutDuration },
                    set: { vm.settings.timeline.fadeOutDuration = $0; vm.triggerRenderForCurrentMedia() }
                ),
                range: 0...5.0,
                defaultVal: 0.0,
                format: "%.1fs",
                label: "Fade Out"
            )

            Divider().opacity(0.4)

            VStack(alignment: .leading, spacing: 8) {
                Text("Clip Boundary Transition")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Transition", selection: Binding(
                    get: { vm.settings.timeline.transitionStyle },
                    set: { vm.settings.timeline.transitionStyle = $0; vm.commitDirectSettings("Clip Transition", coalesce: false) }
                )) {
                    ForEach(ClipTransitionStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if vm.settings.timeline.transitionStyle == .fadeToBlack {
                    studioSlider(
                        "Transition Duration",
                        value: Binding(
                            get: { vm.settings.timeline.transitionDuration },
                            set: { vm.settings.timeline.transitionDuration = $0; vm.triggerRenderForCurrentMedia() }
                        ),
                        range: 0.2...2.0,
                        defaultVal: 0.5,
                        format: "%.1fs",
                        label: "Transition Duration"
                    )
                }
            }

            Divider().opacity(0.4)

            // Background Audio / Music Track
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Background Music", systemImage: "music.note")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button("Import Audio") {
                        vm.importBackgroundAudioPanel()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                if let bgPath = vm.settings.timeline.backgroundAudioPath {
                    HStack {
                        Text(URL(fileURLWithPath: bgPath).lastPathComponent)
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            vm.updateSettings("Remove Background Audio", coalesce: false) {
                                $0.timeline.backgroundAudioPath = nil
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                    }

                    studioSlider(
                        "Music Mix Level",
                        value: Binding(
                            get: { vm.settings.timeline.backgroundAudioVolume },
                            set: { vm.settings.timeline.backgroundAudioVolume = $0; vm.triggerRenderForCurrentMedia() }
                        ),
                        range: 0...1.5,
                        defaultVal: 0.45,
                        format: "%.0f%%",
                        multiplier: 100,
                        label: "Background Audio Volume"
                    )
                } else {
                    Text("Layer MP3, M4A, WAV, AAC, or AIFF music cleanly over your movie timeline.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: - 8. Scopes, EXIF / Codec Inspector & Edit History

    private var scopesAndHistorySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Live RGB Histogram")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            HistogramView(data: vm.histogram, height: 96)

            Divider().opacity(0.4)

            if let meta = vm.metadata {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Media Technical Info")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)

                    infoRow("File", meta.fileName)
                    infoRow("Format", meta.isRAW ? "\(meta.fileExtension) (RAW)" : meta.fileExtension)
                    infoRow("Dimensions", meta.dimensionsText)
                    infoRow("Size", meta.formattedFileSize)
                    if let profile = meta.colorProfile { infoRow("Color Profile", profile) }
                    if let dur = meta.durationSeconds { infoRow("Duration", StudioViewModel.formatTimecode(dur)) }
                    if let fps = meta.frameRate { infoRow("Frame Rate", String(format: "%.2f fps", fps)) }
                    if let codec = meta.videoCodec { infoRow("Codec", codec) }
                    if let audio = meta.audioSummary { infoRow("Audio", audio) }
                    if let cam = meta.cameraModel { infoRow("Camera", cam) }
                    if let lens = meta.lensModel { infoRow("Lens", lens) }
                    if let iso = meta.iso { infoRow("ISO", iso) }
                    if let ap = meta.aperture { infoRow("Aperture", ap) }
                    if let sh = meta.shutterSpeed { infoRow("Shutter", sh) }
                }
                .padding(10)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            }

            Divider().opacity(0.4)

            // Interactive History Stack
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Edit History (\(vm.history.entries.count))")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset All") {
                        vm.resetAllEdits()
                    }
                    .buttonStyle(.plain)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                }

                ForEach(Array(vm.history.entries.enumerated().reversed()), id: \.element.id) { idx, entry in
                    let isCurrent = idx == vm.history.currentIndex
                    Button {
                        vm.jumpToHistory(index: idx)
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(isCurrent ? Color.orange : Color.white.opacity(0.25))
                                .frame(width: 6, height: 6)
                            Text(entry.label)
                                .font(.caption2.weight(isCurrent ? .semibold : .regular))
                                .foregroundStyle(isCurrent ? .primary : .secondary)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(isCurrent ? Color.orange.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Reusable Studio Components

    private func sectionHeader(_ title: String, onReset: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
                .font(.subheadline.weight(.bold))
            Spacer()
            Button("Reset") { onReset() }
                .buttonStyle(.plain)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func binding(_ keyPath: WritableKeyPath<EditSettings, Double>) -> Binding<Double> {
        Binding(
            get: { vm.settings[keyPath: keyPath] },
            set: { newValue in
                vm.settings[keyPath: keyPath] = newValue
                vm.triggerRenderForCurrentMedia()
            }
        )
    }

    private func studioSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        defaultVal: Double,
        format: String,
        multiplier: Double = 1.0,
        label: String
    ) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .onTapGesture(count: 2) {
                        value.wrappedValue = defaultVal
                        vm.commitDirectSettings("Reset \(label)", coalesce: false)
                    }
                Spacer()
                Text(String(format: format, value.wrappedValue * multiplier))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(abs(value.wrappedValue - defaultVal) > 0.005 ? Color.orange : Color.secondary)
            }
            Slider(value: value, in: range) { editing in
                if !editing {
                    vm.commitDirectSettings("Adjust \(label)")
                }
            }
            .controlSize(.small)
            .tint(.orange)
        }
    }

    private func infoRow(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

// MARK: - Color Extensions

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    init(rgba: RGBAColor) {
        self.init(.sRGB, red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.alpha)
    }

    func toRGBA() -> RGBAColor {
        let ns = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.white
        return RGBAColor(
            red: Double(ns.redComponent),
            green: Double(ns.greenComponent),
            blue: Double(ns.blueComponent),
            alpha: Double(ns.alphaComponent)
        )
    }
}
