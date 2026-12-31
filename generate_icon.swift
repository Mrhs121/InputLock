import AppKit
import CoreGraphics

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output-png-path>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let size: CGFloat = 1024

// Create 1024x1024 RGBA bitmap context (32-bit, non-scaled 1px = 1pt)
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Failed to create bitmap representation\n", stderr)
    exit(1)
}

guard let nsContext = NSGraphicsContext(bitmapImageRep: rep) else {
    fputs("Failed to create graphics context\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = nsContext
let ctx = nsContext.cgContext

// Use flipped-free bottom-left coordinate system (standard CoreGraphics)
ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)

let colorSpace = CGColorSpaceCreateDeviceRGB()

// MARK: - 1. macOS Squircle Background with Shadow
let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let iconCornerRadius: CGFloat = 185
let squirclePath = CGPath(roundedRect: iconRect, cornerWidth: iconCornerRadius, cornerHeight: iconCornerRadius, transform: nil)

// Soft outer drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 38, color: CGColor(red: 0.04, green: 0.08, blue: 0.22, alpha: 0.36))
ctx.addPath(squirclePath)
ctx.setFillColor(CGColor(red: 0.14, green: 0.23, blue: 0.62, alpha: 1.0))
ctx.fillPath()
ctx.restoreGState()

// Clip to squircle for rich layered background
ctx.saveGState()
ctx.addPath(squirclePath)
ctx.clip()

// Base diagonal gradient: bright azure-blue top-left -> deep royal indigo bottom-right
let bgColors = [
    CGColor(red: 0.22, green: 0.56, blue: 0.99, alpha: 1.0), // #388FFC
    CGColor(red: 0.21, green: 0.36, blue: 0.92, alpha: 1.0), // #365CEB
    CGColor(red: 0.16, green: 0.19, blue: 0.58, alpha: 1.0)  // #293094
] as CFArray
let bgLocations: [CGFloat] = [0.0, 0.52, 1.0]
if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: bgLocations) {
    ctx.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: iconRect.minX, y: iconRect.maxY),
        end: CGPoint(x: iconRect.maxX, y: iconRect.minY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
}

// Subtle radial ambient glow behind center-left keycap
let glowColors = [
    CGColor(red: 0.55, green: 0.84, blue: 1.0, alpha: 0.38),
    CGColor(red: 0.35, green: 0.65, blue: 1.0, alpha: 0.0)
] as CFArray
if let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
    ctx.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: 420, y: 630),
        startRadius: 20,
        endCenter: CGPoint(x: 420, y: 630),
        endRadius: 460,
        options: []
    )
}

// Subtle inner bottom-right warm reflection for harmony with amber lock badge
let warmGlowColors = [
    CGColor(red: 1.0, green: 0.62, blue: 0.18, alpha: 0.22),
    CGColor(red: 1.0, green: 0.62, blue: 0.18, alpha: 0.0)
] as CFArray
if let warmGrad = CGGradient(colorsSpace: colorSpace, colors: warmGlowColors, locations: [0.0, 1.0]) {
    ctx.drawRadialGradient(
        warmGrad,
        startCenter: CGPoint(x: 720, y: 310),
        startRadius: 10,
        endCenter: CGPoint(x: 720, y: 310),
        endRadius: 340,
        options: []
    )
}

// Crisp subtle inner rim border
ctx.addPath(squirclePath)
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
ctx.setLineWidth(6)
ctx.strokePath()

ctx.restoreGState()

// MARK: - 2. 3D Sculpted Keycap Motif
let keyOuter = CGRect(x: 222, y: 278, width: 516, height: 492)
let keyOuterRadius: CGFloat = 108
let keyOuterPath = CGPath(roundedRect: keyOuter, cornerWidth: keyOuterRadius, cornerHeight: keyOuterRadius, transform: nil)

// Keycap drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 34, color: CGColor(red: 0.06, green: 0.10, blue: 0.30, alpha: 0.42))
ctx.addPath(keyOuterPath)
ctx.setFillColor(CGColor(red: 0.78, green: 0.84, blue: 0.96, alpha: 1.0))
ctx.fillPath()
ctx.restoreGState()

// Keycap base skirt (3D depth)
ctx.saveGState()
ctx.addPath(keyOuterPath)
ctx.clip()
let baseColors = [
    CGColor(red: 0.88, green: 0.92, blue: 0.98, alpha: 1.0),
    CGColor(red: 0.69, green: 0.77, blue: 0.93, alpha: 1.0)
] as CFArray
if let baseGrad = CGGradient(colorsSpace: colorSpace, colors: baseColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(
        baseGrad,
        start: CGPoint(x: keyOuter.midX, y: keyOuter.maxY),
        end: CGPoint(x: keyOuter.midX, y: keyOuter.minY),
        options: []
    )
}
ctx.restoreGState()

// Keycap top raised surface
let keyTop = CGRect(x: 254, y: 340, width: 452, height: 400)
let keyTopRadius: CGFloat = 82
let keyTopPath = CGPath(roundedRect: keyTop, cornerWidth: keyTopRadius, cornerHeight: keyTopRadius, transform: nil)

ctx.saveGState()
ctx.addPath(keyTopPath)
ctx.clip()
let topColors = [
    CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),
    CGColor(red: 0.93, green: 0.96, blue: 1.0, alpha: 1.0)
] as CFArray
if let topGrad = CGGradient(colorsSpace: colorSpace, colors: topColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(
        topGrad,
        start: CGPoint(x: keyTop.midX, y: keyTop.maxY),
        end: CGPoint(x: keyTop.midX, y: keyTop.minY),
        options: []
    )
}
ctx.restoreGState()

// Subtle top bevel stroke on keycap face
ctx.saveGState()
ctx.addPath(keyTopPath)
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
ctx.setLineWidth(4)
ctx.strokePath()
ctx.restoreGState()

// MARK: - 3. Input Method Glyph ("中" + subtle "A" pill)
let glyphColor = NSColor(red: 0.14, green: 0.24, blue: 0.62, alpha: 1.0)

// Large clean "A" on top-right? Better: bold centered-left "文" or "中" that reads unmistakably as IME.
// Let's draw a crisp bold "中" centered inside the keycap face.
let mainFont = NSFont(name: "PingFangSC-Semibold", size: 230)
    ?? NSFont.systemFont(ofSize: 230, weight: .bold)
let mainAttrs: [NSAttributedString.Key: Any] = [
    .font: mainFont,
    .foregroundColor: glyphColor
]
let mainText = NSAttributedString(string: "中", attributes: mainAttrs)
let mainSize = mainText.size()
let mainOrigin = CGPoint(
    x: keyTop.midX - mainSize.width / 2 - 22,
    y: keyTop.midY - mainSize.height / 2 + 12
)
mainText.draw(at: mainOrigin)

// Small secondary "A" badge in the upper-right area of the keycap to signal dual-language input method
let subFont = NSFont.systemFont(ofSize: 78, weight: .bold)
let subAttrs: [NSAttributedString.Key: Any] = [
    .font: subFont,
    .foregroundColor: NSColor(red: 0.24, green: 0.45, blue: 0.92, alpha: 0.72)
]
let subText = NSAttributedString(string: "A", attributes: subAttrs)
let subOrigin = CGPoint(
    x: keyTop.maxX - 102,
    y: keyTop.maxY - 118
)
subText.draw(at: subOrigin)

// MARK: - 4. Vibrant Amber/Orange Lock Badge (Bottom-Right)
let badgeCenter = CGPoint(x: 696, y: 312)
let badgeRadius: CGFloat = 152
let badgeRect = CGRect(
    x: badgeCenter.x - badgeRadius,
    y: badgeCenter.y - badgeRadius,
    width: badgeRadius * 2,
    height: badgeRadius * 2
)
let badgePath = CGPath(ellipseIn: badgeRect, transform: nil)

// White cutout ring around badge for strong separation
let ringRadius = badgeRadius + 22
let ringRect = CGRect(
    x: badgeCenter.x - ringRadius,
    y: badgeCenter.y - ringRadius,
    width: ringRadius * 2,
    height: ringRadius * 2
)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(red: 0.05, green: 0.09, blue: 0.28, alpha: 0.35))
ctx.addPath(CGPath(ellipseIn: ringRect, transform: nil))
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1.0))
ctx.fillPath()
ctx.restoreGState()

// Badge gradient fill: golden amber -> rich orange
ctx.saveGState()
ctx.addPath(badgePath)
ctx.clip()
let badgeColors = [
    CGColor(red: 1.0, green: 0.76, blue: 0.20, alpha: 1.0), // #FFC233
    CGColor(red: 0.98, green: 0.45, blue: 0.12, alpha: 1.0)  // #FA731F
] as CFArray
if let badgeGrad = CGGradient(colorsSpace: colorSpace, colors: badgeColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(
        badgeGrad,
        start: CGPoint(x: badgeRect.minX, y: badgeRect.maxY),
        end: CGPoint(x: badgeRect.maxX, y: badgeRect.minY),
        options: []
    )
}
ctx.restoreGState()

// Crisp Padlock Icon inside the badge
let lockWhite = CGColor(red: 1, green: 1, blue: 1, alpha: 1.0)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 8, color: CGColor(red: 0.55, green: 0.20, blue: 0.0, alpha: 0.28))

// Shackle (U-shaped arch)
let shackleRadius: CGFloat = 46
let shackleCenterY = badgeCenter.y + 34
let shacklePath = CGMutablePath()
shacklePath.move(to: CGPoint(x: badgeCenter.x - shackleRadius, y: shackleCenterY - 22))
shacklePath.addLine(to: CGPoint(x: badgeCenter.x - shackleRadius, y: shackleCenterY))
shacklePath.addArc(
    center: CGPoint(x: badgeCenter.x, y: shackleCenterY),
    radius: shackleRadius,
    startAngle: .pi,
    endAngle: 0,
    clockwise: true
)
shacklePath.addLine(to: CGPoint(x: badgeCenter.x + shackleRadius, y: shackleCenterY - 22))
ctx.addPath(shacklePath)
ctx.setStrokeColor(lockWhite)
ctx.setLineWidth(24)
ctx.setLineCap(.round)
ctx.strokePath()

// Lock body
let bodyWidth: CGFloat = 148
let bodyHeight: CGFloat = 114
let bodyRect = CGRect(
    x: badgeCenter.x - bodyWidth / 2,
    y: badgeCenter.y - 84,
    width: bodyWidth,
    height: bodyHeight
)
let bodyPath = CGPath(roundedRect: bodyRect, cornerWidth: 26, cornerHeight: 26, transform: nil)
ctx.addPath(bodyPath)
ctx.setFillColor(lockWhite)
ctx.fillPath()

ctx.restoreGState()

// Keyhole carved in amber-orange
let keyholeColor = CGColor(red: 0.96, green: 0.45, blue: 0.12, alpha: 1.0)
ctx.saveGState()
let holeCenter = CGPoint(x: badgeCenter.x, y: bodyRect.midY + 10)
ctx.setFillColor(keyholeColor)
ctx.addEllipse(in: CGRect(x: holeCenter.x - 14, y: holeCenter.y - 14, width: 28, height: 28))
ctx.fillPath()
let slotRect = CGRect(x: holeCenter.x - 8, y: holeCenter.y - 36, width: 16, height: 30)
ctx.addPath(CGPath(roundedRect: slotRect, cornerWidth: 6, cornerHeight: 6, transform: nil))
ctx.fillPath()
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()

// Write PNG
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outputURL)
print("Generated icon: \(outputPath)")
