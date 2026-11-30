// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Pure policy: given the live displays and the saved profiles, decide whether
/// to do nothing or apply a specific plan. This is the heart of the daemon.
public enum DecisionEngine {
    /// Picks the first profile that matches without ambiguous entries and plans from its
    /// bound arrangement. Matching profiles with ambiguous entries are skipped (design
    /// item 9); if only those match, the first is reported as `.needsResave`.
    public static func decide(current: CurrentState, profiles: [Profile]) -> Decision {
        var firstRefused: Profile?
        for profile in profiles where ProfileMatcher.matches(profile, current) {
            guard ProfileMatcher.ambiguousCount(profile, current) == 0 else {
                if firstRefused == nil { firstRefused = profile }
                continue
            }
            // `matches` guarantees the bind succeeds; never plan against an unbound arrangement.
            guard let bound = ProfileMatcher.bind(profile.arrangement, to: current) else { continue }
            let plan = PlanBuilder.plan(from: current.arrangement, to: bound)
            if plan.isEmpty {
                return .alreadyCorrect(profileName: profile.name)
            }
            return .apply(profileName: profile.name, plan)
        }
        if let firstRefused {
            return .needsResave(profileName: firstRefused.name)
        }
        return .noMatch
    }
}
