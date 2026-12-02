import Foundation
import CoreImage
import CoreGraphics

public struct HistogramData: Sendable, Equatable {
    public let red: [Float]
    public let green: [Float]
    public let blue: [Float]
    public let luminance: [Float]
    public let meanLuminance: Float
    public let shadowClippingPercent: Float
    public let highlightClippingPercent: Float

    public static let empty = HistogramData(
        red: Array(repeating: 0, count: 256),
        green: Array(repeating: 0, count: 256),
        blue: Array(repeating: 0, count: 256),
        luminance: Array(repeating: 0, count: 256),
        meanLuminance: 0,
        shadowClippingPercent: 0,
        highlightClippingPercent: 0
    )

    public init(
        red: [Float],
        green: [Float],
        blue: [Float],
        luminance: [Float],
        meanLuminance: Float,
        shadowClippingPercent: Float,
        highlightClippingPercent: Float
    ) {
        self.red = red
        self.green = green
        self.blue = blue
        self.luminance = luminance
        self.meanLuminance = meanLuminance
        self.shadowClippingPercent = shadowClippingPercent
        self.highlightClippingPercent = highlightClippingPercent
    }
}

public enum HistogramAnalyzer {
    public static func compute(from image: CIImage, context: CIContext, maxSampleEdge: CGFloat = 240) -> HistogramData {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0, extent.width.isFinite, extent.height.isFinite else {
            return .empty
        }

        let scale = min(1.0, maxSampleEdge / max(extent.width, extent.height))
        let sampled: CIImage
        if scale < 1.0 {
            sampled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        } else {
            sampled = image
        }

        let bounds = sampled.extent.integral
        let width = max(1, Int(bounds.width))
        let height = max(1, Int(bounds.height))
        let bytesPerRow = width * 4
        var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)

        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        context.render(
            sampled,
            toBitmap: &buffer,
            rowBytes: bytesPerRow,
            bounds: bounds,
            format: .RGBA8,
            colorSpace: cs
        )

        var rBins = [Int](repeating: 0, count: 256)
        var gBins = [Int](repeating: 0, count: 256)
        var bBins = [Int](repeating: 0, count: 256)
        var lBins = [Int](repeating: 0, count: 256)

        let totalPixels = max(1, width * height)
        var lumSum: Double = 0
        var shadowClipped = 0
        var highlightClipped = 0

        var idx = 0
        while idx + 3 < buffer.count {
            let r = Int(buffer[idx])
            let g = Int(buffer[idx + 1])
            let b = Int(buffer[idx + 2])
            let l = min(255, max(0, Int((0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)).rounded())))

            rBins[r] += 1
            gBins[g] += 1
            bBins[b] += 1
            lBins[l] += 1

            lumSum += Double(l) / 255.0
            if l <= 2 { shadowClipped += 1 }
            if l >= 253 { highlightClipped += 1 }
            idx += 4
        }

        // Normalize using 99th percentile interior peak to avoid single black/white spikes squashing the graph
        func normalize(_ bins: [Int]) -> [Float] {
            let interiorMax = max(1, bins[2...253].max() ?? 1)
            let cap = Float(interiorMax) * 1.15
            return bins.map { min(1.0, Float($0) / cap) }
        }

        return HistogramData(
            red: normalize(rBins),
            green: normalize(gBins),
            blue: normalize(bBins),
            luminance: normalize(lBins),
            meanLuminance: Float(lumSum / Double(totalPixels)),
            shadowClippingPercent: Float(shadowClipped) / Float(totalPixels) * 100.0,
            highlightClippingPercent: Float(highlightClipped) / Float(totalPixels) * 100.0
        )
    }
}
