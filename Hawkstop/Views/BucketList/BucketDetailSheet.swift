import SwiftUI
import HawkstopKit

/// Shares the event sheet's presentation and scroll handoff, with experience-specific content.
struct BucketDetailSheet: View {
    let item: BucketItem
    var store: BucketListStore
    @Environment(\.eventSheet) private var sheet
    @Environment(\.dismiss) private var dismiss
    @State private var editingMemory = false
    private var completed: Bool { store.isCompleted(item) }
    private var photo: BucketPhoto { item.photo(for: store.selectedCampus ?? .waterloo) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 26) {
                    heading
                    information
                    VStack(alignment: .leading, spacing: 12) {
                        Text("The experience").font(.brand(.headline, weight: .bold))
                        Text(item.description).font(.brand(.body))
                            .foregroundStyle(HawkstopColors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !item.tips.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Make it happen", systemImage: "lightbulb")
                                .font(.brand(.headline, weight: .bold))
                            Text(item.tips).font(.brand(.subheadline))
                                .foregroundStyle(HawkstopColors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }.detailPanel()
                    }
                    if completed || store.reflection(for: item) != nil || store.proofImageURL(for: item) != nil {
                        memory
                    }
                    if let source = item.sourceURL {
                        Link(destination: source) {
                            HStack {
                                Label("Explore this experience", systemImage: "arrow.up.right.square")
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption)
                            }.font(.brand(.subheadline, weight: .semibold)).frame(minHeight: 44)
                        }
                        .foregroundStyle(HawkstopColors.textPrimary)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(photo.caption).font(.brand(.caption))
                        Link("Photo: \(photo.credit)", destination: photo.sourceURL)
                            .font(.brand(.caption)).frame(minHeight: 44, alignment: .leading)
                    }
                    .foregroundStyle(HawkstopColors.textSecondary)
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, sheet.bottomInset + 115)
            }
            .padding(.top, sheet.topInset)
            .eventSheetScroll()
        }
        .scrollIndicators(.hidden)
        .background {
            PosterDetailBackdrop { Image(photo.assetName).resizable().scaledToFill() }
        }
        .overlay(alignment: .top) { toolbar.padding(.top, sheet.topInset + 8) }
        .overlay(alignment: .bottom) { completionAction }
        .sheet(isPresented: $editingMemory) { BucketCompletionSheet(item: item, store: store) }
        .sensoryFeedback(.selection, trigger: completed)
        .preferredColorScheme(.dark)
        .environment(\.colorScheme, .dark)
        .accessibilityAction(.escape) { close() }
    }

    private var hero: some View {
        GeometryReader { geometry in
            Image(photo.assetName)
                .resizable().scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .white, location: 0.15),
                        .init(color: .white, location: 0.65),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
        }
        .frame(height: 320)
        .accessibilityLabel(photo.caption)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(item.category.rawValue, systemImage: item.category.icon)
                .font(.brand(.subheadline, weight: .semibold))
                .foregroundStyle(HawkstopColors.textSecondary)
            Text(item.title)
                .font(.brand(.largeTitle, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let date = store.completedDate(for: item), completed {
                Label("Experienced \(date.formatted(date: .abbreviated, time: .omitted))", systemImage: "checkmark.circle.fill")
                    .font(.brand(.subheadline, weight: .semibold))
            }
        }
        .foregroundStyle(HawkstopColors.textPrimary)
    }

    private var information: some View {
        VStack(spacing: 16) {
            metadata(item.campus == .all ? "Waterloo & Brantford" : item.campus.rawValue, subtitle: "Campus & community", icon: "mappin.and.ellipse")
            metadata(item.year.shortTitle, subtitle: "Suggested year · go at your own pace", icon: "graduationcap")
            metadata("\(item.points) points", subtitle: "For your personal bucket list", icon: "sparkles")
        }
        .detailPanel()
    }

    private func metadata(_ title: String, subtitle: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Group {
                if icon == "mappin.and.ellipse" { FAIcon(.locationDot, size: 20) }
                else { Image(systemName: icon).font(.title3) }
            }
            .frame(width: 28)
            .foregroundStyle(HawkstopColors.textSecondary)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.brand(.subheadline, weight: .semibold))
                Text(subtitle).font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
            }
            Spacer(minLength: 0)
        }.accessibilityElement(children: .combine)
    }

    private var memory: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your memory").font(.brand(.headline, weight: .bold))
                Spacer()
                Button("Edit") { editingMemory = true }
                    .font(.brand(.subheadline, weight: .semibold)).frame(minHeight: 44)
            }
            if let image = store.proofImage(for: item) {
                Image(uiImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .accessibilityLabel("Your photo of this experience")
            }
            if let reflection = store.reflection(for: item) {
                Text(reflection).font(.brand(.body)).foregroundStyle(HawkstopColors.textSecondary)
            } else {
                Text("What made it memorable? Add a photo or a few words to keep this moment.")
                    .font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
            }
        }
    }

    private var toolbar: some View {
        HawkstopGlassGroup {
            HStack {
                Button(action: close) {
                    Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                }
                .hawkstopGlassButton()
                .accessibilityLabel("Close experience")
                Spacer()
                ShareLink(item: "\(item.title) — My Laurier bucket list\n\(item.sourceURL?.absoluteString ?? "")") {
                    Image(systemName: "square.and.arrow.up").font(.headline).frame(width: 44, height: 44)
                }
                .hawkstopGlassButton()
                .accessibilityLabel("Share experience")
            }
        }.padding(.horizontal, 20)
    }

    private var completionAction: some View {
        VStack(spacing: 0) {
            Button {
                if completed { editingMemory = true }
                else { store.toggleCompleted(item: item) }
            } label: {
                Label(completed ? "Add a memory" : "Mark as experienced", systemImage: completed ? "camera" : "checkmark.circle")
                    .font(.brand(.headline, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .hawkstopGlassButton(tint: HawkstopColors.laurierGold, prominent: true)
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, sheet.bottomInset + 16)
        }
    }

    private func close() {
        if sheet.isPresented { sheet.close() } else { dismiss() }
    }
}
