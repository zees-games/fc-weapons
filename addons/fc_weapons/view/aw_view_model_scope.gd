@tool
extends "aw_view_model_last_shot.gd"

## AwViewModel's scope: the lens and full-screen views, the zoom levels, the scope body and the fade of its surround.

@export_group("Scope")

## How far into the aim-in a scoped weapon's arms are hidden: by default only once the aim is complete, so the support hand stays on the gun while it rises and the scope picture (which hides the gun and arms together) takes over.
@export_range(0.0, 1.0, 0.01) var scope_arms_hide: float = 1.0

## The [method scope_fraction] from which the gun model is no longer drawn: the lens is up and the gun would show through it.
const SCOPE_GUN_HIDE_FRACTION := 0.5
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
## the eye: under 0.13 the sniper's receiver is drawn within 0.08 m of it. The picture is the same at any value.
var scope_body_relief: float = 0.13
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
func scope_is_lens() -> bool:
	return ScopeView.is_lens(scope_mode, has_scope())


## The field-of-view multiplier the main camera takes: [method aim_fov_scale], or 1 with the scope as a lens, which zooms itself.
func view_fov_scale() -> float:
	return ScopeView.fov_scale(scope_is_lens(), aim_fov_scale())


## How much of the scope's picture is clear because the player is moving: 0 standing, up to [member scope_walk_clear].
func scope_clear() -> float:
	return ScopeView.clear(has_scope(), scope_walk_clear, scope_walk_speed, _speed)


## The field-of-view multiplier this frame: 1 at the hip, the zoom at full aim; the game applies it (`GSFpsView.external_fov_scale`).
func aim_fov_scale() -> float:
	if _art == null:
		return 1.0
	return lerpf(1.0, scope_zoom_scale(), _ease(_aim_fraction))


## The camera multiplier of the zoom level now looked through at full aim; the scope's glass shows it at all times.
# hot-script: a few lookups on the fitted optic of the one local view model
func scope_zoom_scale() -> float:
	if _art == null:
		return 1.0
	var base := float(_dressed.get("zoom", 0.0))  # perf-lint: allow dynamic_call Dictionary.get (_dressed is the fitted optic's row)
	if is_canted():
		base = float(_dressed.canted.zoom)
		return base if base > 0.0 else 1.0
	base = base if base > 0.0 else _art.aim_zoom
	var zoom := base if ads_rules == null else ads_rules.zoom_for(_art.id, base)
	return ScopeView.scale_at(zoom_scales(), _zoom_level, zoom)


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
# hot-script: a few lookups on the fitted optic of the one local view model
func is_canted() -> bool:
	return _dressed.has("canted") and is_same(_canted_in, _dressed)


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


## Whether the weapon's view is a scope: its own, unless a fitted optic replaced the built-in one, then that optic's.
func _aim_scoped() -> bool:
	return not is_canted() and (bool(_dressed.get("scoped", false)) or (_art.aim_scoped and not bool(_dressed.get("replaced", false))))  # perf-lint: allow dynamic_call Dictionary.get (_dressed is the fitted optic's row)


## Whether the view is through a scope right now: a scoped weapon at (nearly) full aim.
func is_scoped() -> bool:
	return _art != null and _aim_scoped() and _aim_fraction >= 0.95


## The aim fraction the arms hide at: the override, else the weapon's art key, else [member scope_arms_hide].
func scope_arms_hide_at() -> float:
	if scope_arms_hide_override >= 0.0:
		return scope_arms_hide_override
	return _art.scope_arms_hide if _art != null and _art.scope_arms_hide >= 0.0 else scope_arms_hide


## Whether the aim hides the arms; a game drawing its own arms asks this. Scoped: from [method scope_arms_hide_at] of the aim-in on, and
## in the scope body view as soon as the surround fades in, so they do not pop out half way through the overlay. Unscoped: [method _arms_bare].
func arms_hidden_by_scope() -> bool:
	if _art == null or not _aim_scoped():
		return _arms_bare()
	return _aim_fraction >= scope_arms_hide_at() or (scope_body_active() and scope_fraction() > 0.0)


## Whether the weapon in hand is looked through (a scope), at any point of the aim-in.
func has_scope() -> bool:
	return _art != null and _aim_scoped()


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
		_style = _art.scope_style.merged({"ocular": ocular})
	return _style


## Whether the scope is drawn as its body this frame: [member scope_body] on, the lens view, and an `ocular` in the weapon's scope style.
## A fitted optic that replaced the built-in scope has its own ocular, or else the flat lens is used.
func scope_body_active() -> bool:
	var own: bool = not (_dressed.get("ocular", NO_CUES) as Array).is_empty()  # perf-lint: allow dynamic_call Dictionary.get (_dressed is the fitted optic's row)
	return scope_body and scope_is_lens() and (own or not bool(_dressed.get("replaced", false))) and not _scope_ocular().is_empty()  # perf-lint: allow dynamic_call Dictionary.get (_dressed is the fitted optic's row)


const _NO_OCULAR: Array = []  # perf-lint: allow untyped_array matches Describe.scope_ocular's rows
const _NO_POINTS: Dictionary[String, Vector3] = {}
var _ocular_style: Dictionary = {}  # perf-lint: allow untyped_array scope_style's own row
var _ocular_memo: Array = []  # perf-lint: allow untyped_array Describe.scope_ocular's rows
## The ocular for gs-sim's [code]GSSimViewAim[/code]: centre, radius and the share of the picture the lens circle takes.
var _ocular_row: Array = []  # perf-lint: allow untyped_array a mixed row for one native call
var _ocular_set := false
var _ocular_points: Dictionary[String, Vector3] = {"centre": Vector3.ZERO, "edge": Vector3.ZERO}


## [method AwViewDescribe.scope_ocular] of [method scope_style], read again only when the style is another dictionary
## (the view asked three times a frame, each a new array).
func _scope_ocular() -> Array:  # perf-lint: allow untyped_array Describe.scope_ocular's rows
	var style := scope_style()
	if not _ocular_set or not is_same(style, _ocular_style):
		_ocular_style = style
		_ocular_memo = Describe.scope_ocular(style)
		_ocular_row = [] if _ocular_memo.is_empty() else [_ocular_memo[0], float(_ocular_memo[1]), float(style.get("lens_circle", SCOPE_BODY_CIRCLE))]  # perf-lint: allow dynamic_call Dictionary.get (the scope style), once per style
		_ocular_set = true
	return _ocular_memo


## The row of the ocular the gun is aimed through this frame; empty unless [method scope_body_active].
func _ocular_now() -> Array:  # perf-lint: allow untyped_array a mixed row for one native call
	return _ocular_row if scope_body_active() else _NO_OCULAR


## The ocular's centre and a point on its edge, in global space, for [AwScopeOverlay]; empty unless [method scope_body_active] and drawn.
func scope_ocular_points() -> Dictionary:
	if not scope_body_active() or _holder == null or not _holder.is_inside_tree() or not _animated.visible:
		return _NO_POINTS
	var ocular := _scope_ocular()
	var held := _holder.global_transform
	# One dictionary refilled: the overlay reads it at once each frame and keeps nothing.
	_ocular_points["centre"] = held * (ocular[0] as Vector3)
	_ocular_points["edge"] = held * ((ocular[0] as Vector3) + Vector3(float(ocular[1]), 0.0, 0.0))
	return _ocular_points


## How visible the scope's surround is, 0 to 1: it fades in over the last of the aim-in, not at the end.
func scope_fraction() -> float:
	if not has_scope():
		return 0.0
	var start := 0.6 if ads_rules == null else ads_rules.scope_fade_start_for(_art.id)
	return smoothstep(start, 1.0, _aim_fraction)


## Whether the scope's picture is up enough that the 3D gun must not show through it: the surround is at least half in.
func scope_picture_up() -> bool:
	return has_scope() and (_gun_covered or scope_fraction() >= SCOPE_GUN_HIDE_FRACTION)


## The scope lens's size, a share of its full size: small at the start of the aim-in, growing toward the eye.
func scope_lens_scale() -> float:
	if not has_scope():
		return 1.0
	var least := 0.3 if ads_rules == null else ads_rules.scope_lens_min_for(_art.id)
	return lerpf(least, 1.0, _ease(_aim_fraction))


## The flash's size at full aim over bare sights: the muzzle is a few degrees under the sight line, and a hip flash there hides the target.
const AIMED_FLASH := 0.3


## How big a muzzle flash is drawn: 1 at the hip, [constant AIMED_FLASH] over the sights, the scope's own zoom through a scope,
## which cancels the magnification.
# hot-script: a scalar lerp read once per shot when its flash is drawn, never per frame
func flash_scale() -> float:
	if is_scoped():
		return clampf(aim_fov_scale(), 0.1, 1.0)
	return lerpf(1.0, AIMED_FLASH, _ease(clampf(_aim_fraction, 0.0, 1.0)))


## The aim fraction from which the arms are not drawn (the `aim_arms` rule): by then they are at the frame's edge.
const AIM_ARMS_GONE_AT := 0.7


## Whether an aim without a scope changes how the gun is drawn (a scope has its own picture).
# hot-script: a few comparisons for the one local view model
# hot-script: rules which aim draws the bare gun
func _bare_aim() -> bool:
	return _aim_fraction > 0.0 and ads_rules != null and _art != null and not has_scope()


# hot-script: rules whether the aimed gun is drawn without arms
func _arms_bare() -> bool:
	return _bare_aim() and _aim_fraction >= AIM_ARMS_GONE_AT and not ads_rules.aim_arms_for(_art.id)


## Aimed, the gun loses the lens's push (it drew every gun thin) and is magnified about the view axis. A shoulder tube
## keeps the push: drawn near, its back end filled the sight picture.
# hot-script: hook override of the lens placement, a few writes on the one local view model
func _apply_hands_lens() -> void:
	super._apply_hands_lens()
	if not _bare_aim():
		return
	var near := _ease(_aim_fraction)
	var zoom := lerpf(1.0, ads_rules.aim_zoom_for(_art.id), near)
	scale = Vector3(scale.x * zoom, scale.y * zoom, scale.z)
	if not _art.ads_cut.has("tube"):
		position.z *= 1.0 - near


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
