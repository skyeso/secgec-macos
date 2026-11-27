import AppKit
import SecgecCore

private final class PopupPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class BarItemButton: NSView {
    private let symbolName: String?
    private let labelText: String?
    private let onClick: () -> Void
    private let onRightClick: ((NSEvent, NSView) -> Void)?

    private var isHovered = false {
        didSet {
            if oldValue != isHovered {
                needsDisplay = true
            }
        }
    }
    private var isPressed = false {
        didSet {
            if oldValue != isPressed {
                needsDisplay = true
            }
        }
    }

    init(
        symbolName: String?,
        labelText: String?,
        toolTip: String,
        onClick: @escaping () -> Void,
        onRightClick: ((NSEvent, NSView) -> Void)? = nil
    ) {
        self.symbolName = symbolName
        self.labelText = labelText
        self.onClick = onClick
        self.onRightClick = onRightClick
        super.init(frame: .zero)
        self.toolTip = toolTip
        setupSubviews()
        setupTracking()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    private func setupSubviews() {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false

        if let sym = symbolName,
           let img = NSImage(systemSymbolName: sym, accessibilityDescription: labelText) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
            let imageView = NSImageView(image: img.withSymbolConfiguration(cfg) ?? img)
            imageView.contentTintColor = .white
            imageView.imageScaling = .scaleProportionallyDown
            stack.addArrangedSubview(imageView)
        }

        if let text = labelText, !text.isEmpty {
            let tf = NSTextField(labelWithString: text)
            tf.font = .systemFont(ofSize: 11.5, weight: .medium)
            tf.textColor = NSColor.white.withAlphaComponent(0.95)
            tf.lineBreakMode = .byClipping
            stack.addArrangedSubview(tf)
        }

        addSubview(stack)

        let horizontalPad: CGFloat = (labelText != nil && !(labelText?.isEmpty ?? true)) ? 9 : 8
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontalPad),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontalPad),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 28),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 30)
        ])
    }

    private func setupTracking() {
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
    }

    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        if inside {
            onClick()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        isPressed = false
        onRightClick?(event, self)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isHovered || isPressed else { return }
        let inset = bounds.insetBy(dx: 2, dy: 2)
        let path = NSBezierPath(roundedRect: inset, xRadius: 6, yRadius: 6)
        let alpha: CGFloat = isPressed ? 0.26 : 0.15
        NSColor.white.withAlphaComponent(alpha).setFill()
        path.fill()
    }
}

public final class PopupBarController {
    private var panel: PopupPanel!
    private var effectView: NSVisualEffectView!
    private var contentStack: NSStackView!

    private var currentContext: SelectionContext?
    private var dismissMonitors: [Any] = []
    private var workspaceObserver: NSObjectProtocol?
    private var autoHideWorkItem: DispatchWorkItem?

    public init() {
        setupPanel()
    }

    deinit {
        removeDismissMonitors()
    }

    public var isVisible: Bool {
        panel.isVisible
    }

    public func containsScreenPoint(_ point: NSPoint) -> Bool {
        guard panel.isVisible else { return false }
        return panel.frame.insetBy(dx: -4, dy: -4).contains(point)
    }

    public func show(for context: SelectionContext) {
        autoHideWorkItem?.cancel()
        autoHideWorkItem = nil

        let actions = ActionBuilder.actions(for: context, settings: .shared)
        guard !actions.isEmpty else {
            dismiss()
            return
        }

        currentContext = context
        rebuildMainBar(actions: actions, context: context)
        positionAndPresent(around: context.anchorPoint, animated: !panel.isVisible)
        installDismissMonitors()
    }

    public func dismiss() {
        autoHideWorkItem?.cancel()
        autoHideWorkItem = nil
        removeDismissMonitors()
        currentContext = nil
        if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    // MARK: - Panel Setup

    private func setupPanel() {
        panel = PopupPanel(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 32),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.level = .popUpMenu
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.appearance = NSAppearance(named: .vibrantDark)

        effectView = NSVisualEffectView()
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 9
        effectView.layer?.masksToBounds = true
        effectView.layer?.borderWidth = 0.75
        effectView.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor

        contentStack = NSStackView()
        contentStack.orientation = .horizontal
        contentStack.alignment = .centerY
        contentStack.spacing = 0
        contentStack.edgeInsets = NSEdgeInsets(top: 2, left: 3, bottom: 2, right: 3)
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        effectView.addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            contentStack.topAnchor.constraint(equalTo: effectView.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: effectView.bottomAnchor)
        ])

        panel.contentView = effectView
    }

    // MARK: - Bar Content Builders

    private func clearStack() {
        for sub in contentStack.arrangedSubviews {
            contentStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }
    }

    private func makeDivider() -> NSView {
        let div = NSView()
        div.wantsLayer = true
        div.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor
        div.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            div.widthAnchor.constraint(equalToConstant: 1),
            div.heightAnchor.constraint(equalToConstant: 16)
        ])
        return div
    }

    private func rebuildMainBar(actions: [BarAction], context: SelectionContext) {
        clearStack()
        let showLabels = AppSettings.shared.barStyle == .iconsAndLabels

        if AppSettings.shared.showCharCount {
            let badge = NSTextField(labelWithString: "\(context.charCount) krk")
            badge.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
            badge.textColor = NSColor.white.withAlphaComponent(0.55)
            badge.toolTip = "\(context.wordCount) kelime · \(context.charCount) karakter"

            let wrapper = NSView()
            badge.translatesAutoresizingMaskIntoConstraints = false
            wrapper.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 7),
                badge.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -6),
                badge.centerYAnchor.constraint(equalTo: wrapper.centerYAnchor),
                wrapper.heightAnchor.constraint(equalToConstant: 28)
            ])
            contentStack.addArrangedSubview(wrapper)
            contentStack.addArrangedSubview(makeDivider())
        }

        for (idx, action) in actions.enumerated() {
            if idx > 0 {
                contentStack.addArrangedSubview(makeDivider())
            }
            let btn = BarItemButton(
                symbolName: action.symbolName,
                labelText: showLabels ? action.title : nil,
                toolTip: action.toolTip,
                onClick: { [weak self] in
                    self?.perform(action: action)
                },
                onRightClick: { [weak self] event, view in
                    self?.presentSettingsMenu(with: event, in: view)
                }
            )
            contentStack.addArrangedSubview(btn)
        }
    }

    private func rebuildCaseSubmenu(for context: SelectionContext) {
        clearStack()

        let backBtn = BarItemButton(
            symbolName: "chevron.left",
            labelText: nil,
            toolTip: "Geri"
        ) { [weak self] in
            guard let self = self, let ctx = self.currentContext else { return }
            let actions = ActionBuilder.actions(for: ctx, settings: .shared)
            self.rebuildMainBar(actions: actions, context: ctx)
            self.recenterKeepingAnchor()
        }
        contentStack.addArrangedSubview(backBtn)

        for style in CaseTransformStyle.allCases {
            contentStack.addArrangedSubview(makeDivider())
            let btn = BarItemButton(
                symbolName: nil,
                labelText: style.label,
                toolTip: style.toolTip
            ) { [weak self] in
                self?.applyCaseTransform(style)
            }
            contentStack.addArrangedSubview(btn)
        }

        recenterKeepingAnchor()
    }

    private func showFlashAndDismiss(message: String) {
        clearStack()
        let okBtn = BarItemButton(
            symbolName: "checkmark",
            labelText: message,
            toolTip: message,
            onClick: {}
        )
        contentStack.addArrangedSubview(okBtn)
        recenterKeepingAnchor()

        let work = DispatchWorkItem { [weak self] in
            self?.dismiss()
        }
        autoHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(220), execute: work)
    }

    private func presentSettingsMenu(with event: NSEvent, in view: NSView) {
        let menu = SettingsMenuBuilder.shared.buildMenu()
        NSMenu.popUpContextMenu(menu, with: event, for: view)
        dismiss()
    }

    // MARK: - Action Execution

    private func perform(action: BarAction) {
        guard let context = currentContext else {
            dismiss()
            return
        }

        switch action.behavior {
        case .showCaseSubmenu:
            rebuildCaseSubmenu(for: context)
            return

        case .openURL(let url):
            dismiss()
            NSWorkspace.shared.open(url)

        case .sendEmail(let email):
            dismiss()
            if let mailURL = URL(string: "mailto:\(email)") {
                NSWorkspace.shared.open(mailURL)
            }

        case .revealFile(let path):
            dismiss()
            let fileURL = URL(fileURLWithPath: path)
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])

        case .copy:
            TextExtractor.shared.copyToClipboard(context.text)
            if action.showsConfirmationFlash {
                showFlashAndDismiss(message: "")
            } else {
                dismiss()
            }

        case .cut:
            dismiss()
            TextExtractor.shared.cutSelection(in: context)

        case .paste:
            dismiss()
            TextExtractor.shared.pasteIntoSelection(in: context)

        case .search:
            dismiss()
            if let url = AppSettings.shared.searchEngine.searchURL(for: context.trimmedText) {
                NSWorkspace.shared.open(url)
            }

        case .translate:
            dismiss()
            if let url = ActionBuilder.translationURL(for: context.trimmedText) {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func applyCaseTransform(_ style: CaseTransformStyle) {
        guard let context = currentContext else {
            dismiss()
            return
        }
        let transformed = style.apply(to: context.text)
        if context.isEditable {
            dismiss()
            TextExtractor.shared.replaceSelection(with: transformed, in: context)
        } else {
            TextExtractor.shared.copyToClipboard(transformed)
            showFlashAndDismiss(message: "Kopyalandı")
        }
    }

    // MARK: - Positioning

    private func positionAndPresent(around anchor: NSPoint, animated: Bool) {
        effectView.layoutSubtreeIfNeeded()
        let fitting = contentStack.fittingSize
        let width = max(fitting.width, 36)
        let height = max(fitting.height, 32)

        let screen = NSScreen.screens.first(where: { NSMouseInRect(anchor, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let verticalOffset: CGFloat = 14

        // Place above cursor by default; flip below cursor if too close to top edge
        var x = round(anchor.x - width * 0.5)
        var y = round(anchor.y + verticalOffset)
        if y + height > visible.maxY - 6 {
            y = round(anchor.y - height - 22)
        }

        x = min(max(x, visible.minX + 6), visible.maxX - width - 6)
        y = min(max(y, visible.minY + 6), visible.maxY - height - 6)

        let targetFrame = NSRect(x: x, y: y, width: width, height: height)

        if animated {
            let startFrame = targetFrame.offsetBy(dx: 0, dy: -3)
            panel.alphaValue = 0
            panel.setFrame(startFrame, display: true)
            panel.orderFrontRegardless()

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.10
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1.0
                panel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            panel.alphaValue = 1.0
            panel.setFrame(targetFrame, display: true)
            panel.orderFrontRegardless()
        }
    }

    private func recenterKeepingAnchor() {
        guard let anchor = currentContext?.anchorPoint else { return }
        positionAndPresent(around: anchor, animated: false)
    }

    // MARK: - Temporary Auto-Dismiss Monitors (Zero Cost When Hidden)

    private func installDismissMonitors() {
        guard dismissMonitors.isEmpty else { return }

        // Only monitor mouse/scroll events globally — never .keyDown, which triggers a separate Input Monitoring TCC prompt!
        if let m = NSEvent.addGlobalMonitorForEvents(
            matching: [.rightMouseDown, .otherMouseDown, .scrollWheel],
            handler: { [weak self] _ in
                self?.dismiss()
            }
        ) {
            dismissMonitors.append(m)
        }

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.dismiss()
        }
    }

    private func removeDismissMonitors() {
        for m in dismissMonitors {
            NSEvent.removeMonitor(m)
        }
        dismissMonitors.removeAll()

        if let obs = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            workspaceObserver = nil
        }
    }
}
