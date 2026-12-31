extends RefCounted

## Which sight a weapon aims down and the aim hold that puts it through the eye: the model's own (read off its mesh),
## its marked one, or the built ring and post. No `class_name`: [AwViewModel] preloads it by path.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")
const GSWeaponApi := preload("res://addons/gs_weapon/gs_weapon_api.gd")
const OwnSight := preload("aw_own_sight.gd")
const Extent := preload("aw_face_extent.gd")
const AdsStock := preload("aw_ads_stock.gd")
const Cut := preload("aw_sight_cut.gd")

## The farthest the eye stands behind a fitted optic on a gun that writes no `fitted_relief`, metres.
const FITTED_RELIEF_MOST := 0.42
## A fitted optic's lens reads at least this half angle from the eye, degrees.
const WINDOW_DEGREES := 1.7
const FITTED_SIZE := &"aw_fitted_size"

## The front sight's glow: a small dot on the post's tip, its size in degrees from the ADS rule `sight_dot`, shown as the aim arrives.
const DOT_COLOR := Color(0.75, 1.0, 0.35)
const GLOW_NODE_NAME := "SightDot"
const HALO_SIZE := 3.4
const OpticMaterials := preload("res://addons/fc_weapons/view/aw_optic_materials.gd")
static var _halo_shader: Shader
const RED_DOT_NAME := "RedDot"
## The least angle a fitted optic's reticle dot fills, about 8 px at 1080p.
const DOT_DEGREES := 0.4
const RETICLE_NAME := "Reticle"
const LENS_NAME := "Lens"
const HOUSING_NAME := "Housing"
## The housing's anodised finish and its sizes as shares of the window's radius: the tube's wall, how far it runs back
## toward the eye and forward past the window; and the tube's sides.
const HOUSING_COLOR := Color(0.045, 0.047, 0.052)
const HOUSING_WALL := 0.2
const HOUSING_BACK := 1.7
const HOUSING_FRONT := 0.12
const HOUSING_SIDES := 40
## The red dot's lens: a faint tint, and the thin rim round it as a share of the window's radius.
# Fully clear: even alpha 0.035 washed the sight picture blue (render_weapons see-through: bullpup lens tinted 3823 of 11828 px). The dot, rim and housing carry the look.
const RIM_COLOR := Color(0.06, 0.06, 0.07)
const RIM_SHARE := 0.07

static var _parts: Dictionary = {}
## Whether [method fit] remembers each model's measured sight line. Measuring walks every triangle in script
## (16 to 140 ms for a gun), and the line depends only on the model and where it sits under the holder.
static var line_cache := true
## model path|forward|weapon-in-holder transform -> [line, built]
static var _lines: Dictionary = {}


## `{line, aim, sight}` for [param art] on [param weapon] under [param holder] (`sight` a node to add there, or null), or `{}` when the weapon aims at its written hold. [param near] is the camera near plane plus margin.
## A fitted optic's non-scope [param dressed_line] is always the sight line (`line.fitted`), on a gun with no sight of its own and on a scoped gun whose scope it replaces,
## else the reticle hangs degrees off the screen centre.
static func fit(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, dressed_line: Dictionary, near: float, dot_degrees: float) -> Dictionary:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"fit_sight", art, weapon, holder, dressed_line, near, dot_degrees, false)


## [method IronSight.from_marks] with the back end read natively ([Extent]) instead of by a script walk over every triangle (50-100 ms for a rifle):
## the same line, the corners walked from the same faces.
static func marked_line(weapon: Node, space: Node3D, forward: Vector3) -> Dictionary:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"iron_marks", weapon, space, forward)


## The cache key of [method _measure_line] for this model where it sits under [param holder], or "" when it cannot be cached.
static func _line_key(art: AwWeaponVisual, weapon: Node3D, holder: Node3D, basis: Basis) -> String:
	return GSSimRigHooks.sight_key(art, weapon, holder, basis)


## A glowing dot of [param radius] (model metres) just behind the post's tip on [param line], its top on the line.
static func _dot(line: Dictionary, forward: Vector3, radius: float) -> Node3D:
	return GSSimRigHooks.sight_dot(line, forward, radius)


## Cuts the see-through hole of [method cone_for] out of [param roots]; a red-dot sight returns its dot, lens and rim to add under the holder, else null.
static func cut(art: AwWeaponVisual, rules: AwAdsRules, roots: Array, holder: Node3D, aim: Transform3D, line: Dictionary) -> Node3D:
	return GSSimRigHooks.sight_aperture(art, rules, roots, holder, aim, line, false)


## What a view model cuts: its gun and fitted parts. With a scoped optic nothing, and the gun gets back the meshes an earlier
## cut (the bare gun's own red dot, a previous optic) took out of it: the scoped optic sits on the whole gun.
static func roots(weapon: Node3D, dressed: Dictionary) -> Array:
	return GSSimRigHooks.sight_roots(weapon, dressed)


## The hole along the aim hold [param aim] in the holder's space (aw_sight_cut.gd's cone plus `red`): `sight_cut` degrees stopping
## short of the front post ([param line]'s, else the first thing on the axis in the gun's front part); a red dot's wider window runs through.
static func cone_for(art: AwWeaponVisual, rules: AwAdsRules, roots: Array, holder: Node3D, aim: Transform3D, line: Dictionary) -> Dictionary:
	return GSSimRigHooks.sight_cone_for(art, rules, roots, holder, aim, line, false)


## The dot, its lens, rim and housing at [param depth] along [param cone]'s axis; [method track] keeps the dot on the axis from wherever the eye is.
static func _red_dot(cone: Dictionary, depth: float, red: Dictionary) -> Node3D:
	return GSSimRigHooks.red_dot(cone, depth, red, false)


## A unit-size part of the red dot (scaled per gun), built once: building the cylinder, torus and sphere and their materials per equip cost 110 ms on a cold gun.
static func _part(part: String) -> Resource:
	return GSSimRigHooks.red_part(part, false)


static func _glow(color: Color) -> StandardMaterial3D:
	return GSSimRigHooks.red_glow(color, false)


static var _shown: RefCounted = GSNativeHooks.make(&"GSSimViewAim", "a fitted sight's dot does not follow the eye")


## Keeps a red dot under [param sight] on its axis as seen from [param eye] (holder space), as a collimated sight does,
## and hides it once that leaves the window; 0 brightness hides it for good.
static func track(sight: Node3D, eye: Vector3) -> void:
	if _shown != null:
		_shown.call(&"track_sight", sight, eye)  # perf-lint: allow dynamic_call one native call does the whole step


## The red-dot root [param sight] is or holds, else null. By its meta, not its name: added beside the last gun's
## (queue_free'd, still in the tree) it is renamed.
static func red_of(sight: Node3D) -> Node3D:
	return null if sight == null or _shown == null else _shown.call(&"red_of", sight)  # perf-lint: allow dynamic_call one native call does the whole step


## Shows the dot under [param sight] by the aim fraction [param f]: none at the hip, full at the eye. A red dot's
## reticle and lens show from 0.35; its housing and rim stay, as a real sight's do, unless its
## `red_dot_hip` rule is false (aw_ads_rules.gd), when they too show from 0.35.
static func fade(sight: Node3D, f: float) -> void:
	if _shown != null:
		_shown.call(&"fade_sight", sight, f)  # perf-lint: allow dynamic_call one native call does the whole step
