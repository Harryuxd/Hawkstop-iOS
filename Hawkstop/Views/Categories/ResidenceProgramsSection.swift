import SwiftUI
import HawkstopKit

/// Residence and LOCUS branch pages list their collectives and councils as rows of badges.
struct ResidenceProgramsSection: View {
    let branch: CampusBranch
    let open: (CampusEvent) -> Void
    private var groups: [ResidenceProgramGroup] { ResidenceProgramsDirectory.groups(for: branch) }

    var body: some View {
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.title).font(.brand(.headline))
                        if !group.intro.isEmpty {
                            Text(group.intro)
                                .font(.brand(.footnote))
                                .foregroundStyle(HawkstopColors.textSecondary)
                                .lineLimit(3)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 14) {
                                ForEach(group.programs) { program in
                                    NavigationLink {
                                        CategoryClubDetailView(type: .club(program.organizer), open: open)
                                    } label: {
                                        VStack(spacing: 8) {
                                            ResidenceProgramBadge(program: program, size: 68)
                                            Text(program.shortName)
                                                .font(.brand(size: 12, weight: .semibold))
                                                .foregroundStyle(HawkstopColors.textPrimary)
                                                .multilineTextAlignment(.center)
                                                .lineLimit(3)
                                                .minimumScaleFactor(0.8)
                                                .allowsTightening(true)
                                                .frame(width: 88)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(program.name + (program.campus.map { ", " + $0 } ?? ""))
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .edgeToEdgeRow()
                    }
                }
            }
        }
    }
}

/// The collective's own logo when Laurier publishes one, otherwise an icon in the same ringed-circle style.
struct ResidenceProgramBadge: View {
    let program: ResidenceProgram
    let size: CGFloat

    var body: some View {
        Group {
            if let asset = program.logoAsset {
                if asset.hasPrefix("branch-") {
                    Image(asset).resizable().scaledToFill().clipShape(Circle())
                } else {
                    Image(asset).resizable().scaledToFit()
                }
            } else {
                FAIcon(program.icon, size: size * 0.36, color: program.tint)
                    .frame(width: size, height: size)
                    .background(program.tint.opacity(0.14), in: Circle())
                    .overlay(Circle().strokeBorder(program.tint, lineWidth: size * 0.06))
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            if program.isNew {
                Text("NEW").font(.brand(size: 9, weight: .heavy))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(HawkstopColors.laurierGold, in: Capsule())
                    .foregroundStyle(.black)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Expandable sections for a Residence collective or council on its organizer page.
struct ResidenceProgramDetailsBlock: View {
    let program: ResidenceProgram
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                chip(program.kind.label)
                if let campus = program.campus { chip(campus + " campus") }
            }

            if !program.questions.isEmpty || !program.sections.isEmpty {
                Button {
                    withAnimation(.snappy(duration: 0.22)) { expanded.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Text(expanded ? "Hide Program Details" : "Program Details & How to Join")
                            .font(.brand(.subheadline, weight: .semibold))
                            .foregroundStyle(HawkstopColors.textPrimary)
                        Spacer()
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(HawkstopColors.textSecondary)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(HawkstopColors.textPrimary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if expanded {
                VStack(alignment: .leading, spacing: 18) {
                    if !program.questions.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Is this you?").font(.brand(.headline))
                            ForEach(program.questions, id: \.self) { question in
                                Label { Text(question).font(.brand(.subheadline)) } icon: {
                                    Image(systemName: "questionmark.circle.fill").foregroundStyle(program.tint)
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(program.tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }

                    ForEach(program.sections, id: \.title) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(section.title).font(.brand(.headline))
                            ForEach(section.items, id: \.self) { item in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Circle().fill(program.tint).frame(width: 6, height: 6).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                                    Text(item).font(.brand(.subheadline)).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.brand(.caption, weight: .semibold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(program.tint.opacity(0.14), in: Capsule())
            .foregroundStyle(program.tint)
    }
}
