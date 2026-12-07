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
        if let effect = MetalShaderEffect.from(coverID: draft.templateID) {
            MetalLiveShaderView(effect: effect)
        } else if let url = CreatedEventsStorage.posterURL(draft.posterFilename), url.isAnimatedPoster {
            AnimatedPosterImage(url: url)
        } else if let url = CreatedEventsStorage.posterURL(draft.posterFilename) {
            RemoteImage(url: url, maxPixelSize: 1200) { fallback }
        } else if UIImage(named: draft.templateID) != nil {
            Image(draft.templateID).resizable().scaledToFill()
        } else {
            fallback
        }
    }
    private var fallback: some View {
        CoverArtwork(template: .find(draft.templateID))
    }
}

struct EventCoverPicker: View {
    @Binding var draft: EventDraft
    @Environment(\.dismiss) private var dismiss
    @State private var collection = "All"
    @State private var query = ""
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    @State private var error: String?
    @State private var source = CoverSource.covers
    @State private var pexels = PexelsCoverStore()
    private enum CoverSource: String, CaseIterable { case covers = "Hawkstop Covers", photos = "Photos" }
    /// Replaces a previous shader cover's ID so the photo, not the shader, is what the event shows.
    private static let photoTemplateID = "photo"
    private var collections: [String] {
        ["All", "Shaders", "Laurier Spirit", "Organizers", "Music & Party", "Abstract", "Food & Drink", "Tech & Gaming"]
    }
    private var covers: [HawkstopCoverItem] {
        HawkstopCoversCatalog.all.filter {
            (collection == "All" || $0.collection == collection) &&
            (query.isEmpty || ($0.title + " " + $0.collection).localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Picker("Cover source", selection: $source) {
                    ForEach(CoverSource.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                if source == .photos { photoResults } else { templateResults }
            }.padding(20)
        }
        .searchable(text: $query, prompt: source == .photos ? "Search Pexels photos" : "Search covers")
        .navigationTitle("Add Cover Image").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.disabled(loading) } }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if source == .photos {
                    Link("Photos provided by Pexels", destination: URL(string: "https://www.pexels.com")!)
                        .font(.brand(.caption, weight: .semibold))
                }
                PhotosPicker(selection: $photo, matching: .images) {
                    Text("Choose From Library").font(.brand(.headline))
                        .frame(maxWidth: .infinity).padding(18).foregroundStyle(.white).background(.black, in: Capsule())
                }.disabled(loading)
            }.padding(20).background(.regularMaterial)
        }
        .task(id: source.rawValue + "|" + query) {
            if source == .photos { await pexels.search(query) }
        }
        .task(id: photo) {
            guard let photo else { return }
            loading = true
            defer { loading = false }
            do {
                guard let data = try await photo.loadTransferable(type: Data.self) else {
                    error = "Couldn’t load that image. Try another photo."; return
                }
                if AnimatedPosterEncoder.isGIF(data),
                   let gif = await Task.detached(priority: .userInitiated, operation: { AnimatedPosterEncoder.posterGIF(from: data) }).value {
                    draft.posterFilename = try CreatedEventsStorage.savePoster(gif, fileExtension: "gif")
                    draft.templateID = Self.photoTemplateID
                    draft.pexelsPhoto = nil
                    dismiss()
                    return
                }
                guard let image = UIImage(data: data),
                      let thumbnail = await image.byPreparingThumbnail(ofSize: CGSize(width: 1600, height: 1600)),
                      let jpeg = thumbnail.jpegData(compressionQuality: 0.88) else {
                    error = "Couldn’t load that image. Try another photo."; return
                }
                draft.posterFilename = try CreatedEventsStorage.savePoster(jpeg)
                draft.templateID = Self.photoTemplateID
                draft.pexelsPhoto = nil
                dismiss()
            } catch { self.error = "Couldn’t save the cover. Please try again." }
        }
        .alert("Cover image", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        .overlay { if loading { ProgressView("Preparing cover…").padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20)) } }
        .interactiveDismissDisabled(loading)
    }

    private var photoResults: some View {
        VStack(spacing: 20) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 18) {
                ForEach(pexels.photos) { photo in
                    VStack(alignment: .leading, spacing: 8) {
                        Button { Task { await select(photo) } } label: {
                            RemoteImage(url: photo.thumbnailURL) { Color.white.opacity(0.1) }
                                .frame(height: 160).frame(maxWidth: .infinity).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 18))
                        }.buttonStyle(.plain).disabled(loading).accessibilityLabel("Use photo: " + photo.alt)
                        Link(destination: photo.photoURL) {
                            Text("Photo by " + photo.photographer).font(.brand(.caption)).lineLimit(2)
                        }.accessibilityLabel("Photo by " + photo.photographer + " on Pexels")
                    }
                }
            }
            if pexels.isLoading { ProgressView("Loading photos…").padding() }
            if let error = pexels.error {
                VStack(spacing: 10) {
                    Text(error).font(.brand(.subheadline)).multilineTextAlignment(.center)
                    Button("Try Again") { Task { if pexels.photos.isEmpty { await pexels.search(query) } else { await pexels.loadMore() } } }
                }.padding()
            } else if !pexels.isLoading && pexels.photos.isEmpty {
                Text("No photos found. Try another search.").foregroundStyle(.secondary).padding()
            }
            if pexels.hasMore && !pexels.isLoading {
                Button("Load More Photos") { Task { await pexels.loadMore() } }.padding(12)
            }
        }
    }

    private var templateResults: some View {
        VStack(spacing: 20) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(collections, id: \.self) { name in
                        Button { collection = name } label: {
                            Text(name)
                                .font(.brand(.subheadline, weight: collection == name ? .bold : .semibold))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(collection == name ? HawkstopColors.laurierPurple : HawkstopColors.cardBackground, in: Capsule())
                                .foregroundStyle(collection == name ? .white : HawkstopColors.textPrimary)
                                .overlay(Capsule().stroke(collection == name ? .clear : HawkstopColors.cardStroke))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(collection == name ? .isSelected : [])
                    }
                }
            }
            .edgeToEdgeRow()
            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ], spacing: 10) {
                ForEach(covers) { cover in
                    Button {
                        select(cover: cover)
                    } label: {
                        if cover.collection == "Shaders", let effect = MetalShaderEffect.from(coverID: cover.id) {
                            MetalLiveShaderView(effect: effect)
                                .aspectRatio(2/3, contentMode: .fill)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(HawkstopColors.cardStroke))
                                .shadow(color: Color.black.opacity(0.08), radius: 4, y: 2)
                        } else {
                            Image(cover.assetName)
                                .resizable()
                                .scaledToFill()
                                .aspectRatio(2/3, contentMode: .fill)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(HawkstopColors.cardStroke))
                                .shadow(color: Color.black.opacity(0.08), radius: 4, y: 2)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(loading)
                }
            }
            if covers.isEmpty {
                Text("No matching covers. Try another search.")
                    .font(.brand(.subheadline))
                    .foregroundStyle(HawkstopColors.textSecondary)
                    .padding()
            }
        }
    }

    private func select(cover: HawkstopCoverItem) {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        if let image = UIImage(named: cover.assetName),
           let jpeg = image.jpegData(compressionQuality: 0.92) {
            do {
                let filename = try CreatedEventsStorage.savePoster(jpeg)
                draft.posterFilename = filename
                draft.templateID = cover.id
                draft.pexelsPhoto = nil
                dismiss()
            } catch {
                self.error = "Couldn’t save the cover. Please try again."
            }
        } else {
            // Fallback template ID
            draft.templateID = cover.id
            draft.posterFilename = nil
            draft.pexelsPhoto = nil
            dismiss()
        }
    }

    private func select(_ photo: PexelsPhoto) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        guard let image = await RemoteImageLoader.shared.image(for: photo.imageURL, maxPixelSize: 1600),
              let jpeg = image.jpegData(compressionQuality: 0.9) else {
            error = "Couldn’t download that photo. Please try again."; return
        }
        do {
            let filename = try CreatedEventsStorage.savePoster(jpeg)
            draft.posterFilename = filename
            draft.templateID = Self.photoTemplateID
            draft.pexelsPhoto = photo
            dismiss()
        } catch { self.error = "Couldn’t save the cover. Please try again." }
    }
}
