extends RefCounted

## The one stowed pose every weapon passes through at deploy 0, so a switch hands over without a jump (each gun's draw keys are
## offsets from its own rest, 20-40 degrees apart). Near deploy 0 the gun and hand targets blend into it, in the view's frame;
## at [constant BAND] and above nothing changes.

## The deploy fraction below which the blend starts; it is whole at 0. The whole draw, so the hand-over is spread over every frame of it.
const BAND := 1.0
## The stowed gun in the view model's frame: low, right and rolled out of the frame, as the shared draw keys start.
const ORIGIN := Vector3(0.14, -0.62, -0.34)  # gs-sim 7eaf8082: the hand stays on the grip to the end of the holster
const DEGREES := Vector3(-35.0, -12.0, 50.0)
## gs-sim's class for the stow and the hands' placement; it keeps nothing, so every view model shares one.
const NATIVE_CLASS := &"GSSimViewHands"

## The shared native object, or null without gs-sim: then the hands and the gun stay where the draw keys put them.
static var native: Object = ClassDB.instantiate(NATIVE_CLASS) if ClassDB.class_exists(NATIVE_CLASS) else null


## How much of the stow at [param deploy]: 1 at 0, easing to 0 at [constant BAND].
static func weight(deploy: float) -> float:
	return native.stow_weight(deploy) if native != null else 0.0  # perf-lint: allow dynamic_call the optional library has no script type


# hot-script: rules built once per model or sound. Per-tick work here: WRITE IT IN RUST.
static func pose() -> Transform3D:
	var r := DEGREES * (PI / 180.0)
	return Transform3D(Basis.from_euler(r), ORIGIN)


## The rigid part (turn and place, no scale) of [param t].
static func rigid(t: Transform3D) -> Transform3D:
	return Transform3D(t.basis.orthonormalized(), t.origin)


## The Animated node's transform that carries the gun ([param animated] * [param below], below being the aim, holder and
## model) [param w] of the way to [method pose], keeping its scale.
# native-twin: GSSimViewHands.stowed
static func animated(animated_now: Transform3D, below: Transform3D, w: float) -> Transform3D:
	if w <= 0.0 or native == null:
		return animated_now
	return native.stowed(animated_now, below, w)  # perf-lint: allow dynamic_call the optional library has no script type
