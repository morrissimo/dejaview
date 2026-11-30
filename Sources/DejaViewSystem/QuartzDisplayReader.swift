// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation
import CoreGraphics
import ColorSync
import DejaViewCore

public struct QuartzDisplayReader: DisplayReading {
    public init() {}

    public func currentState() throws -> CurrentState {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else {
            throw ReaderError.enumerationFailed
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else {
            throw ReaderError.enumerationFailed
        }
        let mainID = CGMainDisplayID()

        // Model and raw serial per display; serials are de-duplicated across the whole list.
        let raw = ids.map { id in
            (model: DisplayModelID(vendor: Int(CGDisplayVendorNumber(id)),
                                   product: Int(CGDisplayModelNumber(id))),
             serial: PanelIdentityReader.rawSerial(for: id))
        }
        let serials = PanelIdentity.effectiveSerials(raw.map { (model: $0.model, serial: $0.serial) })

        let displays: [Display] = try ids.indices.map { i in
            try Self.display(for: ids[i], mainID: mainID, model: raw[i].model, serial: serials[i])
        }
        // Only a missing symbol means serials are unavailable on this system. A display
        // without an IODisplayLocation (e.g. the lid-closed placeholder on Apple Silicon)
        // just has no serial; it must not trigger the system-wide warning.
        return CurrentState(displays: displays,
                            panelIdentityUnavailable: !PanelIdentityReader.symbolAvailable)
    }

    private static func display(
        for id: CGDirectDisplayID,
        mainID: CGDirectDisplayID,
        model: DisplayModelID,
        serial: String?
    ) throws -> Display {
        guard let cfUUID = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else {
            throw ReaderError.noUUID(id)
        }
        let uuidString = CFUUIDCreateString(nil, cfUUID) as String

        let bounds = CGDisplayBounds(id)
        let mirrorTarget = CGDisplayMirrorsDisplay(id)  // 0 (kCGNullDirectDisplay) if not mirroring
        let mirrorOf: DisplayUUID?
        if mirrorTarget != 0,
           let mUUID = CGDisplayCreateUUIDFromDisplayID(mirrorTarget)?.takeRetainedValue() {
            mirrorOf = DisplayUUID(CFUUIDCreateString(nil, mUUID) as String)
        } else {
            mirrorOf = nil
        }

        let mode = try Self.mode(for: id)
        return Display(
            uuid: DisplayUUID(uuidString),
            isBuiltin: CGDisplayIsBuiltin(id) != 0,
            mode: mode,
            origin: Point(x: Int(bounds.origin.x), y: Int(bounds.origin.y)),
            mirrorOf: mirrorOf,
            isMain: id == mainID,
            model: model,
            serial: serial
        )
    }

    private static func mode(for id: CGDirectDisplayID) throws -> DisplayMode {
        guard let m = CGDisplayCopyDisplayMode(id) else { throw ReaderError.noMode(id) }
        let scale = Double(m.pixelWidth) / Double(m.width)
        return DisplayMode(width: m.width, height: m.height,
                           refreshHz: m.refreshRate, scale: scale)
    }

    public enum ReaderError: Error {
        case enumerationFailed
        case noUUID(CGDirectDisplayID)
        case noMode(CGDirectDisplayID)
    }
}
