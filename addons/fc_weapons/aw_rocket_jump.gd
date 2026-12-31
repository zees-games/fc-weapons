class_name AwRocketJump
extends RefCounted

## The Rocketjump warhead: a weaker missile whose blast throws its own shooter.
## When a blast reaches the one who fired it, the server asks [method launch_velocity] for their new velocity.
## Like the classic rocket jump: shoot at your feet as you jump, the blast adds speed away from it, bent toward where you jump, stronger in the air than on the floor, weaker the farther the body is from the blast.

## The def param the warhead sets.
const PARAM := &"rocketjump"
const ID := &"rocketjump"


## The shooter's velocity after their own blast at [param blast_at]. [param center] is the middle of their body,
## [param move_dir] their move input (only its flat part counts), [param on_floor] whether they stood on the floor.
## Unchanged for a body outside the blast or a plain missile while `sv_rocket_plain_jump_scale` is 0.
# native-twin: GSSimRocketJump.launch_velocity
static func launch_velocity(def: GSWeaponDef, rules: AwRocketRules, velocity: Vector3, center: Vector3, blast_at: Vector3, on_floor: bool, move_dir: Vector3) -> Vector3:
	return ClassDB.class_call_static(&"GSSimRocketJump", &"launch_velocity", def, rules, velocity, center, blast_at, on_floor, move_dir)
