import Testing
import Foundation
import DejaViewCore
@testable import DejaViewSystem

private let hwTestCondition: ConditionTrait = .enabled(
    if: ProcessInfo.processInfo.environment["DEJAVIEW_HW_TEST"] == "1",
    "set DEJAVIEW_HW_TEST=1 to run hardware tests"
)

@Test(hwTestCondition) func readerReturnsAtLeastOneDisplay() throws {
    let state = try QuartzDisplayReader().currentState()
    #expect(!state.displays.isEmpty)
    #expect(state.displays.contains { $0.isMain })
}

@Test(hwTestCondition) func readerProducesStableUUIDs() throws {
    let a = try QuartzDisplayReader().currentState()
    let b = try QuartzDisplayReader().currentState()
    #expect(a.fingerprint == b.fingerprint)  // UUIDs stable across reads
}
