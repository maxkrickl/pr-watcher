import AppKit

/// The app icon's pull-request glyph, sized for the menu bar.
enum MenuBarIcon {
    // A template image, so macOS tints it like its own menu bar items: white on a dark menu bar, black on a light one.
    // Drawn on demand rather than shipped as a bitmap, so it stays sharp at every display scale.
    @MainActor static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            drawGlyph(in: context, fitting: rect.insetBy(dx: 1, dy: 1))
            return true
        }
        image.isTemplate = true
        return image
    }()

    // Same coordinates as the glyph in scripts/generate-icon.swift (1024 pt canvas), so menu bar and app icon match.
    private static func drawGlyph(in context: CGContext, fitting target: CGRect) {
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

        let outline = glyph.copy(strokingWithWidth: 52, lineCap: .round, lineJoin: .round, miterLimit: 10)
        let bounds = outline.boundingBoxOfPath
        let scale = min(target.width / bounds.width, target.height / bounds.height)

        context.translateBy(x: target.midX, y: target.midY)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -bounds.midX, y: -bounds.midY)
        context.addPath(outline)
        context.setFillColor(.black)
        context.fillPath()
    }
}
