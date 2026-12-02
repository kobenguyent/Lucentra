import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum PhotoPipelineError: LocalizedError, Sendable {
    case failedToLoadImage(String)
    case failedToRenderOutput
    case failedToCreateDestination(String)
    case failedToFinalizeExport

    public var errorDescription: String? {
        switch self {
        case .failedToLoadImage(let path):
            return "Could not decode photo at \(path)."
        case .failedToRenderOutput:
            return "Could not render the edited image buffer."
        case .failedToCreateDestination(let format):
            return "macOS ImageIO could not initialize an encoder for \(format)."
        case .failedToFinalizeExport:
            return "Failed to finalize writing the exported image file."
        }
    }
}

public enum PhotoExportService {
    /// Loads any supported photo (JPEG/PNG/HEIC/TIFF/WebP/GIF/BMP/EXR/PDF/Camera RAW) oriented properly.
    public static func loadCIImage(from url: URL) throws -> CIImage {
        if MediaFormatRegistry.isRAWPhoto(url) {
            if let rawFilter = CIRAWFilter(imageURL: url), let rawOut = rawFilter.outputImage {
                return rawOut
            }
        }
        if let ci = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) {
            return ci
        }
        // Fallback via ImageIO CGImageSource (helpful for PDF, PSD, multi-frame formats)
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
           let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            return CIImage(cgImage: cg)
        }
        throw PhotoPipelineError.failedToLoadImage(url.lastPathComponent)
    }

    /// Exports a rendered photo to disk in any supported PhotoExportFormat.
    public static func export(
        sourceImage: CIImage,
        sourceURL: URL?,
        settings: EditSettings,
        subjectMask: CIImage? = nil,
        options: PhotoExportOptions,
        destinationURL: URL,
        engine: LucentraRenderEngine = .shared
    ) throws {
        var rendered = engine.render(
            source: sourceImage,
            settings: settings,
            subjectMask: subjectMask
        )

        // Optional high-quality Lanczos resize
        let targetMaxEdge: CGFloat?
        switch options.resizePreset {
        case .original:
            targetMaxEdge = nil
        case .custom:
            targetMaxEdge = CGFloat(max(64, options.customMaxEdge))
        default:
            targetMaxEdge = options.resizePreset.maxDimension
        }

        if let maxEdge = targetMaxEdge {
            let longest = max(rendered.extent.width, rendered.extent.height)
            if longest > maxEdge, longest > 0 {
                let scale = maxEdge / longest
                let lanczos = CIFilter.lanczosScaleTransform()
                lanczos.inputImage = rendered
                lanczos.scale = Float(scale)
                lanczos.aspectRatio = 1.0
                if let scaled = lanczos.outputImage {
                    rendered = scaled
                }
            }
        }

        guard let cgImage = engine.makeCGImage(from: rendered, colorSpace: options.colorSpace) else {
            throw PhotoPipelineError.failedToRenderOutput
        }

        // Handle PDF export cleanly via CoreGraphics PDF context
        if options.format == .pdf {
            try exportPDF(cgImage: cgImage, to: destinationURL)
            return
        }

        guard let destination = CGImageDestinationCreateWithURL(
            destinationURL as CFURL,
            options.format.utType.identifier as CFString,
            1,
            nil
        ) else {
            throw PhotoPipelineError.failedToCreateDestination(options.format.rawValue)
        }

        var properties: [CFString: Any] = [:]
        if options.preserveMetadata, let srcURL = sourceURL,
           let src = CGImageSourceCreateWithURL(srcURL as CFURL, nil),
           let rawProps = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
            for (k, v) in rawProps {
                // Avoid carrying stale orientation/dimensions since we baked transforms into pixels
                if k == kCGImagePropertyOrientation || k == kCGImagePropertyPixelWidth || k == kCGImagePropertyPixelHeight {
                    continue
                }
                if options.stripGPS && k == kCGImagePropertyGPSDictionary {
                    continue
                }
                properties[k] = v
            }
        }

        if options.format.supportsLossyQuality {
            properties[kCGImageDestinationLossyCompressionQuality] = max(0.1, min(1.0, options.quality))
        }
        if options.format == .tiff {
            properties[kCGImagePropertyTIFFDictionary] = [
                kCGImagePropertyTIFFCompression: 5 // LZW lossless
            ]
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw PhotoPipelineError.failedToFinalizeExport
        }
    }

    private static func exportPDF(cgImage: CGImage, to url: URL) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let pdfContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw PhotoPipelineError.failedToCreateDestination("PDF")
        }
        pdfContext.beginPDFPage(nil)
        pdfContext.draw(cgImage, in: mediaBox)
        pdfContext.endPDFPage()
        pdfContext.closePDF()
    }
}
