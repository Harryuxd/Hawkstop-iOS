import SwiftUI
import UIKit
import MessageUI
import LinkPresentation
import HawkstopKit

private enum ShareDestination: String, Identifiable {
    case messages, poster, more
    var id: Self { self }
}

struct EventShareSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(EventStore.self) private var store
    @State private var destination: ShareDestination?
    @State private var copied = false
    @State private var fetchedPoster: UIImage?
    /// Earned while Messages, the share sheet or WhatsApp covered this screen; shown once it's back in view.
    @State private var pendingToast: String?
    @Environment(\.scenePhase) private var scenePhase
    let event: CampusEvent

    private var url: URL { EventShareLink(event: event).url }
    private var poster: UIImage? { fetchedPoster ?? (event.remotePosterURL == nil && event.calendarBranch != .athletics ? event.source.flatMap { $0.posterAsset.hasPrefix("branch-") ? nil : UIImage(named: $0.posterAsset) } : nil) }
    private var shareText: String {
        "\(event.title)\n\(event.startDate.formatted(date: .abbreviated, time: .shortened))\n\(event.buildingName), \(event.organizer.campus)\n\(url.absoluteString)"
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let poster {
                        let scale = min((geometry.size.width - 52) / poster.size.width,
                                        max(220, geometry.size.height * 0.72) / poster.size.height)
                        Image(uiImage: poster)
                            .resizable().scaledToFit()
                            .frame(width: poster.size.width * scale, height: poster.size.height * scale)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("Poster for \(event.title)")
                    } else {
                        EventPoster(event: event).frame(height: 320)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                    }
                    Text(event.title)
                        .font(.brand(.title2, weight: .bold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: true)
                }.padding(.horizontal, 26).padding(.top, 14).padding(.bottom, 18)
            }
        }
        .background { EventDetailBackdrop(event: event) }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .preferredColorScheme(.dark)
        .environment(\.colorScheme, .dark)
        .sheet(item: $destination, onDismiss: showPendingToast) { target in
            switch target {
            case .messages:
                EventMessageComposer(text: shareText, poster: poster, sent: awardShare)
            case .poster:
                NativeEventShareSheet(items: poster.map { [$0] } ?? [shareText], shared: awardShare)
            case .more:
                NativeEventShareSheet(items: activityItems, shared: awardShare)
            }
        }
        .appToast()
        .onChange(of: scenePhase) { _, phase in if phase == .active { showPendingToast() } }
        .sensoryFeedback(.success, trigger: copied) { _, newValue in newValue }
        .task(id: event.remotePosterURL) {
            guard let url = event.remotePosterURL else { return }
            if let (data, response) = try? await URLSession.shared.data(from: url),
               let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode), data.count < 20_000_000 {
                fetchedPoster = UIImage(data: data)
            }
        }
        .task(id: copied) {
            guard copied else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                copied = false
            } catch { }
        }
    }

    private var header: some View {
        VStack(spacing: 20) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).frame(width: 28, height: 32)
                }.hawkstopGlassButton(shape: .circle).accessibilityLabel("Close share preview")
                Spacer()
            }
            Text("Share Event").font(.brand(.title3, weight: .semibold))
                .frame(maxWidth: .infinity)
        }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 14)
    }

    private var actions: some View {
        HStack(alignment: .top, spacing: 4) {
            shareAction("Messages", symbol: "message.fill", color: Color(hex: 0x25C851)) {
                destination = MFMessageComposeViewController.canSendText() ? .messages : .more
            }
            shareAction("WhatsApp", symbol: "phone.bubble.fill", color: nil, asset: "share-whatsapp") {
                openWhatsApp()
            }
            shareAction("Instagram", symbol: "camera", color: nil, asset: "share-instagram") {
                destination = .poster
            }.disabled(poster == nil)
                .accessibilityHint("Choose Instagram from poster sharing options")
            shareAction(copied ? "Copied" : "Copy URL", symbol: copied ? "checkmark" : "link", color: nil) {
                UIPasteboard.general.url = url
                copied = true
                awardShare()
            }
            shareAction("More…", symbol: "square.and.arrow.up", color: nil) {
                destination = .more
            }
        }.padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 16)
    }

    private func shareAction(_ title: String, symbol: String, color: Color?, asset: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 9) {
                Group {
                    if let asset {
                        Image(asset).renderingMode(.original).resizable().scaledToFit()
                    } else {
                        FASymbol(symbol)
                            .font(.brand(size: 26, weight: .medium))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 48, height: 48)
                .background(color ?? .clear, in: RoundedRectangle(cornerRadius: 13))
                .clipShape(RoundedRectangle(cornerRadius: 13))
                Text(title).font(.brand(.caption)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity, minHeight: 76, alignment: .top)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var activityItems: [Any] {
        var items: [Any] = [EventLinkShareItem(title: event.title, url: url, poster: poster)]
        if let poster { items.append(poster) }
        return items
    }

    /// Paid once the share went out, or for Copy URL and WhatsApp, once the link left the app; neither reports back.
    /// User-created and past events don't pay, so points can't be farmed from drafts or old listings.
    private func awardShare() {
        guard event.authoredDetails == nil, event.isUpcoming() else { return }
        if case .claimed(let amount) = StreakStore.shared.awardEventShare(eventID: event.id, title: event.title) {
            pendingToast = "+\(amount) Hawk Points for sharing"
            showPendingToast()
        }
    }

    /// A toast lasts 2 seconds, so it waits until nothing covers this screen and the app is in front.
    private func showPendingToast() {
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard let message = pendingToast, destination == nil, UIApplication.shared.applicationState == .active else { return }
            pendingToast = nil
            store.showToast(message, symbol: "checkmark.circle.fill")
        }
    }

    private func openWhatsApp() {
        var components = URLComponents(string: "whatsapp://send")
        components?.queryItems = [URLQueryItem(name: "text", value: shareText)]
        guard let destinationURL = components?.url else { destination = .more; return }
        UIApplication.shared.open(destinationURL) { success in
            if success { awardShare() } else { destination = .more }
        }
    }
}

private struct NativeEventShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let shared: () -> Void
    /// Activities that keep the event to yourself rather than sending it to anyone.
    private static let privateActivities: Set<UIActivity.ActivityType> = [.saveToCameraRoll, .addToReadingList, .print, .assignToContact]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { activity, completed, _, _ in
            guard completed, !(activity.map(Self.privateActivities.contains) ?? false) else { return }
            Task { @MainActor in shared() }
        }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}

private final class EventLinkShareItem: NSObject, UIActivityItemSource {
    let title: String
    let url: URL
    let poster: UIImage?
    init(title: String, url: URL, poster: UIImage?) {
        self.title = title
        self.url = url
        self.poster = poster
    }
    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { url }
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { url }
    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String { title }
    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        metadata.originalURL = url
        metadata.url = url
        if let poster { metadata.imageProvider = NSItemProvider(object: poster) }
        return metadata
    }
}

private struct EventMessageComposer: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let text: String
    let poster: UIImage?
    let sent: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let controller = MFMessageComposeViewController()
        controller.messageComposeDelegate = context.coordinator
        controller.body = text
        if MFMessageComposeViewController.canSendAttachments(), let data = poster?.pngData() {
            controller.addAttachmentData(data, typeIdentifier: "public.png", filename: "event-poster.png")
        }
        return controller
    }
    func updateUIViewController(_ controller: MFMessageComposeViewController, context: Context) { }

    @MainActor final class Coordinator: NSObject, @preconcurrency MFMessageComposeViewControllerDelegate {
        let parent: EventMessageComposer
        init(parent: EventMessageComposer) { self.parent = parent }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            if result == .sent { parent.sent() }
            parent.dismiss()
        }
    }
}
