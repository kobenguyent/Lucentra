import SwiftUI
import LucentraCore

public struct ToneCurveEditorView: View {
    @Binding public var curve: ToneCurveSettings
    public var onCommit: () -> Void

    @State private var draggingIndex: Int?

    public init(curve: Binding<ToneCurveSettings>, onCommit: @escaping () -> Void) {
        self._curve = curve
        self.onCommit = onCommit
    }

    private var points: [CGPoint] {
        [
            CGPoint(x: 0.0, y: curve.blacksY),
            CGPoint(x: 0.25, y: curve.shadowsY),
            CGPoint(x: 0.50, y: curve.midtonesY),
            CGPoint(x: 0.75, y: curve.highlightsY),
            CGPoint(x: 1.0, y: curve.whitesY)
        ]
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Tone Curve")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !curve.isLinear {
                    Button("Reset") {
                        curve = .linear
                        onCommit()
                    }
                    .buttonStyle(.plain)
                    .font(.caption2)
                    .foregroundStyle(Color.accentColor)
                }
            }

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.black.opacity(0.45))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                        )

                    // Subtle 4x4 grid & diagonal reference
                    Path { p in
                        for step in 1..<4 {
                            let gx = w * CGFloat(step) / 4.0
                            let gy = h * CGFloat(step) / 4.0
                            p.move(to: CGPoint(x: gx, y: 0))
                            p.addLine(to: CGPoint(x: gx, y: h))
                            p.move(to: CGPoint(x: 0, y: gy))
                            p.addLine(to: CGPoint(x: w, y: gy))
                        }
                    }
                    .stroke(Color.white.opacity(0.08), lineWidth: 0.75)

                    Path { p in
                        p.move(to: CGPoint(x: 0, y: h))
                        p.addLine(to: CGPoint(x: w, y: 0))
                    }
                    .stroke(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    // Smooth Catmull-Rom curve
                    splinePath(in: geo.size)
                        .stroke(
                            LinearGradient(
                                colors: [Color.cyan, Color.white, Color.orange],
                                startPoint: .bottomLeading,
                                endPoint: .topTrailing
                            ),
                            lineWidth: 2
                        )

                    // Draggable control handles
                    ForEach(0..<5, id: \.self) { idx in
                        let pt = points[idx]
                        let cx = pt.x * w
                        let cy = (1.0 - pt.y) * h

                        Circle()
                            .fill(draggingIndex == idx ? Color.orange : Color.white)
                            .frame(width: 11, height: 11)
                            .overlay(Circle().stroke(Color.black.opacity(0.8), lineWidth: 1.5))
                            .position(x: cx, y: cy)
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        draggingIndex = idx
                                        let ny = max(0.0, min(1.0, 1.0 - Double(value.location.y / max(1, h))))
                                        setPoint(idx, y: ny)
                                    }
                                    .onEnded { _ in
                                        draggingIndex = nil
                                        onCommit()
                                    }
                            )
                    }
                }
            }
            .frame(height: 132)

            HStack {
                Text("Blacks").font(.system(size: 9)).foregroundStyle(.tertiary)
                Spacer()
                Text("Shadows").font(.system(size: 9)).foregroundStyle(.tertiary)
                Spacer()
                Text("Mids").font(.system(size: 9)).foregroundStyle(.tertiary)
                Spacer()
                Text("Highs").font(.system(size: 9)).foregroundStyle(.tertiary)
                Spacer()
                Text("Whites").font(.system(size: 9)).foregroundStyle(.tertiary)
            }
        }
    }

    private func setPoint(_ index: Int, y: Double) {
        switch index {
        case 0: curve.blacksY = y
        case 1: curve.shadowsY = y
        case 2: curve.midtonesY = y
        case 3: curve.highlightsY = y
        case 4: curve.whitesY = y
        default: break
        }
    }

    private func splinePath(in size: CGSize) -> Path {
        let pts = points.map { CGPoint(x: $0.x * size.width, y: (1.0 - $0.y) * size.height) }
        var path = Path()
        guard pts.count == 5 else { return path }
        path.move(to: pts[0])

        for i in 0..<(pts.count - 1) {
            let p0 = pts[max(0, i - 1)]
            let p1 = pts[i]
            let p2 = pts[i + 1]
            let p3 = pts[min(pts.count - 1, i + 2)]

            let cp1 = CGPoint(
                x: p1.x + (p2.x - p0.x) / 6.0,
                y: max(0, min(size.height, p1.y + (p2.y - p0.y) / 6.0))
            )
            let cp2 = CGPoint(
                x: p2.x - (p3.x - p1.x) / 6.0,
                y: max(0, min(size.height, p2.y - (p3.y - p1.y) / 6.0))
            )
            path.addCurve(to: p2, control1: cp1, control2: cp2)
        }
        return path
    }
}
