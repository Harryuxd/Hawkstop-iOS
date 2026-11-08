import SwiftUI
import UIKit
import HawkstopKit

public enum AppAppearance: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    public var id: Self { self }
    var colorScheme: ColorScheme? {
        switch self { case .system: nil; case .light: .light; case .dark: .dark }
    }
}

struct SettingsView: View {
    @AppStorage("profileName") private var name = "Harry"
    var body: some View {
        List {
            Section {
                NavigationLink {
                    ProfileView()
                } label: {
                    HStack(spacing: 15) {
                        ProfileAvatar(size: 48)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(name.isEmpty ? "Your Profile" : name).font(.brand(.headline))
                            Text("View Profile").font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
                        }.padding(.vertical, 8)
                    }
                }
                NavigationLink("Edit Profile") { EditProfileView() }
            }
            Section("Rewards & Streak") {
                NavigationLink {
                    PointsStreakView()
                } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(Color(hex: 0xFF5722).opacity(0.15))
                                .frame(width: 32, height: 32)
                            Image(systemName: "flame.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(Color(hex: 0xFF5722))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Daily Streak & Points").font(.brand(.headline))
                            Text("\(StreakStore.shared.currentStreak) day streak • \(StreakStore.shared.totalPoints) points")
                                .font(.brand(.caption))
                                .foregroundStyle(HawkstopColors.textSecondary)
                        }
                    }
                }
            }
            Section {
                NavigationLink { AccountPreferencesView() } label: { SettingsRow(title: "Account Settings", icon: .user, color: .gray) }
                NavigationLink { PaymentInfoView() } label: { SettingsRow(title: "Payment", icon: .wallet, color: .purple) }
            }
            Section("Preferences") {
                NavigationLink { NotificationPreferencesView() } label: { SettingsRow(title: "Notifications", icon: .bell, color: .red) }
                NavigationLink { PermissionsView() } label: { SettingsRow(title: "Permissions", icon: .shield, color: .green) }
                NavigationLink { AppearancePreferencesView() } label: { SettingsRow(title: "Appearance", icon: .palette, color: .pink) }
            }
            Section("More") {
                NavigationLink { EventTicketsView() } label: { SettingsRow(title: "Event Tickets", icon: .ticket, color: .orange) }
            }
            Section("Resources") {
                NavigationLink { SupportView() } label: { SettingsRow(title: "Contact & Support", icon: .envelope, color: .blue) }
                NavigationLink { AboutHawkstopView() } label: { SettingsRow(title: "About Hawkstop", icon: .star, color: HawkstopColors.laurierGold) }
            }
            Section {
                VStack(spacing: 10) {
                    Text("Hawkstop").font(.brand(.title2, weight: .bold))
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"))")
                        .font(.brand(.caption))
                    Text("Made for campus life.").font(.brand(.caption))
                }.foregroundStyle(HawkstopColors.textSecondary).frame(maxWidth: .infinity).padding(.vertical, 18)
            }.listRowBackground(Color.clear)
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .tint(HawkstopColors.textPrimary)
    }
}

private struct SettingsRow: View {
    let title: String
    let icon: FontAwesomeIcon
    let color: Color
    var body: some View {
        HStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 9).fill(LinearGradient(colors: [color.opacity(0.8), color], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(FAIcon(icon, size: 17, color: .white)).frame(width: 31, height: 31)
            Text(title).padding(.vertical, 5)
        }
    }
}

struct ProfileView: View {
    @Environment(EventStore.self) private var store
    @AppStorage("profileName") private var name = "Harry"
    @AppStorage("profileBio") private var bio = ""
    @AppStorage("profileCampus") private var campus = "Waterloo"
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ProfileAvatar(size: 82).padding(.top, 12)
                Text(name.isEmpty ? "Your Profile" : name).font(.brand(.largeTitle, weight: .bold))
                if !bio.isEmpty { Text(bio).foregroundStyle(HawkstopColors.textSecondary) }
                HStack(spacing: 8) {
                    FAIcon(.building, size: 14, color: HawkstopColors.textSecondary)
                    Text(campus + " Campus").foregroundStyle(HawkstopColors.textSecondary)
                }
                HStack(spacing: 20) {
                    Text("\(store.savedEvents.count) saved")
                    Text("\(store.followedIDs.count + store.followedCategoryIDs.count) following")
                }.font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
                Divider()
                AppEmptyState(title: "Nothing Here, Yet", message: "Your public campus story will appear here.", icon: .ticket)
            }.padding(20)
        }.background { CampusBackground() }
            .navigationTitle("Profile").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink("Edit") { EditProfileView() } } }
    }
}

private struct EditProfileView: View {
    @AppStorage("profileName") private var name = "Harry"
    @AppStorage("profileBio") private var bio = ""
    @AppStorage("profileCampus") private var campus = "Waterloo"
    var body: some View {
        Form {
            Section { ProfileAvatar(size: 72).frame(maxWidth: .infinity).padding(12) }
            Section("About You") {
                TextField("Name", text: $name).textContentType(.name)
                TextField("Bio", text: $bio, axis: .vertical).lineLimit(3...5)
                Picker("Campus", selection: $campus) {
                    ForEach(["Waterloo", "Brantford", "Milton"], id: \.self) { Text($0) }
                }
            }
            Section { Text("Changes save automatically on this iPhone.").font(.brand(.footnote)).foregroundStyle(.secondary) }
        }.navigationTitle("Edit Profile").navigationBarTitleDisplayMode(.inline)
    }
}

private struct AppearancePreferencesView: View {
    @AppStorage("appAppearance") private var appearance = AppAppearance.system.rawValue
    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    ForEach(AppAppearance.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }.pickerStyle(.inline).labelsHidden()
            }
        }.navigationTitle("Appearance").navigationBarTitleDisplayMode(.inline)
    }
}

private struct NotificationPreferencesView: View {
    @AppStorage("notifyReminders") private var reminders = true
    @AppStorage("notifyUpdates") private var updates = true
    @AppStorage("notifyClubs") private var clubs = false
    var body: some View {
        Form {
            Section {
                Toggle("Event Reminders", isOn: $reminders)
                Toggle("Event Updates", isOn: $updates)
                Toggle("Club Announcements", isOn: $clubs)
            } header: { Text("Events You Follow") } footer: {
                Text("Your choices are saved on this iPhone. Notification delivery isn't available in this preview.")
            }
            Section { SystemSettingsButton(title: "Open iPhone Notification Settings") }
        }.navigationTitle("Notifications").navigationBarTitleDisplayMode(.inline)
    }
}

private struct PermissionsView: View {
    var body: some View {
        Form {
            Section("Maps") { Text("Explore event venues and open walking directions in Apple Maps. Your current location isn't required.") }
            Section("Calendar") { Text("Add to Calendar opens Apple’s event editor so you can review and save an event. Hawkstop doesn’t read your personal calendars.") }
            Section { SystemSettingsButton(title: "Open Hawkstop Settings") }
        }.navigationTitle("Permissions").navigationBarTitleDisplayMode(.inline)
    }
}

private struct SystemSettingsButton: View {
    @Environment(\.openURL) private var openURL
    let title: String
    var body: some View { Button(title) { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } }
}

private struct AccountPreferencesView: View {
    @Environment(EventStore.self) private var store
    @State private var confirmClear = false
    var body: some View {
        Form {
            Section {
                LabeledContent("Saved Events", value: "\(store.savedEvents.count)")
                LabeledContent("Following", value: "\(store.followedIDs.count + store.followedCategoryIDs.count)")
            } header: { Text("On This iPhone") } footer: {
                Text("You’re using Hawkstop without a signed-in account. Your profile, saved events, and follows stay on this device.")
            }
            Section { Button("Clear Saved Events", role: .destructive) { confirmClear = true }.disabled(store.savedIDs.isEmpty) }
        }.navigationTitle("Account Settings").navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Clear your saved events?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear Saved Events", role: .destructive) { store.clearSavedEvents() }
            } message: { Text("You can save any of these events again from its details page.") }
    }
}

private struct PaymentInfoView: View {
    var body: some View {
        ScrollView {
            AppEmptyState(title: "Tickets Stay With the Organizer", message: "Registration and payment happen on each event’s original listing. Hawkstop doesn't store your payment methods.", icon: .wallet)
        }.navigationTitle("Payment").navigationBarTitleDisplayMode(.inline)
    }
}

private struct SupportView: View {
    @Environment(EventStore.self) private var store
    private var contacts: [CampusEvent] {
        var seen = Set<String>()
        return store.events.filter { event in
            guard let email = event.source?.contactEmail, !email.isEmpty else { return false }
            return seen.insert(email).inserted
        }
    }
    var body: some View {
        List {
            Section {
                Text("For registration, ticket, or event questions, contact the organizer directly.")
            }
            Section("Event Organizers") {
                ForEach(contacts) { event in
                    if let email = event.source?.contactEmail,
                       let url = URL(string: "mailto:" + email) {
                        Link(destination: url) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(event.organizer.name)
                                Text(email).font(.brand(.caption)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }.navigationTitle("Contact & Support").navigationBarTitleDisplayMode(.inline)
    }
}

private struct AboutHawkstopView: View {
    var body: some View {
        Form {
            Section("Hawkstop") { Text("Find campus events, follow student clubs, and keep your next plans close.") }
            Section("Event Sources") {
                Link("Laurier Students’ Union", destination: URL(string: "https://www.yourstudentsunion.ca/club-events")!)
                Text("Event details are a bundled preview. Check the organizer’s listing for current availability.").font(.brand(.footnote)).foregroundStyle(.secondary)
            }
            Section("Acknowledgments") { Text("Font Awesome icons. Campus imagery supplied for Hawkstop. Maps by Apple.").font(.brand(.footnote)) }
        }.navigationTitle("About Hawkstop").navigationBarTitleDisplayMode(.inline)
    }
}
