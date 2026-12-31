class_name AwRiggedArm
extends GSSimAwRig

## One first-person arm from assets/arms/arms-rigged.glb, posed in code: two-bone IK, hand on its grip, fingers curled. The
## file is a right arm (a mirrored basis draws the left). Grip type is one number, the radius the fingers wrap, nothing per
## weapon. Flex axis is derived from the rest pose ([code]d x n[/code]), since bone roll depends on the exporter.

## Where the file's two surfaces are named, so a game's colours land on the right one.
const SURFACE_GLOVE := "Glove"
const SURFACE_SLEEVE := "Sleeve"
const Cloth := preload("aw_sleeve_cloth.gd")

## The forearm's scale, uniform so the hand keeps its size under a counter-scale (non-uniform does not survive the wrist's
## rotation); the IK uses the scaled bone. Kept at the file's length: longer makes a forearm over 2.5 hands long, and the
## sleeve's width is set in [code]aw_arm_slim.gd[/code].
const FOREARM_SCALE := 1.0
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]

## The sleeve slimmed to a forearm's proportions (the file's is a cone twice the fist's width). By path, not by class_name.
const ArmSlim := preload("aw_arm_slim.gd")

var skeleton: Skeleton3D = null

var _upper := -1
var _fore := -1
var _hand := -1
var _chains := {}          # finger name -> Array[int] of its three joints
var _thumb: Array[int] = []
var _l_upper := 0.1
var _l_fore := 0.1
var _rest_global: Array[Basis] = []
var _rest_origin: Array[Vector3] = []
var _dir_rest: Array[Vector3] = []  # each bone's rest direction, toward its child
var _hand_frame := Basis.IDENTITY   # columns: finger direction, palm normal, little-finger side
var _palm_offset := Vector3.ZERO    # palm centre from the wrist, rest, global
var _seg_len := {}                  # bone index -> its segment length
var _glove_mat: StandardMaterial3D = null
var _sleeve_mat: StandardMaterial3D = null
var _ready_ok := false
## Cloth and leather detail (a triplanar bump, tone variation, a rim); false is the flat colour. Set before [method setup].
var detail := true

static var _noise_cache := {}


## Takes an instantiated model and finds its parts. False if it is not the arm this expects.
func setup(model: Node3D, glove: Color, sleeve: Color, layer: int) -> bool:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return false
	skeleton = found[0] as Skeleton3D
	add_child(model)
	# The model's own root transform is the importer's; the skeleton is posed in the arm's frame.
	model.transform = Transform3D.IDENTITY

	_upper = skeleton.find_bone("upper_arm")
	_fore = skeleton.find_bone("forearm")
	_hand = skeleton.find_bone("hand")
	for finger in FINGERS:
		var chain: Array[int] = []
		for j in 3:
			chain.append(skeleton.find_bone("f_%s_%d" % [finger, j + 1]))
		_chains[finger] = chain
	_thumb.clear()
	for j in 3:
		_thumb.append(skeleton.find_bone("thumb_%d" % (j + 1)))
	var needed: Array[int] = [_upper, _fore, _hand]
	needed.append_array(_thumb)
	for finger in FINGERS:
		needed.append_array(_chains[finger])
	for i in needed:
		if i < 0:
			return false

	ArmSlim.apply(model, skeleton, FOREARM_SCALE)
	_measure_rest()
	bind_arm(skeleton, needed, _dir_rest, _seg_len, _hand_frame, _palm_offset)
	_glove_mat = _material(glove, 0.8, layer, 28.0)
	_sleeve_mat = _material(sleeve, 0.95, layer, 14.0, Cloth.texture())
	_paint(model, layer)
	_ready_ok = true
	return true


## Recolours the two surfaces, for a game that changes its hands after building.
func set_colors(glove: Color, sleeve: Color) -> void:
	if _glove_mat != null:
		_glove_mat.albedo_color = glove
	if _sleeve_mat != null:
		_sleeve_mat.albedo_color = sleeve


func is_ready() -> bool:
	return _ready_ok


## The arm's full length from shoulder to wrist, in the file's own units (metres).
func reach_length() -> float:
	return _l_upper + _l_fore


func _measure_rest() -> void:
	var n := skeleton.get_bone_count()
	_rest_global.resize(n)
	_rest_origin.resize(n)
	_dir_rest.resize(n)
	for i in n:
		var g := skeleton.get_bone_global_rest(i)
		_rest_global[i] = g.basis.orthonormalized()
		_rest_origin[i] = g.origin
	for i in n:
		var next := _child_of(i)
		_dir_rest[i] = (
			(_rest_origin[next] - _rest_origin[i]).normalized() if next >= 0
			else _dir_rest[skeleton.get_bone_parent(i)] if skeleton.get_bone_parent(i) >= 0
			else Vector3.UP
		)
		_seg_len[i] = (
			(_rest_origin[next] - _rest_origin[i]).length() if next >= 0
			else float(_seg_len.get(skeleton.get_bone_parent(i), 0.03)) * 0.8
		)
	_l_upper = _rest_origin[_fore].distance_to(_rest_origin[_upper])
	_l_fore = _rest_origin[_hand].distance_to(_rest_origin[_fore]) * FOREARM_SCALE

	var middle_tip := _rest_origin[(_chains["middle"] as Array)[2]]
	var d := (middle_tip - _rest_origin[_hand]).normalized()
	var palm_index := skeleton.find_bone("palm_index")
	var palm_pinky := skeleton.find_bone("palm_pinky")
	var palm_middle := skeleton.find_bone("palm_middle")
	var side := _rest_origin[palm_pinky] - _rest_origin[palm_index]
	side = (side - d * side.dot(d)).normalized()
	var normal := d.cross(side).normalized()
	_hand_frame = Basis(d, normal, side)
	var palm_centre := (_rest_origin[_hand] + _rest_origin[palm_middle]) * 0.5
	_palm_offset = palm_centre - _rest_origin[_hand]


## The first child bone, or -1: a chain's direction is toward it.
func _child_of(bone: int) -> int:
	var children := skeleton.get_bone_children(bone)
	if children.is_empty():
		return -1
	# The hand has the palm bones and the thumb as children; its own direction is toward the
	# middle finger's palm bone.
	if bone == _hand:
		return skeleton.find_bone("palm_middle")
	return children[0]


func _material(colour: Color, roughness: float, _layer: int, weave: float = 0.0, cloth: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = roughness
	if detail:
		# The mesh has no UVs, so the cloth is triplanar in the arm's own space: a fine bump and
		# a faint tone variation, plus a soft rim that gives the flat colour a form.
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * weave
		m.normal_enabled = true
		m.normal_texture = _noise(true, 0.9)
		m.normal_scale = 0.35
		# The sleeve gets woven cloth (aw_sleeve_cloth.gd), the glove the soft tone.
		m.albedo_texture = cloth if cloth != null else _noise(false, 0.0)
		m.rim_enabled = true
		m.rim = 0.25
		m.rim_tint = 0.4
	# The view model gets no world shadow, for AwViewModel's reason.
	m.disable_receive_shadows = true
	return m


## Paints each surface by its material's name, draws on the view layer and on top of the gun.
func _paint(root: Node, layer: int) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.sorting_offset = 100.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Skinned, and posed far from the rest pose its bounds were made in: culled whole when
		# the rest pose is off screen, which is where the arm starts.
		mi.custom_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))
		if layer > 0:
			mi.layers = 1 << (layer - 1)
		for s in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(s)
			var is_sleeve := source != null and source.resource_name == SURFACE_SLEEVE
			mi.set_surface_override_material(s, _sleeve_mat if is_sleeve else _glove_mat)


## A tileable noise, as a normal map or as a tone near white (so the colour stays the material's).
static func _noise(as_normal: bool, bump: float) -> Texture2D:
	var key := "n" if as_normal else "t"
	if _noise_cache.has(key):
		return _noise_cache[key]
	var n := FastNoiseLite.new()
	# Smooth noise both ways: a cellular normal map drew a field of round dimples (navy dotted arms at the shipped fov).
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.03 if as_normal else 0.02
	var t := NoiseTexture2D.new()
	t.width = 128
	t.height = 128
	t.seamless = true
	t.noise = n
	if as_normal:
		t.as_normal_map = true
		t.bump_strength = bump * 1.5
	else:
		var g := Gradient.new()
		g.set_color(0, Color(0.82, 0.82, 0.82))
		g.set_color(1, Color(1, 1, 1))
		t.color_ramp = g
	_noise_cache[key] = t
	return t
