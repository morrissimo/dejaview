import Foundation
import DejaViewCore

/// Wires the OS change-watcher and clock to the pure Daemon via the Debouncer.
public final class DaemonRunner: @unchecked Sendable {
    private let daemon: Daemon
    private let watcher: ReconfigurationObserving
    private let clock: DisplayClock
    private var debouncer: Debouncer
    private let lock = NSLock()

    public init(daemon: Daemon,
                watcher: ReconfigurationObserving,
                clock: DisplayClock,
                quietPeriod: TimeInterval = 2.0) {
        self.daemon = daemon
        self.watcher = watcher
        self.clock = clock
        self.debouncer = Debouncer(quietPeriod: quietPeriod)
    }

    public func run() {
        watcher.start { [weak self] in self?.handleChange() }
    }

    private func handleChange() {
        lock.lock()
        let command = debouncer.poke(at: clock.now())
        lock.unlock()
        switch command {
        case .arm(let fireAt):
            let delay = max(0, fireAt - clock.now())
            clock.scheduleAfter(delay) { [weak self] in self?.handleTimer() }
        }
    }

    private func handleTimer() {
        lock.lock()
        let outcome = debouncer.fire(at: clock.now())
        lock.unlock()
        if outcome == .settled {
            daemon.handleSettled()
        }
    }
}
