extends RefCounted

## The view model's kept builds (switching A -> B -> A puts the same model back, as it was built, and leaks nothing);
## split out of aw_selftest.gd for file size. Reports through the suite's `_begin`, `_check` and `_end`.

var suite: Node


const Laser := preload("res://addons/fc_weapons/view/aw_laser_sight.gd")


func _init(host: Node) -> void:
	suite = host


func _art(id: StringName) -> AwWeaponVisual:
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[id])
	return art


func _rig(cache: bool, limit: int = 6) -> AwViewModel:
	var view := AwViewModel.new()
	view.show_arms = false
	view.cache_equips = cache
	view.equip_cache_limit = limit
	suite.add_child(view)
	return view


## What a player sees of the weapon in hand: its description, muzzle, sight points and every drawn mesh's visibility.
func _look(view: AwViewModel) -> Array:
	var shown: Array = []
	for mesh in view.weapon_node().find_children("*", "MeshInstance3D", true, false):
		shown.append([str(view.weapon_node().get_path_to(mesh)), (mesh as MeshInstance3D).visible])
	return [view.describe_lines(), view._muzzle, view.sight_points(), shown, view._grip_at, view._fore_at, view._grip_radius,
		view._attachments.size(), view._magazine != null, view._carved != null, view._rear_rings.size()]


## Nothing builds up over many switches; a limit frees the oldest.
func _limit_checks(view: AwViewModel, a: AwWeaponVisual, b: AwWeaponVisual) -> void:
	var ids: Array[StringName] = [&"rifle", &"sniper", &"pistol"]
	await suite.get_tree().process_frame
	var base := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for i in 30:
		view.equip(_art(ids[i % ids.size()]))
	await suite.get_tree().process_frame
	var settled := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for i in 30:
		view.equip(_art(ids[i % ids.size()]))
	await suite.get_tree().process_frame
	var after := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	suite._check("30 more switches among three weapons add no nodes (%d -> %d -> %d)" % [base, settled, after], after == settled and view.equip_cache_size() == 2)
	var EquipCache := preload("../addons/fc_weapons/view/aw_equip_cache.gd")
	EquipCache.spill_evicted = false
	var limited := _rig(true, 1)
	limited.equip(a)
	var gone := limited.weapon_node()
	limited.equip(b)
	limited.equip(_art(&"pistol"))
	suite._check("past the limit the oldest kept weapon is freed (1 kept)", not is_instance_valid(gone) and limited.equip_cache_size() == 1)
	limited.queue_free()
	# Spilling (the default): the oldest goes to the shared store instead, and another view draws that very build.
	EquipCache.spill_evicted = true
	AwViewModel.prewarmed.clear()
	var spilling := _rig(true, 1)
	spilling.equip(a)
	var spilled := spilling.weapon_node()
	spilling.equip(b)
	spilling.equip(_art(&"pistol"))
	var other := _rig(true, 1)
	other.equip(a)
	suite._check("past the limit the oldest goes to the shared store and another view draws it (%d shared)" % AwViewModel.prewarmed.size(),
		is_instance_valid(spilled) and other.weapon_node() == spilled and spilled.is_inside_tree())
	spilling.queue_free()
	other.queue_free()
	AwViewModel.prewarmed.clear()


func run() -> void:
	suite._begin("a view model keeps the weapons it put away: A, B, A is the same model, as built, with nothing leaked")
	var view := _rig(true)
	var a := _art(&"rifle")
	var b := _art(&"sniper")
	view.equip(a)
	var first := view.weapon_node()
	var fresh_look := _look(view)
	view.equip(b)
	var second := view.weapon_node()
	suite._check("the weapon put away is out of the tree and kept (%d kept)" % view.equip_cache_size(), not first.is_inside_tree() and view.equip_cache_size() == 1 and second.is_inside_tree())
	view.equip(a)
	suite._check("switching back draws the same instance, not a new one", view.weapon_node() == first and first.is_inside_tree() and view.equip_cache_size() == 1)
	suite._check("and it looks as a fresh build does (description, muzzle, sight, hands, meshes)", _look(view) == fresh_look)

	# A moved magazine and a hidden model are put right on the way out.
	var rig_plain := _rig(false)
	rig_plain.equip(_art(&"rifle"))
	var plain_look := _look(rig_plain)
	if view._magazine != null:
		view._magazine.visible = false
		view._magazine.position += Vector3(0.0, -0.3, 0.0)
	view.weapon_node().visible = false
	view.equip(b)
	view.equip(a)
	suite._check("a magazine moved and a model hidden are as a fresh build's after a switch away and back", view.weapon_node() == first and _look(view) == plain_look)

	# A fitting changes what is built, so a build kept without it is not put back under it.
	var fit := GSWeaponFitting.new()
	fit.weapon_id = &"aw_rifle"
	fit.fit(GSWeaponAttachment.MOUNT_OPTIC, &"red_dot")
	view.set_fitting(fit)
	view.equip(b)
	view.equip(a)
	var fitted_ref := _rig(false)
	fitted_ref.set_fitting(fit)
	fitted_ref.equip(_art(&"rifle"))
	suite._check("a weapon drawn under a new fitting is built for it, as a fresh rig builds it", _look(view) == _look(fitted_ref))
	view.set_fitting(null)
	rig_plain.queue_free()
	fitted_ref.queue_free()

	await _limit_checks(view, a, b)

	# Off, it builds each time, as before.
	var off := _rig(false)
	off.equip(a)
	var built := off.weapon_node()
	off.equip(b)
	off.equip(a)
	suite._check("with cache_equips off each equip builds a new model and keeps none", off.weapon_node() != built and off.equip_cache_size() == 0)
	off.queue_free()

	# Leaving frees the kept ones too.
	var kept: Array = []
	var count := 0
	for key: String in view._equip_cache._slots:
		kept.append(view._equip_cache._slots[key].weapon)
		count += 1
	AwViewModel.prewarmed.clear()
	view.free()
	suite._check("freeing the view model hands every weapon it kept to the shared store (%d)" % count,
		count > 0 and AwViewModel.prewarmed.size() == count and kept.all(func(n) -> bool: return is_instance_valid(n) and not n.is_inside_tree()))
	AwViewModel.prewarmed.clear()
	suite._check("and clearing the shared store frees them", kept.all(func(n) -> bool: return not is_instance_valid(n)))
	await _late_checks()
	_fitting_and_prewarm_checks()
	_shared_rules_checks()
	_one_scope_checks()
	_single_scope_checks()
	_laser_checks()
	_part_checks()
	suite._end()


## A weapon equipped while its addon group is still being fetched is drawn once the group is mounted, in hand and on a body.
func _late_checks() -> void:
	var path := "res://assets/models/zz_late_group_probe.glb"
	var real: Variant = AwModelCache.scene(_art(&"rifle").model_path).value
	var art := _art(&"rifle")
	art.model_path = path
	ProjectSettings.set_setting(AwModelCache.LATE_PENDING, true)
	var hand := _rig(false)
	var world := AwWorldModel.new()
	suite.add_child(world)
	hand.equip(art)
	world.equip(art)
	suite._check("with the group on its way a missing model leaves the hand and the body empty", hand.weapon_node() == null and world._weapon == null)
	await suite.get_tree().process_frame
	suite._check("and they stay empty while it is still on its way", hand.weapon_node() == null and world._weapon == null)
	AwModelCache._scenes[path] = real
	ProjectSettings.set_setting(AwModelCache.LATE_PENDING, false)
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check("once it is mounted the hand draws the weapon without a re-equip", hand.weapon_node() != null and hand.weapon_node().is_inside_tree())
	suite._check("and so does the body", world._weapon != null and world._weapon.is_inside_tree())
	AwModelCache._scenes.erase(path)
	hand.queue_free()
	world.queue_free()


## The rig tells the view its fitting on every switch: an empty one on a build that wears none refits nothing, and a prewarmed build is the one a real equip takes.
func _fitting_and_prewarm_checks() -> void:
	AwViewModel.prewarmed.clear()
	var view := _rig(true)
	var art := _art(&"rifle")
	view.equip(art)
	var weapon := view.weapon_node()
	view.set_fitting(GSWeaponFitting.new())
	suite._check("an empty fitting on a build that wears none keeps its weapon (no refit)", weapon != null and view.weapon_node() == weapon)
	var spare := _rig(true)
	spare.prewarm(art)
	suite._check("a prewarm leaves its finished build in the shared store (%d kept)" % AwViewModel.prewarmed.size(), AwViewModel.prewarmed.size() == 1 and spare.weapon_node() == null)
	var real := _rig(true)
	real.equip(art)
	suite._check("the first equip of that weapon takes the prewarmed build", AwViewModel.prewarmed.size() == 0 and real.weapon_node() != null)
	AwViewModel.prewarmed.clear()
	view.queue_free()
	spare.queue_free()
	real.queue_free()


## As a game has it: the prewarm's view and the player's share one [AwAdsRules], and the rig hands it each weapon's def row
## before the equip, with the def's `reload_class` over the art. What the rules hold for, or have looked up of, another weapon is not part of a build; what they set for
## this one is.
func _shared_rules_checks() -> void:
	AwViewModel.prewarmed.clear()
	var rules := AwAdsRules.new()
	var ids: Array[StringName] = [&"rifle", &"sniper", &"pistol", &"smg"]
	var spare := _rig(true)
	spare.ads_rules = rules
	for id in ids:
		spare.prewarm(_art(id))
	var kept: int = AwViewModel.prewarmed.size()
	var view := _rig(true)
	view.ads_rules = rules
	var fresh: PackedStringArray = []
	for id in ids:
		rules.set_def_row(id, AwWeaponArt.wall_row(id))
		view.equip(_art(id).with_overrides({"reload_class": "bolt"}))
		if not view._reused:
			fresh.append(String(id))
		var _read := rules.aim_time_for(id, 0.2)
	suite._check("with shared ads rules every first equip takes its prewarmed build (%d kept; built again: %s)" % [kept, ", ".join(fresh)],
		kept == ids.size() and fresh.is_empty())
	var bolt: Array = AwWeaponArtTable.named_reload_keys("bolt")
	suite._check("a reused build plays the equipped art's own reload, not the prewarmed one's", view._reused
		and not bolt.is_empty() and bolt != AwWeaponArtTable.reload_keys(_art(&"smg").pose)
		and view._pose.tunables.reload_keys == bolt)
	view.equip(_art(&"smg"))
	suite._check("and the plain art's reload when that is equipped next",
		view._pose.tunables.reload_keys == view._default_reload_keys() and view._pose.tunables.reload_keys != bolt)
	var _set := rules.set_value(&"pistol", "hip_zero", 77.0)
	rules.set_def_row(&"shotgun", {"aim_time": 0.31})
	view.equip(_art(&"rifle"))
	suite._check("another weapon's settings do not rebuild this one", view._reused)
	_set = rules.set_value(&"smg", "view_scale", 1.5)
	view.equip(_art(&"smg"))
	suite._check("its own changed setting does", not view._reused)
	_set = rules.set_value(&"", "hip_zero", 33.0)
	view.equip(_art(&"rifle"))
	suite._check("and so does a changed default", not view._reused)
	view.queue_free()
	spare.queue_free()
	AwViewModel.prewarmed.clear()


## A fitted optic on the sniper takes the place of its own scope whole: the baked scope and the code-built housing round
## it go (a housing left drawn is a second scope), and they come back with the fitting off.
func _one_scope_checks() -> void:
	AwAttachmentPack.register_art()
	var view := _rig(true)
	var fit := GSWeaponFitting.new()
	fit.weapon_id = &"aw_sniper"
	fit.fit(GSWeaponAttachment.MOUNT_OPTIC, &"scope_6x")
	view.equip(_art(&"sniper"))
	view.set_fitting(fit)  # after the equip, as the rig does: an equip clears the fitting
	var housing := _housing(view)
	var own := view.weapon_node().find_child("scope", true, false) as Node3D if view.weapon_node() != null else null
	suite._check("a sniper with a fitted scope draws one scope: its own and the housing round it hidden",
		housing != null and own != null and not housing.visible and not own.visible)
	view.set_fitting(null)
	suite._check("with the fitting off its own scope and housing are back", housing != null and own != null and housing.visible and own.visible)
	view.set_fitting(fit)
	view.equip(_art(&"rifle"))
	view.set_fitting(null)
	view.equip(_art(&"sniper"))
	suite._check("a kept sniper build put back without a fitting shows its own scope", _housing(view) != null and _housing(view).visible)
	view.queue_free()


## A fitted laser draws a glowing beam from its emitter and a glowing dot where it lands (none on a miss); in first person
## the beam is short, for the others it runs to the hit.
func _laser_checks() -> void:
	AwAttachmentPack.register_art()
	var view := _rig(false)
	var fit := GSWeaponFitting.new()
	fit.weapon_id = &"aw_rifle"
	fit.fit(GSWeaponAttachment.MOUNT_SIDE, &"laser")
	view.equip(_art(&"rifle"))
	view.set_fitting(fit)
	var gun := view.weapon_node()
	var laser := gun.find_child("LaserSight", true, false) as Node3D if gun != null else null
	suite._check("a fitted laser hangs its beam on the laser part", laser != null and laser.get_parent() != gun)
	if laser == null:
		view.queue_free()
		return
	suite._check("a laser builds nothing until the end of the frame that fitted it (it is never built inside a frame)", laser.find_child("Beam", false, false) == null)
	laser.call(&"build")
	suite._check("an unplaced laser draws nothing (its beam was a 2 m red quad at the world's origin)",
		["Beam", "Dot"].all(func(n: String) -> bool: return not (laser.find_child(n, false, false) as Node3D).visible))
	laser.call(&"place", Vector3.ZERO, Vector3.FORWARD, 5.0, Vector3.BACK, true)
	var beam := laser.find_child("Beam", false, false) as MeshInstance3D
	var dot := laser.find_child("Dot", false, false) as MeshInstance3D
	var glow := dot.material_override as StandardMaterial3D if dot != null else null
	suite._check("the laser's beam and dot are unshaded, additive and over-bright red", beam != null and glow != null
		and glow.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and glow.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
		and glow.albedo_color.r > 1.0 and (beam.material_override as StandardMaterial3D).albedo_color.r > 1.0)
	suite._check("the dot sits on the hit, just off the surface, and the first-person beam stops short of it", dot != null and dot.visible
		and dot.global_position.distance_to(Vector3(0, 0, -4.99)) < 0.001 and beam.global_basis.z.length() <= float(laser.get(&"first_person_beam")) + 0.001)
	suite._check("the dot lies flat on the surface it hit and stays a small spot (a glowing disc facing the eye sank into slanted walls and hid the sight)",
		dot != null and dot.global_basis.z.normalized().dot(Vector3.BACK) > 0.999 and dot.global_basis.z.length() < 0.03
		and (dot.material_override as StandardMaterial3D).billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED)
	laser.call(&"place", Vector3.ZERO, Vector3.FORWARD, 10.0, Vector3.BACK, true)
	var far_size := dot.global_basis.z.length() if dot != null else 0.0
	laser.call(&"place", Vector3.ZERO, Vector3.FORWARD, 1.0, Vector3.BACK, true)
	var near_size := dot.global_basis.z.length() if dot != null else 1.0
	suite._check("the dot keeps a few pixels at any range: 3 cm or more at 10 m, under 1 cm at 1 m (a 2.5 mm a metre dot vanished on a far wall, a 25 mm floor hid the sight up close; got %.4f, %.4f)" % [far_size, near_size],
		far_size >= 0.03 and far_size <= 0.08 and near_size < 0.01)
	suite._check("the first-person dot is on the world's layer, the beam on the view model's", dot != null and dot.layers == 1 and beam.layers == 1 << (view.view_layer - 1))
	laser.call(&"place", Vector3.ZERO, Vector3.FORWARD, 100.0, Vector3.ZERO, false)
	suite._check("a laser that hits nothing draws no dot", not dot.visible)
	var third := Node3D.new()
	suite.add_child(third)
	var other: Node3D = Laser.make(Vector3.ZERO)
	third.add_child(other)
	other.call(&"build")
	other.call(&"place", Vector3.ZERO, Vector3.FORWARD, 7.0, Vector3.BACK, true)
	var long := other.find_child("Beam", false, false) as MeshInstance3D
	suite._check("in third person the beam runs all the way to the dot", long != null and absf(long.global_basis.z.length() - 7.0) < 0.001 and long.visible)
	third.visible = false
	other.notification(Node.NOTIFICATION_PROCESS)
	suite._check("a hidden laser hides its beam until placed again, so a body shown late in a frame draws no stale one", long != null and not long.visible)
	third.queue_free()
	view.queue_free()
	_laser_aim_checks()


## The first-person laser converges on the crosshair: a canted hold's beam heads for the point the camera looks at, not along
## the barrel; a gun turned far off the aim (a reload) keeps its own barrel's line.
func _laser_aim_checks() -> void:
	var camera := Camera3D.new()
	suite.add_child(camera)
	camera.position = Vector3(0, 500, 0)
	var view := AwViewModel.new()
	view.show_arms = false
	camera.add_child(view)
	var laser: Node3D = Laser.make(Vector3.ZERO)
	view.add_child(laser)
	laser.call(&"build")
	laser.global_position = camera.global_position + Vector3(0.2, -0.15, -0.5)
	var reach: float = laser.get(&"reach")
	var under_crosshair := camera.global_position + Vector3.FORWARD * reach
	laser.global_rotation = Vector3(deg_to_rad(4.0), deg_to_rad(6.0), 0.0)
	laser.notification(Node.NOTIFICATION_PROCESS)
	var beam := laser.find_child("Beam", false, false) as MeshInstance3D
	var drawn := -beam.global_basis.z.normalized()
	var wanted := laser.global_position.direction_to(under_crosshair)
	suite._check("a canted first-person laser heads for the point under the crosshair (%.2f degrees off)" % rad_to_deg(drawn.angle_to(wanted)),
		beam.visible and drawn.angle_to(wanted) < deg_to_rad(0.1))
	laser.global_rotation = Vector3(0.0, deg_to_rad(60.0), 0.0)
	laser.notification(Node.NOTIFICATION_PROCESS)
	suite._check("a laser turned far off the aim follows its barrel", (-beam.global_basis.z.normalized()).angle_to(-laser.global_basis.z.normalized()) < deg_to_rad(0.1))
	camera.queue_free()


## Every attachment with art, fitted alone on a rifle (the warhead on the launcher) in the hands, draws a visible mesh of real size on its socket; a red-dot or
## holographic sight draws its reticle with the lit, unshaded material, above the glass.
func _part_checks() -> void:
	AwAttachmentPack.register_art()
	var unseen: PackedStringArray = []
	var dull: PackedStringArray = []
	var bare: PackedStringArray = []
	for id: StringName in AwAttachmentPack.ROWS:
		var row: Dictionary = AwAttachmentPack.ROWS[id]
		if AwAttachmentArt.of(id).get("path", "") == "":
			continue
		# The warhead is the single-missile launcher's only mount; everything else goes on the rifle.
		var gun: StringName = &"launcher" if row["mount"] == AwAttachmentSockets.MOUNT_WARHEAD else &"rifle"
		var view := _rig(false)
		var fit := GSWeaponFitting.new()
		fit.weapon_id = StringName("aw_" + gun)
		fit.fit(row["mount"], id)
		view.equip(_art(gun))
		view.set_fitting(fit)
		var parts: Array = view._dressed.get("parts", [])
		var seen := false
		var lit := false
		var windowed := false
		for part: Node3D in parts:
			for mesh: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
				if mesh.name == &"Beam" or mesh.name == &"Dot":
					continue
				if mesh.is_visible_in_tree() and mesh.mesh != null and mesh.get_aabb().get_volume() > 0.0:
					seen = true
				for s in mesh.mesh.get_surface_count() if mesh.mesh != null else 0:
					var mat := mesh.get_active_material(s) as BaseMaterial3D
					if mat != null and mat.resource_name == "reticle_lit" and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED \
							and mat.render_priority > 0:
						lit = true
					var pane := mesh.get_active_material(s) as ShaderMaterial
					if pane != null and pane.resource_name == "optic_glass" and int(pane.get_shader_parameter(&"reticle")) > 0:
						windowed = true
		if row.get("aim", &"") == &"glass" and not windowed:
			bare.append(String(id))
		if not seen:
			unseen.append(String(id))
		if row.get("aim", &"") == &"glass" and not lit:
			dull.append(String(id))
		view.free()
	suite._check("every attachment draws a visible mesh on its socket (unseen: %s)" % ", ".join(unseen), unseen.is_empty())
	suite._check("every glass sight's reticle is lit, unshaded and above its glass (dull: %s)" % ", ".join(dull), dull.is_empty())
	suite._check("every glass sight's window draws its collimated reticle (none: %s)" % ", ".join(bare), bare.is_empty())


## Every drawn mesh under [param root] that reads as a scope tube, as [AABB]s in the view model's holder space: long along the bore (Z), at least
## [constant TUBE_MIN_WIDTH] across, and named for a scope (a barrel is as long and as round, so a name keeps it out; the housing is told by its TAG).
const TUBE_MIN_WIDTH := 0.02


func _scope_tubes(view: AwViewModel) -> Array[AABB]:
	var tubes: Array[AABB] = []
	var holder := view._holder as Node3D
	var inverse := holder.global_transform.affine_inverse()
	for mesh: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var owner_node: Node = mesh
		var tagged := false
		var named := false
		while owner_node != null and owner_node != holder:
			tagged = tagged or owner_node.has_meta(&"aw_scope_housing")
			named = named or String(owner_node.name).to_lower().contains("scope")
			owner_node = owner_node.get_parent()
		if not (tagged or named):
			continue
		var box := (inverse * mesh.global_transform) * mesh.get_aabb()
		if box.size.z >= 2.0 * maxf(box.size.x, box.size.y) and maxf(box.size.x, box.size.y) >= TUBE_MIN_WIDTH:
			tubes.append(box)
	return tubes


## One scope tube on a gun with a built housing: the model's own scope is wrapped by the housing (inside it, to a
## centimetre), never a second tube beside it.
func _single_scope_checks() -> void:
	var doubled: PackedStringArray = []
	var seen := 0
	for id: StringName in AwWeaponArt.weapon_rows("").keys():
		var art := _art(id)
		if not (art.scope_style.get("housing", false) is Array or art.scope_style.get("housing", false) == true):
			continue
		var view := _rig(false)
		view.equip(art)
		var tubes := _scope_tubes(view)
		seen += 1
		var outer: Array[AABB] = []
		for box in tubes:
			var wrapped := false
			for other in tubes:
				if other != box and other.grow(0.01).encloses(box):
					wrapped = true
			if not wrapped:
				outer.append(box)
		if outer.size() > 1:
			doubled.append("%s:%d" % [id, outer.size()])
		view.queue_free()
	suite._check("every gun with a scope housing draws exactly one scope tube, hip (%d checked; wrong: %s)" % [seen, ", ".join(doubled)], seen > 0 and doubled.is_empty())


func _housing(view: AwViewModel) -> Node3D:
	for node in view._attachments:
		if is_instance_valid(node) and node.has_meta(&"aw_scope_housing"):
			return node
	return null
