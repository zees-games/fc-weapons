extends RefCounted

## The suite's stray-part section: nothing the view model draws floats apart from the gun. The FC judge read a small dark
## gun-shaped piece in mid-air right of the LMG's muzzle, in the same place in every first-person frame (2026-12-16): a mesh
## under the view model but nowhere near the weapon. Each weapon is equipped on a view; every shown mesh under it (the arms
## aside) is boxed in camera space, and any whose box is further than [constant GAP] from the weapon's own box is named.
## Reports through the suite's `_begin`, `_check` and `_end`.

const Forearm := preload("aw_selftest_forearm.gd")

const STEP := 0.02
const SETTLE := 30
## How far a part's box may sit from the weapon's (metres, camera space) before it reads as detached.
const GAP := 0.06

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("nothing the view model draws floats apart from the gun")
	var arts := {}
	for made: AwWeaponVisual in AwPackSource.stand_in_art(AwSpawnProvider.weapon_defs(), AwSpawnProvider):
		arts[StringName(String(made.id).trim_prefix(AwSpawnProvider.id_prefix))] = made
	var stray: Array[String] = []
	var measured := 0
	for role: StringName in AwWeaponArt.WEAPONS:
		if not arts.has(role):
			continue
		var got: Array[String] = await measure(arts[role])
		measured += 1
		for s: String in got:
			stray.append("%s: %s" % [role, s])
	suite._check("every shown view-model mesh sits within %.2f m of its weapon (%d weapons; apart: %s)" % [
		GAP, measured, ", ".join(stray)], measured >= AwWeaponArt.WEAPONS.size() - 1 and stray.is_empty())
	suite._end()


## Each shown mesh under the view of [param art] whose camera-space box is more than [constant GAP] from the weapon's.
func measure(art: AwWeaponVisual) -> Array[String]:
	var camera := Camera3D.new()
	camera.fov = Forearm.FOV
	suite.add_child(camera)
	var view := AwViewModel.new()
	camera.add_child(view)
	view.equip(art)
	for _i in 3:
		await suite.get_tree().physics_frame
		view.advance(STEP)
	for _i in SETTLE:
		view.advance(STEP)
	await suite.get_tree().physics_frame
	view.advance(STEP)
	var to_cam := camera.global_transform.affine_inverse()
	var boxes: Array = []  # [node, aabb]
	var stack: Array[Node] = [view]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == view._arms:
			continue
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null and mi.is_visible_in_tree():
			boxes.append([mi, (to_cam * mi.global_transform) * mi.get_aabb()])
		for c: Node in n.get_children():
			stack.append(c)
	var out: Array[String] = []
	if boxes.is_empty():
		camera.queue_free()
		return out
	# The weapon: the biggest mesh, grown by every mesh that touches it (within GAP), until nothing more joins.
	var gun: AABB = boxes[0][1]
	for b: Array in boxes:
		if (b[1] as AABB).get_volume() > gun.get_volume():
			gun = b[1]
	var left: Array = boxes.duplicate()
	var grew := true
	while grew:
		grew = false
		for i in range(left.size() - 1, -1, -1):
			if gun.grow(GAP).intersects(left[i][1]):
				gun = gun.merge(left[i][1])
				left.remove_at(i)
				grew = true
	for b: Array in left:
		out.append("%s at %s" % [view.get_path_to(b[0]), (b[1] as AABB).get_center()])
	camera.queue_free()
	return out
