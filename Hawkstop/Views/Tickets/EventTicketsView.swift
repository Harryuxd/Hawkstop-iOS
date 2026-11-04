import SwiftUI
import HawkstopKit
import CoreImage.CIFilterBuiltins

private enum TicketPeriod: String, CaseIterable, Identifiable {
    case upcoming = "Upcoming", past = "Past"
    var id: Self { self }
}

struct EventTicketsView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var period: TicketPeriod = .upcoming
    @State private var preview = false
    @State private var selectedEvent: CampusEvent?

    private func tickets(at now: Date) -> [CampusEvent] {
        if preview { return Array(store.events.sorted { $0.startDate < $1.startDate }.prefix(3)) }
        let matching = store.registeredEvents.filter {
            period == .upcoming ? $0.endDate > now : $0.endDate <= now
        }
        return matching.sorted { period == .upcoming ? $0.startDate < $1.startDate : $0.startDate > $1.startDate }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    Picker("Ticket period", selection: $period) {
                        ForEach(TicketPeriod.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 220)
                    .padding(.top, 16)

                    if preview {
                        VStack(spacing: 5) {
                            Label("Design preview", symbol: "eye").font(.brand(.subheadline, weight: .bold))
                            Text("Sample cards and barcodes. Not valid for entry.")
                                .font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                        }.frame(maxWidth: .infinity)
                    } else if !tickets(at: context.date).isEmpty {
                        Text("Registrations saved on this iPhone. Open the organizer’s page for your entry ticket.")
                            .font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if tickets(at: context.date).isEmpty {
                        VStack {
                            AppEmptyState(title: period == .upcoming ? "No Tickets, Yet" : "No Past Tickets, Yet", message: period == .upcoming ? "Your saved registrations will appear here." : "After an event ends, you’ll find it here.", icon: .ticket)
                            Button("Preview ticket design") { preview = true }
                                .hawkstopGlassButton(tint: HawkstopColors.laurierGold)
                        }.padding(.top, 20)
                    } else {
                        LazyVStack(spacing: 40) {
                            ForEach(tickets(at: context.date)) { event in
                                Button {
                                    if preview { selectedEvent = event }
                                    else if let url = event.source?.url ?? event.ticketURL { openURL(url) }
                                    else { selectedEvent = event }
                                } label: {
                                    EventTicketCard(event: event, expired: period == .past, preview: preview)
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint(preview ? "Shows event details for this sample card" : "Opens the organizer’s ticket page")
                            }
                        }
                    }
                    if !preview && !tickets(at: context.date).isEmpty {
                        Button("Preview ticket design") { preview = true }.font(.brand(.caption))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
        .background { CampusBackground() }
        .navigationTitle("Event tickets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if preview {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { preview = false }.accessibilityLabel("Exit ticket design preview")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: period)
        .sheet(item: $selectedEvent) { EventDetailSheet(event: $0) }
    }
}

private struct EventTicketCard: View {
    let event: CampusEvent
    let expired: Bool
    let preview: Bool
    @ScaledMetric(relativeTo: .body) private var height = 140

    var body: some View {
        GeometryReader { geometry in
            let posterWidth: CGFloat = 95
            let perforationX = posterWidth + 24
            let outline = TicketOutline(perforationX: perforationX)
            HStack(alignment: .top, spacing: 23) {
                EventRowPoster(event: event)
                    .frame(width: posterWidth, height: 95)
                    .clipped().clipShape(RoundedRectangle(cornerRadius: 4))
                    .grayscale(expired ? 1 : 0)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(event.title).font(.brand(.callout, weight: .bold)).lineLimit(1)
                        .foregroundStyle(HawkstopColors.textPrimary)
                    HStack(spacing: 4) {
                        FAIcon(.clock, size: 13, color: HawkstopColors.textSecondary).frame(width: 16)
                        Text(event.startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        Text("|")
                        Text(event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing)
                    }.font(.brand(.caption, weight: .semibold)).lineLimit(1)
                        .foregroundStyle(HawkstopColors.textSecondary)
                    HStack(spacing: 4) {
                        FAOutlinePin(size: 13, color: HawkstopColors.textSecondary).frame(width: 16)
                        Text(event.buildingName).lineLimit(1)
                    }.font(.brand(.caption, weight: .semibold)).foregroundStyle(HawkstopColors.textSecondary)
                    if preview, let barcode = TicketPreviewArtwork.barcode {
                        Image(uiImage: barcode).interpolation(.none).resizable()
                            .frame(maxWidth: .infinity).frame(height: 27)
                            .background(.white).accessibilityHidden(true)
                    } else {
                        Label("Open organizer ticket", symbol: "arrow.up.right")
                            .font(.brand(.caption, weight: .semibold)).foregroundStyle(HawkstopColors.laurierGold)
                            .frame(height: 27)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(HawkstopColors.cardBackground)
            .clipShape(outline)
            .overlay(outline.stroke(HawkstopColors.textSecondary.opacity(0.45), lineWidth: 0.7))
            .overlay(alignment: .topLeading) {
                Path { path in
                    path.move(to: CGPoint(x: perforationX, y: 14))
                    path.addLine(to: CGPoint(x: perforationX, y: geometry.size.height - 14))
                }.stroke(HawkstopColors.textSecondary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [9, 5]))
                    .allowsHitTesting(false)
            }
        }.frame(height: height)
    }
}

private struct TicketOutline: Shape {
    let perforationX: CGFloat
    func path(in rect: CGRect) -> Path {
        let corner: CGFloat = 5
        let notch: CGFloat = 10
        let x = min(max(perforationX, 20), rect.width - 20)
        var path = Path()
        path.move(to: CGPoint(x: corner, y: 0))
        path.addLine(to: CGPoint(x: x - notch, y: 0))
        path.addQuadCurve(to: CGPoint(x: x, y: notch), control: CGPoint(x: x - notch, y: notch))
        path.addQuadCurve(to: CGPoint(x: x + notch, y: 0), control: CGPoint(x: x + notch, y: notch))
        path.addLine(to: CGPoint(x: rect.width - corner, y: 0))
        path.addQuadCurve(to: CGPoint(x: rect.width, y: corner), control: CGPoint(x: rect.width, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height - corner))
        path.addQuadCurve(to: CGPoint(x: rect.width - corner, y: rect.height), control: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: x + notch, y: rect.height))
        path.addQuadCurve(to: CGPoint(x: x, y: rect.height - notch), control: CGPoint(x: x + notch, y: rect.height - notch))
        path.addQuadCurve(to: CGPoint(x: x - notch, y: rect.height), control: CGPoint(x: x - notch, y: rect.height - notch))
        path.addLine(to: CGPoint(x: corner, y: rect.height))
        path.addQuadCurve(to: CGPoint(x: 0, y: rect.height - corner), control: CGPoint(x: 0, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: corner))
        path.addQuadCurve(to: CGPoint(x: corner, y: 0), control: .zero)
        path.closeSubpath()
        return path
    }
}

@MainActor private enum TicketPreviewArtwork {
    static let barcode: UIImage? = {
        let filter = CIFilter.code128BarcodeGenerator()
        filter.message = Data("HAWKSTOP-DESIGN-PREVIEW-NOT-VALID".utf8)
        filter.quietSpace = 5
        guard let output = filter.outputImage,
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }()
}
