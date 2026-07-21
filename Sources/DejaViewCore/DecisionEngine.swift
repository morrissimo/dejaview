// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Pure policy: given the live displays and the saved profiles, decide whether
/// to do nothing or apply a specific plan. This is the heart of the daemon.
public enum DecisionEngine {
    public static func decide(current: CurrentState, profiles: [Profile]) -> Decision {
        let fingerprint = current.fingerprint
        guard let match = profiles.first(where: { $0.fingerprint == fingerprint }) else {
            return .noMatch
        }
        let plan = PlanBuilder.plan(from: current.arrangement, to: match.arrangement)
        if plan.isEmpty {
            return .alreadyCorrect(profileName: match.name)
        }
        return .apply(profileName: match.name, plan)
    }
}
