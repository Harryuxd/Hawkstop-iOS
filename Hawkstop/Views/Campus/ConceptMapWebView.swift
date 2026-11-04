import SwiftUI
import WebKit
import HawkstopKit

/// The official Laurier Concept3D map, with search, tours, and building popups.
struct ConceptMapWebView: View {
    let campus: String
    @State private var phase: Phase = .loading
    @State private var reloadToken = 0

    enum Phase: Equatable { case loading, loaded, failed }

    private var url: URL {
        if campus == "Waterloo" {
            return URL(string: "https://map.concept3d.com/?id=638#!ct/6788,21459,6781,6785,13903,14500,6898,6784,14502,6789,6779,6787,6786,11451,11460,11458,11452,11459,11457,11453,11455,11454,11462,11456,11461?s/")!
        }
        return URL(string: "https://map.concept3d.com/?id=573#!ct/14385,14386,5798,5800,5623,5784,5782,5797,14389,5799?s/")!
    }

    var body: some View {
        ZStack {
            ConceptMapWebRepresentable(url: url, phase: $phase)
                .id("\(campus)-\(reloadToken)")
                .opacity(phase == .failed ? 0 : 1)
            switch phase {
            case .loading:
                ProgressView("Loading Concept3D map")
                    .font(.brand(.caption))
                    .padding(16)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            case .failed:
                VStack(spacing: 12) {
                    Text("Couldn’t load the campus map")
                        .font(.brand(.headline))
                    Text("Check your connection, then try again.")
                        .font(.brand(.caption))
                        .foregroundStyle(.secondary)
                    Button {
                        phase = .loading
                        reloadToken += 1
                    } label: {
                        Label("Try again", symbol: "arrow.clockwise").font(.brand(.subheadline, weight: .semibold))
                    }
                    .hawkstopGlassButton(tint: HawkstopColors.skyBlue)
                }
                .padding(24)
            case .loaded:
                EmptyView()
            }
        }
        .onChange(of: campus) { _, _ in phase = .loading }
    }
}

private struct ConceptMapWebRepresentable: UIViewRepresentable {
    let url: URL
    @Binding var phase: ConceptMapWebView.Phase

    func makeCoordinator() -> Coordinator { Coordinator(phase: $phase) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        @Binding var phase: ConceptMapWebView.Phase
        init(phase: Binding<ConceptMapWebView.Phase>) { _phase = phase }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { phase = .loaded }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail(error) }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail(error) }

        private func fail(_ error: Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            phase = .failed
        }

        /// Concept3D pages stay in the map; directions and other sites open outside the app.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url, action.targetFrame?.isMainFrame ?? true else {
                decisionHandler(.allow)
                return
            }
            let host = url.host?.lowercased() ?? ""
            if url.scheme == "about" || url.scheme == "blob" || url.scheme == "data" || host == "concept3d.com" || host.hasSuffix(".concept3d.com") {
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
            UIApplication.shared.open(url)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url { UIApplication.shared.open(url) }
            return nil
        }
    }
}
