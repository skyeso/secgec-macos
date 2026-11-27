import AppKit
import SecgecCore

public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var monitor: SelectionMonitor!
    private var popupController: PopupBarController!
    private var permissionCheckTimer: Timer?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        popupController = PopupBarController()
        monitor = SelectionMonitor(settings: .shared, extractor: .shared)

        monitor.isPointInsidePopup = { [weak self] point in
            self?.popupController.containsScreenPoint(point) ?? false
        }
        monitor.onShouldDismiss = { [weak self] in
            self?.popupController.dismiss()
        }
        monitor.onSelectionDetected = { [weak self] context in
            self?.popupController.show(for: context)
        }

        AppSettings.shared.onChange = { [weak self] in
            self?.monitor.reconfigure()
            self?.syncStatusBarVisibility()
        }

        trackFrontmostExternalApp()
        AppSettings.shared.ensureDefaultLaunchAtLogin()
        syncStatusBarVisibility()
        checkInitialAccessibilityPermission()
        monitor.start()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        popupController.dismiss()
        NSApp.activate(ignoringOtherApps: true)
        let menu = SettingsMenuBuilder.shared.buildMenu()
        let mouse = NSEvent.mouseLocation
        menu.popUp(positioning: nil, at: mouse, in: nil)
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        permissionCheckTimer?.invalidate()
        permissionCheckTimer = nil
        monitor?.stop()
        popupController?.dismiss()
    }

    private func syncStatusBarVisibility() {
        let trusted = TextExtractor.isAccessibilityTrusted()
        // Show warning icon temporarily ONLY while waiting for Accessibility permission, or if user explicitly enabled status bar icon
        let shouldShow = AppSettings.shared.showStatusBarIcon || !trusted

        if shouldShow {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                if let button = item.button {
                    button.target = self
                    button.action = #selector(statusBarClicked(_:))
                    button.sendAction(on: [.leftMouseDown, .rightMouseUp])
                }
                statusItem = item
            }
            updateStatusBarAppearance()
        } else if let existing = statusItem {
            NSStatusBar.system.removeStatusItem(existing)
            statusItem = nil
        }
    }

    private func updateStatusBarAppearance() {
        guard let button = statusItem?.button else { return }
        let trusted = TextExtractor.isAccessibilityTrusted()
        let paused = AppSettings.shared.isPaused

        let symbolName = trusted ? "contextualmenu.and.cursorarrow" : "exclamationmark.triangle"
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Seçgeç") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
            let configured = img.withSymbolConfiguration(cfg) ?? img
            configured.isTemplate = true
            button.image = configured
        } else {
            button.title = "✨"
        }

        button.appearsDisabled = paused || !trusted
        if !trusted {
            button.toolTip = "Seçgeç — Erişilebilirlik İzni Bekleniyor"
        } else if paused {
            button.toolTip = "Seçgeç — Duraklatıldı"
        } else {
            button.toolTip = "Seçgeç — Metin Seçim Araç Çubuğu"
        }
    }

    @objc private func statusBarClicked(_ sender: NSStatusBarButton) {
        popupController.dismiss()
        updateStatusBarAppearance()
        let menu = SettingsMenuBuilder.shared.buildMenu()
        statusItem?.menu = menu
        sender.performClick(nil)
        statusItem?.menu = nil
    }

    private func trackFrontmostExternalApp() {
        if let current = NSWorkspace.shared.frontmostApplication,
           let bid = current.bundleIdentifier,
           bid != Bundle.main.bundleIdentifier {
            SettingsMenuBuilder.shared.lastActiveExternalApp = (current.localizedName ?? bid, bid)
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bid = app.bundleIdentifier,
                  bid != Bundle.main.bundleIdentifier else {
                return
            }
            SettingsMenuBuilder.shared.lastActiveExternalApp = (app.localizedName ?? bid, bid)
        }
    }

    private func checkInitialAccessibilityPermission() {
        guard !TextExtractor.isAccessibilityTrusted() else { return }

        _ = TextExtractor.isAccessibilityTrusted(prompt: true)

        permissionCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            if TextExtractor.isAccessibilityTrusted() {
                timer.invalidate()
                self?.permissionCheckTimer = nil
                self?.syncStatusBarVisibility()
                self?.monitor.reconfigure()
            }
        }
    }
}
