// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import ArgumentParser

@main
struct DejaView: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "dejaview",
        abstract: "Remember and auto-restore macOS display arrangements.",
        subcommands: [Save.self, List.self, Status.self, Apply.self, Remove.self, Daemon.self, Install.self, Uninstall.self]
    )
}
