extends RefCounted

## Every gun's muzzle point sits at the drawn barrel tip, bare and with each muzzle attachment, in the view and the
## held model, and its eject port stays put on the receiver wall whatever is screwed on the barrel. Reports through
## the suite's `_check`.

## How far the muzzle point may sit from the drawn tip, along the barrel.
const TIP_SLACK := 0.01
## How far ahead of the bare barrel tip a muzzle attachment may start before daylight shows between them.
const SEAT_SLACK := 0.004
## Mesh this close to the bore line counts as the barrel.
const BORE_REACH := 0.035
## How far the port may float off the wall under it, or move when a muzzle part is fitted.
const PORT_SLACK := 0.002
## The beamer's emitter prongs stand around the bore, so its muzzle is past the mesh on the bore line itself.
const HOLLOW_TIPS: Array[StringName] = [&"beamer", &"carl_gustaf", &"javelin"]
## Where the real opening is on the guns whose default spot missed it, as (nearest the muzzle z, farthest z, highest y):
## behind the grip on the bullpup, on the drive housing rather than the barrels on the minigun, under the lmg's feed cover.
const PORT_AT := {&"bullpup": Vector3(0.08, 0.2, 0.1), &"minigun": Vector3(-0.33, -0.18, -0.12), &"lmg": Vector3(-0.15, -0.07, 0.095)}
## A round seated in the mouth (the launcher's rocket) is ammunition: the barrel ends where the tube does.
const LOADED_ROUND := "LoadedRound"

var suite: Node
var off_tip: Array[String] = []
var moved: Array[String] = []
var floating: Array[String] = []
var adrift: Array[String] = []
var misplaced: Array[String] = []
var placed := 0
var measured := 0
var ports := 0
var seated := 0
## The current gun's port with nothing on its muzzle.
var bare_port := Vector3.INF


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("muzzle points at the barrel tip and fixed eject ports")
	var defs := {}
	for d: GSWeaponDef in AwWeaponPack.weapons({}, "", false):
		defs[d.id] = d
	var catalog := AwSpawnProvider.attachment_defs()
	var camera := Camera3D.new()
	suite.add_child(camera)
	var fitted := 0
	var loud: Array[String] = []
	var quietened := 0
	for role: StringName in AwWeaponArt.WEAPONS:
		# Every gun with every muzzle part outlasts the hang watchdog on a busy box, so each gun counts as progress.
		suite._section_started_msec = Time.get_ticks_msec()
		var row := AwWeaponArt.row_of(role)
		var def: GSWeaponDef = defs.get(role)
		if str(row.get("motion", "")) != "gun" or def == null:
			continue
		var fits: Array[StringName] = [&""]
		for part: Variant in catalog.choices_for(def).get(GSWeaponAttachment.MOUNT_MUZZLE, []):
			fits.append(part.id if part is GSWeaponAttachment else part)
		var bare_tip := {}
		suite._section_started_msec = Time.get_ticks_msec()  # a beat per gun: the whole arsenal outlasts the watchdog on a slow box
		for part_id in fits:
			var fitting: GSWeaponFitting = null
			if part_id != &"":
				fitting = GSWeaponFitting.make(def.id)
				fitting.fit(GSWeaponAttachment.MOUNT_MUZZLE, part_id)
				fitted += 1
			var art := AwWeaponVisual.make(role)
			AwArtDress.apply(art, row)
			var view := AwViewModel.new()
			view.show_arms = false
			camera.add_child(view)
			view.equip(art)
			view.set_fitting(fitting)
			for _i in 40:
				view._frame.frame(view, 0.02)
			var world := AwWorldModel.new()
			suite.add_child(world)
			world.equip(art)
			world.set_fitting(fitting)
			# The held model's own shot tells its effects whether the flash is a suppressed one.
			world.on_fired(Vector2.ZERO, AwWeaponNet.KIND_SHOT, true)
			if world._fx != null:
				quietened += 1 if world._fx.suppressed else 0
				if world._fx.suppressed != (part_id == &"suppressor"):
					loud.append("%s %s" % [role, part_id])
			_check_tips(role, part_id, art.model_forward.normalized(), view, world, bare_tip)
			if view.ejects():
				_check_port(role, part_id, view)
			view.free()
			world.free()
	camera.free()
	suite._check("every gun's muzzle point is at the drawn barrel tip, bare and fitted (%d measured, %d fittings; off: %s)" % [measured, fitted, ", ".join(off_tip)], measured > 0 and fitted > 0 and off_tip.is_empty())
	suite._check("no muzzle attachment moves a gun's eject port (%s)" % ", ".join(moved), ports > 0 and fitted > 0 and moved.is_empty())
	suite._check("the bullpup, minigun and lmg throw from their real openings (%d placed; off: %s)" % [placed, ", ".join(misplaced)], placed == PORT_AT.size() and misplaced.is_empty())
	suite._check("every eject port sits on the receiver wall (%d ports; floating: %s)" % [ports, ", ".join(floating)], ports > 0 and floating.is_empty())
	suite._check("a suppressed gun's shot draws the suppressed flash, no other does (%d suppressed; wrong: %s)" % [quietened, ", ".join(loud)], quietened > 0 and loud.is_empty())
	suite._check("every muzzle attachment starts on the barrel, none floats ahead of it (%d seated; adrift: %s)" % [seated, ", ".join(adrift)], seated > 0 and adrift.is_empty())
	suite._end()


## The muzzle point against the drawn tip, and where a fitted part starts, in the view and the held model.
func _check_tips(role: StringName, part_id: StringName, forward: Vector3, view: AwViewModel, world: AwWorldModel, bare_tip: Dictionary) -> void:
	for held: Array in [["view", view, view._weapon], ["held", world, world._weapon]]:
		var weapon: Node3D = held[2]
		var muzzle: Vector3 = weapon.global_transform.affine_inverse() * (held[1].muzzle_transform() as Transform3D).origin
		var gap := muzzle.dot(forward) - _tip(_faces(weapon), forward, muzzle)
		measured += 1
		if part_id == &"":
			bare_tip[held[0]] = muzzle.dot(forward)
		else:
			var space := _part_start(weapon, forward) - float(bare_tip[held[0]])
			seated += 1
			if space > SEAT_SLACK and not role in HOLLOW_TIPS:
				adrift.append("%s %s %s %.3f m" % [role, part_id, held[0], space])
		if absf(gap) > TIP_SLACK and not (role in HOLLOW_TIPS and gap > 0.0):
			off_tip.append("%s %s %s %.3f m" % [role, part_id, held[0], gap])


## The eject port: on the receiver wall bare, and where it was with a muzzle part on.
func _check_port(role: StringName, part_id: StringName, view: AwViewModel) -> void:
	var port := view._weapon.global_transform.affine_inverse() * view.eject_transform().origin
	if part_id == &"":
		bare_port = port
		ports += 1
		var wall := _wall(_faces(view._weapon), port)
		if absf(port.x - wall) > PORT_SLACK:
			floating.append("%s %.3f m" % [role, port.x - wall])
		if PORT_AT.has(role):
			var zone: Vector3 = PORT_AT[role]
			placed += 1
			if port.z < zone.x or port.z > zone.y or port.y > zone.z:
				misplaced.append("%s (%.3f, %.3f)" % [role, port.y, port.z])
	elif port.distance_to(bare_port) > PORT_SLACK:
		moved.append("%s %s %.3f m" % [role, part_id, port.distance_to(bare_port)])


## The drawn triangles in the weapon's own space.
func _faces(weapon: Node3D) -> PackedVector3Array:
	return _faces_under(weapon, weapon.global_transform.affine_inverse())


## The drawn triangles under [param root], through [param inverse] (the weapon's own space).
func _faces_under(root: Node3D, inverse: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not mesh.is_visible_in_tree() or mesh.mesh == null or str(root.get_path_to(mesh)).contains(LOADED_ROUND):
			continue
		var to_weapon := inverse * mesh.global_transform
		for v in mesh.mesh.get_faces():
			out.append(to_weapon * v)
	return out


## How far back along the bore the fitted muzzle attachment reaches, in the weapon's own space.
func _part_start(weapon: Node3D, forward: Vector3) -> float:
	var socket := weapon.find_child(String(AwAttachmentArt.socket_name(GSWeaponAttachment.MOUNT_MUZZLE)), true, false) as Node3D
	var start := INF
	if socket != null:
		for v in _faces_under(socket, weapon.global_transform.affine_inverse()):
			start = minf(start, v.dot(forward))
	return start


## The farthest the mesh reaches along the bore line through `muzzle`.
func _tip(faces: PackedVector3Array, forward: Vector3, muzzle: Vector3) -> float:
	var line := muzzle - forward * muzzle.dot(forward)
	var tip := -INF
	for v in faces:
		var along := v.dot(forward)
		if (v - forward * along - line).length() <= BORE_REACH:
			tip = maxf(tip, along)
	return tip


## The outermost surface on the right side of the gun level with `port`, or -INF with none there.
func _wall(faces: PackedVector3Array, port: Vector3) -> float:
	var wall := -INF
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(1.0, port.y, port.z), Vector3.LEFT, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			wall = maxf(wall, (hit as Vector3).x)
	return wall
