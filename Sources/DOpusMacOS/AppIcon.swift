import DOpusCore
import AppKit
import CoreGraphics

// MARK: - App icon rendered at runtime via Core Graphics
//
// Design: "Two Panes" — two white file-list panels on a deep-indigo→blue
// gradient squircle, with a bidirectional transfer arrow between them.
// Setting NSApp.applicationIconImage at launch shows this in the Dock and
// ⌘-Tab switcher without requiring a full .app bundle or asset catalogue.

@MainActor
enum AppIconRenderer {

    static func makeNSImage(size: CGFloat = 512) -> NSImage {
        if let mainIcon = Bundle.main.image(forResource: "AppIcon") {
            let copy = mainIcon.copy() as? NSImage ?? mainIcon
            copy.size = NSSize(width: size, height: size)
            return copy
        }
        if let url = Bundle.module.url(forResource: "AppIcon", withExtension: "png"),
           let bundled = NSImage(contentsOf: url) {
            bundled.size = NSSize(width: size, height: size)
            return bundled
        }
        return NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            drawIcon(ctx: ctx, s: rect.width)
            return true
        }
    }

    // MARK: - Top-level draw (coordinate origin: top-left, Y down)

    private static func drawIcon(ctx: CGContext, s: CGFloat) {
        drawBackground(ctx: ctx, s: s)

        let panelW = s * 0.33
        let panelH = s * 0.54
        let panelY = (s - panelH) / 2
        let gap    = s * 0.08
        let leftX  = (s - panelW * 2 - gap) / 2
        let rightX = leftX + panelW + gap

        drawPanel(ctx: ctx, x: leftX, y: panelY, w: panelW, h: panelH, s: s)
        drawPanel(ctx: ctx, x: rightX, y: panelY, w: panelW, h: panelH, s: s)
        drawArrow(ctx: ctx, s: s,
                  centerX: s / 2,
                  centerY: s / 2,
                  halfW: gap * 0.38)
    }

    // MARK: - Background

    private static func drawBackground(ctx: CGContext, s: CGFloat) {
        let bgPath = CGPath(
            roundedRect: CGRect(x: 0, y: 0, width: s, height: s),
            cornerWidth: s * 0.22, cornerHeight: s * 0.22,
            transform: nil)

        ctx.saveGState()
        ctx.addPath(bgPath)
        ctx.clip()

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = [
            CGColor(red: 0.05, green: 0.06, blue: 0.24, alpha: 1),   // dark indigo
            CGColor(red: 0.11, green: 0.32, blue: 0.90, alpha: 1),   // vivid blue
        ] as CFArray
        let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1])!
        // top → bottom (flipped context: y=0 is top)
        ctx.drawLinearGradient(gradient,
                               start: CGPoint(x: s / 2, y: 0),
                               end:   CGPoint(x: s / 2, y: s),
                               options: [])
        ctx.restoreGState()
    }

    // MARK: - Panel

    private static let rowWidths: [CGFloat] = [0.86, 0.62, 0.78, 0.48]

    private static func drawPanel(ctx: CGContext,
                                  x: CGFloat, y: CGFloat,
                                  w: CGFloat, h: CGFloat,
                                  s: CGFloat) {
        let corner  = s * 0.028
        let rect    = CGRect(x: x, y: y, width: w, height: h)
        let panelPath = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

        // Drop shadow
        ctx.saveGState()
        ctx.setShadow(offset:    CGSize(width: 0, height: s * 0.025),
                      blur:      s * 0.045,
                      color:     CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.92))
        ctx.addPath(panelPath)
        ctx.fillPath()
        ctx.restoreGState()

        // Panel body
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.92))
        ctx.addPath(panelPath)
        ctx.fillPath()

        // Clip subsequent draws to panel shape
        ctx.saveGState()
        ctx.addPath(panelPath)
        ctx.clip()

        // Header strip
        let headerH = h * 0.13
        ctx.setFillColor(CGColor(red: 0.11, green: 0.32, blue: 0.90, alpha: 0.14))
        ctx.fill(CGRect(x: x, y: y, width: w, height: headerH))

        // File-row lines
        let inset      = w * 0.11
        let rowH       = h * 0.058
        let rowAreaH   = h - headerH
        let spacing    = (rowAreaH - rowH * CGFloat(rowWidths.count)) / CGFloat(rowWidths.count + 1)

        for (i, widthRatio) in rowWidths.enumerated() {
            let rowY = y + headerH + spacing + CGFloat(i) * (rowH + spacing)
            let rowW = (w - inset * 2) * widthRatio
            let rowRect = CGRect(x: x + inset, y: rowY, width: rowW, height: rowH)
            ctx.setFillColor(CGColor(red: 0.11, green: 0.32, blue: 0.90, alpha: 0.20))
            let rowPath = CGPath(roundedRect: rowRect,
                                 cornerWidth: rowH / 2, cornerHeight: rowH / 2,
                                 transform: nil)
            ctx.addPath(rowPath)
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    // MARK: - Transfer arrow

    private static func drawArrow(ctx: CGContext,
                                  s: CGFloat,
                                  centerX: CGFloat, centerY: CGFloat,
                                  halfW: CGFloat) {
        let headLen   = s * 0.022
        let lineWidth = s * 0.016

        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.88))
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Shaft
        ctx.beginPath()
        ctx.move(to:    CGPoint(x: centerX - halfW, y: centerY))
        ctx.addLine(to: CGPoint(x: centerX + halfW, y: centerY))
        ctx.strokePath()

        // Left arrowhead
        ctx.beginPath()
        ctx.move(to:    CGPoint(x: centerX - halfW + headLen, y: centerY - headLen))
        ctx.addLine(to: CGPoint(x: centerX - halfW,            y: centerY))
        ctx.addLine(to: CGPoint(x: centerX - halfW + headLen, y: centerY + headLen))
        ctx.strokePath()

        // Right arrowhead
        ctx.beginPath()
        ctx.move(to:    CGPoint(x: centerX + halfW - headLen, y: centerY - headLen))
        ctx.addLine(to: CGPoint(x: centerX + halfW,            y: centerY))
        ctx.addLine(to: CGPoint(x: centerX + halfW - headLen, y: centerY + headLen))
        ctx.strokePath()
    }
}
