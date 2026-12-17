// Draws the app icon and writes Resources/AppIcon.icns.
// Run from the project root: swift scripts/generate-icon.swift
//
// The glyph is drawn by hand because the SF Symbols license does not allow symbols in app icons.
import AppKit

let canvas: CGFloat = 1024

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func linearGradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
}

/// Draws the icon into a context whose coordinate space is `canvas` points square, origin bottom-left.
func drawIcon(in context: CGContext) {
    // macOS icon grid: an 824 pt tile centred on the 1024 pt canvas, leaving room for the shadow.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, alpha: 0.35))
    context.addPath(tilePath)
    context.setFillColor(color(0x161B22))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    context.drawLinearGradient(
        linearGradient([color(0x373E47), color(0x161B22)]),
        start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: []
    )
    context.restoreGState()

    // Pull-request glyph: a source branch on the left, the target branch on the right merging back via the arrow.
    let glyph = CGMutablePath()
    let radius: CGFloat = 66
    let left: CGFloat = 370
    let right: CGFloat = 654
    let top: CGFloat = 690
    let bottom: CGFloat = 334

    glyph.addEllipse(in: CGRect(x: left - radius, y: top - radius, width: radius * 2, height: radius * 2))
    glyph.addEllipse(in: CGRect(x: left - radius, y: bottom - radius, width: radius * 2, height: radius * 2))
    glyph.addEllipse(in: CGRect(x: right - radius, y: bottom - radius, width: radius * 2, height: radius * 2))
    glyph.move(to: CGPoint(x: left, y: top - radius))
    glyph.addLine(to: CGPoint(x: left, y: bottom + radius))
    glyph.move(to: CGPoint(x: right, y: bottom + radius))
    glyph.addLine(to: CGPoint(x: right, y: 620))
    glyph.addQuadCurve(to: CGPoint(x: 600, y: top), control: CGPoint(x: right, y: top))
    glyph.addLine(to: CGPoint(x: 520, y: top))
    glyph.move(to: CGPoint(x: 574, y: top + 54))
    glyph.addLine(to: CGPoint(x: 520, y: top))
    glyph.addLine(to: CGPoint(x: 574, y: top - 54))

    context.saveGState()
    context.addPath(glyph)
    context.setLineWidth(52)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.replacePathWithStrokedPath()
    context.clip()
    context.drawLinearGradient(
        linearGradient([color(0x7EE787), color(0x2EA043)]),
        start: CGPoint(x: 0, y: 790), end: CGPoint(x: 0, y: 230),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    context.restoreGState()

    // Notification badge, overlapping the tile corner like a Dock badge.
    let badge = CGRect(x: 708, y: 708, width: 184, height: 184)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -4), blur: 12, color: color(0x000000, alpha: 0.4))
    context.addEllipse(in: badge)
    context.setFillColor(color(0xF85149))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addEllipse(in: badge)
    context.clip()
    context.drawLinearGradient(
        linearGradient([color(0xFF7B72), color(0xDA3633)]),
        start: CGPoint(x: 0, y: badge.maxY), end: CGPoint(x: 0, y: badge.minY), options: []
    )
    context.restoreGState()
}

func png(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    let graphics = NSGraphicsContext(bitmapImageRep: rep)!
    let context = graphics.cgContext
    context.scaleBy(x: CGFloat(pixels) / canvas, y: CGFloat(pixels) / canvas)
    drawIcon(in: context)
    graphics.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

let fileManager = FileManager.default
let iconset = fileManager.temporaryDirectory.appending(path: "AppIcon.iconset")
try? fileManager.removeItem(at: iconset)
try fileManager.createDirectory(at: iconset, withIntermediateDirectories: true)

for points in [16, 32, 128, 256, 512] {
    try png(pixels: points).write(to: iconset.appending(path: "icon_\(points)x\(points).png"))
    try png(pixels: points * 2).write(to: iconset.appending(path: "icon_\(points)x\(points)@2x.png"))
}

let output = URL(fileURLWithPath: "Resources/AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed with status \(iconutil.terminationStatus)") }

// A full-size PNG next to the .icns makes the icon easy to preview.
try png(pixels: 1024).write(to: URL(fileURLWithPath: "Resources/AppIcon.png"))
print("Wrote \(output.path)")
