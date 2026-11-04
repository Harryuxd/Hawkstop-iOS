# Hawkstop iOS Swift Migration & UI Redesign Plan

## Goal Description
Rebuild and modernize Hawkstop from an aging FlutterFlow codebase into a native iOS SwiftUI application (iOS 17+ / Swift 6 concurrency). The immediate objective is a **UI-first redesign** capturing:
1. **Dark Glassmorphic Visual Language**: Dark obsidian surfaces, ultra-thin frosted glass materials, and subtle border strokes inspired by the Funza design mockup and Wayt.
2. **Laurier Brand Palette**: Seamlessly weaving Wilfrid Laurier University's primary colors (`#330072` Deep Purple, `#F2A900` Gold, `#EE2737` Red) and secondary accents (`#A05EB5`, `#E87722`, `#00A3E0`, `#8F993E`) into the dark theme.
3. **Wayt + Luma Event Detail Sheet**: Adapting Wayt's hero poster presentation with dynamic scroll blur and floating bottom capsule CTA, combined with Luma's event ergonomics (host card, attendee avatars, Apple calendar pill, campus location badge).
4. **Clean Project Structure**: Establishing an isolated `Hawkstop-iOS` project in the repo using Swift Package Manager, keeping the legacy Flutter app intact for reference.

---

## User Review Required
> [!IMPORTANT]
> **Pure SwiftUI & Native Frameworks**: We will use native SwiftUI, SF Symbols, and Swift Package Manager (avoiding CocoaPods) for instant build speeds, high frame rates, and zero external baggage.
>
> **Brand Palette Mapping**:
> - **Backgrounds**: Obsidian `#0A0A0C` with subtle radial gradients of Laurier Purple (`#330072` at 15–25% opacity) for deep, atmospheric depth.
> - **Primary CTA & Glows**: Laurier Gold (`#F2A900`) for high-contrast action buttons, active tab indicators, and featured badges.
> - **Accents & Categories**: Laurier Red (`#EE2737`) and the secondary colors (`#A05EB5`, `#E87722`, `#00A3E0`, `#8F993E`) for category icons, status pills, and bookmark badges.

---

## Architecture & Visual Hierarchy

```mermaid
flowchart TD
    App["HawkstopApp.swift"] --> Root["RootTabView (Floating Frosted TabBar)"]
    
    subgraph Tabs ["Core App Shell"]
        Root --> Tab1["TodayEventView (Feed)"]
        Root --> Tab2["CategoriesGridView (Browse)"]
        Root --> Tab3["SavedEventsView (Bookmarks)"]
        Root --> Tab4["CampusMapView (Location & Wayfinding Stubs)"]
    end

    subgraph FeedComponents ["Today's Event Feed"]
        Tab1 --> HeroCard["Featured Event Card (Winter Music Fest style)"]
        Tab1 --> CategoryPills["Horizontal Category Pills"]
        Tab1 --> UpcomingList["Upcoming Events Section"]
    end

    subgraph DetailView ["Wayt + Luma EventDetailSheet"]
        HeroCard -->|Tapped| Sheet["EventDetailSheet.swift"]
        Sheet --> DynamicHero["Parallax Hero Poster + Dynamic Scroll Blur"]
        Sheet --> LumaHost["Organizer Profile Card + Follow Button"]
        Sheet --> LumaChips["Calendar Add Pill & Laurier Building/Room Badge"]
        Sheet --> AttendeeAvatars["Attendee Stack ('150+ joined')"]
        Sheet --> DescriptionCard["Event Overview & AI Summary Card"]
        Sheet --> FloatingCTA["Floating Capsule Register/Ticket Button"]
    end
```

---

## Proposed Changes

### 1. New Xcode Project Setup
We will scaffold a clean native Xcode project directory at `Hawkstop-iOS/`:
- Minimum Deployment Target: **iOS 17.0**
- Interface: **SwiftUI**
- Lifecycle: **SwiftUI App**
- Dependency Manager: **SPM (Swift Package Manager)**

#### [NEW] `Hawkstop-iOS/HawkstopApp.swift`
Entry point setting up app theme, state containers, and presenting `RootTabView`.

---

### 2. Design System & Theme Engine
Establishing the tokenized styling system based on Laurier University colors and dark glassmorphic materials.

#### [NEW] `Hawkstop-iOS/Theme/HawkstopColors.swift`
```swift
import SwiftUI

public enum HawkstopColors {
    // Laurier Primary
    public static let laurierPurple = Color(hex: "330072")
    public static let laurierGold   = Color(hex: "F2A900")
    public static let laurierRed    = Color(hex: "EE2737")

    // Laurier Secondary
    public static let violet = Color(hex: "A05EB5")
    public static let orange = Color(hex: "E87722")
    public static let skyBlue = Color(hex: "00A3E0")
    public static let olive  = Color(hex: "8F993E")

    // Dark Surfaces
    public static let backgroundDark = Color(hex: "0A0A0C")
    public static let cardBackground = Color(hex: "131318")
    public static let cardStroke     = Color.white.opacity(0.10)
    public static let textPrimary    = Color.white
    public static let textSecondary  = Color.white.opacity(0.65)
    public static let textTertiary   = Color.white.opacity(0.40)
}
```

#### [NEW] `Hawkstop-iOS/Theme/GlassModifiers.swift`
* Reusable view modifiers for frosted glass cards (`.ultraThinMaterial` + subtle border + inner shadow).
* Glowing capsule CTA buttons adapted from Wayt's `LiquidGlassButtonStyle`.

---

### 3. Data Models & Authentic Campus Seed Data
Models designed to mirror future Supabase tables while powering the immediate UI with authentic Wilfrid Laurier University data extracted from `yourstudentsunion.ca` and live `hawkstop-wlu` Firestore endpoints.

#### [NEW] `Hawkstop-iOS/Models/Event.swift`
```swift
public struct CampusEvent: Identifiable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let description: String
    public let category: EventCategory
    public let posterUrl: String?
    public let startDate: Date
    public let endDate: Date
    public let buildingName: String      // e.g. "Lazaridis Hall", "One Market", "Grand River Hall"
    public let roomNumber: String?       // e.g. "LH1001", "Level 1 Lounge"
    public let floor: Int?               // e.g. 1
    public let organizer: Organizer
    public let attendeeCount: Int
    public let attendeeSampleAvatars: [String]
    public let priceLabel: String?       // e.g. "Free" or "$15"
    public let ticketUrl: String?
    public let tags: [String]            // e.g. ["🍕 Food", "👾 Gaming", "🪩 Party / Dance", "🎵 Music"]
    public let hawkPoints: Int           // e.g. 5
    public var isSaved: Bool
}
```

#### [NEW] `Hawkstop-iOS/Models/Organizer.swift`
```swift
public struct Organizer: Identifiable, Hashable {
    public let id: String
    public let name: String
    public let abbreviation: String?
    public let department: String        // "Students' Union", "Dean of Students", "Faculty Association"
    public let instagramHandle: String?  // e.g. "@yourstudentsunion", "@campuslifebrantford", "@laurierl1"
    public let logoUrl: String?
    public let about: String?
    public let campus: String            // "Waterloo" or "Brantford"
    public var isFollowed: Bool
}
```

#### [NEW] `Hawkstop-iOS/Data/LaurierClubsStore.swift`
Pre-seeded catalog of 100+ official Laurier student clubs and associations extracted from the live `yourstudentsunion.ca/club-listings` registry:
* **Business & Faculty**: *Lazaridis Students' Society (LazSoc)*, *Laurier Investment and Finance Association (LIFA)*, *Laurier Marketing Association (LMA)*, *Black Students of Lazaridis (BSOL)*, *Laurier Case Team (JDCC)*, *Accounting Association (LAA)*.
* **Tech & Science**: *Laurier Computing Society (LCS)*, *Laurier Women in Computer Science (LWiCS)*, *Laurier Google Developers*, *Faculty of Science Students' Association (FOSSA)*, *Laurier Analytics Society (LAS)*.
* **Arts, Social & Campus Life**: *Laurier Musical Theatre (LMT)*, *Laurier Outdoors Club*, *Laurier Fashion Society*, *Laurier Acapella Association (LAA)*, *Arts Undergraduate Society (AUS)*, *User Experience Design Students Association (UXD)*.

#### [NEW] `Hawkstop-iOS/Data/MockEventsStore.swift`
Pre-populated with real Laurier campus events from the live `hawkstop-wlu` database:
1. **DJ Night**: Hosted by *Hawk Team (Students' Union)* at *Brandos / Grand River Hall*, tags: `[🪩 Party / Dance, 🎵 Music]`, 5 Hawk Points.
2. **Homecoming Hype-up**: Hosted by *Level 1 Lounge (Dean of Students)* at *One Market*, tags: `[🍕 Food, 🆓 Free stuff, 🎵 Music]`, 5 Hawk Points.
3. **Sports Trivia Night**: Hosted by *Level 1 Lounge* at *One Market*, tags: `[🏈 Sports, 🥇 Competitive, 👾 Gaming]`, 5 Hawk Points.
4. **Uno Tournament**: Hosted by *Hawk Team* at *Level 1 Lounge*, tags: `[👾 Gaming, 🍕 Food, 🆓 Free stuff]`, 5 Hawk Points.
5. **Bingo Night**: Hosted by *Hawk Team* at *Hudson's Public*, tags: `[🆓 Free stuff, 🍕 Food]`, 5 Hawk Points.

#### [NEW] `Hawkstop-iOS/Models/Category.swift`
10 categories mapped with icons and Laurier secondary color accents:
* Academic & Career, Arts & Culture, Athletics, Social & Greek Life, Workshops, Hobbies, Campus Life, Music, Technology, Wellness.

---

### 4. Core Screen Implementations

#### [NEW] `Hawkstop-iOS/Views/Navigation/RootTabView.swift`
* Custom bottom navigation bar mimicking Funza's floating frosted capsule bar.
* Smooth tab transitions and haptic feedback.

#### [NEW] `Hawkstop-iOS/Views/Feed/TodayEventView.swift`
* Header with greeting, notification bell, and student profile indicator.
* Horizontal Category selector chips.
* **Featured Event Card**: Large vertical card with dark overlay, gradient, title, date/location badges, attendee avatar pile, and heart save toggle.
* **Upcoming Events Section**: Horizontal or staggered scroll of secondary campus events.

#### [NEW] `Hawkstop-iOS/Views/Categories/CategoriesGridView.swift`
* 2-column grid of rounded squircle cards (Art, Business, Sport, etc.) featuring translucent background glass, icon badges tinted with Laurier secondary colors, and count of active campus events.

#### [NEW] `Hawkstop-iOS/Views/EventDetail/EventDetailSheet.swift`
Adapted from Wayt's proven [`EventDetailSheet.swift`](file:///Users/harryoluarry/Developer/Wayt/Wayt/Views/Client/Events/EventDetailSheet.swift):
* **Parallax & Dynamic Blur Header**:
  ```swift
  private var dynamicBlur: CGFloat { min(max(scrollOffset * 0.08, 0), 60) }
  ```
* **Masked Gradient Overlays**: Smooth fade from image poster to dark content background.
* **Luma-Style Event Metadata**:
  * Date & Time box with calendar sync action.
  * Campus location pill with Laurier building & room badges.
  * Organizer card with verified badge and contact info.
  * Attendee avatar pile ("150+ students joined").
* **About / AI Event Overview**: Clean typography card explaining event perks and details.
* **Floating Bottom CTA Capsule**:
  * Vibrant Laurier Gold glow button (`"RSVP / Register"` or `"Get Tickets"`).
  * Smooth press animations with haptic feedback.

---

## Verification Plan

### Automated Verification
* Run Xcode CLI build to ensure clean compilation:
  ```sh
  xcodebuild -scheme Hawkstop -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build
  ```
* Verify zero Swift compiler warnings and no broken asset paths.

### Manual Verification on iPhone
1. **App Launch**: Verify smooth app startup with custom obsidian splash.
2. **Floating Tab Bar**: Verify navigation between Feed, Categories, Saved, and Map stubs.
3. **Hero Event Interaction**: Tap featured card to present the `EventDetailSheet`.
4. **Dynamic Blur Test**: Scroll down the detail sheet and observe the hero image smoothly blurring and fading under the navigation header just like in Wayt.
5. **Brand Polish**: Confirm Laurier Purple and Gold give a distinct, collegiate yet sleek aesthetic.
