import Testing
@testable import HawkstopKit

@Test func eventSheetStartsFullSizeAndKeepsItsBottomInsideTheScreen() {
    let initial = EventSheetGeometry(pull: 0, height: 874)
    #expect(initial.scale == 1)
    #expect(initial.translation == 0)
    for pull in stride(from: 0.5, through: 1_200.0, by: 0.5) {
        let frame = EventSheetGeometry(pull: pull, height: 874)
        #expect(frame.scale > 0 && frame.scale <= 1)
        #expect(frame.translation > 0)
        #expect(frame.translation + 874 * frame.scale <= 874)
    }
}

@Test func eventSheetHasNoMotionKinksAtTheOldCornerAndCropThresholds() {
    // Exercise the previous 80-point corner transition, 20% crop transition, and scale floor.
    for pull in [80.0, 874 * 0.2, 874 * (0.45 / 0.65)] {
        let before = EventSheetGeometry(pull: pull - 0.01, height: 874)
        let at = EventSheetGeometry(pull: pull, height: 874)
        let after = EventSheetGeometry(pull: pull + 0.01, height: 874)
        let leftVelocity = (at.translation - before.translation) / 0.01
        let rightVelocity = (after.translation - at.translation) / 0.01
        #expect(abs(leftVelocity - rightVelocity) < 0.0001)
        #expect(abs((at.scale - before.scale) - (after.scale - at.scale)) < 0.000001)
    }
}

@Test func eventSheetGeometryReturnsToRestAndIgnoresInvalidInputs() {
    #expect(EventSheetGeometry(pull: -100, height: 874).scale == 1)
    for (pull, height) in [(Double.nan, 874.0), (100.0, 0.0), (100.0, Double.infinity)] {
        let frame = EventSheetGeometry(pull: pull, height: height)
        #expect(frame.scale == 1)
        #expect(frame.translation == 0)
    }
}
