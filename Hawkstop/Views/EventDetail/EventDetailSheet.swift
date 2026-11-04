import SwiftUI
import HawkstopKit

private enum EventNotice: String, Identifiable {
    case registration, points, calendar
    var id: Self { self }
    var title: String {
        switch self {
        case .registration: "You’re exploring a demo"
        case .points: "Hawk Points"
        case .calendar: "Calendar sync is coming"
        }
    }
    var message: String {
        switch self {
        case .registration: "Registration will open here once live events are connected. No RSVP has been made."
        case .points: "This demo event shows how Hawk Points will appear. Points aren’t being awarded yet."
        case .calendar: "Calendar sync isn’t connected yet. Open the event’s original page for the organizer’s calendar options."
        }
    }
}

struct EventDetailSheet: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.eventSheet) private var sheet
    @Environment(VenueMapStore.self) private var maps
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ScaledMetric(relativeTo: .caption) private var quickActionHeight = 54
    @ScaledMetric(relativeTo: .headline) private var registrationHeight = 48
    @State private var notice: EventNotice?
    @State private var sharingEvent: CampusEvent?
    @State private var selectedHost: Organizer?
    @State private var event: CampusEvent

    init(event: CampusEvent) { _event = State(initialValue: event) }

    private var isSaved: Bool { store.savedIDs.contains(event.id) }
    private func committee(for host: EventHost) -> [OrganizerMember] { store.organizerProfiles[host.id]?.profile.members ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                GeometryReader { geometry in
                    let offset = geometry.frame(in: .named("detail")).minY
                    EventPoster(event: event, maxPixelSize: 1200)
                        .frame(width: geometry.size.width, height: 370 + (reduceMotion ? 0 : max(offset, 0)))
                        .blur(radius: reduceMotion ? 0 : min(max(-offset * 0.08, 0), 30))
                        .overlay(alignment: .top) {
                            if !reduceTransparency { HeroEdgeBlur(top: true).frame(height: 120) }
                        }
                        .overlay(alignment: .bottom) {
                            if !reduceTransparency { HeroEdgeBlur(top: false).frame(height: 190) }
                        }
                        // Contain both edge effects before feathering into the sheet backdrop.
                        .clipped()
                        .mask {
                            VStack(spacing: 0) {
                                LinearGradient(
                                    stops: [
                                        .init(color: .clear, location: 0),
                                        .init(color: .white.opacity(0.6), location: 0.55),
                                        .init(color: .white, location: 1)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                .frame(height: 80)
                                Color.white
                                LinearGradient(
                                    stops: [
                                        .init(color: .white, location: 0),
                                        .init(color: .white.opacity(0.65), location: 0.35),
                                        .init(color: .white.opacity(0.2), location: 0.72),
                                        .init(color: .clear, location: 0.96),
                                        .init(color: .clear, location: 1)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                .frame(height: 150)
                            }
                        }
                        .offset(y: reduceMotion ? 0 : -max(offset, 0))
                }.frame(height: 370)
                VStack(alignment: .leading, spacing: 26) {
                    eventHeading
                    quickActions
                    EventTagList(tags: event.displayTags)
                    eventInformation
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Location").font(.brand(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                        EventDetailMetadata(event: event)
                    }
                    Label(sourceNotice, symbol: "info.circle")
                        .font(.brand(.caption)).foregroundStyle(.white.opacity(0.65))
                }.padding(.horizontal, 24).padding(.bottom, 110)
            }
            .padding(.top, sheet.topInset)
            .eventSheetScroll()
        }
        .task(id: event.id) {
            event = await store.details(for: event)
            for host in event.hosts {
                guard !Task.isCancelled else { return }
                await store.loadOrganizer(host.organizer)
            }
        }
        .coordinateSpace(name: "detail")
        .scrollIndicators(.hidden)
        .background { EventDetailBackdrop(event: event) }
        .overlay(alignment: .top) { toolbar }
        .overlay(alignment: .bottom) { floatingRegistration }
        .appToast(bottomPadding: 110)
        .alert(item: $notice) { item in
            Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("Got it")))
        }
        .sheet(item: $sharingEvent) { EventShareSheet(event: $0) }
        .sheet(item: $selectedHost) { host in
            NavigationStack {
                CategoryClubDetailView(type: .club(host)) { _ in
                    selectedHost = nil
                }
            }
        }
        .presentationDragIndicator(.hidden)
        .sensoryFeedback(.selection, trigger: isSaved)
        .preferredColorScheme(.dark)
        .environment(\.colorScheme, .dark)
    }

    private var toolbar: some View {
        HawkstopGlassGroup {
            HStack {
                Button { if sheet.isPresented { sheet.close() } else { dismiss() } } label: {
                    FASymbol("xmark").font(.brand(.headline)).frame(width: 28, height: 32)
                }
                .hawkstopGlassButton(shape: .circle)
                .accessibilityLabel("Close event")
                Spacer()
                Button { sharingEvent = event } label: {
                    Label("Share", symbol: "square.and.arrow.up").font(.brand(.subheadline, weight: .semibold)).frame(minHeight: 32)
                }.hawkstopGlassButton()
            }
        }.padding(.horizontal, 20).padding(.top, 18 + sheet.topInset)
    }

    private var quickActions: some View {
        HawkstopGlassGroup {
            HStack(spacing: 10) {
                if event.hawkPoints > 0 {
                    quickAction("Hawk Points", symbol: "sparkles") { notice = .points }
                }
                quickAction(isSaved ? "Saved" : "Save", symbol: isSaved ? "bookmark.fill" : "bookmark", selected: isSaved) { store.toggleSave(event) }
                quickAction("Directions", symbol: "location.fill") { openDirections() }
                quickAction("Add to Cal", symbol: "calendar.badge.plus") { notice = .calendar }
            }.padding(.vertical, 6)
        }
    }

    private func quickAction(_ title: String, symbol: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                if title == "Hawk Points" {
                    HStack(spacing: 3) {
                        Text("+\(event.hawkPoints)")
                        FASymbol(symbol)
                    }.font(.brand(.headline))
                } else {
                    FASymbol(symbol).font(.brand(.headline))
                }
                Text(title).font(.brand(.caption, weight: .semibold))
            }.frame(maxWidth: .infinity)
        }
        .buttonStyle(SizedGlassButtonStyle(height: quickActionHeight, cornerRadius: 12, tint: .white, neutral: true))
        .accessibilityLabel(title == "Hawk Points" ? "\(event.hawkPoints) Hawk Points, demo" : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var organizerCard: some View {
        if event.isCollaboration {
            VStack(alignment: .leading, spacing: 10) {
                Text("Hosted by").font(.brand(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                    .accessibilityAddTraits(.isHeader)
                ForEach(event.hosts) { host in hostRow(host) }
            }
        } else if let host = event.hosts.first {
            hostRow(host)
        }
    }

    private func hostRow(_ host: EventHost) -> some View {
        let following = store.followedIDs.contains(host.id)
        return HStack(spacing: 10) {
            Button {
                selectedHost = host.organizer
            } label: {
                HStack(spacing: 8) {
                    Group {
                        if event.isCollaboration {
                            RemoteTeamLogo(url: host.logoURL, fallback: event.calendarBranch.asset)
                        } else if event.source != nil {
                            EventOrganizerLogo(event: event)
                        } else {
                            Text(host.organizer.abbreviation).font(.brand(.caption, weight: .bold))
                        }
                    }.frame(width: 26, height: 26).clipShape(Circle())
                    HStack(spacing: 4) {
                    Text(host.organizer.name)
                        .font(.brand(.subheadline, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.leading)
                    FASymbol("chevron.right")
                        .font(.brand(.caption2))
                        .foregroundStyle(.white.opacity(0.4))
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            Button { store.toggleFollow(host.organizer) } label: {
                Text(following ? "Following" : "Follow").font(.brand(.caption, weight: .semibold)).frame(minHeight: 24)
            }.buttonStyle(DetailFollowButtonStyle())
                .accessibilityLabel("\(following ? "Unfollow" : "Follow") \(host.organizer.name)")
        }
    }

    private var eventHeading: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(event.title).font(.brand(.largeTitle, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            organizerCard
            EventDetailFacts(event: event).padding(.top, 8)
            if event.attendeeCount > 0 { AvatarStack(count: event.attendeeCount) }
        }
    }

    private var eventInformation: some View {
        VStack(alignment: .leading, spacing: 24) {
            aboutSection
            Divider().overlay(.white.opacity(0.12))
            contactSection
        }.detailPanel()
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("About Event").font(.brand(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            if store.loadingDetailIDs.contains(event.id), event.description.isEmpty || event.description == RubricEventsFeed.placeholderDescription {
                ParagraphSkeleton()
            } else {
                Text(event.description).font(.brand(.body)).lineSpacing(6).foregroundStyle(.white.opacity(0.88)).textSelection(.enabled)
            }
        }
    }

    private var contactSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Contact").font(.brand(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            Text(event.hostSummary).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white)
            Text(event.organizer.department).font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.65))
            Label(event.organizer.campus, symbol: "building.2").font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.65))
            if let source = event.source, !source.contactEmail.isEmpty,
               let url = URL(string: "mailto:\(source.contactEmail)") {
                Link(source.contactEmail, destination: url)
                    .font(.brand(.subheadline))
                    .tint(HawkstopColors.laurierGold)
            } else {
                Text(event.hosts.allSatisfy({ committee(for: $0).isEmpty }) ? "See the original listing for organizer contact details." : "Reach out to a committee member below.")
                    .font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.65))
            }
            ForEach(event.hosts) { host in
                let members = committee(for: host)
                if !members.isEmpty {
                    CommitteeList(members: members, title: event.isCollaboration ? "\(host.organizer.name) committee" : "Committee",
                        primary: .white, secondary: .white.opacity(0.65), avatarFill: .white.opacity(0.1))
                        .padding(.top, 6)
                }
            }
        }
    }

    private var sourceNotice: String {
        guard let source = event.source else { return "Demo event" }
        return "Source: \(event.calendarBranch.title) · Updated \(source.importedAt). Check the original listing for updates."
    }
    private var registrationButtonTitle: String {
        if event.calendarBranch != .studentsUnion { return "View event" }

        let trimmed = event.priceLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.isEmpty || lower.contains("free") || lower == "$0" || lower == "$0.00" {
            return "Register for free"
        }
        if trimmed.starts(with: "$") {
            return "Register \(trimmed)"
        } else if Double(trimmed) != nil {
            return "Register $\(trimmed)"
        } else {
            return "Register \(trimmed)"
        }
    }

    private var floatingRegistration: some View {
        Button {
            store.register(for: event)
            if let url = event.ticketURL ?? event.source?.url { openURL(url) } else { notice = .registration }
        } label: {
            HStack(spacing: 10) {
                FAIcon(.ticket, size: 16)
                Text(registrationButtonTitle)
                FASymbol("arrow.up.right")
                    .font(.brand(.footnote, weight: .semibold))
            }
            .font(.brand(.subheadline, weight: .bold))
            .padding(.horizontal, 24)
        }
        .buttonStyle(SizedGlassButtonStyle(height: registrationHeight, cornerRadius: registrationHeight / 2, tint: HawkstopColors.laurierGold, prominent: true))
        .shadow(color: HawkstopColors.laurierGold.opacity(0.22), radius: 24, y: 8)
        .padding(.horizontal, 24).padding(.bottom, 18 + sheet.bottomInset)
        .accessibilityHint("Opens the organizer’s original listing and current ticket availability")
    }

    private func openDirections() {
        maps.openDirections(to: event.venue)
    }
}

#Preview {
    EventDetailSheet(event: MockEventsStore.events()[0])
        .environment(EventStore()).environment(VenueMapStore()).preferredColorScheme(.dark)
}
