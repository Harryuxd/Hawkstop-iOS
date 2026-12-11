import ARKit
import Observation
import RoomPlan
import SwiftUI

/// Runs RoomPlan one room at a time on a single AR session, so every room shares one coordinate frame and the
/// session's world map can later recognise the same home.
@MainActor @Observable
final class IndoorScanController: NSObject, RoomCaptureViewDelegate {
    enum Phase: Equatable {
        case scanning
        case processing
        case review
        case saving
        case failed(String)
    }

    private(set) var phase = Phase.scanning
    private(set) var rooms: [CapturedRoom] = []

    @ObservationIgnored let captureView: RoomCaptureView
    @ObservationIgnored private let arSession = ARSession()
    @ObservationIgnored private var running = false

    override init() {
        captureView = RoomCaptureView(frame: .zero, arSession: arSession)
        super.init()
        captureView.delegate = self
    }

    nonisolated required init?(coder: NSCoder) { nil }
    nonisolated func encode(with coder: NSCoder) {}

    func startRoom() {
        guard !running else { return }
        running = true
        phase = .scanning
        captureView.captureSession.run(configuration: RoomCaptureSession.Configuration())
    }

    func finishRoom() {
        guard running else { return }
        running = false
        phase = .processing
        captureView.captureSession.stop(pauseARSession: false)
    }

    /// Saves every scanned room. Returns `false` if the scan couldn't be written.
    func save() -> Bool {
        phase = .saving
        do {
            try IndoorScanStorage.save(IndoorScan(rooms: rooms, scannedAt: .now))
            arSession.pause()
            return true
        } catch {
            phase = .failed("Couldn’t save the scan: \(error.localizedDescription)")
            return false
        }
    }

    func cancel() {
        if running { captureView.captureSession.stop() }
        running = false
        arSession.pause()
    }

    nonisolated func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool {
        true
    }

    nonisolated func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {
        let message = error?.localizedDescription
        Task { @MainActor in
            if let message {
                phase = .failed("That room didn’t save: \(message)")
            } else {
                rooms.append(processedResult)
                phase = .review
            }
        }
    }
}

private struct RoomCaptureContainer: UIViewRepresentable {
    let view: RoomCaptureView
    func makeUIView(context: Context) -> RoomCaptureView { view }
    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

struct IndoorScanView: View {
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var controller = IndoorScanController()
    @State private var confirmingDiscard = false

    var body: some View {
        ZStack {
            RoomCaptureContainer(view: controller.captureView)
                .ignoresSafeArea()

            VStack {
                header
                Spacer()
                panel
            }
            .padding()
        }
        .onAppear { controller.startRoom() }
        .onDisappear { controller.cancel() }
        .confirmationDialog("Discard this scan?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Discard Scan", role: .destructive) { dismiss() }
        } message: {
            Text("The rooms you’ve scanned so far won’t be saved.")
        }
    }

    private var header: some View {
        HStack {
            Button {
                if controller.rooms.isEmpty { dismiss() } else { confirmingDiscard = true }
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 32, height: 32)
            }
            .hawkstopGlassButton(shape: .circle)
            .accessibilityLabel("Close")
            .disabled(controller.phase == .saving)

            Spacer()

            Text(controller.rooms.count == 1 ? "1 room scanned" : "\(controller.rooms.count) rooms scanned")
                .font(.brand(.subheadline).weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .glassCard(cornerRadius: 16)
        }
    }

    @ViewBuilder private var panel: some View {
        VStack(spacing: 14) {
            switch controller.phase {
            case .scanning:
                message(
                    "Scanning room \(controller.rooms.count + 1)",
                    "Walk slowly around the edge. Point at every wall, door and doorway, and at the stairs if they’re here."
                )
                Button("Done With This Room") { controller.finishRoom() }
                    .hawkstopGlassButton(tint: HawkstopColors.laurierGold, prominent: true)

            case .processing:
                ProgressView("Building this room…")

            case .review:
                message(
                    "Room \(controller.rooms.count) saved",
                    "Keep the camera pointing ahead as you walk to the next room, so it joins the same map. Scan hallways and the stairs on each floor too."
                )
                HStack(spacing: 12) {
                    Button("Scan Next Room") { controller.startRoom() }
                        .hawkstopGlassButton()
                    Button("Finish") { if controller.save() { onSaved(); dismiss() } }
                        .hawkstopGlassButton(tint: HawkstopColors.laurierGold, prominent: true)
                }

            case .saving:
                ProgressView("Saving your home…")

            case .failed(let text):
                message("Something went wrong", text)
                HStack(spacing: 12) {
                    Button("Scan Room Again") { controller.startRoom() }
                        .hawkstopGlassButton()
                    if !controller.rooms.isEmpty {
                        Button("Finish") { if controller.save() { onSaved(); dismiss() } }
                            .hawkstopGlassButton(tint: HawkstopColors.laurierGold, prominent: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .glassCard()
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.brand(.headline))
            Text(detail)
                .font(.brand(.subheadline))
                .foregroundStyle(HawkstopColors.textSecondary)
                .multilineTextAlignment(.center)
        }
    }
}
