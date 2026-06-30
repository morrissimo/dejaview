import Foundation

/// Orchestrates one settle→read→decide→apply cycle. Lives in Core (not System)
/// so it can be exercised end-to-end with fakes and no hardware.
public final class Daemon: @unchecked Sendable {
    private let reader: DisplayReading
    private let applier: DisplayApplying
    private let store: ProfileStoring
    private let log: (String) -> Void
    private(set) public var isSuppressing = false

    public init(reader: DisplayReading,
                applier: DisplayApplying,
                store: ProfileStoring,
                log: @escaping (String) -> Void = { _ in }) {
        self.reader = reader
        self.applier = applier
        self.store = store
        self.log = log
    }

    /// Called when the debouncer reports the display-change burst has settled.
    public func handleSettled() {
        if isSuppressing {
            log("settle ignored (suppression window after our own apply)")
            return
        }
        do {
            let current = try reader.currentState()
            let profiles = try store.load()
            switch DecisionEngine.decide(current: current, profiles: profiles) {
            case .noMatch:
                log("no profile matches current displays")
            case .alreadyCorrect(let name):
                log("layout already matches profile '\(name)'")
            case .apply(let name, let plan):
                log("applying profile '\(name)' (\(plan.ops.count) ops)")
                isSuppressing = true
                defer { isSuppressing = false }
                try applier.apply(plan)
            }
        } catch {
            log("settle failed: \(error)")
        }
    }
}
