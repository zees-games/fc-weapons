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
const SIDES := 64
## The body: near-black anodised aluminium, a little metallic so the key light draws a soft line along it.
const BODY_COLOR := Color(0.05, 0.052, 0.058)
## The lip round the glass: bright turned metal, which outlines the lens circle.
const LIP_COLOR := Color(0.32, 0.33, 0.35)
## The matte third-person body (`housing_matte`): a dark grey a shade lighter than [constant BODY_COLOR], so it still reads at range.
const MATTE_COLOR := Color(0.085, 0.085, 0.08)
## A matte housing's lip bands, mounts and turrets: matte too, lighter so their shape reads against the tube.
const MATTE_TRIM_COLOR := Color(0.17, 0.17, 0.165)

## The baked glass materials a housing hides when the style names none (`baked_glass`).
const BAKED_GLASS: Array[String] = ["Glass"]

static var _materials: Dictionary = {}


## Draws nothing: a fully transparent, unshaded surface that writes no depth.
static func _clear() -> StandardMaterial3D:
	var mat := _materials.get(&"clear") as StandardMaterial3D
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0, 0, 0, 0)
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_materials[&"clear"] = mat
	return mat


## The housing for [param style] (a weapon's scope style), placed in the model's space; null without `housing` and `ocular`.
static func build(style: Dictionary) -> Node3D:
	return GSSimRigHooks.scope_housing(style)


# hot-script: built once per equip, never per frame
static func _part(root: Node3D, part_name: String, mesh: Mesh, material: Material, at: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = part_name
	node.mesh = mesh
	node.material_override = material
	node.transform = at
	root.add_child(node, true)
	return node


## Where the housing's origin sits in the model's space: the style's ocular centre.
static func origin(style: Dictionary) -> Vector3:
	var ocular: Variant = style.get("ocular", null)
	if not (ocular is Array) or (ocular as Array).size() < 3:
		return Vector3.ZERO
	return Vector3(float(ocular[0]), float(ocular[1]), float(ocular[2]))


## The mesh turned from [param profile] (see the script's notes) scaled by [param radius], [param sides] round:
## surface 0 the body, surface 1 the lip. Each profile step is its own band, so a corner stays sharp and a band smooth round.
static func turn(profile: Array, radius: float, sides: int) -> ArrayMesh:
	return GSSimRigHooks.scope_turn(profile, radius, sides)


## The body's or the lip's material, made once; the body carries the machining rings as a small texture.
static func _material(lip: bool) -> StandardMaterial3D:
	var key := "lip" if lip else "body"
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = LIP_COLOR if lip else Color.WHITE
	material.metallic = 0.85 if lip else 0.55
	material.roughness = 0.3 if lip else 0.48
	material.disable_receive_shadows = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not lip:
		material.albedo_texture = _rings()
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[key] = material
	return material


## A matte housing's finish (`housing_matte`): dark paint, no metal; [param trim] is its lighter lip and fittings. Anodised
## sheen under an open sky reads as a saturated blue tube; matte stays the gun's dark grey.
# hot-script: the material is made once and cached
static func _matte(trim: bool = false) -> StandardMaterial3D:
	var key := "matte_trim" if trim else "matte"
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = MATTE_TRIM_COLOR if trim else MATTE_COLOR
	material.metallic = 0.0
	material.metallic_specular = 0.2
	material.roughness = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[key] = material
	return material


## Fine turned rings along the profile (u) over a faint grain round it (v), all within a few percent of [constant BODY_COLOR].
static func _rings() -> ImageTexture:
	var width := 512
	var height := 64
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGB8)
	for x in width:
		var ring := 0.5 + 0.5 * sin(float(x) * TAU * 120.0 / float(width))
		for y in height:
			# A hash, not a noise generator, so the texture is the same on every machine and costs no thread.
			var h := fposmod(sin(float(x) * 12.9898 + float(y) * 78.233) * 43758.5453, 1.0)
			var shade := 1.0 + 0.1 * (ring - 0.5) + 0.06 * (h - 0.5)
			image.set_pixel(x, y, Color(BODY_COLOR.r * shade, BODY_COLOR.g * shade, BODY_COLOR.b * shade))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
