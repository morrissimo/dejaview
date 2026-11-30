// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Orchestrates one settle→read→decide→apply cycle. Lives in Core (not System)
/// so it can be exercised end-to-end with fakes and no hardware.
public final class Daemon: @unchecked Sendable {
    private let reader: DisplayReading
    private let applier: DisplayApplying
    private let store: ProfileStoring
    private let log: (String) -> Void
    // isSuppressing guards only against a synchronous re-entrant call to
    // handleSettled() that could occur if apply() called back into this object
    // before returning. It does NOT guard against the async apply→reconfig→apply
    // loop that happens via the watcher: by the time the reconfiguration event
    // arrives (roughly one quietPeriod later), isSuppressing has already been
    // reset by the `defer` block. The actual protection against that loop is
    // idempotency: once our apply succeeds, the layout matches the profile, so
    // PlanBuilder yields an empty plan → DecisionEngine returns .alreadyCorrect
    // → no second apply is issued.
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
            let dups = current.duplicateUUIDs
            if !dups.isEmpty {
                log("WARNING: multiple displays share the same identity (\(dups.map(\.rawValue).joined(separator: ", "))) — DéjàView cannot reliably tell them apart. See docs/display-identity.md")
            }
            let profiles = try store.load()
            switch DecisionEngine.decide(current: current, profiles: profiles) {
            case .noMatch:
                log("no profile matches current displays")
            case .alreadyCorrect(let name):
                log("layout already matches profile '\(name)'")
            case .needsResave(let name):
                log("profile '\(name)' was saved before panel serials and cannot tell same-model displays apart — not applying it. Fix the layout, then run: dejaview save \(name) (same name) or dejaview rm \(name)")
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
