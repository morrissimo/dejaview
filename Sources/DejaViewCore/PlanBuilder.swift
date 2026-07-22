// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Computes the minimal ordered list of operations to turn `current` into `target`.
public enum PlanBuilder {
    public static func plan(from current: Arrangement, to target: Arrangement) -> Plan {
        // Op ordering rationale:
        // 1. unsetMirror — free panels from mirror constraints first; a mirrored panel
        //    cannot accept an independent mode or origin while sharing a master framebuffer.
        // 2. setMode — establish each panel's independent pixel resolution.
        // 3. setOrigin — position each panel in the global coordinate space.
        // 4. setMirror — attach mirrors after independent panels are fully configured;
        //    a mirrored panel adopts its master's framebuffer, so its own mode/origin
        //    are not independently meaningful and are intentionally skipped in steps 2–3.
        // 5. setMain — designate the main display last.
        var unsetMirrorOps: [DisplayOp] = []
        var modeOps: [DisplayOp] = []
        var originOps: [DisplayOp] = []
        var setMirrorOps: [DisplayOp] = []
        var mainOps: [DisplayOp] = []

        for desired in target.displays {
            let existing = current.state(for: desired.uuid)

            if let master = desired.mirrorOf {
                // Target is mirrored: it adopts the master's framebuffer.
                // setMode and setOrigin are not independently meaningful — skip them.
                // Only emit setMirror when the mirror relationship actually changed.
                if existing?.mirrorOf != desired.mirrorOf {
                    setMirrorOps.append(.setMirror(desired.uuid, of: master))
                }
            } else {
                // Target is extended (independent framebuffer).
                if existing?.mirrorOf != nil {
                    // Currently mirrored but target is extended: free it first so it can
                    // accept its own mode and origin.
                    unsetMirrorOps.append(.unsetMirror(desired.uuid))
                }
                if existing?.mode != desired.mode {
                    modeOps.append(.setMode(desired.uuid, desired.mode))
                }
                // The main display's origin is set by setMain (which places it at 0,0),
                // so don't also emit a setOrigin for it: that's redundant when the profile
                // is consistent, and conflicts inside the transaction if a profile
                // inconsistently flags a display as main with a non-zero origin.
                if !desired.isMain && existing?.origin != desired.origin {
                    originOps.append(.setOrigin(desired.uuid, desired.origin))
                }
            }

            if desired.isMain && existing?.isMain != true {
                mainOps.append(.setMain(desired.uuid))
            }
        }

        return Plan(ops: unsetMirrorOps + modeOps + originOps + setMirrorOps + mainOps)
    }
}
