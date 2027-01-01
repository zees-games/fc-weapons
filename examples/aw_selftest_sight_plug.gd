extends RefCounted

## The gun is whole at the hip: what the see-through sight hole takes out of a part is drawn there by that part's plug, and is gone
## at the sights. With the hole open at the hip too, the shotgun's muzzle was a ring floating ahead of a topless barrel.
## Reports through the suite's `_check`.

## Guns whose hole runs a long way through the body: the pump's barrel, the LMG's cover and carry handle, a rifle, a pistol's slide.
const ROLES: Array[StringName] = [&"shotgun", &"lmg", &"rifle", &"pistol"]
## Part of the whole surface the two halves may differ by: clipping only splits triangles, so this is rounding.
const AREA_SLACK := 0.001

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	var torn: Array[String] = []
	var left: Array[String] = []
	var cut := 0
	for role in ROLES:
		_equip(view, role)
		cut += _parts(view).size()
		for part in _parts(view):
			var whole := _area(AwViewModel.SightFit.Cut.source_of(part.mesh))
			var plug := part.get_node_or_null(NodePath(AwViewModel.SightFit.Cut.PLUG_NAME)) as MeshInstance3D
			var drawn := _area(part.mesh) + (_area(plug.mesh) if plug != null and plug.visible and plug.transparency <= 0.0 else 0.0)
			if absf(drawn - whole) > whole * AREA_SLACK:
				torn.append("%s %s %.4f of %.4f m2" % [role, part.name, drawn, whole])
		_aim(view)
		if _hip_only_drawn(view):
			left.append(String(role))
	suite._check("the hip draws the whole gun, the sight hole filled (%d cut parts, %s)" % [cut, torn], cut >= ROLES.size() and torn.is_empty())
	suite._check("the aim leaves nothing of the filling or the split stock drawn (%s)" % [left], left.is_empty())
	# A put-away build comes back with its own plugs and stock, not those of the gun drawn in between.
	left.clear()
	for role in ROLES:
		_equip(view, role)
		_aim(view)
		if _hip_only_drawn(view):
			left.append(String(role))
	suite._check("nor on a gun put away and drawn again (%s)" % [left], left.is_empty())
	view.free()


func _equip(view: AwViewModel, role: StringName) -> void:
	var art := AwWeaponVisual.make(role)
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[role])
	view.aim(false)
	for _i in 60:
		view._frame.frame(view, 0.02)
	view.equip(art)


func _aim(view: AwViewModel) -> void:
	view.aim(true)
	for _i in 60:
		view._frame.frame(view, 0.02)


func _parts(view: AwViewModel) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in view._weapon.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh != null and part.mesh.has_meta(AwViewModel.SightFit.Cut.SOURCE_META):
			out.append(part)
	return out


func _hip_only_drawn(view: AwViewModel) -> bool:
	for node: Node in view._weapon.find_children("*", "MeshInstance3D", true, false):
		if node.name in [AwViewModel.SightFit.Cut.PLUG_NAME, &"ads_stock"] and (node as MeshInstance3D).visible:
			return true
	return false


static func _area(mesh: Mesh) -> float:
	var total := 0.0
	var faces := mesh.get_faces()
	for i in range(0, faces.size() - 2, 3):
		total += (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() * 0.5
	return total
