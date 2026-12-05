import Foundation
import WebKit
import HawkstopKit

/// Read public organizer copy only. Ticket availability and purchases remain on the ticket website.
@MainActor
enum TicketPageReader {
    static func fetch(_ url: URL) async -> UniversityTicketsFeed.Details? {
        if let details = try? await UniversityTicketsFeed.fetch(url) { return details }
        guard !Task.isCancelled, let url = UniversityTicketsFeed.pageURL(url) else { return nil }

        // Some listings require a normal browser to render before exposing their description.
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.load(URLRequest(url: url, timeoutInterval: 12))
        defer { webView.stopLoading() }
        let deadline = Date.now.addingTimeInterval(12)
        while Date.now < deadline, !Task.isCancelled {
            let html = try? await webView.evaluateJavaScript("document.getElementById('ctl00_cphMainContent_lblDescription')?.outerHTML ?? ''")
            if let html = html as? String, let details = UniversityTicketsFeed.parsePage(html, url: url) { return details }
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return nil }
        }
        return nil
    }
}
