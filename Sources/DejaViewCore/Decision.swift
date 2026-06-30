import Foundation

/// The outcome of evaluating the current displays against saved profiles.
public enum Decision: Equatable, Sendable {
    case noMatch
    case alreadyCorrect(profileName: String)
    case apply(profileName: String, Plan)
}
