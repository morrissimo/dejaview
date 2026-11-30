// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation
import CoreGraphics
import IOKit
import DejaViewCore

/// Reads the raw panel serial of a display through CoreDisplay's private info dictionary
/// and the IORegistry. The private symbol is resolved with `dlsym` only, never linked,
/// so a missing symbol degrades to "unavailable" instead of failing to load.
/// Serials are read fresh on every call; nothing is cached.
enum PanelIdentityReader {
    /// `CoreDisplay_DisplayCreateInfoDictionary`: returns a +1 CFDictionary (Create rule).
    private typealias InfoDictionaryFn = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

    /// Resolved once, lazily and thread-safely (Swift globals/statics use `swift_once`).
    /// A `@convention(c)` function type is a plain, immutable code pointer and is
    /// `Sendable`, so a `let` of it needs no `nonisolated(unsafe)` under Swift 6.
    private static let infoDictionary: InfoDictionaryFn? = {
        guard let handle = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY),
              let symbol = dlsym(handle, "CoreDisplay_DisplayCreateInfoDictionary") else {
            return nil
        }
        // The handle is intentionally never dlclose'd: the symbol must stay valid for the process.
        return unsafeBitCast(symbol, to: InfoDictionaryFn.self)
    }()

    /// True when the private CoreDisplay function could be resolved.
    static var symbolAvailable: Bool { infoDictionary != nil }

    /// The un-normalized serial of `id`, and whether its info dictionary had an `IODisplayLocation`.
    ///
    /// Lookup order: Apple Silicon `DisplayAttributes.ProductAttributes.AlphanumericSerialNumber`
    /// on the registry node, then the EDID text serial (from the dictionary, else the node).
    static func rawSerial(for id: CGDirectDisplayID) -> (serial: String?, hadLocation: Bool) {
        guard let infoDictionary,
              let info = infoDictionary(id)?.takeRetainedValue() as? [String: Any] else {
            return (nil, false)
        }

        guard let location = info["IODisplayLocation"] as? String else {
            // No registry path: the dictionary's own EDID is the only remaining source.
            return (edidSerial(info["IODisplayEDID"]), false)
        }

        let node = IORegistryEntryFromPath(kIOMainPortDefault, location)
        defer { if node != IO_OBJECT_NULL { IOObjectRelease(node) } }

        // Apple Silicon: the node carries the serial directly; there is no EDID.
        // A junk value (empty, all zeros) falls through to the EDID fallback.
        if node != IO_OBJECT_NULL,
           let attributes = property(node, "DisplayAttributes") as? [String: Any],
           let product = attributes["ProductAttributes"] as? [String: Any],
           let serial = product["AlphanumericSerialNumber"] as? String,
           PanelIdentity.normalize(serial) != nil {
            return (serial, true)
        }

        // Intel: EDID from the dictionary, else from the node.
        var edid = info["IODisplayEDID"]
        if edid == nil, node != IO_OBJECT_NULL { edid = property(node, "IODisplayEDID") }
        return (edidSerial(edid), true)
    }

    /// One property of a registry entry, bridged to a Swift value.
    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    /// The EDID text serial of a `Data` value, or nil.
    private static func edidSerial(_ value: Any?) -> String? {
        guard let data = value as? Data else { return nil }
        return EDID.textSerial([UInt8](data))
    }
}
