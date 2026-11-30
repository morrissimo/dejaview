// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Binds a saved profile's displays to the live displays.
///
/// The stored entry decides how it binds: an entry with a `panel` binds only to a live
/// display with an equal panel (never falling back to its CG UUID); an entry without one
/// (legacy, or a display with no serial) binds to the live display with the same CG UUID.
/// Bound arrangements are expressed in the live snapshot's UUIDs, so plans built from
/// them address the displays that are connected right now.
public enum ProfileMatcher {
    /// One saved entry and the live display it bound to.
    private struct Binding {
        let entry: DisplayState
        let live: Display
    }

    /// Binds each saved entry, in order, to the first untaken live display it accepts.
    /// Returns nil if any entry cannot bind. Extra live displays are allowed.
    private static func bindings(_ saved: Arrangement, to current: CurrentState) -> [Binding]? {
        var taken = Set<Int>()
        var result: [Binding] = []
        for entry in saved.displays {
            let index = current.displays.indices.first { i in
                guard !taken.contains(i) else { return false }
                let live = current.displays[i]
                if let panel = entry.panel {
                    return live.panel == panel
                }
                return live.uuid == entry.uuid
            }
            guard let index else { return nil }
            taken.insert(index)
            result.append(Binding(entry: entry, live: current.displays[index]))
        }
        return result
    }

    /// The saved arrangement rewritten into the live snapshot's UUIDs; nil if any entry cannot bind.
    /// A `mirrorOf` naming no entry in the profile also makes the bind fail.
    public static func bind(_ saved: Arrangement, to current: CurrentState) -> Arrangement? {
        guard let bindings = bindings(saved, to: current) else { return nil }
        // Saved UUIDs are local handles inside the profile (what `mirrorOf` refers to).
        let liveUUID = Dictionary(bindings.map { ($0.entry.uuid, $0.live.uuid) },
                                  uniquingKeysWith: { first, _ in first })
        var states: [DisplayState] = []
        for binding in bindings {
            var mirrorOf: DisplayUUID?
            if let savedMaster = binding.entry.mirrorOf {
                guard let master = liveUUID[savedMaster] else { return nil }
                mirrorOf = master
            }
            states.append(DisplayState(uuid: binding.live.uuid, mode: binding.entry.mode,
                                       origin: binding.entry.origin, mirrorOf: mirrorOf,
                                       isMain: binding.entry.isMain, panel: binding.live.panel))
        }
        return Arrangement(displays: states)
    }

    /// True when the counts are equal and every saved entry binds to a distinct live display.
    public static func matches(_ profile: Profile, _ current: CurrentState) -> Bool {
        profile.arrangement.displays.count == current.displays.count
            && bind(profile.arrangement, to: current) != nil
    }

    /// The first profile with at least one panel entry whose saved UUID set equals the live UUID set.
    /// For a `.noMatch` decision the displays look right by UUID, but the panel serials either could not be read or belong to different panels.
    public static func panelMismatchProfile(in profiles: [Profile], _ current: CurrentState) -> Profile? {
        let live = Set(current.displays.map(\.uuid))
        return profiles.first { profile in
            Set(profile.arrangement.displays.map(\.uuid)) == live
                && profile.arrangement.displays.contains { $0.panel != nil }
        }
    }

    /// Entries bound by CG UUID although the live display now has a panel serial.
    public static func uuidBoundCount(_ profile: Profile, _ current: CurrentState) -> Int {
        uuidBound(profile, current).count
    }

    /// Subset of the above whose live display shares its model with another live display (design item 9).
    public static func ambiguousCount(_ profile: Profile, _ current: CurrentState) -> Int {
        let models = current.displays.compactMap(\.model)
        return uuidBound(profile, current).filter { binding in
            guard let model = binding.live.model else { return false }
            return models.filter { $0 == model }.count >= 2
        }.count
    }

    /// Bindings of panel-less entries to live displays that do have a panel; empty if the profile does not bind.
    private static func uuidBound(_ profile: Profile, _ current: CurrentState) -> [Binding] {
        guard let bindings = bindings(profile.arrangement, to: current) else { return [] }
        return bindings.filter { $0.entry.panel == nil && $0.live.panel != nil }
    }
}
