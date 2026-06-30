import Testing
import DejaViewCore
import DejaViewTestSupport

@Test func fakesConformToPorts() throws {
    let reader: DisplayReading = FakeReader([CurrentState(displays: [])])
    _ = try reader.currentState()
    let applier = RecordingApplier()
    try applier.apply(Plan(ops: []))
    #expect(applier.applied.count == 1)
}
