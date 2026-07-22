// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Selects the display mode that best matches a saved target.
public enum ModeMatcher {
    /// Index of the candidate that best matches `target`, or nil if none is close enough.
    ///
    /// Width, height, and backing `scale` must match — `scale` is what distinguishes
    /// a HiDPI "looks like 1920×1080" mode from a native 1× 1080p mode at the same
    /// point size. Refresh must be within 0.5 Hz, except a `0` on either side is
    /// treated as a wildcard (some panels report a 0 refresh rate). An exact-refresh
    /// match is preferred over a wildcard one.
    public static func bestMatch(for target: DisplayMode, in candidates: [DisplayMode]) -> Int? {
        var wildcardFallback: Int?
        for (i, c) in candidates.enumerated() {
            guard c.width == target.width,
                  c.height == target.height,
                  abs(c.scale - target.scale) < 0.01 else { continue }
            if c.refreshHz != 0, target.refreshHz != 0 {
                if abs(c.refreshHz - target.refreshHz) < 0.5 { return i }
            } else if wildcardFallback == nil {
                wildcardFallback = i
            }
        }
        return wildcardFallback
    }
}
