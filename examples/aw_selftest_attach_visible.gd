extends Node

## Every weapon x attachment in both view and world model: the part is in the tree, shown, on the render layers, has a sized
## mesh and drawable material, and a red dot / holo / prism has a lit reticle ahead of the eye on the sight line.
## Run: godot --headless --path . res://examples/aw_selftest_attach_visible.tscn

const Dress := preload("res://addons/fc_weapons/view/aw_attachment_dress.gd")
const AwSightFit := preload("res://addons/fc_weapons/view/aw_sight_fit.gd")
const Seat := preload("res://examples/aw_selftest_attach_seat.gd")
const Contact := preload("res://examples/aw_selftest_attach_contact.gd")
const STEP := 1.0 / 60.0
## An attachment smaller than this (metres, longest side of its bounds in the gun's model space) draws as nothing.
const MIN_SIZE := 0.008
## Optics whose reticle must be lit and on the sight line.
const DOT_OPTICS: Array[StringName] = [&"red_dot", &"holo", &"prism_3x"]
## Model name -> the mounts to be seen on it (rail, slide or receiver top, threaded barrel, fore-end), by eye from its render: each must
## offer an attachment. A new gun is added here when its model lands. A scope or foregrip built into the body takes its mount.
const SEEN_MOUNTS := {
	&"pistol_ph": [&"optic", &"muzzle", &"side", &"magazine"],
	&"revolver": [&"optic", &"side"],
	&"derringer": [&"optic", &"side"],
	&"machine_pistol": [&"optic", &"muzzle", &"side"],
	&"smg": [&"optic", &"muzzle", &"underbarrel", &"side", &"magazine"],
	&"carbine": [&"optic", &"muzzle", &"underbarrel", &"side", &"magazine"],
	&"rifle": [&"optic", &"muzzle", &"underbarrel", &"side", &"magazine"],
	&"bullpup": [&"optic", &"muzzle", &"underbarrel", &"side", &"magazine"],
	&"battle_rifle": [&"optic", &"muzzle", &"underbarrel", &"side", &"magazine"],
	&"burst_rifle": [&"optic", &"muzzle", &"underbarrel", &"side", &"magazine"],
	&"pump_shotgun": [&"optic", &"muzzle", &"side"],
	&"drum_shotgun": [&"optic", &"muzzle", &"underbarrel", &"side"],
	&"marksman": [&"optic", &"muzzle", &"underbarrel", &"side", &"magazine"],
	&"lmg": [&"optic", &"muzzle", &"underbarrel", &"side"],
	&"sniper_ph": [&"optic", &"muzzle", &"underbarrel", &"side"],
	&"grenade_launcher": [&"optic", &"side"],
	&"plasma_rifle": [&"optic", &"underbarrel", &"side"],
	&"energy_rifle": [&"optic", &"underbarrel", &"side"],
	&"rocket_launcher": [&"warhead"],
	&"quad_rocket_launcher": [],
	&"minigun": [],
	&"combat_knife": [],
	&"frag_grenade": [],
	&"frag_grenade_alt": [],
	&"flash_grenade": [],
	&"smoke_grenade": [],
	&"incendiary_grenade": [],
}

var _checks := 0
var _failures := 0
var _combos := 0


func _ready() -> void:
	print("fc-weapons attachment visibility self-test")
	AwWeaponPose.breathing = false
	AwAttachmentPack.register_art()
	var cat := AwSpawnProvider.attachment_defs()
	var rows := AwSpawnProvider.art_rows()
	var fails := {"fp": PackedStringArray(), "tp": PackedStringArray(), "dot": PackedStringArray(), "own": PackedStringArray(), "seat": PackedStringArray(), "loose": PackedStringArray()}
	for def in AwSpawnProvider.weapon_defs():
		if not rows.has(def.id):
			continue
		var own := _own_sight(def.id, rows[def.id])
		if own != "":
			(fails.own as PackedStringArray).append("%s: %s" % [def.id, own])
		var choices := cat.choices_for(def)
		for mount: StringName in choices:
			for id: StringName in choices[mount]:
				if AwAttachmentPack.art_path(id) == "":
					continue    # numbers only: aw_selftest_attach holds the list of these
				_combos += 1
				var fit := GSWeaponFitting.make(def.id)
				fit.fit(mount, id)
				var tag := "%s/%s" % [def.id, id]
				var art := AwWeaponVisual.make(def.id)
				AwArtDress.apply(art, rows[def.id])
				var view := AwViewModel.new()
				view.show_arms = false
				add_child(view)
				view.equip(art)
				view.set_fitting(fit)
				for i in 3:
					view.advance(STEP)
				var why := _drawn(view._weapon, view._dressed, id)
				if why != "":
					(fails.fp as PackedStringArray).append("%s: %s" % [tag, why])
				_seated(fails.seat, tag + " (fp)", view._weapon, view._dressed)
				_whole(fails.loose, tag, view._weapon, view._dressed)
				if DOT_OPTICS.has(id):
					var dot := _reticle(view._weapon, view._dressed)
					if dot != "":
						(fails.dot as PackedStringArray).append("%s (fp): %s" % [tag, dot])
				view.queue_free()
				var held := AwWorldModel.new()
				held._own_tick = true
				add_child(held)
				held.equip(art)
				held.set_fitting(fit)
				held.set_ticking(false)
				var tp := _drawn(held._weapon, held._dressed, id)
				if tp != "":
					(fails.tp as PackedStringArray).append("%s: %s" % [tag, tp])
				_seated(fails.seat, tag + " (tp)", held._weapon, held._dressed)
				if DOT_OPTICS.has(id):
					var dot2 := _reticle(held._weapon, held._dressed)
					if dot2 != "":
						(fails.dot as PackedStringArray).append("%s (tp): %s" % [tag, dot2])
				held.queue_free()
	var bare := _unoffered(cat, rows)
	_check("every mount seen on a gun's model offers an attachment (%d bad: %s)" % [bare.size(), "; ".join(bare)], bare.is_empty())
	var off := PackedStringArray()
	var guns := 0
	for key: StringName in AwAttachmentSockets.SOCKETS:
		guns += 1
		off.append_array(Contact.off_surface("res://addons/fc_weapons/assets/models/%s.glb" % key))
	_check("every attachment socket of %d guns is on the gun's surface (%d off: %s)" % [guns, off.size(), "; ".join(off)], guns > 0 and off.is_empty())
	_check("a good many weapon x attachment combos were tried (%d)" % _combos, _combos > 100)
	_check("first person: every fitted attachment is drawn (%d bad: %s)" % [(fails.fp as PackedStringArray).size(), "; ".join(fails.fp)], (fails.fp as PackedStringArray).is_empty())
	_check("third person: every fitted attachment is drawn (%d bad: %s)" % [(fails.tp as PackedStringArray).size(), "; ".join(fails.tp)], (fails.tp as PackedStringArray).is_empty())
	_check("every fitted attachment sits on its gun, none hangs in the air (%d bad: %s)" % [(fails.seat as PackedStringArray).size(), "; ".join(fails.seat)], (fails.seat as PackedStringArray).is_empty())
	_check("no fitted attachment has a loose piece hanging in the air (%d bad: %s)" % [(fails.loose as PackedStringArray).size(), "; ".join(fails.loose)], (fails.loose as PackedStringArray).is_empty())
	_check("every red dot / holo / prism has a lit reticle on its sight line (%d bad: %s)" % [(fails.dot as PackedStringArray).size(), "; ".join(fails.dot)], (fails.dot as PackedStringArray).is_empty())
	_check("every gun's built-in red dot shows a lit dot, lens, rim and housing when aimed (%d bad: %s)" % [(fails.own as PackedStringArray).size(), "; ".join(fails.own)], (fails.own as PackedStringArray).is_empty())
	print("")
	print("%d checks, %d failed" % [_checks, _failures])
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL"))
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", label])


## The weapons whose model has a mount that offers nothing, and those whose model [constant SEEN_MOUNTS] does not list.
func _unoffered(cat: GSWeaponAttachments, rows: Dictionary) -> PackedStringArray:
	var bad := PackedStringArray()
	for def in AwSpawnProvider.weapon_defs():
		var row: Dictionary = rows.get(def.id, {})
		var key := AwAttachmentSockets.model_key(str(row.get("model", "")))
		if not SEEN_MOUNTS.has(key):
			bad.append("%s: model '%s' is not in SEEN_MOUNTS" % [def.id, key])
			continue
		var choices := cat.choices_for(def)
		for mount: StringName in SEEN_MOUNTS[key]:
			if (choices.get(mount, []) as Array).is_empty():
				bad.append("%s: %s" % [def.id, mount])
	return bad


func _seated(out: PackedStringArray, tag: String, weapon: Node3D, dressed: Dictionary) -> void:
	for part: Node3D in dressed.get("parts", []):
		if is_instance_valid(part) and weapon != null:
			var off := Seat.off_gun(weapon, part)
			if off != "":
				out.append("%s: %s" % [tag, off])


func _whole(out: PackedStringArray, tag: String, weapon: Node3D, dressed: Dictionary) -> void:
	for part: Node3D in dressed.get("parts", []):
		if is_instance_valid(part) and weapon != null:
			var adrift := Seat.loose(weapon, part)
			if adrift != "":
				out.append("%s: %s" % [tag, adrift])


## Empty when the gun's own red dot (aw_sight_fit.gd) is drawn at full aim, or the gun has none.
func _own_sight(id: StringName, row: Dictionary) -> String:
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, row)
	var view := AwViewModel.new()
	view.show_arms = false
	add_child(view)
	view.equip(art)
	view.aim(true)
	for i in 120:
		view.advance(STEP)
	var out := ""
	var red := AwSightFit.red_of(view._sight) if view._sight != null else null
	if red != null:
		AwSightFit.track(view._sight, Vector3.ZERO)
		for part in ["Reticle", "Lens", "Rim", "Housing"]:
			var node := red.get_node_or_null(part) as MeshInstance3D
			if part == "Housing":
				var h := red.get_node_or_null(part)
				if h == null or not h.is_visible_in_tree():
					out += " Housing missing/hidden;"
				continue
			if node == null or node.mesh == null or node.mesh.get_surface_count() == 0:
				out += " %s has no mesh;" % part
			elif part != "Reticle" and not node.is_visible_in_tree():
				out += " %s hidden;" % part
		var dot := red.get_node_or_null("Reticle") as Node3D
		if dot != null:
			AwSightFit.track(view._sight, Vector3.ZERO)
			if float(dot.get_meta(&"glow", 0.0)) <= 0.0:
				out += " dot glow 0;"
			if dot.scale.x <= 0.0001:
				out += " dot size 0;"
	view.queue_free()
	return out.strip_edges()


## Empty when the fitted part is drawn: the dress made one part, it is in the tree and shown, its meshes are on the gun's layers
## and have size and a material that is not clear.
func _drawn(weapon: Node3D, dressed: Dictionary, id: StringName) -> String:
	if weapon == null:
		return "no weapon node"
	var parts: Array = dressed.get("parts", [])
	if parts.size() != 1:
		return "dress made %d parts" % parts.size()
	var part := parts[0] as Node3D
	if not is_instance_valid(part) or not part.is_inside_tree():
		return "part not in the tree"
	if not part.is_visible_in_tree():
		return "part hidden"
	var gun_layers := _layers_of(weapon)
	var seen := 0
	for mesh: MeshInstance3D in _meshes(part):
		if mesh.mesh == null or mesh.mesh.get_surface_count() == 0:
			continue
		if not mesh.is_visible_in_tree():
			continue
		if gun_layers != 0 and (mesh.layers & gun_layers) == 0:
			return "mesh %s on layers %d, gun on %d" % [mesh.name, mesh.layers, gun_layers]
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(s) as BaseMaterial3D
			if mat != null and mat.albedo_color.a < 0.02 and not mat.resource_name.to_lower().contains("glass"):
				return "surface %s/%d is clear" % [mesh.name, s]
		seen += 1
	if seen == 0:
		return "no visible mesh"
	var box: AABB = Dress._bounds(part, weapon)
	if maxf(box.size.x, maxf(box.size.y, box.size.z)) < MIN_SIZE:
		return "size %.4f m" % box.size.length()
	return ""


## Empty when the optic's reticle surface is lit and sits inside its glass footprint on the sight line.
func _reticle(weapon: Node3D, dressed: Dictionary) -> String:
	var part := (dressed.get("parts", []) as Array)[0] as Node3D if not (dressed.get("parts", []) as Array).is_empty() else null
	if part == null:
		return "no part"
	var lit := 0
	var found := false
	var centre := Vector3.ZERO
	for mesh: MeshInstance3D in _meshes(part):
		if mesh.mesh == null:
			continue
		for s in mesh.mesh.get_surface_count():
			var src := mesh.mesh.surface_get_material(s)
			if src != null and src.resource_name.to_lower().begins_with("reticle"):
				found = true
				var active := mesh.get_active_material(s)
				if active != null and active.resource_name == "reticle_lit" and mesh.is_visible_in_tree():
					lit += 1
					var verts: PackedVector3Array = mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
					var sum := Vector3.ZERO
					for v in verts:
						sum += v
					if verts.size() > 0:
						centre = _to_gun(mesh, weapon) * (sum / verts.size())
	if not found:
		return "the model has no reticle surface"
	if lit == 0:
		return "reticle not lit or hidden"
	var line: Dictionary = dressed.get("line", {})
	if line.is_empty():
		return "no sight line"
	var rear: Vector3 = line.rear
	var front: Vector3 = line.front
	var axis := (front - rear)
	var t := (centre - rear).dot(axis) / maxf(axis.length_squared(), 0.000001)
	var off := (centre - (rear + axis * t)).length()
	if off > 0.012:
		return "reticle %.3f m off the sight line" % off
	if t < -0.2 or t > 1.2:
		return "reticle outside the glass depth (t %.2f)" % t
	return ""


func _to_gun(node: Node3D, gun: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var up: Node = node
	while up != null and up != gun:
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf


func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n in root.find_children("*", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	if root is MeshInstance3D:
		out.append(root)
	return out


## The render layers the weapon's own meshes draw on (the first mesh's), 0 when it has none.
func _layers_of(weapon: Node3D) -> int:
	for mesh in _meshes(weapon):
		if mesh.mesh != null and mesh.get_parent() != null and not _is_fitted(mesh):
			return mesh.layers
	return 0


func _is_fitted(mesh: Node) -> bool:
	var up := mesh.get_parent()
	while up != null:
		if String(up.name).begins_with("socket_"):
			return true
		up = up.get_parent()
	return false
