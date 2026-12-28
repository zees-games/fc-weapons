@tool
extends "aw_weapon_rig_reload.gd"

## Setup half of [AwWeaponRig], split out for file size: finding the carrier, the arsenal and the
## presentation nodes a rig drives. Behaviour lives in [AwWeaponRig], which extends this.

const CHANNEL := "aw.rig"
const FX_SCRIPT := "res://addons/fc_weapons/view/aw_shot_fx.gd"

const BASH_BEHAVIOUR := "res://addons/fc_weapons/behaviour/aw_weapon_bash.gd"
const AwApi := preload("../fc_weapons_api.gd")
const GSWeaponApi := preload("res://addons/gs_weapon/gs_weapon_api.gd")

## Layers the wall probe stops on beyond the shot mask: set it to what stops the carrier (clip brushes and fences a shot passes), so the gun lowers at them.
@export_flags_3d_physics var wall_extra_mask: int = 0:
	set(v):
		if v != wall_extra_mask and arsenal != null:
			arsenal._bump_revision()  # what holds a copy of the arsenal holds this mask too
		wall_extra_mask = v
		if _view != null and _fx != null:
			_view.wall_mask = _fx.collision_mask | v


## Parts of the tick that gs-sim's [code]GSSimRigTurn[/code] runs; an override of one is never called.
const _MOVED: PackedStringArray = ["_simulate_aimed", "_can_aim", "_aim_along_sprint_barrel", "_aim_along_wall_barrel",
	"_advance_bash", "_idle_tick", "_idle_before", "_idle_after", "_cool_before", "_cool_after", "_quiet_tick",
	"_spent", "_deploy_fraction", "_deploy_per_tick", "_reload_fraction", "_charge_fraction", "_strain_fraction",
	"_per_round_sound", "_spin_sound"]


## Builds everything and validates the catalogue. Safe to call twice.
func setup() -> GSResult:
	if _ready_for_use:
		return GSResult.success(null)

	if GSWeaponApi.LEVEL < AwApi.GS_WEAPON_MIN:
		return GSResult.fail(GSError.CODE_STATE, "fc-weapons needs gs-weapon API %d or newer, this one is %d: update addons/gs_weapon." % [AwApi.GS_WEAPON_MIN, GSWeaponApi.LEVEL])

	var res := _resolve_arsenal()
	if not res.ok:
		return res.wrap("The rig could not find or build an arsenal.")

	arsenal.catalogue = catalogue if catalogue != null else AwWeaponCatalogue.catalogue()
	arsenal.tick_rate = tick_rate
	arsenal.authority = authority

	var ready_res := arsenal.setup()
	if not ready_res.ok:
		return ready_res

	if allow_bash:
		var script: Variant = load(BASH_BEHAVIOUR)
		if script is Script:
			_bash = (script as Script).new()

	_resolve_carrier()
	if not arsenal.idle_posture.is_valid():
		arsenal.idle_posture = _posture_now
	_resolve_presentation()
	_connect_arsenal()

	GSNativeHooks.moved(self, GSNativeHooks.stock(self, "aw_weapon_rig.gd"), _MOVED, "weapon rig", "_record_use, _advance_charge or _update_presentation")
	_ready_for_use = true
	return GSResult.success(null)


func _resolve_arsenal() -> GSResult:
	if arsenal_ref != null:
		var found := arsenal_ref.resolve(self)
		if found.ok and found.value is GSWeaponArsenal:
			arsenal = found.value
			return GSResult.success(null)

	arsenal = GSWeaponArsenal.new()
	arsenal.name = "Arsenal"
	add_child(arsenal)
	return GSResult.success(null)


## Who is carrying this: not presentation, so it must not be skipped on a server.
## A null player makes [method GSWeaponPlayerBridge.context_for] return defaults, so every shot traces from the world origin.
## Nothing else reports it: the weapon fires and the counters move, but hit registration finds nothing.
func _resolve_carrier() -> void:
	if player_ref == null:
		return

	var player := player_ref.resolve(self)

	if player.ok:
		_player = player.value
		return

	# Loud, because a carrier that cannot be found is a carrier that shoots the map.
	GSLog.warn(CHANNEL, "the rig could not find the player carrying it", {
		"why": player.error.message,
		"consequence": "shots resolve from the world origin",
	})


# hot-script: once per setup, connects nodes and signals
func _resolve_presentation() -> void:
	if role == Role.SERVER:
		return

	if role == Role.LOCAL and view_model_ref != null:
		var view := view_model_ref.resolve(self)
		if view.ok and view.value is Node3D and view.value.has_method(&"on_landed"):  # perf-lint: allow dynamic_call once per rig build
			_view = view.value
			_view.ads_rules = ads_rules
			# The bolt's and the pump's own sounds, after a shot.
			if not _view.cycle_cue.is_connected(_on_reload_cue):
				_view.cycle_cue.connect(_on_reload_cue)
			if not _view.part_thrown.is_connected(_on_part_thrown):
				_view.part_thrown.connect(_on_part_thrown)
			# Cvars bound before the view model existed keep their object.
			if _standalone_feel != null:
				_view.feel_rules = _standalone_feel

	if world_model_ref != null:
		var world := world_model_ref.resolve(self)
		if world.ok and world.value is Node3D and world.value.has_method(&"attach_to"):  # perf-lint: allow dynamic_call once per rig build
			_world = world.value

	# Only a first-person rig draws its own shots. Without a view model there is no muzzle
	# this rig owns, and the world model draws them from the hand instead.
	if effects and _view != null:
		_fx = load(FX_SCRIPT).new()
		_fx.name = "ShotFx"
		_fx.first_person = true
		_fx.catalogue = catalogue
		add_child(_fx)
		_fx.exclude_carrier(_player)
		rig_epoch += 1
		_view.wall_mask = _fx.collision_mask | wall_extra_mask


func _connect_arsenal() -> void:
	arsenal.reload_started.connect(_on_reload_started)
	arsenal.reload_finished.connect(_on_reload_finished)
	arsenal.switched.connect(_on_switched)
	arsenal.dry_used.connect(_on_dry_used)
	arsenal.fire_mode_changed.connect(_on_fire_mode_changed)


## The motion-only context an idle tick hands the arsenal (see [member GSWeaponArsenal.idle_posture]).
func _posture_now() -> GSWeaponContext:
	var ctx := GSWeaponPlayerBridge.posture_for(_player, _last_tick)
	ctx.authority = authority
	return ctx
