// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Stable, per-physical-monitor identity derived from CGDisplayCreateUUIDFromDisplayID.
/// Never derived from the ephemeral CGDirectDisplayID.
public struct DisplayUUID: Hashable, Codable, Sendable, CustomStringConvertible {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public var description: String { rawValue }
}

/// A live snapshot of one connected display.
public struct Display: Hashable, Codable, Sendable {
    public let uuid: DisplayUUID
    public let isBuiltin: Bool
    public let mode: DisplayMode
    public let origin: Point
    /// The UUID of the display this one mirrors, or nil if it shows its own content.
    public let mirrorOf: DisplayUUID?
    public let isMain: Bool

    public init(
        uuid: DisplayUUID,
        isBuiltin: Bool,
        mode: DisplayMode,
        origin: Point,
        mirrorOf: DisplayUUID?,
        isMain: Bool
    ) {
        self.uuid = uuid
        self.isBuiltin = isBuiltin
        self.mode = mode
        self.origin = origin
        self.mirrorOf = mirrorOf
        self.isMain = isMain
    }
}
