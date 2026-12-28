/// Activation and field focus are separate asynchronous operations on macOS.
/// Wait for both before restoring a text range or sending Copy/Paste commands.
@MainActor
enum ReplacementFocus {
    static func restore(
        activate: () -> Void,
        isApplicationActive: () -> Bool,
        isElementFocused: () -> Bool,
        focusElement: () -> Void,
        waitForNextAttempt: () -> Void,
        attempts: Int = 30
    ) -> Bool {
        activate()
        var requestedFocus = false
        for _ in 0..<attempts {
            if isApplicationActive() {
                if isElementFocused() { return true }
                if !requestedFocus {
                    focusElement()
                    requestedFocus = true
                }
            }
            waitForNextAttempt()
        }
        return isApplicationActive() && isElementFocused()
    }
}
