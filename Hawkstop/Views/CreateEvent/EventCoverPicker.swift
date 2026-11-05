import SwiftUI
import PhotosUI
import HawkstopKit

/// Original vector artwork, rendered to a portable JPEG when an event is saved.
struct EventCoverTemplate: Identifiable {
    let id: String
    let collection: String
    let title: String
    let color: Color
    static let all: [Self] = [
        .init(id: "checker", collection: "Invites", title: "YOU’RE\nINVITED", color: Color(red: 0.65, green: 0.69, blue: 0.25)),
        .init(id: "social", collection: "Invites", title: "LET’S\nHANG OUT", color: .purple),
        .init(id: "food", collection: "Food", title: "GOOD FOOD.\nGREAT COMPANY.", color: .orange),
        .init(id: "coffee", collection: "Food", title: "COFFEE\n& CONVERSATION", color: .brown),
        .init(id: "games", collection: "Games", title: "GAME\nON!", color: .indigo),
        .init(id: "play", collection: "Games", title: "YOUR MOVE.", color: .teal),
        .init(id: "party", collection: "Party", title: "AFTER\nHOURS", color: .pink),
        .init(id: "music", collection: "Party", title: "TURN\nIT UP", color: .blue),
        .init(id: "fall", collection: "Seasonal", title: "FALL\nTOGETHER", color: .orange),
        .init(id: "winter", collection: "Seasonal", title: "WARM\nWELCOME", color: .cyan),
        .init(id: "wellness", collection: "Wellness", title: "TAKE A\nBREATHER", color: .green),
        .init(id: "create", collection: "Creative", title: "MAKE\nSOMETHING", color: .red)
    ]
    static func find(_ id: String) -> Self { all.first { $0.id == id } ?? all[0] }
}

struct CoverArtwork: View {
    let template: EventCoverTemplate
    var body: some View {
        GeometryReader { geometry in
            let side = geometry.size.width
            ZStack {
                Color(red: 0.98, green: 0.94, blue: 0.80)
                if template.id == "checker" || template.id == "games" || template.id == "fall" {
                    Canvas { context, size in
                        let cell = size.width / 6
                        for row in 0..<7 {
                            for column in 0..<6 where (row + column).isMultiple(of: 2) {
                                let rect = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell + 1, height: cell + 1)
                                context.fill(Path(rect), with: .color(template.color))
                            }
                        }
                    }
                } else {
                    template.color
                    ForEach(0..<5) { index in
                        Circle().stroke(.white.opacity(0.25), lineWidth: side * 0.04)
                            .frame(width: side * (0.5 + Double(index) * 0.23))
                            .offset(x: side * 0.25, y: side * 0.24)
                    }
                }
                VStack(spacing: side * 0.05) {
                    Text("HAWKSTOP  /  CAMPUS LIFE")
                        .font(.system(size: side * 0.029, weight: .bold, design: .monospaced)).tracking(side * 0.006)
                    Spacer()
                    Text(template.title).font(.system(size: side * 0.115, weight: .black, design: .serif))
                        .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.4)
                        .frame(width: side * 0.72, height: side * 0.34)
                        .padding(side * 0.045)
                        .background(Color(red: 0.98, green: 0.94, blue: 0.80).opacity(0.94))
                        .rotationEffect(.degrees(-4))
                    Spacer()
                    Text("MEET. CONNECT. BELONG.").font(.system(size: side * 0.026, weight: .bold, design: .monospaced)).tracking(2)
                }.padding(side * 0.08).foregroundStyle(.black)
            }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }
        .accessibilityLabel(template.collection + ": " + template.title.replacingOccurrences(of: "\n", with: " "))
    }
}

struct DraftCover: View {
    let draft: EventDraft
    var body: some View {
        if let url = CreatedEventsStorage.posterURL(draft.posterFilename) {
            RemoteImage(url: url, maxPixelSize: 1200) { CoverArtwork(template: .find(draft.templateID)) }
        } else { CoverArtwork(template: .find(draft.templateID)) }
    }
}

struct EventCoverPicker: View {
    @Binding var draft: EventDraft
    @Environment(\.dismiss) private var dismiss
    @State private var collection = "Suggested"
    @State private var query = ""
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    @State private var error: String?
    private var collections: [String] { ["Suggested", "Invites", "Food", "Games", "Party", "Seasonal", "Wellness", "Creative"] }
    private var templates: [EventCoverTemplate] {
        EventCoverTemplate.all.filter {
            (collection == "Suggested" || $0.collection == collection) && (query.isEmpty || ($0.title + $0.collection).localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        ScrollView {
                VStack(spacing: 20) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(collections, id: \.self) { name in
                                Button { collection = name } label: {
                                    Text(name).font(.brand(.subheadline, weight: .semibold)).padding(.horizontal, 16).padding(.vertical, 12)
                                        .background(collection == name ? Color.primary.opacity(0.12) : .clear, in: Capsule())
                                }.buttonStyle(.plain).accessibilityAddTraits(collection == name ? .isSelected : [])
                            }
                        }
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 18) {
                        ForEach(templates) { template in
                            Button {
                                draft.templateID = template.id
                                draft.posterFilename = nil
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    CoverArtwork(template: template).aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 20))
                                    Text(template.collection).font(.brand(.subheadline, weight: .semibold))
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                    if templates.isEmpty { Text("No matching covers. Try another search.").foregroundStyle(.secondary) }
                    Text("Original Hawkstop cover designs. Or use your own event artwork.").font(.brand(.caption)).foregroundStyle(.secondary)
                }.padding(20)
            }
            .searchable(text: $query, prompt: "Search covers")
            .navigationTitle("Add Cover Image").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                PhotosPicker(selection: $photo, matching: .images) {
                    Text("Choose From Library").font(.brand(.headline))
                        .frame(maxWidth: .infinity).padding(18).foregroundStyle(.white).background(.black, in: Capsule())
                }.disabled(loading).padding(20).background(.regularMaterial)
            }
            .task(id: photo) {
                guard let photo else { return }
                loading = true
                defer { loading = false }
                do {
                    guard let data = try await photo.loadTransferable(type: Data.self),
                          let image = UIImage(data: data),
                          let thumbnail = await image.byPreparingThumbnail(ofSize: CGSize(width: 1600, height: 1600)),
                          let jpeg = thumbnail.jpegData(compressionQuality: 0.88) else {
                        error = "Couldn’t load that image. Try another photo."; return
                    }
                    draft.posterFilename = try CreatedEventsStorage.savePoster(jpeg)
                    dismiss()
                } catch { self.error = "Couldn’t save the cover. Please try again." }
            }
            .alert("Cover image", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }
}
