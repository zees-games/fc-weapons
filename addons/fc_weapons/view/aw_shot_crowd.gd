extends Node

## Draws and steps every shot of a viewport, the player's own and everyone else's: one GSSimShotCrowd call a shot (flash,
## light, rays, streaks or beam, impacts and marks) and one a frame for all of them. [method AwFxPool.make_shot_crowd] makes it.
## The crowd picks a shot's rows and fires the shooter's pack flash itself (GSSimShotCrowd.used).

## How much of the light budget a flash takes, seconds.
const LIGHT_SECS := 0.06
## The looks a crowd of watched shooters draws all the time, which the quads built ahead are split over. The player's own
## flash, the backblast, the beam and the rail build theirs by demand.
const LOOKS := 8
## What one use sends ([method fire]'s [code]kind[/code]): a launched thing (no ray), rounds, the held beam, the rail.
enum { LAUNCH, ROUNDS, BEAM, RAIL }

## Whether a shot is watched (no streak that comes at the eye) and heard: gs-sim reads its limits off the shooter.
static var _OWN := PackedFloat64Array([0, 1])
static var _SILENT := PackedFloat64Array([0, 0])

## The GSSimShotCrowd.
var _crowd: RefCounted = ClassDB.instantiate(&"GSSimShotCrowd")
## The flash and round rows by sound class. gs-sim reads all three by name.
var _flashes: Dictionary[StringName, PackedFloat64Array] = {}
var _rounds: Dictionary[StringName, PackedFloat64Array] = {}
var _own_flashes: Dictionary[StringName, PackedFloat64Array] = {}


func _ready() -> void:
	# With the shooters' own effects: after every gun was posed by its carrier's frame.
	process_priority = 100
	_build_rows()
	set_process(false)


## Every class's rows, once.
func _build_rows() -> void:
	for sound: StringName in AwShotFx.FLASH.keys() + AwShotFx.ROUNDS.keys() + [&"", AwWeaponSound.RIFLE]:
		var size := AwShotFx.round_profile(sound)
		_rounds[sound] = PackedFloat64Array([size["width"], size["length"], size["hit"]])
		var look: Dictionary = AwShotFx.FLASH.get(sound, AwShotFx.FLASH[AwWeaponSound.RIFLE])
		var row := PackedFloat64Array([look["light"], look["size"], look.get("light_reach", INF), look["petals"], look["length"],
				look.get("petal_life", 0.05), look.get("petal_hold", 0.0), 1.0 if sound == AwWeaponSound.SNIPER else 0.0])
		_flashes[sound] = row
		_own_flashes[sound] = row + PackedFloat64Array([1.0, look.get("fp_across", 0.1), look.get("fp_ahead", 0.0), look.get("fan", 0),
				look.get("fan_out", 60.0), look.get("fp_length", 0.2), 1.0])


## Takes the meshes and materials from [param fx], frees idle quads every [param trim_secs], and builds [param quads] of
## each look and [param lights] ahead.
# native-twin: GSSimShotCrowd.set_looks
func dress(fx: AwShotFx, trim_secs: float, quads: int, lights: int) -> void:
	var looks := [fx._flash_mat(false), fx._petal_mat(false), fx._tracer_mat(), fx._spark_mat(), fx._puff_mat(),  # perf-lint: allow untyped_array GSSimShotCrowd takes a plain array
			fx._hit_mat(), fx._mist_mat(), fx._mark_mat(), fx._flash_mat(true), fx._petal_mat(true),
			fx._backblast_mat(0), fx._backblast_mat(1), fx._backblast_mat(2),
			fx._beam_mat(), fx._beam_glow_mat(), fx._beam_hit_mat(), fx._rail_mat()]
	_crowd.call(&"set_looks", self, fx._quad_mesh(), fx._streak_mesh(), looks, GSFxLightBudget.try_take.bind(LIGHT_SECS), trim_secs)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)
	_crowd.call(&"warm", quads, lights)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)
	_crowd.call(&"set_limits", AwShotFx.rules, PackedFloat64Array([AwShotFx.MAX_LIVE, AwShotFx.MAX_MARKS, AwShotFx.MAX_VOICES, 1.0 if AwShotFx.ogg_starts_slow() else 0.0]))  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)
	_crowd.call(&"set_impacts", _load_impact_takes, AwShotFx.make_surface_lookup(), AwShotFx._pcm_of, AwShotFx.load_pcm_headroom_db())  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)


## One use of [param fx] from [param muzzle]: [param rays] are where each ray starts and its way, in pairs, [param kind] what
## they are ([constant ROUNDS], ...), [param reach] how far they go, [param draw] a rail's charge. [param size] scales the flash
## (0 = none). [param local] draws it as the player's own view. [param follow] valid returns the muzzle as it is now.
# native-twin: GSSimShotCrowd.used
func fire(fx: AwShotFx, muzzle: Transform3D, rays: PackedVector3Array, kind: int, reach: float, draw: float, size: float,
		weapon_class: StringName, id: StringName, local: bool, follow: Callable) -> void:
	_crowd.call(&"used", self, fx, muzzle, rays, PackedFloat64Array([kind, reach, draw, size, 1.0 if local else 0.0]), weapon_class, id, follow)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)


## A shot of [param fx] landing at [param at], drawn and, with [param heard], played: [param flesh] 1 a body, 0 the world,
## -1 what [param collider] says.
# native-twin: GSSimShotCrowd.impact_at
func impact(fx: AwShotFx, at: Vector3, normal: Vector3, collider: Object, shape: int, flesh: int, weapon_class: StringName, heard: bool) -> void:
	var drawn: int = _crowd.call(&"impact_at", fx, at, normal, collider, shape, flesh, _rounds.get(weapon_class, _rounds[&""])[2], _OWN if heard else _SILENT)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)
	set_process(true)
	if drawn == 2:
		_on_body(fx, at)


func _on_body(fx: AwShotFx, at: Vector3) -> void:
	fx._last_body_at = at
	fx._last_body_msec = Time.get_ticks_msec()


## Every recording of the stock impact [param sound], else of the plain one, else the pack's own; asked once per sound.
static func _load_impact_takes(sound: StringName) -> Array[AudioStream]:
	var takes: Array[AudioStream] = []
	for id: StringName in [sound, &"impact"]:
		for i in GSWeaponSound.count(id):
			takes.append(GSWeaponSound.pick(id, i))
		if not takes.is_empty():
			return takes
	takes.append(AwWeaponSound.stream(AwWeaponSound.IMPACT))
	return takes


# native-twin: GSSimShotCrowd.advance
func _process(delta: float) -> void:
	var riding: int = _crowd.call(&"advance", delta, AwShotFx.MARK_LIFE)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)
	if riding < 0:
		set_process(false)


## Ages [param fx]'s shots alone, for one stepped by hand ([method AwShotFx.advance]).
# native-twin: GSSimShotCrowd.step
func step(fx: AwShotFx, delta: float) -> void:
	_crowd.call(&"step", fx.get_instance_id(), delta, AwShotFx.MARK_LIFE)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)


## Takes back what the shooter of instance [param id] has on screen.
func forget(id: int) -> void:
	_crowd.call(&"forget", id)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)


## How many effects of [param kind] (a [constant AwShotFx.NATIVE_KINDS] code, -1 for all) [param fx] has.
func count(fx: AwShotFx, kind: int = -1) -> int:
	return _crowd.call(&"count", fx.get_instance_id(), kind)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)


func mark_count(fx: AwShotFx) -> int:
	return _crowd.call(&"mark_count", fx.get_instance_id())  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)


func tracer_ends(fx: AwShotFx) -> PackedVector3Array:
	return _crowd.call(&"tracer_ends", fx.get_instance_id())  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)


func nodes(fx: AwShotFx) -> Array[Node3D]:
	return _crowd.call(&"nodes", fx.get_instance_id())  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)
