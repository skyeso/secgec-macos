import Foundation
import ServiceManagement

public enum TriggerMode: String, CaseIterable {
    case automatic = "automatic"
    case optionKeyOnly = "optionKeyOnly"
    case doubleClickOnly = "doubleClickOnly"

    public var title: String {
        switch self {
        case .automatic:
            return "Her Metin Seçiminde"
        case .optionKeyOnly:
            return "Sadece ⌥ Option Basılıyken"
        case .doubleClickOnly:
            return "Sadece Çift Tıklamada"
        }
    }
}

public enum BarStyle: String, CaseIterable {
    case iconsOnly = "iconsOnly"
    case iconsAndLabels = "iconsAndLabels"

    public var title: String {
        switch self {
        case .iconsOnly:
            return "Sadece İkonlar (Kompakt)"
        case .iconsAndLabels:
            return "İkon + Etiket"
        }
    }
}

public enum SearchEngine: String, CaseIterable {
    case google = "google"
    case duckDuckGo = "duckduckgo"

    public var title: String {
        switch self {
        case .google: return "Google"
        case .duckDuckGo: return "DuckDuckGo"
        }
    }

    public func searchURL(for query: String) -> URL? {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        switch self {
        case .google:
            return URL(string: "https://www.google.com/search?q=\(encoded)")
        case .duckDuckGo:
            return URL(string: "https://duckduckgo.com/?q=\(encoded)")
        }
    }
}

public enum ActionKind: String, CaseIterable {
    case smartLinks = "smartLinks"
    case copy = "copy"
    case cut = "cut"
    case paste = "paste"
    case search = "search"
    case translate = "translate"
    case transformCase = "transformCase"

    public var menuTitle: String {
        switch self {
        case .smartLinks: return "Akıllı Bağlantı / E-posta / Dosya"
        case .copy: return "Kopyala"
        case .cut: return "Kes (Düzenlenebilir Alanda)"
        case .paste: return "Yapıştır (Düzenlenebilir Alanda)"
        case .search: return "Web'de Ara"
        case .translate: return "Çevir (TR ↔ EN)"
        case .transformCase: return "Harf Dönüştür (Aa)"
        }
    }

    public static let defaultEnabled: Set<String> = [
        ActionKind.smartLinks.rawValue,
        ActionKind.copy.rawValue,
        ActionKind.cut.rawValue,
        ActionKind.search.rawValue,
        ActionKind.translate.rawValue,
        ActionKind.transformCase.rawValue
    ]
}

public final class AppSettings {
    public static let shared = AppSettings()

    public static let builtinExcludedBundles: Set<String> = [
        "com.eso.secgec",
        "com.eso.atac",
        "com.agilebits.onepassword7",
        "com.1password.1password",
        "com.bitwarden.desktop",
        "org.keepassxc.keepassxc",
        "com.apple.screencaptureui",
        "com.apple.loginwindow",
        "com.apple.SecurityAgent"
    ]

    private let defaults: UserDefaults
    public var onChange: (() -> Void)?

    private enum Keys {
        static let isPaused = "secgec.isPaused"
        static let showStatusBarIcon = "secgec.showStatusBarIcon"
        static let didSetupDefaultLoginItem = "secgec.didSetupDefaultLoginItem"
        static let triggerMode = "secgec.triggerMode"
        static let barStyle = "secgec.barStyle"
        static let searchEngine = "secgec.searchEngine"
        static let useClipboardFallback = "secgec.useClipboardFallback"
        static let showCharCount = "secgec.showCharCount"
        static let enabledActions = "secgec.enabledActions"
        static let userExcludedBundles = "secgec.userExcludedBundles"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var showStatusBarIcon: Bool {
        get { defaults.bool(forKey: Keys.showStatusBarIcon) }
        set {
            defaults.set(newValue, forKey: Keys.showStatusBarIcon)
            onChange?()
        }
    }

    public var isPaused: Bool {
        get { defaults.bool(forKey: Keys.isPaused) }
        set {
            defaults.set(newValue, forKey: Keys.isPaused)
            onChange?()
        }
    }

    public var triggerMode: TriggerMode {
        get {
            guard let raw = defaults.string(forKey: Keys.triggerMode),
                  let mode = TriggerMode(rawValue: raw) else {
                return .automatic
            }
            return mode
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.triggerMode)
            onChange?()
        }
    }

    public var barStyle: BarStyle {
        get {
            guard let raw = defaults.string(forKey: Keys.barStyle),
                  let style = BarStyle(rawValue: raw) else {
                return .iconsOnly
            }
            return style
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.barStyle)
            onChange?()
        }
    }

    public var searchEngine: SearchEngine {
        get {
            guard let raw = defaults.string(forKey: Keys.searchEngine),
                  let engine = SearchEngine(rawValue: raw) else {
                return .google
            }
            return engine
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.searchEngine)
            onChange?()
        }
    }

    public var useClipboardFallback: Bool {
        get {
            if defaults.object(forKey: Keys.useClipboardFallback) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.useClipboardFallback)
        }
        set {
            defaults.set(newValue, forKey: Keys.useClipboardFallback)
            onChange?()
        }
    }

    public var showCharCount: Bool {
        get { defaults.bool(forKey: Keys.showCharCount) }
        set {
            defaults.set(newValue, forKey: Keys.showCharCount)
            onChange?()
        }
    }

    public var enabledActions: Set<String> {
        get {
            guard let arr = defaults.stringArray(forKey: Keys.enabledActions) else {
                return ActionKind.defaultEnabled
            }
            return Set(arr)
        }
        set {
            defaults.set(Array(newValue), forKey: Keys.enabledActions)
            onChange?()
        }
    }

    public func isActionEnabled(_ kind: ActionKind) -> Bool {
        enabledActions.contains(kind.rawValue)
    }

    public func toggleAction(_ kind: ActionKind) {
        var set = enabledActions
        if set.contains(kind.rawValue) {
            set.remove(kind.rawValue)
        } else {
            set.insert(kind.rawValue)
        }
        enabledActions = set
    }

    public var userExcludedBundles: Set<String> {
        get {
            guard let arr = defaults.stringArray(forKey: Keys.userExcludedBundles) else {
                return []
            }
            return Set(arr)
        }
        set {
            defaults.set(Array(newValue).sorted(), forKey: Keys.userExcludedBundles)
            onChange?()
        }
    }

    public func isBundleExcluded(_ bundleID: String?) -> Bool {
        guard let bundleID = bundleID, !bundleID.isEmpty else { return false }
        return Self.builtinExcludedBundles.contains(bundleID) || userExcludedBundles.contains(bundleID)
    }

    public func toggleBundleExclusion(_ bundleID: String) {
        guard !Self.builtinExcludedBundles.contains(bundleID) else { return }
        var set = userExcludedBundles
        if set.contains(bundleID) {
            set.remove(bundleID)
        } else {
            set.insert(bundleID)
        }
        userExcludedBundles = set
    }

    public static var legacyLaunchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.eso.secgec.plist")
    }

    public func removeLegacyLaunchAgentIfPresent() {
        let url = Self.legacyLaunchAgentURL
        if FileManager.default.fileExists(atPath: url.path) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            proc.arguments = ["bootout", "gui/\(getuid())", url.path]
            try? proc.run()
            proc.waitUntilExit()
            try? FileManager.default.removeItem(at: url)
        }
    }

    public func ensureDefaultLaunchAtLogin() {
        removeLegacyLaunchAgentIfPresent()
        guard Bundle.main.bundlePath == "/Applications/Seçgeç.app" else { return }
        if !defaults.bool(forKey: Keys.didSetupDefaultLoginItem) {
            defaults.set(true, forKey: Keys.didSetupDefaultLoginItem)
            _ = setLaunchAtLogin(true)
        } else if SMAppService.mainApp.status == .notRegistered {
            _ = setLaunchAtLogin(true)
        }
    }

    public var launchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    public func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        removeLegacyLaunchAgentIfPresent()
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            onChange?()
            return true
        } catch {
            return false
        }
    }
}
