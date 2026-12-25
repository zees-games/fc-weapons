extends RefCounted

## Stray-part section: nothing the view model draws floats apart from the gun (a mesh under it but nowhere near the
## weapon shows as a dark piece in mid-air). On each equipped weapon every shown mesh (arms aside) is boxed in camera
## space, and any further than [constant GAP] from the weapon's box is named. Reports through `_begin`, `_check`, `_end`.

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
	for role: StringName in [&"carbine", &"smg", &"shotgun"]:
		_rear_sight(arts[role])


## A rear sight that is part of the model is drawn solid at the hip and aimed alike: one that appears with the aim is a different gun.
func _rear_sight(art: AwWeaponVisual) -> void:
	suite._begin("the %s's own rear sight is drawn at the hip and aimed" % art.id)
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	view.equip(art)
	for _i in SETTLE:
		view.advance(STEP)
	var parts: Array[Node] = view.find_children("rear_base*", "Node3D", true, false)
	parts.append_array(view.find_children("rear_ring*", "Node3D", true, false))
	var shown := func() -> int:
		return parts.filter(func(n: Node) -> bool: return (n as Node3D).is_visible_in_tree() and _solid(n)).size()
	suite._check("hip: every rear part is drawn (%d of %d)" % [shown.call(), parts.size()],
			not parts.is_empty() and shown.call() == parts.size())
	view.aim(true)
	for _i in SETTLE * 3:
		view.advance(STEP)
	suite._check("aimed: every rear part is drawn (%d of %d)" % [shown.call(), parts.size()], shown.call() == parts.size())
	view.queue_free()
	suite._end()


## Whether [param part] itself is drawn solid with a mesh left. The sight plug under it is left out: that is the hole
## the aimed eye looks through, and it fades by design.
func _solid(part: Node) -> bool:
	var mesh := part as MeshInstance3D
	return mesh != null and mesh.mesh != null and mesh.mesh.get_surface_count() > 0 and mesh.transparency < 0.01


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
