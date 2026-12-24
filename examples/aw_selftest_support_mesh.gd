extends RefCounted

## Where a written support point sits on its own model; split out of aw_selftest.gd for file size.

## How far a written support point may sit from its model's nearest vertex (a fist is about 4 cm thick to the bone).
const SUPPORT_ON_MESH := 0.05

var suite: Node


func _init(host: Node) -> void:
	suite = host


## A written support point touches its own model: the quad launcher's sat 10 cm left of its fore-grip post, so the fist
## held air beside the grip. Measured to the nearest vertex of the model, in the model's own space.
func run() -> void:
	var far: Array = []
	for id: StringName in AwWeaponArt.WEAPONS.keys():
		var row := AwWeaponArt.row_of(id)
		var fore: Vector3 = row.get("support_grip", Vector3(INF, INF, INF))
		if not fore.is_finite():
			continue
		var art := AwWeaponVisual.new()
		AwArtDress.apply(art, row)
		var gun := AwModelCache.instantiate(art.model_path)
		if gun == null:
			far.append("%s: no model" % id)
			continue
		var nearest := INF
		for mi: MeshInstance3D in AwViewModel.HandReach.meshes(gun):
			if mi.mesh == null:
				continue
			var to_gun := Transform3D.IDENTITY
			var walk: Node = mi
			while walk != null and walk != gun:
				if walk is Node3D:
					to_gun = (walk as Node3D).transform * to_gun
				walk = walk.get_parent()
			var local := to_gun.affine_inverse() * fore
			for s in mi.mesh.get_surface_count():
				for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					nearest = minf(nearest, (to_gun.basis * (v - local)).length())
		gun.free()
		if nearest > SUPPORT_ON_MESH:
			far.append("%s: %.3f m" % [id, nearest])
	suite._check("every written support point is on its model's mesh (%s)" % [far], far.is_empty())
