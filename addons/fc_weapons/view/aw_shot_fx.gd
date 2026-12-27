class_name AwShotFx
extends "aw_shot_fx_cases.gd"

## What a shot looks and sounds like (tracer, muzzle flash, impact, report); gs-weapon draws none, this pack does. The tracer ends
## at a client raycast, never the server's answer (damage stays the server's). Render frames only, never on a server or replayed
## tick (else eight reports per replay). Effects are top-level, capped and freed here.

# No CHANNEL: this runs per shot per frame, and there is nothing in it an operator acts on.

## Most pellets drawn per use. A shotgun's twelve all land; drawing all twelve tracers is
## a fan of lines that reads as a beam weapon.
const MAX_TRACERS_PER_USE := 6

## Pooled nodes built up front for a gun that is not the local one (a flash, its petals, a tracer and an impact).
const REMOTE_PREWARM_LIGHTS := 1
const REMOTE_PREWARM_MESHES := 6

## Quads built up front for the local gun: a flash is up to eleven (shotgun fan), and two flashes overlap with tracer, case and
## impacts, so gs-fx's default of eight runs out on the first burst and builds nodes mid-fire.
const FIRST_PERSON_PREWARM_MESHES := 22

## Most marks left on the world at once, per carrier. A mark outlives every other effect, so
## it has its own budget: sharing [constant MAX_LIVE] let a held minigun evict its own tracers.
const MAX_MARKS := 32

## How long a mark stays on a wall, in seconds, the last quarter of it fading.
const MARK_LIFE := 8.0

var _last_impact_msec: int = -100000

@export_group("Shell ejection")

## Eject spent cases from the gun's port. Presentation only: no physics body; the landing is a stock sound.
@export var eject_shells: bool = true

## Multiplier on a case's size, on top of the gun's drawn scale ([method AwViewModel.eject_scale]). 1 is the cartridge's
## true size (the profile's `case` and `dia`); at 1.5 it read as a brass slab the size of the magazine.
@export_range(0.2, 4.0, 0.05) var shell_scale: float = 1.0
## Seconds into its flight a case thrown at the drawn gun's scale starts, and ends, shrinking to life size.
const SHELL_SHRINK_FROM := 0.12
const SHELL_SHRINK_TO := 0.4

## Most cases in the air at once, per carrier; the pool is this big and no bigger, and the
## oldest is reused. Each is one draw call.
@export_range(0, 32) var max_shells: int = 10

## How long a case is drawn, in seconds.
@export_range(0.1, 3.0, 0.05) var shell_life: float = 0.7

@export_group("Behaviour")

## Draw tracers, flashes and impacts.
@export var visuals: bool = true

## How far a tracer is drawn when nothing is hit, in metres.
@export_range(5.0, 1000.0, 1.0) var miss_distance: float = 120.0
## Metres a watcher's shot may pass the drawing camera and still draw its streak; nearer it comes at the eye and no streak is drawn ([method AwShotTrace.toward_viewer]). 0 draws every one.
@export_range(0.0, 5.0, 0.05) var incoming_clear: float = 1.5

## Bodies the presentation ray must not stop on: the carrier's own. Filled by whoever
## owns this, see [method exclude_carrier].
var exclude: Array[RID] = []

## The gun of a watched shooter, which its flash rides when [method play_remote] is given a follow. Set before the shot.
var carrier: Node3D
## Where and when (msec) the last body was drawn hit, so a confirmation of the same hit
## arriving from the server ([method play_body_hit]) does not draw it twice.
var _last_body_at := Vector3.INF
var _last_body_msec: int = -100000

func _ready() -> void:
	# Born asleep: nothing is showing, and every effect, mark, shell or own layered player wakes it with
	# set_process(true). A fresh node otherwise kept the flag until its first frame ran, and a parked one
	# (AwFxPool, process mode disabled) kept it for ever.
	set_process(false)
	# After the view model has posed (and kicked) the barrel this frame, so a first-person flash follows the muzzle as drawn, not as it was a frame ago.
	process_priority = 100
	top_level = true
	# Placed at the world origin and never moved: every effect is written in world space.
	global_transform = Transform3D.IDENTITY
	prewarm_pools()


## Builds the pooled lights and impact quads now, so the first shot compiles nothing. Runs from [method _ready]; call it again under a loading cover if the effect is made later.
func prewarm_pools() -> void:
	if _lights == null or _meshes == null:
		_bind_pools()
	if _lights == null or _meshes == null:
		return
	# Somebody else's gun needs a light and a few meshes, not the local gun's whole pool: with thirty-two shooters
	# the full prewarm was most of what the effects cost before a single shot.
	if _pools_shared:
		return
	if first_person:
		_lights.prewarm()
		_meshes.prewarm(_quad_mesh(), _flash_mat(), maxi(GSFxLightBudget.config.prewarm_meshes, FIRST_PERSON_PREWARM_MESHES))
		prewarm_voices()
	else:
		_lights.prewarm(mini(rules.remote_lights, REMOTE_PREWARM_LIGHTS))
		_meshes.prewarm(_quad_mesh(), _flash_mat(false), REMOTE_PREWARM_MESHES)


## Takes the pools this effect draws on: another shooter's shares the [AwFxPool]'s (one set of quads for the crowd, the
## shooter owning only its voices), anything else, or with no pool in the tree, builds its own.
func _bind_pools() -> void:
	if not first_person and not _pools_shared:
		var shared: Array = _fx_pool().shared_pools(self)
		if not shared.is_empty():
			_lights = shared[0]
			_meshes = shared[1]
			_pools_shared = true
			prewarm_voices()
			return
	if _lights == null:
		_lights = GSFxLightPool.new()
		_lights.name = "Lights"
		add_child(_lights)
	if _meshes == null:
		_meshes = GSFxMeshPool.new()
		_meshes.name = "Meshes"
		add_child(_meshes)


## Builds what a watched shooter's first shots would: its voices and [param meshes] quads. For [AwFxPool].
func prewarm_parked(meshes: int) -> void:
	prewarm_voices()
	if _meshes != null and not _pools_shared and meshes > _meshes.built():
		_meshes.prewarm(_quad_mesh(), _flash_mat(), meshes - _meshes.built())


## Stops every report on the way out: a report still playing when its player is freed is held by the audio server, and a
## same-frame quit reports it leaked.
func _notification(what: int) -> void:
	# Quads on loan from a shared pool go back when their shooter is freed; they would stay on screen for ever.
	if what == NOTIFICATION_PREDELETE and _pools_shared:
		for held: Dictionary in _waiting:
			_shells.append(held["shell"])
		_waiting.clear()
		for list: Array in [_live, _marks, _shells]:
			for entry: Dictionary in list:
				if is_instance_valid(entry["node"]):
					_dispose(entry["node"])
			list.clear()
		_clear_native_shells()
		_tell_native_fx(&"clear")
		if is_instance_valid(_shot_crowd):
			_shot_crowd.call(&"forget", get_instance_id())  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name


func _exit_tree() -> void:
	_leave_marks()
	stop_flashes()
	stop_spin()
	for voice in _voices:
		if is_instance_valid(voice):
			voice.stop()


## Hides every pooled muzzle flash: a weapon switch, death, a respawn.
func stop_flashes() -> void:
	for flash: Variant in _pack_flashes.values():
		if flash != null and is_instance_valid(flash) and (flash as Node).has_method("stop"):
			(flash as Node).call("stop")


# --- Being told what happened -----------------------------------------------

## Collects every physics body under [param carrier] into [member exclude], so a shot from
## the eye does not stop on the shooter's own capsule.
func exclude_carrier(carrier: Node) -> void:
	exclude.clear()
	if carrier != null:
		_collect_bodies(carrier, 0)


## A use this machine simulated, with its shots. [param muzzle] is where the effect leaves from (view model's muzzle in first
## person), [param id] the weapon, for its sound. [param follow] (first person) returns the muzzle's current transform, so
## the flash stays on a kicking barrel.
func play_use(outcome: GSWeaponOutcome, muzzle: Transform3D, id: StringName, follow: Callable = Callable()) -> void:
	if outcome == null or not outcome.used or not is_inside_tree():
		return

	var kind := outcome.kind
	_report(id, kind, muzzle.origin)

	if not visuals or _too_far(muzzle.origin, rules.fx_distance) or _crowd_full():
		return

	match kind:
		GSWeaponOutcome.KIND_SWING, GSWeaponOutcome.KIND_THROW:
			return
		GSWeaponOutcome.KIND_SPAWN:
			# By the launcher's own class: a grenade's low-pressure thump must not draw a rocket's 1.4x launcher flash (600 px across).
			var spawn_class := AwWeaponSound.class_for(id, kind)
			_flash(muzzle, 1.4 if fires_rocket(id) else 1.0, spawn_class, id, true, follow)
			if fires_rocket(id): _backblast(muzzle)
			return

	var beam := kind == GSWeaponOutcome.KIND_BEAM
	if not beam:
		_flash(muzzle, 1.0, AwWeaponSound.class_for(id, kind), id, true, follow)

	var weapon_class := AwWeaponSound.class_for(id, kind)
	var rail := weapon_class == AwWeaponSound.CHARGE or weapon_class == RAIL
	_rail_draw = rail_charge
	var drawn := 0
	for shot: GSShot in outcome.shots:
		var directions: Array[Vector3] = shot.pellets
		if directions.is_empty():
			directions = [shot.direction]

		for direction in directions:
			if drawn >= MAX_TRACERS_PER_USE:
				break
			drawn += 1
			_trace(muzzle.origin, shot.origin, direction, shot.max_range, beam, rail, weapon_class, follow)


## A use somebody else made, known only by its kind: a watcher's view, from the world
## model's muzzle along its barrel.
func play_remote(
	kind: int, muzzle: Transform3D, direction: Vector3, id: StringName, charge: float = 0.0, follow: Callable = Callable()
) -> void:
	if not is_inside_tree():
		return

	_report(id, AwWeaponNet.kind_name(kind), muzzle.origin)

	if not visuals or _too_far(muzzle.origin, rules.fx_distance) or _crowd_full():
		return

	match kind:
		AwWeaponNet.KIND_SWING, AwWeaponNet.KIND_THROW, AwWeaponNet.KIND_NONE:
			return
		AwWeaponNet.KIND_SPAWN:
			var spawn_class := AwWeaponSound.class_for(id, GSWeaponOutcome.KIND_SPAWN)
			_flash(muzzle, 1.4 if fires_rocket(id) else 1.0, spawn_class, id, false, follow)
			if fires_rocket(id): _backblast(muzzle)
			return

	var beam := kind == AwWeaponNet.KIND_BEAM
	var weapon_class := AwWeaponSound.class_for(id, AwWeaponNet.kind_name(kind))
	var rail := weapon_class == AwWeaponSound.CHARGE or weapon_class == RAIL
	if not beam:
		if not rail and _fx_pool().crowd_shot(self, muzzle, direction, weapon_class, id, follow):
			return
		_flash(muzzle, 1.0, weapon_class, id, false, follow)
	_rail_draw = charge
	var camera := get_viewport().get_camera_3d()
	var incoming := camera != null and AwShotTrace.toward_viewer(muzzle.origin, direction, camera.global_position, incoming_clear)
	_trace(muzzle.origin, muzzle.origin, direction, miss_distance, beam, rail, weapon_class, Callable(), not incoming)


## How many effects are alive. For a suite, and for [method describe].
func live_count() -> int:
	return _live.size() + _in_crowd()


## How many tracers are alive.
func tracer_count() -> int:
	return count_of(&"tracer")


## How many marks are on the world.
func mark_count() -> int:
	return _marks.size() + _crowd_marks()


## How many live effects are of [param kind] (`&"spark"`, `&"puff"`, `&"hit"`, `&"mist"`, ...).
func count_of(kind: StringName) -> int:
	var count := _in_crowd(NATIVE_KINDS[kind]) if NATIVE_KINDS.has(kind) else 0
	for fx in _live:
		if fx["kind"] == kind:
			count += 1
	return count


## Spent cases in the air, for a suite and [method describe].
## Light nodes this shooter has ever built (its pool's size).
func lights_built() -> int:
	return _lights.built() if _lights != null else 0


func shell_count() -> int:
	return _shells.size() + _waiting.size()


## A part thrown off a gun (an emptied clip) leaves the port as a case does; see [method _throw_part].
# hot-script: once per thrown part, a guard over _throw_part
func play_part(part: Node3D, port: Transform3D, velocity: Vector3, spin: Vector3, size_scale: float = 1.0) -> void:
	if visuals and eject_shells and max_shells > 0:
		_throw_part(part, port, velocity, spin, size_scale)


## A spent case leaves [param port] ([method AwViewModel.eject_transform]: +X out of the gun, +Y up). Pooled hand-written arc,
## no physics body (the web has no threads to spend); [member max_shells] nodes reused oldest first.
## [param size_scale] ([method AwViewModel.eject_scale]) scales case, speed and gravity with a gun drawn over life size.
## [param follow], when valid, returns the port as it is now: the case then leaves it once the gun is posed and its delay is up.
func play_eject(port: Transform3D, id: StringName, speed_scale: float = 1.0, size_scale: float = 1.0, follow := Callable()) -> void:
	if not visuals or not eject_shells or max_shells <= 0 or not is_inside_tree():
		return

	var profile: Dictionary = FLASH.get(AwWeaponSound.class_for(id, GSWeaponOutcome.KIND_SHOT), {})
	# Somebody else's case is a few centimetres of brass: past the flash light's reach nobody sees it.
	if not profile.has("case") or not port.origin.is_finite() or _too_far(port.origin, rules.light_distance):
		return

	_schedule_casing(port.origin, float(profile.get("delay", 0.0)))

	var hull: bool = profile.get("hull", false)
	var drawn := minf(clampf(size_scale, 0.25, 2.0), (FP_CASE_SCALE_MAX * (0.75 if hull else 1.0)) if first_person else 2.0)  # 4 drew dinner plates; a hull at full cap filled 9% of the screen
	var length: float = float(profile["case"]) * shell_scale * drawn
	var width: float = float(profile["dia"]) * shell_scale * drawn if profile.has("dia") else length * (0.42 if hull else 0.3)

	var node: MeshInstance3D = null
	if not _shell_pool.is_empty():
		node = _shell_pool.pop_back()
	elif shell_count() < max_shells:
		node = _mesh(_shell_mesh_unit(), _brass_mat())
	elif not _shells.is_empty():
		# Out of pool: the oldest case is the one nobody is looking at.
		node = _pop_oldest_shell()
	if node == null or not is_instance_valid(node):
		return

	node.material_override = _hull_mat() if hull else (_brass_view_mat() if first_person else _brass_mat())
	# A first-person case is drawn with the view model: the world camera's wider lens puts it beside the muzzle.
	if first_person:
		_on_view_layer(node)
	node.visible = false
	node.scale = Vector3(width, length, width)
	var out := port.basis.x.normalized()
	var up := port.basis.y.normalized()
	var back := port.basis.z.normalized()
	var speed := randf_range(1.0, 1.5) * speed_scale * drawn
	set_process(true)
	var vel: Vector3 = _case_throw(profile, out, up, back) * speed
	var spin := Vector3(randf_range(-18.0, 18.0), randf_range(-18.0, 18.0), randf_range(-18.0, 18.0))
	var delay := float(profile.get("delay", 0.0))
	var thrown := port.basis.orthonormalized()
	var life_size := Vector3(width, length, width) / drawn
	var shell := {
		"node": node,
		"pos": port.origin,
		"gravity": 9.8 * drawn,
		"vel": vel,
		"spin": spin,
		"age": 0.0,
		"delay": delay,
		"basis": thrown,
		"drawn": drawn,
		"life_size": life_size,
	}
	if follow.is_valid():
		_wait_shell(shell, follow, thrown)
	else:
		_add_shell(shell)


func _advance_shells(delta: float) -> void:
	_fly_shells(delta, shell_life, SHELL_SHRINK_FROM, SHELL_SHRINK_TO)


## A body the server says this machine's shot hit, at [param at], travelling along [param direction]: for targets with no
## client physics body (a horde of figures), which the ray draws only as a world hit behind. Called with the hit marker; a
## body the ray drew within 0.2 s and 0.5 m of [param at] is not drawn again.
# hot-script: one call per landed hit, not per tick
func play_body_hit(at: Vector3, direction: Vector3 = Vector3.ZERO) -> void:
	if not visuals or not is_inside_tree() or not at.is_finite():
		return
	if Time.get_ticks_msec() - _last_body_msec < 200 and _last_body_at.distance_to(at) < 0.5:
		return
	var hit := AwWeaponSound.override_for(_swing_id, &"hit")
	var back := -direction.normalized() if direction.is_finite() and not direction.is_zero_approx() else Vector3.UP
	_impact(at, back, IMPACT_BODY, false)
	if hit != null:
		_play(hit, at, -6.0, &"impact")
	else:
		_play_impact_sound(at, IMPACT_BODY, null, -1)


## The effects of a shot landing at [param at] on [param collider], facing [param normal]: what a
## presentation ray would draw. Public for a suite and for a game that traces its own shots.
## [param weapon_class] sizes it ([constant ROUNDS]); [param shape] is the hit's shape index, for its surface.
func play_impact(
	at: Vector3, normal: Vector3, collider: Object, weapon_class: StringName = &"", shape: int = -1
) -> void:
	if not visuals or not is_inside_tree() or not at.is_finite() or not draws_impact(collider):
		return
	var kind := impact_kind(collider)
	_impact(at, normal, kind, takes_marks(collider), round_profile(weapon_class))
	_play_impact_sound(at, kind, collider, shape)


func _play_impact_sound(at: Vector3, kind: StringName, collider: Object, shape: int) -> void:
	if _skip_slow_impact(at):
		return
	if kind != IMPACT_BODY:
		var now := Time.get_ticks_msec()
		if now - _last_impact_msec < IMPACT_GAP_MSEC:
			return
		_last_impact_msec = now
	var stream := impact_stream(kind, collider, shape)
	if stream == null:
		stream = AwWeaponSound.stream(AwWeaponSound.IMPACT)
	_play(stream, at, -10.0 if kind == IMPACT_BODY else -8.0, &"impact")


# --- The frame --------------------------------------------------------------

# native-twin: GSSimShotEffects.advance
func _process(delta: float) -> void:
	_in_process = true
	advance(delta)
	_in_process = false
	if _crowd == null and not _marks.is_empty():
		_join_marks()
	# A shooter with nothing showing sleeps until its next effect: 31 idle bots each ran this every
	# frame. Its own layered player keeps it awake, since that probe follows the camera; marks the crowd steps do not.
	if (_layers == null or _layers_shared) and (_marks.is_empty() or _crowd != null) \
			and _live.is_empty() and _shells.is_empty() and _waiting.is_empty():
		set_process(false)


## True when no effect, mark or shell is left to move on.
# hot-script: emptiness tests, asked by a suite and when a shooter may sleep
func is_idle() -> bool:
	return _live.is_empty() and _marks.is_empty() and _shells.is_empty() and _waiting.is_empty() \
			and _in_crowd() + _crowd_marks() == 0


## Moves every effect on by [param delta] seconds. [method _process] calls it; a capture that
## steps time by hand (the range's contact sheet) calls it instead.
# native-twin: GSSimShotEffects.advance
func advance(delta: float) -> void:
	if _layers != null and not _layers_shared and is_instance_valid(_layers):
		var camera := get_viewport().get_camera_3d() if get_viewport() != null else null
		if camera != null:
			_layers.probe(delta, camera.global_position, get_world_3d().direct_space_state)
	if not _in_process:
		_leave_marks()
		if is_instance_valid(_shot_crowd):
			_shot_crowd.call(&"step", self, delta)  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name
	if _crowd == null and not _marks.is_empty():
		_advance_marks(delta)

	if not _shells.is_empty():
		_advance_shells(delta)
	if not _waiting.is_empty():
		_tick_waiting(delta)

	if _live.is_empty():
		return
	if _native_fx != null:
		_advance_native(delta)
		return

	# Compacted in place, in order: no new array each frame.
	var write := 0
	for read in _live.size():
		var fx: Dictionary = _live[read]
		var node := _node_of(fx)
		if not is_instance_valid(node):
			continue

		fx["age"] = float(fx["age"]) + delta
		var through := float(fx["age"]) / float(fx["life"])

		if through >= 1.0:
			_dispose(node)
			continue

		_animate(fx, node, through)
		_live[write] = fx
		write += 1

	_live.resize(write)


## [method advance]'s effects through GSSimShotEffects: the nodes of the rows that ended go back to their pools, and the
## rows on a moving muzzle are drawn here.
func _advance_native(delta: float) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var out: PackedFloat64Array = _native_fx.call(&"advance", delta, camera != null, camera.global_position if camera != null else Vector3.ZERO)  # perf-lint: allow dynamic_call GSSimShotEffects is made through ClassDB (optional library)
	var ended := int(out[0])
	for i in ended:
		var at := int(out[1 + i]) - i
		_dispose(_node_of(_live[at]))
		_live.remove_at(at)
	for i in range(1 + ended, out.size(), 2):
		var fx := _live[int(out[i])]
		_animate(fx, _node_of(fx), out[i + 1])


func _animate(fx: Dictionary, node: Node3D, through: float) -> void:
	if fx.has("follow"):
		fx["through"] = through
		_queue_reseat()
	match fx["kind"]:
		&"tracer":
			# A streak that travels, rather than a line that appears: a line from the gun
			# to the wall all at once reads as a laser, and a short bright segment moving
			# along it reads as something that was fired.
			var from: Vector3 = fx["from"]
			var to: Vector3 = fx["to"]
			var tail_on: Variant = fx.get("follow")
			if tail_on is Callable and (tail_on as Callable).is_valid():
				var now: Variant = (tail_on as Callable).call()  # perf-lint: allow dynamic_call Callable.call, not a call by name
				if now is Transform3D:
					from = (now as Transform3D).origin
			var length: float = fx["length"]
			var total := from.distance_to(to)
			var head := minf(total, total * through * 1.15 + length * 0.5)
			var tail := maxf(0.0, head - length)
			var mid := from.lerp(to, ((head + tail) * 0.5) / maxf(0.001, total))
			var span := maxf(0.001, head - tail)
			_place_along(node, mid, to - from, span, _screen_width(mid, float(fx["width"])))
		&"beam", &"petal":
			_follow(fx, node)
			_retether(fx, node)
			# A beam may hold full strength for the first part of its life ("hold"), so a
			# slug's line is still on screen a few frames after the shot, then fades.
			var hold := float(fx.get("hold", 0.0))
			node.transparency = clampf((through - hold) / maxf(0.001, 1.0 - hold), 0.0, 1.0)
		&"flashlight":
			(node as OmniLight3D).light_energy = float(fx["energy"]) * (1.0 - through)
		&"flash":
			_follow(fx, node)
			# The core shrinks as it fades, with the petals: grown 1.6x and faded on a square it outlived them as a soft round
			# orange ball three barrels wide, the late frames of every burst (FC judge, LMG and SMG "blob" flash, #22229).
			var grow := 1.0 - through * 0.45
			node.scale = Vector3.ONE * float(fx["size"]) * grow
			node.transparency = through
			var light: Variant = fx.get("light")
			if light is OmniLight3D and is_instance_valid(light):
				if fx.has("light_rel") and (fx["follow"] as Callable).is_valid():
					(light as OmniLight3D).global_transform = (fx["follow"] as Callable).call() * (fx["light_rel"] as Transform3D)  # perf-lint: allow dynamic_call Callable.call, not a call by name
				(light as OmniLight3D).light_energy = float(fx["energy"]) * (1.0 - through)
		&"spark":
			var near := _distance_scale(node.global_position)
			node.scale = Vector3.ONE * float(fx["size"]) * near * (1.0 - through * 0.5)
			node.transparency = through
		&"puff":
			var far := _distance_scale(node.global_position)
			node.scale = Vector3.ONE * float(fx["size"]) * far * (0.6 + through * 1.4)
			node.transparency = 0.1 + through * 0.9
		&"hit":
			# A burst that opens fast and is gone: on a body the news is "that landed", and a
			# cloud hanging on a moving target trails behind it.
			var near := _distance_scale(node.global_position)
			node.scale = Vector3.ONE * float(fx["size"]) * near * (0.7 + sqrt(through) * 0.8)
			node.transparency = through * through
		&"mist":
			var far := _distance_scale(node.global_position)
			node.global_position = (fx["origin"] as Vector3) + (fx["drift"] as Vector3) * float(fx["age"])
			node.scale = Vector3.ONE * float(fx["size"]) * far * (0.5 + through * 1.2)
			node.transparency = 0.3 + through * 0.7


## [method _queue_reseat]'s placing: every live piece on a moving muzzle, again.
func _reseat() -> void:
	for fx: Dictionary in _live:
		if fx.has("follow"):
			var node := _node_of(fx)
			if is_instance_valid(node):
				_animate(fx, node, float(fx.get("through", 0.0)))
	if _launch_waiting():
		_advance_shells(0.0)
	# Cleared last, so the placing above does not queue another.
	_reseat_queued = false


## Re-seats a first-person flash piece on the muzzle's current transform.
func _follow(fx: Dictionary, node: Node3D) -> void:
	var follow: Variant = fx.get("follow")
	if follow is Callable and (follow as Callable).is_valid():
		var now: Variant = (follow as Callable).call()  # perf-lint: allow dynamic_call Callable.call, not a call by name
		if now is Transform3D:
			node.global_transform = (now as Transform3D) * (fx["rel"] as Transform3D)
			var pack: Variant = fx.get("pack")
			if is_instance_valid(pack):
				var kept := (pack as Node3D).scale
				(pack as Node3D).global_transform = now as Transform3D
				(pack as Node3D).scale = kept


func _advance_marks(delta: float) -> void:
	if _native_fx != null:
		var over: int = _native_fx.call(&"advance_marks", delta, MARK_LIFE)  # perf-lint: allow dynamic_call GSSimShotEffects is made through ClassDB (optional library)
		if over > 0:
			_marks_over(over)
		return
	_mark_clock += delta
	# Marks are kept oldest first and all age together, so only a head of the list can be fading
	# or done: the walk stops at the first mark still holding. A held mark keeps the transparency
	# 0 it was made with. Every shooter's 32 marks were touched every frame for the 6 s they hold.
	var fade_from := MARK_LIFE * 0.75
	var done := 0
	for mark in _marks:
		var age := _mark_clock - float(mark["born"])
		if age < fade_from:
			break
		var node := _node_of(mark)
		var through := age / MARK_LIFE
		if through >= 1.0:
			_dispose(node)
			done += 1
			continue
		# Holds, then fades over its last quarter: a mark that fades from the start is gone
		# before anybody looks at the wall.
		if is_instance_valid(node):
			node.transparency = clampf((through - 0.75) / 0.25, 0.0, 1.0)
	if done > 0:
		_marks = _marks.slice(done)


# --- Building effects -------------------------------------------------------

func _trace(
	muzzle: Vector3, eye: Vector3, direction: Vector3, reach: float, beam: bool,
	rail: bool = false, weapon_class: StringName = &"", follow: Callable = Callable(), streak: bool = true
) -> void:
	var dir := direction.normalized()
	if not dir.is_finite() or dir.is_zero_approx():
		return

	# Traced from the eye, where the shot really started, and drawn from the muzzle. The
	# eye is what decides where it lands; the muzzle is only where the picture leaves.
	var end := eye + dir * minf(reach, miss_distance)
	var hit := false
	var normal := Vector3.UP
	var collider: Object = null
	var shape := -1

	var found := trace_ray(eye, dir, reach)
	if not found.is_empty():
		end = found["position"]
		normal = found["normal"]
		hit = true
		collider = found.get("collider")
		shape = int(found.get("shape", -1))

	if rail:
		_rail_beam(muzzle, end, follow)
	elif beam:
		_beam(muzzle, end, follow, hit)
	elif streak:
		_tracer(muzzle, end, weapon_class, follow)

	if hit:
		play_impact(end, normal, collider, weapon_class, shape)


## Where the game says a shot meets its characters, or unset: [code]func(eye, dir, reach) -> Dictionary[/code] (position,
## normal, collider; empty for none). Set, the ray ignores [CharacterBody3D]s and this decides every body (drawn as flesh);
## unset, the movement capsule is the body. See AwShotTrace.
var body_trace: Callable

## Where the presentation ray from [param eye] along [param dir] lands within [param reach]: a dictionary with
## position, normal, collider and shape, or empty for a miss. See [member body_trace] for the bodies.
func trace_ray(eye: Vector3, dir: Vector3, reach: float) -> Dictionary:  # perf-lint: allow untyped_array a ray hit is an engine dictionary
	var world := get_world_3d()  # perf-lint: allow singleton_lookup once per shot
	var space: PhysicsDirectSpaceState3D = world.direct_space_state if world != null else null  # perf-lint: allow singleton_lookup once per shot
	return AwShotTrace.ray(space, eye, dir, reach, collision_mask, exclude, body_trace)


## [param follow] (first person): the muzzle's current transform; the tracer's tail stays on the barrel while the shot's kick moves it, instead of
## starting where the muzzle was before the kick (a streak below and left of the bore).
func _tracer(from: Vector3, to: Vector3, weapon_class: StringName = &"", follow: Callable = Callable()) -> void:
	var total := from.distance_to(to)
	if total < 0.05:
		return

	var node := _mesh(_streak_mesh(), _tracer_mat())
	# The time it takes to cross is fixed rather than physical: a real round crosses a room
	# in a few milliseconds, which is no frames at all. A fifteenth of a second is two to
	# eight frames, which is enough to be seen and short enough to read as fast.
	var life := clampf(total / 420.0, 0.045, 0.11)
	var look := round_profile(weapon_class)
	var length := minf(clampf(total * 0.3, 0.6, 5.0) * float(look["length"]), total)
	var fx := {"kind": &"tracer", "life": life, "from": from, "to": to,
		"length": length, "width": float(look["width"])}
	if follow.is_valid():
		fx["follow"] = follow
	_add(node, fx)
	_place_along(node, from, to - from, 0.001, 0.001)


func _impact(
	at: Vector3, normal: Vector3, kind: StringName, mark: bool, look: Dictionary = ROUND_DEFAULT
) -> void:
	if _live.size() > _live_cap() - 2 or _too_far(at, rules.fx_distance):
		return

	var facing := normal.normalized() if normal.is_finite() and not normal.is_zero_approx() else Vector3.UP
	var lifted := at + facing * 0.02
	var hit_scale := float(look["hit"])

	if kind == IMPACT_BODY:
		_last_body_at = at
		_last_body_msec = Time.get_ticks_msec()
		# A red burst and a darker mist drifting back toward the shooter: "that was somebody",
		# told apart from a wall's grey dust at a glance. No spark: a body does not strike one.
		var burst := _mesh(_quad_mesh(), _hit_mat())
		burst.global_position = lifted + facing * 0.04
		var burst_size := randf_range(0.30, 0.40) * hit_scale
		burst.scale = Vector3.ONE * burst_size
		_add(burst, {"kind": &"hit", "life": 0.16, "size": burst_size})

		var mist := _mesh(_quad_mesh(), _mist_mat())
		mist.global_position = lifted + facing * 0.08
		var mist_size := randf_range(0.32, 0.42) * hit_scale
		mist.scale = Vector3.ONE * mist_size
		_add(mist, {"kind": &"mist", "life": 0.45, "size": mist_size, "drift": facing * 0.4,
			"origin": mist.global_position})
		return

	var spark := _mesh(_quad_mesh(), _spark_mat())
	spark.global_position = lifted
	# A strike's flash is a point, not a plate: at 0.24-0.32 m a wall two metres off shows a 170 px yellow disc round the
	# crosshair. Far hits still grow with _distance_scale. Hence 0.08-0.11 with a falling halo.
	var spark_size := randf_range(0.08, 0.11) * hit_scale
	spark.scale = Vector3.ONE * spark_size
	_add(spark, {"kind": &"spark", "life": 0.09, "size": spark_size})

	var puff := _mesh(_quad_mesh(), _puff_mat())
	puff.global_position = lifted + facing * 0.05
	var puff_size := randf_range(0.22, 0.3) * hit_scale
	puff.scale = Vector3.ONE * puff_size
	_add(puff, {"kind": &"puff", "life": 0.45, "size": puff_size})

	if mark:
		_mark(at, facing, hit_scale)


## Hands the marks to the pool's crowd, which steps every shooter's in one call. Without the library or a pool, or for a
## script extending this one (it may step marks its own way), they stay here.
func _join_marks() -> void:  # native-twin: GSSimMarkCrowd.advance
	if _native_fx == null or get_script() != AwShotFx:
		return
	_crowd = _fx_pool().mark_crowd(self)
	if _crowd != null:
		_crowd.call(&"join", self, _native_fx)  # perf-lint: allow dynamic_call aw_mark_crowd.gd has no class_name


## A dark scorch flat on the wall where a shot landed, held for [constant MARK_LIFE]: the one effect that lasts long enough
## for a player correcting their aim to read the group.
func _mark(at: Vector3, facing: Vector3, hit_scale: float = 1.0) -> void:
	_pick_native_fx()
	while _marks.size() >= rules.mark_cap(first_person, MAX_MARKS):
		_tell_native_fx(&"pop_mark")
		var oldest: Dictionary = _marks.pop_front()
		var old := _node_of(oldest)
		if is_instance_valid(old):
			_dispose(old)

	var node := _mesh(_quad_mesh(), _mark_mat())
	# A quad faces +Z: turn +Z onto the surface's normal, any roll.
	var up := Vector3.UP if absf(facing.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x := up.cross(facing).normalized()
	var y := facing.cross(x).normalized()
	# Grown with distance like an impact (capped at four times, at twenty-four metres): left at
	# its real size a mark at range was three pixels, which is no mark at all.
	var size := randf_range(0.09, 0.11) * sqrt(hit_scale) * _distance_scale(at)
	var spin := Basis(facing, randf() * TAU)
	node.global_transform = Transform3D(spin * Basis(x * size, y * size, facing),
		at + facing * 0.004)
	_marks.append({"node": node, "born": _mark_clock})
	if _native_fx != null:
		_native_fx.call(&"push_mark", node)  # perf-lint: allow dynamic_call GSSimShotEffects is made through ClassDB (optional library)
	set_process(true)


func _collect_bodies(node: Node, depth: int) -> void:
	if node is CollisionObject3D:
		exclude.append((node as CollisionObject3D).get_rid())

	# Deep enough for a body under a character under a player; shallow enough that a
	# carrier parented under a whole level does not walk the level.
	if depth >= 4:
		return

	for child in node.get_children():
		_collect_bodies(child, depth + 1)


func describe() -> Dictionary:
	return {
		"live": live_count(),
		"tracers": tracer_count(),
		"marks": mark_count(),
		"shells": shell_count(),
		"voices": _voices.size(),
		"excluded": exclude.size(),
		"visuals": visuals,
		"sounds": sounds,
		"layered": _layers != null and is_instance_valid(_layers) and _layers.is_ready(),
		"layers_shared": _layers_shared,
	}
