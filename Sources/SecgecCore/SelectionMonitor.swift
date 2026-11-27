import AppKit
import Foundation

public final class SelectionMonitor {
    public var onSelectionDetected: ((SelectionContext) -> Void)?
    public var onShouldDismiss: (() -> Void)?
    public var isPointInsidePopup: ((NSPoint) -> Bool)?

    private let settings: AppSettings
    private let extractor: TextExtractor

    private var mouseDownMonitor: Any?
    private var mouseUpMonitor: Any?

    private var downPoint: NSPoint = .zero
    private var downTime: TimeInterval = 0
    private var downPID: pid_t = 0
    private var downBundleID: String?
    private var downWindowOrigin: CGPoint?
    private var hasActiveMouseDown = false

    private var pendingWorkItem: DispatchWorkItem?
    private var generation: UInt64 = 0

    public init(settings: AppSettings = .shared, extractor: TextExtractor = .shared) {
        self.settings = settings
        self.extractor = extractor
    }

    deinit {
        stop()
    }

    public func start() {
        stop()
        guard !settings.isPaused else { return }

        mouseDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] event in
            self?.handleMouseDown(event)
        }

        mouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] event in
            self?.handleMouseUp(event)
        }
    }

    public func stop() {
        pendingWorkItem?.cancel()
        pendingWorkItem = nil
        hasActiveMouseDown = false

        if let m = mouseDownMonitor {
            NSEvent.removeMonitor(m)
            mouseDownMonitor = nil
        }
        if let m = mouseUpMonitor {
            NSEvent.removeMonitor(m)
            mouseUpMonitor = nil
        }
    }

    public func reconfigure() {
        if settings.isPaused {
            stop()
            onShouldDismiss?()
        } else if mouseDownMonitor == nil {
            start()
        }
    }

    private func handleMouseDown(_ event: NSEvent) {
        pendingWorkItem?.cancel()
        pendingWorkItem = nil
        generation &+= 1

        let loc = NSEvent.mouseLocation
        if isPointInsidePopup?(loc) == true {
            hasActiveMouseDown = false
            return
        }

        onShouldDismiss?()

        guard !settings.isPaused,
              let frontApp = NSWorkspace.shared.frontmostApplication else {
            hasActiveMouseDown = false
            return
        }

        let bundleID = frontApp.bundleIdentifier
        if settings.isBundleExcluded(bundleID) {
            hasActiveMouseDown = false
            return
        }

        downPoint = loc
        downTime = ProcessInfo.processInfo.systemUptime
        downPID = frontApp.processIdentifier
        downBundleID = bundleID
        downWindowOrigin = extractor.focusedWindowOrigin(for: downPID)
        hasActiveMouseDown = true
    }

    private func handleMouseUp(_ event: NSEvent) {
        guard hasActiveMouseDown, !settings.isPaused else { return }
        hasActiveMouseDown = false

        let upPoint = NSEvent.mouseLocation
        if isPointInsidePopup?(upPoint) == true {
            return
        }

        let elapsed = ProcessInfo.processInfo.systemUptime - downTime
        guard elapsed <= 20.0 else { return }

        let dx = upPoint.x - downPoint.x
        let dy = upPoint.y - downPoint.y
        let distance = hypot(dx, dy)
        let clickCount = event.clickCount
        let flags = event.modifierFlags

        // Check trigger mode preferences
        switch settings.triggerMode {
        case .optionKeyOnly:
            guard flags.contains(.option) else { return }
        case .doubleClickOnly:
            guard clickCount >= 2 else { return }
        case .automatic:
            break
        }

        let isMultiClickSelection = clickCount >= 2 && distance < 12.0
        let isDragSelection = distance >= 6.0 && elapsed >= 0.045
        let isShiftClickSelection = clickCount == 1 && flags.contains(.shift) && distance < 12.0

        guard isMultiClickSelection || isDragSelection || isShiftClickSelection else {
            return
        }

        let capturedPID = downPID
        let capturedBundleID = downBundleID
        let capturedWinOrigin = downWindowOrigin
        let currentGen = generation
        let allowFallback = settings.useClipboardFallback && (isMultiClickSelection || isDragSelection || isShiftClickSelection)

        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.generation == currentGen else { return }

            // Verify the frontmost app hasn't changed and the window wasn't dragged!
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == capturedPID else {
                return
            }
            if let beforeOrigin = capturedWinOrigin,
               let afterOrigin = self.extractor.focusedWindowOrigin(for: capturedPID) {
                let winMoved = hypot(afterOrigin.x - beforeOrigin.x, afterOrigin.y - beforeOrigin.y)
                if winMoved > 2.0 {
                    return
                }
            }

            self.extractor.extractSelection(
                sourcePID: capturedPID,
                bundleID: capturedBundleID,
                mouseUpPoint: upPoint,
                allowClipboardFallback: allowFallback
            ) { [weak self] context in
                guard let self = self,
                      self.generation == currentGen,
                      let context = context else {
                    return
                }
                self.onSelectionDetected?(context)
            }
        }

        pendingWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(35), execute: work)
    }
}
