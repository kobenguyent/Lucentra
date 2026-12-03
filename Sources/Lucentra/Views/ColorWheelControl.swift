import SwiftUI
import LucentraCore

public struct ColorWheelControl: View {
    public let title: String
    @Binding public var offset: ColorWheelOffset
    public var onCommit: () -> Void

    public init(title: String, offset: Binding<ColorWheelOffset>, onCommit: @escaping () -> Void) {
        self.title = title
        self._offset = offset
        self.onCommit = onCommit
    }

    public var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !offset.isZero {
                    Button {
                        offset = .zero
                        onCommit()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 9))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Reset \(title)")
                }
            }

            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height)
                let radius = size / 2.0
                let center = CGPoint(x: geo.size.width / 2.0, y: geo.size.height / 2.0)

                ZStack {
                    // Color spectrum wheel
                    Circle()
                        .fill(
                            AngularGradient(
                                colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red],
                                center: .center
                            )
                        )
                        .opacity(0.62)
                        .overlay(
                            RadialGradient(
                                colors: [Color(white: 0.16), Color.clear],
                                center: .center,
                                startRadius: 0,
                                endRadius: radius
                            )
                        )
                        .overlay(
                            Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                        )
                        .frame(width: size, height: size)

                    // Center crosshair
                    Path { p in
                        p.move(to: CGPoint(x: center.x - 6, y: center.y))
                        p.addLine(to: CGPoint(x: center.x + 6, y: center.y))
                        p.move(to: CGPoint(x: center.x, y: center.y - 6))
                        p.addLine(to: CGPoint(x: center.x, y: center.y + 6))
                    }
                    .stroke(Color.white.opacity(0.28), lineWidth: 0.8)

                    // Draggable puck
                    let puckX = center.x + CGFloat(offset.x) * (radius - 6)
                    let puckY = center.y - CGFloat(offset.y) * (radius - 6)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 10, height: 10)
                        .shadow(color: .black.opacity(0.75), radius: 2)
                        .overlay(Circle().stroke(Color.black, lineWidth: 1))
                        .position(x: puckX, y: puckY)
                }
                .contentShape(Circle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let dx = Double(value.location.x - center.x) / Double(max(1, radius - 6))
                            let dy = Double(center.y - value.location.y) / Double(max(1, radius - 6))
                            let dist = hypot(dx, dy)
                            if dist > 1.0 {
                                offset.x = dx / dist
                                offset.y = dy / dist
                            } else {
                                offset.x = dx
                                offset.y = dy
                            }
                        }
                        .onEnded { _ in
                            onCommit()
                        }
                )
                .onTapGesture(count: 2) {
                    offset = .zero
                    onCommit()
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 84)

            // Luminance trim wheel
            StudioSlider(
                value: $offset.luminance,
                in: -0.6...0.6,
                defaultValue: 0,
                compact: true,
                onEditingChanged: { editing in
                    if !editing { onCommit() }
                }
            )
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }
}
