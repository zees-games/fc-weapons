extends RefCounted

## The one stowed pose every weapon passes through at deploy 0, so a switch hands over without a jump.
## Each gun's draw and holster keys are offsets from its own rest, so at deploy 0 two guns sat as far apart as
## their rests (20 to 40 degrees of turn, and the hands with them) and the swap frame popped. Near deploy 0 the gun,
## and the hands' targets on it, are blended into this one pose in the view's frame; at [constant BAND] and above
## nothing changes.

## The deploy fraction below which the blend starts; it is whole at 0. The whole draw, so the hand-over is spread over every frame of it.
const BAND := 1.0
## The stowed gun in the view model's frame: low, right and rolled out of the frame, as the shared draw keys start.
const ORIGIN := Vector3(0.14, -0.42, -0.34)
const DEGREES := Vector3(-35.0, -12.0, 50.0)
## The support hand on the stowed gun, in its unscaled frame (metres), and both hands' axes there.
const FORE := Vector3(0.0, 0.03, -0.2)
const GRIP_AXIS := Vector3(0.0, 1.0, 0.25)
const FORE_AXIS := Vector3(0.0, 1.0, -0.1)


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
static func animated(animated_now: Transform3D, below: Transform3D, w: float) -> Transform3D:
	if w <= 0.0:
		return animated_now
	var gun := animated_now * below
	var scale := gun.basis.get_scale()
	var to := rigid(gun).interpolate_with(pose(), clampf(w, 0.0, 1.0))
	var placed := Transform3D(to.basis.orthonormalized() * Basis.from_scale(scale), to.origin)
	return placed * below.affine_inverse()
