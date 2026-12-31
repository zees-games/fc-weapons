extends "aw_weapon_pose_internals.gd"

## [AwWeaponPose]'s way into gs-sim's [code]GSSimWeaponPose[/code], which does all the pose's maths: the fields here
## stay the truth, and [code]GSSimPoseFrame[/code] reads and writes them. Without the library the gun is held still.

static var _frame: RefCounted = GSNativeHooks.make(&"GSSimPoseFrame", "the first-person gun is held still")
## This pose's native half; made by GSSimPoseFrame when first asked. It holds only the tunables and the key tables.
var _native: RefCounted = null
## What the twin was last given: the tunables and their revision, and the key tables by identity.
var _sent_tunables: RefCounted = null
var _sent_revision := -1
var _sent_keys: Array = [[], [], [], [], [], []]  # perf-lint: allow untyped_array key tables, compared by identity
