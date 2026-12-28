extends RefCounted

## The scope's lens as real glass: a disc at the ocular showing a second camera down the tube (-Z), reticle drawn in its shader,
## on the view layer so the gun is not in its own lens. It redraws the whole scene, so only while live (see [method update]);
## otherwise the baked lens shows. Not built headless. Preloaded by path (no `class_name`).

## The largest lens picture (pixels a side); a smaller lens on screen gets a smaller one, in steps of [constant RESOLUTION_STEP].
const Optics := preload("res://addons/fc_weapons/view/aw_optic_materials.gd")
const RESOLUTION := 384
const MIN_RESOLUTION := 128
const RESOLUTION_STEP := 64
## How far into the aim (0 at the hip, 1 aimed) the lens starts rendering the scene. Below it the baked lens shows and nothing is drawn twice.
## 0 renders it at the hip as well: a whole second scene pass every frame for a lens a few dozen pixels wide.
static var live_from := 0.3
## How far in front of the ocular the disc sits (metres in model space), so it covers the baked glass.
const DISC_LIFT := 0.0012
const SIDES := 48
## Baked placeholders in the model (tools/add_scope_lens.py) the live glass replaces.
const BAKED := [&"scope_lens", &"scope_reticle", &"scope_eyecup", &"scope_eyecup_lip"]

const _NO_BAKED: Array = []
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;
uniform sampler2D picture : source_color, filter_linear;
uniform vec4 tint : source_color = vec4(0.82, 0.95, 0.9, 1.0);
uniform vec4 reticle_colour : source_color = vec4(0.02, 0.02, 0.02, 0.95);
uniform vec4 reticle_halo : source_color = vec4(0.92, 0.94, 0.96, 0.55);
uniform float vignette = 0.5;
uniform float radius = 0.02;
""" + Optics.RAIN_CODE + """
varying vec2 uv_at;
// How far the eye sits off the tube's axis, in lens radii (the disc's right and up).
varying vec2 eye_off;
void vertex() {
	uv_at = UV;
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 right = (MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	vec3 up = (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float size = max(length(right), 0.000001);
	eye_off = vec2(dot(-centre, right), dot(-centre, up)) / (size * size * radius);
}
void fragment() {
	vec2 p = (uv_at - 0.5) * 2.0;
	float r = length(p);
	float px = fwidth(r) * 1.5;
	// How small the lens is on screen: near 1 for the hip lens (a few dozen pixels), 0 once the scope fills the view. A small lens is a window, not a decal:
	// the tint, vignette, glint and heavy lip fade out so the world shows through undimmed, and only a faint thin cross stays.
	float small = 1.0 - smoothstep(0.012, 0.04, fwidth(r));
	// Rain on the lens bends the picture inside each drop.
	vec3 drop = aw_rain > 0.0 ? rain_drop(p, 4.0, TIME) : vec3(0.0);
	vec3 col = texture(picture, uv_at - drop.xy * drop.z * 0.035).rgb * mix(tint.rgb, vec3(0.9, 0.96, 1.0), small);
	col *= 1.0 - vignette * (1.0 - small) * smoothstep(0.55, 1.0, r);
	float hw = max(0.004, px * 0.5);
	float line = max(1.0 - smoothstep(hw, hw + px, abs(p.x)), 1.0 - smoothstep(hw, hw + px, abs(p.y)));
	line *= step(0.06, r);
	float ticks = 0.0;
	for (int i = 1; i < 5; i++) {
		float d = float(i) * 0.18;
		ticks = max(ticks, (1.0 - smoothstep(0.012, 0.012 + px, length(p - vec2(d, 0.0)))) + (1.0 - smoothstep(0.012, 0.012 + px, length(p + vec2(d, 0.0)))));
		ticks = max(ticks, (1.0 - smoothstep(0.012, 0.012 + px, length(p - vec2(0.0, d)))) + (1.0 - smoothstep(0.012, 0.012 + px, length(p + vec2(0.0, d)))));
	}
	float mark = clamp(max(line, ticks * (1.0 - small)), 0.0, 1.0) * reticle_colour.a * mix(1.0, 0.45, small);
	// A pale edge either side of the dark cross, so it reads on a dark target too.
	float edge = hw + px;
	float halo = max(1.0 - smoothstep(edge, edge + px, abs(p.x)), 1.0 - smoothstep(edge, edge + px, abs(p.y))) * step(0.06, r);
	col = mix(col, reticle_halo.rgb, halo * reticle_halo.a * (1.0 - small));
	col = mix(col, reticle_colour.rgb, mark);
	// Glass: a soft diagonal glint across the upper left (large lens only) and a dark metal lip at the edge, thin on the small lens.
	float glint = smoothstep(0.35, 0.0, abs(p.x * 0.7 + p.y * 0.7 + 0.45)) * (1.0 - smoothstep(0.7, 0.95, r)) * 0.22 * (1.0 - small);
	col += vec3(0.85, 0.95, 1.0) * glint;
	// Eyepiece depth: the field stop lies behind the ocular, so it slides with the eye and casts the scope's crescent shadow.
	vec2 q = vec2(p.x, -p.y);
	vec2 slide = eye_off / max(1.0, length(eye_off));
	col *= 1.0 - (1.0 - small) * smoothstep(0.74, 1.08, length(q - slide * 0.8));
	// The coating: a faint sheen on the glass itself, green on the axis turning violet off it, with a second reflection low on the right.
	vec3 coat = mix(vec3(0.16, 0.5, 0.38), vec3(0.42, 0.2, 0.6), clamp(length(q * 0.6 + slide), 0.0, 1.0));
	float ghost = smoothstep(0.45, 0.0, length(q - vec2(0.35, -0.42) + slide * 0.3));
	float streak = smoothstep(0.2, 0.0, abs(q.x * 0.55 + q.y * 0.83 - 0.58 + slide.y * 0.3)) * (1.0 - smoothstep(0.7, 0.95, r));
	col += coat * (0.16 * r * r * r + 0.14 * ghost + 0.1 * streak) * (1.0 - small);
	// What makes it read as glass at every size, the hip's few dozen pixels included: a coated rim, two sky bands that slide
	// with the eye and a hard glint.
	float ring = smoothstep(0.4, 0.9, r);
	col = mix(col, col * vec3(0.6, 0.82, 0.92) + coat * 0.4, ring * mix(0.3, 0.6, small));
	float along_band = q.x * 0.6 + q.y * 0.8 + slide.y * 0.35 + slide.x * 0.2;
	float bands = smoothstep(0.17, 0.02, abs(along_band - 0.48)) + 0.5 * smoothstep(0.06, 0.0, abs(along_band - 0.16));
	float spot = smoothstep(0.22, 0.0, length(q - vec2(-0.4, 0.44) + slide * 0.25));
	col += vec3(0.75, 0.9, 1.0) * (bands * mix(0.11, 0.24, small) + spot * mix(0.12, 0.5, small)) * (1.0 - smoothstep(0.75, 0.95, r));
	float drop_glint = smoothstep(0.55, 0.0, length(drop.xy - vec2(-0.3, 0.35))) * drop.z;
	col = col * (1.0 - smoothstep(0.45, 0.95, length(drop.xy)) * drop.z * 0.35) + vec3(0.85, 0.92, 1.0) * drop_glint * 0.55;
	col = mix(col, vec3(0.03, 0.04, 0.05), smoothstep(mix(0.86, 0.94, small), 0.98, r));
	ALBEDO = col;
}
"""

## Frames drawn so far. A lens picture is shown only once this has moved on from the frame that sized it: a viewport's new
## target holds whatever the video memory held until it is rendered. A test puts its own count here (below 0: the engine's).
static var test_frame := -1
## Root metas: the drawn-frame count when the picture was last allocated (absent until then and once released), and the side the last full aim needed.
const _ARMED := &"lens_armed"
const _FULL_SIDE := &"lens_full_side"
## Root meta: the last drawn-frame count at which the HUD's lens was not fully in, and the frames the glass stays after it.
const _SEEN := &"lens_seen"
const HANDOFF_FRAMES := 2

static var _shader: Shader = null
## A put-away glass gives back its picture: the port shrinks to one pixel until [method update] next makes it live (each kept lens held a
## 384-pixel MSAA target, about 3.5 MB of video memory, for every scoped gun stowed in any view or kill-view rig). False keeps it, as before.
static var release_stowed := true
## Every lens shares one environment made from the scene's; false duplicates the scene's environment for each glass, as before.
static var share_environment := true
static var _env_source: Environment = null
static var _env_lens: Environment = null


## The glass for [param style] (a weapon's scope style: its `ocular` [x, y, z, radius]) in the model's space, or null headless / without an ocular.
## [param view_layer] is the render layer the gun is on (1 to 20, 0 for none): the lens camera leaves it out.
static func build(style: Dictionary, view_layer: int) -> Node3D:
	Optics.ensure_rain()
	var ocular: Variant = style.get("ocular", null)
	if DisplayServer.get_name() == "headless" or not (ocular is Array) or (ocular as Array).size() < 4 or float(ocular[3]) <= 0.0:
		return null
	var radius := float(ocular[3])
	var root := Node3D.new()
	root.name = "ScopeGlass"
	root.position = Vector3(float(ocular[0]), float(ocular[1]), float(ocular[2]))

	var port := SubViewport.new()
	port.name = "Port"
	port.size = Vector2i(RESOLUTION, RESOLUTION)
	port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	port.transparent_bg = false
	port.msaa_3d = Viewport.MSAA_2X
	# No omni or spot shadows in the lens: its own shadow atlas would redraw every lit caster for a picture this size.
	port.positional_shadow_atlas_size = 0
	root.add_child(port)
	root.set_meta(&"radius", radius)

	var camera := Camera3D.new()
	camera.name = "Lens"
	camera.near = 0.05
	camera.far = 2000.0
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	if view_layer > 0:
		camera.cull_mask = 0xFFFFF & ~(1 << (view_layer - 1))
	port.add_child(camera)

	var disc := MeshInstance3D.new()
	disc.name = "Disc"
	disc.mesh = _disc(radius)
	disc.position = Vector3(0.0, 0.0, DISC_LIFT)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("picture", port.get_texture())
	material.set_shader_parameter("radius", radius)
	disc.material_override = material
	if view_layer > 0:
		disc.layers = 1 << (view_layer - 1)
	disc.sorting_offset = 100.0
	root.add_child(disc)
	return root


## Whether the lens renders the scene at [param aim] (0 at the hip, 1 aimed): from [member live_from] on.
static func live_at(aim: float) -> bool:
	return aim >= live_from


## Whether the glass is seen: with the gun drawn, and in the scope body view only until the HUD's lens is fully in ([param surround],
## AwViewModel.scope_fraction, 1). Without it the raise looked into the model's opaque baked scope: a dark tunnel, not a scope.
static func shown_with(drawn: bool, body: bool, surround: float) -> bool:
	return drawn and not (body and surround >= 1.0)


## Frames drawn so far, by [member test_frame] in a test.
# hot-script: one engine getter, nothing to compute natively
static func drawn_frame() -> int:
	return test_frame if test_frame >= 0 else Engine.get_frames_drawn()


## [method shown_with], kept up [constant HANDOFF_FRAMES] more: the HUD follows a frame late and its picture needs one to be
## drawn, and with the glass gone by then the raise showed the opaque baked scope.
# hot-script: one meta and one compare a frame, nothing to compute natively
static func shown_through(root: Node3D, drawn: bool, body: bool, surround: float) -> bool:
	if shown_with(drawn, body, surround):
		root.set_meta(_SEEN, drawn_frame())
		return true
	return drawn and root.has_meta(_SEEN) and drawn_frame() - int(root.get_meta(_SEEN)) <= HANDOFF_FRAMES


## The lens picture's side (pixels) for a lens [param pixels] wide on screen: rounded up to [constant RESOLUTION_STEP], within
## [constant MIN_RESOLUTION] and [constant RESOLUTION].
static func side_for(pixels: float) -> int:
	return clampi(ceili(maxf(pixels, 1.0) / RESOLUTION_STEP) * RESOLUTION_STEP, MIN_RESOLUTION, RESOLUTION)


## Points the lens camera once a frame: [param main] the view model's camera, [param fov_scale] the zoom (0 or less: main's),
## [param shown] glass seen, [param aim] scope raise (0..1). Renders only while shown, past [member live_from], under a current
## camera, one frame at a time (UPDATE_ONCE), and once at the hip, so the disc has a picture from the first live frame.
static func update(root: Node3D, main: Camera3D, fov_scale: float, shown: bool, aim: float = 1.0) -> void:
	if not is_instance_valid(root):
		return
	root.visible = shown
	var port := root.get_node_or_null(^"Port") as SubViewport
	if port == null:
		return
	var seen := shown and main != null and main.current and root.is_visible_in_tree()
	var live := seen and live_at(aim)
	var sized := seen and _size_port(root, port, main, aim, live)
	_show_picture(root, root.get_node_or_null(^"Disc") as Node3D, live and drawn_frame() > int(root.get_meta(_ARMED)))
	port.render_target_update_mode = SubViewport.UPDATE_ONCE if live or sized else SubViewport.UPDATE_DISABLED
	var camera := port.get_node_or_null(^"Lens") as Camera3D
	if camera == null or not (live or sized):
		return
	# The camera looks down the tube from the ocular: the disc's own transform without its scale.
	camera.global_transform = Transform3D(root.global_transform.basis.orthonormalized(), root.global_transform.origin)
	var scale_by := fov_scale if fov_scale > 0.0 else 1.0
	camera.fov = clampf(rad_to_deg(2.0 * atan(tan(deg_to_rad(main.fov) * 0.5) * scale_by)), 1.0, 120.0)
	if camera.environment == null:
		camera.environment = _lens_environment(main)


## Shows [param disc] in place of the baked lens, or the other way round.
# hot-script: visibility flags on engine nodes, nothing to compute natively
static func _show_picture(root: Node3D, disc: Node3D, ready: bool) -> void:
	if disc != null:
		disc.visible = ready
	for baked: Variant in (root.get_meta(&"baked") if root.has_meta(&"baked") else _NO_BAKED):
		if is_instance_valid(baked):
			(baked as Node3D).visible = not ready


## Sizes [param port] to what the last full aim needed ([constant RESOLUTION] before there was one) and marks the frame; true when it
## did. Only at the hip or with no picture yet: a new size is an undrawn target, so mid-raise the opaque baked lens would show.
# hot-script: metas and one viewport resize, engine calls with nothing to compute natively
static func _size_port(root: Node3D, port: SubViewport, main: Camera3D, aim: float, live: bool) -> bool:
	if aim >= 0.999:
		root.set_meta(_FULL_SIDE, side_for(_lens_pixels(root, main)))
	var side := int(root.get_meta(_FULL_SIDE, RESOLUTION))
	if root.has_meta(_ARMED) and (live or port.size.x == side):
		return false
	port.size = Vector2i(side, side)
	root.set_meta(_ARMED, drawn_frame())
	return true


## Lets [param root]'s port give back its picture while the glass is put away (see [member release_stowed]): one pixel and no render.
## [method update] sizes it again the first frame it is live.
static func release(root: Node3D) -> void:
	if not release_stowed or not is_instance_valid(root):
		return
	var port := root.get_node_or_null(^"Port") as SubViewport
	if port == null:
		return
	port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	port.size = Vector2i(1, 1)
	root.remove_meta(_ARMED)


## Draws [param root]'s lens once at full size through [param main]'s view, for a load cover: the lens's own pass (its MSAA and
## environment) compiles its pipelines then, not on the first raised scope. The next [method update] puts it back as it should be.
static func prime(root: Node3D, main: Camera3D) -> void:
	if not is_instance_valid(root) or main == null:
		return
	var port := root.get_node_or_null(^"Port") as SubViewport
	if port == null:
		return
	var camera := port.get_node_or_null(^"Lens") as Camera3D
	if camera != null:
		camera.global_transform = main.global_transform
		camera.fov = main.fov
		if camera.environment == null:
			camera.environment = _lens_environment(main)
	var disc := root.get_node_or_null(^"Disc") as Node3D
	if disc != null:
		disc.visible = true
	port.size = Vector2i(RESOLUTION, RESOLUTION)
	root.remove_meta(_ARMED)
	port.render_target_update_mode = SubViewport.UPDATE_ONCE


## How many pixels wide the lens is on [param main]'s screen.
static func _lens_pixels(root: Node3D, main: Camera3D) -> float:
	var depth := -(main.global_transform.affine_inverse() * root.global_position).z
	if depth <= 0.001:
		return float(RESOLUTION)
	var radius := float(root.get_meta(&"radius", 0.0)) * root.global_transform.basis.get_scale().x
	var height := main.get_viewport().get_visible_rect().size.y
	return radius / (depth * tan(deg_to_rad(main.fov) * 0.5)) * height


## The scene's environment for the lens without its screen-space and volume passes (SSAO, SSIL, SSR, SDFGI, volumetric fog): their buffers
## would be built again for a small picture. Null when the scene has none (the lens then uses the world's, as before).
static func _lens_environment(main: Camera3D) -> Environment:
	var source := main.environment
	if source == null and main.get_world_3d() != null:
		source = main.get_world_3d().environment
	if source == null:
		return null
	if share_environment and source == _env_source and _env_lens != null:
		return _env_lens
	var env := source.duplicate() as Environment
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false
	if share_environment:
		_env_source = source
		_env_lens = env
	return env


## The baked placeholders (see [constant BAKED]) of [param model], hidden: the live glass and housing take their place. With [param glass]
## (built by [method build]) they are kept on it, and [method update] shows them again whenever the lens is not live.
static func hide_baked(model: Node, glass: Node3D = null) -> void:
	var found: Array[Node3D] = []
	for named in BAKED:
		var node := model.find_child(String(named), true, false) as Node3D
		if node != null:
			node.visible = false
			found.append(node)
	if glass != null:
		glass.set_meta(&"baked", found)


## A disc of [param radius] facing +Z (toward the eye), UVs mapped across it.
static func _disc(radius: float) -> ArrayMesh:
	var verts := PackedVector3Array([Vector3.ZERO])
	var uvs := PackedVector2Array([Vector2(0.5, 0.5)])
	var normals := PackedVector3Array([Vector3.BACK])
	var indices := PackedInt32Array()
	for i in SIDES:
		var dir := Vector2.from_angle(TAU * float(i) / float(SIDES))
		verts.append(Vector3(dir.x * radius, dir.y * radius, 0.0))
		uvs.append(Vector2(0.5 + dir.x * 0.5, 0.5 - dir.y * 0.5))
		normals.append(Vector3.BACK)
	for i in SIDES:
		indices.append_array([0, 1 + i, 1 + (i + 1) % SIDES])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
