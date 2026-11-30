// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import ArgumentParser
import DejaViewCore

struct List: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "list",
        abstract: "List saved profiles and show which one matches now.")

    func run() throws {
        let profiles = try Env.store().load()
        guard !profiles.isEmpty else { print("No profiles saved."); return }
        let current = try? Env.reader().currentState()
        for p in profiles {
            var marker = ""
            if let current, ProfileMatcher.matches(p, current) {
                marker = ProfileMatcher.ambiguousCount(p, current) > 0 ? " (needs re-save)" : " (matches now)"
            }
            print("\(p.name)  [\(p.fingerprint.uuids.count) displays]\(marker)")
        }
    }
}
