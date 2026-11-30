// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import ArgumentParser
import Foundation
import DejaViewCore

struct Install: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "install",
        abstract: "Install and load the LaunchAgent so the daemon runs at login.")

    func run() throws {
        // argv[0] is a bare name when the binary was found through PATH (e.g. `dejaview
        // install`), so resolving it against the current directory writes a path that
        // doesn't exist. Bundle.main.executableURL is the absolute path the kernel
        // actually launched (a symlink is kept as-is, so upgrades behind it still work).
        guard let resolved = Bundle.main.executableURL?.path else {
            throw InstallError(description:
                "Could not determine the path of the running dejaview binary.")
        }
        let xml = LaunchAgentPlist.make(label: Env.label, binaryPath: resolved,
                                        logDirectory: Env.logDirectory.path)
        try FileManager.default.createDirectory(
            at: Env.launchAgentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(xml.utf8).write(to: Env.launchAgentURL, options: .atomic)
        let status = try runLaunchctl(["load", "-w", Env.launchAgentURL.path])
        guard status == 0 else {
            throw InstallError(description:
                "launchctl load failed with exit code \(status). The LaunchAgent was "
                + "written to \(Env.launchAgentURL.path) but the daemon was not loaded.")
        }
        print("Installed and loaded \(Env.launchAgentURL.path)")
    }
}

struct Uninstall: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "uninstall",
        abstract: "Unload and remove the LaunchAgent.")

    func run() throws {
        try? runLaunchctl(["unload", "-w", Env.launchAgentURL.path])
        try? FileManager.default.removeItem(at: Env.launchAgentURL)
        print("Uninstalled \(Env.launchAgentURL.path)")
    }
}

struct InstallError: Error, CustomStringConvertible {
    let description: String
}

@discardableResult
func runLaunchctl(_ args: [String]) throws -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    p.arguments = args
    try p.run()
    p.waitUntilExit()
    return p.terminationStatus
}
