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
        let displays: [Display] = try ids.map { id in
            try Self.display(for: id, mainID: mainID)
        }
        return CurrentState(displays: displays)
    }

    private static func display(for id: CGDirectDisplayID, mainID: CGDirectDisplayID) throws -> Display {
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
            isMain: id == mainID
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
