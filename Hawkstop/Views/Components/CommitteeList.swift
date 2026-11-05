import SwiftUI
import HawkstopKit

/// A society's committee from its Students’ Union page, so students have a person to reach out to.
struct CommitteeList: View {
    let members: [OrganizerMember]
    var title = "Committee"
    var primary = HawkstopColors.textPrimary
    var secondary = HawkstopColors.textSecondary
    var avatarFill = HawkstopColors.laurierPurple

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.brand(.headline)).foregroundStyle(primary).accessibilityAddTraits(.isHeader)
            if members.count <= 3 {
                ForEach(members) { row($0) }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: Array(repeating: GridItem(.fixed(44), spacing: 12), count: 3), spacing: 20) {
                        ForEach(members) { row($0).frame(width: 230, alignment: .leading) }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
            }
        }
    }

    private func row(_ member: OrganizerMember) -> some View {
        HStack(spacing: 12) {
            Text(initials(member.name))
                .font(.brand(.caption, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(avatarFill, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.name).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(primary)
                if !member.role.isEmpty {
                    Text(member.role).font(.brand(.caption)).foregroundStyle(secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func initials(_ name: String) -> String {
        let words = name.split(separator: " ")
        return [words.first, words.count > 1 ? words.last : nil]
            .compactMap { $0?.first.map(String.init) }
            .joined()
            .uppercased()
    }
}
