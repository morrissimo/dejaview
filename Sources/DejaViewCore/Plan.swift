// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// A single change to apply to a display.
public enum DisplayOp: Hashable, Sendable {
    case setMode(DisplayUUID, DisplayMode)
    case setMirror(DisplayUUID, of: DisplayUUID)
    case unsetMirror(DisplayUUID)
    case setOrigin(DisplayUUID, Point)
    case setMain(DisplayUUID)
}

/// An ordered set of changes that transforms one arrangement into another.
public struct Plan: Hashable, Sendable {
    public let ops: [DisplayOp]
    public init(ops: [DisplayOp]) { self.ops = ops }
    public var isEmpty: Bool { ops.isEmpty }
}
