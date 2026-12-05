import SwiftUI

/// Tab and pushed-page background: the campus wash in light mode, flat `#1B1B1B` in dark mode, matching the sheets.
struct PageBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            HawkstopColors.sheet.ignoresSafeArea()
        } else {
            CampusBackground()
        }
    }
}
