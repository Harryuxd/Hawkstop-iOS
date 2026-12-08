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

/// Seasonal hero on the Suggested page; rotates by month so the picker always has a timely theme.
struct CoverSeason {
    let title: String
    let icon: String
    let term: String
    let tint: Color
    /// Pixabay IDs for the hero's fan (left, right, front). Missing ones fall back to the top results.
    var heroPicks: [Int] = []

    static func current(_ date: Date = .now) -> CoverSeason {
        switch Calendar.current.component(.month, from: date) {
        case 12: CoverSeason(title: "Holidays", icon: "tree.fill", term: "christmas", tint: Color(hex: 0x1F8A4C), heroPicks: [474872, 7431330, 10001067])
        case 1: CoverSeason(title: "New Year", icon: "moon.stars.fill", term: "new year", tint: Color(hex: 0x2B2D6E))
        case 2: CoverSeason(title: "Valentine’s", icon: "heart.fill", term: "valentine", tint: Color(hex: 0xC2185B))
        case 3: CoverSeason(title: "St. Patrick’s", icon: "leaf.fill", term: "st patrick", tint: Color(hex: 0x2E7D32))
        case 4: CoverSeason(title: "Spring", icon: "leaf.fill", term: "spring flowers", tint: Color(hex: 0x6A9A3A))
        case 5, 6, 7, 8: CoverSeason(title: "Summer", icon: "sun.max.fill", term: "summer", tint: Color(hex: 0xE8892B))
        case 9: CoverSeason(title: "Back to School", icon: "graduationcap", term: "back to school", tint: HawkstopColors.laurierPurple)
        case 10: CoverSeason(title: "Halloween", icon: "moon.stars.fill", term: "halloween", tint: Color(hex: 0xD35400))
        default: CoverSeason(title: "Autumn", icon: "leaf.fill", term: "autumn", tint: Color(hex: 0xA0522D))
        }
    }
}

private struct CoverCategory: Identifiable, Hashable {
    enum Stock: Hashable { case none, illustrations(String), photos, laurier }
    let id: String
    let title: String
    let icon: String
    var collection: String? = nil
    var stock: Stock = .none
    /// An asset-catalog logo drawn in place of the icon glyph.
    var logo: String? = nil

    var illustrationTerm: String? {
        if case .illustrations(let term) = stock { return term }
        return nil
    }

    static func all(season: CoverSeason) -> [CoverCategory] {
        [
            CoverCategory(id: "suggested", title: "Suggested", icon: "sparkles"),
            CoverCategory(id: "season", title: season.title, icon: season.icon, stock: .illustrations(season.term)),
            CoverCategory(id: "laurier", title: "Laurier", icon: "bird.fill", stock: .laurier, logo: "laurier-hawk-logo"),
            CoverCategory(id: "party", title: "Party", icon: "party.popper", stock: .illustrations("party")),
            CoverCategory(id: "sports", title: "Sports", icon: "sportscourt", stock: .illustrations("sports")),
            CoverCategory(id: "food", title: "Food", icon: "fork.knife", stock: .illustrations("food")),
            CoverCategory(id: "study", title: "Study", icon: "graduationcap", stock: .illustrations("study books")),
            CoverCategory(id: "music", title: "Music", icon: "music.note", stock: .illustrations("music")),
            CoverCategory(id: "games", title: "Games", icon: "gamecontroller.fill", stock: .illustrations("video games")),
            CoverCategory(id: "nature", title: "Nature", icon: "leaf.fill", stock: .illustrations("nature")),
            CoverCategory(id: "abstract", title: "Abstract", icon: "paintpalette.fill", stock: .illustrations("abstract")),
            CoverCategory(id: "shaders", title: "Shaders", icon: "wand.and.stars", collection: "Shaders"),
            CoverCategory(id: "art", title: "Art", icon: "paintbrush.fill", stock: .illustrations("")),
            CoverCategory(id: "photos", title: "Photos", icon: "camera", stock: .photos),
        ]
    }
}

private struct CategoryIcon: View {
    let category: CoverCategory
    let size: CGFloat
    var body: some View {
        if let logo = category.logo {
            Image(logo).resizable().scaledToFit().frame(height: size * 1.45).accessibilityHidden(true)
        } else {
            FASymbol(category.icon).font(.system(size: size))
        }
    }
}

/// Where a remote cover comes from: decides its cover ID prefix, credit and backdrop.
private enum StockSource: Hashable {
    case pexels, pixabay, laurier
    var prefix: String {
        switch self { case .pexels: "pexels-"; case .pixabay: "pixabay-"; case .laurier: "laurier-" }
    }
    var noun: String { self == .pixabay ? "illustration" : "photo" }
}

private enum CoverPreview: Hashable {
    case asset(String)
    case remote(URL)
}

struct EventCoverPicker: View {
    @Binding var draft: EventDraft
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var tab = "suggested"
    @State private var query = ""
    @State private var searching = false
    @FocusState private var searchFocused: Bool
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    @State private var error: String?
    @State private var photos = PexelsCoverStore()
    @State private var searchPhotos = PexelsCoverStore()
    @State private var searchIllustrations = PexelsCoverStore(provider: "pixabay", noun: "illustrations")
    @State private var laurier = PexelsCoverStore(provider: "laurier", noun: "Laurier photos")
    @State private var searchLaurier = PexelsCoverStore(provider: "laurier", noun: "Laurier photos")
    @State private var laurierAlbum = ""
    /// One illustration store per category term, so every Suggested card can preview its own results.
    @State private var themed: [String: PexelsCoverStore]
    /// Replaces a previous shader cover's ID so the photo, not the shader, is what the event shows.
    private static let photoTemplateID = "photo"
    private let season = CoverSeason.current()
    private let categories: [CoverCategory]

    init(draft: Binding<EventDraft>) {
        _draft = draft
        let categories = CoverCategory.all(season: CoverSeason.current())
        self.categories = categories
        _themed = State(initialValue: Dictionary(uniqueKeysWithValues: categories.compactMap(\.illustrationTerm).map {
            ($0, PexelsCoverStore(provider: "pixabay", noun: "illustrations"))
        }))
    }

    /// The device appearance. Read from the screen: the create flow forces dark on its sheet and window scene.
    static var systemColorScheme: ColorScheme {
        UIScreen.main.traitCollection.userInterfaceStyle == .light ? .light : .dark
    }

    /// Starts the seasonal hero's request and images while the create screen is open, so the picker opens filled.
    static func prefetch() async {
        let season = CoverSeason.current()
        await PexelsCoverStore.prefetch(provider: "pixabay", query: season.term, preferred: season.heroPicks, count: 3)
    }

    /// A random Laurier campus photo saved as the poster, so new events don't start on the generic invite.
    /// Draws from the event's campus when exactly one is chosen.
    static func randomLaurierCover(campuses: [String]) async -> (filename: String, templateID: String)? {
        let albums = ["Waterloo": "waterloo", "Brantford": "brantford", "Milton": "milton"]
        let album = campuses.count == 1 ? albums[campuses[0]] : nil
        let query = album ?? albums.values.randomElement()!
        guard let photo = await PexelsCoverStore.allResults(provider: "laurier", query: query).randomElement(),
              let image = await RemoteImageLoader.shared.image(for: photo.imageURL, maxPixelSize: 1600),
              let jpeg = image.jpegData(compressionQuality: 0.9),
              let filename = try? CreatedEventsStorage.savePoster(jpeg) else { return nil }
        return (filename, StockSource.laurier.prefix + String(photo.id))
    }

    private var current: CoverCategory { categories.first { $0.id == tab } ?? categories[0] }
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var surface: Color { colorScheme == .dark ? HawkstopColors.sheet : .white }

    private func store(for category: CoverCategory) -> (store: PexelsCoverStore, source: StockSource)? {
        switch category.stock {
        case .none: nil
        case .photos: (photos, .pexels)
        case .laurier: (laurier, .laurier)
        case .illustrations(let term): themed[term].map { ($0, .pixabay) }
        }
    }

    private static let laurierAlbums = [("", "All"), ("waterloo", "Waterloo"), ("brantford", "Brantford"), ("milton", "Milton"), ("student-life", "Student Life"), ("learning", "Learning")]

    private func covers(in collection: String?) -> [HawkstopCoverItem] {
        guard let collection else { return [] }
        return HawkstopCoversCatalog.all.filter { $0.collection == collection }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 18) {
                    Color.clear.frame(height: 0).id("top")
                    if searching && !trimmedQuery.isEmpty {
                        searchResults
                    } else if tab == "suggested" {
                        suggested
                    } else {
                        categoryPage(current)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
            }
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .onChange(of: tab) { proxy.scrollTo("top", anchor: .top) }
        }
        .scrollDismissesKeyboard(.immediately)
        .background(surface.ignoresSafeArea())
        .foregroundStyle(HawkstopColors.textPrimary)
        .safeAreaInset(edge: .bottom, spacing: 0) { libraryButton }
        .toolbar(.hidden, for: .navigationBar)
        .background(BackSwipeEnabler())
        .task {
            await withTaskGroup(of: Void.self) { group in
                let photos = photos
                group.addTask { await photos.search("", debounce: false) }
                for (term, store) in themed {
                    group.addTask { await store.search(term, debounce: false) }
                }
            }
        }
        .task(id: laurierAlbum) { await laurier.search(laurierAlbum, debounce: false) }
        .task(id: searching ? trimmedQuery : "") {
            guard searching, !trimmedQuery.isEmpty else { return }
            async let l: Void = searchLaurier.search(trimmedQuery)
            async let p: Void = searchPhotos.search(trimmedQuery)
            async let i: Void = searchIllustrations.search(trimmedQuery)
            _ = await (l, p, i)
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

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
    private static let cardColumns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 2)

    // MARK: Header

    private var header: some View {
        VStack(spacing: 6) {
            ZStack {
                Text("Add Cover Image").font(.brand(.headline, weight: .semibold))
                HStack {
                    circleButton("xmark", label: "Close") { dismiss() }.disabled(loading)
                    Spacer()
                    if !searching {
                        circleButton("magnifyingglass", label: "Search covers") {
                            withAnimation(.snappy) { searching = true }
                            searchFocused = true
                        }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 10)
            if searching { searchField } else { tabs }
        }
        .background(alignment: .top) {
            // Content fades out under the header instead of meeting a hard edge.
            VStack(spacing: 0) {
                surface
                LinearGradient(colors: [surface, surface.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 24)
            }
            .padding(.bottom, -24)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
    }

    /// Matches the event sheet's back button: a 17pt semibold system glyph on a glass circle.
    private func circleButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(HawkstopColors.textPrimary)
                .frame(width: 28, height: 32)
        }
        .hawkstopGlassButton(shape: .circle)
        .accessibilityLabel(label)
    }

    private var searchField: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundStyle(HawkstopColors.textSecondary)
                TextField("Search illustrations and photos", text: $query)
                    .font(.brand(.body)).focused($searchFocused).submitLabel(.search)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 14).frame(height: 44)
            .background(HawkstopColors.textPrimary.opacity(0.08), in: Capsule())
            Button("Cancel") {
                withAnimation(.snappy) { searching = false }
                searchFocused = false
                query = ""
            }
            .font(.openSans(.body, weight: .semibold)).foregroundStyle(HawkstopColors.textPrimary)
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
    }

    private var tabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(categories) { category in
                        let selected = tab == category.id
                        Button { withAnimation(.snappy(duration: 0.25)) { tab = category.id } } label: {
                            VStack(spacing: 6) {
                                CategoryIcon(category: category, size: 18).frame(height: 20)
                                Text(category.title).font(.openSans(.caption, weight: .semibold)).lineLimit(1)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 9)
                            .frame(minWidth: 70)
                            .foregroundStyle(selected ? HawkstopColors.sheetInkInverse : HawkstopColors.textSecondary)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(HawkstopColors.sheetInk)
                                        .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
                                }
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(CoverPressStyle())
                        .id(category.id)
                        .accessibilityLabel(category.title)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 6)
            }
            .onChange(of: tab) { withAnimation { proxy.scrollTo(tab, anchor: .center) } }
        }
        .sensoryFeedback(.selection, trigger: tab)
    }

    // MARK: Suggested

    private var suggested: some View {
        VStack(spacing: 12) {
            Button { tab = "season" } label: { hero }
                .buttonStyle(CoverPressStyle())
                .accessibilityLabel("\(season.title) illustrations")
            LazyVGrid(columns: Self.cardColumns, spacing: 12) {
                ForEach(categories.filter { $0.id != "suggested" && $0.id != "season" }) { category in
                    Button { tab = category.id } label: { categoryCard(category) }
                        .buttonStyle(CoverPressStyle())
                        .accessibilityLabel(category.title)
                }
            }
            credits(illustrations: true, photos: true, laurier: true)
        }
    }

    private var seasonal: PexelsCoverStore? { themed[season.term] }

    private var hero: some View {
        ZStack(alignment: .topLeading) {
            season.tint
            LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(season.title).font(.brand(.title2, weight: .bold))
                Text("Seasonal illustrations").font(.brand(.subheadline)).opacity(0.8)
            }
            .foregroundStyle(.white).padding(20)
            CoverFan(items: heroPreviews, isLoading: seasonal?.isLoading ?? false, cardWidth: 96)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 62).offset(y: 14)
        }
        .frame(height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var heroPreviews: [CoverPreview] {
        let results = seasonal?.photos ?? []
        let picked = season.heroPicks.compactMap { id in results.first { $0.id == id } }
        let rest = results.filter { !season.heroPicks.contains($0.id) }
        let chosen = picked.count == season.heroPicks.count ? picked : Array(rest.prefix(3 - picked.count)) + picked
        return chosen.prefix(3).map { .remote($0.thumbnailURL) }
    }

    private func previews(for category: CoverCategory) -> (items: [CoverPreview], isLoading: Bool) {
        let local = covers(in: category.collection).prefix(3).map { CoverPreview.asset($0.assetName) }
        if !local.isEmpty { return (Array(local), false) }
        guard let source = store(for: category) else { return ([], false) }
        return (source.store.photos.prefix(3).map { .remote($0.thumbnailURL) }, source.store.isLoading)
    }

    private func categoryCard(_ category: CoverCategory) -> some View {
        let preview = previews(for: category)
        return ZStack(alignment: .bottom) {
            colorScheme == .dark ? Color.white.opacity(0.13) : Color.black.opacity(0.04)
            CoverFan(items: preview.items, isLoading: preview.isLoading, cardWidth: 64)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 18)
            HStack(spacing: 6) {
                CategoryIcon(category: category, size: 13)
                Text(category.title).font(.openSans(.subheadline, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(HawkstopColors.textPrimary)
            .frame(maxWidth: .infinity).frame(height: 50)
            .background(colorScheme == .dark ? AnyShapeStyle(Color.black.opacity(0.35)) : AnyShapeStyle(.ultraThinMaterial))
            .background(.ultraThinMaterial)
        }
        .frame(height: 176)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(HawkstopColors.cardStroke, lineWidth: 1))
    }

    // MARK: Category and search pages

    private func categoryPage(_ category: CoverCategory) -> some View {
        let source = store(for: category)
        return VStack(spacing: 16) {
            if category.stock == .laurier { albumRow }
            LazyVGrid(columns: Self.columns, spacing: 10) {
                coverTiles(covers(in: category.collection))
                if let source { stockTiles(source.store, source: source.source) }
            }
            if let source {
                status(source.store, source: source.source, query: category.stock == .laurier ? laurierAlbum : category.illustrationTerm ?? "")
                credits(illustrations: source.source == .pixabay, photos: source.source == .pexels, laurier: source.source == .laurier)
            }
        }
    }

    private var albumRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Self.laurierAlbums, id: \.0) { album in
                    let selected = laurierAlbum == album.0
                    Button(album.1) { laurierAlbum = album.0 }
                        .font(.openSans(.subheadline, weight: .semibold))
                        .buttonStyle(CoverFilterStyle(isSelected: selected))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.vertical, 1)
        }
        .edgeToEdgeRow()
        .sensoryFeedback(.selection, trigger: laurierAlbum)
    }

    private var searchResults: some View {
        let local = HawkstopCoversCatalog.all.filter { ($0.title + " " + $0.collection).localizedCaseInsensitiveContains(trimmedQuery) }
        return VStack(spacing: 16) {
            LazyVGrid(columns: Self.columns, spacing: 10) {
                coverTiles(local)
                stockTiles(searchLaurier, source: .laurier)
                stockTiles(searchIllustrations, source: .pixabay)
                stockTiles(searchPhotos, source: .pexels)
            }
            status(searchLaurier, source: .laurier, query: trimmedQuery)
            status(searchIllustrations, source: .pixabay, query: trimmedQuery)
            status(searchPhotos, source: .pexels, query: trimmedQuery)
            if local.isEmpty && [searchLaurier, searchIllustrations, searchPhotos].allSatisfy({ !$0.isLoading && $0.photos.isEmpty && $0.error == nil }) {
                Text("Nothing matches \u{201C}\(trimmedQuery)\u{201D}.")
                    .font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary).padding()
            }
            credits(illustrations: true, photos: true, laurier: true)
        }
    }

    @ViewBuilder private func coverTiles(_ items: [HawkstopCoverItem]) -> some View {
        ForEach(items) { cover in
            Button { select(cover: cover) } label: {
                CoverTile(isSelected: draft.templateID == cover.id) {
                    if cover.collection == "Shaders", let effect = MetalShaderEffect.from(coverID: cover.id) {
                        MetalLiveShaderView(effect: effect)
                    } else {
                        Image(cover.assetName).resizable().scaledToFill()
                    }
                }
            }
            .buttonStyle(.plain).disabled(loading)
            .accessibilityLabel(cover.title)
        }
    }

    @ViewBuilder private func stockTiles(_ store: PexelsCoverStore, source: StockSource) -> some View {
        ForEach(store.photos) { photo in
            Button { Task { await select(photo, source: source) } } label: {
                CoverTile(isSelected: draft.templateID == source.prefix + String(photo.id)) {
                    RemoteImage(url: photo.thumbnailURL) { SkeletonBlock(cornerRadius: 0) }
                        .background(source == .pixabay ? Color.white : Color.clear)
                }
            }
            .buttonStyle(.plain).disabled(loading)
            .accessibilityLabel("Use \(source.noun): \(photo.alt)")
        }
        if store.isLoading {
            ForEach(0..<(store.photos.isEmpty ? 9 : 3), id: \.self) { _ in
                SkeletonBlock(cornerRadius: 12).aspectRatio(1, contentMode: .fit)
            }
        }
    }

    @ViewBuilder private func status(_ store: PexelsCoverStore, source: StockSource, query: String) -> some View {
        if let error = store.error {
            VStack(spacing: 10) {
                Text(error).font(.brand(.subheadline)).multilineTextAlignment(.center)
                Button("Try Again") { Task { if store.photos.isEmpty { await store.search(query) } else { await store.loadMore() } } }
                    .font(.openSans(.subheadline, weight: .semibold)).buttonStyle(CoverFilterStyle(isSelected: false))
            }.padding()
        } else if store.hasMore && !store.isLoading {
            Button("Load more \(source.noun)s") { Task { await store.loadMore() } }
                .font(.openSans(.subheadline, weight: .semibold)).buttonStyle(CoverFilterStyle(isSelected: false))
        }
    }

    private func credits(illustrations: Bool, photos: Bool, laurier: Bool = false) -> some View {
        VStack(spacing: 4) {
            if laurier { Text("Laurier photos courtesy of Wilfrid Laurier University") }
            HStack(spacing: 4) {
                if illustrations { Link("Illustrations from Pixabay", destination: URL(string: "https://pixabay.com")!) }
                if illustrations && photos { Text("·") }
                if photos { Link("Photos from Pexels", destination: URL(string: "https://www.pexels.com")!) }
            }
        }
        .multilineTextAlignment(.center)
        .font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
    }

    private var libraryButton: some View {
        PhotosPicker(selection: $photo, matching: .images) {
            HStack(spacing: 8) {
                FASymbol("photo.on.rectangle").font(.system(size: 16))
                Text("Choose From Library").font(.openSans(.body, weight: .semibold))
            }
            .foregroundStyle(HawkstopColors.sheetInkInverse)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(HawkstopColors.sheetInk, in: Capsule())
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        }
        .buttonStyle(CoverPressStyle()).disabled(loading)
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 6)
        .accessibilityLabel("Choose from your photo library")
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

    /// JPEG has no alpha, so transparent illustrations would otherwise save on black.
    private static func flattenedOnWhite(_ image: UIImage) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: image.size))
            image.draw(at: .zero)
        }
    }

    private func select(_ photo: PexelsPhoto, source: StockSource) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        guard let image = await RemoteImageLoader.shared.image(for: photo.imageURL, maxPixelSize: 1600),
              let jpeg = Self.flattenedOnWhite(image).jpegData(compressionQuality: 0.9) else {
            error = "Couldn’t download that photo. Please try again."; return
        }
        do {
            let filename = try CreatedEventsStorage.savePoster(jpeg)
            draft.posterFilename = filename
            draft.templateID = source.prefix + String(photo.id)
            draft.pexelsPhoto = source == .pexels ? photo : nil
            dismiss()
        } catch { self.error = "Couldn’t save the cover. Please try again." }
    }
}

/// A square cover thumbnail. The artwork fills a fixed frame, so wide photos can't widen their grid column.
private struct CoverTile<Content: View>: View {
    let isSelected: Bool
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { content }
            .clipShape(shape)
            .overlay(shape.stroke(isSelected ? HawkstopColors.laurierGold : HawkstopColors.cardStroke, lineWidth: isSelected ? 3 : 1))
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.black, HawkstopColors.laurierGold)
                        .padding(6)
                }
            }
            .contentShape(shape)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Three overlapping thumbnails, fanned like a hand of cards; skeletons hold the shape while remote previews load.
private struct CoverFan: View {
    let items: [CoverPreview]
    let isLoading: Bool
    let cardWidth: CGFloat

    private static let layout: [(angle: Double, x: CGFloat, y: CGFloat)] = [(-12, -0.55, 0.08), (12, 0.55, 0.08), (0, 0, 0)]

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let slot = Self.layout[index]
                card(index)
                    .rotationEffect(.degrees(slot.angle))
                    .offset(x: slot.x * cardWidth, y: slot.y * cardWidth)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func card(_ index: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: cardWidth * 0.12, style: .continuous)
        Group {
            if index < items.count {
                switch items[index] {
                case .asset(let name): Image(name).resizable().scaledToFill()
                case .remote(let url): RemoteImage(url: url) { SkeletonBlock(cornerRadius: 0) }.background(.white)
                }
            } else if isLoading {
                SkeletonBlock(cornerRadius: 0)
            } else {
                HawkstopColors.textPrimary.opacity(0.08)
            }
        }
        .frame(width: cardWidth, height: cardWidth)
        .clipShape(shape)
        .overlay(shape.stroke(.white.opacity(0.9), lineWidth: 2))
        .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
    }
}

/// Filter capsules: white when active, otherwise the event sheet's follow-button wash.
private struct CoverFilterStyle: ButtonStyle {
    let isSelected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 16).padding(.vertical, 9)
            .foregroundStyle(isSelected ? Color.black : HawkstopColors.textPrimary)
            .background(isSelected ? AnyShapeStyle(Color.white) : AnyShapeStyle(HawkstopColors.textPrimary.opacity(0.1)), in: Capsule())
            .shadow(color: .black.opacity(isSelected ? 0.12 : 0), radius: 4, y: 1)
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.65 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.2), value: isSelected)
    }
}

private struct CoverPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}
