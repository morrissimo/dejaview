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
        let currentFP = current?.fingerprint
        for p in profiles {
            let marker = (p.fingerprint == currentFP) ? " (matches now)" : ""
            print("\(p.name)  [\(p.fingerprint.uuids.count) displays]\(marker)")
        }
    }
}
