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
        }
        switch DecisionEngine.decide(current: current, profiles: try Env.store().load()) {
        case .noMatch: print("Decision: no matching profile.")
        case .alreadyCorrect(let n): print("Decision: layout already matches '\(n)'.")
        case .apply(let n, let plan): print("Decision: would apply '\(n)' (\(plan.ops.count) changes).")
        }
    }
}
