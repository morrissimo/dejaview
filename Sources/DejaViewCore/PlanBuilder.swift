import Foundation

/// Computes the minimal ordered list of operations to turn `current` into `target`.
public enum PlanBuilder {
    public static func plan(from current: Arrangement, to target: Arrangement) -> Plan {
        var modeOps: [DisplayOp] = []
        var mirrorOps: [DisplayOp] = []
        var originOps: [DisplayOp] = []
        var mainOps: [DisplayOp] = []

        for desired in target.displays {
            let existing = current.state(for: desired.uuid)

            if existing?.mode != desired.mode {
                modeOps.append(.setMode(desired.uuid, desired.mode))
            }

            if existing?.mirrorOf != desired.mirrorOf {
                if let master = desired.mirrorOf {
                    mirrorOps.append(.setMirror(desired.uuid, of: master))
                } else {
                    mirrorOps.append(.unsetMirror(desired.uuid))
                }
            }

            if existing?.origin != desired.origin {
                originOps.append(.setOrigin(desired.uuid, desired.origin))
            }

            if desired.isMain && existing?.isMain != true {
                mainOps.append(.setMain(desired.uuid))
            }
        }

        return Plan(ops: modeOps + mirrorOps + originOps + mainOps)
    }
}
