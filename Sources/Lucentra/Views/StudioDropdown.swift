import SwiftUI

public struct StudioDropdownOption<Value: Equatable>: Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let icon: String?
    public let value: Value

    public init(
        id: String? = nil,
        title: String,
        subtitle: String? = nil,
        icon: String? = nil,
        value: Value
    ) {
        self.id = id ?? title
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.value = value
    }
}

public struct StudioDropdown<Value: Equatable>: View {
    public let options: [StudioDropdownOption<Value>]
    @Binding public var selection: Value
    public var height: CGFloat = 32
    public var fontSize: CGFloat = 12
    public var minPopoverWidth: CGFloat = 190
    public var accent: Color = .orange

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    @State private var isTriggerHovered = false
    @State private var hoveredOptionID: String?
    @State private var triggerWidth: CGFloat = 0

    public init(
        selection: Binding<Value>,
        options: [StudioDropdownOption<Value>],
        height: CGFloat = 32,
        fontSize: CGFloat = 12,
        minPopoverWidth: CGFloat = 190,
        accent: Color = .orange
    ) {
        self._selection = selection
        self.options = options
        self.height = height
        self.fontSize = fontSize
        self.minPopoverWidth = minPopoverWidth
        self.accent = accent
    }

    private var selectedOption: StudioDropdownOption<Value>? {
        options.first(where: { $0.value == selection })
    }

    public var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.88)) {
                isOpen.toggle()
            }
        } label: {
            HStack(spacing: 7) {
                if let icon = selectedOption?.icon {
                    Image(systemName: icon)
                        .font(.system(size: fontSize - 0.5, weight: .medium))
                        .foregroundStyle(isOpen ? accent : Color.secondary)
                }

                Text(selectedOption?.title ?? "")
                    .font(.system(size: fontSize, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isOpen ? accent : (isTriggerHovered ? Color.primary.opacity(0.85) : Color.secondary))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                    .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.86), value: isOpen)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                isOpen
                    ? accent.opacity(0.11)
                    : Color.white.opacity(isTriggerHovered ? 0.095 : 0.055),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isOpen
                            ? accent.opacity(0.55)
                            : Color.white.opacity(isTriggerHovered ? 0.22 : 0.11),
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { triggerWidth = geo.size.width }
                        .onChange(of: geo.size.width) { _, newWidth in
                            triggerWidth = newWidth
                        }
                }
            )
        }
        .buttonStyle(StudioDropdownPressStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                isTriggerHovered = hovering
            }
        }
        .popover(isPresented: $isOpen, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
            popoverList
        }
    }

    private var popoverList: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(options) { option in
                let isSelected = option.value == selection
                let isHovered = hoveredOptionID == option.id && !isSelected

                Button {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                        selection = option.value
                    }
                    isOpen = false
                } label: {
                    HStack(spacing: 8) {
                        if let icon = option.icon {
                            Image(systemName: icon)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? accent : Color.secondary)
                                .frame(width: 16)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text(option.title)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(
                                    isSelected
                                        ? accent
                                        : (isHovered ? Color.primary : Color.primary.opacity(0.88))
                                )
                                .lineLimit(1)

                            if let subtitle = option.subtitle {
                                Text(subtitle)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 10)

                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(accent)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, option.subtitle == nil ? 7 : 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        isSelected
                            ? accent.opacity(0.16)
                            : (isHovered ? Color.white.opacity(0.08) : Color.clear),
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                isSelected ? accent.opacity(0.38) : Color.clear,
                                lineWidth: 1
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(StudioDropdownPressStyle(reduceMotion: reduceMotion))
                .onHover { hovering in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.10)) {
                        hoveredOptionID = hovering ? option.id : (hoveredOptionID == option.id ? nil : hoveredOptionID)
                    }
                }
            }
        }
        .padding(6)
        .frame(minWidth: max(triggerWidth, minPopoverWidth))
        .background(Color(red: 0.095, green: 0.102, blue: 0.125))
        .preferredColorScheme(.dark)
    }
}

private struct StudioDropdownPressStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: configuration.isPressed)
    }
}
