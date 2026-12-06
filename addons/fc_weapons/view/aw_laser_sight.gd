extends Node3D

## A fitted laser's beam and the dot where it lands: a ray along the emitter's -Z each frame, a thin glowing beam to the hit and a glowing dot on the surface.
## [AwAttachmentDress] hangs one on a laser part (its art row's `beam` point), so the view model and the world model both draw it: the owner sees
## a short beam fading out from the gun and the dot on the wall, everyone else the whole beam and the dot (Source-style games draw the dot to all).
## Both are top-level, placed in world space. The beam is on the layers of the part's own meshes (the view model's layer in first person, the
## world model's for the others); the dot is on the world's layers in first person and on the world model's otherwise. Preloaded by path (no `class_name`).

## How far the beam reaches when it hits nothing, in metres.
var reach := 100.0
## The physics layers the ray stops on (all by default).
var mask := 0xFFFFFFFF
## In first person the beam is drawn only this far from the gun (metres) and fades along it, as a long line from the eye reads as a stick;
## 0.6 m left a red speck at the muzzle that read as no laser at all (the 2026-12-06 rifle judge), 3 m reaches toward the crosshair.
var first_person_beam := 3.0
## The beam's half thickness and the dot's size per metre away (with its floor), in metres: about the same few pixels at any range,
## as a 25 mm floor drew a disc over a red-dot's window up close and 2.5 mm a metre vanished on a far wall (the 2026-12-06 captures).
var beam_radius := 0.0012
var dot_per_metre := 0.0055
var dot_min := 0.004
## The render layers the dot is on in first person: the world's, as the view model's own layer is drawn over everything by its own camera.
var world_layers := 1

var _first_person := false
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
	while up != null:
		if up is AwViewModel:
			_first_person = true
			break
		up = up.get_parent()


## Builds the beam and dot once, deferred to the end of the frame that added the laser, so the view model's material and layer
## pass over the part's meshes has run (it would put the first-person dot on the view model's layer) and no frame builds anything.
func _ready() -> void:
	build.call_deferred()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _beam == null:
		return
	if _space == null:
		_space = get_world_3d().direct_space_state  # perf-lint: allow singleton_lookup once per entering the tree
	var from := global_position
	var forward := -global_basis.z.normalized()
	_query.from = from
	_query.to = from + forward * reach
	var found := _space.intersect_ray(_query)
	if found.is_empty():
		place(from, forward, reach, Vector3.ZERO, false)
	else:
		place(from, forward, from.distance_to(found.position), found.normal, true)  # perf-lint: allow dynamic_call Dictionary reads of the ray's result, once a frame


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
