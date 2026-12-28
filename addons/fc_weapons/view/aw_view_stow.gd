extends RefCounted

## The one stowed pose every weapon passes through at deploy 0, so a switch hands over without a jump (each gun's draw keys are
## offsets from its own rest, 20-40 degrees apart). Near deploy 0 the gun and hand targets blend into it, in the view's frame;
## at [constant BAND] and above nothing changes.

## The deploy fraction below which the blend starts; it is whole at 0. The whole draw, so the hand-over is spread over every frame of it.
const BAND := 1.0
## The stowed gun in the view model's frame: low, right and rolled out of the frame, as the shared draw keys start.
const ORIGIN := Vector3(0.14, -0.62, -0.34)  # gs-sim 7eaf8082: the hand stays on the grip to the end of the holster
const DEGREES := Vector3(-35.0, -12.0, 50.0)
## The support hand on the stowed gun, in its unscaled frame (metres), and both hands' axes there.
const FORE := Vector3(0.0, 0.03, -0.2)
const GRIP_AXIS := Vector3(0.0, 1.0, 0.25)
const FORE_AXIS := Vector3(0.0, 1.0, -0.1)
## gs-sim's class for the stow and the hands' placement; it keeps nothing, so every view model shares one.
const NATIVE_CLASS := &"GSSimViewHands"

## Off, the scripts place the hands and the stow (a check compares the two).
static var native_enabled := true
static var _twin: Object = null
static var _twin_asked := false


## The shared native object, or null: gs-sim is absent, too old, or [member native_enabled] is off.
static func twin() -> Object:
	if not _twin_asked:
		_twin_asked = true
		_twin = ClassDB.instantiate(NATIVE_CLASS) if ClassDB.class_exists(NATIVE_CLASS) else null
	return _twin if native_enabled else null


## How much of the stow at [param deploy]: 1 at 0, easing to 0 at [constant BAND].
static func weight(deploy: float) -> float:
	if not is_finite(deploy):
		return 0.0
	return 1.0 - smoothstep(0.0, BAND, clampf(deploy, 0.0, 1.0))


## The hands frame's scale ([code]AwHandsFrame[/code], one per weapon) [param w] of the way to life size, so the arms
## stand in one frame at the swap too: each weapon's own scale moved the shoulders and the hands with it.
static func frame_scale(scale: float, w: float) -> float:
	if w <= 0.0 or not is_finite(scale) or scale <= 0.0:
		return scale
	return exp(lerpf(log(scale), 0.0, clampf(w, 0.0, 1.0)))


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
	if w <= 0.0:
		return animated_now
	var native := twin()
	if native != null:
		return native.stowed(animated_now, below, w)  # perf-lint: allow dynamic_call the optional library has no script type
	var gun := animated_now * below
	var scale := gun.basis.get_scale()
	var to := rigid(gun).interpolate_with(pose(), clampf(w, 0.0, 1.0))
	var placed := Transform3D(to.basis.orthonormalized() * Basis.from_scale(scale), to.origin)
	return placed * below.affine_inverse()
