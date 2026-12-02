import Foundation
import CoreImage
import Vision

public enum SubjectMaskError: LocalizedError, Sendable {
    case noSubjectDetected
    case maskGenerationFailed

    public var errorDescription: String? {
        switch self {
        case .noSubjectDetected:
            return "No distinct foreground subject was detected in this frame."
        case .maskGenerationFailed:
            return "Apple Vision could not synthesize a foreground subject mask."
        }
    }
}

/// Uses Apple Vision (macOS 14+) to isolate foreground subjects for DSLR bokeh, cutouts, and color pop.
public enum SubjectMaskEngine {
    public static func generateMask(for image: CIImage) throws -> CIImage {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        try handler.perform([request])

        guard let result = request.results?.first, !result.allInstances.isEmpty else {
            throw SubjectMaskError.noSubjectDetected
        }

        let pixelBuffer = try result.generateScaledMaskForImage(
            forInstances: result.allInstances,
            from: handler
        )
        let maskImage = CIImage(cvPixelBuffer: pixelBuffer)

        // Ensure the mask matches the exact input extent cleanly
        let targetExtent = image.extent
        let maskExtent = maskImage.extent
        guard maskExtent.width > 0, maskExtent.height > 0 else {
            throw SubjectMaskError.maskGenerationFailed
        }

        let sx = targetExtent.width / maskExtent.width
        let sy = targetExtent.height / maskExtent.height
        let aligned = maskImage
            .transformed(by: CGAffineTransform(translationX: -maskExtent.origin.x, y: -maskExtent.origin.y))
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            .transformed(by: CGAffineTransform(translationX: targetExtent.origin.x, y: targetExtent.origin.y))
            .cropped(to: targetExtent)

        return aligned
    }
}
