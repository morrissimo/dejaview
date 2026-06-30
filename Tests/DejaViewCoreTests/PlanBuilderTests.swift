import Testing
@testable import DejaViewCore

private func state(_ id: String, w: Int = 100, h: Int = 100, hz: Double = 60, scale: Double = 1,
                   x: Int = 0, y: Int = 0, mirrorOf: String? = nil, main: Bool = false) -> DisplayState {
    DisplayState(uuid: DisplayUUID(id),
                 mode: DisplayMode(width: w, height: h, refreshHz: hz, scale: scale),
                 origin: Point(x: x, y: y),
                 mirrorOf: mirrorOf.map(DisplayUUID.init),
                 isMain: main)
}

@Test func identicalArrangementsProduceEmptyPlan() {
    let a = Arrangement(displays: [state("A", main: true), state("B", x: 100)])
    let plan = PlanBuilder.plan(from: a, to: a)
    #expect(plan.isEmpty)
}

@Test func originDifferenceProducesSetOrigin() {
    let from = Arrangement(displays: [state("A", x: 0)])
    let to = Arrangement(displays: [state("A", x: 500)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setOrigin(DisplayUUID("A"), Point(x: 500, y: 0))])
}

@Test func modeDifferenceProducesSetMode() {
    let from = Arrangement(displays: [state("A", w: 1920, h: 1080)])
    let to = Arrangement(displays: [state("A", w: 2560, h: 1440)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setMode(DisplayUUID("A"), DisplayMode(width: 2560, height: 1440, refreshHz: 60, scale: 1))])
}

@Test func startingMirrorProducesSetMirror() {
    let from = Arrangement(displays: [state("A"), state("B")])
    let to = Arrangement(displays: [state("A"), state("B", mirrorOf: "A")])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setMirror(DisplayUUID("B"), of: DisplayUUID("A"))])
}

@Test func stoppingMirrorProducesUnsetMirror() {
    let from = Arrangement(displays: [state("A"), state("B", mirrorOf: "A")])
    let to = Arrangement(displays: [state("A"), state("B")])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.unsetMirror(DisplayUUID("B"))])
}

@Test func mainDisplayChangeProducesSetMain() {
    let from = Arrangement(displays: [state("A", main: true), state("B")])
    let to = Arrangement(displays: [state("A"), state("B", main: true)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [.setMain(DisplayUUID("B"))])
}

@Test func opsAreOrderedModeThenMirrorThenOriginThenMain() {
    let from = Arrangement(displays: [state("A", w: 1920, h: 1080, x: 0, main: false)])
    let to = Arrangement(displays: [state("A", w: 2560, h: 1440, x: 300, main: true)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops == [
        .setMode(DisplayUUID("A"), DisplayMode(width: 2560, height: 1440, refreshHz: 60, scale: 1)),
        .setOrigin(DisplayUUID("A"), Point(x: 300, y: 0)),
        .setMain(DisplayUUID("A")),
    ])
}

@Test func displaysOnlyInTargetAreConfiguredFully() {
    // Defensive: if a target display is somehow absent from `current`, configure it from scratch.
    let from = Arrangement(displays: [state("A")])
    let to = Arrangement(displays: [state("A"), state("B", x: 100, main: false)])
    let plan = PlanBuilder.plan(from: from, to: to)
    #expect(plan.ops.contains(.setOrigin(DisplayUUID("B"), Point(x: 100, y: 0))))
}
