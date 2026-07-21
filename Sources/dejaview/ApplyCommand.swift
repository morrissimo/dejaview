// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import ArgumentParser
import DejaViewCore

struct Apply: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "apply",
        abstract: "Apply a profile now (named, or the auto-matched one).")

    @Argument(help: "Profile name. Omit to apply the profile matching the current displays.")
    var name: String?

    func run() throws {
        let current = try Env.reader().currentState()
        let profiles = try Env.store().load()
        let target: Profile
        if let name {
            guard let p = profiles.first(where: { $0.name == name }) else {
                throw ValidationError("No profile named '\(name)'.")
            }
            target = p
        } else {
            guard let p = profiles.first(where: { $0.fingerprint == current.fingerprint }) else {
                throw ValidationError("No profile matches the current displays.")
            }
            target = p
        }
        let plan = PlanBuilder.plan(from: current.arrangement, to: target.arrangement)
        if plan.isEmpty { print("Already matches '\(target.name)'."); return }
        try Env.applier().apply(plan)
        print("Applied '\(target.name)' (\(plan.ops.count) changes).")
    }
}
