extends Node3D

## Shared meshes and materials of AwShotFx, built once; split out for file size.

## Materials shared by every carrier's effects, built once.
static var _tracer_material: StandardMaterial3D = null
static var _beam_material: ShaderMaterial = null
static var _beam_glow_material: StandardMaterial3D = null
static var _beam_hit_material: StandardMaterial3D = null
static var _rail_material: ShaderMaterial = null
static var _flash_material: StandardMaterial3D = null
static var _spark_material: StandardMaterial3D = null
static var _puff_material: StandardMaterial3D = null
static var _hit_material: StandardMaterial3D = null
static var _petal_material: StandardMaterial3D = null
## The world flash and petals: depth-tested, so somebody else's flash never draws through the wall between you.
static var _flash_world_material: StandardMaterial3D = null
static var _petal_world_material: StandardMaterial3D = null
static var _mist_material: StandardMaterial3D = null
static var _smoke_material: StandardMaterial3D = null
static var _backblast_materials: Array[StandardMaterial3D] = []
static var _ragged_textures: Array[ImageTexture] = []
static var _mark_material: StandardMaterial3D = null
static var _brass_material: StandardMaterial3D = null
static var _brass_view_material: StandardMaterial3D = null
static var _hull_material: StandardMaterial3D = null
static var _shell_mesh: CylinderMesh = null
static var _streak: ArrayMesh = null
static var _quad: QuadMesh = null
static var _soft: GradientTexture2D = null
static var _spark_burst_tex: ImageTexture = null
static var _flame_tex: ImageTexture = null
## The pool's script (aw_fx_pool.gd), loaded at first use instead of named: the pool makes these
## effects, so naming it here closed a parser reference cycle Godot 4.7 never frees.
static var _pool_script: Script = null


## The pool's script, for its static functions.
static func _fx_pool() -> Script:
	if _pool_script == null:
		_pool_script = load("res://addons/fc_weapons/view/aw_fx_pool.gd")
	return _pool_script


## A strike's rays: angle (radians) and length, as a share of the picture's half side.
const SPARK_RAYS: Array[Vector2] = [Vector2(0.2, 0.95), Vector2(0.9, 0.55), Vector2(1.7, 0.8), Vector2(2.3, 0.45),
	Vector2(3.0, 0.9), Vector2(3.9, 0.6), Vector2(4.6, 0.98), Vector2(5.5, 0.7)]


## One tracer round, a unit long with its head at +Z: thin and clear at the tail, full and bright behind a short nose. A plain box
## read as a solid yellow bar with cut ends.
const STREAK_RINGS: Array[Vector3] = [Vector3(-0.5, 0.1, 0.0), Vector3(-0.1, 0.3, 0.22), Vector3(0.28, 0.5, 0.8), Vector3(0.44, 0.5, 1.0), Vector3(0.5, 0.12, 0.7)]


static func _streak_mesh() -> ArrayMesh:
	if _streak == null:
		var points := PackedVector3Array()
		var shades := PackedColorArray()
		var order := PackedInt32Array()
		for ring in STREAK_RINGS.size():
			var at := STREAK_RINGS[ring]  # x along the round, y half its width there, z how bright
			for side in 4:
				var turn := TAU * (float(side) + 0.5) / 4.0
				points.append(Vector3(cos(turn) * at.y * sqrt(2.0), sin(turn) * at.y * sqrt(2.0), at.x))
				shades.append(Color(1.0, 1.0, 1.0, at.z))
				if ring > 0:
					var here := ring * 4 + side
					var next := ring * 4 + (side + 1) % 4
					for corner: int in [here - 4, here, next, here - 4, next, next - 4]:  # perf-lint: allow alloc made once, then reused
						order.append(corner)
		var arrays := []  # perf-lint: allow alloc made once, then reused
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_COLOR] = shades
		arrays[Mesh.ARRAY_INDEX] = order
		_streak = ArrayMesh.new()
		_streak.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _streak


static func _quad_mesh() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _quad


## A white disc fading to nothing at its edge, made once.
static func _soft_disc() -> GradientTexture2D:
	if _soft == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
		gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		gradient.add_point(0.35, Color(1.0, 1.0, 1.0, 0.75))
		_soft = GradientTexture2D.new()
		_soft.gradient = gradient
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
	return _soft


static func _glow(colour: Color, billboard: bool, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_color = colour
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if billboard:
		# A quad with no texture is a square, and a square of light reads as a rendering
		# fault rather than as a flash. The soft disc is what makes it a glow.
		m.albedo_texture = _soft_disc()
	m.no_depth_test = false
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		# Without it a billboard ignores its node's scale, and every flash, spark and puff
		# is drawn one metre across whatever size it was given.
		m.billboard_keep_scale = true
	return m


static func _tracer_mat() -> StandardMaterial3D:
	if _tracer_material == null:
		_tracer_material = _glow(Color(1.0, 0.86, 0.52, 0.95), false, true)
		_tracer_material.vertex_color_use_as_albedo = true
	return _tracer_material


static func _shell_mesh_unit() -> CylinderMesh:
	if _shell_mesh == null:
		_shell_mesh = CylinderMesh.new()
		_shell_mesh.top_radius = 0.5
		_shell_mesh.bottom_radius = 0.5
		_shell_mesh.height = 1.0
		_shell_mesh.radial_segments = 10
		_shell_mesh.rings = 0
	return _shell_mesh


## Brass: lit and metallic, shaded along the tube.
static func _brass_mat() -> StandardMaterial3D:
	if _brass_material == null:
		_brass_material = StandardMaterial3D.new()
		# No emission: a glowing case read as a flat yellow bar, not brass (FC judge 2026-12-16, lmg D3). Rim light
		# gives the tube its shaded edge in shade instead.
		_brass_material.albedo_color = Color(0.72, 0.52, 0.2)
		_brass_material.metallic = 0.75
		_brass_material.roughness = 0.32
		_brass_material.rim_enabled = true
		_brass_material.rim = 0.35
		_brass_material.rim_tint = 0.8
	return _brass_material


## First-person brass: the same, with a low glow. Thrown out of the port into the shade of a gun drawn twice life size,
## shaded brass read as a dark gun-shaped piece beside the muzzle (FC real-match judge rm11-rm13, lmg D2); a third of
## the albedo stays brass, not the flat yellow bar full emission drew (lmg D3, 2026-12-16).
static func _brass_view_mat() -> StandardMaterial3D:
	if _brass_view_material == null:
		_brass_view_material = _brass_mat().duplicate() as StandardMaterial3D
		_brass_view_material.emission_enabled = true
		_brass_view_material.emission = _brass_view_material.albedo_color * 0.3
		_brass_view_material.emission_energy_multiplier = 1.0
	return _brass_view_material


static func _hull_mat() -> StandardMaterial3D:
	if _hull_material == null:
		_hull_material = StandardMaterial3D.new()
		_hull_material.albedo_color = Color(0.75, 0.12, 0.1)
		_hull_material.roughness = 0.6
		_hull_material.emission_enabled = true
		_hull_material.emission = Color(0.5, 0.06, 0.05)
		_hull_material.emission_energy_multiplier = 0.5
	return _hull_material


## The held beam: the Rail Rifle's ribbon ([constant RAIL_SHADER]), wider and bluer. A flat cyan box was "a flat cyan line" to the judge.
static func _beam_mat() -> ShaderMaterial:
	if _beam_material == null:
		_beam_material = ShaderMaterial.new()
		_beam_material.shader = _rail_mat().shader
		_beam_material.set_shader_parameter(&"glow_colour", Color(0.16, 0.55, 1.0))
		_beam_material.set_shader_parameter(&"min_px", 7.0)
		_beam_material.set_shader_parameter(&"max_px", 26.0)
	return _beam_material


## The soft light at the held beam's emitter and where it lands.
static func _beam_glow_mat() -> StandardMaterial3D:
	if _beam_glow_material == null:
		_beam_glow_material = _glow(Color(0.42, 0.78, 1.0, 1.0), true, true)
	return _beam_glow_material


## The light where the held beam lands, its depth drawn 8% nearer the eye: a camera-facing disc centred on a floor seen at a
## slant has its lower half under the floor, and was cut in a straight line there.
static func _beam_hit_mat() -> StandardMaterial3D:
	if _beam_hit_material == null:
		_beam_hit_material = _glow(Color(0.42, 0.78, 1.0, 1.0), true, true)
		_beam_hit_material.use_z_clip_scale = true
		_beam_hit_material.z_clip_scale = 0.92
	return _beam_hit_material


## The Rail Rifle's beam: a ribbon turned to face the camera in the vertex stage, a few pixels wide (its node's x scale is the width in metres,
## held between 4 and 12 px at 1080 lines, never under 4 px), a white core in a cyan glow that falls to nothing at its edges, with a ripple running down it.
## The box it replaced was a 16 cm slab with hard edges, a sixth of the screen wide from the eye (judge round 4, 2026-12-14).
## Its node's transparency still fades it: ALPHA starts at 1 - transparency and is only multiplied here.
const RAIL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 glow_colour : source_color = vec4(0.30, 0.72, 1.0, 1.0);
uniform vec4 core_colour : source_color = vec4(0.88, 0.97, 1.0, 1.0);
uniform float min_px = 4.0;
uniform float max_px = 12.0;
varying float span;

void vertex() {
	vec3 axis = (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float width = length((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	span = length(axis);
	vec3 own = (MODELVIEW_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0)).xyz;
	vec3 other = (MODELVIEW_MATRIX * vec4(0.0, -VERTEX.y, 0.0, 1.0)).xyz;
	float near_z = -0.05;
	if (other.z > near_z && own.z < near_z) {
		other = mix(own, other, (own.z - near_z) / (own.z - other.z));
	}
	vec4 own_clip = PROJECTION_MATRIX * vec4(own, 1.0);
	vec4 other_clip = PROJECTION_MATRIX * vec4(other, 1.0);
	vec2 own_px = own_clip.xy / max(abs(own_clip.w), 1e-4) * VIEWPORT_SIZE;
	vec2 other_px = other_clip.xy / max(abs(other_clip.w), 1e-4) * VIEWPORT_SIZE;
	vec2 dir = (other_px - own_px) * -sign(VERTEX.y);
	vec2 side = length(dir) > 1e-3 ? normalize(vec2(-dir.y, dir.x)) : vec2(1.0, 0.0);
	float lines = VIEWPORT_SIZE.y / 1080.0;
	float px = width * PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5 / max(-own.z, 0.01);
	// Never under min_px on a small screen: at 720 lines the scaled floor was 1.7 px and the 24% core under a pixel, a dotted line.
	px = clamp(px, max(min_px * lines, min_px), max(max_px * lines, min_px));
	own_clip.xy += side * px * VERTEX.x * 2.0 / VIEWPORT_SIZE * own_clip.w;
	POSITION = own_clip;
}

void fragment() {
	float d = abs(UV.x - 0.5) * 2.0;
	float glow = exp(-d * d * 4.0) * (1.0 - d);
	float core = 1.0 - smoothstep(0.0, 0.24, d);
	float from_muzzle = UV.y * span;
	float ripple = 0.78 + 0.22 * sin(from_muzzle * 9.0 - TIME * 60.0);
	ALBEDO = glow_colour.rgb * glow * ripple + core_colour.rgb * core * 1.3;
	ALPHA *= clamp(max(glow, core), 0.0, 1.0) * smoothstep(0.0, 0.05, from_muzzle);
}
"""


static func _rail_mat() -> ShaderMaterial:
	if _rail_material == null:
		var shader := Shader.new()
		shader.code = RAIL_SHADER
		_rail_material = ShaderMaterial.new()
		_rail_material.shader = shader
	return _rail_material


## Lays the unit quad from [param from] to [param to] for [constant RAIL_SHADER]: local +y points at [param from] (y +0.5, UV.y 0, the
## muzzle) and [param to] is y -0.5 (UV.y 1); x carries [param width] in metres, which the shader turns into pixels and keeps facing the camera.
static func _place_ribbon(node: Node3D, from: Vector3, to: Vector3, width: float) -> void:
	var along := from - to
	var span := along.length()
	if span < 0.001 or not along.is_finite():
		return
	var y := along / span
	var up := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x := up.cross(y).normalized()
	var z := x.cross(y).normalized()
	node.global_transform = Transform3D(Basis(x * width, y * span, z * width), (from + to) * 0.5)


## [param through] (first person) draws over the gun; false (another player's gun) is depth-tested, so a wall hides it.
static func _flash_mat(through: bool = true) -> StandardMaterial3D:
	if not through:
		if _flash_world_material == null:
			_flash_world_material = _glow(Color(1.0, 0.74, 0.32, 1.0), true, true)
			_flash_world_material.albedo_texture = _ragged_puff(1)
		return _flash_world_material
	if _flash_material == null:
		_flash_material = _glow(Color(1.0, 0.74, 0.32, 1.0), true, true)
		_flash_material.albedo_texture = _ragged_puff(1)
		# The flash sits a few centimetres past the muzzle, inside the depth the barrel
		# has already written in first person. Tested against it, half the flash is cut
		# off by the gun that made it.
		_flash_material.no_depth_test = true
		_flash_material.render_priority = 1
	return _flash_material


static func _spark_mat() -> StandardMaterial3D:
	if _spark_material == null:
		_spark_material = _glow(Color(1.0, 0.9, 0.6, 1.0), true, true)
		# Thin rays off a small hot point: any round disc, hard or soft, read as a lit ball on the wall.
		_spark_material.albedo_texture = _spark_burst()
	return _spark_material


## A strike's burst: a hot point with uneven rays that taper to nothing, drawn once for every spark.
static func _spark_burst() -> ImageTexture:
	if _spark_burst_tex == null:
		var side := 64
		var image := Image.create_empty(side, side, true, Image.FORMAT_RGBA8)
		var middle := Vector2.ONE * (side - 1) * 0.5
		for y in side:
			for x in side:
				var from := (Vector2(x, y) - middle) / (side * 0.5)
				var out := from.length()
				var alpha := clampf(1.0 - out / 0.16, 0.0, 1.0)
				for ray in SPARK_RAYS.size():
					var along := from.dot(Vector2.from_angle(SPARK_RAYS[ray].x))
					if along <= 0.0 or along >= SPARK_RAYS[ray].y:
						continue
					var left := 1.0 - along / SPARK_RAYS[ray].y
					var off := sqrt(maxf(out * out - along * along, 0.0))
					alpha = maxf(alpha, left * clampf(1.0 - off / (0.02 + 0.05 * left), 0.0, 1.0))
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
		image.generate_mipmaps()
		_spark_burst_tex = ImageTexture.create_from_image(image)
	return _spark_burst_tex


static func _puff_mat() -> StandardMaterial3D:
	if _puff_material == null:
		# Darker and warmer than the pale grey it was: grey dust on a grey wall was invisible on
		# every frame of the contact sheet after the spark had gone.
		_puff_material = _glow(Color(0.36, 0.32, 0.27, 0.8), true, false)
		_puff_material.albedo_texture = _ragged_puff(2)
	return _puff_material


## The flash's petals: additive like the flash and, like it, drawn over the barrel that made it.
static func _petal_mat(through: bool = true) -> StandardMaterial3D:
	if not through:
		if _petal_world_material == null:
			_petal_world_material = _glow(Color(1.0, 0.62, 0.22, 0.95), false, true)
			_petal_world_material.albedo_texture = _flame_tongue()
		return _petal_world_material
	if _petal_material == null:
		_petal_material = _glow(Color(1.0, 0.62, 0.22, 0.95), false, true)
		_petal_material.albedo_texture = _flame_tongue()
		_petal_material.no_depth_test = true
		_petal_material.render_priority = 1
	return _petal_material


## A flame tongue for a petal: narrow and white at the muzzle (the quad's foot), fullest a third of the way out, then drawn to a
## torn orange tip. Drawn once; a stretched disc read as a flat orange leaf.
static func _flame_tongue() -> ImageTexture:
	if _flame_tex == null:
		var noise := FastNoiseLite.new()
		noise.seed = 5
		noise.frequency = 0.09
		var image := Image.create_empty(32, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			var out := 1.0 - (y + 0.5) / 64.0
			var wide := lerpf(0.35, 0.8, smoothstep(0.0, 0.3, out)) * (1.0 - smoothstep(0.3, 1.0, out))
			for x in 32:
				var n := noise.get_noise_2d(x, y)
				var off := absf((x + 0.5) / 16.0 - 1.0 + n * 0.5 * out)
				var solid := clampf(1.0 - off / maxf(wide, 0.001), 0.0, 1.0)
				solid = smoothstep(0.0, 0.6, solid) * smoothstep(0.0, 0.06, out) * clampf(1.15 - out + n * 0.5 * out, 0.0, 1.0)
				image.set_pixel(x, y, Color(1.0, lerpf(1.0, 0.75, out), lerpf(1.0, 0.5, out), solid))
		image.generate_mipmaps()
		_flame_tex = ImageTexture.create_from_image(image)
	return _flame_tex


static func _hit_mat() -> StandardMaterial3D:
	if _hit_material == null:
		_hit_material = _glow(Color(0.85, 0.05, 0.04, 0.95), true, false)
		_hit_material.albedo_texture = _ragged_puff(1)
	return _hit_material


static func _mist_mat() -> StandardMaterial3D:
	if _mist_material == null:
		_mist_material = _glow(Color(0.45, 0.02, 0.03, 0.6), true, false)
		_mist_material.albedo_texture = _ragged_puff(0)
	return _mist_material


## A heavy gun's muzzle smoke: a pale grey, mixed (smoke hides what is behind it, it does not glow).
static func _smoke_mat() -> StandardMaterial3D:
	if _smoke_material == null:
		_smoke_material = _glow(Color(0.62, 0.6, 0.56, 0.4), true, false)
		# A torn edge: any smooth disc, hard or soft, reads as a white ball beside the gun.
		_smoke_material.albedo_texture = _ragged_puff(0)
	return _smoke_material


## A rocket's backblast: denser and darker than the muzzle smoke, which at its alpha is not seen from beside the shooter.
## One of [constant PUFF_SHAPES] by [param index], so a string of puffs is not one shape repeated.
static func _backblast_mat(index: int = 0) -> StandardMaterial3D:
	if _backblast_materials.is_empty():
		for i in PUFF_SHAPES:
			var made := _glow(Color(0.5, 0.48, 0.45, 0.6), true, false)
			made.albedo_texture = _ragged_puff(i)
			_backblast_materials.append(made)
	return _backblast_materials[index % PUFF_SHAPES]


const PUFF_SHAPES := 3
const PUFF_PIXELS := 64


## A cloud: noise eaten into a disc from the rim inward, white with the shape in its alpha. Drawn once, under the load gate.
static func _ragged_puff(index: int) -> ImageTexture:
	if _ragged_textures.is_empty():
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.045
		noise.fractal_octaves = 4
		var half := PUFF_PIXELS * 0.5
		for i in PUFF_SHAPES:
			noise.seed = 11 + i * 37
			var image := Image.create_empty(PUFF_PIXELS, PUFF_PIXELS, true, Image.FORMAT_RGBA8)
			for y in PUFF_PIXELS:
				for x in PUFF_PIXELS:
					var rim := Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
					var n := noise.get_noise_2d(x, y)
					var solid := smoothstep(0.0, 0.7, 1.0 - rim + n * 0.7) * smoothstep(1.0, 0.8, rim)
					var shade := clampf(0.86 + n * 0.35, 0.0, 1.0)
					image.set_pixel(x, y, Color(shade, shade, shade, solid))
			image.generate_mipmaps()
			_ragged_textures.append(ImageTexture.create_from_image(image))
	return _ragged_textures[index % PUFF_SHAPES]


## A soft dark disc laid on the surface, not a billboard. Mixed, not added: added black is
## nothing at all.
static func _mark_mat() -> StandardMaterial3D:
	if _mark_material == null:
		_mark_material = _glow(Color(0.05, 0.045, 0.04, 0.85), false, false)
		_mark_material.albedo_texture = _soft_disc()
		# Drawn over the surface it sits on, a few millimetres off it: without the offset it
		# flickers in and out of the wall (z-fighting), and depth-tested it still hides behind
		# whatever stands in front of the wall.
		_mark_material.render_priority = -1
	return _mark_material


## A width that stays about the same on screen at any distance.
## Fixed widths vanish: a tracer is seen end-on, and [param per_metre] 0.004 keeps it a few pixels wide.
## Capped at 8 cm: 25 cm from a kill-cam far from the shot was a pink pillar (video 2026-11).
func _screen_width(at: Vector3, per_metre: float) -> float:
	var camera := get_viewport().get_camera_3d() if get_viewport() != null else null
	var distance := camera.global_position.distance_to(at) if camera != null else 4.0
	return clampf(distance * per_metre, 0.004, 0.08)


## How much larger an impact is drawn for being far away: 1 within six metres, rising to
## 4 at twenty-four. The same reason as [method _screen_width], held to a gentler curve,
## because a spark the size of a door at range reads as an explosion.
func _distance_scale(at: Vector3) -> float:
	var camera := get_viewport().get_camera_3d() if get_viewport() != null else null
	if camera == null:
		return 1.0
	return clampf(camera.global_position.distance_to(at) / 6.0, 1.0, 4.0)


## Lays a unit box along [param along], centred on [param centre], [param span] long.
static func _place_along(
	node: Node3D, centre: Vector3, along: Vector3, span: float, width: float
) -> void:
	var z := along.normalized()
	if not z.is_finite() or z.is_zero_approx():
		return

	var up := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	node.global_transform = Transform3D(
		Basis(x * width, y * width, z * maxf(0.001, span)), centre
	)


## Builds every shared mesh, texture and material now and returns them for a draw under the load
## gate (GSLoadGate.warm_up), so the first shot compiles nothing.
static func warm() -> Array:
	return [
		_streak_mesh(), _quad_mesh(), _shell_mesh_unit(), _soft_disc(),
		_tracer_mat(), _beam_mat(), _beam_glow_mat(), _beam_hit_mat(), _rail_mat(), _flash_mat(), _spark_mat(), _puff_mat(), _petal_mat(),
		_hit_mat(), _mist_mat(), _smoke_mat(), _backblast_mat(), _mark_mat(), _brass_mat(), _hull_mat(),
	] + _over_warm()


## The pack flash art's shaders (gs-fx, Binbun), which a first-person flash draws with [method over_shader].
const PACK_FLASH_SHADERS := [
	"res://addons/gs_fx/art/binbun_muzzle/BinbunVFX/muzzle_flash/shader/base.gdshader",
	"res://addons/gs_fx/art/binbun_muzzle/BinbunVFX/muzzle_flash/shader/glow.gdshader",
]

## Each pack flash shader with its depth test off, by the original (and each copy by itself).
static var _over_shaders: Dictionary = {}


## [param shader] drawn over whatever is in front of it, as the core quad is: seen from the eye the gun's receiver and the hands are in front of the muzzle,
## so a depth-tested flash hides behind the revolver and the big guns. One copy per shader, built under the load gate by [method warm].
## Null for null; the shader itself when it names no render mode.
static func over_shader(shader: Shader) -> Shader:
	if shader == null:
		return null
	if _over_shaders.has(shader):
		return _over_shaders[shader]
	var own := shader
	if shader.code.contains("render_mode "):
		own = Shader.new()
		own.code = shader.code.replace("render_mode ", "render_mode depth_test_disabled, ")
	_over_shaders[shader] = own
	_over_shaders[own] = own
	return own


## One material per pack flash shader, drawn over the gun, for the load gate to draw once. Empty without gs-fx.
static func _over_warm() -> Array:
	var out := []
	for path: String in PACK_FLASH_SHADERS:
		if not ResourceLoader.exists(path):
			continue
		var mat := ShaderMaterial.new()
		mat.shader = over_shader(load(path) as Shader)
		mat.set_shader_parameter("proximity_fade", false)
		out.append(mat)
	return out
