// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Minimal EDID reader. Only the text-serial descriptor of the base block is used.
public enum EDID {
    private static let header: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
    private static let descriptorOffsets = [54, 72, 90, 108]

    /// The normalized text serial (descriptor tag 0xFF) from an EDID base block, or nil.
    /// Requires at least 128 bytes and the EDID header; extension blocks and the checksum are ignored.
    public static func textSerial(_ bytes: [UInt8]) -> String? {
        guard bytes.count >= 128, Array(bytes[0..<8]) == header else { return nil }
        for offset in descriptorOffsets {
            let d = Array(bytes[offset..<offset + 18])
            guard d[0] == 0, d[1] == 0, d[2] == 0, d[3] == 0xFF, d[4] == 0 else { continue }
            // Text runs to the 0x0A terminator (or the end), padded with spaces.
            var text = Array(d[5..<18])
            if let end = text.firstIndex(of: 0x0A) { text = Array(text[..<end]) }
            // Decode as Latin-1 so non-ASCII bytes survive to be rejected by normalize.
            let raw = String(text.map { Character(UnicodeScalar($0)) })
            return PanelIdentity.normalize(raw)
        }
        return nil
    }
}

/// Serial hygiene for panel identity.
public enum PanelIdentity {
    /// Trims whitespace, newlines and NULs. Returns nil if the result is empty,
    /// contains a character outside 0x20...0x7E, or is only `0` characters.
    public static func normalize(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimSet = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{0}"))
        let s = raw.trimmingCharacters(in: trimSet)
        guard !s.isEmpty else { return nil }
        guard s.unicodeScalars.allSatisfy({ (0x20...0x7E).contains($0.value) }) else { return nil }
        guard s.contains(where: { $0 != "0" }) else { return nil }
        return s
    }

    /// Normalizes each serial, then drops the serial of every display whose
    /// (model, serial) pair occurs more than once. A nil model always yields nil.
    public static func effectiveSerials(_ raw: [(model: DisplayModelID?, serial: String?)]) -> [String?] {
        let normalized: [(model: DisplayModelID, serial: String)?] = raw.map { entry in
            guard let model = entry.model, let serial = normalize(entry.serial) else { return nil }
            return (model, serial)
        }
        var counts: [PanelID: Int] = [:]
        for n in normalized {
            if let n { counts[PanelID(vendor: n.model.vendor, product: n.model.product, serial: n.serial), default: 0] += 1 }
        }
        return normalized.map { n in
            guard let n else { return nil }
            let key = PanelID(vendor: n.model.vendor, product: n.model.product, serial: n.serial)
            return counts[key] == 1 ? n.serial : nil
        }
    }
}
