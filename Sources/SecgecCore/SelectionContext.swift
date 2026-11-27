import AppKit
import Foundation

public struct SelectionContext {
    public let text: String
    public let trimmedText: String
    public let sourcePID: pid_t
    public let bundleID: String?
    public let isEditable: Bool
    public let anchorPoint: NSPoint

    public let detectedURL: URL?
    public let detectedEmail: String?
    public let detectedFilePath: String?
    public let charCount: Int
    public let wordCount: Int

    public init(
        text: String,
        sourcePID: pid_t,
        bundleID: String?,
        isEditable: Bool,
        anchorPoint: NSPoint
    ) {
        let capped = text.count > 40_000 ? String(text.prefix(40_000)) : text
        self.text = capped
        let trimmed = capped.trimmingCharacters(in: .whitespacesAndNewlines)
        self.trimmedText = trimmed
        self.sourcePID = sourcePID
        self.bundleID = bundleID
        self.isEditable = isEditable
        self.anchorPoint = anchorPoint

        self.charCount = trimmed.count
        self.wordCount = trimmed.split(whereSeparator: \.isWhitespace).count

        if trimmed.count <= 2048 && !trimmed.contains(where: \.isNewline) {
            self.detectedEmail = Self.parseEmail(trimmed)
            self.detectedFilePath = Self.parseExistingFilePath(trimmed)
            self.detectedURL = (self.detectedEmail == nil && self.detectedFilePath == nil)
                ? Self.parseURL(trimmed)
                : nil
        } else {
            self.detectedEmail = nil
            self.detectedFilePath = nil
            self.detectedURL = nil
        }
    }

    private static func parseEmail(_ s: String) -> String? {
        guard !s.contains(" "), s.contains("@") else { return nil }
        let parts = s.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2,
              !parts[0].isEmpty,
              parts[1].contains("."),
              parts[1].count >= 4,
              !parts[1].hasPrefix("."),
              !parts[1].hasSuffix(".") else {
            return nil
        }
        return s
    }

    private static func parseExistingFilePath(_ s: String) -> String? {
        let cleaned = s.trimmingCharacters(in: CharacterSet(charactersIn: "\"'`"))
        guard cleaned.hasPrefix("/") || cleaned.hasPrefix("~/") else { return nil }
        let expanded = (cleaned as NSString).expandingTildeInPath
        guard expanded.count > 1, FileManager.default.fileExists(atPath: expanded) else {
            return nil
        }
        return expanded
    }

    private static func parseURL(_ s: String) -> URL? {
        guard !s.contains(where: \.isWhitespace) else { return nil }
        if s.lowercased().hasPrefix("http://") || s.lowercased().hasPrefix("https://") {
            guard let url = URL(string: s), url.host != nil else { return nil }
            return url
        }
        // Match bare domains like github.com/apple/swift or localhost:3000
        if s.hasPrefix("localhost:") || (s.contains(".") && !s.hasPrefix(".") && !s.hasSuffix(".")) {
            let hostCandidate = s.split(separator: "/").first.map(String.init) ?? s
            let hostParts = hostCandidate.split(separator: ":")[0].split(separator: ".")
            if hostCandidate.hasPrefix("localhost:") || (hostParts.count >= 2 && (hostParts.last?.count ?? 0) >= 2 && hostParts.last!.allSatisfy(\.isLetter)) {
                return URL(string: "https://\(s)")
            }
        }
        return nil
    }
}

public enum CaseTransformStyle: CaseIterable {
    case upper
    case lower
    case title
    case cleanWhitespace

    public var label: String {
        switch self {
        case .upper: return "BÜYÜK"
        case .lower: return "küçük"
        case .title: return "Başlık"
        case .cleanWhitespace: return "Düzelt"
        }
    }

    public var toolTip: String {
        switch self {
        case .upper: return "TÜMÜNÜ BÜYÜK HARF YAP"
        case .lower: return "tümünü küçük harf yap"
        case .title: return "Başlık Düzenine Çevir"
        case .cleanWhitespace: return "Fazla Boşlukları Temizle"
        }
    }

    public func apply(to input: String) -> String {
        let trLocale = Locale(identifier: "tr_TR")
        switch self {
        case .upper:
            return input.uppercased(with: trLocale)
        case .lower:
            return input.lowercased(with: trLocale)
        case .title:
            return input.lowercased(with: trLocale).capitalized(with: trLocale)
        case .cleanWhitespace:
            return input
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        }
    }
}

public struct BarAction {
    public enum Behavior {
        case openURL(URL)
        case sendEmail(String)
        case revealFile(String)
        case copy
        case cut
        case paste
        case search
        case translate
        case showCaseSubmenu
    }

    public let id: String
    public let title: String
    public let toolTip: String
    public let symbolName: String
    public let behavior: Behavior
    public let showsConfirmationFlash: Bool

    public init(
        id: String,
        title: String,
        toolTip: String,
        symbolName: String,
        behavior: Behavior,
        showsConfirmationFlash: Bool = false
    ) {
        self.id = id
        self.title = title
        self.toolTip = toolTip
        self.symbolName = symbolName
        self.behavior = behavior
        self.showsConfirmationFlash = showsConfirmationFlash
    }
}

public enum ActionBuilder {
    public static func actions(for context: SelectionContext, settings: AppSettings = .shared) -> [BarAction] {
        var list: [BarAction] = []

        if settings.isActionEnabled(.smartLinks) {
            if let url = context.detectedURL {
                list.append(BarAction(
                    id: "openURL",
                    title: "Aç",
                    toolTip: "Bağlantıyı Aç (\(url.host ?? url.absoluteString))",
                    symbolName: "safari",
                    behavior: .openURL(url)
                ))
            }
            if let email = context.detectedEmail {
                list.append(BarAction(
                    id: "sendEmail",
                    title: "E-posta",
                    toolTip: "E-posta Gönder (\(email))",
                    symbolName: "envelope",
                    behavior: .sendEmail(email)
                ))
            }
            if let path = context.detectedFilePath {
                list.append(BarAction(
                    id: "revealFile",
                    title: "Finder",
                    toolTip: "Finder'da Göster",
                    symbolName: "folder",
                    behavior: .revealFile(path)
                ))
            }
        }

        if settings.isActionEnabled(.copy) {
            list.append(BarAction(
                id: "copy",
                title: "Kopyala",
                toolTip: "Kopyala",
                symbolName: "doc.on.doc",
                behavior: .copy,
                showsConfirmationFlash: true
            ))
        }

        if context.isEditable && settings.isActionEnabled(.cut) {
            list.append(BarAction(
                id: "cut",
                title: "Kes",
                toolTip: "Kes",
                symbolName: "scissors",
                behavior: .cut,
                showsConfirmationFlash: true
            ))
        }

        if context.isEditable && settings.isActionEnabled(.paste) {
            if let clip = NSPasteboard.general.string(forType: .string), !clip.isEmpty {
                list.append(BarAction(
                    id: "paste",
                    title: "Yapıştır",
                    toolTip: "Yapıştır",
                    symbolName: "doc.on.clipboard",
                    behavior: .paste
                ))
            }
        }

        if settings.isActionEnabled(.search) {
            list.append(BarAction(
                id: "search",
                title: "Ara",
                toolTip: "\(settings.searchEngine.title)'da Ara",
                symbolName: "magnifyingglass",
                behavior: .search
            ))
        }

        if settings.isActionEnabled(.translate) {
            list.append(BarAction(
                id: "translate",
                title: "Çevir",
                toolTip: "Çevir (TR ↔ EN)",
                symbolName: "globe",
                behavior: .translate
            ))
        }

        if settings.isActionEnabled(.transformCase) {
            list.append(BarAction(
                id: "case",
                title: "Aa",
                toolTip: context.isEditable ? "Harf Düzenini Değiştir" : "Dönüştür ve Kopyala",
                symbolName: "textformat",
                behavior: .showCaseSubmenu
            ))
        }

        return list
    }

    public static func translationURL(for text: String) -> URL? {
        let turkishChars = CharacterSet(charactersIn: "ğüşöçıİĞÜŞÖÇ")
        let lowerWords = Set(text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        let commonTurkishWords: Set<String> = ["ve", "bir", "için", "ile", "bu", "ama", "olarak", "gibi", "daha", "çok"]
        let looksTurkish = text.rangeOfCharacter(from: turkishChars) != nil
            || !lowerWords.isDisjoint(with: commonTurkishWords)

        let targetLang = looksTurkish ? "en" : "tr"
        let snippet = text.count > 2500 ? String(text.prefix(2500)) : text
        guard let encoded = snippet.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        return URL(string: "https://translate.google.com/?sl=auto&tl=\(targetLang)&text=\(encoded)&op=translate")
    }
}
