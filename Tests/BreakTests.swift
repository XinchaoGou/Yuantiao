import AppKit

// Run in a logged-in macOS session. The test creates brief, noninteractive overlays.
func runBreakTests(_ gaze: Gaze) {
    NSApp.setActivationPolicy(.accessory)
    gaze.configureHeader()
    gaze.interval = 1200
    let exception = ["com.apple.finder": "Test meeting"]
    gaze.allowed = exception
    precondition(!gaze.activeExceptions.isEmpty, "Please start Finder for this test")
    gaze.remaining = 8
    gaze.last -= 5
    gaze.tick()
    precondition(gaze.remaining == 3 && !gaze.buttons[0].isEnabled)
    for _ in 0..<3 {
        gaze.last -= Double(gaze.remaining)
        gaze.tick()
        precondition(gaze.remaining == 1200 && !gaze.resting)
        precondition(gaze.shades.isEmpty && gaze.escapeKey == nil)
    }
    gaze.last -= 30
    gaze.tick()
    gaze.allowed = [:]
    gaze.tick()
    precondition(gaze.remaining == 1170 && gaze.buttons[0].isEnabled)
    gaze.last -= 1170
    gaze.tick()
    let screens = gaze.shades
    precondition(gaze.resting && !screens.isEmpty && screens.count == NSScreen.screens.count)
    gaze.allowed = exception
    gaze.tick()
    gaze.syncScreens()
    precondition(gaze.remaining == 1200 && !gaze.resting && gaze.shades.isEmpty)
    precondition(screens.allSatisfy { !$0.isVisible && $0.ignoresMouseEvents && $0.gaze == nil })
    precondition(gaze.escapeKey == nil)
    gaze.allowed = [:]
    gaze.remaining = 90
    gaze.skipNext()
    precondition(gaze.remaining == 1290)
    gaze.last -= 90
    gaze.tick()
    precondition(!gaze.resting && gaze.remaining == 1200)
    gaze.sleepNow()
    gaze.last -= 60
    gaze.tick()
    precondition(gaze.remaining == 1200)
    gaze.wake()
    gaze.last -= 1200
    gaze.tick()
    precondition(gaze.resting)
    gaze.last -= 20
    gaze.tick()
    precondition(!gaze.resting && gaze.shades.isEmpty && gaze.remaining == 1200)
    print("PASS: repeated skips, resume, mid-break cleanup on \(screens.count) screens, manual skip, sleep and timeout")
}
