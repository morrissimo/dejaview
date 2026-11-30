// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import ArgumentParser
import DejaViewCore

struct Save: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "save",
        abstract: "Capture the current display layout as a named profile.")

    @Argument(help: "Name for this layout (e.g. desk, home, present).") var name: String

    func run() throws {
        let state = try Env.reader().currentState()
        let profile = ProfileService.makeProfile(name: name, from: state)
        let updated = ProfileService.upsert(profile, into: try Env.store().load())
        try Env.store().save(updated)
        print("Saved profile '\(name)' for \(profile.fingerprint.uuids.count) display(s).")
        for model in state.indistinguishableModels {
            let n = state.displays.filter { $0.model == model }.count
            print(Messages.indistinguishableModel(model, count: n))
            print("Profile '\(name)' is UUID-bound for those displays.")
        }
    }
}
