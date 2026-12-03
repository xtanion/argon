import AppKit

enum SettingsGlyph {
    case general, spaces, links, shortcuts, importing

    private static let line: CGFloat = 1.3
    private static let shade: CGFloat = 0.38

    func image(size: CGFloat = 18) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let context = NSGraphicsContext.current else { return false }
            let unit = rect.width / 18
            context.saveGraphicsState()
            let transform = NSAffineTransform()
            transform.scale(by: unit)
            transform.concat()
            switch self {
            case .general: Self.drawGeneral(context)
            case .shortcuts: Self.drawShortcuts(context)
            case .spaces: Self.drawSpaces(context)
            case .links: Self.drawLinks(context)
            case .importing: Self.drawImport(context)
            }
            context.restoreGraphicsState()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func ink(_ alpha: CGFloat = 1) -> NSColor { NSColor.black.withAlphaComponent(alpha) }

    private static func clear(_ context: NSGraphicsContext, _ body: () -> Void) {
        context.saveGraphicsState()
        context.compositingOperation = .clear
        body()
        context.restoreGraphicsState()
    }

    private static func drawGeneral(_ context: NSGraphicsContext) {
        let center = NSPoint(x: 9, y: 9)
        let teeth = 8, outer: CGFloat = 7.7, inner: CGFloat = 5.7
        let tipHalf: CGFloat = 9, baseHalf: CGFloat = 14
        func point(_ radius: CGFloat, _ degrees: CGFloat) -> NSPoint {
            let a = degrees * .pi / 180
            return NSPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
        }
        let gear = NSBezierPath()
        for i in 0..<teeth {
            let a = CGFloat(i) * 360 / CGFloat(teeth)
            let p0 = point(inner, a - baseHalf)
            if i == 0 { gear.move(to: p0) } else { gear.line(to: p0) }
            gear.line(to: point(outer, a - tipHalf))
            gear.line(to: point(outer, a + tipHalf))
            gear.line(to: point(inner, a + baseHalf))
            gear.appendArc(withCenter: center, radius: inner, startAngle: a + baseHalf, endAngle: a + 360 / CGFloat(teeth) - baseHalf)
        }
        gear.close()
        gear.lineWidth = line
        gear.lineJoinStyle = .round
        let hubRadius: CGFloat = 2.5
        let hub = NSBezierPath(ovalIn: NSRect(x: center.x - hubRadius, y: center.y - hubRadius, width: 2 * hubRadius, height: 2 * hubRadius))
        hub.lineWidth = line
        ink(shade).setFill()
        gear.fill()
        clear(context) { hub.fill() }
        ink().setStroke()
        gear.stroke()
        hub.stroke()
    }

    private static func drawShortcuts(_ context: NSGraphicsContext) {
        let c: CGFloat = 9, half: CGFloat = 2.3, r: CGFloat = 2.45
        let reach = half + r
        ink(shade).setFill()
        var loops: [NSBezierPath] = []
        for (dx, dy) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] as [(CGFloat, CGFloat)] {
            let center = NSPoint(x: c + dx * reach, y: c + dy * reach)
            let loop = NSBezierPath(ovalIn: NSRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
            loop.lineWidth = line
            loop.fill()
            loops.append(loop)
        }
        ink().setStroke()
        loops.forEach { $0.stroke() }
        let bars = NSBezierPath()
        for side in [-half, half] {
            bars.move(to: NSPoint(x: c + side, y: c - reach))
            bars.line(to: NSPoint(x: c + side, y: c + reach))
            bars.move(to: NSPoint(x: c - reach, y: c + side))
            bars.line(to: NSPoint(x: c + reach, y: c + side))
        }
        bars.lineWidth = line
        bars.lineCapStyle = .round
        bars.stroke()
    }

    private static func drawSpaces(_ context: NSGraphicsContext) {
        let back = NSBezierPath(roundedRect: NSRect(x: 5.5, y: 1.8, width: 10.8, height: 10.2), xRadius: 2.6, yRadius: 2.6)
        let front = NSRect(x: 1.7, y: 5.6, width: 11.6, height: 10.8)
        let frontPath = NSBezierPath(roundedRect: front, xRadius: 2.8, yRadius: 2.8)
        ink(shade).setFill()
        back.fill()
        clear(context) {
            NSBezierPath(roundedRect: front.insetBy(dx: -1.6, dy: -1.6), xRadius: 4.2, yRadius: 4.2).fill()
        }
        ink().setStroke()
        frontPath.lineWidth = line
        frontPath.stroke()
        let rail = NSBezierPath()
        rail.move(to: NSPoint(x: 5.6, y: 6.3))
        rail.line(to: NSPoint(x: 5.6, y: 15.7))
        rail.lineWidth = line
        rail.stroke()
        ink().setFill()
        for y in [8.6, 11.0] as [CGFloat] {
            NSBezierPath(roundedRect: NSRect(x: 2.9, y: y - 0.55, width: 1.6, height: 1.1), xRadius: 0.55, yRadius: 0.55).fill()
        }
    }

    private static func drawLinks(_ context: NSGraphicsContext) {
        let transform = NSAffineTransform()
        transform.translateX(by: 9, yBy: 9)
        transform.rotate(byDegrees: -45)
        transform.concat()
        let r: CGFloat = 3, inner: CGFloat = 1.6, outer: CGFloat = 8.4
        func bracket(_ side: CGFloat) -> NSBezierPath {
            let path = NSBezierPath()
            path.move(to: NSPoint(x: side * inner, y: -r))
            path.line(to: NSPoint(x: side * (outer - r), y: -r))
            path.appendArc(from: NSPoint(x: side * outer, y: -r), to: NSPoint(x: side * outer, y: 0), radius: r)
            path.appendArc(from: NSPoint(x: side * outer, y: r), to: NSPoint(x: side * (outer - r), y: r), radius: r)
            path.line(to: NSPoint(x: side * inner, y: r))
            path.lineWidth = line
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            return path
        }
        let shadePath = bracket(1).copy() as! NSBezierPath
        shadePath.close()
        ink(shade).setFill()
        shadePath.fill()
        ink().setStroke()
        bracket(-1).stroke()
        bracket(1).stroke()
        let bar = NSBezierPath()
        bar.move(to: NSPoint(x: -3.4, y: 0))
        bar.line(to: NSPoint(x: 3.4, y: 0))
        bar.lineWidth = line
        bar.lineCapStyle = .round
        bar.stroke()
    }

    private static func drawImport(_ context: NSGraphicsContext) {
        let tray = NSRect(x: 2.2, y: 9.4, width: 13.6, height: 6.6)
        ink(shade).setFill()
        NSBezierPath(roundedRect: tray, xRadius: 2.6, yRadius: 2.6).fill()
        let outline = NSBezierPath()
        outline.move(to: NSPoint(x: 2.2, y: 9.6))
        outline.line(to: NSPoint(x: 2.2, y: 13.4))
        outline.appendArc(from: NSPoint(x: 2.2, y: 16), to: NSPoint(x: 4.8, y: 16), radius: 2.6)
        outline.line(to: NSPoint(x: 13.2, y: 16))
        outline.appendArc(from: NSPoint(x: 15.8, y: 16), to: NSPoint(x: 15.8, y: 13.4), radius: 2.6)
        outline.line(to: NSPoint(x: 15.8, y: 9.6))
        outline.lineWidth = line
        outline.lineCapStyle = .round
        outline.lineJoinStyle = .round
        ink().setStroke()
        outline.stroke()
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: 9, y: 1.9))
        arrow.line(to: NSPoint(x: 9, y: 11.6))
        arrow.move(to: NSPoint(x: 5.6, y: 8.4))
        arrow.line(to: NSPoint(x: 9, y: 11.8))
        arrow.line(to: NSPoint(x: 12.4, y: 8.4))
        arrow.lineWidth = line
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        clear(context) {
            let band = arrow.copy() as! NSBezierPath
            band.lineWidth = line + 2.2
            band.stroke()
        }
        arrow.stroke()
    }
}
