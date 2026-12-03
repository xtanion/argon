import AppKit

@MainActor
final class ThemeEditorController: NSViewController {
    static let palette: [UInt32] = [
        0xFFFFFF, 0xEAEAEA, 0xD6D6D6, 0xC0C0C0, 0x929292, 0x797979, 0x424242, 0x212121, 0x000000,
        0xFEFCFB, 0xFFEFF5, 0xF4DCEF, 0xFDD7DA, 0xFEE7DC, 0xFEFAEB, 0xE5FCEF, 0xE4F5FC, 0xD1D1E9,
        0xF5EEE9, 0xF4B0C7, 0xB589AD, 0xF27D82, 0xFC9E72, 0xF6DD75, 0x4EE7A8, 0x87C5DF, 0x7B7B9A,
        0x614E6C, 0x7B4A6A, 0x9F5756, 0xBB8355, 0xDCC076, 0xD6D5B5, 0x8DB595, 0x31725C,
    ]
    private static let columns = 9
    private static let swatchSize: CGFloat = 26
    private static let spacing: CGFloat = 6
    private static let inset: CGFloat = 16

    var onChange: ((NSColor?, _ live: Bool) -> Void)?
    var onOpacityChange: ((Double) -> Void)?

    private var color: NSColor?
    private var hue: CGFloat = 0.58
    private var saturation: CGFloat = 0.3
    private var brightness: CGFloat = 0.9
    private let opacity: Double
    private var swatches: [SwatchView] = []
    private let customSwatch = SwatchView(color: .clear, symbol: "pencil")
    private let titleLabel = NSTextField.sidebarLabel("Theme", font: .inter(13, weight: .semibold), color: .labelColor)
    private let backButton = IconButton(symbol: "chevron.left", size: 11, weight: .semibold, toolTip: "Back")
    private let resetButton = NSButton(title: "Reset", target: nil, action: nil)
    private let grid = FlippedView()
    private let picker = FlippedView()
    private let pad = SaturationBrightnessPad()
    private let hueStrip = HueStrip()
    private let opacitySlider = WaveSlider()

    init(color: NSColor?, opacity: Double = 1) {
        self.color = color
        self.opacity = opacity
        super.init(nibName: nil, bundle: nil)
        if let color { syncHSB(from: color) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let size = Self.swatchSize, gap = Self.spacing, inset = Self.inset
        let gridWidth = CGFloat(Self.columns) * size + CGFloat(Self.columns - 1) * gap
        let rows = (Self.palette.count + 1 + Self.columns - 1) / Self.columns
        let gridTop: CGFloat = 42
        let gridHeight = CGFloat(rows) * size + CGFloat(rows - 1) * gap
        let footerY = gridTop + gridHeight + gap + 6
        let sliderHeight: CGFloat = 40
        let view = FlippedView(frame: NSRect(x: 0, y: 0, width: gridWidth + 2 * inset, height: footerY + sliderHeight + inset - 6))

        titleLabel.frame = NSRect(x: inset, y: 14, width: gridWidth - 60, height: 18)
        view.addSubview(titleLabel)

        backButton.frame = NSRect(x: inset - 5, y: 12, width: 22, height: 22)
        backButton.tint = .labelColor
        backButton.action = { [weak self] in self?.setEditing(false) }
        backButton.isHidden = true
        view.addSubview(backButton)

        resetButton.bezelStyle = .rounded
        resetButton.controlSize = .small
        resetButton.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        resetButton.target = self
        resetButton.action = #selector(reset)
        resetButton.sizeToFit()
        let resetWidth = resetButton.frame.width
        resetButton.frame = NSRect(x: inset + gridWidth - resetWidth, y: 13, width: resetWidth, height: 20)
        view.addSubview(resetButton)

        let area = NSRect(x: inset, y: gridTop, width: gridWidth, height: gridHeight)
        grid.frame = area
        picker.frame = area
        picker.isHidden = true
        view.addSubview(grid)
        view.addSubview(picker)

        func place(_ swatch: SwatchView, at index: Int) {
            swatch.frame = NSRect(x: CGFloat(index % Self.columns) * (size + gap),
                                  y: CGFloat(index / Self.columns) * (size + gap),
                                  width: size, height: size)
            grid.addSubview(swatch)
        }
        for (index, value) in Self.palette.enumerated() {
            let swatchColor = Self.color(value)
            let swatch = SwatchView(color: swatchColor)
            swatch.toolTip = swatchColor.hexString
            swatch.onClick = { [weak self] in self?.apply(swatchColor) }
            place(swatch, at: index)
            swatches.append(swatch)
        }
        customSwatch.toolTip = "Custom Colour"
        customSwatch.onClick = { [weak self] in self?.setEditing(true) }
        place(customSwatch, at: Self.palette.count)

        let hueHeight: CGFloat = 16
        pad.frame = NSRect(x: 0, y: 0, width: gridWidth, height: gridHeight - hueHeight - 10)
        pad.onChange = { [weak self] s, b in
            guard let self else { return }
            self.saturation = s
            self.brightness = b
            self.applyPicked()
        }
        picker.addSubview(pad)

        hueStrip.frame = NSRect(x: 0, y: gridHeight - hueHeight, width: gridWidth, height: hueHeight)
        hueStrip.onChange = { [weak self] h in
            guard let self else { return }
            self.hue = h
            self.applyPicked()
        }
        picker.addSubview(hueStrip)

        opacitySlider.frame = NSRect(x: inset, y: footerY, width: gridWidth, height: sliderHeight)
        opacitySlider.minValue = Palette.minimumOpacity
        opacitySlider.maxValue = 1
        opacitySlider.label = "Opacity"
        opacitySlider.setValue(opacity)
        opacitySlider.onChange = { [weak self] value in self?.onOpacityChange?(value) }
        view.addSubview(opacitySlider)
        self.view = view
        refresh()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(nil)
    }

    private static func color(_ value: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    private func setEditing(_ editing: Bool) {
        let shown = editing ? picker : grid
        let hidden = editing ? grid : picker
        shown.alphaValue = 0
        shown.isHidden = false
        backButton.isHidden = !editing
        titleLabel.frame.origin.x = Self.inset + (editing ? 18 : 0)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            shown.animator().alphaValue = 1
            hidden.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated {
                hidden.isHidden = true
                hidden.alphaValue = 1
            }
        })
    }

    private func syncHSB(from color: NSColor) {
        guard let c = color.usingColorSpace(.sRGB) else { return }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        // Greys and black report hue 0; keep the previous hue so the strip doesn't jump to red.
        if s > 0.001, b > 0.001 { hue = h }
        saturation = s
        brightness = b
    }

    private func apply(_ newColor: NSColor?) {
        color = newColor
        if let newColor { syncHSB(from: newColor) }
        refresh()
        onChange?(newColor, false)
    }

    private func applyPicked() {
        let picked = NSColor(colorSpace: .sRGB, hue: hue, saturation: saturation, brightness: brightness, alpha: 1)
        color = picked
        refresh()
        onChange?(picked, true)
    }

    @objc private func reset() { apply(nil) }

    private func refresh() {
        let hex = color?.hexString
        var matched = false
        for (index, swatch) in swatches.enumerated() {
            swatch.isSelected = hex == Self.color(Self.palette[index]).hexString
            matched = matched || swatch.isSelected
        }
        let custom = matched ? nil : color
        customSwatch.isSelected = custom != nil
        customSwatch.fill = custom
        resetButton.isEnabled = color != nil
        pad.hue = hue
        pad.saturation = saturation
        pad.brightness = brightness
        hueStrip.hue = hue
    }
}

@MainActor
final class SaturationBrightnessPad: NSView {
    var hue: CGFloat = 0 { didSet { if hue != oldValue { needsDisplay = true } } }
    var saturation: CGFloat = 0 { didSet { if saturation != oldValue { needsDisplay = true } } }
    var brightness: CGFloat = 1 { didSet { if brightness != oldValue { needsDisplay = true } } }
    var onChange: ((CGFloat, CGFloat) -> Void)?
    private static let knob: CGFloat = 18

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        NSColor(colorSpace: .sRGB, hue: hue, saturation: 1, brightness: 1, alpha: 1).setFill()
        bounds.fill()
        NSGradient(starting: .white, ending: NSColor.white.withAlphaComponent(0))?.draw(in: bounds, angle: 0)
        NSGradient(starting: NSColor.black.withAlphaComponent(0), ending: .black)?.draw(in: bounds, angle: 90)
        NSGraphicsContext.restoreGraphicsState()
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7.5, yRadius: 7.5)
        edge.lineWidth = 1
        NSColor.labelColor.withAlphaComponent(0.12).setStroke()
        edge.stroke()

        let r = Self.knob / 2
        let center = NSPoint(x: r + saturation * (bounds.width - 2 * r), y: r + (1 - brightness) * (bounds.height - 2 * r))
        drawKnob(at: center, radius: r,
                 fill: NSColor(colorSpace: .sRGB, hue: hue, saturation: saturation, brightness: brightness, alpha: 1))
    }

    override func mouseDown(with event: NSEvent) { track(event) }
    override func mouseDragged(with event: NSEvent) { track(event) }

    private func track(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let r = Self.knob / 2
        saturation = unit((point.x - r) / max(bounds.width - 2 * r, 1))
        brightness = 1 - unit((point.y - r) / max(bounds.height - 2 * r, 1))
        onChange?(saturation, brightness)
    }
}

@MainActor
final class HueStrip: NSView {
    var hue: CGFloat = 0 { didSet { if hue != oldValue { needsDisplay = true } } }
    var onChange: ((CGFloat) -> Void)?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let track = bounds.insetBy(dx: 0, dy: 3)
        let path = NSBezierPath(roundedRect: track, xRadius: track.height / 2, yRadius: track.height / 2)
        let stops = (0...6).map { NSColor(colorSpace: .sRGB, hue: CGFloat($0) / 6, saturation: 1, brightness: 1, alpha: 1) }
        NSGradient(colors: stops)?.draw(in: path, angle: 0)

        let r = bounds.height / 2
        let center = NSPoint(x: r + hue * (bounds.width - 2 * r), y: bounds.midY)
        drawKnob(at: center, radius: r, fill: NSColor(colorSpace: .sRGB, hue: hue, saturation: 1, brightness: 1, alpha: 1))
    }

    override func mouseDown(with event: NSEvent) { track(event) }
    override func mouseDragged(with event: NSEvent) { track(event) }

    private func track(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let r = bounds.height / 2
        hue = unit((point.x - r) / max(bounds.width - 2 * r, 1))
        onChange?(hue)
    }
}

private func unit(_ value: CGFloat) -> CGFloat { min(max(value, 0), 1) }

@MainActor
private func drawKnob(at center: NSPoint, radius r: CGFloat, fill: NSColor) {
    let rect = NSRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
    let knob = NSBezierPath(ovalIn: rect.insetBy(dx: 1.5, dy: 1.5))
    fill.setFill()
    knob.fill()
    knob.lineWidth = 3
    NSColor.white.setStroke()
    knob.stroke()
    let outline = NSBezierPath(ovalIn: rect.insetBy(dx: 0.25, dy: 0.25))
    outline.lineWidth = 0.5
    NSColor.black.withAlphaComponent(0.35).setStroke()
    outline.stroke()
}

@MainActor
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class SwatchView: HoverView {
    var onClick: (() -> Void)?
    var isSelected = false { didSet { if isSelected != oldValue { needsDisplay = true } } }
    var fill: NSColor? { didSet { if fill != oldValue { needsDisplay = true; updateGlyphTint() } } }
    private let glyph: NSImageView?

    init(color: NSColor, symbol: String? = nil) {
        glyph = symbol.map { NSImageView(image: .symbol($0, size: 11, weight: .semibold) ?? NSImage()) }
        super.init(frame: .zero)
        if let glyph {
            glyph.imageScaling = .scaleNone
            addSubview(glyph)
        } else {
            fill = color
        }
        updateGlyphTint()
    }

    override var wantsUpdateLayer: Bool { false }

    override func layout() {
        super.layout()
        glyph?.frame = bounds
    }

    private func updateGlyphTint() {
        guard let glyph else { return }
        if let fill {
            glyph.contentTintColor = fill.isDarkFrame ? .white : .black
        } else {
            glyph.contentTintColor = .labelColor
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let ring = NSColor.labelColor
        let disc = NSBezierPath(ovalIn: bounds.insetBy(dx: 4.5, dy: 4.5))
        (fill ?? ring.withAlphaComponent(0x14 / 255)).setFill()
        disc.fill()
        disc.lineWidth = 1
        ring.withAlphaComponent(0x33 / 255).setStroke()
        disc.stroke()
        if isSelected || isHovered {
            let halo = NSBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2))
            halo.lineWidth = 2
            (isSelected ? ring : ring.withAlphaComponent(0x66 / 255)).setStroke()
            halo.stroke()
        }
    }

    override func mouseUp(with event: NSEvent) {
        Motion.release(self)
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick?()
    }

    override func mouseDown(with event: NSEvent) { Motion.press(self, scale: 0.88) }
}

@MainActor
final class IconPickerController: NSViewController {
    private static let columns = 8
    private static let cell: CGFloat = 31
    private static let inset: CGFloat = 11
    private static let header: CGFloat = 48

    var onPick: ((String) -> Void)?

    private var selected: String
    private var cells: [IconPickerCell] = []
    private let segmented = NSSegmentedControl(labels: ["Emoji", "Icon"], trackingMode: .selectOne, target: nil, action: nil)
    private let trash = IconButton(symbol: "trash", size: 15, toolTip: "Remove Icon")

    init(selected: String) {
        self.selected = selected
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private var items: [String] { segmented.selectedSegment == 0 ? SpaceSymbols.emoji : SpaceSymbols.all }

    override func loadView() {
        let rows = (SpaceSymbols.all.count + Self.columns - 1) / Self.columns
        let width = Self.inset * 2 + CGFloat(Self.columns) * Self.cell
        let height = Self.header + CGFloat(rows) * Self.cell + Self.inset
        let view = FlippedView(frame: NSRect(x: 0, y: 0, width: width, height: height))

        segmented.font = .inter(13)
        segmented.segmentStyle = .rounded
        segmented.selectedSegmentBezelColor = .controlAccentColor
        segmented.setWidth(56, forSegment: 0)
        segmented.setWidth(56, forSegment: 1)
        segmented.selectedSegment = isEmoji(selected) ? 0 : 1
        segmented.target = self
        segmented.action = #selector(modeChanged)
        segmented.sizeToFit()
        let segmentWidth = segmented.frame.width
        segmented.frame.origin = NSPoint(x: (width - segmentWidth) / 2 - 15, y: 13)
        view.addSubview(segmented)

        trash.frame = NSRect(x: segmented.frame.maxX + 12, y: segmented.frame.midY - 13, width: 26, height: 26)
        trash.tint = Palette.text
        trash.action = { [weak self] in self?.pick("") }
        view.addSubview(trash)

        for index in 0..<(rows * Self.columns) {
            let cell = IconPickerCell()
            cell.frame = NSRect(
                x: Self.inset + CGFloat(index % Self.columns) * Self.cell,
                y: Self.header + CGFloat(index / Self.columns) * Self.cell,
                width: Self.cell, height: Self.cell
            )
            view.addSubview(cell)
            cells.append(cell)
        }
        self.view = view
        reload()
    }

    @objc private func modeChanged() { reload() }

    private func isEmoji(_ symbol: String) -> Bool {
        guard let first = symbol.first else { return false }
        return !first.isASCII
    }

    private func reload() {
        let items = items
        let emoji = segmented.selectedSegment == 0
        for (index, cell) in cells.enumerated() {
            guard items.indices.contains(index) else {
                cell.isHidden = true
                continue
            }
            let item = items[index]
            cell.isHidden = false
            cell.setImage(.symbol(item, size: emoji ? 19 : 14))
            cell.isSelected = item == selected
            cell.onClick = { [weak self] in self?.pick(item) }
        }
    }

    private func pick(_ symbol: String) {
        selected = symbol
        reload()
        onPick?(symbol)
    }
}

@MainActor
final class IconPickerCell: HoverView {
    var onClick: (() -> Void)?
    var isSelected = false { didSet { if isSelected != oldValue { needsDisplay = true } } }
    private let imageView = NSImageView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        imageView.imageScaling = .scaleNone
        imageView.contentTintColor = Palette.text
        addSubview(imageView)
    }

    func setImage(_ image: NSImage?) { imageView.image = image }

    override func layout() {
        super.layout()
        imageView.frame = bounds
    }

    override func updateLayer() {
        layer?.cornerRadius = 5
        layer?.backgroundColor = isSelected ? Palette.white(0x5A).withAlphaComponent(0.55).cgColor
            : isHovered ? Palette.white(0x5A).withAlphaComponent(0.3).cgColor : nil
    }

    override func mouseDown(with event: NSEvent) { Motion.press(self, scale: 0.88) }

    override func mouseUp(with event: NSEvent) {
        Motion.release(self)
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick?()
    }
}

enum SpaceGlyph: String {
    case planet = "argon.planet"
    case pizza = "argon.pizza"
    case skull = "argon.skull"

    func image(size: CGFloat) -> NSImage {
        let side = (size * 1.2).rounded()
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { rect in
            guard let context = NSGraphicsContext.current else { return false }
            let s = rect.width
            NSColor.black.setFill()
            NSColor.black.setStroke()
            switch self {
            case .planet: Self.drawPlanet(s, context)
            case .pizza: Self.drawPizza(s, context)
            case .skull: Self.drawSkull(s, context)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func clear(_ context: NSGraphicsContext, _ body: () -> Void) {
        context.saveGraphicsState()
        context.compositingOperation = .clear
        body()
        context.restoreGraphicsState()
    }

    private static func drawPlanet(_ s: CGFloat, _ context: NSGraphicsContext) {
        let transform = NSAffineTransform()
        transform.translateX(by: s / 2, yBy: s / 2)
        transform.rotate(byDegrees: -22)
        transform.concat()
        let r = s * 0.29
        NSBezierPath(ovalIn: NSRect(x: -r, y: -r, width: 2 * r, height: 2 * r)).fill()
        let ring = NSBezierPath(ovalIn: NSRect(x: -s * 0.47, y: -s * 0.15, width: s * 0.94, height: s * 0.3))
        clear(context) {
            NSBezierPath(rect: NSRect(x: -s, y: 0, width: 2 * s, height: s)).addClip()
            ring.lineWidth = s * 0.2
            ring.stroke()
        }
        ring.lineWidth = s * 0.075
        ring.stroke()
    }

    private static func drawPizza(_ s: CGFloat, _ context: NSGraphicsContext) {
        NSBezierPath(roundedRect: NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.17), xRadius: s * 0.08, yRadius: s * 0.08).fill()
        let slice = NSBezierPath()
        slice.move(to: NSPoint(x: s * 0.19, y: s * 0.36))
        slice.line(to: NSPoint(x: s * 0.81, y: s * 0.36))
        slice.line(to: NSPoint(x: s * 0.5, y: s * 0.88))
        slice.close()
        slice.lineJoinStyle = .round
        slice.lineWidth = s * 0.06
        slice.fill()
        slice.stroke()
        clear(context) {
            for (x, y, r) in [(0.4, 0.46, 0.065), (0.6, 0.5, 0.055), (0.5, 0.67, 0.05)] as [(CGFloat, CGFloat, CGFloat)] {
                NSBezierPath(ovalIn: NSRect(x: s * (x - r), y: s * (y - r), width: s * 2 * r, height: s * 2 * r)).fill()
            }
        }
    }

    private static func drawSkull(_ s: CGFloat, _ context: NSGraphicsContext) {
        NSBezierPath(ovalIn: NSRect(x: s * 0.13, y: s * 0.06, width: s * 0.74, height: s * 0.64)).fill()
        NSBezierPath(roundedRect: NSRect(x: s * 0.29, y: s * 0.5, width: s * 0.42, height: s * 0.42), xRadius: s * 0.08, yRadius: s * 0.08).fill()
        clear(context) {
            NSBezierPath(ovalIn: NSRect(x: s * 0.26, y: s * 0.34, width: s * 0.19, height: s * 0.2)).fill()
            NSBezierPath(ovalIn: NSRect(x: s * 0.55, y: s * 0.34, width: s * 0.19, height: s * 0.2)).fill()
            let nose = NSBezierPath()
            nose.move(to: NSPoint(x: s * 0.5, y: s * 0.57))
            nose.line(to: NSPoint(x: s * 0.45, y: s * 0.66))
            nose.line(to: NSPoint(x: s * 0.55, y: s * 0.66))
            nose.close()
            nose.fill()
            for x in [0.41, 0.555] as [CGFloat] {
                NSBezierPath(rect: NSRect(x: s * x, y: s * 0.76, width: s * 0.035, height: s * 0.16)).fill()
            }
        }
    }
}
