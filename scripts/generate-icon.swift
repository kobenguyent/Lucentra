#!/usr/bin/env swift
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Procedural 1024x1024 macOS Studio App Icon Generator for Lucentra
// Renders a dark obsidian squircle with a 6-blade cinema aperture lens & warm-to-cyan optical prism glow.

let outputDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let iconsetURL = URL(fileURLWithPath: outputDir).appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func renderIcon(size: Int) -> CGImage? {
    let s = CGFloat(size)
    let cs = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * 0.08
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // Outer subtle drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.04, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.45))
    ctx.addPath(cardPath)
    ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.065, blue: 0.09, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip inside macOS squircle card
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    // Deep studio obsidian radial backdrop
    let bgColors = [
        CGColor(srgbRed: 0.14, green: 0.15, blue: 0.22, alpha: 1),
        CGColor(srgbRed: 0.07, green: 0.075, blue: 0.11, alpha: 1),
        CGColor(srgbRed: 0.035, green: 0.04, blue: 0.06, alpha: 1)
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawRadialGradient(
            bgGrad,
            startCenter: CGPoint(x: s * 0.35, y: s * 0.72),
            startRadius: s * 0.02,
            endCenter: CGPoint(x: s * 0.5, y: s * 0.5),
            endRadius: s * 0.62,
            options: [.drawsAfterEndLocation]
        )
    }

    let center = CGPoint(x: s * 0.5, y: s * 0.5)

    // Optical warm amber + electric cyan aura glow
    let auraColors = [
        CGColor(srgbRed: 1.0, green: 0.58, blue: 0.18, alpha: 0.42),
        CGColor(srgbRed: 0.92, green: 0.24, blue: 0.52, alpha: 0.24),
        CGColor(srgbRed: 0.12, green: 0.78, blue: 0.94, alpha: 0.0)
    ] as CFArray
    if let aura = CGGradient(colorsSpace: cs, colors: auraColors, locations: [0.0, 0.48, 1.0]) {
        ctx.drawRadialGradient(aura, startCenter: center, startRadius: s * 0.04, endCenter: center, endRadius: s * 0.42, options: [])
    }

    // Outer metallic lens barrel ring
    let outerRadius = s * 0.32
    let ringRect = CGRect(x: center.x - outerRadius, y: center.y - outerRadius, width: outerRadius * 2, height: outerRadius * 2)
    ctx.setLineWidth(s * 0.028)
    let ringColors = [
        CGColor(srgbRed: 0.98, green: 0.68, blue: 0.26, alpha: 1),
        CGColor(srgbRed: 0.92, green: 0.28, blue: 0.56, alpha: 1),
        CGColor(srgbRed: 0.18, green: 0.80, blue: 0.96, alpha: 1)
    ] as CFArray
    ctx.saveGState()
    ctx.addEllipse(in: ringRect)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    if let ringGrad = CGGradient(colorsSpace: cs, colors: ringColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawLinearGradient(
            ringGrad,
            start: CGPoint(x: ringRect.minX, y: ringRect.maxY),
            end: CGPoint(x: ringRect.maxX, y: ringRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // 6-Blade Prismatic Aperture Iris
    let bladeCount = 6
    let bladeOuter = s * 0.265
    let bladeInner = s * 0.095
    let palette: [(CGFloat, CGFloat, CGFloat)] = [
        (0.99, 0.64, 0.18),
        (0.96, 0.36, 0.34),
        (0.84, 0.24, 0.64),
        (0.42, 0.38, 0.94),
        (0.14, 0.72, 0.96),
        (0.24, 0.86, 0.68)
    ]

    for i in 0..<bladeCount {
        let a0 = CGFloat(i) * (.pi * 2.0 / CGFloat(bladeCount)) + .pi / 6.0
        let a1 = a0 + (.pi * 2.0 / CGFloat(bladeCount)) * 0.72
        let aMid = a0 + (.pi * 2.0 / CGFloat(bladeCount)) * 0.36

        let pInner0 = CGPoint(x: center.x + cos(a0) * bladeInner, y: center.y + sin(a0) * bladeInner)
        let pOuter0 = CGPoint(x: center.x + cos(a0 + 0.14) * bladeOuter, y: center.y + sin(a0 + 0.14) * bladeOuter)
        let pOuter1 = CGPoint(x: center.x + cos(a1) * bladeOuter, y: center.y + sin(a1) * bladeOuter)
        let pInner1 = CGPoint(x: center.x + cos(aMid + 0.34) * (bladeInner * 1.16), y: center.y + sin(aMid + 0.34) * (bladeInner * 1.16))

        let bladePath = CGMutablePath()
        bladePath.move(to: pInner0)
        bladePath.addLine(to: pOuter0)
        bladePath.addLine(to: pOuter1)
        bladePath.addLine(to: pInner1)
        bladePath.closeSubpath()

        let c = palette[i % palette.count]
        ctx.saveGState()
        ctx.addPath(bladePath)
        ctx.clip()
        let bColors = [
            CGColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 0.95),
            CGColor(srgbRed: c.0 * 0.42, green: c.1 * 0.42, blue: c.2 * 0.52, alpha: 0.92)
        ] as CFArray
        if let bGrad = CGGradient(colorsSpace: cs, colors: bColors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(bGrad, start: pInner0, end: pOuter1, options: [])
        }
        ctx.restoreGState()

        ctx.addPath(bladePath)
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.25))
        ctx.setLineWidth(max(1.0, s * 0.004))
        ctx.strokePath()
    }

    // Center dark glass pupil + specular lens reflection dot
    let pupilR = s * 0.088
    let pupilRect = CGRect(x: center.x - pupilR, y: center.y - pupilR, width: pupilR * 2, height: pupilR * 2)
    ctx.setFillColor(CGColor(srgbRed: 0.04, green: 0.045, blue: 0.07, alpha: 1))
    ctx.fillEllipse(in: pupilRect)

    let glintR = s * 0.026
    let glintRect = CGRect(x: center.x - pupilR * 0.45, y: center.y + pupilR * 0.12, width: glintR * 2, height: glintR * 2)
    ctx.setFillColor(CGColor(srgbRed: 1, green: 0.98, blue: 0.92, alpha: 0.88))
    ctx.fillEllipse(in: glintRect)

    // Subtle glass top bevel highlight
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.18))
    ctx.setLineWidth(max(1.5, s * 0.008))
    ctx.strokePath()

    ctx.restoreGState()
    return ctx.makeImage()
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in specs {
    guard let img = renderIcon(size: px) else {
        fputs("Failed to render \(filename)\n", stderr)
        exit(1)
    }
    let outURL = iconsetURL.appendingPathComponent(filename)
    guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fputs("Failed to create PNG destination for \(filename)\n", stderr)
        exit(1)
    }
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}

print("Generated iconset at \(iconsetURL.path)")
