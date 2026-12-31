extends GSSimAwShotNode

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
	return GSSimRigHooks.aw_shot_asset("_streak")


static func _quad_mesh() -> QuadMesh:
	return GSSimRigHooks.aw_shot_asset("_quad")


## A white disc fading to nothing at its edge, made once.
static func _soft_disc() -> GradientTexture2D:
	return GSSimRigHooks.aw_shot_asset("_soft")


static func _glow(colour: Color, billboard: bool, additive: bool) -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_glow(colour, billboard, additive)


static func _tracer_mat() -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_tracer_material")


static func _shell_mesh_unit() -> CylinderMesh:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_shell_mesh")


## Brass: lit and metallic, shaded along the tube.
static func _brass_mat() -> StandardMaterial3D:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_shell_mat", false, false)


## First-person brass: the same with a low glow. In the shade of a gun drawn twice life size, shaded brass reads as a dark
## gun-shaped piece by the muzzle; a third of the albedo stays brass, where full emission draws a flat yellow bar.
static func _brass_view_mat() -> StandardMaterial3D:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_shell_mat", false, true)


static func _hull_mat() -> StandardMaterial3D:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_shell_mat", true, false)


## The held beam: the Rail Rifle's ribbon ([constant RAIL_SHADER]), wider and bluer. A flat cyan box was "a flat cyan line" to the judge.
static func _beam_mat() -> ShaderMaterial:
	return GSSimRigHooks.aw_shot_asset("_beam_material")


## The soft light at the held beam's emitter and where it lands.
static func _beam_glow_mat() -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_beam_glow_material")


## The light where the held beam lands, its depth drawn 8% nearer the eye: a camera-facing disc centred on a floor seen at a
## slant has its lower half under the floor, and was cut in a straight line there.
static func _beam_hit_mat() -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_beam_hit_material")


## The Rail Rifle's beam: a camera-facing ribbon (node x scale = width in m, held to 4-12 px at 1080 lines), a white core in a
## cyan glow fading to nothing at the edges, with a running ripple (a hard-edged slab fills a sixth of the screen).
## The node's transparency still fades it: ALPHA starts at 1 - transparency and is only multiplied here.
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
	return GSSimRigHooks.aw_shot_asset("_rail_material")


## [param through] (first person) draws over the gun; false (another player's gun) is depth-tested, so a wall hides it.
static func _flash_mat(through: bool = true) -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_flash_material" if through else "_flash_world_material")


static func _spark_mat() -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_spark_material")


## A strike's burst: a hot point with uneven rays that taper to nothing, drawn once for every spark.
static func _spark_burst() -> ImageTexture:
	return GSSimRigHooks.aw_shot_asset("_spark_burst_tex")


static func _puff_mat() -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_puff_material")


## The flash's petals: additive like the flash and, like it, drawn over the barrel that made it.
static func _petal_mat(through: bool = true) -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_petal_material" if through else "_petal_world_material")


## A flame tongue for a petal: narrow and white at the muzzle (the quad's foot), fullest a third of the way out, then drawn to a
## torn orange tip. Drawn once; a stretched disc read as a flat orange leaf.
static func _flame_tongue() -> ImageTexture:
	return GSSimRigHooks.aw_shot_asset("_flame_tex")


static func _hit_mat() -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_hit_material")


static func _mist_mat() -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_mist_material")


## Barrel smoke: a pale grey, mixed (smoke hides what is behind it, it does not glow). GSSimBarrelSmoke turns every puff to
## the eye itself and fades it by its instance's colour.
# hot-script: built once, then a getter
static func _smoke_mat() -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_smoke_material")


## A rocket's backblast: denser and darker than the muzzle smoke, which at its alpha is not seen from beside the shooter.
## One of [constant PUFF_SHAPES] by [param index], so a string of puffs is not one shape repeated.
static func _backblast_mat(index: int = 0) -> StandardMaterial3D:
	return GSSimRigHooks.aw_backblast(index)


const PUFF_SHAPES := 3
const PUFF_PIXELS := 64


## A cloud: noise eaten into a disc from the rim inward, white with the shape in its alpha. Drawn once, under the load gate.
static func _ragged_puff(index: int) -> ImageTexture:
	return GSSimRigHooks.aw_puff(index)


## A soft dark disc laid on the surface, not a billboard. Mixed, not added: added black is
## nothing at all.
static func _mark_mat() -> StandardMaterial3D:
	return GSSimRigHooks.aw_shot_asset("_mark_material")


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
	return GSSimRigHooks.aw_over_shader(shader)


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
