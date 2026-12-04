import AppKit

// Window with the traffic lights centred on the sidebar's first row.
@MainActor
final class BrowserWindow: NSWindow {
    private(set) var buttonPitch: CGFloat?
    // Captured at init: once buttons live in the sidebar, standardWindowButton(_:) can return those instead.
    private var titlebarButtons: [NSButton] = []

    // In full screen the traffic lights move to the system title bar, so nothing is reserved for them.
    var trafficLightsMaxX: CGFloat {
        if styleMask.contains(.fullScreen) { return -2 }
        let width = titlebarButtons.last?.frame.width ?? 14
        return Metrics.trafficLightInset + 2 * (buttonPitch ?? 20) + width
    }
    var trafficLightsHidden = false { didSet { if trafficLightsHidden != oldValue { positionTrafficLights() } } }
    // The main window draws its own buttons inside the sidebar so they move with it; the real ones only
    // show in full screen, where AppKit puts them in the system title bar.
    var embedsTrafficLights = false { didSet { positionTrafficLights() } }
    var isTranslucent = false {
        didSet {
            guard isTranslucent != oldValue else { return }
            isOpaque = !isTranslucent
            backgroundColor = isTranslucent ? .clear : .windowBackgroundColor
            invalidateShadow()
        }
    }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 1440, height: 920),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        titlebarSeparatorStyle = .none
        isReleasedWhenClosed = false
        appearance = NSAppearance(named: .darkAqua)
        minSize = NSSize(width: 640, height: 420)
        collectionBehavior.insert(.fullScreenPrimary)
        titlebarButtons = [.closeButton, .miniaturizeButton, .zoomButton].compactMap { standardWindowButton($0) }
    }

    // Chromium leaves mouse navigation to the embedder on macOS. Plain mice send side buttons 3 and 4;
    // Logi Options+ and similar drivers send a swipe event instead (deltaX 1 for back, -1 for forward).
    override func sendEvent(_ event: NSEvent) {
        if event.type == .swipe {
            if event.deltaX != 0 { navigate(back: event.deltaX > 0) }
            return
        }
        super.sendEvent(event)
        if event.type == .otherMouseUp, [3, 4].contains(event.buttonNumber) { navigate(back: event.buttonNumber == 3) }
    }

    // Full screen adds AppKit's own title bar window as a child; only menus and popups we open count.
    var hasPopupChildWindow: Bool {
        (childWindows ?? []).contains { !NSStringFromClass(type(of: $0)).contains("FullScreen") }
    }

    private func navigate(back: Bool) {
        let action = back ? #selector(BrowserWindowController.goBack(_:)) : #selector(BrowserWindowController.goForward(_:))
        _ = windowController?.tryToPerform(action, with: nil)
    }

    override func layoutIfNeeded() {
        super.layoutIfNeeded()
        positionTrafficLights()
    }

    func positionTrafficLights() {
        let buttons = titlebarButtons
        guard buttons.count == 3, let container = buttons[0].superview?.superview else { return }
        if buttonPitch == nil {
            buttonPitch = buttons[1].frame.minX - buttons[0].frame.minX
            (contentView as? RootView)?.sidebar.needsLayout = true
        }
        let fullScreen = styleMask.contains(.fullScreen)
        for button in buttons { button.isHidden = trafficLightsHidden || (embedsTrafficLights && !fullScreen) }
        guard !fullScreen else { return }
        let height = Metrics.titlebarHeight
        var frame = container.frame
        if frame.height != height || frame.minY != self.frame.height - height {
            frame.size.height = height
            frame.origin.y = self.frame.height - height
            container.frame = frame
        }
        for (index, button) in buttons.enumerated() {
            let origin = NSPoint(
                x: Metrics.trafficLightInset + CGFloat(index) * (buttonPitch ?? 20),
                y: (height - button.frame.height) / 2
            )
            if button.frame.origin != origin { button.setFrameOrigin(origin) }
        }
    }
}

@MainActor
final class ContentCardView: NSView {
    private(set) var pageView: NSView?
    var isFullBleed = false { didSet { updateLayer() } }
    var roundedCorners: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner] {
        didSet { if roundedCorners != oldValue { updateLayer() } }
    }
    // Set while the frame is translucent, so the empty card stays solid instead of showing the desktop.
    var solidBase: NSColor? { didSet { if solidBase != oldValue { updateLayer() } } }
    // Set while the card hosts a split, whose panes draw their own cards with the frame showing between them.
    var isClear = false { didSet { if isClear != oldValue { updateLayer() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerCurve = .continuous
        updateLayer()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var mouseDownCanMoveWindow: Bool { false }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.cornerRadius = isFullBleed || roundedCorners.isEmpty ? 0 : Metrics.cardRadius
        layer?.maskedCorners = roundedCorners
        if isClear {
            layer?.backgroundColor = nil
        } else if let solidBase {
            layer?.backgroundColor = Palette.opaque(Palette.placeholder, on: solidBase, appearance: effectiveAppearance).cgColor
        } else {
            layer?.backgroundColor = Palette.placeholder.cgColor
        }
    }

    func show(_ view: NSView?) {
        guard view !== pageView else { return }
        pageView?.removeFromSuperview()
        pageView = view
        guard let view else { return }
        view.translatesAutoresizingMaskIntoConstraints = true
        view.autoresizingMask = [.width, .height]
        view.frame = bounds
        addSubview(view, positioned: .below, relativeTo: nil)
    }
}

@MainActor
final class FrameBackdropView: NSView {
    private let tint = NSView()
    private var blur: NSVisualEffectView?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        tint.wantsLayer = true
        tint.frame = bounds
        tint.autoresizingMask = [.width, .height]
        addSubview(tint)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    var tintColor: CGColor? {
        get { tint.layer?.backgroundColor }
        set { tint.layer?.backgroundColor = newValue }
    }

    var blursBehindWindow = false {
        didSet {
            guard blursBehindWindow != oldValue else { return }
            if blursBehindWindow, blur == nil {
                let view = NSVisualEffectView(frame: bounds)
                view.autoresizingMask = [.width, .height]
                view.blendingMode = .behindWindow
                view.material = .hudWindow
                view.state = .active
                addSubview(view, positioned: .below, relativeTo: tint)
                blur = view
            }
            blur?.isHidden = !blursBehindWindow
        }
    }
}

// Covers the whole gap between the sidebar and the page, plus a little of the page edge,
// so a press there resizes instead of moving the window. As in Arc, a grey bar appears in
// the gap after a short hover, and stays while dragging.
@MainActor
final class SidebarResizeHandle: HoverView {
    static let overlap: CGFloat = 3
    var onDrag: ((CGFloat) -> Void)?
    var onEnd: (() -> Void)?
    var mirrored = false { didSet { if mirrored != oldValue { needsLayout = true } } }
    var bottomInset: CGFloat = 0 { didSet { if bottomInset != oldValue { needsLayout = true } } }
    private let bar = NSView()
    private var dragging = false
    private var revealWork: DispatchWorkItem?

    override init(frame: NSRect) {
        super.init(frame: frame)
        bar.wantsLayer = true
        bar.alphaValue = 0
        addSubview(bar)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func updateLayer() {
        bar.layer?.backgroundColor = cg(Palette.white(0x80))
    }

    override func layout() {
        super.layout()
        let width: CGFloat = 3
        let gap = bounds.width - Self.overlap
        let gapStart: CGFloat = mirrored ? Self.overlap : 0
        bar.frame = NSRect(x: gapStart + (gap - width) / 2, y: 0, width: width, height: max(0, bounds.height - bottomInset))
        bar.layer?.cornerRadius = width / 2
    }

    override func hoverChanged() {
        revealWork?.cancel()
        revealWork = nil
        guard isHovered else {
            if !dragging { reveal(false) }
            return
        }
        let work = DispatchWorkItem { [weak self] in self?.reveal(true) }
        revealWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func reveal(_ visible: Bool) {
        let alpha: CGFloat = visible ? 1 : 0
        guard bar.alphaValue != alpha else { return }
        guard !Motion.reduced else {
            bar.alphaValue = alpha
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            bar.animator().alphaValue = alpha
        }
    }

    override func mouseDown(with event: NSEvent) {
        dragging = true
        revealWork?.cancel()
        reveal(true)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let superview else { return }
        onDrag?(superview.convert(event.locationInWindow, from: nil).x)
    }

    override func mouseUp(with event: NSEvent) {
        dragging = false
        if !isHovered { reveal(false) }
        onEnd?()
    }
}

// Geometry-only tracking region: never hit-tested, so clicks pass through.
@MainActor
final class TrackingRegionView: NSView {
    private let assumeInside: Bool
    var onEnter: (() -> Void)?
    var onExit: (() -> Void)?

    init(assumeInside: Bool = false) {
        self.assumeInside = assumeInside
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect]
        if assumeInside { options.insert(.assumeInside) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: options, owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onEnter?() }
    override func mouseExited(with event: NSEvent) { onExit?() }

    var containsMouse: Bool {
        guard let window else { return false }
        return bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }
}

@MainActor
final class RootView: NSView {
    let sidebar = SidebarView()
    let card = ContentCardView()
    private let backdrop = FrameBackdropView()
    let resizeHandle = SidebarResizeHandle()
    private let edgeTracker = TrackingRegionView()
    private let peekTracker = TrackingRegionView(assumeInside: true)
    private var hideWork: DispatchWorkItem?
    private(set) var sidebarPeeking = false
    var commandBar: CommandBarView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let commandBar { addSubview(commandBar) }
            if commandBar == nil, sidebarPeeking, !peekTracker.containsMouse { schedulePeekHide() }
            needsLayout = true
        }
    }
    var sidebarWidth = Metrics.sidebarWidth { didSet { needsLayout = true } }
    private(set) var sidebarOnRight = false
    private var pendingSide: Bool?

    func setSidebarOnRight(_ right: Bool, animated: Bool) {
        guard right != (pendingSide ?? sidebarOnRight) else { return }
        endPeek(animated: false)
        guard animated, !sidebarHidden, !contentFullscreen, !Motion.reduced, window != nil else {
            commitSide(right)
            return
        }
        let sliding = pendingSide != nil
        pendingSide = right
        guard !sliding else { return }
        animateDock(to: 0, keepingPendingSide: true) { [weak self] in
            guard let self else { return }
            self.commitPendingSide()
            self.animateDock(to: self.sidebarHidden ? 0 : 1)
        }
    }

    private func commitSide(_ right: Bool) {
        pendingSide = nil
        sidebarOnRight = right
        sidebar.isOnRight = right
        needsLayout = true
    }

    private func commitPendingSide() {
        if let pendingSide { commitSide(pendingSide) }
    }
    var sidebarHidden = false {
        didSet {
            guard sidebarHidden != oldValue else { return }
            let fromPeek = sidebarPeeking && !sidebarHidden
            endPeek(animated: false)
            dockFromPeek = fromPeek
            animateDock(to: sidebarHidden ? 0 : 1)
        }
    }
    private var dockProgress: CGFloat = 1
    private var dockFromPeek = false
    private var dockTicker: FrameTicker?
    var contentFullscreen = false { didSet { needsLayout = true; card.isFullBleed = contentFullscreen } }
    var frameless = false { didSet { if frameless != oldValue { needsLayout = true } } }
    private(set) var frameColor: NSColor = Palette.ink
    private(set) var frameOpacity: CGFloat = 1
    private var shownOpacity: CGFloat = 1
    private var toast: ToastView?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        backdrop.tintColor = frameColor.cgColor
        addSubview(backdrop)
        addSubview(card)
        addSubview(sidebar)
        addSubview(resizeHandle)
        addSubview(edgeTracker)
        addSubview(peekTracker)
        sidebar.wantsLayer = true
        edgeTracker.onEnter = { [weak self] in self?.beginPeek() }
        peekTracker.onEnter = { [weak self] in self?.cancelPeekHide() }
        peekTracker.onExit = { [weak self] in
            guard let self, self.commandBar == nil else { return }
            self.schedulePeekHide()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func setFrameColor(_ color: NSColor, opacity: CGFloat = 1, animated: Bool = true) {
        frameColor = color
        frameOpacity = min(max(opacity, Palette.minimumOpacity), 1)
        Palette.frameIsVeryLight = color.relativeLuminance > 0.85
        if let window {
            let name: NSAppearance.Name = color.isDarkFrame ? .darkAqua : .aqua
            if window.appearance?.name != name { window.appearance = NSAppearance(named: name) }
        }
        redisplayTree()
        styleSidebar(floating: sidebarPeeking)
        CATransaction.begin()
        CATransaction.setAnimationDuration(animated && !Motion.reduced ? 0.25 : 0)
        CATransaction.setDisableActions(!animated || Motion.reduced)
        // Stay translucent until a fade back to opaque has finished.
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated { self?.updateTranslucency() }
        }
        applyTint(color, opacity: frameOpacity)
        toast?.fillColor = toastFill
        if sidebarPeeking { sidebar.floatingTint = color }
        CATransaction.commit()
    }

    // Cheap per-frame tint used while a space swipe is in flight; setFrameColor applies it fully.
    func previewFrameColor(_ color: NSColor, opacity: CGFloat = 1) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        applyTint(color, opacity: min(max(opacity, Palette.minimumOpacity), 1))
        if sidebarPeeking { sidebar.floatingTint = color }
        CATransaction.commit()
    }

    private func applyTint(_ color: NSColor, opacity: CGFloat) {
        shownOpacity = opacity
        if opacity < 1 { setTranslucent(true) }
        backdrop.tintColor = opacity < 1 ? Palette.frameWash(color, opacity: opacity).cgColor : color.cgColor
        card.solidBase = opacity < 1 ? color : nil
    }

    private func updateTranslucency() {
        if shownOpacity >= 1 { setTranslucent(false) }
    }

    private func setTranslucent(_ translucent: Bool) {
        backdrop.blursBehindWindow = translucent
        (window as? BrowserWindow)?.isTranslucent = translucent
    }

    override func layout() {
        super.layout()
        let inset = Metrics.cardInset
        let w = sidebarWidth
        let h = bounds.height
        sidebar.isHidden = contentFullscreen || (!sidebarPeeking && dockProgress == 0)
        resizeHandle.isHidden = contentFullscreen || sidebarHidden || dockProgress < 1
        edgeTracker.isHidden = !sidebarHidden || contentFullscreen || sidebarPeeking
        peekTracker.isHidden = !sidebarPeeking
        let floating = NSRect(x: inset, y: inset, width: w, height: h - 2 * inset)
        let edge = frameless ? 0 : inset
        let fullCard = bounds.insetBy(dx: edge, dy: edge)
        let allCorners: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        card.roundedCorners = frameless ? [] : allCorners
        backdrop.frame = bounds
        if contentFullscreen {
            card.frame = bounds
        } else if sidebarPeeking {
            card.frame = fullCard
            sidebar.frame = mirrored(floating)
        } else {
            let docked = NSRect(x: 0, y: 0, width: w, height: h)
            let dockedCard = NSRect(x: w, y: edge, width: bounds.width - w - edge, height: h - 2 * edge)
            let hidden = dockFromPeek ? floating : NSRect(x: -w, y: 0, width: w, height: h)
            sidebar.frame = mirrored(Self.lerp(hidden, docked, dockProgress))
            card.frame = mirrored(Self.lerp(fullCard, dockedCard, dockProgress).integral)
            let overlap = SidebarResizeHandle.overlap
            resizeHandle.frame = mirrored(NSRect(x: w - Metrics.padding, y: Metrics.titlebarHeight, width: Metrics.padding + overlap, height: h - Metrics.titlebarHeight))
            resizeHandle.mirrored = sidebarOnRight
            resizeHandle.bottomInset = edge
        }
        edgeTracker.frame = mirrored(NSRect(x: 0, y: 0, width: inset + 4, height: h))
        let reach = sidebarOnRight ? bounds.width - sidebar.frame.minX : sidebar.frame.maxX
        peekTracker.frame = mirrored(NSRect(x: 0, y: 0, width: reach + 16, height: h))
        commandBar?.frame = bounds
        if let toast { toast.setFrameOrigin(toastOrigin(for: toast)) }
        updateChrome()
    }

    private func mirrored(_ rect: NSRect) -> NSRect {
        guard sidebarOnRight else { return rect }
        return NSRect(x: bounds.width - rect.maxX, y: rect.minY, width: rect.width, height: rect.height)
    }

    private var peekOffset: CGFloat {
        sidebarOnRight ? bounds.width - sidebar.frame.minX + 20 : -(sidebar.frame.maxX + 20)
    }

    func showToast(_ message: String, icon: String? = nil, action: ToastAction? = nil, duration: TimeInterval = 2.5) {
        showToast(ToastView(message: message, icon: icon, action: action, duration: duration))
    }

    func showToast(_ newToast: ToastView) {
        toast?.wasReplaced = true
        toast?.dismiss()
        toast = newToast
        newToast.fillColor = toastFill
        newToast.onDismiss = { [weak self, weak newToast] in
            if self?.toast === newToast { self?.toast = nil }
        }
        newToast.present(in: self, at: toastOrigin(for: newToast))
    }

    var toastFill: NSColor { Palette.opaque(Palette.surface, on: frameColor, appearance: effectiveAppearance) }

    private func toastOrigin(for toast: ToastView) -> NSPoint {
        NSPoint(x: card.frame.maxX - 14 - toast.frame.width, y: card.frame.minY + 14)
    }

    private static func lerp(_ a: NSRect, _ b: NSRect, _ t: CGFloat) -> NSRect {
        NSRect(x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
               width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
    }

    private func animateDock(to target: CGFloat, keepingPendingSide: Bool = false, completion: (() -> Void)? = nil) {
        if !keepingPendingSide { commitPendingSide() }
        dockTicker?.stop()
        dockTicker = nil
        let start = dockProgress
        guard !Motion.reduced, window != nil, start != target else {
            dockProgress = target
            dockFromPeek = false
            needsLayout = true
            completion?()
            return
        }
        let duration = 0.2 * Double(abs(target - start))
        let began = CACurrentMediaTime()
        dockTicker = FrameTicker(view: self) { [weak self] now in
            guard let self else { return false }
            let t = min(1, (now - began) / duration)
            self.dockProgress = start + (target - start) * CGFloat(Motion.slide(t))
            if t >= 1 {
                self.dockProgress = target
                self.dockFromPeek = false
                self.dockTicker = nil
            }
            self.needsLayout = true
            self.layoutSubtreeIfNeeded()
            if t >= 1 { completion?() }
            return t < 1
        }
    }

    // MARK: Sidebar peek

    private func beginPeek() {
        cancelPeekHide()
        guard sidebarHidden, !contentFullscreen, !sidebarPeeking else { return }
        sidebarPeeking = true
        styleSidebar(floating: true)
        needsLayout = true
        layoutSubtreeIfNeeded()
        updateChrome()
        sidebar.layer?.removeAnimation(forKey: "peek")
        guard !Motion.reduced, let layer = sidebar.layer else { return }
        let slide = CABasicAnimation(keyPath: "transform.translation.x")
        slide.fromValue = peekOffset
        slide.toValue = 0
        slide.duration = 0.22
        slide.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
        layer.add(slide, forKey: "peek")
    }

    private func schedulePeekHide() {
        cancelPeekHide()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.sidebarPeeking else { return }
                if self.peekTracker.containsMouse { return }
                if let window = self.window as? BrowserWindow, window.attachedSheet != nil || window.hasPopupChildWindow {
                    self.schedulePeekHide()
                    return
                }
                self.endPeek(animated: true)
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func cancelPeekHide() {
        hideWork?.cancel()
        hideWork = nil
    }

    private func endPeek(animated: Bool) {
        cancelPeekHide()
        guard sidebarPeeking else { return }
        let finish = { [weak self] in
            guard let self else { return }
            self.sidebar.layer?.removeAnimation(forKey: "peek")
            self.sidebarPeeking = false
            self.styleSidebar(floating: false)
            self.needsLayout = true
            self.updateChrome()
        }
        guard animated, !Motion.reduced, let layer = sidebar.layer else {
            finish()
            return
        }
        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { finish() } }
        let slide = CABasicAnimation(keyPath: "transform.translation.x")
        slide.fromValue = 0
        slide.toValue = peekOffset
        slide.duration = 0.18
        slide.timingFunction = CAMediaTimingFunction(name: .easeIn)
        slide.fillMode = .forwards
        slide.isRemovedOnCompletion = false
        layer.add(slide, forKey: "peek")
        CATransaction.commit()
    }

    private func styleSidebar(floating: Bool) {
        guard let layer = sidebar.layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sidebar.floatingTint = floating ? frameColor : nil
        layer.cornerRadius = floating ? Metrics.cardRadius : 0
        layer.cornerCurve = .continuous
        layer.borderWidth = floating ? 0.5 : 0
        layer.borderColor = sidebar.cg(Palette.white(0x24))
        layer.shadowOpacity = floating ? Metrics.shadowOpacity : 0
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowRadius = Metrics.shadowRadius
        layer.shadowOffset = Metrics.shadowOffset
        layer.masksToBounds = false
        CATransaction.commit()
    }

    private func updateChrome() {
        guard let window = window as? BrowserWindow else { return }
        window.trafficLightsHidden = sidebar.isHidden || contentFullscreen
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        (window as? BrowserWindow)?.isTranslucent = shownOpacity < 1
        updateChrome()
    }
}

// Close, minimise and zoom buttons that live in an ordinary view, so they move with the sidebar.
@MainActor
final class WindowButtonsView: NSView {
    private let buttons: [NSButton]
    private var hovered = false
    private var observers: [NSObjectProtocol] = []

    override init(frame: NSRect) {
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
        buttons = [.closeButton, .miniaturizeButton, .zoomButton].compactMap { NSWindow.standardWindowButton($0, for: style) }
        super.init(frame: frame)
        buttons.forEach(addSubview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    var fittingWidth: CGFloat {
        guard let last = buttons.last else { return 0 }
        return CGFloat(buttons.count - 1) * pitch + last.frame.width
    }

    private var pitch: CGFloat { (window as? BrowserWindow)?.buttonPitch ?? 20 }

    override func layout() {
        super.layout()
        for (index, button) in buttons.enumerated() {
            button.setFrameOrigin(NSPoint(x: CGFloat(index) * pitch, y: ((bounds.height - button.frame.height) / 2).rounded()))
        }
    }

    // AppKit asks the buttons' superview whether to draw the glyphs on all three while one is hovered.
    @objc(_mouseInGroup:) func mouseInGroup(_ button: NSButton) -> Bool { hovered }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { setHovered(true) }
    override func mouseExited(with event: NSEvent) { setHovered(false) }

    private func setHovered(_ value: Bool) {
        hovered = value
        buttons.forEach { $0.needsDisplay = true }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let window else { return }
        let names: [Notification.Name] = [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                                          NSWindow.didBecomeMainNotification, NSWindow.didResignMainNotification]
        observers = names.map {
            NotificationCenter.default.addObserver(forName: $0, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if self?.window?.isKeyWindow == false { self?.setHovered(false) }
                    self?.buttons.forEach { $0.needsDisplay = true }
                }
            }
        }
        needsLayout = true
    }
}
