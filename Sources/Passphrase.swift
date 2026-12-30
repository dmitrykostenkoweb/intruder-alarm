import Cocoa
import Security

func tr(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: arguments)
}

/// The disarm passphrase, kept in the login keychain.
enum Passphrase {
    static let minimumLength = 4

    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "io.github.dmitrykostenkoweb.intruder-alarm",
        kSecAttrAccount: "disarm-passphrase",
    ]

    static func load() -> String? {
        var request = query
        request[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let text = String(data: data, encoding: .utf8),
              isValid(text) else { return nil }
        return text
    }

    static func save(_ text: String) -> Bool {
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData] = Data(text.utf8)
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func isValid(_ text: String) -> Bool {
        text.count >= minimumLength && text.allSatisfy { $0.isLetter || $0.isNumber }
    }

    /// Asks for a new passphrase twice. Returns it once saved, or nil when cancelled.
    static func prompt() -> String? {
        var problem: String?
        while true {
            let first = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
            let second = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
            let stack = NSStackView(views: [
                NSTextField(labelWithString: tr("passphrase.new")), first,
                NSTextField(labelWithString: tr("passphrase.repeat")), second,
            ])
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 6
            first.widthAnchor.constraint(equalToConstant: 260).isActive = true
            second.widthAnchor.constraint(equalToConstant: 260).isActive = true
            stack.frame = NSRect(x: 0, y: 0, width: 260, height: 104)

            let alert = NSAlert()
            alert.messageText = tr("passphrase.title")
            alert.informativeText = [problem, tr("passphrase.info")].compactMap { $0 }.joined(separator: "\n\n")
            alert.accessoryView = stack
            alert.addButton(withTitle: tr("passphrase.save"))
            alert.addButton(withTitle: tr("cancel"))
            alert.window.initialFirstResponder = first
            first.nextKeyView = second
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return nil }

            let text = first.stringValue
            if !isValid(text) {
                problem = tr("passphrase.invalid")
            } else if text != second.stringValue {
                problem = tr("passphrase.mismatch")
            } else if !save(text) {
                problem = tr("passphrase.savefailed")
            } else {
                return text
            }
        }
    }
}
