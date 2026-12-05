import SwiftUI
import HawkstopKit

struct DiscoverEventGrid: View {
    let events: [CampusEvent]
    let open: (CampusEvent) -> Void
    var body: some View {
        if events.isEmpty {
            AppEmptyState(title: "Nothing Here, Yet", message: "More campus events will appear here.", icon: .calendar)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3), alignment: .top, spacing: 24) {
                    ForEach(events) { event in
                        VStack(spacing: 10) {
                            EventRow(event: event, horizontalInset: 0, swipeActionsEnabled: false) { open(event) }
                            Divider().overlay(HawkstopColors.divider)
                        }.frame(width: 330, alignment: .topLeading)
                    }
                }.padding(.vertical, 4)
            }.frame(height: 440)
        }
    }
}

private enum DiscoverCampus: String, CaseIterable, Identifiable {
    case waterloo = "Waterloo", brantford = "Brantford", milton = "Milton"
    var id: String { rawValue }
    var image: String { "campus-" + rawValue.lowercased() }
    var symbol: String {
        switch self {
        case .waterloo: "graduationcap"
        case .brantford: "building.columns"
        case .milton: "building.2"
        }
    }
}

struct CampusPhotoSection: View {
    let open: (CampusEvent) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Campuses").font(.brand(.title3, weight: .bold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(DiscoverCampus.allCases) { campus in
                        NavigationLink {
                            CampusEventsView(campus: campus, open: open)
                        } label: {
                            CampusPhotoCard(campus: campus)
                        }.buttonStyle(.plain)
                    }
                }.padding(.vertical, 1)
            }
        }
    }
}

private struct CampusPhotoCard: View {
    let campus: DiscoverCampus
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var photo: some View {
        Image(campus.image).resizable().scaledToFill().frame(width: 184, height: 184).clipped()
    }

    var body: some View {
        photo
            .overlay {
                if !reduceTransparency {
                    photo.blur(radius: 10)
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0.42), .init(color: .black, location: 0.85)], startPoint: .top, endPoint: .bottom))
                }
                LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .topLeading) {
                badge.padding(12)
            }
            .overlay(alignment: .bottomLeading) {
                Text(campus.rawValue).font(.brand(.title3, weight: .bold)).foregroundStyle(.white).padding(14)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.25), lineWidth: 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(campus.rawValue) campus events")
    }

    @ViewBuilder private var badge: some View {
        let icon = FASymbol(campus.symbol).font(.brand(size: 21, weight: .medium))
            .foregroundStyle(.white).frame(width: 42, height: 42)
        if #available(iOS 26, *), !reduceTransparency {
            icon.glassEffect(.regular.tint(.black.opacity(0.12)), in: .circle)
        } else {
            icon.background(reduceTransparency ? Color.black.opacity(0.75) : Color.black.opacity(0.35), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.3)))
        }
    }
}

private struct CampusEventsView: View {
    @Environment(EventStore.self) private var store
    let campus: DiscoverCampus
    let open: (CampusEvent) -> Void
    private var events: [CampusEvent] {
        store.events.filter { $0.organizer.campus.localizedCaseInsensitiveContains(campus.rawValue) }
            .sorted { $0.startDate < $1.startDate }
    }
    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 22) {
                Image(campus.image).resizable().scaledToFill().frame(height: 170).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 20)).accessibilityHidden(true)
                Text("\(campus.rawValue) Campus").font(.brand(.title2, weight: .bold))
                Text("\(events.count) \(events.count == 1 ? "event" : "events") to explore")
                    .font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
            }.listRowBackground(Color.clear).listRowSeparator(.hidden).padding(.vertical, 10)
            DatedEventList(events: events, open: open)
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .background { CampusBackground() }
        .navigationTitle(campus.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

struct CampusBranchSection: View {
    let open: (CampusEvent) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Campus branches").font(.brand(.title3, weight: .bold))
            ForEach(CampusBranch.allCases) { branch in
                NavigationLink { CategoryClubDetailView(type: .branch(branch), open: open) } label: {
                    HStack(spacing: 14) {
                        CampusBranchMark(branch: branch, size: 66, square: true)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(branch.title).font(.openSans(size: 16, weight: .bold)).foregroundStyle(HawkstopColors.textPrimary)
                            Text(branch.summary).font(.openSans(size: 15)).foregroundStyle(HawkstopColors.textSecondary).lineLimit(2)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        FASymbol("chevron.right").font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                if branch != CampusBranch.allCases.last { Divider() }
            }
        }
    }
}

/// The daily Hawkle word game entry on Discover.
struct DailyGameSection: View {
    let play: () -> Void
    @State private var store = HawkleStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Daily Game").font(.brand(.title3, weight: .bold))
            Button(action: play) { card }
                .buttonStyle(.plain)
                .accessibilityLabel("Hawkle, daily word game. \(status)")
                .accessibilityHint("Opens the game")
        }
        .onAppear { store.rollOverIfNeeded() }
    }

    private var status: String {
        switch store.status {
        case .playing:
            store.guesses.isEmpty ? "Play today's word" : "\(HawkleGame.maxGuesses - store.guesses.count) guesses left"
        case .won:
            store.liveStreak > 1 ? "Solved in \(store.guesses.count) · 🔥 \(store.liveStreak)-day streak" : "Solved in \(store.guesses.count)"
        case .lost:
            "Back tomorrow for a new word"
        }
    }

    private var card: some View {
        HStack(spacing: 16) {
            miniGrid
            VStack(alignment: .leading, spacing: 4) {
                Text("Hawkle").font(.brand(size: 24, weight: .heavy))
                Text("Guess the Laurier word in 6 tries").font(.brand(size: 14)).opacity(0.8)
                Text(status).font(.brand(size: 13, weight: .bold))
                    .foregroundStyle(HawkstopColors.laurierGold)
                    .padding(.top, 4)
            }
            .foregroundStyle(.white)
            Spacer(minLength: 0)
            Text(store.isComplete ? "Stats" : "Play")
                .font(.brand(size: 15, weight: .bold))
                .foregroundStyle(HawkstopColors.laurierPurple)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(HawkstopColors.laurierGold, in: Capsule())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [HawkstopColors.laurierPurple, HawkstopColors.laurierPurpleLight], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.25), lineWidth: 1))
    }

    /// A 3×3 tile motif in the game's colours.
    private var miniGrid: some View {
        let fills: [Color] = [.white.opacity(0.18), HawklePalette.present, .white.opacity(0.18),
                              HawklePalette.correct, .white.opacity(0.18), HawklePalette.present,
                              HawklePalette.correct, HawklePalette.correct, HawklePalette.correct]
        return VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { c in
                        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(fills[r * 3 + c]).frame(width: 18, height: 18)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
