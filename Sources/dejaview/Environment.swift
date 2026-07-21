// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation
import DejaViewCore
import DejaViewSystem

enum Env {
    static let label = "com.emthree.dejaview"

    static var profilesURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".config/dejaview/profiles.json")
    }

    static var logDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/dejaview")
    }

    static var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static func store() -> ProfileStoring { JSONProfileStore(url: profilesURL) }
    static func reader() -> DisplayReading { QuartzDisplayReader() }
    static func applier() -> DisplayApplying { QuartzDisplayApplier { FileHandle.standardError.write(Data(($0 + "\n").utf8)) } }
}
