extends RefCounted

## A clean scope tube built in code around a model's baked one: a smooth dark anodised body turned from a profile, with a bright lip round the glass and fine machining rings on the eyecup.
## The baked scopes are low-poly (twelve sides) with mottled texture, and the scope body view (aw_view_model.gd) brings the eyepiece up to fill the screen, so their facets and blotches were the whole picture round the lens. A scope style opts in with `housing`:
## `true` for [constant PROFILE], or an array of `[along, radius]` (or `[along, radius, 1]` for the bright lip) in the ocular's radii. `along` runs from the ocular toward the eye (+Z in the model's space, the muzzle is -Z), from the glass's lip round the eyecup and forward to the objective's face. `housing_sides` sets the sides (default [constant SIDES]). The ocular comes from the style's `ocular` ([x, y, z, radius]). Preloaded by path (no `class_name`), as aw_reload_parts.gd is. `mounts` (`[along, drop]` rows, ocular radii) clamps a ring round the tube there on a foot reaching `drop` below the axis, and `turrets` (an `along`) adds the elevation and two side knobs: a bare turned tube reads as a black capsule floating over the gun.

## The meta every built housing carries: a second housing built in the frame the first is freed in is renamed, so its name does not find it.
const TAG := &"aw_scope_housing"

## The marksman's scope measured off its model (tools in the commit message), in ocular radii: lip, eyecup,
## eyepiece, taper, tube, objective bell and its face. It sits a few millimetres outside the baked surfaces so they never poke through.
const PROFILE := [
	[-0.15, 0.98, 1], [0.12, 1.02, 1], [0.24, 1.1, 1],
	[0.28, 1.14], [0.3, 1.26], [0.24, 1.3], [0.1, 1.34],
	[-2.2, 1.34], [-2.45, 1.3], [-3.4, 1.2],
	[-11.1, 1.2], [-11.5, 1.26], [-12.8, 1.4], [-15.4, 1.4],
	[-15.6, 1.36], [-15.6, 1.3],
]

static var _materials: Dictionary = {}


## The housing for [param style] (a weapon's scope style), placed in the model's space; null without `housing` and `ocular`.
static func build(style: Dictionary) -> Node3D:
	return GSSimRigHooks.scope_housing(style)


## The mesh turned from [param profile] (see the script's notes) scaled by [param radius], [param sides] round:
## surface 0 the body, surface 1 the lip. Each profile step is its own band, so a corner stays sharp and a band smooth round.
static func turn(profile: Array, radius: float, sides: int) -> ArrayMesh:
	return GSSimRigHooks.scope_turn(profile, radius, sides)
