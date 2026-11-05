import SwiftUI
import HawkstopKit

/// Design exploration: three Sports layouts over the same athletics data, switched from a floating button.
enum SportsVariant: String, CaseIterable, Identifiable {
    case scoreboard, matchList, hybrid
    var id: Self { self }
    var title: String {
        switch self {
        case .scoreboard: "Scoreboard"
        case .matchList: "Match list"
        case .hybrid: "Hybrid"
        }
    }
    var reference: String {
        switch self {
        case .scoreboard: "After Apple Sports"
        case .matchList: "After FotMob"
        case .hybrid: "Best of both"
        }
    }
    var symbol: String {
        switch self {
        case .scoreboard: "scoreboard"
        case .matchList: "list.bullet"
        case .hybrid: "rectangle.3.group.fill"
        }
    }
}

struct SportsView: View {
    @Environment(EventStore.self) private var store
    @AppStorage("sportsVariant") private var variant = SportsVariant.hybrid
    let open: (CampusEvent) -> Void

    var body: some View {
        let board = SportsBoard(events: store.index.fixtures)
        let isLoading = store.isLoadingSeason || store.isRefreshing
        Group {
            switch variant {
            // The scoreboard attaches its own `.refreshable` so the action doesn't leak into the game sheet's scroll views.
            case .scoreboard: ScoreboardSportsView(board: board, isLoading: isLoading, open: open)
            // The match list refreshes only its games list, so the week calendar above stays horizontal-only.
            case .matchList: MatchListSportsView(board: board, isLoading: isLoading, open: open)
            case .hybrid: HybridSportsView(board: board, isLoading: isLoading, open: open).refreshable { await store.refresh(force: true) }
            }
        }
        .overlay(alignment: .bottomTrailing) { SportsVariantButton(variant: $variant).padding(.trailing, 18).padding(.bottom, 14) }
        .task { await store.refreshAthleticsSeason() }
        .animation(.snappy, value: variant)
    }
}

private struct SportsVariantButton: View {
    @Binding var variant: SportsVariant
    var body: some View {
        Menu {
            Picker("Layout", selection: $variant) {
                ForEach(SportsVariant.allCases) { item in
                    Label { Text(item.title); Text(item.reference) } icon: { Image(faSymbol: item.symbol) }.tag(item)
                }
            }
        } label: {
            FASymbol(variant.symbol).font(.brand(.title3, weight: .semibold))
                .foregroundStyle(.black)
                .frame(width: 56, height: 56)
                .background(HawkstopColors.laurierGold, in: Circle())
                .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Sports layout, \(variant.title)")
        .accessibilityHint("Switch between Scoreboard, Match list and Hybrid layouts")
        .sensoryFeedback(.selection, trigger: variant)
    }
}
