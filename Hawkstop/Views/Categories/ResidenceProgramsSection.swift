import SwiftUI
import HawkstopKit

/// Residence and FYLP branch pages list their collectives, learning communities and councils as rows of badges.
struct ResidenceProgramsSection: View {
    let branch: CampusBranch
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
                                    NavigationLink { ResidenceProgramDetailView(program: program) } label: {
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
                        .scrollClipDisabled()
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
                Image(asset).resizable().scaledToFit()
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

struct ResidenceProgramDetailView: View {
    let program: ResidenceProgram

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 14) {
                    ResidenceProgramBadge(program: program, size: 112)
                    Text(program.name)
                        .font(.brand(.title2, weight: .bold))
                        .multilineTextAlignment(.center)
                    HStack(spacing: 6) {
                        chip(program.kind.label)
                        if let campus = program.campus { chip(campus + " campus") }
                    }
                }
                .frame(maxWidth: .infinity)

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

                if !program.summary.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("About").font(.brand(.headline))
                        Text(program.summary)
                            .font(.brand(.body))
                            .foregroundStyle(HawkstopColors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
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

                VStack(spacing: 10) {
                    if program.kind == .affinityGroup {
                        Link(destination: ResidenceProgramsDirectory.affinityJoinURL) {
                            Label("Join via @laurierresidence", systemImage: "camera")
                                .font(.openSans(.headline, weight: .bold)).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SizedGlassButtonStyle(height: 52, cornerRadius: 26, tint: HawkstopColors.laurierGold, prominent: true))
                    }
                    Link(destination: program.url) {
                        Label("View on Laurier’s site", systemImage: "arrow.up.right")
                            .font(.openSans(.subheadline, weight: .semibold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SizedGlassButtonStyle(height: 48, cornerRadius: 24, tint: HawkstopColors.accent))
                }
            }
            .padding(20)
            .padding(.bottom, 30)
        }
        .background { CampusBackground() }
        .navigationTitle(program.kind.label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.brand(.caption, weight: .semibold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(program.tint.opacity(0.14), in: Capsule())
            .foregroundStyle(program.tint)
    }
}
