// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// The outcome of evaluating the current displays against saved profiles.
public enum Decision: Equatable, Sendable {
    case noMatch
    case alreadyCorrect(profileName: String)
    case apply(profileName: String, Plan)
    /// A matching profile was saved before panel serials and cannot tell same-model
    /// displays apart, so it is not applied (design item 9).
    case needsResave(profileName: String)
}
