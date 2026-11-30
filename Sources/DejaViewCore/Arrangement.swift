// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// The configurable state of a single display within an arrangement.
/// Excludes hardware facts (e.g. isBuiltin) that are not ours to set.
public struct DisplayState: Hashable, Codable, Sendable {
    public let uuid: DisplayUUID
    public let mode: DisplayMode
    public let origin: Point
    public let mirrorOf: DisplayUUID?
    public let isMain: Bool
    /// The physical panel this state was saved for; nil for legacy or serial-less displays.
    public let panel: PanelID?

    public init(uuid: DisplayUUID, mode: DisplayMode, origin: Point, mirrorOf: DisplayUUID?, isMain: Bool,
                panel: PanelID? = nil) {
        self.uuid = uuid
        self.mode = mode
        self.origin = origin
        self.mirrorOf = mirrorOf
        self.isMain = isMain
        self.panel = panel
    }

    init(_ display: Display) {
        self.init(uuid: display.uuid, mode: display.mode, origin: display.origin,
                  mirrorOf: display.mirrorOf, isMain: display.isMain, panel: display.panel)
    }
}

/// A complete, savable display layout. Stored sorted by UUID so equality and
/// JSON encoding are deterministic regardless of enumeration order.
public struct Arrangement: Hashable, Codable, Sendable {
    public let displays: [DisplayState]

    public init(displays: [DisplayState]) {
        self.displays = displays.sorted { $0.uuid.rawValue < $1.uuid.rawValue }
    }

    public init(from displays: [Display]) {
        self.init(displays: displays.map(DisplayState.init))
    }

    /// The configurable state for a given display, if present.
    public func state(for uuid: DisplayUUID) -> DisplayState? {
        displays.first { $0.uuid == uuid }
    }
}
