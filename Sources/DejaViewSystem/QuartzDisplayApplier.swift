// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation
import CoreGraphics
import ColorSync
import DejaViewCore

public struct QuartzDisplayApplier: DisplayApplying {
    private let log: @Sendable (String) -> Void
    public init(log: @escaping @Sendable (String) -> Void = { _ in }) { self.log = log }

    public func apply(_ plan: Plan) throws {
        let idByUUID = try Self.liveDisplayIDsByUUID()

        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            throw ApplyError.beginFailed
        }

        for op in plan.ops {
            do {
                try Self.stage(op, config: config, idByUUID: idByUUID)
            } catch {
                if case .setMode = op {
                    // A specific mode being unavailable must not abort the whole
                    // arrangement — the layout and mirror/extend roles matter more than
                    // an exact mode (this is the tool's whole point). Skip it loudly and
                    // apply the rest.
                    log("WARNING: display mode unavailable, skipping \(op): \(error) — applying the rest of the arrangement")
                } else {
                    // An arrangement op (origin / mirror / main) failing would leave a
                    // half-applied layout. Cancel the whole transaction and surface the
                    // error rather than committing partial state.
                    CGCancelDisplayConfiguration(config)
                    throw error
                }
            }
        }

        guard CGCompleteDisplayConfiguration(config, .permanently) == .success else {
            CGCancelDisplayConfiguration(config)
            throw ApplyError.completeFailed
        }
    }

    private static func stage(_ op: DisplayOp,
                              config: CGDisplayConfigRef,
                              idByUUID: [DisplayUUID: CGDirectDisplayID]) throws {
        switch op {
        case .setOrigin(let uuid, let point):
            let id = try resolve(uuid, idByUUID)
            CGConfigureDisplayOrigin(config, id, Int32(point.x), Int32(point.y))

        case .setMode(let uuid, let mode):
            let id = try resolve(uuid, idByUUID)
            guard let cgMode = bestMode(for: id, matching: mode) else {
                throw ApplyError.modeUnavailable(mode)
            }
            CGConfigureDisplayWithDisplayMode(config, id, cgMode, nil)

        case .setMirror(let uuid, let masterUUID):
            let id = try resolve(uuid, idByUUID)
            let master = try resolve(masterUUID, idByUUID)
            CGConfigureDisplayMirrorOfDisplay(config, id, master)

        case .unsetMirror(let uuid):
            let id = try resolve(uuid, idByUUID)
            CGConfigureDisplayMirrorOfDisplay(config, id, kCGNullDirectDisplay)

        case .setMain(let uuid):
            let id = try resolve(uuid, idByUUID)
            // Main display is the one at origin (0,0); setting origin to zero promotes it.
            CGConfigureDisplayOrigin(config, id, 0, 0)
        }
    }

    private static func resolve(_ uuid: DisplayUUID,
                                _ map: [DisplayUUID: CGDirectDisplayID]) throws -> CGDirectDisplayID {
        guard let id = map[uuid] else { throw ApplyError.displayMissing(uuid) }
        return id
    }

    private static func liveDisplayIDsByUUID() throws -> [DisplayUUID: CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else { throw ApplyError.enumerationFailed }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { throw ApplyError.enumerationFailed }
        var map: [DisplayUUID: CGDirectDisplayID] = [:]
        for id in ids {
            if let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() {
                map[DisplayUUID(CFUUIDCreateString(nil, u) as String)] = id
            }
        }
        return map
    }

    private static func bestMode(for id: CGDirectDisplayID, matching mode: DisplayMode) -> CGDisplayMode? {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue as Any] as CFDictionary
        guard let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] else { return nil }
        // Derive scale the same way the reader does (pixelWidth / width) so HiDPI and
        // non-HiDPI modes at the same point size are told apart. Matching lives in the
        // pure, unit-tested ModeMatcher.
        let candidates = modes.map {
            DisplayMode(width: $0.width, height: $0.height,
                        refreshHz: $0.refreshRate,
                        scale: Double($0.pixelWidth) / Double($0.width))
        }
        guard let idx = ModeMatcher.bestMatch(for: mode, in: candidates) else { return nil }
        return modes[idx]
    }

    public enum ApplyError: Error {
        case beginFailed, completeFailed, enumerationFailed
        case displayMissing(DisplayUUID)
        case modeUnavailable(DisplayMode)
    }
}
