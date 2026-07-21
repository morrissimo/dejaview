// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import ArgumentParser
import DejaViewCore

struct Remove: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "rm",
        abstract: "Delete a saved profile.")

    @Argument(help: "Profile name to delete.") var name: String

    func run() throws {
        let profiles = try Env.store().load()
        guard profiles.contains(where: { $0.name == name }) else {
            throw ValidationError("No profile named '\(name)'.")
        }
        try Env.store().save(ProfileService.remove(name: name, from: profiles))
        print("Removed '\(name)'.")
    }
}
