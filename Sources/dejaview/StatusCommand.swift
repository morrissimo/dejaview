// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import ArgumentParser
import DejaViewCore

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "status",
        abstract: "Show current displays and what the daemon would do.")

    func run() throws {
        let current = try Env.reader().currentState()
        print("Connected displays:")
        for d in current.displays {
            let kind = d.isBuiltin ? "built-in" : "external"
            let mirror = d.mirrorOf.map { " mirrors \($0)" } ?? ""
            print("  \(d.uuid) [\(kind)] \(d.mode.width)x\(d.mode.height)@\(Int(d.mode.refreshHz)) at (\(d.origin.x),\(d.origin.y))\(d.isMain ? " main" : "")\(mirror)")
            print("    \(d.serial.map { "serial \($0)" } ?? "no serial")")
        }
        if !current.duplicateUUIDs.isEmpty {
            print(Messages.duplicateIdentity(current.duplicateUUIDs))
        }
        for model in current.indistinguishableModels {
            let n = current.displays.filter { $0.model == model }.count
            print(Messages.indistinguishableModel(model, count: n))
        }
        if current.panelIdentityUnavailable {
            print(Messages.panelIdentityUnavailable)
        }
        let profiles = try Env.store().load()
        switch DecisionEngine.decide(current: current, profiles: profiles) {
        case .noMatch:
            print("Decision: no matching profile.")
            if let p = ProfileMatcher.unreadablePanelProfile(in: profiles, current) {
                print(Messages.unreadablePanelSerials(profile: p.name))
            }
        case .alreadyCorrect(let n):
            print("Decision: layout already matches '\(n)'.")
            printLegacyHint(n, profiles: profiles, current: current)
        case .apply(let n, let plan):
            print("Decision: would apply '\(n)' (\(plan.ops.count) changes).")
            printLegacyHint(n, profiles: profiles, current: current)
        case .needsResave(let n):
            print("Decision: profile '\(n)' needs re-saving")
            print(Messages.needsResave(profile: n))
        }
    }

    /// Prints the soft legacy hint when the named profile still binds any display by UUID.
    private func printLegacyHint(_ name: String, profiles: [Profile], current: CurrentState) {
        guard let profile = profiles.first(where: { $0.name == name }) else { return }
        let n = ProfileMatcher.uuidBoundCount(profile, current)
        if n > 0 { print(Messages.legacyHint(profile: name, count: n)) }
    }
}
