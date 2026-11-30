// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// User-facing warning, hint and refusal text shared by the daemon log and the CLI,
/// so both surfaces say exactly the same thing.
public enum Messages {
    /// Warning for displays that share one CoreGraphics identity.
    public static func duplicateIdentity(_ uuids: [DisplayUUID]) -> String {
        "WARNING: multiple displays share the same identity (\(uuids.map(\.rawValue).joined(separator: ", "))) — DéjàView cannot reliably tell them apart. See docs/display-identity.md"
    }

    /// Warning for `count` same-model displays that cannot be told apart by serial.
    public static func indistinguishableModel(_ model: DisplayModelID, count: Int) -> String {
        "WARNING: \(count) displays of the same model (vendor \(model.vendor), product \(model.product)) cannot be told apart by serial — falling back to the CoreGraphics UUID, which may move between them. See docs/display-identity.md"
    }

    /// Warning for systems where panel serials cannot be read at all.
    public static let panelIdentityUnavailable =
        "WARNING: panel serials are unavailable on this system — identifying displays by CoreGraphics UUID only"

    /// Soft hint that a matched profile still binds `count` display(s) by CoreGraphics UUID.
    public static func legacyHint(profile name: String, count: Int) -> String {
        "profile '\(name)' identifies \(count) display(s) by CoreGraphics UUID although a panel serial is available — re-save it while the layout is physically correct (docs/display-identity.md#migrating-a-profile)"
    }

    /// Refusal text for a profile that cannot be applied until it is re-saved.
    public static func needsResave(profile name: String) -> String {
        "profile '\(name)' was saved before panel serials and cannot tell same-model displays apart — not applying it. Fix the layout, then run: dejaview save \(name) (same name) or dejaview rm \(name)"
    }

    /// Explains a no-match when a panel profile's CG UUIDs are all present but its panel serials do not match.
    public static func panelMismatchMessage(profile name: String) -> String {
        "profile '\(name)' has the connected displays' CoreGraphics UUIDs, but its panel serials do not match what was read (or none could be read) — not applying it"
    }
}
