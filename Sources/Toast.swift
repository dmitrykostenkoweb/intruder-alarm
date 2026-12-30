import Cocoa

/// A small pill at the top of the main screen. Never takes clicks or focus.
final class Toast {
    private let panel: NSPanel
    private let text = NSTextField(labelWithString: "")

    init() {
        let size = NSSize(width: 340, height: 52)
        let area = (NSScreen.screens.first ?? NSScreen.main)?.visibleFrame ?? .zero
        panel = NSPanel(
            contentRect: NSRect(x: area.midX - size.width / 2, y: area.maxY - size.height - 16,
                                width: size.width, height: size.height),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let blur = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        blur.material = .hudWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 14
        blur.layer?.masksToBounds = true
        panel.contentView = blur

        text.font = .systemFont(ofSize: 16, weight: .semibold)
        text.translatesAutoresizingMaskIntoConstraints = false
        blur.addSubview(text)
        NSLayoutConstraint.activate([
            text.centerXAnchor.constraint(equalTo: blur.centerXAnchor),
            text.centerYAnchor.constraint(equalTo: blur.centerYAnchor),
        ])
    }

    func show(_ message: String, for seconds: TimeInterval? = nil) {
        text.stringValue = message
        panel.orderFrontRegardless()
        if let seconds {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { self.hide() }
        }
    }

    func hide() { panel.orderOut(nil) }
}
