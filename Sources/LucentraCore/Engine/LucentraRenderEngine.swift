import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreGraphics
import CoreText
import Metal

public final class LucentraRenderEngine: @unchecked Sendable {
    public let context: CIContext
    private let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    public static let shared = LucentraRenderEngine()

    public init() {
        let options: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB) ?? CGColorSpaceCreateDeviceRGB(),
            .cacheIntermediates: true,
            .highQualityDownsample: true
        ]
        if let device = MTLCreateSystemDefaultDevice() {
            self.context = CIContext(mtlDevice: device, options: options)
        } else {
            self.context = CIContext(options: options)
        }
    }

    // MARK: - Main Unified Render Pipeline (Photo & Video Frames)

    public func render(
        source: CIImage,
        settings: EditSettings,
        subjectMask: CIImage? = nil,
        currentTimeSeconds: Double? = nil,
        skipGeometry: Bool = false
    ) -> CIImage {
        guard source.extent.width > 0, source.extent.height > 0 else { return source }

        // Normalize source origin to (0, 0)
        var image = source.transformed(
            by: CGAffineTransform(translationX: -source.extent.origin.x, y: -source.extent.origin.y)
        )

        // 1. Geometry & Transform (optional skip during interactive crop mode so user sees uncropped image)
        if !skipGeometry {
            image = applyGeometry(image, settings: settings)
        }

        // 2. AI Subject Isolation / Bokeh / Color Pop
        if settings.subjectIsolation.mode != .off {
            let maskToUse: CIImage?
            if let provided = subjectMask {
                maskToUse = skipGeometry ? provided : applyGeometry(provided, settings: settings)
            } else {
                maskToUse = try? SubjectMaskEngine.generateMask(for: image)
            }
            if let mask = maskToUse {
                image = applySubjectIsolation(image, mask: mask, settings: settings.subjectIsolation)
            }
        }

        // 3. Light & Tone
        image = applyLightAndTone(image, settings: settings)

        // 4. Color, 3-Way Wheels, Split Toning, Monochrome & 3D LUT
        image = applyColorGrading(image, settings: settings)

        // 5. Detail, Optics & Finishing
        image = applyDetailAndOptics(image, settings: settings)

        // 5b. Regional & Frame-Specific Edits (Blur, Mosaic, Local Color/Light, Solid Redact, Invert)
        let visibleRegions = settings.regionEdits.filter { $0.isVisible(at: currentTimeSeconds) }
        if !visibleRegions.isEmpty {
            image = applyRegionEdits(image, regions: visibleRegions)
        }

        // 6. Freehand Drawing, Blur Brush & Mosaic Censor Strokes (respecting frame/time scope)
        let visibleStrokes = settings.drawingStrokes.filter { $0.isVisible(at: currentTimeSeconds) }
        if !visibleStrokes.isEmpty {
            image = applyDrawingStrokes(image, strokes: visibleStrokes)
        }

        // 7. Text, Titles & Watermark Overlays
        let visibleTexts = settings.textOverlays.filter { $0.isVisible(at: currentTimeSeconds) }
        if !visibleTexts.isEmpty {
            image = applyTextOverlays(image, overlays: visibleTexts)
        }

        return image
    }

    public func makeCGImage(
        from ciImage: CIImage,
        colorSpace: ExportColorSpace = .displayP3
    ) -> CGImage? {
        let extent = ciImage.extent.integral
        guard extent.width > 0, extent.height > 0 else { return nil }
        return context.createCGImage(ciImage, from: extent, format: .RGBA8, colorSpace: colorSpace.cgColorSpace)
    }

    // MARK: - One-Click Smart Auto-Enhance

    public func computeAutoEnhance(for source: CIImage) -> EditSettings {
        var result = EditSettings()
        let hist = HistogramAnalyzer.compute(from: source, context: context, maxSampleEdge: 220)

        // Balance exposure gently toward balanced mid-grey (~0.46)
        let targetLum: Float = 0.47
        let lumDelta = targetLum - hist.meanLuminance
        if abs(lumDelta) > 0.04 {
            result.exposure = Double(max(-1.2, min(1.2, lumDelta * 2.4)))
        }
        if hist.shadowClippingPercent > 4.0 {
            result.shadows = min(0.45, Double(hist.shadowClippingPercent) * 0.025)
        }
        if hist.highlightClippingPercent > 3.0 {
            result.highlights = -min(0.45, Double(hist.highlightClippingPercent) * 0.03)
        }

        // Inspect Apple's built-in autoAdjustmentFilters for contrast/vibrance cues
        let autoFilters = source.autoAdjustmentFilters(options: [.redEye: false])
        for filter in autoFilters {
            if filter.name == "CIVibrance", let amount = filter.value(forKey: "inputAmount") as? Double {
                result.vibrance = max(-0.35, min(0.45, amount))
            }
            if filter.name == "CIToneCurve" {
                result.contrast = 1.08
            }
        }
        result.clarity = 0.10
        return result
    }

    // MARK: - Stage 1: Geometry & Transform

    private func applyGeometry(_ input: CIImage, settings: EditSettings) -> CIImage {
        var img = input

        // Quarter turns (90° CW steps)
        let turns = ((settings.quarterTurns % 4) + 4) % 4
        if turns != 0 {
            let radians = -CGFloat(turns) * (.pi / 2.0)
            img = img.transformed(by: CGAffineTransform(rotationAngle: radians))
            img = normalizeOrigin(img)
        }

        // Flip horizontal / vertical
        if settings.flipHorizontal || settings.flipVertical {
            let sx: CGFloat = settings.flipHorizontal ? -1 : 1
            let sy: CGFloat = settings.flipVertical ? -1 : 1
            img = img.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            img = normalizeOrigin(img)
        }

        // Perspective keystone correction
        if abs(settings.perspectiveHorizontal) > 0.001 || abs(settings.perspectiveVertical) > 0.001 {
            img = applyPerspective(img, horizontal: settings.perspectiveHorizontal, vertical: settings.perspectiveVertical)
            img = normalizeOrigin(img)
        }

        // Fine Straighten rotation with inscribing auto-crop so corners don't leave black triangles
        if abs(settings.straightenDegrees) > 0.05 {
            let w = img.extent.width
            let h = img.extent.height
            let angle = CGFloat(-settings.straightenDegrees) * .pi / 180.0
            let absA = abs(angle)
            let center = CGPoint(x: w / 2, y: h / 2)

            var t = CGAffineTransform.identity
            t = t.translatedBy(x: center.x, y: center.y)
            t = t.rotated(by: angle)
            t = t.translatedBy(x: -center.x, y: -center.y)

            let rotated = img.transformed(by: t)
            // Compute largest inscribed rectangle with the same aspect ratio
            let scaleW = (w * cos(absA) + h * sin(absA)) / max(1, w)
            let scaleH = (w * sin(absA) + h * cos(absA)) / max(1, h)
            let zoom = max(scaleW, scaleH)
            let cropW = w / zoom
            let cropH = h / zoom
            let cropRect = CGRect(
                x: center.x - cropW / 2,
                y: center.y - cropH / 2,
                width: cropW,
                height: cropH
            ).intersection(rotated.extent)
            if cropRect.width >= 4 && cropRect.height >= 4 {
                img = normalizeOrigin(rotated.cropped(to: cropRect))
            } else {
                img = normalizeOrigin(rotated)
            }
        }

        // Normalized Crop Rect (UI origin is top-left; CoreImage origin is bottom-left)
        if !settings.cropRect.isFull {
            let r = settings.cropRect.clamped()
            let ext = img.extent
            let ciRect = CGRect(
                x: ext.origin.x + CGFloat(r.x) * ext.width,
                y: ext.origin.y + CGFloat(1.0 - r.y - r.height) * ext.height,
                width: CGFloat(r.width) * ext.width,
                height: CGFloat(r.height) * ext.height
            ).intersection(ext)
            if ciRect.width >= 4 && ciRect.height >= 4 {
                img = normalizeOrigin(img.cropped(to: ciRect))
            }
        }

        return img
    }

    private func applyPerspective(_ image: CIImage, horizontal: Double, vertical: Double) -> CIImage {
        let ext = image.extent
        let w = ext.width
        let h = ext.height
        let dx = CGFloat(horizontal) * w * 0.4
        let dy = CGFloat(vertical) * h * 0.4

        var topLeft = CGPoint(x: ext.minX, y: ext.maxY)
        var topRight = CGPoint(x: ext.maxX, y: ext.maxY)
        var bottomLeft = CGPoint(x: ext.minX, y: ext.minY)
        var bottomRight = CGPoint(x: ext.maxX, y: ext.minY)

        if dy > 0 {
            topLeft.x += dy
            topRight.x -= dy
        } else if dy < 0 {
            bottomLeft.x -= dy
            bottomRight.x += dy
        }

        if dx > 0 {
            topRight.y -= dx
            bottomRight.y += dx
        } else if dx < 0 {
            topLeft.y += dx
            bottomLeft.y -= dx
        }

        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = image
        filter.topLeft = topLeft
        filter.topRight = topRight
        filter.bottomLeft = bottomLeft
        filter.bottomRight = bottomRight
        return filter.outputImage ?? image
    }

    // MARK: - Stage 2: AI Subject Isolation & Portrait Bokeh

    private func applySubjectIsolation(
        _ image: CIImage,
        mask: CIImage,
        settings: SubjectIsolationSettings
    ) -> CIImage {
        let extent = image.extent
        let alignedMask: CIImage
        if mask.extent.size != extent.size {
            let sx = extent.width / max(1, mask.extent.width)
            let sy = extent.height / max(1, mask.extent.height)
            alignedMask = mask
                .transformed(by: CGAffineTransform(translationX: -mask.extent.origin.x, y: -mask.extent.origin.y))
                .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                .cropped(to: extent)
        } else {
            alignedMask = mask
        }

        switch settings.mode {
        case .off:
            return image

        case .transparentCutout:
            let clearBg = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: extent)
            let blend = CIFilter.blendWithMask()
            blend.inputImage = image
            blend.backgroundImage = clearBg
            blend.maskImage = alignedMask
            return blend.outputImage?.cropped(to: extent) ?? image

        case .portraitBokeh:
            let radius = Float(max(1.0, min(60.0, settings.blurRadius)))
            let blurredBg = image
                .clampedToExtent()
                .applyingGaussianBlur(sigma: Double(radius))
                .cropped(to: extent)
            let blend = CIFilter.blendWithMask()
            blend.inputImage = image
            blend.backgroundImage = blurredBg
            blend.maskImage = alignedMask
            return blend.outputImage?.cropped(to: extent) ?? image

        case .solidBackdrop:
            let c = settings.backdropColor
            let backdrop = CIImage(color: CIColor(red: c.red, green: c.green, blue: c.blue, alpha: c.alpha))
                .cropped(to: extent)
            let blend = CIFilter.blendWithMask()
            blend.inputImage = image
            blend.backgroundImage = backdrop
            blend.maskImage = alignedMask
            return blend.outputImage?.cropped(to: extent) ?? image

        case .monochromeBackdrop:
            let mono = CIFilter.colorControls()
            mono.inputImage = image
            mono.saturation = 0.0
            let bwBg = mono.outputImage?.cropped(to: extent) ?? image
            let blend = CIFilter.blendWithMask()
            blend.inputImage = image
            blend.backgroundImage = bwBg
            blend.maskImage = alignedMask
            return blend.outputImage?.cropped(to: extent) ?? image
        }
    }

    // MARK: - Stage 3: Light & Tone

    private func applyLightAndTone(_ input: CIImage, settings: EditSettings) -> CIImage {
        var img = input

        // Exposure (EV)
        if abs(settings.exposure) > 0.001 {
            let f = CIFilter.exposureAdjust()
            f.inputImage = img
            f.ev = Float(settings.exposure)
            img = f.outputImage ?? img
        }

        // Highlights & Shadows recovery
        if abs(settings.highlights) > 0.001 || abs(settings.shadows) > 0.001 {
            let f = CIFilter.highlightShadowAdjust()
            f.inputImage = img
            // CoreImage highlightAmount defaults to 1.0 (0 = pull down brights, 1 = normal)
            // Map our [-1, 1] user range gracefully
            f.highlightAmount = Float(max(0.0, min(1.4, 1.0 + settings.highlights * 0.7)))
            f.shadowAmount = Float(max(-1.0, min(1.0, settings.shadows)))
            img = f.outputImage ?? img
        }

        // Brightness, Contrast & Saturation base pass
        let needsColorControls = abs(settings.brightness) > 0.001
            || abs(settings.contrast - 1.0) > 0.001
            || abs(settings.saturation - 1.0) > 0.001
        if needsColorControls {
            let f = CIFilter.colorControls()
            f.inputImage = img
            f.brightness = Float(settings.brightness)
            f.contrast = Float(settings.contrast)
            f.saturation = Float(settings.saturation)
            img = f.outputImage ?? img
        }

        // Gamma
        if abs(settings.gamma - 1.0) > 0.001 {
            let f = CIFilter.gammaAdjust()
            f.inputImage = img
            // Invert gamma so moving slider right brightens midtones intuitively
            f.power = Float(max(0.25, min(3.0, 1.0 / max(0.25, settings.gamma))))
            img = f.outputImage ?? img
        }

        // Combined 5-Point Tone Curve + Blacks + Whites + Matte Film Fade
        let hasCurveMod = !settings.toneCurve.isLinear
            || abs(settings.blacks) > 0.001
            || abs(settings.whites) > 0.001
            || settings.fadeFilm > 0.001
        if hasCurveMod {
            let tc = settings.toneCurve
            let p0Y = max(0, min(0.45, tc.blacksY + settings.fadeFilm + settings.blacks * 0.14))
            let p1Y = max(0, min(0.75, tc.shadowsY + settings.blacks * 0.10 + settings.fadeFilm * 0.5))
            let p2Y = max(0.05, min(0.95, tc.midtonesY))
            let p3Y = max(0.25, min(1.0, tc.highlightsY + settings.whites * 0.10))
            let p4Y = max(0.55, min(1.0, tc.whitesY + settings.whites * 0.12))

            let f = CIFilter.toneCurve()
            f.inputImage = img
            f.point0 = CGPoint(x: 0.0, y: p0Y)
            f.point1 = CGPoint(x: 0.25, y: p1Y)
            f.point2 = CGPoint(x: 0.50, y: p2Y)
            f.point3 = CGPoint(x: 0.75, y: p3Y)
            f.point4 = CGPoint(x: 1.0, y: p4Y)
            img = f.outputImage ?? img
        }

        return img
    }

    // MARK: - Stage 4: Color Grading, 3-Way Wheels, Split Toning & 3D LUT

    private func applyColorGrading(_ input: CIImage, settings: EditSettings) -> CIImage {
        var img = input

        // Temperature & Tint
        if abs(settings.temperature - 6500.0) > 5.0 || abs(settings.tint) > 0.5 {
            let f = CIFilter.temperatureAndTint()
            f.inputImage = img
            f.neutral = CIVector(x: CGFloat(settings.temperature), y: CGFloat(settings.tint))
            f.targetNeutral = CIVector(x: 6500.0, y: 0.0)
            img = f.outputImage ?? img
        }

        // Vibrance
        if abs(settings.vibrance) > 0.001 {
            let f = CIFilter.vibrance()
            f.inputImage = img
            f.amount = Float(settings.vibrance)
            img = f.outputImage ?? img
        }

        // Hue Rotation
        if abs(settings.hueDegrees) > 0.1 {
            let f = CIFilter.hueAdjust()
            f.inputImage = img
            f.angle = Float(settings.hueDegrees * .pi / 180.0)
            img = f.outputImage ?? img
        }

        // 3-Way Cinema Color Wheels (Lift = Shadows bias, Gamma = Midtones quadratic curve, Gain = Highlights slope)
        if !settings.liftWheel.isZero || !settings.gammaWheel.isZero || !settings.gainWheel.isZero {
            img = applyColorWheels(
                img,
                lift: settings.liftWheel,
                gamma: settings.gammaWheel,
                gain: settings.gainWheel
            )
        }

        // Split Toning (Shadow hue tint + Highlight hue tint)
        if settings.splitShadowAmount > 0.005 || settings.splitHighlightAmount > 0.005 {
            img = applySplitToning(
                img,
                shadowHue: settings.splitShadowHue,
                shadowAmount: settings.splitShadowAmount,
                highlightHue: settings.splitHighlightHue,
                highlightAmount: settings.splitHighlightAmount
            )
        }

        // Monochrome mix
        if settings.monochromeAmount > 0.001 {
            let f = CIFilter.colorMonochrome()
            f.inputImage = img
            f.color = CIColor(red: 0.72, green: 0.72, blue: 0.72, alpha: 1.0)
            f.intensity = Float(min(1.0, max(0.0, settings.monochromeAmount)))
            img = f.outputImage ?? img
        }

        // Sepia mix
        if settings.sepiaAmount > 0.001 {
            let f = CIFilter.sepiaTone()
            f.inputImage = img
            f.intensity = Float(min(1.0, max(0.0, settings.sepiaAmount)))
            img = f.outputImage ?? img
        }

        // Custom .cube 3D LUT
        if let lutPath = settings.customLUTPath,
           !lutPath.isEmpty,
           settings.lutIntensity > 0.001 {
            let lutURL = URL(fileURLWithPath: lutPath)
            if let lut = try? CubeLUTParser.shared.loadCached(from: lutURL) {
                let cube = CIFilter.colorCubeWithColorSpace()
                cube.inputImage = img
                cube.cubeDimension = Float(lut.dimension)
                cube.cubeData = lut.rgbaData
                cube.colorSpace = srgbColorSpace
                if let lutOutput = cube.outputImage {
                    if settings.lutIntensity >= 0.999 {
                        img = lutOutput
                    } else {
                        img = blendImages(base: img, overlay: lutOutput, alpha: settings.lutIntensity)
                    }
                }
            }
        }

        return img
    }

    private func applyColorWheels(
        _ image: CIImage,
        lift: ColorWheelOffset,
        gamma: ColorWheelOffset,
        gain: ColorWheelOffset
    ) -> CIImage {
        let liftRGB = lift.rgbDelta
        let gammaRGB = gamma.rgbDelta
        let gainRGB = gain.rgbDelta

        // Per-channel quadratic polynomial: y = c0 + c1*x + c2*x^2
        // Lift shifts blacks (c0), Gain scales highlights (c1), Gamma bends midtones via x*(1-x) = x - x^2
        func coeffs(liftVal: Double, gammaVal: Double, gainVal: Double) -> CIVector {
            let l = liftVal * 0.14
            let g = gammaVal * 0.45
            let h = 1.0 + gainVal * 0.35
            let c0 = l
            let c1 = h + g
            let c2 = -g
            return CIVector(x: CGFloat(c0), y: CGFloat(c1), z: CGFloat(c2), w: 0)
        }

        let poly = CIFilter.colorPolynomial()
        poly.inputImage = image
        poly.redCoefficients = coeffs(
            liftVal: liftRGB.r + lift.luminance,
            gammaVal: gammaRGB.r + gamma.luminance,
            gainVal: gainRGB.r + gain.luminance
        )
        poly.greenCoefficients = coeffs(
            liftVal: liftRGB.g + lift.luminance,
            gammaVal: gammaRGB.g + gamma.luminance,
            gainVal: gainRGB.g + gain.luminance
        )
        poly.blueCoefficients = coeffs(
            liftVal: liftRGB.b + lift.luminance,
            gammaVal: gammaRGB.b + gamma.luminance,
            gainVal: gainRGB.b + gain.luminance
        )
        poly.alphaCoefficients = CIVector(x: 0, y: 1, z: 0, w: 0)
        return poly.outputImage ?? image
    }

    private func applySplitToning(
        _ image: CIImage,
        shadowHue: Double,
        shadowAmount: Double,
        highlightHue: Double,
        highlightAmount: Double
    ) -> CIImage {
        let extent = image.extent
        var result = image

        let luma = CIFilter.colorControls()
        luma.inputImage = image
        luma.saturation = 0
        guard let grayscale = luma.outputImage else { return image }

        if shadowAmount > 0.005 {
            let (r, g, b) = hsvToRGB(h: shadowHue, s: 0.78, v: 0.65)
            let shadowTint = CIImage(color: CIColor(red: r, green: g, blue: b, alpha: min(0.55, shadowAmount * 0.55)))
                .cropped(to: extent)
            let softLight = CIFilter.softLightBlendMode()
            softLight.inputImage = shadowTint
            softLight.backgroundImage = result
            if let tinted = softLight.outputImage {
                let invert = CIFilter.colorInvert()
                invert.inputImage = grayscale
                if let shadowMask = invert.outputImage {
                    let masked = CIFilter.blendWithMask()
                    masked.inputImage = tinted
                    masked.backgroundImage = result
                    masked.maskImage = shadowMask
                    result = masked.outputImage?.cropped(to: extent) ?? result
                }
            }
        }

        if highlightAmount > 0.005 {
            let (r, g, b) = hsvToRGB(h: highlightHue, s: 0.72, v: 0.92)
            let highlightTint = CIImage(color: CIColor(red: r, green: g, blue: b, alpha: min(0.55, highlightAmount * 0.55)))
                .cropped(to: extent)
            let softLight = CIFilter.softLightBlendMode()
            softLight.inputImage = highlightTint
            softLight.backgroundImage = result
            if let tinted = softLight.outputImage {
                let masked = CIFilter.blendWithMask()
                masked.inputImage = tinted
                masked.backgroundImage = result
                masked.maskImage = grayscale
                result = masked.outputImage?.cropped(to: extent) ?? result
            }
        }

        return result
    }

    // MARK: - Stage 5: Detail, Optics & Finishing

    private func applyDetailAndOptics(_ input: CIImage, settings: EditSettings) -> CIImage {
        var img = input
        let extent = img.extent

        // Noise Reduction
        if settings.noiseReduction > 0.001 {
            let f = CIFilter.noiseReduction()
            f.inputImage = img
            f.noiseLevel = Float(settings.noiseReduction * 0.08)
            f.sharpness = Float(max(0.2, 0.5 - settings.noiseReduction * 0.25))
            img = f.outputImage?.cropped(to: extent) ?? img
        }

        // Dehaze (local atmospheric contrast + subtle saturation lift)
        if abs(settings.dehaze) > 0.001 {
            let f = CIFilter.colorControls()
            f.inputImage = img
            f.contrast = Float(1.0 + settings.dehaze * 0.28)
            f.saturation = Float(1.0 + settings.dehaze * 0.16)
            f.brightness = Float(-settings.dehaze * 0.04)
            img = f.outputImage ?? img
        }

        // Clarity (mid-radius local micro-contrast via UnsharpMask)
        if abs(settings.clarity) > 0.005 {
            if settings.clarity > 0 {
                let f = CIFilter.unsharpMask()
                f.inputImage = img
                f.radius = 12.0
                f.intensity = Float(settings.clarity * 0.75)
                img = f.outputImage?.cropped(to: extent) ?? img
            } else {
                // Negative clarity = dreamy skin softening
                let soft = img.clampedToExtent().applyingGaussianBlur(sigma: 4.5).cropped(to: extent)
                img = blendImages(base: img, overlay: soft, alpha: abs(settings.clarity) * 0.45)
            }
        }

        // Sharpen Luminance
        if settings.sharpen > 0.001 {
            let f = CIFilter.sharpenLuminance()
            f.inputImage = img
            f.sharpness = Float(settings.sharpen * 1.1)
            f.radius = 1.6
            img = f.outputImage?.cropped(to: extent) ?? img
        }

        // Bloom / Cinema Halation
        if settings.bloomIntensity > 0.001 {
            let f = CIFilter.bloom()
            f.inputImage = img
            f.intensity = Float(settings.bloomIntensity * 0.9)
            f.radius = Float(max(8.0, min(extent.width, extent.height) * 0.015))
            img = f.outputImage?.cropped(to: extent) ?? img
        }

        // Gaussian Blur
        if settings.gaussianBlur > 0.05 {
            img = img
                .clampedToExtent()
                .applyingGaussianBlur(sigma: settings.gaussianBlur)
                .cropped(to: extent)
        }

        // Procedural Analog Film Grain
        if settings.filmGrain > 0.005 {
            if let noise = CIFilter.randomGenerator().outputImage {
                let monoNoise = CIFilter.colorMatrix()
                monoNoise.inputImage = noise
                monoNoise.rVector = CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0)
                monoNoise.gVector = CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0)
                monoNoise.bVector = CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0)
                monoNoise.aVector = CIVector(x: 0, y: 0, z: 0, w: CGFloat(settings.filmGrain * 0.24))

                if let grain = monoNoise.outputImage?.cropped(to: extent) {
                    let blend = CIFilter.softLightBlendMode()
                    blend.inputImage = grain
                    blend.backgroundImage = img
                    img = blend.outputImage?.cropped(to: extent) ?? img
                }
            }
        }

        // Vignette
        if abs(settings.vignetteIntensity) > 0.005 {
            let f = CIFilter.vignette()
            f.inputImage = img
            f.intensity = Float(settings.vignetteIntensity * 1.8)
            f.radius = Float(settings.vignetteRadius)
            img = f.outputImage?.cropped(to: extent) ?? img
        }

        return img
    }

    // MARK: - Stage 5b: Frame-Specific & Regional Edits (Blur, Mosaic, Local Color, Redact)

    private func applyRegionEdits(_ input: CIImage, regions: [RegionEditLayer]) -> CIImage {
        let extent = input.extent.integral
        let width = Int(extent.width)
        let height = Int(extent.height)
        guard width > 0, height > 0 else { return input }

        var result = input

        for region in regions {
            guard region.opacity > 0.005 else { continue }
            guard let mask = makeRegionMask(region: region, targetExtent: extent) else { continue }

            let modified: CIImage
            switch region.effect {
            case .gaussianBlur:
                modified = result
                    .clampedToExtent()
                    .applyingGaussianBlur(sigma: max(1.0, region.blurRadius))
                    .cropped(to: extent)

            case .pixelateMosaic:
                let pix = CIFilter.pixellate()
                pix.inputImage = result
                pix.scale = Float(max(4.0, region.mosaicScale))
                modified = pix.outputImage?.cropped(to: extent) ?? result

            case .colorAdjust:
                var local = result
                if abs(region.exposure) > 0.001 {
                    let exp = CIFilter.exposureAdjust()
                    exp.inputImage = local
                    exp.ev = Float(region.exposure)
                    local = exp.outputImage ?? local
                }
                if abs(region.brightness) > 0.001 || abs(region.contrast - 1.0) > 0.001 || abs(region.saturation - 1.0) > 0.001 {
                    let cc = CIFilter.colorControls()
                    cc.inputImage = local
                    cc.brightness = Float(region.brightness)
                    cc.contrast = Float(region.contrast)
                    cc.saturation = Float(region.saturation)
                    local = cc.outputImage ?? local
                }
                if abs(region.temperature - 6500.0) > 5.0 {
                    let wb = CIFilter.temperatureAndTint()
                    wb.inputImage = local
                    wb.neutral = CIVector(x: CGFloat(region.temperature), y: 0)
                    wb.targetNeutral = CIVector(x: 6500.0, y: 0)
                    local = wb.outputImage ?? local
                }
                modified = local.cropped(to: extent)

            case .solidRedact:
                let c = region.redactColor
                modified = CIImage(color: CIColor(red: c.red, green: c.green, blue: c.blue, alpha: c.alpha))
                    .cropped(to: extent)

            case .invert:
                let inv = CIFilter.colorInvert()
                inv.inputImage = result
                modified = inv.outputImage?.cropped(to: extent) ?? result
            }

            let blend = CIFilter.blendWithMask()
            blend.inputImage = modified
            blend.backgroundImage = result
            blend.maskImage = mask
            result = blend.outputImage?.cropped(to: extent) ?? result
        }

        return result
    }

    private func makeRegionMask(region: RegionEditLayer, targetExtent: CGRect) -> CIImage? {
        let maxMaskEdge: CGFloat = 960
        let longest = max(targetExtent.width, targetExtent.height)
        let scale = min(1.0, maxMaskEdge / max(1, longest))
        let mw = max(16, Int((targetExtent.width * scale).rounded()))
        let mh = max(16, Int((targetExtent.height * scale).rounded()))

        guard let ctx = CGContext(
            data: nil,
            width: mw,
            height: mh,
            bitsPerComponent: 8,
            bytesPerRow: mw * 4,
            space: srgbColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Black background = untouched outside region
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: mw, height: mh))

        // White region (flip Y from top-left UI normalized rect to bottom-left CoreGraphics coords)
        let r = region.rect.clamped()
        let rect = CGRect(
            x: CGFloat(r.x) * CGFloat(mw),
            y: CGFloat(1.0 - r.y - r.height) * CGFloat(mh),
            width: max(2, CGFloat(r.width) * CGFloat(mw)),
            height: max(2, CGFloat(r.height) * CGFloat(mh))
        )

        let intensity = CGFloat(max(0, min(1, region.opacity)))
        ctx.setFillColor(CGColor(srgbRed: intensity, green: intensity, blue: intensity, alpha: 1))
        switch region.shape {
        case .rectangle:
            ctx.fill(rect)
        case .ellipse:
            ctx.fillEllipse(in: rect)
        }

        guard let cg = ctx.makeImage() else { return nil }
        var mask = CIImage(cgImage: cg)

        if region.feather > 0.002 {
            let featherSigma = Double(region.feather) * Double(min(rect.width, rect.height)) * 0.45
            if featherSigma > 0.4 {
                mask = mask
                    .clampedToExtent()
                    .applyingGaussianBlur(sigma: featherSigma)
                    .cropped(to: CGRect(x: 0, y: 0, width: mw, height: mh))
            }
        }

        if CGFloat(mw) != targetExtent.width || CGFloat(mh) != targetExtent.height {
            let sx = targetExtent.width / CGFloat(mw)
            let sy = targetExtent.height / CGFloat(mh)
            mask = mask
                .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                .transformed(by: CGAffineTransform(translationX: targetExtent.origin.x, y: targetExtent.origin.y))
                .cropped(to: targetExtent)
        } else if targetExtent.origin != .zero {
            mask = mask.transformed(by: CGAffineTransform(translationX: targetExtent.origin.x, y: targetExtent.origin.y))
        }

        return mask
    }

    // MARK: - Stage 6: Freehand Drawing, Blur Brush & Mosaic Censor Strokes

    private func applyDrawingStrokes(_ input: CIImage, strokes: [DrawingStroke]) -> CIImage {
        let extent = input.extent.integral
        let width = Int(extent.width)
        let height = Int(extent.height)
        guard width > 0, height > 0 else { return input }

        var result = input

        // 1. Handle Blur Brush strokes using Gaussian Blur + Mask
        let blurStrokes = strokes.filter { $0.style == .blurBrush && !$0.points.isEmpty }
        if !blurStrokes.isEmpty, let maskImg = rasterizeStrokeMask(width: width, height: height, strokes: blurStrokes) {
            let blurred = result
                .clampedToExtent()
                .applyingGaussianBlur(sigma: max(12.0, Double(min(extent.width, extent.height)) * 0.02))
                .cropped(to: extent)
            let blend = CIFilter.blendWithMask()
            blend.inputImage = blurred
            blend.backgroundImage = result
            blend.maskImage = maskImg
            result = blend.outputImage?.cropped(to: extent) ?? result
        }

        // 2. Handle Mosaic Censor strokes using CIPixellate + Mask
        let mosaicStrokes = strokes.filter { $0.style == .mosaicCensor && !$0.points.isEmpty }
        if !mosaicStrokes.isEmpty, let maskImg = rasterizeStrokeMask(width: width, height: height, strokes: mosaicStrokes) {
            let pix = CIFilter.pixellate()
            pix.inputImage = result
            pix.scale = Float(max(12.0, min(extent.width, extent.height) * 0.025))
            if let pixelated = pix.outputImage?.cropped(to: extent) {
                let blend = CIFilter.blendWithMask()
                blend.inputImage = pixelated
                blend.backgroundImage = result
                blend.maskImage = maskImg
                result = blend.outputImage?.cropped(to: extent) ?? result
            }
        }

        // 3. Handle Pen & Highlighter strokes
        let paintStrokes = strokes.filter { $0.style != .mosaicCensor && $0.style != .blurBrush && !$0.points.isEmpty }
        if !paintStrokes.isEmpty, let overlay = rasterizePaintStrokes(width: width, height: height, strokes: paintStrokes) {
            result = overlay.composited(over: result).cropped(to: extent)
        }

        return result
    }

    private func rasterizeStrokeMask(width: Int, height: Int, strokes: [DrawingStroke]) -> CIImage? {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: srgbColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let shortEdge = CGFloat(min(width, height))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))

        for stroke in strokes {
            ctx.setLineWidth(max(8, CGFloat(stroke.widthRatio) * shortEdge * 2.2))
            drawPath(in: ctx, points: stroke.points, width: CGFloat(width), height: CGFloat(height))
        }

        guard let cg = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cg)
    }

    private func rasterizePaintStrokes(width: Int, height: Int, strokes: [DrawingStroke]) -> CIImage? {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: srgbColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let shortEdge = CGFloat(min(width, height))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for stroke in strokes {
            let alpha = stroke.style == .highlighter ? min(0.45, stroke.opacity) : stroke.opacity
            let c = stroke.color
            ctx.setStrokeColor(CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: alpha))
            let widthMult: CGFloat = stroke.style == .highlighter ? 2.4 : 1.0
            ctx.setLineWidth(max(2, CGFloat(stroke.widthRatio) * shortEdge * widthMult))
            drawPath(in: ctx, points: stroke.points, width: CGFloat(width), height: CGFloat(height))
        }

        guard let cg = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cg)
    }

    private func drawPath(in ctx: CGContext, points: [NormalizedPoint], width: CGFloat, height: CGFloat) {
        guard let first = points.first else { return }
        // Flip Y from UI top-left origin to CoreGraphics bottom-left origin
        let start = CGPoint(x: CGFloat(first.x) * width, y: (1.0 - CGFloat(first.y)) * height)
        ctx.beginPath()
        ctx.move(to: start)
        if points.count == 1 {
            ctx.addLine(to: CGPoint(x: start.x + 0.5, y: start.y + 0.5))
        } else {
            for pt in points.dropFirst() {
                ctx.addLine(to: CGPoint(x: CGFloat(pt.x) * width, y: (1.0 - CGFloat(pt.y)) * height))
            }
        }
        ctx.strokePath()
    }

    // MARK: - Stage 7: Text, Titles & Watermark Overlays

    private func applyTextOverlays(_ input: CIImage, overlays: [TextOverlayItem]) -> CIImage {
        let extent = input.extent.integral
        let width = Int(extent.width)
        let height = Int(extent.height)
        guard width > 0, height > 0 else { return input }

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: srgbColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return input }

        let scaleFactor = CGFloat(height) / 1080.0

        for item in overlays where !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(max(0, min(1, item.opacity))))

            let fontSize = max(10, CGFloat(item.fontSize) * scaleFactor)
            let baseFont = CTFontCreateWithName(item.fontName as CFString, fontSize, nil)
            let font: CTFont
            if item.isBold,
               let boldFont = CTFontCreateCopyWithSymbolicTraits(baseFont, fontSize, nil, .boldTrait, .boldTrait) {
                font = boldFont
            } else {
                font = baseFont
            }

            let attrs: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): item.textColor.cgColor
            ]
            let attrStr = NSAttributedString(string: item.text, attributes: attrs)
            let line = CTLineCreateWithAttributedString(attrStr)
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let textW = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            let textH = ascent + descent

            let centerX = CGFloat(item.positionX) * CGFloat(width)
            let centerY = (1.0 - CGFloat(item.positionY)) * CGFloat(height)

            ctx.translateBy(x: centerX, y: centerY)
            if abs(item.rotationDegrees) > 0.05 {
                ctx.rotate(by: CGFloat(-item.rotationDegrees) * .pi / 180.0)
            }

            if item.hasBackground {
                let padX = fontSize * 0.45
                let padY = fontSize * 0.25
                let pillRect = CGRect(
                    x: -textW / 2 - padX,
                    y: -textH / 2 - padY,
                    width: textW + padX * 2,
                    height: textH + padY * 2
                )
                let path = CGPath(roundedRect: pillRect, cornerWidth: fontSize * 0.25, cornerHeight: fontSize * 0.25, transform: nil)
                ctx.setFillColor(item.backgroundColor.cgColor)
                ctx.addPath(path)
                ctx.fillPath()
            }

            if item.hasShadow {
                ctx.setShadow(
                    offset: CGSize(width: 0, height: -max(2, fontSize * 0.06)),
                    blur: max(4, fontSize * 0.14),
                    color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.72)
                )
            }

            ctx.textPosition = CGPoint(x: -textW / 2, y: -textH / 2 + descent)
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }

        guard let cg = ctx.makeImage() else { return input }
        let overlay = CIImage(cgImage: cg)
        return overlay.composited(over: input).cropped(to: extent)
    }

    // MARK: - Helpers

    private func normalizeOrigin(_ img: CIImage) -> CIImage {
        let ext = img.extent
        guard ext.origin != .zero, ext.origin.x.isFinite, ext.origin.y.isFinite else { return img }
        return img.transformed(by: CGAffineTransform(translationX: -ext.origin.x, y: -ext.origin.y))
    }

    private func blendImages(base: CIImage, overlay: CIImage, alpha: Double) -> CIImage {
        let clamped = CGFloat(max(0, min(1, alpha)))
        let alphaFilter = CIFilter.colorMatrix()
        alphaFilter.inputImage = overlay
        alphaFilter.aVector = CIVector(x: 0, y: 0, z: 0, w: clamped)
        guard let faded = alphaFilter.outputImage else { return base }
        return faded.composited(over: base).cropped(to: base.extent)
    }

    private func hsvToRGB(h: Double, s: Double, v: Double) -> (Double, Double, Double) {
        let hue = ((h.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        let c = v * s
        let x = c * (1 - abs((hue / 60.0).truncatingRemainder(dividingBy: 2) - 1))
        let m = v - c
        let (r1, g1, b1): (Double, Double, Double)
        switch hue {
        case 0..<60: (r1, g1, b1) = (c, x, 0)
        case 60..<120: (r1, g1, b1) = (x, c, 0)
        case 120..<180: (r1, g1, b1) = (0, c, x)
        case 180..<240: (r1, g1, b1) = (0, x, c)
        case 240..<300: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        return (r1 + m, g1 + m, b1 + m)
    }
}
