extends RefCounted
## The reloads of a gun with several bores: `rear_tube` (a cluster of tubes, one rocket pushed into the back of each) and `cylinder` (a drum
## that turns each chamber to one gate, where its case comes out and its grenade goes in). Composes an aw_reload_sequence.gd.
## Gun metres, turned into Aim space by the anchors' `to_aim`. `bores`: each tube's mouth [x, y, z]; `drum`: turning node and axis [x, y].

## A palm's place up the round (metres of the part) while it is carried, and at the end of the push, when only its tail is outside.
const ReloadNative := preload("aw_reload_native.gd")
const HOLD_ROCKET := Vector2(0.10, -0.01)
## A grenade is held by its base: a palm further up it covered all but a sliver of it.
const HOLD_GRENADE := Vector2.ZERO
const ROCKET_LONG := 0.433
const GRENADE_LONG := 0.10
## A round lines up with its bore this far behind it (metres): the cluster has a frame behind its tubes the nose must be clear of.
const CLEAR_ROCKET := 0.155
const CLEAR_GRENADE := 0.02
## Where a round is held up before it lines up, from there (metres): to the support side and under.
const PRESENT := Vector3(-0.09, -0.08, 0.03)
## A grenade is shown above the hand that brings it: below the line-up, the forearm stands between it and the eye.
const PRESENT_GRENADE := Vector3(-0.09, 0.07, 0.0)
## The parts of one round's share: fetched, shown, lined up, still, slid in, let go.
const SHARES: Array[float] = [0.34, 0.20, 0.10, 0.05, 0.21, 0.10]
## A carried grenade stands nose up out of the fingers, leaning in, and turns to the bore as it arrives: end on, the hand
## covered the whole of it.
const CARRIED := Vector3(-20.0, 0.0, -35.0)
const NOSE_FIRST := Vector3(-90.0, 0.0, 0.0)
const STEP := 60.0
## A cluster tube's bore radius, and how far past its mouth the dark disc of an empty one lies (metres; negative is inside).
const TUBE_BORE := 0.0305
const BORE_LIFT := -0.0015


static func rear_tube(seq: RefCounted, count: int, left: int) -> void:
	GSSimRigHooks.reload_rear_tube(seq, count, left)


static func cylinder(seq: RefCounted, eject: int, count: int) -> void:
	GSSimRigHooks.reload_cylinder(seq, eject, count)


static func _aim(seq: RefCounted) -> Transform3D:
	return seq._anchors.get(&"to_aim", Transform3D.IDENTITY)


## How far the drum has turned at [param f], in degrees.
static func drum_angle(seq: RefCounted, f: float) -> float:
	var reload := seq as ReloadNative
	return reload.frame(f)[ReloadNative.DRUM] if reload != null else 0.0


## A point [param at] of the gun, on chamber [param k] as the drum stands at [param f], in Aim space (the point itself without a drum).
static func on_drum(seq: RefCounted, at: Vector3, k: int, f: float) -> Vector3:
	var drum: Dictionary = seq._spec.get("drum", {})
	if drum.has("axis"):
		var pivot := Vector3(float(drum.axis[0]), float(drum.axis[1]), at.z)
		at = pivot + Basis(Vector3.BACK, deg_to_rad(drum_angle(seq, f) - STEP * k)) * (at - pivot)
	return _aim(seq) * at


static var _step: Object = GSNativeHooks.make(&"GSSimViewReloadStep", "a drum does not turn in a reload")

## Turns [param node], at rest [param rest] in the gun, [param degrees] as the row's [param drum] says: about `axis` [x, y] along the
## bore, or for barrels that break open about `hinge` [y, z] across the gun, muzzle up.
static func turn(node: Node3D, rest: Transform3D, drum: Dictionary, degrees: float) -> void:
	if _step != null:
		_step.call(&"turn_drum", node, rest, drum, degrees)  # perf-lint: allow dynamic_call one native call does the whole step
