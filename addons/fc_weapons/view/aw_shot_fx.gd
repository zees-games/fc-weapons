class_name AwShotFx
extends "aw_shot_fx_cases.gd"

## What a shot looks and sounds like (tracer, muzzle flash, impact, report); gs-weapon draws none, this pack does. The tracer ends
## at a client raycast, never the server's answer (damage stays the server's). Render frames only, never on a server or replayed
## tick (else eight reports per replay). Effects are top-level, capped and freed here.

# No CHANNEL: this runs per shot per frame, and there is nothing in it an operator acts on.

## Most pellets drawn per use. A shotgun's twelve all land; drawing all twelve tracers is
## a fan of lines that reads as a beam weapon.
const MAX_TRACERS_PER_USE := 6

## Quads built up front for a gun that is not the local one and shares no pool (its cases).
const REMOTE_PREWARM_MESHES := 6

## Most marks left on the world at once, per carrier. A mark outlives every other effect, so
## it has its own budget: sharing [constant MAX_LIVE] let a held minigun evict its own tracers.
const MAX_MARKS := 32

## How long a mark stays on a wall, in seconds, the last quarter of it fading.
const MARK_LIFE := 8.0

## The hooks a script extending this one may override ([member shot_hooks]).
const HOOK_TRACE := 1
const HOOK_IMPACT := 2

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


## Builds the shot crowd's quads and lights and the cases now, so the first shot compiles nothing. Runs from [method _ready]; call it again under a loading cover if the effect is made later.
func prewarm_pools() -> void:
	if _lights == null or _meshes == null:
		_bind_pools()
	if _lights == null or _meshes == null:
		return
	# Somebody else's gun needs a light and a few meshes, not the local gun's whole pool: with thirty-two shooters
	# the full prewarm was most of what the effects cost before a single shot.
	if _pools_shared:
		return
	_make_shot_crowd()
	_lights.prewarm(1)
	if first_person:
		_meshes.prewarm(_shell_mesh_unit(), _brass_view_mat(), maxi(max_shells, 1))
		prewarm_voices()
	else:
		_meshes.prewarm(_shell_mesh_unit(), _brass_mat(), REMOTE_PREWARM_MESHES)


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
	if what != NOTIFICATION_PREDELETE:
		return
	if is_instance_valid(_shot_crowd):
		_shot_crowd.call(&"forget", get_instance_id())  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name
	if _pools_shared:
		for held: Dictionary in _waiting:
			_shells.append(held["shell"])
		_waiting.clear()
		for entry: Dictionary in _shells:
			if is_instance_valid(entry["node"]):
				_dispose(entry["node"])
		_shells.clear()
		_clear_native_shells()


func _exit_tree() -> void:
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
	if kind == GSWeaponOutcome.KIND_SWING or kind == GSWeaponOutcome.KIND_THROW:
		return
	if not visuals or _too_far(muzzle.origin, rules.fx_distance) or _crowd_full():
		return
	var crowd := _make_shot_crowd()
	if crowd == null:
		return

	# By the weapon's own class: a grenade's low-pressure thump must not draw a rocket's 1.4x launcher flash (600 px across).
	var weapon_class := AwWeaponSound.class_for(id, kind)
	var beam := kind == GSWeaponOutcome.KIND_BEAM
	if not beam:
		_barrel_smoke(muzzle, id, true, follow)
	var rays := PackedVector3Array()
	var reach := 0.0
	var drawn := ShotKind.LAUNCH
	var flash := 1.0
	if kind == GSWeaponOutcome.KIND_SPAWN:
		flash = 1.4 if fires_rocket(id) else 1.0
	else:
		drawn = ShotKind.RAIL if RAILS.has(weapon_class) else ShotKind.BEAM if beam else ShotKind.ROUNDS
		flash = 0.0 if beam else 1.0
		for shot: GSShot in outcome.shots:
			var ways := PackedVector3Array(shot.pellets) if not shot.pellets.is_empty() else PackedVector3Array([shot.direction])
			for way in ways.slice(0, MAX_TRACERS_PER_USE - rays.size() / 2):
				rays.append(shot.origin)
				rays.append(way)
			reach = maxf(reach, shot.max_range)
	crowd.call(&"fire", self, muzzle, rays, drawn, reach, rail_charge, flash, weapon_class, id, true, follow)  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name


## A use somebody else made, known only by its kind: a watcher's view, from the world
## model's muzzle along its barrel.
func play_remote(
	kind: int, muzzle: Transform3D, direction: Vector3, id: StringName, charge: float = 0.0, follow: Callable = Callable()
) -> void:
	if not is_inside_tree():
		return

	_report(id, AwWeaponNet.kind_name(kind), muzzle.origin)
	if kind in [AwWeaponNet.KIND_SWING, AwWeaponNet.KIND_THROW, AwWeaponNet.KIND_NONE]:
		return
	if not visuals or _too_far(muzzle.origin, rules.fx_distance) or _crowd_full():
		return
	var crowd := _make_shot_crowd()
	if crowd == null:
		return

	var weapon_class := AwWeaponSound.class_for(id, AwWeaponNet.kind_name(kind))
	var drawn := ShotKind.RAIL if RAILS.has(weapon_class) else ShotKind.BEAM if kind == AwWeaponNet.KIND_BEAM else ShotKind.ROUNDS
	var launch := kind == AwWeaponNet.KIND_SPAWN
	if launch or drawn != ShotKind.BEAM:
		_barrel_smoke(muzzle, id, false, follow)
	var rides := follow.is_valid()
	if not launch and drawn == ShotKind.ROUNDS and shot_hooks == 0 and (not rides or is_instance_valid(carrier)):
		crowd.call(&"round_of", self, muzzle, direction, weapon_class, id, carrier if rides else null, follow.call() if rides else muzzle)  # perf-lint: allow dynamic_call the gun's muzzle, once per shot
		return
	if launch or drawn != ShotKind.BEAM:
		crowd.call(&"fire", self, muzzle, PackedVector3Array(), ShotKind.LAUNCH, 0.0, 0.0, 1.4 if launch and fires_rocket(id) else 1.0, weapon_class, id, false, follow)  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name
	if not launch:
		# A watcher's streak stays where the shot left; only the flash rides the gun.
		crowd.call(&"fire", self, muzzle, PackedVector3Array([muzzle.origin, direction]), drawn, miss_distance, charge, 0.0, weapon_class, id, false, Callable())  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name


## What a use sends out, as aw_shot_crowd.gd's kinds.
enum ShotKind { LAUNCH, ROUNDS, BEAM, RAIL }
## The classes drawn as a rail.
const RAILS: Array[StringName] = [AwWeaponSound.CHARGE, RAIL]


## Which of [method trace_ray] ([constant HOOK_TRACE]) and [method play_impact] ([constant HOOK_IMPACT]) a script extending
## this one overrides, read once when it is made: gs-sim then asks it once a ray or a landed shot, and does the rest itself.
var shot_hooks: int = _build_hooks()


func _build_hooks() -> int:
	return (HOOK_TRACE if GSNativeHooks.overridden(self, AwShotFx, ["trace_ray"], "the shot ray") else 0) \
			| (HOOK_IMPACT if GSNativeHooks.overridden(self, AwShotFx, ["play_impact"], "the shot impact") else 0)


## The node drawing this shooter's shots ([method AwFxPool.make_shot_crowd]), or null without the library.
func _make_shot_crowd() -> Node:
	if not is_instance_valid(_shot_crowd):
		_shot_crowd = _fx_pool().make_shot_crowd(self)
	return _shot_crowd


## How many effects are alive. For a suite, and for [method describe].
func live_count() -> int:
	return _in_crowd()


## How many tracers are alive.
func tracer_count() -> int:
	return count_of(&"tracer")


## How many marks are on the world.
func mark_count() -> int:
	return _shot_crowd.call(&"mark_count", self) if is_instance_valid(_shot_crowd) else 0  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name


## How many live effects are of [param kind] (`&"spark"`, `&"puff"`, `&"hit"`, `&"mist"`, ...).
func count_of(kind: StringName) -> int:
	return _in_crowd(NATIVE_KINDS[kind]) if NATIVE_KINDS.has(kind) else 0


## Spent cases in the air, for a suite and [method describe].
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
	var crowd := _make_shot_crowd()
	if crowd == null:
		return
	var hit := AwWeaponSound.override_for(_swing_id, &"hit")
	crowd.call(&"impact", self, at, -direction, null, -1, 1, &"", hit == null)  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name
	if hit != null:
		_play(hit, at, -6.0, &"impact")


## The effects of a shot landing at [param at] on [param collider], facing [param normal]: what a
## presentation ray would draw. Public for a suite and for a game that traces its own shots.
## [param weapon_class] sizes it ([constant ROUNDS]); [param shape] is the hit's shape index, for its surface.
func play_impact(
	at: Vector3, normal: Vector3, collider: Object, weapon_class: StringName = &"", shape: int = -1
) -> void:
	if not visuals or not is_inside_tree() or not at.is_finite():
		return
	var crowd := _make_shot_crowd()
	if crowd != null:
		crowd.call(&"impact", self, at, normal, collider, shape, -1, weapon_class, true)  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name


# --- The frame --------------------------------------------------------------

# native-twin: GSSimShotCasings.advance
func _process(delta: float) -> void:
	_in_process = true
	advance(delta)
	_in_process = false
	# A shooter with no case in the air sleeps: the shot crowd steps its shots. Its own layered player keeps it awake, since
	# that probe follows the camera.
	if (_layers == null or _layers_shared) and _shells.is_empty() and _waiting.is_empty():
		set_process(false)


## Moves every effect on by [param delta] seconds. [method _process] calls it; a capture that
## steps time by hand (the range's contact sheet) calls it instead.
# native-twin: GSSimShotCasings.advance
func advance(delta: float) -> void:
	if _layers != null and not _layers_shared and is_instance_valid(_layers):
		var camera := get_viewport().get_camera_3d() if get_viewport() != null else null
		if camera != null:
			_layers.probe(delta, camera.global_position, get_world_3d().direct_space_state)
	if not _in_process and is_instance_valid(_shot_crowd):
		_shot_crowd.call(&"step", self, delta)  # perf-lint: allow dynamic_call aw_shot_crowd.gd has no class_name
	if not _shells.is_empty():
		_advance_shells(delta)
	if not _waiting.is_empty():
		_tick_waiting(delta)


## [method _queue_reseat]'s placing: a case about to leave a moving port, again.
## Every due case leaves the port where the gun is now: a shot-time port left a bolt or pump action's case in empty air half
## a second later, and a carried gun's under the barrel the carry then raised. A gun no longer held drops none.
# native-twin: GSSimWeaponViewHooks.launch_waiting
func _reseat() -> void:
	if ClassDB.class_call_static(&"GSSimWeaponViewHooks", &"launch_waiting", self):
		_advance_shells(0.0)
	# Cleared last, so the placing above does not queue another.
	_reseat_queued = false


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
