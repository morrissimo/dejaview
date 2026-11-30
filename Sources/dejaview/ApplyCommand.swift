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
        let planName: String
        let plan: Plan
        let chosen: Profile?
        if let name {
            guard let p = profiles.first(where: { $0.name == name }) else {
                throw ValidationError("No profile named '\(name)'.")
            }
            guard let bound = ProfileMatcher.bind(p.arrangement, to: current) else {
                throw ValidationError("Profile '\(name)' does not match the connected displays.")
            }
            guard ProfileMatcher.ambiguousCount(p, current) == 0 else {
                throw ValidationError(Messages.needsResave(profile: name))
            }
            planName = name
            chosen = p
            plan = PlanBuilder.plan(from: current.arrangement, to: bound)
        } else {
            switch DecisionEngine.decide(current: current, profiles: profiles) {
            case .noMatch:
                throw ValidationError("No profile matches the current displays.")
            case .needsResave(let n):
                throw ValidationError(Messages.needsResave(profile: n))
            case .alreadyCorrect(let n):
                planName = n
                plan = Plan(ops: [])
            case .apply(let n, let p):
                planName = n
                plan = p
            }
            chosen = profiles.first(where: { $0.name == planName })
        }
        if let chosen {
            let n = ProfileMatcher.uuidBoundCount(chosen, current)
            if n > 0 { print(Messages.legacyHint(profile: planName, count: n)) }
        }
        if plan.isEmpty { print("Already matches '\(planName)'."); return }
        try Env.applier().apply(plan)
        print("Applied '\(planName)' (\(plan.ops.count) changes).")
    }
}
