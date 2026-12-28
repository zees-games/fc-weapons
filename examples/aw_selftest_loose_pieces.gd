extends RefCounted

## Loose-piece section: every weapon's view model, held at the hip and aimed, is one piece. The shown meshes (arms and reticles aside) are split into pieces joined
## through shared corners (aw_selftest_attach_seat.gd); every piece must reach the biggest one through pieces within SEAT_GAP of each other, or it hangs in the air.
## Meshes are taken as drawn, so a stub the sight cut leaves behind counts too. Reports through `_begin`, `_check`, `_end`.

const Seat := preload("aw_selftest_attach_seat.gd")

const STEP := 0.02
const SETTLE := 45

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("every view model is one piece, at the hip and aimed")
	var arts := {}
	for made: AwWeaponVisual in AwPackSource.stand_in_art(AwSpawnProvider.weapon_defs(), AwSpawnProvider):
		arts[StringName(String(made.id).trim_prefix(AwSpawnProvider.id_prefix))] = made
	var adrift: Array[String] = []
	var measured := 0
	for role: StringName in AwWeaponArt.WEAPONS:
		if not arts.has(role):
			continue
		measured += 1
		# The watchdog's clock is for a hang: a box under load takes over its limit for the whole list.
		suite.set("_section_started_msec", Time.get_ticks_msec())
		var view := AwViewModel.new()
		view.show_arms = false
		suite.add_child(view)
		view.equip(arts[role])
		for aimed: bool in [false, true]:
			view.aim(aimed)
			for _i in SETTLE:
				view.advance(STEP)
			await suite.get_tree().process_frame
			var found := loose(view)
			if not found.is_empty():
				var line := "%s %s: %s" % [role, "aim" if aimed else "hip", "; ".join(found)]
				print("    adrift ", line)
				adrift.append(line)
		view.free()
	suite._check("no view model has a piece hanging in the air (%d weapons; %d views bad: %s)" % [measured, adrift.size(), " | ".join(adrift)],
			measured >= AwWeaponArt.WEAPONS.size() - 1 and adrift.is_empty())
	suite._end()


## Each group of shown pieces under [param view] that does not reach the group with the most triangles, as "node centre size".
static func loose(view: Node3D) -> PackedStringArray:
	var bits: Array = []
	for mesh: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree() or mesh.transparency >= 1.0:
			continue
		for surface in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(surface)
			if mat != null and mat.resource_name.to_lower().begins_with("reticle"):
				continue
			for tris in Seat.pieces(mesh, surface):
				var at := Seat.piece_box(mesh, tris, view, surface)
				# A cut surface left empty keeps its index with one zero-size triangle, which draws nothing.
				if at.size != Vector3.ZERO:
					bits.append([mesh, tris, at, surface])
	var of := Seat.joined(bits, view)
	var sizes := {}
	for k in bits.size():
		sizes[of[k]] = int(sizes.get(of[k], 0)) + (bits[k][1] as Dictionary).size()
	var body := -1
	for group: int in sizes:
		if body < 0 or sizes[group] > sizes[body]:
			body = group
	var groups := {}
	for k in bits.size():
		if of[k] == body:
			continue
		var box: AABB = bits[k][2]
		if groups.has(of[k]):
			groups[of[k]][1] = (groups[of[k]][1] as AABB).merge(box)
		else:
			groups[of[k]] = [(bits[k][0] as MeshInstance3D).name, box]
	var out := PackedStringArray()
	for group: int in groups:
		var box: AABB = groups[group][1]
		out.append("%s %d tris at %s size %s" % [groups[group][0], sizes[group], box.get_center().snappedf(0.001), box.size.snappedf(0.001)])
	return out
