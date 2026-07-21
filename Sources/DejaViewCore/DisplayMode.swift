// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// A display's video mode: pixel dimensions, refresh rate, and backing scale.
public struct DisplayMode: Hashable, Codable, Sendable {
    public let width: Int
    public let height: Int
    public let refreshHz: Double
    /// Backing scale factor: 1.0 for standard, 2.0 for HiDPI/Retina.
    public let scale: Double

    public init(width: Int, height: Int, refreshHz: Double, scale: Double) {
        self.width = width
        self.height = height
        self.refreshHz = refreshHz
        self.scale = scale
    }
}
