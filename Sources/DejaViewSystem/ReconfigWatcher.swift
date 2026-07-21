// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation
import CoreGraphics
import DejaViewCore

public final class ReconfigWatcher: ReconfigurationObserving, @unchecked Sendable {
    private var onChange: (@Sendable () -> Void)?
    private var registered = false

    public init() {}

    deinit { stop() }

    public func start(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
        let context = Unmanaged.passUnretained(self).toOpaque()
        CGDisplayRegisterReconfigurationCallback(Self.callback, context)
        registered = true
    }

    public func stop() {
        guard registered else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        CGDisplayRemoveReconfigurationCallback(Self.callback, context)
        registered = false
        onChange = nil
    }

    private static let callback: CGDisplayReconfigurationCallBack = { _, flags, userInfo in
        guard let userInfo else { return }
        let watcher = Unmanaged<ReconfigWatcher>.fromOpaque(userInfo).takeUnretainedValue()
        // Ignore the "begin" phase; act on settled changes only.
        if flags.contains(.beginConfigurationFlag) { return }
        watcher.onChange?()
    }
}
