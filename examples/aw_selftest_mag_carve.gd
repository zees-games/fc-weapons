extends RefCounted

## The sliced magazine split (what prewarm runs a frame at a time) against the one-call split. Reports through the
## suite's `_check`.

const MagCarve := preload("res://addons/fc_weapons/view/aw_mag_carve.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	_sliced_as_one_call()
	_whole_parts_only()
	_guns_uncut()


## A sphere split at a box over its lower half, once in one call and once a slice a step (a zero budget): the same
## rest and magazine meshes, cap included.
func _sliced_as_one_call() -> void:
	var results: Array[Array] = []
	for sliced: bool in [false, true]:
		var space := Node3D.new()
		var weapon := Node3D.new()
		space.add_child(weapon)
		var mi := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radial_segments = 64
		sphere.rings = 32
		# An ArrayMesh, as a model's meshes are (a PrimitiveMesh has no surface_get_primitive_type).
		var welded := ArrayMesh.new()
		welded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sphere.get_mesh_arrays())
		mi.mesh = welded
		mi.position = Vector3(0.0, 0.1, 0.0)
		weapon.add_child(mi)
		var box := AABB(Vector3(-1, -1, -1), Vector3(2, 0.9, 2))
		var job: RefCounted = MagCarve.split_job(weapon, space, Transform3D.IDENTITY, box, "selftest|%s" % sliced)
		var steps := 0
		if sliced:
			while not job.step(0):
				steps += 1
		else:
			job.run()
		results.append([_flat(job.entry), steps])
		space.free()
	var one: Array = results[0][0]
	suite._check("sliced magazine split matches the one-call split (%d magazine triangles, %d slices)" % [one[0] if not one.is_empty() else 0, results[1][1]],
		not one.is_empty() and int(one[0]) > 0 and int(results[1][1]) > 1 and one == results[1][0])


## With whole parts asked for, a ball in the box goes and one that crosses the box's edge stays entire, sliced or not.
func _whole_parts_only() -> void:
	var flats: Array[Array] = []
	var took: Array[int] = []
	for sliced: bool in [false, true]:
		var space := Node3D.new()
		var weapon := Node3D.new()
		space.add_child(weapon)
		var tool := SurfaceTool.new()
		var ball := SphereMesh.new()
		ball.radial_segments = 24
		ball.rings = 12
		tool.append_from(ball, 0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.2), Vector3(0.0, -0.5, 0.0)))
		tool.append_from(ball, 0, Transform3D.IDENTITY)
		var mi := MeshInstance3D.new()
		mi.mesh = tool.commit()
		weapon.add_child(mi)
		var box := AABB(Vector3(-1, -1, -1), Vector3(2, 0.9, 2))
		var job: RefCounted = MagCarve.split_job(weapon, space, Transform3D.IDENTITY, box, "selftest whole|%s" % sliced, true)
		if sliced:
			while not job.step(0):
				pass
		else:
			job.run()
		flats.append(_flat(job.entry))
		took.append(int(flats[-1][0]) if not flats[-1].is_empty() else 0)
		space.free()
	var small := 24 * 2 * 13
	suite._check("a box that takes whole parts takes the ball inside it and leaves the one it crosses (%d and %d triangles, at most %d)" % [took[0], took[1], small],
		took[0] > 0 and took[0] <= small and flats[0] == flats[1])


## No gun of the family has its magazine cut out of a part of it: the two meshes share no corner. A box over the fore-end took a
## jagged bite out of the marksman's stock and half the LMG's guard went with the reload hand.
func _guns_uncut() -> void:
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	var cut: Array[String] = []
	var carved: Array[String] = []
	var off_tone: Array[String] = []
	var toned := 0
	for role: StringName in AwWeaponArt.weapon_rows(""):
		var row: Dictionary = AwWeaponArt.weapon_rows("")[role]
		if str(row.get("motion", "")) != "gun":
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, row)
		view.equip(art)
		var mag := view._carved as MeshInstance3D
		if mag == null:
			continue
		toned += 1
		if not _wears_the_guns_tone(mag, mag.get_meta(&"source") as MeshInstance3D):
			off_tone.append(String(role))
		if not MagCarve.takes_whole(art.model_path):
			continue
		carved.append(String(role))
		var gun := _corners((mag.get_meta(&"source") as MeshInstance3D).mesh)
		var shared := 0
		for at: Vector3i in _corners(mag.mesh):
			shared += int(gun.has(at))
		if shared > 0:
			cut.append("%s %d" % [role, shared])
	suite._check("the magazine lifts out of %s without cutting them (shared corners: %s)" % [carved, cut], not carved.is_empty() and cut.is_empty())
	suite._check("a carved magazine keeps its gun's own tint (%d measured; tinted again: %s)" % [toned, off_tone], toned > 0 and off_tone.is_empty())
	view.free()


## Every named material on [param mag] has the base colour the gun it was cut from draws that material in.
static func _wears_the_guns_tone(mag: MeshInstance3D, gun: MeshInstance3D) -> bool:
	var colours: Dictionary[String, Color] = {}
	for s in gun.mesh.get_surface_count():
		var worn := gun.get_active_material(s) as BaseMaterial3D
		if worn != null:
			colours[worn.resource_name] = worn.albedo_color
	for s in mag.mesh.get_surface_count():
		var cut := mag.get_active_material(s) as BaseMaterial3D
		if cut != null and colours.has(cut.resource_name) and not cut.albedo_color.is_equal_approx(colours[cut.resource_name]):
			return false
	return true


static func _corners(mesh: Mesh) -> Dictionary[Vector3i, bool]:
	var out: Dictionary[Vector3i, bool] = {}
	for at in mesh.get_faces():
		out[Vector3i((at / 0.00001).round())] = true
	return out


## Every surface array of the entry's meshes in a row, with the magazine's triangle count first.
func _flat(entry: Dictionary) -> Array:
	var out: Array = []
	for path: String in entry:
		var pair: Array = entry[path]
		out.append(pair[2])
		for m in 2:
			var mesh: ArrayMesh = pair[m]
			for s in mesh.get_surface_count():
				out.append(mesh.surface_get_arrays(s))
				out.append(mesh.surface_get_material(s))
	return out
