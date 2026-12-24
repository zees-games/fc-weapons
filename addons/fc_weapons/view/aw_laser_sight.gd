extends Node3D

## A fitted laser: a ray along the emitter's -Z each frame, a glowing beam to the hit and a dot there (preloaded by path).
## [AwAttachmentDress] hangs it on a laser part (row's `beam` point). First person: a short fading beam and the dot; others see
## the whole beam. Both top-level in world space; layers follow the view or world model.

## How far the beam reaches when it hits nothing, in metres.
var reach := 100.0
## The physics layers the ray stops on (all by default).
var mask := 0xFFFFFFFF
## In first person the beam is drawn only this far from the gun (m), fading, as a long line from the eye reads as a stick;
## 0.6 m leaves a red speck that reads as no laser, 3 m reaches toward the crosshair.
var first_person_beam := 3.0
## The beam's half thickness and the dot's size per metre away (with a floor), in metres: about the same pixels at any range;
## a 25 mm floor draws a disc over a red-dot window up close and 2.5 mm a metre vanishes on a far wall.
var beam_radius := 0.0012
var dot_per_metre := 0.0055
var dot_min := 0.004
## The render layers the dot is on in first person: the world's, as the view model's own layer is drawn over everything by its own camera.
var world_layers := 1
## In first person the beam and dot go to the point under the crosshair while the barrel is this close to the camera's aim
## (cosine of 25 degrees): a canted hip hold's own barrel ray crossed the aim a few metres out and ran up-left. Past it
## (a reload, a lowered gun) the ray follows the barrel.
var converge_cos := 0.906

var _first_person := false
var _camera: Camera3D = null
var _beam: MeshInstance3D = null
var _dot: MeshInstance3D = null
var _query: PhysicsRayQueryParameters3D = null
var _space: PhysicsDirectSpaceState3D = null
## Where the last update put the dot, and whether the ray hit something (read by the self-test and capture tools).
var hit := false
var hit_point := Vector3.ZERO

static var _beam_mesh: ArrayMesh = null
static var _beam_material: StandardMaterial3D = null
static var _dot_mesh: QuadMesh = null
static var _dot_material: StandardMaterial3D = null

## The laser's red, above 1 so the glow catches it; the dot a little less, as its bloom grew it to a disc a hand wide.
const RED := Color(4.0, 0.12, 0.06)
const DOT_RED := Color(3.0, 0.1, 0.05)


## A laser for a part whose emitter face is at [param at] in the part's space.
static func make(at: Vector3) -> Node3D:
	var laser: Node3D = (load("res://addons/fc_weapons/view/aw_laser_sight.gd") as GDScript).new()
	laser.name = "LaserSight"
	laser.position = at
	return laser


func _enter_tree() -> void:
	_space = null
	var up := get_parent()
	_first_person = false
	_camera = null
	while up != null:
		if up is AwViewModel:
			_first_person = true
			_camera = up.get_parent() as Camera3D
			break
		up = up.get_parent()


## Builds the beam and dot once, deferred to the end of the frame that added the laser, so the view model's material and layer
## pass over the part's meshes has run (it would put the first-person dot on the view model's layer) and no frame builds anything.
func _ready() -> void:
	build.call_deferred()


func _process(_delta: float) -> void:
	if _beam == null:
		return
	if not is_visible_in_tree():
		# Placed again before it next shows: a body shown after this frame's update drew the beam where it last was.
		_beam.visible = false
		_dot.visible = false
		return
	if _space == null:
		_space = get_world_3d().direct_space_state  # perf-lint: allow singleton_lookup once per entering the tree
	var from := global_position
	var forward := -global_basis.z.normalized()
	# One ray: from the eye along the aim when the gun points that way, else from the emitter along the barrel.
	var origin := from
	var aim := forward
	if _camera != null:
		var look := -_camera.global_basis.z.normalized()
		if forward.dot(look) > converge_cos:
			origin = _camera.global_position
			aim = look
	_query.from = origin
	_query.to = origin + aim * reach
	var found := _space.intersect_ray(_query)
	var target := _query.to
	var normal := Vector3.ZERO
	var landed := not found.is_empty()
	if landed:
		target = found.position  # perf-lint: allow dynamic_call Dictionary reads of the ray's result, once a frame
		normal = found.normal  # perf-lint: allow dynamic_call Dictionary reads of the ray's result, once a frame
	place(from, from.direction_to(target), from.distance_to(target), normal, landed)
	# A wall nearer the eye than the emitter: the dot is right, a beam back toward the eye is not.
	if (target - from).dot(aim) <= 0.0:
		_beam.visible = false


## Draws the beam from [param from] along [param forward] for [param distance] metres and, on a hit, the dot there facing [param normal].
## Does nothing before [method build].
func place(from: Vector3, forward: Vector3, distance: float, normal: Vector3, landed: bool) -> void:
	if _beam == null:
		return
	hit = landed
	hit_point = from + forward * distance
	var shown := minf(distance, first_person_beam) if _first_person else distance
	var side := forward.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = forward.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := side.cross(forward).normalized()
	_beam.global_transform = Transform3D(Basis(side * beam_radius, up * beam_radius, -forward * shown), from)
	_beam.visible = true
	_dot.visible = landed
	if landed:
		var size := maxf(dot_min, distance * dot_per_metre)
		# Flat on the surface and off it by a little: a spot facing the eye sank half into a wall seen at a slant.
		_dot.global_transform = Transform3D(_facing(normal) * Basis.from_scale(Vector3.ONE * size), hit_point + normal * 0.01)


## A basis whose +Z (the quad's face) is [param normal].
static func _facing(normal: Vector3) -> Basis:
	var z := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.BACK
	var x := Vector3.UP.cross(z)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT.cross(z)
	x = x.normalized()
	return Basis(x, z.cross(x), z)


## Makes the beam, the dot and the ray query; once (later calls do nothing).
func build() -> void:
	if _beam != null:
		return
	_shared()
	var layers := _part_layers()
	_beam = MeshInstance3D.new()
	_beam.name = "Beam"
	_beam.mesh = _beam_mesh
	_beam.material_override = _beam_material
	_dot = MeshInstance3D.new()
	_dot.name = "Dot"
	_dot.mesh = _dot_mesh
	_dot.material_override = _dot_material
	_hang(_beam, layers)
	_hang(_dot, world_layers if _first_person else layers)
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = mask
	_query.collide_with_areas = false
	_query.hit_from_inside = false


func _hang(node: MeshInstance3D, layers: int) -> void:
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = layers
	node.sorting_offset = 100.0
	# Hidden until [method place]: top-level and unplaced it is a 2 m red quad at the world's origin.
	node.visible = false
	add_child(node)


## The render layers of the laser part's own meshes (1 when it has none): who sees the part sees the beam.
func _part_layers() -> int:
	var part := get_parent()
	if part != null:
		for child in part.find_children("*", "MeshInstance3D", true, false):
			if child != _beam and child != _dot:
				return (child as MeshInstance3D).layers
	return 1


static func _shared() -> void:
	if _beam_mesh != null:
		return
	# Two crossed ribbons along -Z from 0 to 1, bright at the gun and fading to a third at the far end.
	var verts := PackedVector3Array()
	var colours := PackedColorArray()
	var near := Color(1, 1, 1, 0.9)
	var far := Color(1, 1, 1, 0.3)
	for across: Vector3 in [Vector3.RIGHT, Vector3.UP]:
		verts.append_array([-across, across, across + Vector3.FORWARD, -across, across + Vector3.FORWARD, -across + Vector3.FORWARD])
		colours.append_array([near, near, far, near, far, far])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colours
	_beam_mesh = ArrayMesh.new()
	_beam_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_beam_material = _glow()
	_beam_material.vertex_color_use_as_albedo = true
	_dot_mesh = QuadMesh.new()
	_dot_mesh.size = Vector2.ONE
	_dot_material = _glow()
	_dot_material.albedo_color = DOT_RED
	_dot_material.albedo_texture = _dot_texture()


static func _glow() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = RED
	m.disable_receive_shadows = true
	return m


## A soft round spot with a white-hot core.
static func _dot_texture() -> Texture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.6, 0.5, 0.95), Color(1, 0.2, 0.1, 0.35), Color(1, 0, 0, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex
