import SwiftUI
import HawkstopKit

/// A society's committee from its Students’ Union page, so students have a person to reach out to.
struct CommitteeList: View {
    let members: [OrganizerMember]
    var title = "Committee"
    var primary = HawkstopColors.textPrimary
    var secondary = HawkstopColors.textSecondary
    var avatarFill = HawkstopColors.laurierPurple
    var rowInset: CGFloat = 20

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.brand(.headline)).foregroundStyle(primary).accessibilityAddTraits(.isHeader)
            if members.count <= 3 {
                ForEach(members) { row($0) }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: Array(repeating: GridItem(.fixed(48), spacing: 14), count: 3), spacing: 20) {
                        ForEach(members) { row($0).frame(width: 240, alignment: .leading) }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .edgeToEdgeRow(inset: rowInset)
            }
        }
    }

    private func row(_ member: OrganizerMember) -> some View {
        HStack(spacing: 12) {
            Text(initials(member.name))
                .font(.brand(.subheadline, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(avatarFill, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.name).font(.brand(.body, weight: .semibold)).foregroundStyle(primary)
                if !member.role.isEmpty {
                    Text(member.role).font(.brand(.subheadline)).foregroundStyle(secondary)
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
