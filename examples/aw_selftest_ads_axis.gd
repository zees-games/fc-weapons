extends RefCounted

## The ADS axis section of the self-test; split out of aw_selftest_sight.gd for file size. Reports through the suite's `_check`.

## The widest a shoulder-fired gun may be at the aim, degrees: wider and its end-on tube is what the eye sees.
const AIMED_WIDTH_MAX := 22.0
## The widest the tube's closed end may be at the aim, degrees: it stood 0.1 m ahead of a near eye as a disc under the sight.
const AIMED_END_MAX := 7.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


## The eye sits on the scope axis: at full aim the ocular's centre is on the camera's forward axis and the bore runs along it, so the rifle
## is not seen diagonally under the ring. Prints the ocular's offset from the axis and the bore's angle off it (degrees).
func run() -> void:
	suite._begin("ADS aim: ocular on the camera axis, bore along it")
	for roleid in [&"sniper", &"marksman", &"charge_rifle"]:
		var port := SubViewport.new()
		port.size = Vector2i(1280, 720)
		suite.add_child(port)
		var camera := Camera3D.new()
		camera.fov = 75.0
		port.add_child(camera)
		var view := AwViewModel.new()
		view.show_arms = false
		view.scope_body = true
		camera.add_child(view)
		var art := AwWeaponVisual.make(roleid)
		AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[roleid])
		view.equip(art)
		view.aim(true)
		for _i in 80:
			view._frame.frame(view, 0.02)
		var points := view.scope_ocular_points()
		var to_camera := camera.global_transform.affine_inverse()
		var centre: Vector3 = to_camera * (points.get("centre", Vector3(0, 0, -1)) as Vector3)
		var off := rad_to_deg(atan2(Vector2(centre.x, centre.y).length(), -centre.z))
		var bore: Vector3 = to_camera.basis * (view._holder.global_transform.basis * Vector3(0, 0, -1)).normalized()
		var tilt := rad_to_deg(acos(clampf(-bore.z, -1.0, 1.0)))
		print("ads axis %s: ocular off %.2f deg (x %.4f y %.4f z %.3f), bore %.2f deg off the view axis" % [roleid, off, centre.x, centre.y, centre.z, tilt])
		suite._check("%s: ocular within 0.5 deg of the view axis (%.2f)" % [roleid, off], not points.is_empty() and off < 0.5)
		suite._check("%s: bore within 2 deg of the view axis (%.2f)" % [roleid, tilt], tilt < 2.0)
		suite._check("%s: the ocular is in front of the eye" % roleid, centre.z < -0.02)
		port.queue_free()
	_tube_ends()
	suite._end()


## A shoulder-fired tube reaches far behind its sight: at the eye its back end is faded out and the rest is closed with a cap, held
## off the eye by the model's 0.1 m floor, and the eye looks through the launcher's own sights, which stand beside the tube.
func _tube_ends() -> void:
	var port := SubViewport.new()
	port.size = Vector2i(1280, 720)
	suite.add_child(port)
	var camera := Camera3D.new()
	port.add_child(camera)
	var view := _aimed(camera, &"launcher")
	for mark: String in ["sight_rear", "sight_front"]:
		var at := view._weapon.find_child(mark, true, false) as Node3D
		var seen := camera.global_transform.affine_inverse() * at.global_position
		var off := rad_to_deg(atan2(Vector2(seen.x, seen.y).length(), -seen.z))
		suite._check("launcher: %s is on the aimed eye's axis (%.2f deg)" % [mark, off], off < 0.15)
		# Marked over the empty centre line, the aim had no sight in it at all.
		var gap := _gap(view._weapon, at)
		suite._check("launcher: %s stands in the model's own sight (%.1f mm from it)" % [mark, gap * 1000.0], gap < 0.012)
	# The tube's cut end stood 0.1 m from the eye and filled the sight picture.
	var wide := _width(view, camera)
	suite._check("launcher: aimed, the gun is under %.0f degrees wide (%.1f)" % [AIMED_WIDTH_MAX, wide], wide > 1.0 and wide < AIMED_WIDTH_MAX)
	var end := _width(view, camera, "ads_cap")
	suite._check("launcher: aimed, the tube's closed end is under %.0f degrees wide (%.1f)" % [AIMED_END_MAX, end], end > 0.2 and end < AIMED_END_MAX)
	suite._check("launcher: aimed, the tube behind the cheek is not drawn", view._ads_stock != null and not view._ads_stock.visible)
	var body := view._weapon.find_child("body", true, false) as MeshInstance3D
	var last := body.mesh.surface_get_material(body.mesh.get_surface_count() - 1)
	suite._check("launcher: the cut tube is closed with a cap", last != null and last.resource_name == "ads_cap")
	view._animated.global_position += camera.global_basis.z * 0.75
	view._keep_body_off_eye()
	var nearest := _nearest(view, camera)
	suite._check("launcher: aimed and crowded to the eye, the tube's back end is held 0.095 m out (%.3f)" % nearest, nearest > 0.095 and nearest < INF)
	var step := _biggest_jump(view)
	suite._check("launcher: it goes to the aim and back without a jump (its move changes %.3f m a frame at most)" % step, step < 0.05)
	view.queue_free()
	view = _aimed(camera, &"quad_launcher")
	wide = _width(view, camera)
	suite._check("quad launcher: aimed, the gun is under %.0f degrees wide (%.1f)" % [AIMED_WIDTH_MAX, wide], wide > 1.0 and wide < AIMED_WIDTH_MAX)
	view.queue_free()
	view = _aimed(camera, &"grenade_launcher")
	wide = _width(view, camera)
	suite._check("grenade launcher: aimed, the gun is under %.0f degrees wide (%.1f)" % [AIMED_WIDTH_MAX, wide], wide > 1.0 and wide < AIMED_WIDTH_MAX)
	suite._check("grenade launcher: aimed, the stock is not drawn below the sight", view._ads_stock != null and not view._ads_stock.visible)
	port.queue_free()


func _aimed(camera: Camera3D, role: StringName) -> AwViewModel:
	var view := AwViewModel.new()
	view.show_arms = false
	# As a game draws it: the row's own `ads` numbers (the see-through hole's size among them) come through the rules.
	view.ads_rules = AwAdsRules.new()
	camera.add_child(view)
	var art := AwWeaponVisual.make(role)
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[role])
	view.equip(art)
	view.aim(true)
	for _i in 80:
		view._frame.frame(view, 0.02)
	return view


## Degrees from the leftmost to the rightmost drawn corner of the gun, seen from the eye.
func _width(view: AwViewModel, camera: Camera3D, material := "") -> float:
	var to_camera := camera.global_transform.affine_inverse()
	var left := 0.0
	var right := 0.0
	for mesh: MeshInstance3D in view._holder.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		for s in mesh.mesh.get_surface_count():
			var own := mesh.mesh.surface_get_material(s)
			if material != "" and (own == null or own.resource_name != material):
				continue
			var arrays := mesh.mesh.surface_get_arrays(s)
			var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			# Only corners a triangle draws: the split shares its vertex list between the drawn and the hidden half.
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			for i: int in (index if index != null else range(corners.size())):
				var at: Vector3 = to_camera * (mesh.global_transform * corners[i])
				var angle := rad_to_deg(atan2(at.x, -at.z))
				left = minf(left, angle)
				right = maxf(right, angle)
	return right - left


## Metres from [param mark] to the nearest corner of the gun's own mesh.
func _gap(weapon: Node3D, mark: Node3D) -> float:
	var body := weapon.find_child("body", true, false) as MeshInstance3D
	var at := body.global_transform.affine_inverse() * mark.global_position
	var best := INF
	for corner in body.mesh.get_faces():
		best = minf(best, corner.distance_to(at))
	return best


## Metres from the eye to the nearest point of a drawn part's box, the distance the model's own keep holds (a point beside the
## eye is off the picture however shallow it is).
func _nearest(view: AwViewModel, camera: Camera3D) -> float:
	var nearest := INF
	for mesh: MeshInstance3D in view._holder.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var box := mesh.get_aabb()
		var at := mesh.global_transform.affine_inverse() * camera.global_position
		nearest = minf(nearest, (mesh.global_transform * at.clamp(box.position, box.end)).distance_to(camera.global_position))
	return nearest


## The most the gun's move changes from one 60 Hz frame to the next, metres, over lowering it from the aim and raising it again:
## the travel itself is long and eased, and a pop is one frame that moves unlike its neighbours.
func _biggest_jump(view: AwViewModel) -> float:
	for _i in 60:
		view._frame.frame(view, 1.0 / 60.0)
	var step := 0.0
	for up: bool in [false, true]:
		view.aim(up)
		var last: Vector3 = view._weapon.global_position
		var before := Vector3.ZERO
		for _i in 60:
			view._frame.frame(view, 1.0 / 60.0)
			var moved: Vector3 = view._weapon.global_position - last
			step = maxf(step, moved.distance_to(before))
			before = moved
			last = view._weapon.global_position
	return step
