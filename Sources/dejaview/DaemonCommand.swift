// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import AppKit
import ArgumentParser
import Foundation
import DejaViewCore
import DejaViewSystem

struct Daemon: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "daemon",
        abstract: "Run the watch loop (normally launched by launchd).")

    func run() throws {
        let logURL = Env.logDirectory.appendingPathComponent("dejaview.log")
        try? FileManager.default.createDirectory(at: Env.logDirectory, withIntermediateDirectories: true)
        let log: (String) -> Void = { msg in
            let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(msg)\n"
            if let h = try? FileHandle(forWritingTo: logURL) {
                h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
            } else {
                try? Data(line.utf8).write(to: logURL)
            }
        }
        // Establish an NSApplication (WindowServer) connection BEFORE registering the
        // reconfiguration watcher. CGDisplayRegisterReconfigurationCallback only
        // delivers callbacks to a process that holds such a connection: a bare CLI
        // launchd agent receives NONE, no matter how the run loop is pumped (proven on
        // hardware — dispatchMain and CFRunLoopRun both went deaf). NSApplication.run()
        // supplies both the WindowServer connection and the main run loop. .prohibited
        // keeps the daemon headless — no Dock icon, no menu bar.
        //
        // NSApplication is @MainActor-isolated; ArgumentParser invokes this run() on
        // the process main thread, so assumeIsolated asserts that fact and lets us call
        // the AppKit APIs under Swift 6 strict concurrency.
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)

            let core = DejaViewCore.Daemon(reader: Env.reader(),
                                           applier: Env.applier(),
                                           store: Env.store(),
                                           log: log)
            let runner = DaemonRunner(daemon: core, watcher: ReconfigWatcher(), clock: RealClock())
            runner.run()
            log("dejaview daemon started")
            withExtendedLifetime(runner) {
                app.run()  // live WindowServer connection + main run loop; never returns
            }
        }
    }
}
