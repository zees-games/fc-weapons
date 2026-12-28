class_name AwAdsRules
extends Resource

## Aiming down sights, as a server owner sets it: one default profile and overrides by weapon id, assigned as `rig.ads_rules = AwAdsRules.load_config()`.
## Spread and move speed apply in [AwWeaponRig] from the command's aim bit (server and prediction alike); time, zoom, sway and toggle are the view model's.
## Layered through [GSAddonConfig] (`cfg/addons/fc_weapons/*.yml`, env, argv); shape: `ads: {default: {zoom: 0.0}, weapons: {sniper: {zoom: 0.25}}}`.

const ScopeView := preload("res://addons/gs_weapon/view/gs_weapon_scope_view.gd")

## The keys the simulation reads (spread, move speed, whether aiming exists). A client predicts with
## them, so they are replicated; the rest is the view model's own and stays local.
const PREDICTED := ["enabled", "aim_time", "move_speed_multiplier", "spread_multiplier", "recoil_multiplier", "quickscope_fire_min", "scope_mode"]

## The replicated cvar holding [method to_wire].
const CVAR := "aw_ads_rules"

## GSClientLink skips a replicated cvar over 1024 bytes without a word; warn from here.
const WIRE_WARN_BYTES := 1000

const CHANNEL := "aw.ads"
const ADDON := "fc_weapons"

## Every key, its default and its range. `aim_time` and `zoom` of 0 mean "the weapon's art".
const SPECS := {
	"enabled": {"default": true},
	"aim_time": {"default": 0.0, "min": 0.0, "max": 2.0},
	"zoom": {"default": 0.0, "min": 0.0, "max": 1.0},
	# A scope's two zoom levels as fields of view in degrees (the art's AWP 40 and 10, scout 40 and 15); 0 takes the art's.
	"zoom_level_1": {"default": 0.0, "min": 0.0, "max": 90.0},
	"zoom_level_2": {"default": 0.0, "min": 0.0, "max": 90.0},
	"move_speed_multiplier": {"default": 0.8, "min": 0.05, "max": 1.0},
	"spread_multiplier": {"default": 0.6, "min": 0.0, "max": 1.0},
	"recoil_multiplier": {"default": 0.6, "min": 0.0, "max": 1.0},
	"sway_multiplier": {"default": 0.5, "min": 0.0, "max": 1.0},
	"toggle": {"default": false},
	"quickscope_fire_min": {"default": 0.0, "min": 0.0, "max": 1.0},
	# 0 lets each client choose its scope view; 1 forces the partial scope lens, 2 the full-screen scope.
	"scope_mode": {"default": 0, "min": 0, "max": 2},
	"scope_fade_start": {"default": 0.6, "min": 0.0, "max": 0.99},
	"scope_lens_min": {"default": 0.3, "min": 0.05, "max": 1.0},
	"view_scale": {"default": 2.0, "min": 0.5, "max": 4.0},
	"view_shift_x": {"default": 0.12, "min": -0.5, "max": 0.5},
	"view_shift_y": {"default": -0.10, "min": -0.5, "max": 0.5},
	"view_shift_z": {"default": -0.15, "min": -0.5, "max": 0.5},
	"thrown_span": {"default": 0.31, "min": 0.05, "max": 1.0},
	"hip_cant": {"default": 0.3, "min": 0.0, "max": 1.0},
	"hip_lean": {"default": 25.0, "min": -30.0, "max": 60.0},
	# FC: the hip barrel crosses the crosshair 20 m out, so the gun points forward; a near zero turns it across the screen
	"hip_zero": {"default": 20.0, "min": 0.0, "max": 200.0},
	# Hip place by where the gun is drawn: the grip at (`hip_fit_grip_x`, `hip_fit_grip_y`) on a 0..1 screen, y down, as deep as
	# puts the muzzle `hip_fit_muzzle_y` down. `hip_fit_muzzle_x` (0 = off) slides the grip so every bore has a like slope, held
	# to the judge's straight band by `aw_selftest_hip_cover.gd`; a row's own `hip_fit_grip_x` wins. Off, hold + view_shift place it.
	"hip_fit": {"default": true},
	"hip_fit_grip_x": {"default": 0.75, "min": 0.0, "max": 1.0},
	"hip_fit_grip_y": {"default": 0.88, "min": 0.0, "max": 1.2},
	"hip_fit_muzzle_y": {"default": 0.60, "min": 0.3, "max": 1.0},
	"hip_fit_muzzle_x": {"default": 0.655, "min": 0.0, "max": 1.0},
	# How far in front of the eye every corner of the fitted model's box stays (metres); a shoulder-carried tube sets it below 0,
	# its rear beside the head.
	"hip_fit_clear": {"default": 0.05, "min": -1.0, "max": 0.5},
	# The most of the frame's width and height a fitted gun's box covers at the hip, through the hands' lens; a bigger one is
	# sunk (the bottom edge clips its stock) and drawn smaller about its muzzle (`AwHipHold.covered`). 0 = no limit. The minigun drew 0.65 of the width, the quad launcher
	# 0.59 of the height, over the HUD's column.
	"hip_cover_w": {"default": 0.42, "min": 0.0, "max": 1.0},
	"hip_cover_h": {"default": 0.5, "min": 0.0, "max": 1.0},
	# One size for every gun at the hip: one drawn smaller than this (`view_scale` per metre to the firing hand; the bullpup's
	# own is 2.0) is brought nearer until it matches, within `hip_cover_*` and the muzzle's place. 0 = off.
	"hip_mag": {"default": 2.0, "min": 0.0, "max": 5.0},
	# The furthest right and down (0..1 screen) the firing hand's grip point is drawn at the hip; past it the gun is drawn smaller
	# about its muzzle (`AwHipHold.grip_kept`), 0 = no limit, so the firing hand stays in view and clear of a bottom-right HUD
	# (slot rack x 0.875+, ammo box x 0.82+). Too tight a default shrinks every gun and draws the derringer under 0.23 heights.
	"hip_grip_most_x": {"default": 0.86, "min": 0.0, "max": 1.2},
	"hip_grip_most_y": {"default": 0.97, "min": 0.0, "max": 1.2},
	# The hands' lens (vertical degrees) the menu's `viewmodel_fov` draws at and the hip place is fitted under: 65 across a 4:3
	# frame (51 vertical). Under a 90-degree lens a short gun sits so close its grip-to-muzzle line reads as a cant.
	# 0 keeps that 90-degree lens. The world camera is not touched.
	"hands_fov": {"default": 51.0, "min": 0.0, "max": 120.0},
	"hit_flinch_multiplier": {"default": 1.0, "min": 0.0, "max": 5.0},
	"sight_dot": {"default": 0.15, "min": 0.0, "max": 1.0},
	"sight_cut": {"default": 2.0, "min": 0.0, "max": 15.0},
	# The hole's angular radius for a marked iron sight (its own rear and front), -1 = `sight_cut`. The cut takes every
	# triangle it touches: 2 degrees took the rifle's whole rear leaf, the LMG's ladder and its carry handle's legs, and
	# left the grip and a side lever floating.
	"iron_cut": {"default": -1.0, "min": -1.0, "max": 15.0},
	# Metres of the model past the rear mark where an iron sight's hole begins (-1: at the eye): keeps the rear sight's stem.
	"iron_cut_past": {"default": -1.0, "min": -1.0, "max": 1.0},
	# Metres from the eye to the rear sight when aimed at this size, where the art's own relief lets the back end fill
	# the lower view (0: the art's own). Never brings the gun nearer.
	"aim_relief": {"default": 0.0, "min": 0.0, "max": 2.0},
	# How much bigger the aimed picture is drawn, about the view's centre (1: as modelled). Scopes are not magnified.
	"aim_zoom": {"default": 1.8, "min": 1.0, "max": 3.0},
	# Whether the arms are still drawn when aimed. Off, no glove or grip stands under the sights.
	"aim_arms": {"default": false},
	"strafe_tilt": {"default": -1.0, "min": -1.0, "max": 3.0},
	"strafe_yaw": {"default": -1.0, "min": -1.0, "max": 3.0},
	"strafe_aimed": {"default": -1.0, "min": -1.0, "max": 1.0},
	"strafe_response": {"default": -1.0, "min": -1.0, "max": 4.0},
	"wall_reach": {"default": 1.0, "min": 0.0, "max": 3.0},
	"wall_margin": {"default": 0.03, "min": 0.0, "max": 0.3},
	"wall_stiffness": {"default": 160.0, "min": 10.0, "max": 1000.0},
	"wall_damping": {"default": 20.0, "min": 1.0, "max": 100.0},
	"wall_push": {"default": 1.0, "min": 0.0, "max": 4.0},
	"wall_nudge": {"default": 0.6, "min": 0.0, "max": 4.0},
	"wall_max": {"default": 0.34, "min": 0.0, "max": 1.0},
	"wall_floor_look": {"default": 40.0, "min": 0.0, "max": 90.0},
	"wall_lean": {"default": 1.0, "min": 0.0, "max": 3.0},
	"wall_spread": {"default": 0.1, "min": 0.0, "max": 0.5},
	"wall_lean_rate": {"default": 10.0, "min": 1.0, "max": 60.0},
	"wall_cast": {"default": 0.08, "min": 0.0, "max": 0.4},
	"wall_impulse": {"default": 1.0, "min": 0.0, "max": 4.0},
	"wall_shot": {"default": true},
	"red_dot": {"default": false},
	"red_dot_window": {"default": 4.0, "min": 0.5, "max": 20.0},
	"red_dot_size": {"default": 0.25, "min": 0.02, "max": 1.0},
	"red_dot_brightness": {"default": 4.0, "min": 0.0, "max": 16.0},
	"red_dot_color": {"default": "#ff2a1a"},
	"red_dot_hip": {"default": true},
}

## The profile every weapon without an override uses.
var base: Dictionary = defaults()
## Weapon id (String) -> only the keys that weapon changes.
var weapons: Dictionary = {}
## Weapon id (String) -> keys a weapon's own profile sets (`extra: params: ads:`); below the server's `weapons`, above the default.
var def_rows: Dictionary = {}
## Counts every change made through this class ([method set_value], [method set_def_row], [method adopt_wire]); the
## resolved values below are kept until it moves. Code that writes [member base], [member weapons] or [member def_rows]
## in place calls [method touch].
var revision := 0
## False reads every value through the rows each call (the uncached path, kept for parity checks).
static var cache_values := true
## Weapon id -> key -> resolved value, valid for [member _cache_rev]; and weapon id -> [method wall_for]'s numbers.
var _cache: Dictionary[StringName, Dictionary] = {}
var _wall_cache: Dictionary[StringName, Dictionary] = {}
var _aim_rows: Dictionary[StringName, Array] = {}
var _view_rows: Dictionary[StringName, Array] = {}
var _cache_rev := -1


static func defaults() -> Dictionary:
	var out := {}
	for key: String in SPECS:
		out[key] = SPECS[key]["default"]
	return out


## Reads the layered config; a bad file is logged and the defaults stand.
static func load_config(addon: String = ADDON) -> AwAdsRules:
	var rules := AwAdsRules.new()
	var res := GSAddonConfig.load_dir(addon, {"ads": {"default": defaults(), "weapons": {}}})
	if not res.ok:
		GSLog.warn(CHANNEL, "ads config refused", {"error": str(res.error)})
		return rules
	rules.apply_tree(GSAddonConfig.get_value(res.value, "ads", {}) as Dictionary)
	return rules


## Applies an `ads` tree (`default` and `weapons`). A key outside its range or of the wrong type
## is refused with a log line and the rest stands.
func apply_tree(tree: Dictionary) -> void:
	var def: Variant = tree.get("default", {})
	if def is Dictionary:
		for key: String in (def as Dictionary):
			var _ok := set_value(&"", key, (def as Dictionary)[key])
	var per: Variant = tree.get("weapons", {})
	if per is Dictionary:
		for id: Variant in (per as Dictionary):
			var row: Variant = (per as Dictionary)[id]
			if row is Dictionary:
				for key: String in (row as Dictionary):
					var _ok := set_value(StringName(str(id)), key, (row as Dictionary)[key])


## Sets one key on the default (empty [param id]) or on a weapon. False when refused.
func set_value(id: StringName, key: String, value: Variant) -> bool:
	if not SPECS.has(key):
		GSLog.warn(CHANNEL, "unknown ads key", {"key": key, "weapon": id})
		return false
	var spec: Dictionary = SPECS[key]
	var clean: Variant = null
	if spec["default"] is bool:
		if value is bool:
			clean = value
	elif spec["default"] is String:
		if value is String and Color.html_is_valid(value):
			clean = value
	elif (value is float or value is int) and is_finite(float(value)):
		var number := float(value)
		if number >= float(spec["min"]) and number <= float(spec["max"]):
			clean = number
	if clean == null:
		GSLog.warn(CHANNEL, "ads value refused", {"key": key, "value": str(value), "weapon": id})
		return false
	if id == &"":
		base[key] = clean
	else:
		var row: Dictionary = weapons.get(String(id), {})
		row[key] = clean
		weapons[String(id)] = row
	revision += 1
	return true


## Drops the resolved values after [member base], [member weapons] or [member def_rows] were changed in place.
func touch() -> void:
	revision += 1


## The effective value of [param key] for [param id]: its override, else the default. Resolved once per
## [member revision] and weapon (the view reads a dozen of these a frame).
func value_for(id: StringName, key: String) -> Variant:
	if not cache_values:
		return _value_now(id, key)
	if _cache_rev != revision:
		_cache.clear()
		_wall_cache.clear()
		_aim_rows.clear()
		_view_rows.clear()
		_cache_rev = revision
	var row: Dictionary = _cache.get(id, _NO_ROW)
	if row.is_empty():
		row = {}
		_cache[id] = row
	if row.has(key):
		return row[key]
	var v: Variant = _value_now(id, key)
	row[key] = v
	return v


## What a view model built for [param id] depends on here, for its key: every value as [param id] reads it. Other weapons' rows
## and the caches are left out: with them in it, reading any weapon's value made every kept build stale.
func build_key(id: StringName) -> String:
	var parts := PackedStringArray([str(hands_fov())])
	for key: String in SPECS:
		parts.append(str(value_for(id, key)))
	return ",".join(parts)


const _NO_ROW: Dictionary = {}  # perf-lint: allow untyped_array a row holds any spec's value


func _value_now(id: StringName, key: String) -> Variant:
	var name := String(id)
	if not _def_row_from.has(name):
		_seed_def_row(id)
	var row: Dictionary = weapons.get(name, _NO_ROW)  # perf-lint: allow untyped_array a row holds any spec's value
	if row.has(key):
		return row[key]
	var own: Dictionary = def_rows.get(name, _NO_ROW)  # perf-lint: allow untyped_array a row holds any spec's value
	return own.get(key, base.get(key, SPECS[key]["default"]))


## Weapon id (String) -> the row [method set_def_row] last cleaned for it, as given.
var _def_row_from: Dictionary = {}


## A weapon no rig has handed its def row yet reads this pack's own row (the `ads` its def is built with,
## [method AwWeaponArt.wall_row]); a rig's [method set_def_row] replaces it. Without it a gun only drawn, never held, took
## the SPECS hip place: a kill replay drew the Machine Pistol's and Battle Rifle's firing hand off the frame (footage-1217).
func _seed_def_row(id: StringName) -> void:
	var plain := String(id).trim_prefix(AwWeaponArt.ID_PREFIX) if not AwWeaponArt.WEAPONS.has(id) else String(id)
	set_def_row(id, AwWeaponArt.wall_row(StringName(plain)))


## Takes a weapon def's `params["ads"]` as that weapon's profile-owned values; keys out of range or unknown are dropped.
func set_def_row(id: StringName, row: Variant) -> void:
	# The rig calls this every firing tick with the same row: checking it again built a whole AwAdsRules each time.
	var key_id := String(id)
	if _def_row_from.has(key_id) and _def_row_from[key_id] == row:
		return
	_def_row_from[key_id] = row.duplicate(true) if row is Dictionary else row
	var clean := {}
	if row is Dictionary:
		var scratch := AwAdsRules.new()
		for key: String in (row as Dictionary):
			if scratch.set_value(&"x", key, (row as Dictionary)[key]):
				clean[key] = scratch.weapons["x"][key]
	if clean.is_empty():
		def_rows.erase(String(id))
	else:
		def_rows[String(id)] = clean
	revision += 1


func enabled_for(id: StringName) -> bool:
	return bool(value_for(id, "enabled"))


func toggle_for(id: StringName) -> bool:
	return bool(value_for(id, "toggle"))


## Seconds from hip to sight; [param art_time] is the weapon's own, used when the profile says 0.
func aim_time_for(id: StringName, art_time: float) -> float:
	var t := float(value_for(id, "aim_time"))
	return t if t > 0.0 else art_time


## The field-of-view multiplier at full aim; [param art_zoom] when the profile says 0.
func zoom_for(id: StringName, art_zoom: float) -> float:
	var z := float(value_for(id, "zoom"))
	return z if z > 0.0 else art_zoom


## The scope's zoom levels in degrees: the art's [param art_levels], each replaced by the profile's `zoom_level_1` and `zoom_level_2` when above 0.
func zoom_levels_for(id: StringName, art_levels: Array) -> Array:
	var out := art_levels.duplicate()
	for i in 2:
		var d := float(value_for(id, "zoom_level_%d" % (i + 1)))
		if d <= 0.0:
			continue
		while out.size() <= i:
			out.append(d)
		out[i] = d
	return out


## The walk speed multiplier while aiming (1 when this weapon cannot aim).
func move_speed_for(id: StringName) -> float:
	return float(value_for(id, "move_speed_multiplier")) if enabled_for(id) else 1.0


func spread_for(id: StringName) -> float:
	return float(value_for(id, "spread_multiplier")) if enabled_for(id) else 1.0


## What is left of the recoil kick at full aim.
func recoil_for(id: StringName) -> float:
	return float(value_for(id, "recoil_multiplier"))


## What is left of the sway and bob at full aim, on top of `mp_vm_aim_steadiness`.
func sway_for(id: StringName) -> float:
	return float(value_for(id, "sway_multiplier"))


## How much bigger than the art's own hip scale the gun is drawn (aimed, the sight still lines up).
func view_scale_for(id: StringName) -> float:
	return float(value_for(id, "view_scale"))


## The aimed picture's magnification, see `aim_zoom` in [constant SPECS].
# hot-script: rules one setting looked up by weapon id
func aim_zoom_for(id: StringName) -> float:
	return float(value_for(id, "aim_zoom"))


## Whether the arms are drawn aimed, see `aim_arms` in [constant SPECS].
# hot-script: rules one setting looked up by weapon id
func aim_arms_for(id: StringName) -> bool:
	return bool(value_for(id, "aim_arms"))


## How far into the aim-in (0 to 1) the weapon may fire: 0 fires at any moment (a quick scope), 1 only once fully aimed.
func quickscope_fire_min_for(id: StringName) -> float:
	return float(value_for(id, "quickscope_fire_min"))


## The scope view the server restricts clients to: 0 their own choice, 1 the lens on screen, 2 the full-screen scope.
func scope_mode_for(id: StringName) -> int:
	return int(value_for(id, "scope_mode"))


## The mode a client gets: the server's when it sets one, else [param wanted], clamped to 1 or 2.
func resolve_scope_mode(id: StringName, wanted: int) -> int:
	var forced := scope_mode_for(id)
	return ScopeView.resolve(wanted, forced)


## Aim-in progress at which a scope's black surround starts to fade in; it is full at 1.
func scope_fade_start_for(id: StringName) -> float:
	return float(value_for(id, "scope_fade_start"))


## The scope lens's size at the start of the aim-in, as a share of its full size; it grows to 1.
func scope_lens_min_for(id: StringName) -> float:
	return float(value_for(id, "scope_lens_min"))


## Metres the longest side of a thrown weapon's model is drawn at, so a small model and a large one fill the same share of the screen.
func thrown_span_for(id: StringName) -> float:
	return float(value_for(id, "thrown_span"))


## How much of the art's hip roll is kept: 1 is the table's full cant, 0 holds the gun upright.
func hip_cant_for(id: StringName) -> float:
	return float(value_for(id, "hip_cant"))


## Degrees the barrel leans toward the screen's middle at the hip, as drawn. The view model turns the gun to it.
func hip_lean_for(id: StringName) -> float:
	return float(value_for(id, "hip_lean"))


## Metres out at which the hip barrel crosses the screen's centre; 0 stands it up by `hip_lean` instead.
func hip_zero_for(id: StringName) -> float:
	return float(value_for(id, "hip_zero"))


## Whether [param id]'s hip place is fitted by where it is drawn (see `hip_fit` in [constant SPECS]).
func hip_fit_for(id: StringName) -> bool:
	return bool(value_for(id, "hip_fit"))


## [param id]'s hip place as (grip x, grip y, muzzle y) on a 0..1 screen, y down (see `hip_fit_*` in [constant SPECS]).
func hip_fit_place_for(id: StringName) -> Vector3:
	return Vector3(float(value_for(id, "hip_fit_grip_x")), float(value_for(id, "hip_fit_grip_y")), float(value_for(id, "hip_fit_muzzle_y")))


## Where across the screen [param id]'s hip muzzle is drawn (the grip slides to put it there); 0 when off or when the row
## writes its own `hip_fit_grip_x`, in the config's rows or the weapon def's own `ads` row (see `hip_fit_muzzle_x` in
## [constant SPECS]); a config row's written `hip_fit_muzzle_x` still wins over the def row's grip.
func hip_fit_muzzle_x_for(id: StringName) -> float:
	var name := String(id)
	var row: Dictionary = weapons.get(name, _NO_ROW)  # perf-lint: allow untyped_array a row holds any spec's value
	if row.has("hip_fit_grip_x"):
		return 0.0
	if not _def_row_from.has(name):
		_seed_def_row(id)
	if not row.has("hip_fit_muzzle_x") and def_rows.get(name, _NO_ROW).has("hip_fit_grip_x"):
		return 0.0
	return float(value_for(id, "hip_fit_muzzle_x"))


## The most of the frame (width, height) [param id]'s fitted gun covers at the hip; 0 = no limit (see `hip_cover_*` in [constant SPECS]).
func hip_cover_for(id: StringName) -> Vector2:
	return Vector2(float(value_for(id, "hip_cover_w")), float(value_for(id, "hip_cover_h")))


## The size every gun is brought up to at the hip, see `hip_mag` in [constant SPECS].
# hot-script: rules one setting looked up by weapon id
func hip_mag_for(id: StringName) -> float:
	return float(value_for(id, "hip_mag"))


## The furthest right and down [param id]'s firing hand is drawn at the hip; 0 = no limit (see `hip_grip_most_*` in [constant SPECS]).
func hip_grip_most_for(id: StringName) -> Vector2:
	return Vector2(float(value_for(id, "hip_grip_most_x")), float(value_for(id, "hip_grip_most_y")))


## How far in front of the eye [param id]'s fitted box stays (see `hip_fit_clear` in [constant SPECS]).
func hip_fit_clear_for(id: StringName) -> float:
	return float(value_for(id, "hip_fit_clear"))


## The hands' lens the authored view-model setting draws at, vertical degrees (see `hands_fov` in [constant SPECS]); 0 rules give the 90-degree reference.
func hands_fov() -> float:
	return lens_of(float(value_for(&"", "hands_fov")))


## The same with no rules at all.
static func default_hands_fov() -> float:
	return lens_of(float(SPECS["hands_fov"]["default"]))


## A `hands_fov` value as a lens: 0 (or less than a degree) is the 90-degree reference the poses were first written under.
static func lens_of(value: float) -> float:
	return value if value >= 1.0 else GSViewLens.REFERENCE_FOV


## The hip place with no rules at all: the [constant SPECS] defaults.
static func default_hip_fit_place() -> Vector3:
	return Vector3(float(SPECS["hip_fit_grip_x"]["default"]), float(SPECS["hip_fit_grip_y"]["default"]), float(SPECS["hip_fit_muzzle_y"]["default"]))


## How much a hit shakes the view and wobbles the aim while this weapon is held, on top of the server's `sv_hit_*` numbers: 0 steady, 1 as set.
func hit_flinch_for(id: StringName) -> float:
	return float(value_for(id, "hit_flinch_multiplier"))


## Degrees of the glowing dot on a model's own front post when aimed; 0 draws none.
func sight_dot_for(id: StringName) -> float:
	return float(value_for(id, "sight_dot"))


## Degrees of the see-through hole cut along the aim line through the gun's own rear sight or housing; 0 cuts none.
func sight_cut_for(id: StringName) -> float:
	return float(value_for(id, "sight_cut"))


## The red-dot sight for [param id] (on when the art or this profile says so): `{window, size, brightness, color, on, hip}`, window and size
## in degrees; `hip` false hides its housing and rim at the hip too (a gun whose top sits well under its sight line, where they float).
func red_dot_for(id: StringName) -> Dictionary:
	return {"window": float(value_for(id, "red_dot_window")), "size": float(value_for(id, "red_dot_size")),
		"brightness": float(value_for(id, "red_dot_brightness")), "color": Color.html(str(value_for(id, "red_dot_color"))),
		"on": bool(value_for(id, "red_dot")), "hip": bool(value_for(id, "red_dot_hip"))}


## Whether a shot leaves along the barrel the wall has pushed (server rule; false keeps it on the crosshair).
func wall_shot_for(id: StringName) -> bool:
	return bool(value_for(id, "wall_shot"))


## The wall response's numbers for [param id]: reach (share of the gun's real length), margin (m), stiffness, damping,
## push (back, with approach speed), nudge (up and sideways, slow), max (m), floor_look (degrees down before the floor counts), lean (strength of the tilt toward or away from where the gun meets the wall), spread (m, how far above, below and beside the muzzle the lean probes sample) lean_rate (1/s, how fast the lean eases), cast (m, radius of the sphere swept along the gun; 0 = rays only) and impulse (how far walking into the wall and strafing along it shove the gun).
## Kept per [member revision] and weapon: callers read it and must not change it.
func wall_for(id: StringName) -> Dictionary:
	if cache_values and _cache_rev == revision and _wall_cache.has(id):
		return _wall_cache[id]
	var out := {}
	for i in _WALL_KEYS.size():
		out[_WALL_KEYS[i]] = float(value_for(id, _WALL_FIELDS[i]))
	if cache_values:
		_wall_cache[id] = out
	return out


## What a tick of a rig reads for [param id], for gs-sim's [code]GSSimRigTurn[/code]: `[numbers, wall]` with the numbers
## enabled, aim time (0 = the art's), move speed, spread, recoil, quickscope fire minimum, view scale and wall shot, and
## [method wall_for]. Kept per [member revision] and weapon: callers read it and must not change it.
func aim_row_for(id: StringName) -> Array:
	if cache_values and _cache_rev == revision and _aim_rows.has(id):
		return _aim_rows[id]
	var numbers := PackedFloat64Array([float(enabled_for(id)), aim_time_for(id, 0.0), move_speed_for(id), spread_for(id),
		recoil_for(id), quickscope_fire_min_for(id), view_scale_for(id), float(wall_shot_for(id))])
	var out := [numbers, wall_for(id)]
	if cache_values:
		_aim_rows[id] = out
	return out


## What a frame of a view reads for [param id], for gs-sim's [code]GSSimViewAim[/code]: `[numbers, strafe]` with the numbers
## aim time (0 = the art's), sway and where the scope's picture starts, and [method strafe_for]. Kept as [method aim_row_for]'s is.
func view_row_for(id: StringName) -> Array:
	if cache_values and _cache_rev == revision and _view_rows.has(id):
		return _view_rows[id]
	var numbers := PackedFloat64Array([aim_time_for(id, 0.0), sway_for(id), scope_fade_start_for(id)])
	var out := [numbers, strafe_for(id)]
	if cache_values:
		_view_rows[id] = out
	return out


const _WALL_KEYS: Array[String] = ["reach", "margin", "stiffness", "damping", "push", "nudge", "max", "floor_look", "lean", "spread", "lean_rate", "cast", "impulse"]
const _WALL_FIELDS: Array[String] = ["wall_reach", "wall_margin", "wall_stiffness", "wall_damping", "wall_push", "wall_nudge", "wall_max",
	"wall_floor_look", "wall_lean", "wall_spread", "wall_lean_rate", "wall_cast", "wall_impulse"]


## This gun's strafe sway: tilt, yaw, aimed and response multipliers that its profile sets; a key left at -1 is absent, so the server's `mp_vm_strafe_*` value applies.
## [param into], when given, is cleared and filled instead of a new Dictionary (a caller asking every frame keeps one).
func strafe_for(id: StringName, into: Variant = null) -> Dictionary:
	var out: Dictionary = into if into is Dictionary else {}
	out.clear()
	for i in _STRAFE_KEYS.size():
		var v := float(value_for(id, _STRAFE_FIELDS[i]))
		if v >= 0.0:
			out[_STRAFE_KEYS[i]] = v
	return out


const _STRAFE_KEYS: Array[String] = ["tilt", "yaw", "aimed", "response"]
const _STRAFE_FIELDS: Array[String] = ["strafe_tilt", "strafe_yaw", "strafe_aimed", "strafe_response"]


## Metres added to the art's hip place (view space: +X right, +Y up, +Z toward the eye).
func view_shift_for(id: StringName) -> Vector3:
	return Vector3(float(value_for(id, "view_shift_x")), float(value_for(id, "view_shift_y")),
		float(value_for(id, "view_shift_z")))


## The simulation-side numbers as one canonical JSON line, for a replicated cvar or a handshake.
func to_wire() -> String:
	var d := {}
	for key: String in PREDICTED:
		d[key] = base.get(key, SPECS[key]["default"])
	var w := {}
	for id: String in weapons:
		var row := {}
		for key: String in PREDICTED:
			if (weapons[id] as Dictionary).has(key):
				row[key] = weapons[id][key]
		if not row.is_empty():
			w[id] = row
	return JSON.stringify({"d": d, "w": w}, "", true)


## A short hash of [method to_wire], to compare two ends cheaply.
func wire_hash() -> String:
	return to_wire().sha256_text().left(12)


## Replaces the simulation-side numbers with a server's [method to_wire]; false (state unchanged)
## when the text is not that. The view-side keys are left alone.
func adopt_wire(text: String) -> bool:
	# JSON.new().parse, not parse_string: a bad value from the wire is an answer here, not an engine error.
	var json := JSON.new()
	if json.parse(text) != OK:
		return false
	var parsed: Variant = json.data
	if not (parsed is Dictionary) or not ((parsed as Dictionary).get("d", {}) is Dictionary) or not ((parsed as Dictionary).get("w", {}) is Dictionary):
		return false
	if text == to_wire():
		return true
	for key: String in PREDICTED:
		base[key] = SPECS[key]["default"]
	for id: String in weapons:
		for key: String in PREDICTED:
			(weapons[id] as Dictionary).erase(key)
	var tree: Dictionary = parsed
	for key: String in tree["d"]:
		if key in PREDICTED:
			var _ok := set_value(&"", key, tree["d"][key])
	for id: String in tree["w"]:
		if tree["w"][id] is Dictionary:
			for key: String in tree["w"][id]:
				if key in PREDICTED:
					var _ok := set_value(StringName(id), key, tree["w"][id][key])
	revision += 1
	changed.emit()
	return true


## Registers the replicated cvar on the server ([param add] is the module's `add_cvar`, taking flags
## as a fourth argument; [param flags] should carry REPLICATED). Returns the cvars made.
func bind_cvars(add: Callable, flags: int = 0) -> Array:
	var size := to_wire().length()
	if size > WIRE_WARN_BYTES:
		GSLog.warn(CHANNEL, "ads rules too long to replicate; clients will not receive them", {"bytes": size, "limit": WIRE_WARN_BYTES})
	var made: Variant = add.call(CVAR, to_wire(), "Aim-down-sights numbers the simulation uses (JSON). Players follow it, so their prediction agrees.", flags)
	if not (made is Object):
		return []
	var cv := made as Object
	# An operator's edit of the cvar reaches the simulation; the handler holds no reference to `cv`.
	if cv.has_signal(&"changed"):
		cv.connect(&"changed", func(_old: Variant, new_value: Variant) -> void: var _ok := adopt_wire(str(new_value)))
	if cv.has_method(&"get_string"):
		var held := String(cv.call(&"get_string"))
		if held != "" and held != to_wire():
			var _ok := adopt_wire(held)
	return [cv]


## Follows a server's value through its link; false for a link that cannot replicate cvars.
func follow_cvars(source: Object) -> bool:
	if source == null or not is_instance_valid(source):
		return false
	if not source.has_method(&"replicated_cvar") or not source.has_signal(&"replicated_cvar_changed"):
		return false
	var held := String(source.call(&"replicated_cvar", CVAR, ""))
	if held != "":
		var _ok := adopt_wire(held)
	if not source.is_connected(&"replicated_cvar_changed", _on_replicated):
		source.connect(&"replicated_cvar_changed", _on_replicated)
	return true


func _on_replicated(cvar_name: String, value: String) -> void:
	if cvar_name == CVAR:
		var _ok := adopt_wire(value)


func describe() -> Dictionary:
	return {"default": base.duplicate(), "weapons": weapons.duplicate(true)}


func describe_lines() -> PackedStringArray:
	var lines := PackedStringArray(["ads default: %s" % str(base)])
	for id: String in weapons:
		lines.append("ads %s: %s" % [id, str(weapons[id])])
	return lines
