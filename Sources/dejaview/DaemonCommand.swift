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
        let core = DejaViewCore.Daemon(reader: Env.reader(),
                                       applier: Env.applier(),
                                       store: Env.store(),
                                       log: log)
        let runner = DaemonRunner(daemon: core, watcher: ReconfigWatcher(), clock: RealClock())
        runner.run()
        log("dejaview daemon started")
        dispatchMain()  // never returns
    }
}
