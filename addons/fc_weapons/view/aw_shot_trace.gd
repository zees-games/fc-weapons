class_name AwShotTrace
extends RefCounted

## What a watcher is shown of a shot. The ray itself is AwShotFx.trace_ray (GameSpice Sim).

## Whether a watcher's shot from [param from] along [param dir] comes at the [param viewer] (the drawing camera): passes it
## within [param clear] metres, ahead of the muzzle. Such a streak is drawn end-on, and seen from the eye it is a bar from the
## shooter's gun straight down the screen (FC judge: "vertical tracers to the floor"); the flash, report and hit still draw.
static func toward_viewer(from: Vector3, dir: Vector3, viewer: Vector3, clear: float) -> bool:
	if clear <= 0.0 or not viewer.is_finite() or dir.is_zero_approx():
		return false
	var d := dir.normalized()
	var along := (viewer - from).dot(d)
	return along > 0.0 and (viewer - from - d * along).length() < clear
