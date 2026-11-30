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
    // Log-once state, per daemon lifetime.
    private var loggedPanelIdentityUnavailable = false
    private var hintedProfiles: Set<String> = []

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
                log(Messages.duplicateIdentity(dups))
            }
            for model in current.indistinguishableModels {
                let n = current.displays.filter { $0.model == model }.count
                log(Messages.indistinguishableModel(model, count: n))
            }
            if current.panelIdentityUnavailable && !loggedPanelIdentityUnavailable {
                loggedPanelIdentityUnavailable = true
                log(Messages.panelIdentityUnavailable)
            }
            let profiles = try store.load()
            switch DecisionEngine.decide(current: current, profiles: profiles) {
            case .noMatch:
                log("no profile matches current displays")
                if let p = ProfileMatcher.unreadablePanelProfile(in: profiles, current) {
                    log(Messages.unreadablePanelSerials(profile: p.name))
                }
            case .alreadyCorrect(let name):
                hintLegacy(name, profiles: profiles, current: current)
                log("layout already matches profile '\(name)'")
            case .needsResave(let name):
                log(Messages.needsResave(profile: name))
            case .apply(let name, let plan):
                hintLegacy(name, profiles: profiles, current: current)
                log("applying profile '\(name)' (\(plan.ops.count) ops)")
                isSuppressing = true
                defer { isSuppressing = false }
                try applier.apply(plan)
            }
        } catch {
            log("settle failed: \(error)")
        }
    }

    /// Logs, once per profile name, that a matched profile still binds by CoreGraphics
    /// UUID although a panel serial is now available.
    private func hintLegacy(_ name: String, profiles: [Profile], current: CurrentState) {
        guard !hintedProfiles.contains(name),
              let profile = profiles.first(where: { $0.name == name }) else { return }
        let n = ProfileMatcher.uuidBoundCount(profile, current)
        guard n > 0 else { return }
        hintedProfiles.insert(name)
        log(Messages.legacyHint(profile: name, count: n))
    }
}
