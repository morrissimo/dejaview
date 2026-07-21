// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Pure operations on collections of profiles. The CLI calls these so its
/// command bodies stay trivial and the logic stays tested.
public enum ProfileService {
    public static func makeProfile(name: String, from state: CurrentState) -> Profile {
        Profile(name: name, fingerprint: state.fingerprint, arrangement: state.arrangement)
    }

    public static func upsert(_ profile: Profile, into profiles: [Profile]) -> [Profile] {
        var result = profiles
        if let idx = result.firstIndex(where: { $0.name == profile.name }) {
            result[idx] = profile
        } else {
            result.append(profile)
        }
        return result
    }

    public static func remove(name: String, from profiles: [Profile]) -> [Profile] {
        profiles.filter { $0.name != name }
    }
}
