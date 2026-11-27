import AppKit
import SecgecCore

public final class SettingsMenuBuilder: NSObject {
    public static let shared = SettingsMenuBuilder()

    public var lastActiveExternalApp: (name: String, bundleID: String)?

    public func buildMenu() -> NSMenu {
        let menu = NSMenu()
        let settings = AppSettings.shared
        let trusted = TextExtractor.isAccessibilityTrusted()

        // Status Header
        let statusTitle: String
        if !trusted {
            statusTitle = "Seçgeç — ⚠️ Erişilebilirlik İzni Gerekli"
        } else if settings.isPaused {
            statusTitle = "Seçgeç — Duraklatıldı"
        } else {
            statusTitle = "Seçgeç — Aktif"
        }
        let header = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        if !trusted {
            let permItem = NSMenuItem(
                title: "Erişilebilirlik İznini Aç…",
                action: #selector(requestAccessibilityPermission),
                keyEquivalent: ""
            )
            permItem.target = self
            permItem.image = NSImage(systemSymbolName: "lock.open", accessibilityDescription: nil)
            menu.addItem(permItem)
        }

        menu.addItem(.separator())

        // Pause / Resume
        let pauseTitle = settings.isPaused ? "Takibi Devam Ettir" : "Takibi Duraklat"
        let pauseItem = NSMenuItem(title: pauseTitle, action: #selector(togglePause), keyEquivalent: "")
        pauseItem.target = self
        menu.addItem(pauseItem)

        menu.addItem(.separator())

        // Trigger Mode Submenu
        let triggerParent = NSMenuItem(title: "Tetikleme Modu", action: nil, keyEquivalent: "")
        let triggerMenu = NSMenu()
        for mode in TriggerMode.allCases {
            let item = NSMenuItem(title: mode.title, action: #selector(selectTriggerMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (settings.triggerMode == mode) ? .on : .off
            triggerMenu.addItem(item)
        }
        triggerParent.submenu = triggerMenu
        menu.addItem(triggerParent)

        // Appearance Submenu
        let styleParent = NSMenuItem(title: "Görünüm", action: nil, keyEquivalent: "")
        let styleMenu = NSMenu()
        for style in BarStyle.allCases {
            let item = NSMenuItem(title: style.title, action: #selector(selectBarStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style.rawValue
            item.state = (settings.barStyle == style) ? .on : .off
            styleMenu.addItem(item)
        }
        styleMenu.addItem(.separator())
        let countItem = NSMenuItem(
            title: "Karakter Sayısını Göster",
            action: #selector(toggleCharCount),
            keyEquivalent: ""
        )
        countItem.target = self
        countItem.state = settings.showCharCount ? .on : .off
        styleMenu.addItem(countItem)

        let statusBarIconItem = NSMenuItem(
            title: "Üst Barda İkon Göster",
            action: #selector(toggleStatusBarIcon),
            keyEquivalent: ""
        )
        statusBarIconItem.target = self
        statusBarIconItem.state = settings.showStatusBarIcon ? .on : .off
        styleMenu.addItem(statusBarIconItem)

        styleParent.submenu = styleMenu
        menu.addItem(styleParent)

        // Enabled Actions Submenu
        let actionsParent = NSMenuItem(title: "Aktif Aksiyonlar", action: nil, keyEquivalent: "")
        let actionsMenu = NSMenu()
        for kind in ActionKind.allCases {
            let item = NSMenuItem(title: kind.menuTitle, action: #selector(toggleActionKind(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = kind.rawValue
            item.state = settings.isActionEnabled(kind) ? .on : .off
            actionsMenu.addItem(item)
        }
        actionsParent.submenu = actionsMenu
        menu.addItem(actionsParent)

        // Search Engine Submenu
        let searchParent = NSMenuItem(title: "Arama Motoru", action: nil, keyEquivalent: "")
        let searchMenu = NSMenu()
        for engine in SearchEngine.allCases {
            let item = NSMenuItem(title: engine.title, action: #selector(selectSearchEngine(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = engine.rawValue
            item.state = (settings.searchEngine == engine) ? .on : .off
            searchMenu.addItem(item)
        }
        searchParent.submenu = searchMenu
        menu.addItem(searchParent)

        // Exclusions & Advanced
        let advParent = NSMenuItem(title: "Gelişmiş & İstisnalar", action: nil, keyEquivalent: "")
        let advMenu = NSMenu()

        let fallbackItem = NSMenuItem(
            title: "Yedek Pano Okuması (Cmd+C Fallback)",
            action: #selector(toggleClipboardFallback),
            keyEquivalent: ""
        )
        fallbackItem.target = self
        fallbackItem.state = settings.useClipboardFallback ? .on : .off
        advMenu.addItem(fallbackItem)

        if let appInfo = lastActiveExternalApp,
           !AppSettings.builtinExcludedBundles.contains(appInfo.bundleID) {
            advMenu.addItem(.separator())
            let isExcluded = settings.userExcludedBundles.contains(appInfo.bundleID)
            let appToggle = NSMenuItem(
                title: "\"\(appInfo.name)\" Uygulamasında Devre Dışı Bırak",
                action: #selector(toggleExcludedApp(_:)),
                keyEquivalent: ""
            )
            appToggle.target = self
            appToggle.representedObject = appInfo.bundleID
            appToggle.state = isExcluded ? .on : .off
            advMenu.addItem(appToggle)
        }

        let userExclusions = settings.userExcludedBundles.sorted()
        if !userExclusions.isEmpty {
            advMenu.addItem(.separator())
            let clearItem = NSMenuItem(
                title: "Hariç Tutulanları Temizle (\(userExclusions.count))",
                action: #selector(clearExcludedApps),
                keyEquivalent: ""
            )
            clearItem.target = self
            advMenu.addItem(clearItem)
        }

        advParent.submenu = advMenu
        menu.addItem(advParent)

        // Launch at login
        let loginItem = NSMenuItem(
            title: "Mac Açıldığında Başlat",
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        loginItem.target = self
        loginItem.state = settings.launchAtLoginEnabled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Seçgeç'ten Çık", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    // MARK: - Menu Actions

    @objc private func requestAccessibilityPermission() {
        _ = TextExtractor.isAccessibilityTrusted(prompt: true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func togglePause() {
        AppSettings.shared.isPaused.toggle()
    }

    @objc private func selectTriggerMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = TriggerMode(rawValue: raw) else { return }
        AppSettings.shared.triggerMode = mode
    }

    @objc private func selectBarStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = BarStyle(rawValue: raw) else { return }
        AppSettings.shared.barStyle = style
    }

    @objc private func toggleCharCount() {
        AppSettings.shared.showCharCount.toggle()
    }

    @objc private func toggleStatusBarIcon() {
        AppSettings.shared.showStatusBarIcon.toggle()
    }

    @objc private func toggleActionKind(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let kind = ActionKind(rawValue: raw) else { return }
        AppSettings.shared.toggleAction(kind)
    }

    @objc private func selectSearchEngine(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let engine = SearchEngine(rawValue: raw) else { return }
        AppSettings.shared.searchEngine = engine
    }

    @objc private func toggleClipboardFallback() {
        AppSettings.shared.useClipboardFallback.toggle()
    }

    @objc private func toggleExcludedApp(_ sender: NSMenuItem) {
        guard let bundleID = sender.representedObject as? String else { return }
        AppSettings.shared.toggleBundleExclusion(bundleID)
    }

    @objc private func clearExcludedApps() {
        AppSettings.shared.userExcludedBundles = []
    }

    @objc private func toggleLaunchAtLogin() {
        let settings = AppSettings.shared
        settings.setLaunchAtLogin(!settings.launchAtLoginEnabled)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
