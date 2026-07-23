// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Builds the launchd property list that runs `dejaview daemon` at login and
/// keeps it alive. Returned as a string so it is trivially unit-testable.
public enum LaunchAgentPlist {
    public static func make(label: String, binaryPath: String, logDirectory: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(label)</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(binaryPath)</string>
                <string>daemon</string>
            </array>
            <key>RunAtLoad</key>
            <true/>
            <key>KeepAlive</key>
            <true/>
            <!-- No StandardOutPath: the daemon logs to dejaview.log, never stdout, so
                 redirecting stdout only ever produced an always-empty out.log. stderr
                 is kept as a net for a crash or a failed-to-start error. -->
            <key>StandardErrorPath</key>
            <string>\(logDirectory)/dejaview.err.log</string>
        </dict>
        </plist>
        """
    }
}
