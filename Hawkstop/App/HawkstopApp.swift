import SwiftUI
import HawkstopKit

@main
struct HawkstopApp: App {
    @AppStorage("appAppearance") private var appearance = AppAppearance.system.rawValue
    @State private var store = EventStore()
    @State private var maps = VenueMapStore()
    @State private var usports = USportsStore()

    init() {
        FontAwesomeFontRegistration.registerFonts()
        BrandFont.register()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .font(.brand(.body))
                .preferredColorScheme(AppAppearance(rawValue: appearance)?.colorScheme)
                .environment(store)
                .environment(maps)
                .environment(usports)
                .tint(HawkstopColors.laurierGold)
        }
    }
}
