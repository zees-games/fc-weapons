extends Node

const Seat := preload("res://examples/aw_selftest_attach_seat.gd")


func _ready() -> void:
	var rows := AwWeaponArt.weapon_rows("")
	for cut in [true, false]:
		var fit := GSWeaponFitting.make(&"aw_shotgun")
		fit.fit(GSWeaponAttachment.MOUNT_OPTIC, &"prism_3x")
		var art := AwWeaponVisual.make(&"aw_shotgun")
		AwArtDress.apply(art, rows[&"aw_shotgun"])
		if not cut:
			art.aim_enabled = false
		var view := AwViewModel.new()
		view.show_arms = false
		add_child(view)
		view.equip(art)
		view.set_fitting(fit)
		for i in 3:
			view.advance(1.0 / 60.0)
		for part: Node3D in view._dressed.parts:
			print("cut=", cut, " part ", Seat.loose(view._weapon, part))
			for mesh: MeshInstance3D in part.get_children():
				for s in mesh.mesh.get_surface_count():
					for tris in Seat.pieces(mesh, s):
						var box: AABB = Seat.piece_box(mesh, tris, part, s)
						if box.end.x > 0.016:
							print("cut= ", mesh.get_active_material(s).resource_name, " tris=", tris.size(), " ", box.position, " ", box.size)
		view.queue_free()
	get_tree().quit()
