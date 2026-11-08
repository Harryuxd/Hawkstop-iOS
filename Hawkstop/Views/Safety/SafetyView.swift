import SwiftUI
import HawkstopKit

private enum SafetyColors {
    static let accent = HawkstopColors.accent
    static let purpleTile = Color(uiColor: UIColor { trait in
        UIColor(trait.userInterfaceStyle == .dark ? Color(hex: 0x9D7FE0) : HawkstopColors.laurierPurple)
    })
}

/// Laurier campus safety: one-tap Special Constables and 911, then a card grid of safety services.
struct SafetyView: View {
    @Environment(EventStore.self) private var store
    @State private var picked: SafetyCampus?

    private var campus: SafetyCampus { picked ?? SafetyCampus(store.campus) }
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header.padding(.bottom, 8)
                SafetyEmergencyCard()
                LazyVGrid(columns: columns, spacing: 12) {
                    NavigationLink {
                        SafetyContactsView(title: "Hawk Walk", campus: campus, sections: [SafetyDirectory.hawkWalk(campus)])
                    } label: {
                        SafetyTile(title: "Hawk Walk", subtitle: "Walk home with a volunteer", icon: .personWalking, tint: SafetyColors.purpleTile)
                    }
                    NavigationLink {
                        SafetyContactsView(title: "Support", campus: campus, sections: SafetyDirectory.support(campus))
                    } label: {
                        SafetyTile(title: "Support", subtitle: "Crisis and wellness lines", icon: .handHoldingHeart, tint: HawkstopColors.violet)
                    }
                    NavigationLink {
                        SafetyContactsView(title: "Report a concern", campus: campus, sections: SafetyDirectory.report)
                    } label: {
                        SafetyTile(title: "Report", subtitle: "Tell Special Constables", icon: .circleExclamation, tint: HawkstopColors.orange)
                    }
                    NavigationLink {
                        SafetyProceduresView()
                    } label: {
                        SafetyTile(title: "Procedures", subtitle: "Lockdown, fire and more", icon: .triangleExclamation, tint: HawkstopColors.laurierGold)
                    }
                    Link(destination: SafetyDirectory.alertsURL) {
                        SafetyTile(title: "Campus alerts", subtitle: "@WLUSCS on X", icon: .bullhorn, tint: HawkstopColors.skyBlue, opensExternally: true)
                    }
                    NavigationLink {
                        SafetyContactsView(title: "Community help", campus: campus, sections: SafetyDirectory.community(campus))
                    } label: {
                        SafetyTile(title: "Community", subtitle: "Police and health advice", icon: .lifeRing, tint: HawkstopColors.olive)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
        .background(HomeCardStyle.pageBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationTitle("Safety")
        .sensoryFeedback(.selection, trigger: campus)
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("Safety")
                .font(.brand(.largeTitle, weight: .bold))
                .foregroundStyle(HawkstopColors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Menu {
                Picker("Campus", selection: Binding(get: { campus }, set: { picked = $0 })) {
                    ForEach(SafetyCampus.allCases) { Text($0.rawValue).tag($0) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(campus.rawValue).font(.brand(.subheadline, weight: .semibold))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(SafetyColors.accent)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(HomeCardStyle.surface, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Campus, \(campus.rawValue)")
        }
        .padding(.horizontal, 4)
    }
}

/// The top card: Laurier's 24/7 emergency line, with call buttons for Special Constables and 911.
private struct SafetyEmergencyCard: View {
    private let constables = SafetyDirectory.specialConstables

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Emergency").font(.brand(.headline)).foregroundStyle(HawkstopColors.textPrimary)
                Spacer()
                Text("24/7 · All campuses").font(.brand(.footnote)).foregroundStyle(HawkstopColors.textSecondary)
            }
            Text(constables.phone ?? "")
                .font(.brand(size: 34, weight: .bold))
                .foregroundStyle(HawkstopColors.textPrimary)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .padding(.top, 14)
            Text("Laurier Special Constable Service")
                .font(.brand(.subheadline))
                .foregroundStyle(HawkstopColors.textSecondary)
                .padding(.top, 2)

            HStack(spacing: 12) {
                if let url = constables.phoneURL {
                    Link(destination: url) { pill("Call Constables", foreground: .white) }
                        .background(HawkstopColors.laurierRed, in: Capsule())
                        .accessibilityLabel("Call Special Constables, \(constables.phone ?? "")")
                }
                Link(destination: URL(string: "tel:911")!) { pill("Call 911", foreground: HawkstopColors.textPrimary) }
                    .background(HawkstopColors.pillBackground, in: Capsule())
            }
            .padding(.top, 22)

            Link(destination: URL(string: "tel:\(SafetyDirectory.tty.filter(\.isNumber))")!) {
                Text("Deaf or hard of hearing? TTY \(SafetyDirectory.tty)")
                    .font(.brand(.footnote))
                    .foregroundStyle(HawkstopColors.textSecondary)
                    .underline()
                    .frame(minHeight: 44)
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 8)
        .background(HomeCardStyle.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color(hex: 0x505588).opacity(0.06), radius: 15, y: 8)
    }

    private func pill(_ title: String, foreground: Color) -> some View {
        Text(title)
            .font(.brand(.headline))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Capsule())
    }
}

/// A grid card: title and chevron above a tinted illustration panel, as in Cash App's Money tab.
private struct SafetyTile: View {
    let title: String
    let subtitle: String
    let icon: FontAwesomeIcon
    let tint: Color
    var opensExternally = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.brand(.headline)).foregroundStyle(HawkstopColors.textPrimary).lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: opensExternally ? "arrow.up.right" : "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(HawkstopColors.textSecondary)
            }
            Text(subtitle)
                .font(.brand(.footnote))
                .foregroundStyle(HawkstopColors.textSecondary)
                .lineLimit(2, reservesSpace: true)
            Spacer(minLength: 12)
            illustration
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
        .background(HomeCardStyle.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color(hex: 0x505588).opacity(0.06), radius: 15, y: 8)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(subtitle)")
        .accessibilityHint(opensExternally ? "Opens in your browser" : "")
    }

    private var illustration: some View {
        ZStack(alignment: .bottomTrailing) {
            tint.opacity(0.12)
            Circle().fill(tint.opacity(0.2)).frame(width: 96, height: 96).offset(x: 24, y: 30)
            FAIcon(icon, size: 42, color: tint).padding(.trailing, 16).padding(.bottom, 14)
        }
        .frame(height: 92)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Contacts with call, text, email and web actions.
struct SafetyContactsView: View {
    let title: String
    let campus: SafetyCampus
    let sections: [SafetyContactSection]

    var body: some View {
        List {
            ForEach(sections) { section in
                Section {
                    ForEach(section.contacts) { SafetyContactRow(contact: $0) }
                } header: {
                    Text(section.title).font(.brand(.footnote, weight: .semibold))
                } footer: {
                    if let footer = section.footer { Text(footer).font(.brand(.footnote)) }
                }
            }
            Section {
                SafetyContactRow(contact: SafetyDirectory.specialConstables)
            } header: {
                Text("Emergency").font(.brand(.footnote, weight: .semibold))
            } footer: {
                Text("In immediate danger, call 911.").font(.brand(.footnote))
            }
        }
        .scrollContentBackground(.hidden)
        .background(HomeCardStyle.pageBackground.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text(campus.rawValue).font(.brand(.footnote, weight: .semibold)).foregroundStyle(HawkstopColors.textSecondary)
            }
        }
    }
}

private struct SafetyContactRow: View {
    let contact: SafetyContact

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(contact.name).font(.brand(.headline)).foregroundStyle(HawkstopColors.textPrimary)
                if let detail = contact.detail {
                    Text(detail).font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { actions }
                VStack(alignment: .leading, spacing: 8) { actions }
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder private var actions: some View {
        if let url = contact.phoneURL, let phone = contact.phone {
            action("Call \(phone)", icon: .phone, url: url)
        }
        if let url = contact.textURL {
            action("Text", icon: .commentSms, url: url)
        }
        if let url = contact.emailURL {
            action("Email", icon: .envelope, url: url)
        }
        if let url = contact.link {
            action("Open form", icon: .chevronRight, url: url)
        }
    }

    private func action(_ title: String, icon: FontAwesomeIcon, url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 6) {
                FAIcon(icon, size: 12)
                Text(title).font(.brand(.subheadline, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(minHeight: 30)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(SafetyColors.accent)
    }
}

/// Laurier's emergency procedures, all expanded so nothing is hidden behind a tap in an emergency.
struct SafetyProceduresView: View {
    var body: some View {
        List {
            Section {
                SafetyContactRow(contact: SafetyDirectory.specialConstables)
            } footer: {
                Text("Follow any instructions from emergency notifications or responders.").font(.brand(.footnote))
            }
            ForEach(SafetyDirectory.procedures) { procedure in
                Section {
                    ForEach(Array(procedure.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(index + 1)")
                                .font(.brand(.subheadline, weight: .bold))
                                .foregroundStyle(SafetyColors.accent)
                                .frame(minWidth: 16)
                            Text(step).font(.brand(.body)).foregroundStyle(HawkstopColors.textPrimary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    HStack(spacing: 8) {
                        FAIcon(procedure.icon, size: 13, color: SafetyColors.accent)
                        Text(procedure.title).font(.brand(.subheadline, weight: .bold)).foregroundStyle(HawkstopColors.textPrimary)
                        Text(procedure.action).font(.brand(.footnote)).foregroundStyle(HawkstopColors.textSecondary)
                    }
                    .textCase(nil)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(HomeCardStyle.pageBackground.ignoresSafeArea())
        .navigationTitle("Emergency procedures")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

#Preview {
    NavigationStack { SafetyView() }
        .environment(EventStore())
}
