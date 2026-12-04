import AppKit

// Hosts a split's pages, each in its own rounded card with a gap between, as in
// Arc. Dragging a gap resizes the panes on either side; double-clicking it evens
// them out. Frameless, the panes meet edge to edge and a pill marks each seam.
@MainActor
final class SplitContainerView: NSView {
    static let framedGap: CGFloat = 8
    private var gap: CGFloat { frameless ? 0 : Self.framedGap }
    var frameless = false {
        didSet {
            guard frameless != oldValue else { return }
            cards.forEach(styleCard)
            dividers.forEach { $0.showsPill = frameless }
            needsLayout = true
        }
    }
    // No pane gets smaller than this share of the space.
    static let minimumFraction: CGFloat = 0.15

    private(set) var cards: [ContentCardView] = []
    private var dividers: [SplitDividerView] = []
    private(set) var vertical = false
    private(set) var fractions: [CGFloat] = []
    private(set) var focusedIndex = 0
    var onResize: (([CGFloat]) -> Void)?
    var onReset: (() -> Void)?
    var solidBase: NSColor? { didSet { cards.forEach { $0.solidBase = solidBase } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    func show(_ pages: [NSView], vertical: Bool, fractions: [CGFloat], focused: Int) {
        while cards.count > pages.count { cards.removeLast().removeFromSuperview() }
        while cards.count < pages.count {
            let card = ContentCardView()
            card.solidBase = solidBase
            styleCard(card)
            addSubview(card)
            cards.append(card)
        }
        while dividers.count > max(0, pages.count - 1) { dividers.removeLast().removeFromSuperview() }
        while dividers.count < max(0, pages.count - 1) {
            let divider = SplitDividerView()
            divider.showsPill = frameless
            let index = dividers.count
            divider.onDrag = { [weak self] point in self?.drag(divider: index, to: point) }
            divider.onEnd = { [weak self] in
                guard let self else { return }
                self.onResize?(self.fractions)
            }
            divider.onDoubleClick = { [weak self] in self?.onReset?() }
            addSubview(divider)
            dividers.append(divider)
        }
        // A page may move between cards, so let go of every page that changes before placing any.
        for (card, page) in zip(cards, pages) where card.pageView !== page { card.show(nil) }
        for (card, page) in zip(cards, pages) { card.show(page) }
        self.vertical = vertical
        self.fractions = fractions.count == pages.count ? fractions : Array(repeating: 1 / CGFloat(max(1, pages.count)), count: pages.count)
        dividers.forEach { $0.vertical = vertical }
        focusedIndex = focused
        updateFocus()
        needsLayout = true
    }

    private func styleCard(_ card: ContentCardView) {
        card.roundedCorners = frameless ? [] : [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
    }

    func detachPages() {
        cards.forEach { $0.show(nil) }
    }

    func setFocused(_ index: Int) {
        guard index != focusedIndex else { return }
        focusedIndex = index
        updateFocus()
    }

    func paneIndex(at point: NSPoint) -> Int? {
        cards.firstIndex { $0.frame.contains(point) }
    }

    private func updateFocus() {
        for (index, card) in cards.enumerated() {
            card.layer?.borderWidth = index == focusedIndex ? 1.5 : 0
            card.layer?.borderColor = cg(Palette.white(0x48))
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFocus()
    }

    private var length: CGFloat {
        max(0, (vertical ? bounds.height : bounds.width) - CGFloat(max(0, cards.count - 1)) * gap)
    }

    override func layout() {
        super.layout()
        var offset: CGFloat = 0
        for (index, card) in cards.enumerated() {
            let isLast = index == cards.count - 1
            let end = vertical ? bounds.height : bounds.width
            let size = isLast ? end - offset : (length * fractions[index]).rounded()
            card.frame = vertical
                ? NSRect(x: 0, y: offset, width: bounds.width, height: size)
                : NSRect(x: offset, y: 0, width: size, height: bounds.height)
            offset += size
            if !isLast {
                // Frameless seams have no gap, so the grab area reaches further into the panes.
                let grip: CGFloat = frameless ? 5 : 4
                dividers[index].frame = vertical
                    ? NSRect(x: 0, y: offset - grip, width: bounds.width, height: gap + 2 * grip)
                    : NSRect(x: offset - grip, y: 0, width: gap + 2 * grip, height: bounds.height)
                offset += gap
            }
        }
    }

    private func drag(divider index: Int, to point: NSPoint) {
        guard length > 0, fractions.indices.contains(index + 1) else { return }
        let local = convert(point, from: nil)
        let before = fractions[..<index].reduce(0, +) * length + CGFloat(index) * gap
        let pair = fractions[index] + fractions[index + 1]
        let position = (vertical ? local.y : local.x) - gap / 2
        var first = (position - before) / length
        first = min(max(first, Self.minimumFraction), pair - Self.minimumFraction)
        fractions[index] = first
        fractions[index + 1] = pair - first
        needsLayout = true
    }
}

@MainActor
final class SplitDividerView: HoverView {
    var vertical = false {
        didSet {
            window?.invalidateCursorRects(for: self)
            needsLayout = true
        }
    }
    var showsPill = false { didSet { pill.isHidden = !showsPill } }
    var onDrag: ((NSPoint) -> Void)?
    var onEnd: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    // A capsule centred on the seam; it widens while hovered or dragged.
    private let pill = NSView()
    private var dragging = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        pill.wantsLayer = true
        pill.isHidden = true
        pill.layer?.backgroundColor = NSColor(white: 1, alpha: 0.9).cgColor
        pill.layer?.borderColor = NSColor(white: 0, alpha: 0.18).cgColor
        pill.layer?.borderWidth = 0.5
        pill.layer?.shadowColor = NSColor.black.cgColor
        pill.layer?.shadowOpacity = 0.25
        pill.layer?.shadowRadius = 3
        pill.layer?.shadowOffset = .zero
        addSubview(pill)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func updateLayer() {}

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: vertical ? .resizeUpDown : .resizeLeftRight)
    }

    override func hoverChanged() { layoutPill(animated: true) }

    override func layout() {
        super.layout()
        layoutPill(animated: false)
    }

    private func layoutPill(animated: Bool) {
        let thick: CGFloat = isHovered || dragging ? 6 : 4
        let long: CGFloat = 36
        let frame = vertical
            ? NSRect(x: (bounds.width - long) / 2, y: (bounds.height - thick) / 2, width: long, height: thick)
            : NSRect(x: (bounds.width - thick) / 2, y: (bounds.height - long) / 2, width: thick, height: long)
        pill.layer?.cornerRadius = thick / 2
        guard animated, !Motion.reduced else {
            pill.frame = frame
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            pill.animator().frame = frame
        }
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onDoubleClick?() }
        dragging = true
        layoutPill(animated: true)
    }

    override func mouseDragged(with event: NSEvent) { onDrag?(event.locationInWindow) }

    override func mouseUp(with event: NSEvent) {
        dragging = false
        layoutPill(animated: true)
        onEnd?()
    }
}

// Shown over the page while a sidebar tab is dragged onto it: the highlighted
// half is where the tab will land as a new pane.
@MainActor
final class SplitDropOverlay: NSView {
    enum Edge { case leading, trailing }

    private let highlight = NSView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        highlight.wantsLayer = true
        highlight.layer?.cornerRadius = Metrics.cardRadius
        highlight.layer?.cornerCurve = .continuous
        highlight.layer?.borderWidth = 1.5
        addSubview(highlight)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ edge: Edge) {
        let inset: CGFloat = 6
        let half = bounds.width / 2
        let frame = edge == .leading
            ? NSRect(x: inset, y: inset, width: half - 1.5 * inset, height: bounds.height - 2 * inset)
            : NSRect(x: half + inset / 2, y: inset, width: half - 1.5 * inset, height: bounds.height - 2 * inset)
        highlight.layer?.backgroundColor = cg(Palette.white(0x24))
        highlight.layer?.borderColor = cg(Palette.white(0x60))
        guard !highlight.frame.isEmpty, !Motion.reduced else {
            highlight.frame = frame
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            highlight.animator().frame = frame
        }
    }
}
