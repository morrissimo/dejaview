// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// The CoreGraphics display UUID (CGDisplayCreateUUIDFromDisplayID).
/// Never derived from the ephemeral CGDirectDisplayID. It is NOT a per-panel
/// identity: on Apple Silicon it can follow the video engine rather than the
/// physical monitor, so identical monitors may swap UUIDs. See `PanelID`.
public struct DisplayUUID: Hashable, Codable, Sendable, CustomStringConvertible {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public var description: String { rawValue }
}

/// A display model: EDID vendor and product, as reported by CoreGraphics.
public struct DisplayModelID: Hashable, Codable, Sendable {
    public let vendor: Int
    public let product: Int

    public init(vendor: Int, product: Int) {
        self.vendor = vendor
        self.product = product
    }
}

/// A physical panel: its model plus the (normalized) EDID serial number.
public struct PanelID: Hashable, Codable, Sendable {
    public let vendor: Int
    public let product: Int
    public let serial: String

    public init(vendor: Int, product: Int, serial: String) {
        self.vendor = vendor
        self.product = product
        self.serial = serial
    }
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
    /// Vendor/product of the display, if known.
    public let model: DisplayModelID?
    /// The panel serial, already normalized and de-duplicated; nil if unavailable.
    public let serial: String?

    /// The physical-panel identity, or nil unless both model and serial are known.
    public var panel: PanelID? {
        guard let model, let serial else { return nil }
        return PanelID(vendor: model.vendor, product: model.product, serial: serial)
    }

    public init(
        uuid: DisplayUUID,
        isBuiltin: Bool,
        mode: DisplayMode,
        origin: Point,
        mirrorOf: DisplayUUID?,
        isMain: Bool,
        model: DisplayModelID? = nil,
        serial: String? = nil
    ) {
        self.uuid = uuid
        self.isBuiltin = isBuiltin
        self.mode = mode
        self.origin = origin
        self.mirrorOf = mirrorOf
        self.isMain = isMain
        self.model = model
        self.serial = serial
    }
}
