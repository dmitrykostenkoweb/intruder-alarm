import CoreGraphics

/// Decides what a key press or a mouse move means while the alarm is armed. Pure logic, no UI.
struct Detector {
    enum Verdict { case ignore, trip, disarm }

    static let mouseThreshold: CGFloat = 40

    let passphrase: String
    private var typed = ""
    private var recent = ""
    private var mouseDistance: CGFloat = 0

    init(passphrase: String) {
        self.passphrase = passphrase
    }

    /// `silent` is true while ⌃⌥⌘ is held: such keys never trip the alarm, even with a typo.
    mutating func key(_ characters: String, silent: Bool) -> Verdict {
        recent = String((recent + characters).suffix(passphrase.count))
        if recent == passphrase { return .disarm }
        if silent { return .ignore }
        typed += characters
        return passphrase.hasPrefix(typed) ? .ignore : .trip
    }

    /// Small vibrations are tolerated until they add up to the threshold.
    mutating func mouseMoved(dx: CGFloat, dy: CGFloat) -> Verdict {
        mouseDistance += abs(dx) + abs(dy)
        return mouseDistance > Self.mouseThreshold ? .trip : .ignore
    }
}
