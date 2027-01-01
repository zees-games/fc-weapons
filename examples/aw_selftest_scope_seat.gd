extends RefCounted

## Scope body section for every scoped gun: through the lens with the scope body on, the gun stays drawn and the style's
## `ocular` sits in the model's own scope tube. An ocular off the tube grows the gun about the wrong point, so the turret
## fills the lens and the eyepiece hangs under it. Reports through the suite's `_check`.

const Housing := preload("res://addons/fc_weapons/view/aw_scope_housing.gd")

## How far forward of the ocular (toward the muzzle, in ocular radii) the tube's wall is looked for.
const SLAB := 3.0
## The ring round the ocular's centre (in ocular radii) where the tube's wall must show on every side.
const RING_IN := 0.25
const RING_OUT := 3.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("scope body, every scoped gun: drawn through the lens, ocular in its own scope tube")
	var rows: Dictionary = AwWeaponArt.weapon_rows("")
	var seen := 0
	for roleid: StringName in rows:
		var row: Dictionary = rows[roleid]
		var view_row: Dictionary = row.get("view", {})
		var style: Dictionary = view_row.get("scope", {})
		if (style.get("ocular", []) as Array).size() < 4:
			continue
		seen += 1
		_one(roleid, row)
	suite._check("scoped guns with an ocular found (%d)" % seen, seen >= 2)
	var housed := 0
	var inside_out := PackedStringArray()
	for roleid: StringName in rows:
		var built := Housing.build(((rows[roleid] as Dictionary).get("view", {}) as Dictionary).get("scope", {}))
		if built == null:
			continue
		housed += 1
		var wrong := _faces_inside_out(built.get_node("Body") as MeshInstance3D)
		if wrong != 0:
			inside_out.append("%s %d" % [roleid, wrong])
		built.free()
	suite._check("scope housings: every face's front is the side its normal points to (%d housings, inside out: %s)" % [housed, inside_out],
		housed > 0 and inside_out.is_empty())
	suite._end()


## Triangles of [param body] whose front (clockwise in Godot) is not the side their normals point to. A housing draws both
## sides, so an inside-out face still shows, but the renderer turns its normal away from the eye: the ring facing the
## player took the light of the muzzle flash in front of it and went orange on every shot.
func _faces_inside_out(body: MeshInstance3D) -> int:
	var wrong := 0
	for s in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, index.size(), 3):
			var a := verts[index[i]]
			var front := (verts[index[i + 2]] - a).cross(verts[index[i + 1]] - a)
			if front.dot(normals[index[i]] + normals[index[i + 1]] + normals[index[i + 2]]) <= 0.0:
				wrong += 1
	return wrong


func _one(roleid: StringName, row: Dictionary) -> void:
	var port := SubViewport.new()
	port.size = Vector2i(1280, 720)
	suite.add_child(port)
	var camera := Camera3D.new()
	camera.fov = 75.0
	port.add_child(camera)
	var view := AwViewModel.new()
	view.show_arms = false
	view.scope_body = true
	view.scope_mode = AwViewModel.SCOPE_LENS
	camera.add_child(view)
	var art := AwWeaponVisual.make(roleid)
	AwArtDress.apply(art, row)
	view.equip(art)
	var ocular: Array = view._scope_ocular()
	var sides := _tube_sides(view, ocular)
	print("scope seat %s: ocular %s, tube wall on sides up/down/left/right %s" % [roleid, str(ocular), str(sides)])
	suite._check("%s: the ocular sits in the model's own scope tube (wall on all four sides %s)" % [roleid, str(sides)], not sides.has(0))
	view.aim(true)
	for _i in 80:
		view._frame.frame(view, 0.02)
	if view.is_scoped():
		suite._check("%s: the scope body is on through the lens" % roleid, view.scope_body_active())
		suite._check("%s: the gun is drawn at full aim through the lens" % roleid, view._animated.visible)
		var points := view.scope_ocular_points()
		var eye: Vector3 = camera.global_transform.affine_inverse() * (points.get("centre", Vector3.ZERO) as Vector3)
		suite._check("%s: the ocular is centred on the eye (%.4f, %.4f)" % [roleid, eye.x, eye.y], not points.is_empty() and Vector2(eye.x, eye.y).length() < 0.01)
	port.queue_free()


## How many of the model's own vertices (built housings and glass left out, hidden baked parts kept) lie round the
## ocular's centre on each side (up, down, left, right), in a slab from the ocular to [constant SLAB] radii forward.
func _tube_sides(view: AwViewModel, ocular: Array) -> PackedInt32Array:
	var sides := PackedInt32Array([0, 0, 0, 0])
	if ocular.size() < 2 or view._holder == null:
		return sides
	var centre: Vector3 = ocular[0]
	var radius := float(ocular[1])
	var to_holder := view._holder.global_transform.affine_inverse()
	var stack: Array[Node] = [view._holder]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.has_meta(Housing.TAG) or node.name == &"ScopeGlass":
			continue
		for child in node.get_children():
			stack.append(child)
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var into := to_holder * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p := into * v
				var along := centre.z - p.z
				if along < 0.0 or along > radius * SLAB:
					continue
				var d := Vector2(p.x - centre.x, p.y - centre.y)
				var len := d.length()
				if len < radius * RING_IN or len > radius * RING_OUT:
					continue
				if absf(d.y) >= absf(d.x):
					sides[0 if d.y > 0.0 else 1] += 1
				else:
					sides[3 if d.x > 0.0 else 2] += 1
	return sides
