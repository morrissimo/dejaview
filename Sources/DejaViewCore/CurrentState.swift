// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// A live read of all connected displays, plus the values derived from it.
public struct CurrentState: Sendable, Equatable {
    public let displays: [Display]

    /// True when the system cannot read panel serials at all (for example the private
    /// symbol is missing), so every display is identified by CoreGraphics UUID only.
    public let panelIdentityUnavailable: Bool

    public init(displays: [Display], panelIdentityUnavailable: Bool = false) {
        self.displays = displays
        self.panelIdentityUnavailable = panelIdentityUnavailable
    }

    public var fingerprint: Fingerprint { Fingerprint(displays: displays) }
    public var arrangement: Arrangement { Arrangement(from: displays) }

    /// UUIDs that resolved to more than one connected display, sorted. Non-empty only
    /// in the degenerate case where two panels are indistinguishable by identity (e.g.
    /// byte-identical EDIDs) — which DéjàView cannot handle reliably. See
    /// docs/display-identity.md.
    public var duplicateUUIDs: [DisplayUUID] {
        var counts: [DisplayUUID: Int] = [:]
        for d in displays { counts[d.uuid, default: 0] += 1 }
        return counts.filter { $0.value > 1 }.keys.sorted { $0.rawValue < $1.rawValue }
    }

    /// Models shared by two or more displays where at least one lacks a serial, so
    /// those displays can only be told apart by the CoreGraphics UUID. Displays without
    /// a model are ignored. Sorted by vendor, then product.
    public var indistinguishableModels: [DisplayModelID] {
        var groups: [DisplayModelID: [Display]] = [:]
        for d in displays {
            if let model = d.model { groups[model, default: []].append(d) }
        }
        return groups
            .filter { $0.value.count >= 2 && $0.value.contains { $0.serial == nil } }
            .keys
            .sorted { ($0.vendor, $0.product) < ($1.vendor, $1.product) }
    }
}
