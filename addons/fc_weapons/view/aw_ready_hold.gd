class_name AwReadyHold
extends RefCounted

## The hold a one-handed blade rests in (not a stick held upright): point tipped forward and in, wrist rolled, livelier idle.
## [AwWeaponPose] adds it through its tunables, weighted by an eased draw, so draw, sprint and aim blend without snapping.
## Guns and throwables stay where their rows put them.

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
