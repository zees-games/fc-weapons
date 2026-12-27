extends Node

## Draws and steps the shots of every watched shooter: one GSSimShotCrowd call a shot (flash, light, ray, streak, impact and
## mark) and one a frame for all of them. [AwFxPool] makes one when the library has the class; [method AwShotFx.play_remote]
## asks it. The report and the pack flash stay with the shooter.

## How much of the light budget a flash takes, seconds, as [method AwShotFx._flash_light] does.
const LIGHT_SECS := 0.06
## How many materials [method dress] hands over, each with quads of its own.
const LOOKS := 8

## The GSSimShotCrowd.
var _crowd: RefCounted = ClassDB.instantiate(&"GSSimShotCrowd")
## The flash and round rows by sound class, as GSSimShotCrowd.shot reads them.
var _flashes: Dictionary[StringName, PackedFloat64Array] = {}
var _rounds: Dictionary[StringName, PackedFloat64Array] = {}


func _ready() -> void:
	# With the shooters' own effects: after every gun was posed by its carrier's frame.
	process_priority = 100
	set_process(false)


## Takes the meshes and materials from [param fx], frees idle quads every [param trim_secs], and builds [param quads] of
## each look and [param lights] ahead.
func dress(fx: AwShotFx, trim_secs: float, quads: int, lights: int) -> void:
	var looks := [fx._flash_mat(false), fx._petal_mat(false), fx._tracer_mat(), fx._spark_mat(), fx._puff_mat(),  # perf-lint: allow untyped_array GSSimShotCrowd takes a plain array
			fx._hit_mat(), fx._mist_mat(), fx._mark_mat()]
	_crowd.call(&"set_looks", self, fx._quad_mesh(), fx._streak_mesh(), looks, GSFxLightBudget.try_take.bind(LIGHT_SECS), trim_secs)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)
	_crowd.call(&"warm", quads, lights)  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)
	_crowd.call(&"set_impacts", _impact_takes, AwShotFx.make_surface_lookup(), AwShotFx._pcm_of, AwShotFx.load_pcm_headroom_db())  # perf-lint: allow dynamic_call GSSimShotCrowd is made through ClassDB (optional library)


## One shot of [param fx] from [param muzzle] along [param direction], drawn whole. [param carrier] with [param barrel], its
## muzzle now, has the flash ride the gun; null leaves it where it was fired.
# native-twin: GSSimShotCrowd.shot
func fire(fx: AwShotFx, muzzle: Transform3D, direction: Vector3, weapon_class: StringName, id: StringName, carrier: Node3D, barrel: Transform3D) -> void:
	var lit := AwWeaponSound.SUPPRESSED if fx.suppressed else weapon_class
	if not _flashes.has(lit):
		_flashes[lit] = _flash_row(lit)
	if not _rounds.has(weapon_class):
		var look := AwShotFx.round_profile(weapon_class)
		_rounds[weapon_class] = PackedFloat64Array([look["width"], look["length"], look["hit"]])
	var flash := _flashes[lit]
	var size := flash[1] * fx.flash_scale
	fx._pack_drew = false
	fx._pack_node = null
	# The pack flash without its light: the crowd lights the shot.
	fx._crowd_lit = true
	if fx.binbun_flash and fx._pack_flash(muzzle, 1.0, lit, id, false) and not fx._pack_drew:
		size = 0.0
	fx._crowd_lit = false
	var rules := AwShotFx.rules
	var lights := mini(fx.max_flash_lights, rules.remote_lights) if fx._lights != null else 0
	var numbers := PackedFloat64Array([fx._live_cap(), rules.mark_cap(false, AwShotFx.MAX_MARKS), fx.miss_distance, fx.flash_light_scale,
			lights, rules.light_distance, rules.fx_distance, fx.incoming_clear, fx.collision_mask])
	if fx.sounds:
		numbers.append_array(PackedFloat64Array([fx.volume_db, rules.voice_distance, fx._voice_cap(), 1.0 if AwShotFx.ogg_starts_slow() else 0.0]))
	var landed: Array = _crowd.call(&"shot", fx, muzzle, direction, size, flash, _rounds[weapon_class], numbers, fx.exclude, fx.body_trace, carrier, barrel, fx._pack_node)  # perf-lint: allow dynamic_call,untyped_array GSSimShotCrowd is made through ClassDB (optional library)
	set_process(true)
	if landed.is_empty():
		return
	var at: Vector3 = landed[0]
	var body: bool = landed[1]
	if body and landed[4]:
		fx._last_body_at = at
		fx._last_body_msec = Time.get_ticks_msec()


## Every recording of the stock impact [param sound], else of the plain one, else the pack's own; asked once per sound.
static func _impact_takes(sound: StringName) -> Array[AudioStream]:
	var takes: Array[AudioStream] = []
	for id: StringName in [sound, &"impact"]:
		for i in GSWeaponSound.count(id):
			takes.append(GSWeaponSound.pick(id, i))
		if not takes.is_empty():
			return takes
	takes.append(AwWeaponSound.stream(AwWeaponSound.IMPACT))
	return takes


static func _flash_row(weapon_class: StringName) -> PackedFloat64Array:
	var look: Dictionary = AwShotFx.FLASH.get(weapon_class, AwShotFx.FLASH[AwWeaponSound.RIFLE])
	return PackedFloat64Array([look["light"], look["size"], look.get("light_reach", INF), look["petals"], look["length"],
			look.get("petal_life", 0.05), look.get("petal_hold", 0.0), 1.0 if weapon_class == AwWeaponSound.SNIPER else 0.0])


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
