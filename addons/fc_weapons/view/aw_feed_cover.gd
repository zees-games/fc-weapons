extends RefCounted
## Swings a belt gun's feed cover open for its reload; the row's `reload.cover` names its material, hinge line and opening.
## Off its seat the cover is a node of its own and the body (and the stock split off it, aw_ads_stock.gd) are copies without
## it; seated, the gun draws exactly the meshes it came with.

const ReloadNative := preload("aw_reload_native.gd")
const AdsStock := preload("aw_ads_stock.gd")
const NODE_NAME := "feed_cover"
const SEATED := &"aw_cover_seated"
## The optic's mount, and where it stands with the cover shut: the optic is bolted to the cover and goes up with it.
const OPTIC := "socket_optic"
const OPTIC_REST := &"aw_optic_rest"
## Part of the slap the lid takes to fall: the hand is still pressing when it has shut.
const SHUT_BY := 0.8

## [mesh without the cover, the cover alone] by source mesh and cover material.
static var _cache: Dictionary[String, Array] = {}


## How far open the cover is (0 shut, 1 open) at [param f] of the reload [param seq]: up with the hand through `cover_open`,
## held through the belt, down through `slap`. 0 for a reload without those phases.
static func share_at(seq: RefCounted, f: float) -> float:
	var reload := seq as ReloadNative
	var known := reload.answer(f) if reload != null else PackedFloat64Array()
	if not known.is_empty():
		return known[ReloadNative.COVER]
	if seq == null or f <= 0.0 or f >= 1.0:
		return 0.0
	var rise: Vector2 = seq.call(&"_span", &"cover_open")
	var fall: Vector2 = seq.call(&"_span", &"slap")
	if rise.x < 0.0 or fall.x < 0.0 or f <= rise.x:
		return 0.0
	if f < fall.x:
		return smoothstep(rise.x, rise.y, f)
	return 1.0 - smoothstep(fall.x, lerpf(fall.x, fall.y, SHUT_BY), f)


## Draws the cover of [param weapon] [param share] open by [param row] (`material`, `hinge` in model metres, `open` degrees; the
## hinge runs across the gun and the rear end lifts). At 0 every mesh it changed is back.
static func swing(weapon: Node3D, row: Dictionary, share: float) -> void:
	if weapon == null or row.is_empty():
		return
	var made := weapon.find_child(NODE_NAME, true, false) as MeshInstance3D
	if share <= 0.0:
		if made != null and made.visible:
			made.visible = false
			_carry_optic(weapon, made)
			_reseat(made.get_parent() as MeshInstance3D)
		return
	if made == null:
		made = _make(weapon, String(row.get("material", "")))
		if made == null:
			return
	if not made.visible:
		made.visible = true
		_unseat(made.get_parent() as MeshInstance3D, String(row.get("material", "")))
	var at: Array = row.get("hinge", [0.0, 0.0, 0.0])
	var pivot := Vector3(float(at[0]), float(at[1]), float(at[2]))
	var turn := Basis(Vector3.RIGHT, -deg_to_rad(float(row.get("open", 0.0))) * minf(share, 1.0))
	made.transform = Transform3D(turn, pivot - turn * pivot)
	_carry_optic(weapon, made)


## Holds the optic mount of [param weapon] where the cover [param made] carries it; back at its own place once the cover is seated.
static func _carry_optic(weapon: Node3D, made: MeshInstance3D) -> void:
	var socket := weapon.find_child(OPTIC, true, false) as Node3D
	if socket == null:
		return
	if not socket.has_meta(OPTIC_REST):
		socket.set_meta(OPTIC_REST, socket.transform)
	var rest: Transform3D = socket.get_meta(OPTIC_REST)
	if not made.visible:
		socket.transform = rest
		return
	var body := Transform3D.IDENTITY
	var up := made.get_parent()
	while up != null and up != weapon:
		if up is Node3D:
			body = (up as Node3D).transform * body
		up = up.get_parent()
	socket.transform = body * made.transform * body.affine_inverse() * rest


## How far the cover stands open now, in degrees; 0 seated or none.
static func opened(weapon: Node3D) -> float:
	var made := weapon.find_child(NODE_NAME, true, false) as MeshInstance3D if weapon != null else null
	return rad_to_deg(made.transform.basis.get_rotation_quaternion().get_angle()) if made != null and made.visible else 0.0


static func _make(weapon: Node3D, material: String) -> MeshInstance3D:
	for node in weapon.find_children("*", "MeshInstance3D", true, false):
		var body := node as MeshInstance3D
		var s := _surface(body.mesh, material)
		if s < 0 or body.name == AdsStock.NODE_NAME:
			continue
		var stock := body.get_node_or_null(AdsStock.NODE_NAME) as MeshInstance3D
		var made := MeshInstance3D.new()
		made.name = NODE_NAME
		made.mesh = _lid([body.mesh, stock.mesh if stock != null else null], material)
		made.layers = body.layers
		made.cast_shadow = body.cast_shadow
		made.visible = false
		made.material_override = body.material_override
		var drawn := body.get_active_material(s)
		var both := drawn.duplicate() as BaseMaterial3D if drawn is BaseMaterial3D else null
		if both != null:
			# The lid is a shell: open, its underside faces the eye.
			both.cull_mode = BaseMaterial3D.CULL_DISABLED
		for i in made.mesh.get_surface_count():
			made.set_surface_override_material(i, both if both != null else drawn)
		body.add_child(made)
		return made
	return null


static func _unseat(body: MeshInstance3D, material: String) -> void:
	for mesh in _parts(body):
		mesh.set_meta(SEATED, mesh.mesh)
		mesh.mesh = _without(mesh.mesh, material)


static func _reseat(body: MeshInstance3D) -> void:
	for mesh in _parts(body):
		if mesh.has_meta(SEATED):
			mesh.mesh = mesh.get_meta(SEATED)
			mesh.remove_meta(SEATED)


static func _parts(body: MeshInstance3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = [body]
	var stock := body.get_node_or_null(AdsStock.NODE_NAME) as MeshInstance3D
	if stock != null:
		out.append(stock)
	return out


static func _surface(mesh: Mesh, material: String) -> int:
	if mesh == null or material == "":
		return -1
	for s in mesh.get_surface_count():
		var own := mesh.surface_get_material(s)
		if own != null and own.resource_name == material:
			return s
	return -1


## The cover's triangles of each of [param meshes] as one mesh.
static func _lid(meshes: Array[Mesh], material: String) -> ArrayMesh:
	var out := ArrayMesh.new()
	for mesh in meshes:
		var s := _surface(mesh, material)
		if s >= 0:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
	return out


## [param mesh] with the cover's surface emptied; the surface keeps its place, so the instance's overrides still line up.
static func _without(mesh: Mesh, material: String) -> Mesh:
	var gone := _surface(mesh, material)
	if gone < 0:
		return mesh
	var key := "%d:%s" % [mesh.get_instance_id(), material]
	if not _cache.has(key):
		var out := ArrayMesh.new()
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			AdsStock._add_surface(out, mesh, s, arrays, PackedInt32Array() if s == gone else _index_of(arrays))
		_cache[key] = [mesh, out]
	return _cache[key][1]


## The triangle indices of [param arrays]; a surface drawn without any (its index entry is null) is its vertices in order.
static func _index_of(arrays: Array) -> PackedInt32Array:
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
		return arrays[Mesh.ARRAY_INDEX]
	return PackedInt32Array(range((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
