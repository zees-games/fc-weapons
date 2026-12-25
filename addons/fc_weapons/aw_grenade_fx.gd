class_name AwGrenadeFx
extends RefCounted

## Client visuals of the utility grenades through gs-fx: smoke and fire clouds, and the blind flash the player's flash settings cap.
## The cloud scenes ship in this addon's `fx/` folder; [method add_defs] takes another folder only to override them.

const SMOKE_ID := &"smoke_cloud"
const FIRE_ID := &"fire_cloud"
const BLIND_ID := &"blind_flash"
const BLIND_MIN_MS := 250
const BLIND_MAX_MS := 10000
## Where this script lives, so the cloud scenes are found wherever the addon is linked.
const FX_DIR := "res://addons/fc_weapons/fx"
## A cloud's lifetime on the old path, where a timer frees it sooner.
const CLOUD_LIFETIME_MS := 30000
const POOL_CVAR := &"cl_fx_pool"
const POOL_ARG := "--cl_fx_pool="

## `cl_fx_pool`: the clouds come from gs-fx's scene pool (level 13) and go back to it when they end (their
## lifetime is the cloud's seconds). False is the old path: each cloud instanced, then freed by a timer.
## `--cl_fx_pool=0` on the command line, or [method configure_pool] from a host's console var.
static var pool_clouds := _pool_from_cmdline()


## The three defs; [param fx_dir] holds `smoke_cloud.tscn` and `fire_cloud.tscn` (empty: the addon's own).
static func defs(fx_dir: String = "") -> Array[GSFxDef]:
	if fx_dir.is_empty():
		fx_dir = own_dir()
	var out: Array[GSFxDef] = []
	for id: StringName in [SMOKE_ID, FIRE_ID]:
		var cloud := GSFxDef.new()
		cloud.id = id
		cloud.scene_path = "%s/%s.tscn" % [fx_dir, id]
		cloud.lifetime_ms = CLOUD_LIFETIME_MS
		cloud.cost = 10
		cloud.priority = 80
		cloud.max_distance = 120.0
		_set_pooled(cloud, pool_clouds)
		out.append(cloud)

	var blind := GSFxDef.new()
	blind.id = BLIND_ID
	blind.kind = GSFxDef.Kind.SCREEN
	blind.flash_peak = 1.0
	blind.flash_decay_ms = 2500
	out.append(blind)
	return out


## The addon's `fx/` folder, from this script's own path.
static func own_dir() -> String:
	var here: String = (AwGrenadeFx as Script).resource_path
	return here.get_base_dir().path_join("fx") if not here.is_empty() else FX_DIR


static func add_defs(catalogue: GSFxCatalogue, fx_dir: String = "") -> void:
	for def in defs(fx_dir):
		catalogue.add(def)


## How long the white takes to fade for a blind of [param seconds].
static func flash_decay_ms(seconds: float) -> int:
	return clampi(int(seconds * 1000.0), BLIND_MIN_MS, BLIND_MAX_MS)


## `cl_fx_pool`: [param on] pools the clouds of [param fx]'s catalogue; off builds and frees each as before and drops
## the instances its pool holds. [param fx] may be null (only the next [method defs] follow).
static func configure_pool(fx: GSFxManager, on: bool) -> void:
	pool_clouds = on
	if fx == null or fx.catalogue == null:
		return
	for id: StringName in [SMOKE_ID, FIRE_ID]:
		_set_pooled(fx.catalogue.find(id), on)
	if not on:
		fx.clear_pool()


## Whether [param def] is pooled now (gs-fx scene pooling, level 13).
static func is_pooled(def: GSFxDef) -> bool:
	return def != null and def.pooled


## Sets gs-fx scene pooling (level 13) on [param def].
static func _set_pooled(def: GSFxDef, on: bool) -> void:
	if def != null:
		def.pooled = on


static func _pool_from_cmdline() -> bool:
	var key := POOL_ARG
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(key):
			return a.get_slice("=", 1) not in ["0", "false", "off"]
	return true


## Shows an [signal GSUtilityZones.effect] on [param fx]; a blind only for [param own_id]. Returns the cloud, or null.
# hot-script: one call per grenade effect, not per tick
static func show(fx: GSFxManager, tree: SceneTree, info: Dictionary, own_id: int) -> Node:
	if fx == null or fx.catalogue == null:
		return null

	var seconds := float(info["seconds"])
	var strength := clampf(float(info.get("strength", 1.0)), 0.0, 1.0)
	match int(info["fx"]):
		GSUtilityZones.Fx.BLIND:
			var def := fx.catalogue.find(BLIND_ID)
			if int(info["victim"]) == own_id and def != null:
				# The decay is set per flash: it is how long this blind lasts.
				def.flash_decay_ms = flash_decay_ms(seconds)
				def.flash_peak = maxf(strength, 0.05)
				var _shown := fx.flash(BLIND_ID)
		GSUtilityZones.Fx.SMOKE, GSUtilityZones.Fx.FIRE:
			var id := SMOKE_ID if int(info["fx"]) == GSUtilityZones.Fx.SMOKE else FIRE_ID
			var scale := Vector3.ONE * float(info["radius"]) * 0.5
			var def := fx.catalogue.find(id)
			var pooled := is_pooled(def)
			if def != null:
				# Pooled, the manager retires the cloud when it ends and keeps it for the next one: nobody holds it,
				# so its lifetime is this cloud's seconds (set per cloud, as the blind's decay is). Otherwise a
				# timer frees it, and the manager's own lifetime is only the backstop.
				def.lifetime_ms = maxi(0, int(seconds * 1000.0)) if pooled else CLOUD_LIFETIME_MS
			var cloud := fx.spawn(id, Transform3D(Basis.IDENTITY.scaled(scale), info["position"]))
			if cloud != null and id == FIRE_ID:
				_burn(cloud.get_parent(), tree, StringName(info.get("weapon", &"")), info["position"], seconds)  # perf-lint: allow alloc one per fire cloud
			if cloud != null and tree != null and not pooled:
				tree.create_timer(seconds).timeout.connect(func() -> void:
					if is_instance_valid(cloud):
						cloud.queue_free())
			return cloud
	return null


## [param weapon]'s burning loop at [param at] for [param seconds]; nothing without one (AwGrenadeSound.set_fire_loop).
static func _burn(parent: Node, tree: SceneTree, weapon: StringName, at: Vector3, seconds: float) -> AudioStreamPlayer3D:
	var loop := AwGrenadeSound.fire_loop(weapon)
	if loop == null or parent == null or tree == null:
		return null
	var voice := AudioStreamPlayer3D.new()
	voice.stream = loop
	voice.bus = &"SFX"
	voice.unit_size = 8.0
	voice.max_distance = 60.0
	voice.finished.connect(voice.play)
	parent.add_child(voice)
	voice.global_position = at
	voice.play()
	tree.create_timer(seconds).timeout.connect(func() -> void:
		if is_instance_valid(voice):
			voice.queue_free())
	return voice
