// Run with ./build.sh test
var failures = 0

func check(_ condition: Bool, _ name: String) {
    print(condition ? "ok    \(name)" : "FAIL  \(name)")
    if !condition { failures += 1 }
}

func type(_ text: String, silent: Bool = false, into d: inout Detector) -> [Detector.Verdict] {
    text.map { d.key(String($0), silent: silent) }
}

var d = Detector(passphrase: "kawa")
check(type("kawa", into: &d) == [.ignore, .ignore, .ignore, .disarm], "plain passphrase disarms without tripping")

d = Detector(passphrase: "kawa")
check(type("kx", into: &d) == [.ignore, .trip], "a typo trips the alarm")
check(type("kawa", into: &d).last == .disarm, "passphrase still disarms after the alarm went off")

d = Detector(passphrase: "kawa")
check(type("xxka", silent: true, into: &d).allSatisfy { $0 == .ignore }, "silent keys never trip")
check(type("kawa", silent: true, into: &d).last == .disarm, "silent passphrase disarms after typos")

d = Detector(passphrase: "aab1")
check(type("aaab1", silent: true, into: &d).last == .disarm, "overlapping prefix is found")

d = Detector(passphrase: "kawa")
check(d.mouseMoved(dx: 10, dy: -10) == .ignore, "a nudge is ignored")
check(d.mouseMoved(dx: -20, dy: 1) == .trip, "movement adds up and trips")

if failures > 0 { fatalError("\(failures) failed") }
