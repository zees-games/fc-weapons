extends RefCounted

## The glass and lit elements of optics. One lit, see-through glass shader (fresnel and real sky reflections, a coating tint that
## turns with the angle, a darkened edge, a little dirt) which also draws a sight's collimated reticle: it sits along the sight's
## axis from wherever the eye is, so it stays on the aim point as the head or gun moves inside the window. Everything runs on the
## GPU and uses no screen textures, so it is the same on the web (gl_compatibility). Preloaded by path (no `class_name`).

const TextureTiers := preload("res://addons/fc_weapons/art/aw_texture_tiers.gd")

## Rain drops on a lens, shared with the scope's picture disc: the global `aw_rain` (0 dry to 1 downpour, [method set_rain])
## sets how many cells hold a drop. xy is the offset from the drop's middle in drop radii, z how much of it is there.
const RAIN_CODE := """
global uniform float aw_rain;

float drop_hash(vec2 p) {
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}

vec3 rain_drop(vec2 p, float cells, float time) {
	vec2 g = p * cells;
	vec2 cell = floor(g);
	float h = drop_hash(cell);
	float life = fract(time * (0.06 + 0.09 * h) + h * 7.0);
	if (drop_hash(cell + floor(time * (0.06 + 0.09 * h) + h * 7.0) * 1.7 + 3.7) > aw_rain * 0.75) {
		return vec3(0.0);
	}
	vec2 middle = vec2(0.3) + 0.4 * vec2(drop_hash(cell + 1.3), drop_hash(cell + 2.9));
	vec2 d = (fract(g) - middle) / (0.1 + 0.18 * drop_hash(cell + 5.1));
	return vec3(d, (1.0 - smoothstep(0.75, 1.0, length(d))) * (1.0 - smoothstep(0.65, 1.0, life)));
}
"""

## Reticle shapes [method window] draws.
enum Reticle { NONE, DOT, HOLO, CHEVRON, CIRCLE_DOT }

const RED := Color(1.0, 0.11, 0.06)

const _HEAD := """
shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
"""

const _BODY := """
uniform vec3 centre = vec3(0.0);
uniform vec2 half_size = vec2(0.0);
uniform vec3 to_eye = vec3(0.0, 0.0, 1.0);
uniform vec3 up_axis = vec3(0.0, 1.0, 0.0);
uniform int reticle = 0;
uniform vec3 reticle_colour : source_color = vec3(1.0, 0.11, 0.06);
uniform float density = 0.05;
uniform int quality = 3;
uniform bool one_sided = true;

varying vec3 local_at;
varying vec3 local_normal;
varying vec3 axis_view;
varying vec3 up_view;
varying float scale_view;

void vertex() {
	local_at = VERTEX;
	local_normal = NORMAL;
	axis_view = normalize((MODELVIEW_MATRIX * vec4(-to_eye, 0.0)).xyz);
	up_view = normalize((MODELVIEW_MATRIX * vec4(up_axis, 0.0)).xyz);
	scale_view = length((MODELVIEW_MATRIX * vec4(up_axis, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float bar(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

/** Distance to the reticle's lit marks at p, in window radii. */
float marks(vec2 p) {
	float dot_d = length(p) - 0.055;
	if (reticle == 2) {
		float ring = abs(length(p) - 0.6) - 0.016;
		float ticks = min(min(bar(p, vec2(0.6, 0.0), vec2(0.76, 0.0)), bar(p, vec2(-0.6, 0.0), vec2(-0.76, 0.0))),
			min(bar(p, vec2(0.0, 0.6), vec2(0.0, 0.76)), bar(p, vec2(0.0, -0.6), vec2(0.0, -0.76)))) - 0.018;
		return min(min(ring, ticks), length(p) - 0.04);
	}
	if (reticle == 3) {
		vec2 q = vec2(abs(p.x), p.y);
		return min(bar(q, vec2(0.0, 0.0), vec2(0.14, -0.14)) - 0.028, bar(p, vec2(0.0, -0.28), vec2(0.0, -0.62)) - 0.012);
	}
	if (reticle == 4) {
		return min(abs(length(p) - 0.34) - 0.016, dot_d);
	}
	return dot_d - 0.015;
}

void fragment() {
	if (one_sided && !FRONT_FACING) {
		discard;
	}
	vec3 n_model = normalize(local_normal);
	float face = abs(dot(n_model, to_eye));
	vec3 rel = local_at - centre;
	vec3 right_axis = cross(up_axis, to_eye);
	vec2 at = vec2(0.0);
	float edge = 0.0;
	if (half_size.x > 0.0) {
		at = vec2(dot(rel, right_axis) / half_size.x, dot(rel, up_axis) / half_size.y);
		edge = smoothstep(0.62, 1.04, length(at));
	}
	// A slight dome, so a flat pane does not mirror one single colour.
	vec3 bent = NORMAL;
	if (quality > 0) {
		vec3 up_n = up_view - NORMAL * dot(up_view, NORMAL);
		vec3 right_n = cross(up_n, NORMAL);
		bent = normalize(NORMAL + (right_n * at.x + up_n * at.y) * 0.22);
	}
	float facing = clamp(abs(dot(bent, VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 3.0);
	float dirt = 0.0;
	if (quality > 1 && half_size.x > 0.0) {
		float smudge = smoothstep(0.55, 0.85, noise(at * 2.3 + 7.0) * 0.7 + noise(at * 6.0) * 0.3);
		float dust = step(0.985, hash(floor(at * 34.0))) * noise(at * 34.0);
		dirt = smudge * (0.25 + 0.75 * edge) * 0.5 + dust * 0.6;
	}
	// Anti-reflection coating: the colour it sends back walks from magenta through green to blue with the angle.
	float turn = (1.0 - facing) * 9.0 + dot(at, vec2(0.55, 0.8)) * 1.1;
	vec3 coating = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + (quality > 0 ? turn : 0.0) + 2.6);
	coating = mix(vec3(0.35, 0.55, 0.75), coating, 0.5);
	vec3 world_ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, bent), 0.0)).xyz;
	float sky = smoothstep(-0.25, 0.6, normalize(world_ray).y);
	float sheen = 0.05 + 0.6 * fresnel + 0.1 * sky * (0.35 + 0.65 * smoothstep(-0.1, 1.0, at.y)) + 0.13 * edge;
	// Two bright bands, the image of a window of sky, that slide as the lens turns, and the coating's ring near the rim.
	float slide = world_ray.y * 0.35 + world_ray.x * 0.2;
	float inside_pane = (1.0 - smoothstep(0.82, 1.0, length(at))) * step(0.0001, half_size.x);
	float along_band = at.x * 0.55 + at.y * 0.83 + slide;
	float band = smoothstep(0.2, 0.02, abs(along_band - 0.55)) + 0.45 * smoothstep(0.07, 0.0, abs(along_band - 0.22));
	float ring = smoothstep(0.66, 0.9, length(at)) * inside_pane;
	sheen += 0.12 * ring;
	vec3 mirrored = coating * sheen + vec3(0.75, 0.88, 1.0) * band * 0.16 * inside_pane + vec3(0.6) * dirt * 0.18;
	float alpha = clamp(density + 0.03 + edge * 0.5 + fresnel * 0.3 + dirt * 0.1 + band * 0.05 * inside_pane, 0.0, 1.0);
	// Rain drops standing on the glass: a dark lower rim and a bright upper glint each.
	if (aw_rain > 0.0 && quality > 0 && half_size.x > 0.0) {
		vec3 drop = rain_drop(at, 4.5, TIME);
		float glint = smoothstep(0.55, 0.0, length(drop.xy - vec2(-0.3, 0.35))) * drop.z;
		float lip = smoothstep(0.45, 0.95, length(drop.xy)) * drop.z;
		mirrored += vec3(0.85, 0.92, 1.0) * (glint * 0.55 + lip * 0.08 * step(drop.y, 0.0));
		alpha = clamp(alpha + lip * 0.3, 0.0, 1.0);
	}

	float lit = 0.0;
	float halo = 0.0;
	if (reticle > 0 && face > 0.7 && dot(rel, to_eye) >= -0.0002) {
		vec3 ray = normalize(VERTEX);
		float along = dot(ray, axis_view);
		if (along > 0.2 && half_size.x > 0.0) {
			vec3 right_view = normalize(cross(axis_view, up_view));
			float window = min(half_size.x, half_size.y) * scale_view / max(length(VERTEX), 0.001);
			vec2 p = vec2(dot(ray, right_view), dot(ray, up_view)) / (along * window);
			float d = marks(p);
			float px = clamp(fwidth(p.x) + fwidth(p.y), 0.002, 0.12);
			lit = 1.0 - smoothstep(-px * 0.5, px, d);
			halo = quality > 0 ? exp(-max(d, 0.0) * 19.0) * 0.5 + exp(-max(d, 0.0) * 5.0) * 0.08 : 0.0;
			halo *= 1.0 - lit;
			// The window crops it, as the sight's own housing does.
			float inside = 1.0 - smoothstep(0.9, 1.02, length(at));
			lit *= inside;
			halo *= inside;
		}
	}
	vec3 hot = mix(reticle_colour, vec3(1.0, 0.62, 0.45), smoothstep(0.75, 1.0, lit) * 0.45);
	// Lit by the scene: reflections and the reticle's boost follow sun, lamps and night; the reticle keeps its own glow floor.
	ALBEDO = mirrored * (1.0 - lit) + reticle_colour * lit * 0.25;
	EMISSION = mirrored * 0.12 * (1.0 - lit) + hot * (lit * 1.3 + halo * 0.8);
	ALPHA = clamp(alpha + lit, 0.0, 1.0);
	ROUGHNESS = 0.04 + dirt * 0.4;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}

void light() {
	float shine = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.55 + 0.45 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) / PI;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(shine, 180.0) * 0.5 / PI;
}
"""

## The reticle each see-through sight's window draws, by its model's name.
const RETICLES: Dictionary[String, Reticle] = {
	"red_dot": Reticle.DOT,
	"canted_dot": Reticle.DOT,
	"holo": Reticle.HOLO,
	"holo_mag": Reticle.HOLO,
	"prism_3x": Reticle.CIRCLE_DOT,
	"prism_4x": Reticle.CHEVRON,
}
## How much light the glass of a see-through sight and of a tube scope holds back.
const SIGHT_DENSITY := 0.035
const SCOPE_DENSITY := 0.22
## The soft light round a red dot: added over the scene, brightest at the middle of its ball, nothing at its edge.
const HALO_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never;
uniform vec3 colour : source_color;
void fragment() {
	float middle = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	ALBEDO = colour * pow(middle, 5.0) * 0.55;
}
"""

## The web's wall pass (see AwViewModelMaterials): the pane marks the stencil, its copy draws where the world hid it.
const _MARK := "stencil_mode write, compare_always, 1;\n"
const _HIDDEN := "render_mode depth_test_disabled;\nstencil_mode read, compare_not_equal, 1;\n"

static var _shaders: Dictionary[String, Shader] = {}
static var _windows: Dictionary[String, ShaderMaterial] = {}
static var _revealed: Dictionary[ShaderMaterial, ShaderMaterial] = {}
static var _markers: Dictionary[Material, StandardMaterial3D] = {}
## A model's own material -> what it is drawn with, so every copy of a gun shares one.
static var _restyled: Dictionary[Material, Material] = {}


static func _load_shader(extra: String) -> Shader:
	if not _shaders.has(extra):
		var shader := Shader.new()
		ensure_rain()
		shader.code = _HEAD + extra + RAIN_CODE + _BODY
		_shaders[extra] = shader
	return _shaders[extra]


static var _rain_ready := false


## Makes the `aw_rain` global before the first glass shader compiles.
static func ensure_rain() -> void:
	if not _rain_ready:
		_rain_ready = true
		RenderingServer.global_shader_parameter_add(&"aw_rain", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)


## How hard it rains on every lens, 0 dry to 1: a game sets it when its weather changes.
# hot-script: hook set on a weather change, one global write
static func set_rain(level: float) -> void:
	ensure_rain()
	RenderingServer.global_shader_parameter_set(&"aw_rain", clampf(level, 0.0, 1.0))


## The glass of a pane filling [param box] (its mesh's own space; an empty box draws no edge, dirt or reticle). [param shape] is
## the [enum Reticle] it shows, [param density] how much it blocks, [param toward_eye] and [param up] the pane's axes.
static func make_window(box: AABB, shape: Reticle = Reticle.NONE, density: float = 0.05, toward_eye: Vector3 = Vector3.BACK,
		up: Vector3 = Vector3.UP, one_sided: bool = true) -> ShaderMaterial:
	var key := "%s|%d|%f|%s|%s|%s|%d" % [box, shape, density, toward_eye, up, one_sided, AwShotFx.smoke_quality]
	if not _windows.has(key):
		var material := ShaderMaterial.new()
		material.shader = _load_shader("")
		material.resource_name = "optic_glass"
		var right := up.cross(toward_eye).abs()
		material.set_shader_parameter(&"centre", box.get_center())
		material.set_shader_parameter(&"half_size", Vector2(box.size.dot(right), box.size.dot(up.abs())) * 0.5)
		material.set_shader_parameter(&"to_eye", toward_eye)
		material.set_shader_parameter(&"up_axis", up)
		material.set_shader_parameter(&"reticle", shape)
		material.set_shader_parameter(&"reticle_colour", RED)
		material.set_shader_parameter(&"density", density)
		material.set_shader_parameter(&"quality", AwShotFx.smoke_quality)
		material.set_shader_parameter(&"one_sided", one_sided)
		# Over the gun's own see-through parts, under the muzzle flash.
		material.render_priority = 2 if shape != Reticle.NONE else 1
		_windows[key] = material
	return _windows[key]


## The pair the web draws for [param source], a material of [method window]: the view copy, with its wall pass in `next_pass`.
static func revealed(source: ShaderMaterial) -> ShaderMaterial:
	if not _revealed.has(source):
		var seen := source.duplicate() as ShaderMaterial
		seen.shader = _load_shader(_MARK)
		seen.render_priority = Material.RENDER_PRIORITY_MAX
		var hidden := source.duplicate() as ShaderMaterial
		hidden.shader = _load_shader(_HIDDEN)
		hidden.render_priority = 0
		seen.set_meta(&"hidden_pass", hidden)
		_revealed[source] = seen
	return _revealed[source]


## Whether [param material] is a pane of [method window].
static func is_window(material: Material) -> bool:
	return material is ShaderMaterial and (material as ShaderMaterial).shader == _shaders.get("")


## Drops what was made from [param source] and returns its restyled copy, or null.
static func clear_source(source: Material) -> Material:
	var made: Material = _restyled.get(source)
	_restyled.erase(source)
	_markers.erase(source)
	return made


## The gun models' own lenses and tritium beads, by material name, on [param root]'s meshes: baked glass gets the pane, a
## `sight_bead` glows faintly (tritium: paint by day, a point of light at night).
# hot-script: runs as a model is instantiated (an equip or a build), never per frame
static func make_restyled(root: Node3D) -> Node3D:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		for s in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(s)
			if source == null:
				continue
			var named := source.resource_name
			if named != "sight_bead" and named != "Glass" and named != "scope_glass":
				continue
			if not _restyled.has(source):
				_restyled[source] = _make_over(source, named)
			mesh.set_surface_override_material(s, _restyled[source])
	return root


static func _make_over(source: Material, named: String) -> Material:
	if named == "sight_bead":
		if not source is StandardMaterial3D:
			return source
		return make_lit(source, (source as StandardMaterial3D).albedo_color, 0.45)
	# Under its own name: the scope housing and the lens tests find baked glass by it.
	var pane := make_window(AABB(), Reticle.NONE, 0.14).duplicate() as ShaderMaterial
	pane.resource_name = named
	pane.set_shader_parameter(&"one_sided", false)
	return pane


## A tritium bead, a laser's aperture or a lamp's lens: [param source] (when a standard material) with a glow of [param colour].
static func make_lit(source: Material, colour: Color, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = (source as StandardMaterial3D).duplicate() if source is StandardMaterial3D else StandardMaterial3D.new()
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = energy
	material.roughness = 0.08
	material.metallic_specular = 0.8
	if material.albedo_texture != null:
		TextureTiers.register(material)
	return material


## The unseen copy of [param painted], a `reticle*` mesh's material: the mesh stays to say where the window draws the mark.
static func make_marker(painted: StandardMaterial3D) -> StandardMaterial3D:
	if not _markers.has(painted):
		var unseen := painted.duplicate() as StandardMaterial3D
		unseen.albedo_color.a = 0.0
		_markers[painted] = unseen
	return _markers[painted]


## Gives every glass surface of [param part] (the model [param model]) its pane. A see-through sight ([param aim]) also draws the
## collimated reticle in [param sighted], and its flat [param painted] one is then unseen. Returns how many surfaces it glazed.
# hot-script: only when an optic is fitted or its gun equipped (apply), never per frame
static func glaze(part: Node3D, model: String, aim: StringName, sighted: MeshInstance3D, painted: StandardMaterial3D) -> int:
	var done := 0
	var shape: Reticle = RETICLES.get(model, Reticle.NONE) if aim == &"glass" else Reticle.NONE
	var density := SCOPE_DENSITY if aim == &"scoped" else SIGHT_DENSITY
	for node in part.get_children():
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var own := String(mesh.name).ends_with("_glass")
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(s)
			if mat == null or not mat.resource_name.to_lower().contains("glass"):
				continue
			mesh.set_surface_override_material(s, make_window(mesh.get_aabb() if own else AABB(),
				shape if mesh == sighted else Reticle.NONE, density))
			done += 1
	if shape != Reticle.NONE and sighted != null:
		for node in part.get_children():
			var mesh := node as MeshInstance3D
			if mesh == null or mesh.mesh == null:
				continue
			for s in mesh.mesh.get_surface_count():
				if mesh.get_surface_override_material(s) == painted:
					mesh.set_surface_override_material(s, make_marker(painted))
	return done


## A laser's aperture glows in its beam's red; a flashlight's front is a real lens over its reflector, its emitter lit.
# hot-script: only when a part is fitted or its gun equipped (apply), never per frame
static func light_lamps(part: Node3D, model: String) -> void:
	for node in part.get_children():
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		for s in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(s)
			var named := source.resource_name if source != null else ""
			if named == "laser_glass":
				mesh.set_surface_override_material(s, make_lit(source, RED, 1.6))
			elif model == "flashlight" and named == "Material.002":
				mesh.set_surface_override_material(s, make_window(AABB(), Reticle.NONE, 0.08))
			elif model == "flashlight" and named == "Material.006":
				mesh.set_surface_override_material(s, make_lit(source, Color(1.0, 0.93, 0.78), 0.9))
