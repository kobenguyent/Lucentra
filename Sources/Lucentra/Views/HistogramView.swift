import SwiftUI
import LucentraCore

public struct HistogramView: View {
    public let data: HistogramData
    public var height: CGFloat = 92

    public init(data: HistogramData, height: CGFloat = 92) {
        self.data = data
        self.height = height
    }

    public var body: some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.black.opacity(0.58))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                    )

                Canvas { context, size in
                    drawChannel(data.luminance, color: Color.white.opacity(0.28), in: context, size: size)
                    drawChannel(data.red, color: Color.red.opacity(0.45), in: context, size: size)
                    drawChannel(data.green, color: Color.green.opacity(0.42), in: context, size: size)
                    drawChannel(data.blue, color: Color.blue.opacity(0.48), in: context, size: size)
                }
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .padding(2)
            }
            .frame(height: height)

            HStack {
                Label(String(format: "Shadows %.1f%%", data.shadowClippingPercent), systemImage: "triangle.fill")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(data.shadowClippingPercent > 5 ? Color.cyan : Color.secondary)
                Spacer()
                Label(String(format: "Highs %.1f%%", data.highlightClippingPercent), systemImage: "triangle.fill")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(data.highlightClippingPercent > 5 ? Color.orange : Color.secondary)
            }
        }
    }

    private func drawChannel(_ values: [Float], color: Color, in context: GraphicsContext, size: CGSize) {
        guard values.count >= 2 else { return }
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        let step = size.width / CGFloat(values.count - 1)
        for (i, val) in values.enumerated() {
            let x = CGFloat(i) * step
            let y = size.height - CGFloat(max(0, min(1, val))) * (size.height - 4)
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }
}
