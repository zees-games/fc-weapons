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


## The housing is the scope tube, so the model's own scope body is hidden. A one-mesh model names its glass materials in the
## style's `baked_glass` (default [constant BAKED_GLASS]); those surfaces are drawn clear, else the open eye end looks down
## translucent glass as a light-blue ring round the overlay's lens.
static func hide_baked_body(holder: Node, style: Dictionary = {}) -> void:  # perf-lint: allow untyped_array the scope style row is a mixed art dictionary
	var body := holder.find_child("scope", true, false) as Node3D
	if body != null:
		body.visible = false
	var names := PackedStringArray(style.get("baked_glass", BAKED_GLASS))  # perf-lint: allow dynamic_call Dictionary.get (the scope style row)
	if names.is_empty():
		return
	for node: Node in holder.find_children("*", "MeshInstance3D", true, false):  # perf-lint: allow node_lookup once per equip, never per frame
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var own := mi.mesh.surface_get_material(i)
			if own != null and names.has(own.resource_name):
				mi.set_surface_override_material(i, _clear())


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
	var wanted: Variant = style.get("housing", null)
	var ocular: Variant = style.get("ocular", null)
	if not (wanted is Array or (wanted is bool and wanted)) or not (ocular is Array) or (ocular as Array).size() < 4 or float(ocular[3]) <= 0.0:
		return null
	var profile: Array = wanted if wanted is Array else PROFILE
	if profile.size() < 2:
		push_error("AwScopeHousing: a housing profile needs two points or more, got %d." % profile.size())
		return null
	var sides := int(style.get("housing_sides", SIDES))
	if sides < 3:
		push_error("AwScopeHousing: housing_sides must be 3 or more, got %d." % sides)
		return null
	var root := Node3D.new()
	root.name = "ScopeHousing"
	root.set_meta(TAG, true)
	root.position = origin(style)
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = "Body"
	mesh_node.mesh = turn(profile, float(ocular[3]), sides)
	var matte := bool(style.get("housing_matte", false))
	if matte:
		for i in mesh_node.mesh.get_surface_count():
			var lip := mesh_node.mesh.surface_get_material(i) == _material(true)
			mesh_node.set_surface_override_material(i, _matte(lip))
	root.add_child(mesh_node)
	_add_fittings(root, style, float(ocular[3]), sides, matte)
	return root


## The style's `mounts` and `turrets` (see the script's notes), as children of [param root]; [param radius] is the ocular's.
# hot-script: built once per equip, never per frame
static func _add_fittings(root: Node3D, style: Dictionary, radius: float, sides: int, matte: bool) -> void:  # perf-lint: allow untyped_array the scope style row is a mixed art dictionary
	var trim: Material = _matte(true) if matte else _material(true)
	for mount: Array in style.get("mounts", []):  # perf-lint: allow all once per equip (Dictionary.get on the scope style row)
		var along := float(mount[0])
		var drop := float(mount[1])
		var ring := turn([[along - 0.3, 1.1], [along - 0.3, 1.36], [along + 0.3, 1.36], [along + 0.3, 1.1]], radius, sides)  # perf-lint: allow alloc once per equip
		_part(root, "Ring", ring, trim, Transform3D.IDENTITY)
		var foot := BoxMesh.new()
		foot.size = Vector3(1.1, drop - 0.9, 0.7) * radius
		_part(root, "Foot", foot, trim, Transform3D(Basis.IDENTITY, Vector3(0.0, -(drop + 0.9) * 0.5, along) * radius))
	if not style.has("turrets"):
		return
	var at := float(style["turrets"])
	var knob := CylinderMesh.new()
	knob.top_radius = 0.5 * radius
	knob.bottom_radius = 0.5 * radius
	knob.height = 0.8 * radius
	knob.radial_segments = 24
	knob.rings = 1
	for spoke: Vector3 in [Vector3.UP, Vector3.RIGHT, Vector3.LEFT]:  # perf-lint: allow alloc once per equip
		var basis := Basis.IDENTITY if spoke == Vector3.UP else Basis(Vector3.BACK, PI * 0.5)
		_part(root, "Turret", knob, trim, Transform3D(basis, (spoke * 1.45 + Vector3(0.0, 0.0, at)) * radius))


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
	var bands: Array = [[], []]
	var total := 0.0
	for i in range(1, profile.size()):
		total += Vector2(float(profile[i][0]) - float(profile[i - 1][0]), float(profile[i][1]) - float(profile[i - 1][1])).length()
	var run := 0.0
	for i in range(1, profile.size()):
		var a := Vector2(float(profile[i - 1][0]), float(profile[i - 1][1])) * radius
		var b := Vector2(float(profile[i][0]), float(profile[i][1])) * radius
		var step := (b - a).length() / radius
		var lip := (profile[i] as Array).size() > 2 and int(profile[i][2]) != 0
		bands[1 if lip else 0].append([a, b, run / maxf(total, 0.0001), (run + step) / maxf(total, 0.0001)])
		run += step
	var mesh := ArrayMesh.new()
	for kind in 2:
		if (bands[kind] as Array).is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _band_arrays(bands[kind], sides))
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(kind == 1))
	return mesh


## Vertex arrays for [param bands] (each `[from, to, u_from, u_to]`, a profile point as (along, radius)) turned [param sides] round.
static func _band_arrays(bands: Array, sides: int) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for band: Array in bands:
		var a: Vector2 = band[0]
		var b: Vector2 = band[1]
		if a.is_equal_approx(b):
			continue
		# The outward normal of the step from a to b in the (along, radius) plane, turned so it faces away from the axis
		# on a tube and toward the eye on the eyecup's back face (the step there runs outward with along falling or fixed).
		var d := (b - a).normalized()
		var n2 := Vector2(d.y, -d.x)
		var base := points.size()
		for s in sides + 1:
			var angle := TAU * float(s) / float(sides)
			var spoke := Vector2(cos(angle), sin(angle))
			for end in 2:
				var p: Vector2 = a if end == 0 else b
				points.append(Vector3(spoke.x * p.y, spoke.y * p.y, p.x))
				normals.append(Vector3(spoke.x * n2.y, spoke.y * n2.y, n2.x).normalized())
				uvs.append(Vector2(float(band[2 + end]), float(s) / float(sides) * 8.0))
		for s in sides:
			var i0 := base + s * 2
			var i1 := i0 + 2
			# Clockwise seen from the side the normals point to (Godot's front). The other way round, the unculled material
			# flips the normals and the muzzle flash lights the ring that faces the eye.
			indices.append_array([i0, i1, i0 + 1, i1, i1 + 1, i0 + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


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
