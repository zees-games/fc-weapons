class_name AwShotTrace
extends RefCounted

## The presentation ray of a shot: AwShotFx.trace_ray. A character's movement capsule is wider than the zones its game
## hurts, and a client's world may hold no capsule for a remote player at all, so a game can decide where its bodies are
## ([code]body_trace[/code]); the ray then ignores [CharacterBody3D]s and the game's answer decides every body.

## Character bodies the ray passes through, looking for the world behind them, before it gives up.
const PASSES := 8


## Where the ray from [param eye] along [param dir] lands within [param reach] in [param space]: a dictionary with
## position, normal, collider and shape, or empty for a miss. [param body_trace] is [code]func(eye, dir, reach) ->
## Dictionary[/code] (position, normal, collider) for the nearest body the shot really hits within reach, or empty.
## Once per shot, not per frame.
static func ray(space: PhysicsDirectSpaceState3D, eye: Vector3, dir: Vector3, reach: float, mask: int,
		exclude: Array[RID], body_trace: Callable) -> Dictionary:
	var judged := body_trace.is_valid()
	var found := {}
	if space != null:
		var skip: Array[RID] = exclude
		for _pass in PASSES:
			var query := PhysicsRayQueryParameters3D.create(eye, eye + dir * reach, mask, skip)  # perf-lint: allow alloc one ray per shot
			query.collide_with_areas = false
			found = space.intersect_ray(query)
			var body := found.get("collider") as CharacterBody3D
			if found.is_empty() or not judged or body == null:
				break
			if skip == exclude:
				skip = exclude.duplicate()
			skip.append(body.get_rid())
			found = {}  # perf-lint: allow alloc only when a body was passed
	if not judged:
		return found
	var world_reach := eye.distance_to(found["position"]) if found.has("position") else reach
	var on_body: Dictionary = body_trace.call(eye, dir, world_reach)  # perf-lint: allow dynamic_call the game's answer, once per shot
	if not on_body.has("position"):
		return found
	return {  # perf-lint: allow alloc one result per shot
		"position": on_body["position"],
		"normal": on_body.get("normal", -dir),
		"collider": on_body.get("collider"),
		"shape": -1,
	}


## Whether a watcher's shot from [param from] along [param dir] comes at the [param viewer] (the drawing camera): passes it
## within [param clear] metres, ahead of the muzzle. Such a streak is drawn end-on, and seen from the eye it is a bar from the
## shooter's gun straight down the screen (FC judge: "vertical tracers to the floor"); the flash, report and hit still draw.
static func toward_viewer(from: Vector3, dir: Vector3, viewer: Vector3, clear: float) -> bool:
	if clear <= 0.0 or not viewer.is_finite() or dir.is_zero_approx():
		return false
	var d := dir.normalized()
	var along := (viewer - from).dot(d)
	return along > 0.0 and (viewer - from - d * along).length() < clear
