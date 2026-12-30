import Cocoa
import IOKit.pwr_mgt
import ScreenCaptureKit

private final class Overlay: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init(covering screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        level = .screenSaver
        backgroundColor = .black
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    }
}

/// One run of the alarm: countdown, armed, possibly the alarm itself, disarmed.
final class AlarmSession {
    enum Phase { case countdown, armed, alarm, finished }

    struct Options {
        var fakeDesktop: Bool
        /// Test run: no siren, no volume change, disarms itself.
        var test: Bool
    }

    struct Result {
        var tripped: Bool
        var photos: Int
    }

    static let countdownSeconds = 5
    static let testSeconds: TimeInterval = 30

    private(set) var phase = Phase.countdown

    private let options: Options
    private let onEnd: (Result?) -> Void
    private var detector: Detector
    private let camera = Camera.make()
    private let siren = Siren()
    private let volume = VolumeOverride()
    private let toast = Toast()

    private var overlays: [Overlay] = []
    private var desktopViews: [NSView] = []
    private let headline = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let photoView = NSImageView()

    private var timers: [Timer] = []
    private var eventMonitor: Any?
    private var screenObserver: Any?
    private var sleepAssertion: IOPMAssertionID = 0
    private var activityAssertion: IOPMAssertionID = 0
    private var cursorHidden = false
    private var photoCount = 0

    /// `onEnd` gets nil when the countdown was cancelled.
    init(passphrase: String, options: Options, onEnd: @escaping (Result?) -> Void) {
        self.options = options
        self.onEnd = onEnd
        detector = Detector(passphrase: passphrase)
    }

    // MARK: Countdown

    func start() {
        keepScreenAwake()
        var remaining = Self.countdownSeconds
        toast.show(tr("toast.arming", remaining))
        every(1) { [weak self] timer in
            guard let self else { return }
            remaining -= 1
            if remaining > 0 {
                toast.show(tr("toast.arming", remaining))
            } else {
                timer.invalidate()
                toast.hide()
                arm()
            }
        }
    }

    /// Only possible before the alarm is armed.
    func cancel() {
        if phase == .countdown { finish() }
    }

    // MARK: Armed

    private func arm() {
        guard options.fakeDesktop else { lock(desktop: [:]); return }
        captureDesktop { [weak self] in self?.lock(desktop: $0) }
    }

    private func lock(desktop: [CGDirectDisplayID: CGImage]) {
        guard phase == .countdown else { return } // cancelled while the screenshot was taken
        phase = .armed

        for screen in NSScreen.screens {
            let overlay = Overlay(covering: screen)
            if let image = screen.displayID.flatMap({ desktop[$0] }) {
                let view = NSImageView(frame: NSRect(origin: .zero, size: screen.frame.size))
                view.autoresizingMask = [.width, .height]
                view.imageScaling = .scaleAxesIndependently
                view.image = NSImage(cgImage: image, size: screen.frame.size)
                overlay.contentView?.addSubview(view)
                desktopViews.append(view)
            }
            overlays.append(overlay)
        }
        buildAlarmScreen()

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [
            .keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
            .leftMouseDragged, .rightMouseDragged, .scrollWheel,
        ]) { [weak self] event in
            self?.handle(event)
            return nil // nothing below the overlay ever sees the event
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.coverScreens() }

        // Kiosk options only work for a regular app, so the menu bar app becomes one while armed.
        NSApp.setActivationPolicy(.regular)
        takeFocus()
        every(0.5) { [weak self] _ in
            guard let self else { return }
            if !NSApp.isActive || !overlays.contains(where: \.isKeyWindow) { takeFocus() }
        }

        if desktop.isEmpty {
            NSCursor.hide()
            cursorHidden = true
        }
        if options.test {
            timers.append(Timer.scheduledTimer(withTimeInterval: Self.testSeconds, repeats: false) { [weak self] _ in
                self?.finish()
            })
        }
    }

    private func takeFocus() {
        NSApp.activate(ignoringOtherApps: true)
        overlays.forEach { $0.orderFrontRegardless() }
        overlays.first?.makeKeyAndOrderFront(nil)
        NSApp.presentationOptions = [
            .hideDock, .hideMenuBar, .disableProcessSwitching, .disableForceQuit,
            .disableSessionTermination, .disableHideApplication, .disableAppleMenu,
        ]
    }

    /// Keeps every screen covered when a monitor is plugged in, removed or rearranged.
    private func coverScreens() {
        for (index, screen) in NSScreen.screens.enumerated() {
            if index < overlays.count {
                overlays[index].setFrame(screen.frame, display: true)
            } else {
                overlays.append(Overlay(covering: screen))
            }
        }
        takeFocus()
    }

    private func handle(_ event: NSEvent) {
        let verdict: Detector.Verdict
        switch event.type {
        case .keyDown:
            let silent = event.modifierFlags.isSuperset(of: [.control, .option, .command])
            verdict = detector.key((silent ? event.charactersIgnoringModifiers : event.characters) ?? "", silent: silent)
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged:
            verdict = detector.mouseMoved(dx: event.deltaX, dy: event.deltaY)
        default:
            verdict = .trip
        }
        switch verdict {
        case .ignore: break
        case .trip: trip()
        case .disarm: finish()
        }
    }

    // MARK: Alarm

    private func trip() {
        guard phase == .armed else { return }
        phase = .alarm

        if !options.test {
            volume.begin()
            siren.start()
            every(0.5) { [weak self] _ in self?.volume.push() } // beats the volume and mute keys
        }
        camera?.onPhoto = { [weak self] in self?.show($0) }
        camera?.burst()

        desktopViews.forEach { $0.isHidden = true }
        showCursor()
        headline.stringValue = tr("alarm.title")
        detail.stringValue = camera == nil ? tr("alarm.nocamera") : tr("alarm.smile")

        var red = false
        every(0.35) { [weak self] _ in
            red.toggle()
            self?.overlays.forEach { $0.backgroundColor = red ? .systemRed : .black }
        }
    }

    private func show(_ photo: NSImage) {
        photoCount += 1
        photoView.image = photo
        photoView.isHidden = false
        detail.stringValue = tr("alarm.saved", photoCount)
    }

    private func buildAlarmScreen() {
        guard let content = overlays.first?.contentView else { return }
        for (label, size, weight) in [(headline, 64, NSFont.Weight.heavy), (detail, 28, .medium)] {
            label.font = .systemFont(ofSize: CGFloat(size), weight: weight)
            label.textColor = .white
        }
        photoView.imageScaling = .scaleProportionallyUpOrDown
        photoView.isHidden = true

        let stack = NSStackView(views: [headline, detail, photoView])
        stack.orientation = .vertical
        stack.spacing = 28
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            photoView.widthAnchor.constraint(equalToConstant: 640),
            photoView.heightAnchor.constraint(equalToConstant: 420),
            stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
        ])
    }

    // MARK: End

    private func finish() {
        guard phase != .finished else { return }
        let result = phase == .countdown ? nil : Result(tripped: phase == .alarm, photos: photoCount)
        phase = .finished

        timers.forEach { $0.invalidate() }
        siren.stop()
        volume.end()
        toast.hide()
        showCursor()
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        IOPMAssertionRelease(sleepAssertion)
        if activityAssertion != 0 { IOPMAssertionRelease(activityAssertion) }

        overlays.forEach { $0.orderOut(nil) }
        NSApp.presentationOptions = []
        NSApp.setActivationPolicy(.accessory)
        onEnd(result)
    }

    // MARK: Helpers

    private func every(_ interval: TimeInterval, _ action: @escaping (Timer) -> Void) {
        timers.append(Timer.scheduledTimer(withTimeInterval: interval, repeats: true, block: action))
    }

    private func showCursor() {
        if cursorHidden { NSCursor.unhide() }
        cursorHidden = false
    }

    /// Holds off display sleep, the screen saver and the automatic lock.
    private func keepScreenAwake() {
        IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn), "Intruder Alarm" as CFString, &sleepAssertion)
        every(30) { [weak self] _ in
            guard let self else { return }
            IOPMAssertionDeclareUserActivity("Intruder Alarm" as CFString, kIOPMUserActiveLocal, &activityAssertion)
        }
    }

    /// Screenshots every display without this app's own windows. Displays that fail are left out.
    private func captureDesktop(_ done: @escaping ([CGDirectDisplayID: CGImage]) -> Void) {
        var sizes: [CGDirectDisplayID: CGSize] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.displayID else { continue }
            sizes[id] = CGSize(width: screen.frame.width * screen.backingScaleFactor,
                               height: screen.frame.height * screen.backingScaleFactor)
        }
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, _ in
            DispatchQueue.main.async {
                var images: [CGDirectDisplayID: CGImage] = [:]
                let group = DispatchGroup()
                let own = content?.applications.filter { $0.processID == getpid() } ?? []
                for display in content?.displays ?? [] {
                    guard let size = sizes[display.displayID] else { continue }
                    let config = SCStreamConfiguration()
                    config.width = Int(size.width)
                    config.height = Int(size.height)
                    config.showsCursor = false
                    group.enter()
                    SCScreenshotManager.captureImage(
                        contentFilter: SCContentFilter(display: display, excludingApplications: own, exceptingWindows: []),
                        configuration: config
                    ) { image, _ in
                        DispatchQueue.main.async {
                            images[display.displayID] = image
                            group.leave()
                        }
                    }
                }
                group.notify(queue: .main) { done(images) }
            }
        }
    }
}

private extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
