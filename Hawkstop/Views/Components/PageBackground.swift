import SwiftUI

/// Tab and pushed-page background: the campus wash in light mode, flat `#1B1B1B` in dark mode, matching the sheets.
/// `plain` drops the wash for pure white in light mode.
struct PageBackground: View {
    var plain = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            HawkstopColors.sheet.ignoresSafeArea()
        } else if plain {
            Color.white.ignoresSafeArea()
        } else {
            CampusBackground()
        }
    }
}
