import Foundation
import IOKit.pwr_mgt

/// Keeps the display on while the show runs, and lets it sleep on the user's own Energy setting
/// outside the hours. A sandboxed app can't sleep or wake the whole Mac, so the display is the unit.
enum DisplayHold {
    private static var assertion: IOPMAssertionID = 0
    private static var held = false

    /// Holds the display awake (the show is on).
    static func hold() {
        guard !held else { return }
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Photo Frame is showing photos" as CFString,
            &id)
        if result == kIOReturnSuccess {
            assertion = id
            held = true
        }
    }

    /// Lets the display sleep on its own timer again (outside the hours).
    static func release() {
        guard held else { return }
        IOPMAssertionRelease(assertion)
        held = false
    }

    /// Lights the display now, the way a key press would. Used at the start of the hours.
    static func wakeDisplay() {
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionDeclareUserActivity(
            "Photo Frame starts its show" as CFString,
            kIOPMUserActiveLocal,
            &id)
        guard result == kIOReturnSuccess else { return }
        // Only the wake matters; let the activity end after a few seconds, as caffeinate -u does.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            IOPMAssertionRelease(id)
        }
    }
}
