import SwiftUI

/// Custom darkroom slider with a luminous hover-reactive knob, subtle default-value tick,
/// smooth drag interaction, and Swift 6.0-safe decomposed subviews.
public struct StudioSlider: View {
    @Binding public var value: Double
    public let range: ClosedRange<Double>
    public let step: Double?
    public let defaultValue: Double?
    public let accentColor: Color
    public let compact: Bool
    public let onHoverChanged: ((Bool) -> Void)?
    public let onEditingChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHoveringTrack = false
    @State private var isHoveringKnob = false
    @State private var isDragging = false

    public init(
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double? = nil,
        defaultValue: Double? = nil,
        accentColor: Color = .orange,
        compact: Bool = false,
        onHoverChanged: ((Bool) -> Void)? = nil,
        onEditingChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self._value = value
        self.range = range
        self.step = step
        self.defaultValue = defaultValue
        self.accentColor = accentColor
        self.compact = compact
        self.onHoverChanged = onHoverChanged
        self.onEditingChanged = onEditingChanged
    }

    private var knobDiameter: CGFloat { compact ? 11 : 13.5 }
    private var trackHeight: CGFloat { compact ? 3.5 : 4 }
    private var controlHeight: CGFloat { compact ? 18 : 22 }
    private var isLit: Bool { isHoveringTrack || isHoveringKnob || isDragging }

    private var normalizedValue: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(1, max(0, (value - range.lowerBound) / span))
    }

    private var normalizedDefault: Double? {
        guard let defaultValue else { return nil }
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return nil }
        let ratio = (defaultValue - range.lowerBound) / span
        guard ratio > 0.04 && ratio < 0.96 else { return nil }
        return ratio
    }

    public var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, knobDiameter)
            let usableWidth = max(1, width - knobDiameter)
            let knobCenterX = (knobDiameter * 0.5) + CGFloat(normalizedValue) * usableWidth

            ZStack(alignment: .leading) {
                trackLayer(width: width, usableWidth: usableWidth, fillWidth: knobCenterX)
                knobLayer(centerX: knobCenterX)
            }
            .frame(width: width, height: controlHeight, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !isDragging {
                            isDragging = true
                            onEditingChanged(true)
                        }
                        updateValue(for: drag.location.x, usableWidth: usableWidth)
                    }
                    .onEnded { drag in
                        updateValue(for: drag.location.x, usableWidth: usableWidth)
                        isDragging = false
                        onEditingChanged(false)
                    }
            )
            .onHover { hovering in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                    isHoveringTrack = hovering
                }
                onHoverChanged?(hovering || isHoveringKnob)
            }
        }
        .frame(height: controlHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text(String(format: "%.2f", value)))
        .accessibilityAdjustableAction { direction in
            let delta = step ?? ((range.upperBound - range.lowerBound) / 20.0)
            switch direction {
            case .increment:
                value = clampAndSnap(value + delta)
                onEditingChanged(false)
            case .decrement:
                value = clampAndSnap(value - delta)
                onEditingChanged(false)
            @unknown default:
                break
            }
        }
    }

    private func trackLayer(width: CGFloat, usableWidth: CGFloat, fillWidth: CGFloat) -> some View {
        let baseOpacity: Double = isLit ? 0.17 : 0.11
        let activeOpacity: Double = isDragging ? 1.0 : (isHoveringKnob ? 0.98 : (isHoveringTrack ? 0.92 : 0.84))
        let glowOpacity: Double = isDragging ? 0.40 : (isHoveringKnob ? 0.28 : (isHoveringTrack ? 0.14 : 0.0))

        return ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.white.opacity(baseOpacity))
                .frame(width: width, height: trackHeight)

            if let defaultRatio = normalizedDefault {
                let tickX = (knobDiameter * 0.5) + CGFloat(defaultRatio) * usableWidth
                Capsule()
                    .fill(Color.white.opacity(isLit ? 0.30 : 0.18))
                    .frame(width: 1.5, height: compact ? 7 : 8.5)
                    .position(x: tickX, y: controlHeight * 0.5)
            }

            Capsule()
                .fill(accentColor.opacity(activeOpacity))
                .frame(width: max(trackHeight, min(width, fillWidth)), height: trackHeight)
                .shadow(color: accentColor.opacity(glowOpacity), radius: 4, x: 0, y: 0)
        }
        .frame(width: width, height: controlHeight, alignment: .leading)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isLit)
    }

    private var knobVisual: some View {
        let topWhite: Double = isDragging ? 1.0 : (isHoveringKnob ? 1.0 : (isHoveringTrack ? 0.94 : 0.78))
        let bottomWhite: Double = isDragging ? 0.94 : (isHoveringKnob ? 0.92 : (isHoveringTrack ? 0.83 : 0.64))
        let knobGradient = LinearGradient(
            colors: [Color(white: topWhite), Color(white: bottomWhite)],
            startPoint: .top,
            endPoint: .bottom
        )

        let ringColor: Color = isDragging
            ? accentColor.opacity(0.95)
            : (isHoveringKnob ? Color.white.opacity(0.95) : (isHoveringTrack ? Color.white.opacity(0.68) : Color.white.opacity(0.26)))
        let ringWidth: CGFloat = isDragging ? 1.5 : (isHoveringKnob ? 1.25 : 1.0)

        let warmGlowOpacity: Double = isDragging ? 0.62 : (isHoveringKnob ? 0.50 : (isHoveringTrack ? 0.24 : 0.0))
        let warmGlowRadius: CGFloat = isDragging ? 8 : (isHoveringKnob ? 6.5 : 4)
        let whiteGlowOpacity: Double = isDragging ? 0.38 : (isHoveringKnob ? 0.34 : (isHoveringTrack ? 0.12 : 0.0))

        let scale: CGFloat = reduceMotion
            ? 1.0
            : (isDragging ? 1.18 : (isHoveringKnob ? 1.15 : (isHoveringTrack ? 1.07 : 1.0)))

        return Circle()
            .fill(knobGradient)
            .frame(width: knobDiameter, height: knobDiameter)
            .overlay(
                Circle()
                    .strokeBorder(ringColor, lineWidth: ringWidth)
            )
            .shadow(color: Color.black.opacity(0.45), radius: 2, x: 0, y: 1)
            .shadow(color: Color.white.opacity(whiteGlowOpacity), radius: 3, x: 0, y: 0)
            .shadow(color: accentColor.opacity(warmGlowOpacity), radius: warmGlowRadius, x: 0, y: 0)
            .scaleEffect(scale)
    }

    private func knobLayer(centerX: CGFloat) -> some View {
        knobVisual
            .frame(width: knobDiameter + 10, height: controlHeight)
            .contentShape(Circle())
            .onHover { hovering in
                handleKnobHover(hovering)
            }
            .onTapGesture(count: 2) {
                handleKnobReset()
            }
            .position(x: centerX, y: controlHeight * 0.5)
            .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.8), value: isHoveringKnob)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHoveringTrack)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: isDragging)
    }

    private func handleKnobHover(_ hovering: Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.78)) {
            isHoveringKnob = hovering
        }
        onHoverChanged?(hovering || isHoveringTrack)
    }

    private func handleKnobReset() {
        guard let defaultValue else { return }
        value = clampAndSnap(defaultValue)
        onEditingChanged(false)
    }

    private func updateValue(for locationX: CGFloat, usableWidth: CGFloat) {
        let clampedX = min(max(0, locationX - (knobDiameter * 0.5)), usableWidth)
        let fraction = Double(clampedX / usableWidth)
        let raw = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
        value = clampAndSnap(raw)
    }

    private func clampAndSnap(_ raw: Double) -> Double {
        let clamped = min(range.upperBound, max(range.lowerBound, raw))
        guard let step, step > 0 else { return clamped }
        let snapped = (clamped / step).rounded() * step
        return min(range.upperBound, max(range.lowerBound, snapped))
    }
}

/// Complete darkroom labeled slider row with hover-brightening label, monospaced value readout,
/// and double-click-to-reset on both the label and the slider knob.
public struct StudioLabeledSlider: View {
    public let title: String
    @Binding public var value: Double
    public let range: ClosedRange<Double>
    public let defaultValue: Double
    public let format: String
    public let multiplier: Double
    public let onReset: () -> Void
    public let onCommit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRowHovered = false

    public init(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        defaultValue: Double,
        format: String,
        multiplier: Double = 1.0,
        onReset: @escaping () -> Void,
        onCommit: @escaping () -> Void
    ) {
        self.title = title
        self._value = value
        self.range = range
        self.defaultValue = defaultValue
        self.format = format
        self.multiplier = multiplier
        self.onReset = onReset
        self.onCommit = onCommit
    }

    private var isModified: Bool {
        abs(value - defaultValue) > 0.005
    }

    public var body: some View {
        let labelColor: Color = isRowHovered ? Color.primary.opacity(0.92) : Color.secondary
        let valueColor: Color = isModified
            ? Color.orange
            : (isRowHovered ? Color.primary.opacity(0.75) : Color.secondary)

        VStack(spacing: 4) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(labelColor)
                    .onTapGesture(count: 2) {
                        value = defaultValue
                        onReset()
                    }
                Spacer()
                Text(String(format: format, value * multiplier))
                    .font(.system(size: 11, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(valueColor)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isRowHovered)

            StudioSlider(
                value: $value,
                in: range,
                defaultValue: defaultValue,
                onHoverChanged: { hovering in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                        isRowHovered = hovering
                    }
                },
                onEditingChanged: { editing in
                    if !editing {
                        onCommit()
                    }
                }
            )
        }
    }
}

