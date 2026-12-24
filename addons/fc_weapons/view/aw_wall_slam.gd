class_name AwWallSlam
extends RefCounted

## The view model against a wall: a spring that settles on how far the gun's real reach is inside the surface, pushed back
## by approach speed and nudged up or sideways by a slow, angled approach. Presentation only; a shot still leaves the eye.

const MAX_TILT_DEG := 20.0
## The most the gun is pulled back toward the eye (view-space metres): more puts it behind the lens, which draws crossed forearms and no gun.
const MAX_BACK := 0.3
## Pitch up per metre of depth, before the cvar multiplier.
const TILT_DEG_PER_M := 120.0
## Approach speed (m/s) at which the response is all push-back and no nudge.
const FAST_SPEED := 5.0
## A floor-like surface this near below the eye (metres) is a step, crate or stair the gun can run into, so it counts at any look angle; the floor underfoot is further than any gun reaches.
const FLOOR_NEAR := 0.8
## How fast (per second) the approach speed the response reads follows the body's: a body stopped by what it ran into
## drops to 0 m/s in one tick, which swapped push-back for the upward nudge in one frame (fc-sprint-exit-pop-1).
const CLOSING_RATE := 10.0

## Strafe speed (m/s, view space, right positive) of the last frame: a sideways approach shoves the gun round the wall.
var lateral: float = 0.0
## Smoothed depth in metres (0 in open air).
var amount: float = 0.0
var velocity: float = 0.0
## Surface normal in view space of the last hit, and how squarely the gun faces it (1 head-on).
var normal_local := Vector3.ZERO
var facing: float = 1.0
var closing: float = 0.0
var _closing_target: float = 0.0
var _lateral_target: float = 0.0
## Eased lean: x is positive when the barrel turns left, y positive when it tips up; each is -1 to 1 (0,1 until set_lean is called).
var lean := Vector2(0.0, 1.0)
var _lean_target := Vector2(0.0, 1.0)
var _lean_gain: float = 1.0


## Metres the muzzle at [param reach] from the eye is past a surface at [param hit_distance] (INF for none).
static func obstruction(reach: float, hit_distance: float, margin: float = 0.03, cap: float = 0.34) -> float:
	if not is_finite(hit_distance) or not is_finite(reach):
		return 0.0
	return clampf(reach + margin - hit_distance, 0.0, cap)


## The drawn gun is [param view_scale] times life size: the reach that counts is the muzzle distance over it, times [code]wall_reach[/code].
static func reach_of(muzzle_distance: float, view_scale: float, reach_share: float) -> float:
	return muzzle_distance / maxf(view_scale, 0.1) * maxf(reach_share, 0.0)


## Spring toward [param target] (damped, frame-rate independent via sub-steps).
# native-twin: GSSimGunSpring.settle
func step(target: float, delta: float, stiffness: float = 160.0, damping: float = 20.0, lean_rate: float = 10.0) -> void:
	lean = lean.lerp(_lean_target, 1.0 - exp(-maxf(lean_rate, 0.0) * clampf(delta, 0.0, 0.25)))
	var follow := 1.0 - exp(-CLOSING_RATE * clampf(delta, 0.0, 0.25))
	closing = lerpf(closing, _closing_target, follow)
	lateral = lerpf(lateral, _lateral_target, follow)
	var left := clampf(delta, 0.0, 0.25)
	while left > 0.0:
		var h := minf(left, 1.0 / 120.0)
		velocity += (stiffness * (target - amount) - damping * velocity) * h
		amount += velocity * h
		left -= h
	if amount < 0.0:
		amount = 0.0
		velocity = maxf(velocity, 0.0)
	if target == 0.0 and amount < 0.0005 and absf(velocity) < 0.005:
		amount = 0.0
		velocity = 0.0


## Which way the gun is shoved, from four probe depths ([param sides]: up, down, left, right) and the muzzle against
## the crosshair ([param gun]). Low contact tips the barrel up, high dips it; even contact aims at the crosshair. [param gain] 0: no lean.
# native-twin: GSSimGunSpring.settle
func set_lean(sides: Dictionary, gun: Vector2, gain: float = 1.0) -> void:
	var up: float = sides.get("up", 0.0)
	var down: float = sides.get("down", 0.0)
	var l: float = sides.get("left", 0.0)
	var r: float = sides.get("right", 0.0)
	var vsum := up + down
	var hsum := l + r
	var v := (down - up) / vsum if vsum > 0.002 else 0.0
	var h := (r - l) / hsum if hsum > 0.002 else 0.0
	var base_v := 0.3 + clampf(-gun.y / 0.15, -1.0, 1.0) * 0.6
	var base_h := clampf(gun.x / 0.15, -1.0, 1.0) * 0.5
	_lean_target = Vector2(clampf(h + base_h, -1.0, 1.0), clampf(v + base_v, -1.0, 1.0))
	_lean_gain = maxf(gain, 0.0)


## Probes from [param host]'s camera toward the muzzle and forward, [param reach] long. Floors and ceilings are skipped
## unless the view looks down (or up) past [param floor_look] degrees. Returns `{depth, normal}` (normal in view space).
static func probe(host: Node3D, reach: float, mask: int, ignore_characters: bool, exclude: Array[RID],
		muzzle_dir: Vector3, margin: float, cap: float, floor_look: float, spread: float = 0.0, cast_radius: float = 0.0) -> Dictionary:
	var camera := host.get_parent() as Node3D
	var cam: Node3D = camera if camera != null else host
	var space := host.get_world_3d().direct_space_state if host.get_world_3d() != null else null
	return probe_from(space, cam.global_transform, reach, mask, ignore_characters, exclude, muzzle_dir, margin, cap, floor_look, spread, cast_radius)


## gs-sim's [code]GSSimGunWall[/code] where the library has it, for [method probe_row], [method barrel_turn] and the view model's
## world share; off, or without it, the script probes do.
static var native_probe := true
static var _prober: RefCounted = null
static var _prober_asked := false
## [method barrel_turn]'s numbers for the native call, reused.
static var _barrel_pose := PackedFloat64Array([1.0, 1.0, 1.0, 0.0, 0.0])


## Off, the script works the spring (a check compares the two).
static var native_spring := true
static var _spring: Object = null
static var _spring_asked := false
## The probe's row for open air: depth, normal, and the four sides' depths.
const NO_HIT: PackedFloat64Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

var _row := PackedFloat64Array()


## The native spring, looked for once; null when off or not there.
# hot-script: looks the native class up once, then returns the kept object
static func spring() -> Object:
	if not _spring_asked:
		_spring_asked = true
		_spring = ClassDB.instantiate(&"GSSimGunSpring") if ClassDB.class_exists(&"GSSimGunSpring") else null
	return _spring if native_spring else null


## The spring's state as the row GSSimGunSpring reads; [method unpack] is its inverse.
# hot-script: packs the fields the native spring reads
func packed() -> PackedFloat64Array:
	if _row.size() != 15:
		_row.resize(15)
	_row[0] = lateral
	_row[1] = amount
	_row[2] = velocity
	_row[3] = normal_local.x
	_row[4] = normal_local.y
	_row[5] = normal_local.z
	_row[6] = facing
	_row[7] = closing
	_row[8] = _closing_target
	_row[9] = _lateral_target
	_row[10] = lean.x
	_row[11] = lean.y
	_row[12] = _lean_target.x
	_row[13] = _lean_target.y
	_row[14] = _lean_gain
	return _row


# hot-script: stores the native spring's answer in the script's fields
func unpack(row: PackedFloat64Array) -> void:
	if row.size() != 15:
		return
	lateral = row[0]
	amount = row[1]
	velocity = row[2]
	normal_local = Vector3(row[3], row[4], row[5])
	facing = row[6]
	closing = row[7]
	_closing_target = row[8]
	_lateral_target = row[9]
	lean = Vector2(row[10], row[11])
	_lean_target = Vector2(row[12], row[13])
	_lean_gain = row[14]


## The native prober, looked for once; null when off or not there.
# hot-script: looks the native class up once, then returns the kept object
static func prober() -> RefCounted:
	if not _prober_asked:
		_prober_asked = true
		if ClassDB.class_exists(&"GSSimGunWall"):
			_prober = ClassDB.instantiate(&"GSSimGunWall")
	return _prober if native_probe else null


## [method probe] with the gun's `wall_*` numbers in [param w], in one native call where it can.
# native-twin: GSSimGunWall.probe
static func probe_row(host: Node3D, reach: float, mask: int, ignore_characters: bool, exclude: Array[RID],  # perf-lint: allow untyped_array probe()'s own shape, mixed values
		muzzle_dir: Vector3, w: Dictionary, spread: float) -> Dictionary:
	var native := prober()
	var world := host.get_world_3d()  # perf-lint: allow singleton_lookup once a frame, as probe() does; the host may change world
	if native == null or world == null:
		return probe(host, reach, mask, ignore_characters, exclude, muzzle_dir, w["margin"], w["max"], w["floor_look"], spread, w["cast"])
	var camera := host.get_parent() as Node3D
	var cam: Node3D = camera if camera != null else host
	var space := world.direct_space_state  # perf-lint: allow singleton_lookup only valid this frame
	var n: PackedFloat64Array = native.probe(space, cam.global_transform, reach, mask, ignore_characters, exclude,
		muzzle_dir, w, spread, bound_first)
	return {"depth": n[0], "normal": Vector3(n[1], n[2], n[3]), "sides": {"up": n[4], "down": n[5], "left": n[6], "right": n[7]}}  # perf-lint: allow alloc the answer probe() gives, once a frame


## [method probe] from an eye transform and a physics space, so a server with no view model asks the same question.
static func probe_from(space: PhysicsDirectSpaceState3D, eye: Transform3D, reach: float, mask: int, ignore_characters: bool, exclude: Array[RID],
		muzzle_dir: Vector3, margin: float, cap: float, floor_look: float, spread: float = 0.0, cast_radius: float = 0.0) -> Dictionary:
	var out := {"depth": 0.0, "normal": Vector3.ZERO, "sides": {"up": 0.0, "down": 0.0, "left": 0.0, "right": 0.0}}
	if space == null or reach <= 0.01:
		return out
	var from := eye.origin
	var forward: Vector3 = -eye.basis.z.normalized()
	var pitch_down := rad_to_deg(asin(clampf(-forward.y, -1.0, 1.0)))
	var best := INF
	var best_normal := Vector3.ZERO
	for dir: Vector3 in [muzzle_dir, forward]:
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * (reach + margin), mask, exclude)  # the query copies the list
		query.collide_with_areas = false
		for _hop in range(8):
			var found := space.intersect_ray(query)
			if found.is_empty():
				break
			if ignore_characters and found["collider"] is CharacterBody3D:
				# Exclusions are assigned whole: query.exclude hands back a copy, so appending to it excluded nothing.
				var skip: Array[RID] = query.exclude
				skip.append(found["rid"])
				query.exclude = skip
				continue
			var n: Vector3 = found["normal"]
			if _ignored_surface(n, found["position"].y - from.y, pitch_down, floor_look):
				break
			var d := from.distance_to(found["position"])
			if d < best:
				best = d
				best_normal = n
			break
	if cast_radius > 0.001:
		var swept := _sweep(space, from, muzzle_dir, reach + margin, cast_radius, mask, exclude, ignore_characters)
		if swept["distance"] < best:
			best = swept["distance"]
			var sn: Vector3 = swept["normal"]
			if sn != Vector3.ZERO and not _ignored_surface(sn, swept["height"], pitch_down, floor_look):
				best_normal = sn
			elif best_normal == Vector3.ZERO:
				best = INF
	out["depth"] = obstruction(reach, best, margin, cap)
	if spread > 0.0:
		out["sides"] = probe_sides(space, eye, reach, mask, ignore_characters, exclude, muzzle_dir, margin, cap, floor_look, spread)
	out["normal"] = eye.basis.inverse() * best_normal
	return out


## How far each of four rays beside the muzzle (up, down, left, right, [param spread] apart) is obstructed, for the lean.
## Split from [method probe_from] so [method barrel_turn] can skip these four rays when the gun meets nothing, its common case.
static func probe_sides(space: PhysicsDirectSpaceState3D, eye: Transform3D, reach: float, mask: int, ignore_characters: bool, exclude: Array[RID],
		muzzle_dir: Vector3, margin: float, cap: float, floor_look: float, spread: float) -> Dictionary:
	var from := eye.origin
	var forward: Vector3 = -eye.basis.z.normalized()
	var pitch_down := rad_to_deg(asin(clampf(-forward.y, -1.0, 1.0)))
	var cb := eye.basis
	var offsets := {"up": cb.y, "down": -cb.y, "left": -cb.x, "right": cb.x}
	var sides := {"up": 0.0, "down": 0.0, "left": 0.0, "right": 0.0}
	for key: String in offsets:
		var dir: Vector3 = (muzzle_dir * reach + (offsets[key] as Vector3) * spread).normalized()
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * (reach + margin), mask, exclude)  # the query copies the list
		q.collide_with_areas = false
		var d := INF
		for _hop in range(8):
			var f := space.intersect_ray(q)
			if f.is_empty():
				break
			if ignore_characters and f["collider"] is CharacterBody3D:
				var skip: Array[RID] = q.exclude
				skip.append(f["rid"])
				q.exclude = skip
				continue
			var fn: Vector3 = f["normal"]
			if _ignored_surface(fn, f["position"].y - from.y, pitch_down, floor_look):
				break
			d = from.distance_to(f["position"])
			break
		var along := dir.dot(forward)
		sides[key] = obstruction(reach * along, d * along, margin, cap)
	return sides


## True for a floor or ceiling the gun is not meant to react to: the ground underfoot while looking level, the ceiling overhead. [param rise] is the surface's height above the eye; a floor-like surface within [constant FLOOR_NEAR] below it always counts.
static func _ignored_surface(n: Vector3, rise: float, pitch_down: float, floor_look: float) -> bool:
	if n.y > 0.7:
		return pitch_down < floor_look and rise < -FLOOR_NEAR
	return n.y < -0.7 and -pitch_down < floor_look


static var _sweep_sphere: SphereShape3D
static var _sweep_q: PhysicsShapeQueryParameters3D
static var _sweep_probe: PhysicsShapeQueryParameters3D


## A sphere of [param radius] swept from [param from] along [param dir]: `{distance, normal}` to the surface it stops against
## (INF and zero for none). The gun has thickness, so a wall its tip would miss by a hair still catches its body.
static func _sweep(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, length: float, radius: float, mask: int,
		exclude: Array[RID], ignore_characters: bool) -> Dictionary:
	var out := {"distance": INF, "normal": Vector3.ZERO, "height": 0.0}
	# One shape and two queries for every call: a new SphereShape3D is a physics server shape made and freed per tick per shooter.
	if _sweep_q == null:
		_sweep_sphere = SphereShape3D.new()
		_sweep_q = PhysicsShapeQueryParameters3D.new()
		_sweep_q.shape = _sweep_sphere
		_sweep_q.collide_with_areas = false
		_sweep_probe = PhysicsShapeQueryParameters3D.new()
		_sweep_probe.shape = _sweep_sphere
		_sweep_probe.collide_with_areas = false
	if _sweep_sphere.radius != radius:
		_sweep_sphere.radius = radius
	var q := _sweep_q
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.motion = dir * maxf(length - radius, 0.0)
	q.collision_mask = mask
	q.exclude = exclude  # the setter copies it into the query
	for _hop in range(4):
		var fractions := space.cast_motion(q)
		if fractions.size() < 2 or fractions[0] >= 1.0:
			return out
		var at := from + q.motion * fractions[1]
		var probe_q := _sweep_probe
		probe_q.transform = Transform3D(Basis.IDENTITY, at)
		probe_q.collision_mask = mask
		probe_q.exclude = q.exclude
		var rest := space.get_rest_info(probe_q)
		if ignore_characters and not rest.is_empty():
			var body := instance_from_id(int(rest.get("collider_id", 0)))  # perf-lint: allow dynamic_call Dictionary.get (rest info)
			if body is CharacterBody3D:
				# Exclusions are assigned whole: q.exclude hands back a copy, so appending to it excluded nothing.
				var skip: Array[RID] = q.exclude
				skip.append(rest["rid"])
				q.exclude = skip
				continue
		out["distance"] = (q.motion * fractions[0]).length() + radius
		out["height"] = at.y - from.y
		if not rest.is_empty():
			out["normal"] = rest["normal"]
		return out
	return out


## Fills [member facing] and the response from the probe's normal, the approach [param speed] and the look direction.
# native-twin: GSSimGunSpring.settle
func aim_at(normal: Vector3, speed: float, strafe: float = 0.0) -> void:
	_lateral_target = strafe
	normal_local = normal
	facing = clampf(normal.z, 0.0, 1.0) if normal != Vector3.ZERO else 1.0
	_closing_target = speed * facing


## The pose offset: back by the depth (more when approaching fast), nudged up and sideways when slow or angled, pitched up.
## [param guard] (0 to 1) fades everything out while aiming down sights so the gun stays on the sight line.
# native-twin: GSSimGunSpring.carry
func offset(retract_scale: float, tilt_scale: float, push: float = 1.0, nudge: float = 0.6, guard: float = 0.0, impulse: float = 1.0, lens_share: float = 1.0) -> Transform3D:
	var keep := 1.0 - clampf(guard, 0.0, 1.0)
	var fast := clampf(closing / FAST_SPEED, 0.0, 1.0)
	var depth := amount * maxf(retract_scale, 0.0) * keep
	var back := minf(depth * push * lerpf(0.7, 1.4, fast), MAX_BACK)
	var gain := _lean_gain
	var tip := 1.0 + (lean.y - 1.0) * gain
	var turn := lean.x * gain
	var up := depth * nudge * (1.0 - fast) * 0.5 * tip
	var shove := clampf(lateral / FAST_SPEED, -1.0, 1.0) * clampf(impulse, 0.0, 4.0)
	var side := -signf(normal_local.x) * depth * nudge * (1.0 - facing) * 0.8 - turn * depth * nudge * 0.5 - shove * depth * 0.3
	var pitch := clampf(deg_to_rad(depth * TILT_DEG_PER_M * maxf(tilt_scale, 0.0) * lerpf(1.0, 0.5, fast) * tip), -deg_to_rad(MAX_TILT_DEG), deg_to_rad(MAX_TILT_DEG))
	var yaw := clampf(deg_to_rad(depth * TILT_DEG_PER_M * maxf(tilt_scale, 0.0) * 0.5 * (turn + shove * 0.6)), -deg_to_rad(MAX_TILT_DEG), deg_to_rad(MAX_TILT_DEG))
	# Under a magnifying hands lens the sideways and upward move and the tip are kept to their authored place on screen.
	return Transform3D(Basis(Vector3.UP, AwWeaponPose.lens_turn(yaw, lens_share)) * Basis(Vector3.RIGHT, AwWeaponPose.lens_turn(pitch, lens_share)),
		Vector3(side * lens_share, up * lens_share, back))


func reset() -> void:
	amount = 0.0
	velocity = 0.0
	facing = 1.0
	closing = 0.0
	lateral = 0.0
	_closing_target = 0.0
	_lateral_target = 0.0
	lean = Vector2(0.0, 1.0)
	_lean_target = lean
	_lean_gain = 1.0
	normal_local = Vector3.ZERO


## On (FC's cvar fc_wall_bound): [method barrel_turn] first asks one sphere over everything its probes could touch and answers the common open-air case
## with no rays or sweep (the same answer: a probe's hit lies inside the sphere). Off: every probe runs.
static var bound_first: bool = true
## Metres added round the probes' reach: a sphere a little too big only costs the full probe.
const BOUND_SLACK := 0.1
## The most bodies the sphere lists; a full list may have dropped one, so it counts as not clear.
const BOUND_MAX := 8
static var _bound_sphere: SphereShape3D
static var _bound_q: PhysicsShapeQueryParameters3D


## True when nothing but (with [param ignore_characters]) a character body is within [param radius] of [param from]: no probe can hit.
static func _open_air(space: PhysicsDirectSpaceState3D, from: Vector3, radius: float, mask: int, ignore_characters: bool, exclude: Array[RID]) -> bool:
	if _bound_q == null:
		_bound_sphere = SphereShape3D.new()  # perf-lint: allow alloc made once, then reused
		_bound_q = PhysicsShapeQueryParameters3D.new()  # perf-lint: allow alloc made once, then reused
		_bound_q.shape = _bound_sphere
		_bound_q.collide_with_areas = false
	if _bound_sphere.radius != radius:
		_bound_sphere.radius = radius
	var q := _bound_q
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.collision_mask = mask
	q.exclude = exclude  # the setter copies it into the query
	var hits := space.intersect_shape(q, BOUND_MAX)
	if hits.size() >= BOUND_MAX:
		return false
	if not ignore_characters:
		return hits.is_empty()
	for hit: Dictionary in hits:
		if not (hit["collider"] is CharacterBody3D):
			return false
	return true


## Where the barrel points against a wall, as a pure function of the carrier's own state: the rotation (view space, applied to the forward axis) the settled spring would hold.
## The shot and the picture share [method probe_from], [method set_lean] and [method offset], so a server with no view model gets the answer the client draws.
## [param muzzle] is the muzzle at hip in view space, [param aim] the fraction aimed (the push fades with it), [param w] the gun's `wall_*` numbers.
# native-twin: GSSimGunWall.barrel_turn
static func barrel_turn(space: PhysicsDirectSpaceState3D, eye: Transform3D, muzzle: Vector3, view_scale: float, w: Dictionary,
		retract_scale: float, tilt_scale: float, speed: float, aim: float, mask: int, ignore_characters: bool, exclude: Array[RID], strafe: float = 0.0) -> Basis:
	var dist := muzzle.length()
	if space == null or dist < 0.01 or retract_scale <= 0.0:
		return Basis.IDENTITY
	var native := prober()
	if native != null:
		_barrel_pose[0] = view_scale
		_barrel_pose[1] = retract_scale
		_barrel_pose[2] = tilt_scale
		_barrel_pose[3] = speed
		_barrel_pose[4] = aim
		return native.barrel_turn(space, eye, muzzle, w, _barrel_pose, mask, ignore_characters, exclude, bound_first)
	var to_muzzle: Vector3 = eye.basis * muzzle
	var reach := reach_of(dist, view_scale, w["reach"])
	# Rays run reach + margin from the eye; the sweep's sphere ends no further than that or its own radius.
	if bound_first and reach > 0.01 and _open_air(space, eye.origin, maxf(reach + float(w["margin"]), float(w["cast"])) + BOUND_SLACK,
			mask, ignore_characters, exclude):
		return Basis.IDENTITY
	# The side rays only shape the lean of a gun already touching something: probed after the depth, not with it.
	var hit := probe_from(space, eye, reach, mask, ignore_characters, exclude, to_muzzle / dist, w["margin"], w["max"],
		w["floor_look"], 0.0, w["cast"])
	var depth: float = hit["depth"]
	if depth <= 0.0:
		return Basis.IDENTITY
	var spread: float = w["spread"] / maxf(view_scale, 0.1)
	if spread > 0.0:
		hit["sides"] = probe_sides(space, eye, reach, mask, ignore_characters, exclude, to_muzzle / dist, w["margin"], w["max"], w["floor_look"], spread)
	var slam := AwWallSlam.new()
	slam.amount = minf(depth + clampf(speed * 0.012, 0.0, 0.1) * w["impulse"], w["max"])
	slam.aim_at(hit["normal"], speed, strafe)
	slam.set_lean(hit["sides"], Vector2(muzzle.x, muzzle.y) / maxf(-muzzle.z, 0.05), w["lean"])
	slam.lean = slam._lean_target
	return slam.offset(retract_scale, tilt_scale, w["push"], w["nudge"], aim, w["impulse"]).basis
