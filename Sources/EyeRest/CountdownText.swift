import SwiftUI

/// Only this leaf subscribes to seconds; typography is supplied by its parent.
struct CountdownText: View {
    @ObservedObject var countdown: CountdownState
    var accessibilityPrefix = ""
    var body: some View {
        Text(countdown.text)
            .monospacedDigit()
            .accessibilityLabel(accessibilityPrefix + countdown.text)
    }
}
