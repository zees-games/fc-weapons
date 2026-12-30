@tool
extends "aw_view_model_last_shot.gd"

## AwViewModel's scope: the lens and full-screen views, the zoom levels, the scope body and the fade of its surround.

@export_group("Scope")

## How far into the aim-in a scoped weapon's arms are hidden: by default only once the aim is complete, so the support hand stays on the gun while it rises and the scope picture (which hides the gun and arms together) takes over.
@export_range(0.0, 1.0, 0.01) var scope_arms_hide: float = 1.0

var _gun_covered := false
## A game's setting (a cvar) that beats the weapon's art and [member scope_arms_hide]; below 0 is off.
var scope_arms_hide_override: float = -1.0

var _style_art: AwWeaponVisual = null
var _style_ocular: Array = []
var _style: Dictionary = {}

const Describe := preload("aw_view_describe.gd")
const AdsStock := preload("aw_ads_stock.gd")
const ScopeView := preload("res://addons/gs_weapon/view/gs_weapon_scope_view.gd")

## The scope views: the scope as a lens on a normal screen, and the scope filling it.
const SCOPE_LENS := ScopeView.LENS
const SCOPE_FULL := ScopeView.FULL

## The scope's or optic's reticle as a ray in the camera's space, written by gs-sim's GSSimReticle; zero when the shot
## goes along the camera.
var reticle_ray := Vector3.ZERO
## The scope view the player chose (a game sets it from its cvar, through [method AwAdsRules.resolve_scope_mode]).
var scope_mode: int = SCOPE_LENS

var _zoom_level := 0
## The dressing (`_dressed`) whose canted sight (mount `canted`) is being looked over, the gun rolled so it stands upright:
## a new dressing (another gun, another fitting) is a new dictionary, so it starts on its main sight.
var _canted_in: Variant = null
const CANT_ROLL := PI / 4.0

## The scope drawn as its own body (lens view only): the gun stays up at full aim, grown about the eye until its ocular
## is the lens circle, and [AwScopeOverlay] draws the zoomed picture into that ocular. Off (the default) keeps the flat lens.
var scope_body := false
## How far in front of the eye the ocular sits in the scope body view, in metres. The gun behind the ocular reaches back toward
## the eye: under 0.13 the sniper's receiver is drawn within 0.08 m of it. The picture is the same at any value. The kick
## pushes the gun back by up to 8 cm: closer than 0.17 the eyepiece left the frame on every shot.
var scope_body_relief: float = 0.17
## The lens circle a scope style without `lens_circle` gets: the shared overlay's own default.
const SCOPE_BODY_CIRCLE := 0.46

## How much of the scope's picture goes clear at a walk (0 keeps it solid at any speed), and the speed in m/s that clears all of it.
var scope_walk_clear: float = 0.55
var scope_walk_speed: float = 5.0


## The scope view the player [param wanted], or the one the server's ADS rules pin for this weapon.
func resolve_scope_mode(wanted: int) -> int:
	if ads_rules == null or _art == null:
		return ScopeView.resolve(wanted)
	return ads_rules.resolve_scope_mode(_art.id, wanted)


## The scope as a lens: the camera stays at the hip's field of view and the overlay's own camera shows the zoom.
# native-twin: GSSimViewModelFrame.scope_is_lens
func scope_is_lens() -> bool:
	return _frame != null and _frame.scope_is_lens(self)  # perf-lint: allow dynamic_call one native call does the whole step


## The field-of-view multiplier the main camera takes: [method aim_fov_scale], or 1 with the scope as a lens, which zooms itself.
func view_fov_scale() -> float:
	return ScopeView.fov_scale(scope_is_lens(), aim_fov_scale())


## How much of the scope's picture is clear because the player is moving: 0 standing, up to [member scope_walk_clear].
func scope_clear() -> float:
	return ScopeView.clear(has_scope(), scope_walk_clear, scope_walk_speed, _speed)


## The field-of-view multiplier this frame: 1 at the hip, the zoom at full aim; the game applies it (`GSFpsView.external_fov_scale`).
# native-twin: GSSimViewModelFrame.aim_fov_scale
func aim_fov_scale() -> float:
	return _frame.aim_fov_scale(self) if _frame != null else 1.0  # perf-lint: allow dynamic_call one native call does the whole step


## The camera multiplier of the zoom level now looked through at full aim; the scope's glass shows it at all times.
# native-twin: GSSimViewModelFrame.scope_zoom_scale
func scope_zoom_scale() -> float:
	return _frame.scope_zoom_scale(self) if _frame != null else 1.0  # perf-lint: allow dynamic_call one native call does the whole step


## The camera multipliers of the equipped scope's zoom levels, widest first; empty when it has one zoom.
# hot-script: a few lookups on the fitted optic of the one local view model
func zoom_scales() -> PackedFloat32Array:
	if _art == null:
		return PackedFloat32Array()
	# A fitted optic has its own steps (multipliers as they are), or none: the gun's built-in scope is off the gun.
	if float(_dressed.get("zoom", 0.0)) > 0.0:  # perf-lint: allow dynamic_call Dictionary.get (_dressed is the fitted optic's row)
		return PackedFloat32Array(_dressed.get("zooms", []))  # perf-lint: allow all the few zoom steps of the fitted optic
	var levels: Array = _art.aim_zoom_levels
	if ads_rules != null:
		levels = ads_rules.zoom_levels_for(_art.id, levels)
	return ScopeView.level_scales(levels)


## The zoom level now looked through (0 the widest).
func zoom_level() -> int:
	return _zoom_level


## Steps the sight in hand: the optic's next zoom level (a scope, an LPVO, a magnifier), then the canted sight when one is
## fitted, then back to the first. Returns the zoom level. Does nothing when [method can_cycle_sight] is false.
# hot-script: runs on a key press
func cycle_zoom() -> int:
	if not can_cycle_sight():
		return _zoom_level
	var count := zoom_scales().size()
	if is_canted():
		_build_canted_view(false)
		_zoom_level = 0
	elif _dressed.has("canted") and _zoom_level >= count - 1:
		_build_canted_view(true)
	else:
		_zoom_level = ScopeView.next_level(_zoom_level, count)
	return _zoom_level


## Whether [method cycle_zoom] has something to step: a scope, an optic with zoom steps, or a canted sight.
# hot-script: a few lookups on the fitted optic of the one local view model
func can_cycle_sight() -> bool:
	return _art != null and (is_canted() or has_scope() or _dressed.has("canted") or _dressed.has("zooms"))


## Whether the view is over the canted sight.
# native-twin: GSSimViewModelFrame.is_canted
func is_canted() -> bool:
	return _frame != null and _frame.is_canted(self)  # perf-lint: allow dynamic_call one native call does the whole step


func _build_canted_view(on: bool) -> void:
	_canted_in = _dressed if on else null
	_build_key = ""  # the build in hand now carries another sight: not one to keep for the next equip
	if _sight != null:
		_sight.queue_free()
		_sight = null
	var line: Dictionary = _dressed.get("line", {})  # perf-lint: allow all sight-line rows are plain dictionaries
	if on:
		var canted: Dictionary = _dressed.canted  # perf-lint: allow all sight-line rows are plain dictionaries
		var mine: Dictionary = canted.get("line", line).duplicate()  # perf-lint: allow all sight-line rows are plain dictionaries
		if not mine.is_empty():
			mine.scoped = false
		_dressed.line = mine
	_fit_sight(_art)
	_dressed.line = line
	if on:
		# About the camera's own axis, which the sight line lies on when aimed, so the line stays on it.
		_sight_aim = Transform3D(Basis(Vector3.BACK, CANT_ROLL), Vector3.ZERO) * _sight_aim


## The sight fit, in [AwViewModel].
func _fit_sight(_built_art: AwWeaponVisual) -> void:
	pass


## Whether the view is through a scope right now: a scoped weapon at (nearly) full aim.
# native-twin: GSSimViewModelFrame.is_scoped
func is_scoped() -> bool:
	return _frame != null and _frame.is_scoped(self)  # perf-lint: allow dynamic_call one native call does the whole step


## The aim fraction the arms hide at: the override, else the weapon's art key, else [member scope_arms_hide].
# native-twin: GSSimViewModelFrame.scope_arms_hide_at
func scope_arms_hide_at() -> float:
	return _frame.scope_arms_hide_at(self) if _frame != null else scope_arms_hide  # perf-lint: allow dynamic_call one native call does the whole step


## Whether the aim hides the arms; a game drawing its own arms asks this. Scoped: from [method scope_arms_hide_at] of the aim-in on, and
## in the scope body view as soon as the surround fades in, so they do not pop out half way through the overlay. Unscoped: the `aim_arms` rule, near full aim.
# native-twin: GSSimViewModelFrame.arms_hidden_by_scope
func arms_hidden_by_scope() -> bool:
	return _frame != null and _frame.arms_hidden_by_scope(self)  # perf-lint: allow dynamic_call one native call does the whole step


## Whether the weapon in hand is looked through (a scope), at any point of the aim-in.
# native-twin: GSSimViewModelFrame.has_scope
func has_scope() -> bool:
	return _frame != null and _frame.has_scope(self)  # perf-lint: allow dynamic_call one native call does the whole step


## The weapon's overrides of the default scope look, applied by [method AwScopeOverlay.follow].
## A fitted scoped optic brings its own `ocular`, so the gun stays up behind it as behind a built-in scope.
func scope_style() -> Dictionary:
	if _art == null:
		return {}
	var ocular: Array = _dressed.get("ocular", NO_CUES)
	if ocular.is_empty():
		return _art.scope_style
	if _style_art != _art or not is_same(ocular, _style_ocular):
		_style_art = _art
		_style_ocular = ocular
		_style = _art.scope_style.merged({"ocular": ocular}, true)
	return _style


## Whether the scope is drawn as its body this frame: [member scope_body] on, the lens view, and an `ocular` in the weapon's scope style.
## A fitted optic that replaced the built-in scope has its own ocular, or else the flat lens is used.
# native-twin: GSSimViewModelFrame.scope_body_active
func scope_body_active() -> bool:
	return _frame != null and _frame.scope_body_active(self)  # perf-lint: allow dynamic_call one native call does the whole step


const _NO_OCULAR: Array = []  # perf-lint: allow untyped_array matches Describe.scope_ocular's rows
const _NO_POINTS: Dictionary[String, Vector3] = {}
var _ocular_style: Dictionary = {}  # perf-lint: allow untyped_array scope_style's own row
var _ocular_memo: Array = []  # perf-lint: allow untyped_array Describe.scope_ocular's rows
## The ocular for gs-sim's [code]GSSimViewAim[/code]: centre, radius and the share of the picture the lens circle takes.
var _ocular_row: Array = []  # perf-lint: allow untyped_array a mixed row for one native call
var _ocular_points: Dictionary[String, Vector3] = {"centre": Vector3.ZERO, "edge": Vector3.ZERO}


## [method AwViewDescribe.scope_ocular] of [method scope_style], read again only when the style is another dictionary
## (the view asked three times a frame, each a new array).
func _scope_ocular() -> Array:  # perf-lint: allow untyped_array Describe.scope_ocular's rows
	var style := scope_style()
	if not is_same(style, _ocular_style):
		_ocular_style = style
		_ocular_memo = Describe.scope_ocular(style)
		_ocular_row = ClassDB.class_call_static(&"GSSimWeaponViewHooks", &"ocular_row", _ocular_memo, style, SCOPE_BODY_CIRCLE)
	return _ocular_memo


## The ocular's centre and a point on its edge, in global space, for [AwScopeOverlay]; empty unless [method scope_body_active] and drawn.
# native-twin: GSSimViewModelFrame.ocular_points
func scope_ocular_points() -> Dictionary:
	var points: PackedVector3Array = _frame.ocular_points(self) if _frame != null else PackedVector3Array()  # perf-lint: allow dynamic_call one native call does the whole step
	if points.is_empty():
		return _NO_POINTS
	# One dictionary refilled: the overlay reads it at once each frame and keeps nothing.
	_ocular_points["centre"] = points[0]
	_ocular_points["edge"] = points[1]
	return _ocular_points


## How visible the scope's surround is, 0 to 1: it fades in over the last of the aim-in, not at the end.
# native-twin: GSSimViewModelFrame.scope_fraction
func scope_fraction() -> float:
	return _frame.scope_fraction(self) if _frame != null else 0.0  # perf-lint: allow dynamic_call one native call does the whole step


## Whether the scope's picture is up enough that the 3D gun must not show through it: the surround is at least half in.
# native-twin: GSSimViewModelFrame.scope_picture_up
func scope_picture_up() -> bool:
	return _frame != null and _frame.scope_picture_up(self)  # perf-lint: allow dynamic_call one native call does the whole step


## The scope lens's size, a share of its full size: small at the start of the aim-in, growing toward the eye.
# native-twin: GSSimViewModelFrame.scope_lens_scale
func scope_lens_scale() -> float:
	return _frame.scope_lens_scale(self) if _frame != null else 1.0  # perf-lint: allow dynamic_call one native call does the whole step


## The flash's size at full aim over bare sights: the muzzle is a few degrees under the sight line, and a hip flash there hides the target.
const AIMED_FLASH := 0.3


## How big a muzzle flash is drawn: 1 at the hip, [constant AIMED_FLASH] over the sights, the scope's own zoom through a scope,
## which cancels the magnification.
# hot-script: a scalar lerp read once per shot when its flash is drawn, never per frame
func flash_scale() -> float:
	if is_scoped():
		return clampf(aim_fov_scale(), 0.1, 1.0)
	return lerpf(1.0, AIMED_FLASH, _ease(clampf(_aim_fraction, 0.0, 1.0)))


## The housing built round a model's own scope; its TAG marks what it built.
const _Housing := preload("aw_scope_housing.gd")

## Shows or hides what is built in code round the model's own scope (its housing and live glass) as the fitting left that scope:
## a fitted optic that replaced it (aw_attachment_dress.gd hid its meshes) takes them too, or the sniper wore two scopes.
func _show_own_scope() -> void:
	_own_scope_off = bool(_dressed.get("replaced", false))  # perf-lint: allow dynamic_call Dictionary.get (_dressed is the fitted optic's row), once per fitting
	for node in _attachments:
		if is_instance_valid(node) and node.has_meta(_Housing.TAG):
			node.visible = not _own_scope_off
	if _scope_glass != null and _own_scope_off:
		_scope_glass.visible = false


## Whether a melee swing is playing: the HUD's tiles over the raised blade step aside for it.
func swing_playing() -> bool:
	return _pose.swing_playing()
