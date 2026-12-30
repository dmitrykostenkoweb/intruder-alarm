import AVFoundation
import Cocoa
import ServiceManagement

/// The menu bar item: arms the alarm and holds the settings.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var session: AlarmSession?
    private var preparing = false

    private var fakeDesktop: Bool {
        get { UserDefaults.standard.bool(forKey: "fakeDesktop") }
        set { UserDefaults.standard.set(newValue, forKey: "fakeDesktop") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["fakeDesktop": true])
        statusItem.button?.image = NSImage(systemSymbolName: "light.beacon.max", accessibilityDescription: "Intruder Alarm")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        if !UserDefaults.standard.bool(forKey: "passphraseSet") {
            DispatchQueue.main.async { self.changePassphrase() }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        session?.phase == .armed || session?.phase == .alarm ? .terminateCancel : .terminateNow
    }

    // Opening the app again (Spotlight, Finder) arms it, so no trip to the menu bar is needed.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        arm()
        return false
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if session?.phase == .countdown {
            add(to: menu, "menu.cancel", #selector(cancelCountdown))
            return
        }
        add(to: menu, "menu.arm", #selector(arm))
        add(to: menu, "menu.test", #selector(test))
        menu.addItem(.separator())
        add(to: menu, "menu.fake", #selector(toggleFakeDesktop)).state = fakeDesktop ? .on : .off
        add(to: menu, "menu.login", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        add(to: menu, "menu.passphrase", #selector(changePassphrase))
        add(to: menu, "menu.photos", #selector(openPhotos))
        menu.addItem(.separator())
        let quit = NSMenuItem(title: tr("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    @discardableResult
    private func add(to menu: NSMenu, _ key: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: tr(key), action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func arm() { begin(test: false) }
    @objc private func test() { begin(test: true) }
    @objc private func cancelCountdown() { session?.cancel() }
    @objc private func toggleFakeDesktop() { fakeDesktop.toggle() }

    @objc private func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }

    @objc private func changePassphrase() {
        if Passphrase.prompt() != nil { UserDefaults.standard.set(true, forKey: "passphraseSet") }
    }

    @objc private func openPhotos() {
        try? FileManager.default.createDirectory(at: Camera.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Camera.folder)
    }

    // MARK: Arming

    private func begin(test: Bool) {
        guard session == nil, !preparing else { return }
        preparing = true
        defer { preparing = false }

        // Everything that may open a dialog happens before the screen is locked.
        guard let passphrase = Passphrase.load() ?? Passphrase.prompt() else { return }
        UserDefaults.standard.set(true, forKey: "passphraseSet")

        var useFake = fakeDesktop
        if useFake && !CGPreflightScreenCaptureAccess() {
            guard askForScreenRecording() else { return }
            useFake = false
        }
        let options = AlarmSession.Options(fakeDesktop: useFake, test: test)
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { _ in
                DispatchQueue.main.async { self.run(passphrase, options) }
            }
        } else {
            run(passphrase, options)
        }
    }

    /// Returns true when the user prefers to go on with a black screen.
    private func askForScreenRecording() -> Bool {
        CGRequestScreenCaptureAccess()
        let alert = NSAlert()
        alert.messageText = tr("screen.title")
        alert.informativeText = tr("screen.info")
        alert.addButton(withTitle: tr("screen.open"))
        alert.addButton(withTitle: tr("screen.black"))
        alert.addButton(withTitle: tr("cancel"))
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
            return false
        case .alertSecondButtonReturn: return true
        default: return false
        }
    }

    private func run(_ passphrase: String, _ options: AlarmSession.Options) {
        guard session == nil else { return }
        let session = AlarmSession(passphrase: passphrase, options: options) { [weak self] result in
            guard let self else { return }
            self.session = nil
            guard let result else { return }
            Toast().show(result.tripped ? tr("toast.tripped", result.photos) : tr("toast.quiet"), for: 4)
        }
        self.session = session
        session.start()
    }
}
