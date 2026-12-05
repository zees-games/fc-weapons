class_name AwReadyHold
extends RefCounted

## The hold a one-handed blade rests in, so it is not a prototype's stick held straight up: the point tipped forward and
## in, the wrist rolled a little, and a livelier idle than a gun's (a hand with only a knife in it is never dead still).
## Added to the pose by [AwWeaponPose] through its tunables, weighted by an eased draw, so drawing, sprinting and aiming
## blend into and out of it and nothing snaps. Guns and throwables are left where their rows put them.

## How quickly the hold is taken up after a draw, per second.
const EASE_RATE := 3.0

## The blade's hold: metres, then degrees (pitch, yaw, roll), and the idle breath's size against a gun's.
const MELEE_OFFSET := Vector3(0.01, 0.02, -0.03)
const MELEE_ROTATION := Vector3(-16.0, -9.0, 8.0)
const MELEE_BREATH := 3.0


## Sets [param tunables]' ready hold for a weapon of [param pose] (zero and 1 for every pose but a blade's).
static func apply(tunables: AwWeaponPoseTunables, pose: StringName) -> void:
	var blade := pose == &"melee"
	tunables.ready_offset = MELEE_OFFSET if blade else Vector3.ZERO
	tunables.ready_rotation = MELEE_ROTATION if blade else Vector3.ZERO
	tunables.ready_breath = MELEE_BREATH if blade else 1.0
