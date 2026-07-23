// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

@Test func plistContainsLabelBinaryAndDaemonArg() {
    let xml = LaunchAgentPlist.make(
        label: "com.emthree.dejaview",
        binaryPath: "/usr/local/bin/dejaview",
        logDirectory: "/Users/x/Library/Logs/dejaview")
    #expect(xml.contains("<string>com.emthree.dejaview</string>"))
    #expect(xml.contains("<string>/usr/local/bin/dejaview</string>"))
    #expect(xml.contains("<string>daemon</string>"))
    #expect(xml.contains("<key>RunAtLoad</key>"))
    #expect(xml.contains("<key>KeepAlive</key>"))
    #expect(xml.contains("/Users/x/Library/Logs/dejaview"))
}

@Test func plistKeepsStderrButNotAlwaysEmptyStdout() {
    // The daemon logs to dejaview.log, never stdout, so we don't create an
    // always-empty out.log. stderr is kept as a crash / failed-to-start net.
    let xml = LaunchAgentPlist.make(
        label: "com.emthree.dejaview",
        binaryPath: "/usr/local/bin/dejaview",
        logDirectory: "/Users/x/Library/Logs/dejaview")
    #expect(xml.contains("<key>StandardErrorPath</key>"))
    #expect(xml.contains("dejaview.err.log"))
    #expect(!xml.contains("<key>StandardOutPath</key>"))
    #expect(!xml.contains("dejaview.out.log"))
}

@Test func plistIsParseablePropertyList() throws {
    let xml = LaunchAgentPlist.make(
        label: "com.emthree.dejaview",
        binaryPath: "/usr/local/bin/dejaview",
        logDirectory: "/tmp/logs")
    let data = Data(xml.utf8)
    let obj = try PropertyListSerialization.propertyList(from: data, format: nil)
    let dict = try #require(obj as? [String: Any])
    #expect(dict["Label"] as? String == "com.emthree.dejaview")
    let args = try #require(dict["ProgramArguments"] as? [String])
    #expect(args == ["/usr/local/bin/dejaview", "daemon"])
}
