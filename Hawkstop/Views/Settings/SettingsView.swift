import SwiftUI
import UIKit
import PhotosUI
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
    @AppStorage(StudentProfileKeys.onboardingVariant) private var onboardingVariant = InterestVariant.chips.rawValue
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
                            Text("Weekly Streak & Points").font(.brand(.headline))
                            Text("\(StreakStore.shared.currentStreak) week streak • \(StreakStore.shared.totalPoints) points")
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
                Button { OnboardingRouter.shared.isPresented = true } label: {
                    SettingsRow(title: "Personalize Home", icon: .sparkles, color: HawkstopColors.laurierGold)
                }
            }
            Section("Campus Life") {
                NavigationLink {
                    SafetyView().navigationTitle("Campus Safety").navigationBarTitleDisplayMode(.inline)
                } label: { SettingsRow(title: "Campus Safety", icon: .shield, color: .green) }
                NavigationLink { OrganizerAccessSettingsView() } label: { SettingsRow(title: "Organization Posting", icon: .bullhorn, color: .orange) }
            }
            Section("Laurier Athletics") {
                NavigationLink { AthleticsStaffSettingsView() } label: { SettingsRow(title: "Athletics staff", icon: .trophy, color: .purple) }
            }
            Section("More") {
                NavigationLink { EventTicketsView() } label: { SettingsRow(title: "Event Tickets", icon: .ticket, color: .orange) }
            }
            #if DEBUG
            Section("Labs") {
                NavigationLink { IndoorLabView() } label: { SettingsRow(title: "Indoor Lab", icon: .house, color: .teal) }
                NavigationLink { CheckInTestingView() } label: { SettingsRow(title: "Check-in testing", icon: .locationDot, color: .green) }
                BrandMenuPicker(selection: $onboardingVariant, options: InterestVariant.allCases.map { ($0.rawValue, $0.rawValue) }) {
                    SettingsRow(title: "Onboarding interests", icon: .sparkles, color: .indigo)
                }
                Button { OnboardingRouter.shared.isPresented = true } label: {
                    SettingsRow(title: "Replay onboarding", icon: .sparkles, color: .indigo)
                }
                Button {
                    for key in [StudentProfileKeys.onboardingCompleted, StudentProfileKeys.personalizeCardDismissed, "pointsIntroSeen"] {
                        UserDefaults.standard.set(false, forKey: key)
                    }
                    UserDefaults.standard.set(true, forKey: StudentProfileKeys.onboardingEligible)
                } label: {
                    SettingsRow(title: "Reset to first launch", icon: .sparkles, color: .gray)
                }
            }
            #endif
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
    @AppStorage("profilePhotoFilename") private var photoFilename = ""
    @AppStorage("profileInterests") private var interestsData = ""
    @State private var backdrop: UIImage?
    @State private var showSettings = false
    @State private var showEdit = false

    private var interests: [String] { ProfileInterests.decode(interestsData) }
    private var savedCount: Int { store.savedEvents.count }
    private var followingCount: Int { store.followedIDs.count + store.followedCategoryIDs.count }
    private let primaryText = Color.white
    private let secondaryText = Color.white.opacity(0.7)
    /// Bundled campus photo used as the backdrop until the student adds their own picture.
    private var campusImageName: String { "campus-" + campus.lowercased() }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                ProfileAvatar(size: 120)
                    .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 3))
                    .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
                    .padding(.top, 12)
                VStack(spacing: 12) {
                    Text(name.isEmpty ? "Your Profile" : name)
                        .font(.brand(.largeTitle, weight: .bold))
                        .foregroundStyle(primaryText)
                        .multilineTextAlignment(.center)
                    if !bio.isEmpty {
                        Text(bio)
                            .font(.brand(.subheadline))
                            .foregroundStyle(secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    campusPill
                }
                statRow
                interestsSection
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background { backdropBackground }
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showEdit = true } label: { Label("Edit profile", systemImage: "pencil") }
                    Button { showSettings = true } label: { Label("Settings", systemImage: "gearshape") }
                } label: {
                    Image(systemName: "ellipsis").foregroundStyle(.white).accessibilityLabel("More")
                }
            }
        }
        .navigationDestination(isPresented: $showEdit) { EditProfileView() }
        .navigationDestination(isPresented: $showSettings) { SettingsView() }
        .task(id: photoFilename) {
            let filename = photoFilename
            backdrop = await Task.detached { ProfilePhotoStorage.loadImage(filename: filename) }.value
        }
    }

    private var backdropBackground: some View {
        Group {
            if let backdrop {
                Image(uiImage: backdrop).resizable().scaledToFill()
            } else {
                Image(campusImageName).resizable().scaledToFill()
            }
        }
        .overlay(.black.opacity(0.4))
        .overlay(LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.8)], startPoint: .top, endPoint: .bottom))
        .blur(radius: 30)
        .scaleEffect(1.15)
        .clipped()
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .accessibilityHidden(true)
    }

    private var campusPill: some View {
        HStack(spacing: 7) {
            FAIcon(.locationDot, size: 13, color: secondaryText)
            Text(campus + " Campus").font(.brand(.subheadline, weight: .medium)).foregroundStyle(secondaryText)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.white.opacity(0.12), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.18)))
    }

    private var statRow: some View {
        HStack(spacing: 0) {
            statColumn(value: savedCount, label: "Saved")
            Divider().overlay(.white.opacity(0.25)).frame(height: 40)
            statColumn(value: followingCount, label: "Following")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private func statColumn(value: Int, label: String) -> some View {
        VStack(spacing: 5) {
            Text(label)
                .font(.brand(.caption))
                .foregroundStyle(secondaryText)
            Text(value.formatted(.number.grouping(.automatic)))
                .font(.brand(.title2, weight: .bold))
                .foregroundStyle(primaryText)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(value) \(label.lowercased())")
    }

    @ViewBuilder private var interestsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Interests")
                .font(.brand(.headline))
                .foregroundStyle(primaryText)
            if interests.isEmpty {
                NavigationLink { EditProfileView() } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "plus")
                        Text("Add an interest")
                    }
                    .font(.brand(.subheadline, weight: .medium))
                    .foregroundStyle(secondaryText)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(.white.opacity(0.12), in: Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.18)))
                }
                .buttonStyle(.plain)
            } else {
                TagFlowLayout(spacing: 10) {
                    ForEach(interests, id: \.self) { interest in
                        interestChip(for: interest)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func interestChip(for key: String) -> some View {
        let option = ProfileInterests.option(for: key)
        return HStack(spacing: 7) {
            if let option { FAIcon(option.icon, size: 13, color: .white) }
            Text(option?.label ?? key.capitalized)
                .font(.brand(.subheadline, weight: .medium))
                .foregroundStyle(primaryText)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(.white.opacity(0.12), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.18)))
    }
}

struct EditProfileView: View {
    @AppStorage("profileName") private var name = "Harry"
    @AppStorage("profileBio") private var bio = ""
    @AppStorage("profileCampus") private var campus = "Waterloo"
    @AppStorage("profilePhotoFilename") private var photoFilename = ""
    @AppStorage("profileInterests") private var interestsData = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var loadingPhoto = false
    @State private var photoError = false

    private var interests: [String] { ProfileInterests.decode(interestsData) }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 14) {
                    ProfileAvatar(size: 96)
                    let photoLabel = photoFilename.isEmpty ? "Add a photo" : "Change photo"
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label(photoLabel, systemImage: "photo.badge.plus")
                            .frame(minHeight: 44)
                    }
                    if loadingPhoto { ProgressView("Loading photo…") }
                    if !photoFilename.isEmpty {
                        Button("Remove Photo", role: .destructive) { removePhoto() }
                            .frame(minHeight: 44)
                    }
                }.frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            Section("About You") {
                TextField("Name", text: $name).textContentType(.name)
                TextField("Bio", text: $bio, axis: .vertical).lineLimit(3...5)
                BrandMenuPicker(selection: $campus, options: ["Waterloo", "Brantford", "Milton"].map { ($0, $0) }) { Text("Campus") }
            }
            Section {
                ForEach(ProfileInterests.catalog) { option in
                    let selected = interests.contains(option.id)
                    Button {
                        interestsData = ProfileInterests.encode(ProfileInterests.toggling(option.id, in: interests))
                    } label: {
                        HStack(spacing: 12) {
                            FAIcon(option.icon, size: 16, color: HawkstopColors.accent).frame(width: 24)
                            Text(option.label).foregroundStyle(HawkstopColors.textPrimary)
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark").foregroundStyle(HawkstopColors.accent).fontWeight(.semibold)
                            }
                        }
                    }
                    .disabled(!selected && interests.count >= ProfileInterests.maxCount)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            } header: {
                Text("Interests")
            } footer: {
                Text("Pick up to \(ProfileInterests.maxCount). They appear on your profile.")
            }
            Section { Text("Changes save automatically on this iPhone.").font(.brand(.footnote)).foregroundStyle(.secondary) }
        }
        .navigationTitle("Edit Profile").navigationBarTitleDisplayMode(.inline)
        .task(id: selectedPhoto) { await loadPhoto() }
        .alert("Couldn’t load photo", isPresented: $photoError) {
            Button("OK", role: .cancel) { }
        } message: { Text("Try choosing another photo from your library.") }
    }

    private func removePhoto() {
        let previous = photoFilename
        photoFilename = ""
        selectedPhoto = nil
        ProfilePhotoStorage.remove(previous)
    }

    private func loadPhoto() async {
        guard let selectedPhoto else { return }
        loadingPhoto = true
        defer { loadingPhoto = false }
        do {
            guard let data = try await selectedPhoto.loadTransferable(type: Data.self),
                  !Task.isCancelled,
                  let image = UIImage(data: data),
                  let thumbnail = await image.byPreparingThumbnail(ofSize: CGSize(width: 1024, height: 1024)),
                  let jpeg = thumbnail.jpegData(compressionQuality: 0.85) else {
                if !Task.isCancelled { photoError = true }
                return
            }
            let previous = photoFilename
            photoFilename = try ProfilePhotoStorage.save(jpeg)
            ProfilePhotoStorage.remove(previous)
        } catch {
            if !Task.isCancelled { photoError = true }
        }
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
    @AppStorage(HawkleNotifications.enabledKey) private var hawkle = true
    var body: some View {
        Form {
            Section {
                Toggle("New Hawkle", isOn: $hawkle)
                    .onChange(of: hawkle) { _, _ in Task { await HawkleNotifications.reschedule() } }
            } header: { Text("Daily Game") } footer: {
                Text("A heads-up at \(HawkleNotifications.hour) AM when the day's Hawkle word is out. Skipped if you've already played.")
            }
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
            Section("Location") { Text("Checking in at an event reads your location once, when you tap Check in or Confirm, to make sure you're there. Hawkstop doesn't track you in the background or save where you were.") }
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
            Section("Acknowledgments") { Text("Allo typeface by Josh Puckett. Font Awesome icons. Campus imagery supplied for Hawkstop. Maps by Apple.").font(.brand(.footnote)) }
        }.navigationTitle("About Hawkstop").navigationBarTitleDisplayMode(.inline)
    }
}
