// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

public protocol ProfileStoring: Sendable {
    func load() throws -> [Profile]
    func save(_ profiles: [Profile]) throws
}

/// File-backed JSON profile store. A missing file is treated as "no profiles".
public struct JSONProfileStore: ProfileStoring {
    public let url: URL
    public init(url: URL) { self.url = url }

    public func load() throws -> [Profile] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        if data.isEmpty { return [] }
        return try JSONDecoder().decode([Profile].self, from: data)
    }

    public func save(_ profiles: [Profile]) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(profiles).write(to: url, options: .atomic)
    }
}
