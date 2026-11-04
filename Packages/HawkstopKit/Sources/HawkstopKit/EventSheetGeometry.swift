import Foundation

/// A fixed-size sheet canvas that shrinks smoothly while keeping its rounded bottom edge on screen.
public struct EventSheetGeometry: Sendable {
    public let scale: Double
    public let translation: Double

    public init(pull: Double, height: Double) {
        guard height.isFinite, height > 0, pull.isFinite else {
            scale = 1
            translation = 0
            return
        }
        // Continuous resistance, without a crop-height switch or a minimum-scale threshold.
        scale = exp(-max(pull, 0) / height)
        translation = (height - min(24, height * 0.03)) * (1 - scale)
    }
}
