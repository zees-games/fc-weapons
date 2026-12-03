extends RefCounted

## The suite's body keep-out section: [member AwViewModel.body_min_distance] holds every drawn part of the gun (not
## the arms) that far from the eye; a wall had tipped the launcher's tube to 0.07 m. Reports through the suite's
## `_begin`, `_check` and `_end`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("the drawn gun kept off the eye")
	var camera := Camera3D.new()
	suite.add_child(camera)
	var view := AwViewModel.new()
	view.show_arms = false
	camera.add_child(view)
	var art := AwWeaponVisual.make(&"rifle")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"rifle"])
	view.equip(art)
	view.body_min_distance = 0.0
	for _i in 40:
		await suite.get_tree().physics_frame
		view.advance(0.02)
	var free := _nearest(view, camera)
	var keep := free + 0.15
	view.body_min_distance = keep
	view.aimed_body_min_distance = keep
	for _i in 10:
		await suite.get_tree().physics_frame
		view.advance(0.02)
	var held := _nearest(view, camera)
	suite._check("a keep past the gun's nearest part (%.3f m) slides it out to the keep (%.3f m, want %.3f)" % [free, held, keep], absf(held - keep) < 0.005)
	view.body_min_distance = maxf(free - 0.05, 0.01)
	view.aimed_body_min_distance = view.body_min_distance
	for _i in 10:
		await suite.get_tree().physics_frame
		view.advance(0.02)
	suite._check("a keep nearer than the gun leaves it where the pose puts it (%.3f m, posed %.3f)" % [_nearest(view, camera), free], absf(_nearest(view, camera) - free) < 0.005)
	view.queue_free()
	camera.queue_free()
	suite._end()


func _nearest(view: AwViewModel, camera: Camera3D) -> float:
	var eye := camera.global_position
	var best := INF
	for mesh in view._drawn_meshes(view._animated):
		if mesh.skin != null or not mesh.is_visible_in_tree():
			continue
		var box := mesh.get_aabb()
		var to := mesh.global_transform
		best = minf(best, (to * (to.affine_inverse() * eye).clamp(box.position, box.end)).distance_to(eye))
	return best
