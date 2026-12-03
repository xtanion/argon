import AppKit

enum AppIconStyle: String, CaseIterable {
    case classic = "blue", ink, cobalt, candyCane = "candy", paper

    var title: String {
        switch self {
        case .classic: "Classic"
        case .ink: "Ink"
        case .cobalt: "Cobalt"
        case .candyCane: "Candy Cane"
        case .paper: "Paper"
        }
    }

    func tile(dark: Bool) -> (top: UInt32, bottom: UInt32) {
        switch self {
        case .classic: dark ? (0x3C3C41, 0x1A1A1D) : (0xFFFFFF, 0xE6E6EB)
        case .ink: (0x2A2A2E, 0x0E0E10)
        case .cobalt: (0xFDE8EF, 0xF7D4E0)
        case .candyCane: (0xFFF8EC, 0xF1E6D2)
        case .paper: (0xF4EFE6, 0xE4DCCD)
        }
    }

    func mark(dark: Bool) -> (ring: UInt32, core: UInt32) {
        switch self {
        case .classic: dark ? (0xF2F2F2, 0xF2F2F2) : (0x111111, 0x111111)
        case .ink: (0xF2F2F2, 0xF2F2F2)
        case .cobalt: (0x2F4BDB, 0x3D5AF0)
        case .candyCane: (0xFFFFFF, 0xD62839)
        case .paper: (0x2E2B2A, 0x3A4FD0)
        }
    }

    var stripe: UInt32? { self == .candyCane ? 0xD62839 : nil }

    var wash: [UInt32] {
        switch self {
        case .classic: [0xE6E6EB, 0x8E8E93, 0xE6E6EB]
        case .ink: [0x4A4A50, 0x111111, 0x4A4A50]
        case .cobalt: [0xF9C9D8, 0x2F4BDB, 0xF9C9D8]
        case .candyCane: [0xFFC9CF, 0xD62839, 0xFFC9CF]
        case .paper: [0xEFE9DF, 0x3A4FD0, 0xEFE9DF]
        }
    }
}

@MainActor
enum AppIcon {
    private static var appearanceObservation: NSKeyValueObservation?

    static func start() {
        apply()
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { _, _ in
            Task { @MainActor in apply() }
        }
    }

    static func apply() {
        let style = Preferences.appIcon
        NSApp.applicationIconImage = style == .classic
            ? nil
            : image(style, dark: Palette.isDark(NSApp.effectiveAppearance), size: 512)
    }

    static func color(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    // Gimbal: a ring with two tilted bands, each bright in front and fading behind.
    // Same art as Resources/AppIcon.icon/Assets/logo-*.svg on the 1024 canvas.
    nonisolated static func logo(ring: UInt32, band: UInt32, stripe: UInt32? = nil) -> String {
        let ring = String(format: "%06X", ring), band = String(format: "%06X", band)
        let stripes = stripe.map {
            "<circle r=\"100\" fill=\"none\" stroke=\"#\(String(format: "%06X", $0))\" stroke-width=\"16\" stroke-dasharray=\"15.708 15.708\" transform=\"rotate(-90)\"/>"
        } ?? ""
        func fade(_ id: String) -> String {
            """
            <linearGradient id="\(id)" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#\(band)"/>\
            <stop offset="0.5" stop-color="#\(band)" stop-opacity="0.8"/><stop offset="1" stop-color="#\(band)" stop-opacity="0.2"/></linearGradient>
            """
        }
        func ribbon(_ a: Int, _ t: Int, _ s: Int, _ tilt: Int, _ id: String) -> String {
            """
            <path transform="rotate(\(tilt))" fill-rule="evenodd" fill="url(#\(id))" d="M-94 0A94 \(a) 0 1 0 94 0A94 \(a) 0 1 0 -94 0Z\
            M-90 \(s)A90 \(a - t) 0 1 0 90 \(s)A90 \(a - t) 0 1 0 -90 \(s)Z"/>
            """
        }
        return """
        <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
        <defs>\(fade("back"))\(fade("front"))</defs>
        <g transform="translate(512 512) scale(2.9789)">
        <circle r="100" fill="none" stroke="#\(ring)" stroke-width="16"/>\(stripes)
        \(ribbon(46, 13, 6, 55, "back"))
        \(ribbon(60, 15, 7, -35, "front"))
        </g>
        </svg>
        """
    }

    // Graph-paper lines for the Paper tile, twelve cells across.
    static func drawGrid(in tile: NSRect, clip: NSBezierPath, unit: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        clip.addClip()
        let lines = NSBezierPath()
        lines.lineWidth = 2.5 * unit
        let step = tile.width / 12
        for index in 1..<12 {
            let offset = step * CGFloat(index)
            lines.move(to: NSPoint(x: tile.minX + offset, y: tile.minY))
            lines.line(to: NSPoint(x: tile.minX + offset, y: tile.maxY))
            lines.move(to: NSPoint(x: tile.minX, y: tile.minY + offset))
            lines.line(to: NSPoint(x: tile.maxX, y: tile.minY + offset))
        }
        color(0x2E2B2A).withAlphaComponent(0.1).setStroke()
        lines.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    // The full macOS icon: the rounded tile inside Apple's 1024 grid, with the mark on it.
    static func image(_ style: AppIconStyle, dark: Bool, size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            let unit = rect.width / 1024
            let tile = NSRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
            let radius = 185.4 * unit
            let shape = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
            shadow.shadowBlurRadius = 10 * unit
            shadow.shadowOffset = NSSize(width: 0, height: -6 * unit)
            shadow.set()
            NSColor.white.setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()
            let fill = style.tile(dark: dark)
            NSGradient(starting: color(fill.top), ending: color(fill.bottom))?.draw(in: shape, angle: 90)
            if style == .paper { drawGrid(in: tile, clip: shape, unit: unit) }

            let mark = style.mark(dark: dark)
            NSImage(data: Data(logo(ring: mark.ring, band: mark.core, stripe: style.stripe).utf8))?
                .draw(in: tile, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return true
        }
    }
}

// Header card on the General pane: the icon choices on a wash of the chosen
// icon's own colours.
@MainActor
final class AppIconBanner: NSView {
    private var tiles: [AppIconTile] = []
    private let wash = CAGradientLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        wash.startPoint = CGPoint(x: 0, y: 1)
        wash.endPoint = CGPoint(x: 1, y: 0)
        layer?.addSublayer(wash)

        let title = NSTextField(labelWithString: "App Icon")
        title.font = .inter(13, weight: .semibold)
        title.textColor = .labelColor

        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        row.distribution = .equalSpacing
        for style in AppIconStyle.allCases {
            let tile = AppIconTile(style: style) { [weak self] in self?.choose(style) }
            tiles.append(tile)
            row.addArrangedSubview(tile)
        }
        for view in [title, row] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            row.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 10),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
        ])
        sync()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wash.frame = bounds
        CATransaction.commit()
    }

    private func choose(_ style: AppIconStyle) {
        Preferences.appIcon = style
        AppIcon.apply()
        sync()
    }

    private func sync() {
        let style = Preferences.appIcon
        for tile in tiles { tile.isSelected = tile.style == style }
        let dark = Palette.isDark(effectiveAppearance)
        let picks = style.wash
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.25)
        wash.colors = picks.map { AppIcon.color($0).withAlphaComponent(dark ? 0.5 : 0.55).cgColor }
        CATransaction.commit()
        var border: CGColor?
        effectiveAppearance.performAsCurrentDrawingAppearance { border = SettingsStyle.cardBorder.cgColor }
        layer?.borderColor = border
        layer?.borderWidth = 1 / max(window?.backingScaleFactor ?? 2, 1)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        tiles.forEach { $0.refresh() }
        sync()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        sync()
    }
}

@MainActor
private final class AppIconTile: NSView {
    let style: AppIconStyle
    var isSelected = false { didSet { update() } }
    private let onClick: () -> Void
    private let imageView = NSImageView()
    private let tick = NSImageView()
    private let label: NSTextField

    init(style: AppIconStyle, onClick: @escaping () -> Void) {
        self.style = style
        self.onClick = onClick
        label = NSTextField(labelWithString: style.title)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        toolTip = style.title
        imageView.imageScaling = .scaleProportionallyUpOrDown
        tick.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "Selected")?
            .withSymbolConfiguration(.init(pointSize: 17, weight: .semibold)
                .applying(.init(paletteColors: [.white, .controlAccentColor])))
        tick.imageScaling = .scaleNone
        label.font = SettingsStyle.subtitle
        label.alignment = .center
        for view in [imageView, label, tick] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 68),
            imageView.heightAnchor.constraint(equalToConstant: 68),
            tick.centerXAnchor.constraint(equalTo: imageView.trailingAnchor, constant: -12),
            tick.centerYAnchor.constraint(equalTo: imageView.topAnchor, constant: 12),
            label.topAnchor.constraint(equalTo: imageView.bottomAnchor, constant: 2),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
            widthAnchor.constraint(equalToConstant: 72),
        ])
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        imageView.image = AppIcon.image(style, dark: Palette.isDark(effectiveAppearance), size: 152)
        update()
    }

    private func update() {
        tick.isHidden = !isSelected
        label.textColor = isSelected ? .labelColor : .secondaryLabelColor
        label.font = .inter(11.5, weight: isSelected ? .medium : .regular)
    }

    override func mouseDown(with event: NSEvent) { onClick() }
}
