class_name AwAttachmentSockets
extends RefCounted

## Where each gun model takes its attachments:
## model name -> mount -> position in the model's space (origin at the grip, muzzle toward -Z), measured by tools/measure_sockets.gd. A mount a gun lacks is left out:
## a built-in sight or scope has no optic mount (unless its parts are separate nodes: `replaces` names them, and the optic fitted hides them, as the sniper's), a pump or a tube no underbarrel, a launcher none but the single-missile launcher's `warhead`, on its missile's nose. `mag` names the model's magazine, which the magazine socket rides on.
const SOCKETS := {
	&"pistol_ph": {"muzzle": Vector3(0.0, 0.050, -0.151), "optic": Vector3(0.0, 0.056, -0.048), "optic_scale": 0.65, "side": Vector3(0.010, 0.050, -0.098), "magazine": Vector3(0.0, -0.042, -0.003), "mag": "magazine"},
	&"revolver": {"optic": Vector3(0.0, 0.114, -0.045), "side": Vector3(0.018, 0.106, -0.135)},
	&"machine_pistol": {"muzzle": Vector3(0.0, 0.128, -0.274), "optic": Vector3(0.0, 0.156, -0.023), "optic_scale": 1.2, "side": Vector3(0.032, 0.128, -0.144)},
	&"derringer": {"optic": Vector3(-0.000, 0.029, -0.016), "side": Vector3(0.007, 0.011, -0.050)},  # 0.124 long
	&"smg": {"muzzle": Vector3(-0.000, 0.049, -0.387), "optic": Vector3(-0.000, 0.126, 0.007), "underbarrel": Vector3(-0.000, -0.119, -0.210), "side": Vector3(0.023, 0.049, -0.183), "magazine": Vector3(0.000, -0.135, -0.157), "mag": "magazine"},  # 0.680 long
	&"carbine": {"muzzle": Vector3(-0.001, 0.051, -0.477), "optic": Vector3(-0.001, 0.106, -0.036), "replaces": ["rear_base", "rear_ring"], "underbarrel": Vector3(-0.001, 0.022, -0.280), "side": Vector3(0.028, 0.051, -0.249), "magazine": Vector3(-0.001, -0.093, -0.123), "mag": "magazine"},  # 0.760 long
	&"rifle": {"muzzle": Vector3(0.0, 0.029, -0.573), "optic": Vector3(0.0, 0.058, -0.077), "underbarrel": Vector3(0.0, 0.003, -0.350), "side": Vector3(0.017, 0.029, -0.316), "magazine": Vector3(0.0, -0.170, -0.190), "mag": "magazine"},
	&"bullpup": {"muzzle": Vector3(0.0, 0.093, -0.451), "underbarrel": Vector3(0.0, 0.024, -0.256), "side": Vector3(0.048, 0.093, -0.226)},
	&"battle_rifle": {"muzzle": Vector3(0.000, 0.062, -0.672), "optic": Vector3(0.000, 0.101, -0.078), "underbarrel": Vector3(0.000, 0.030, -0.406), "side": Vector3(0.024, 0.062, -0.365), "magazine": Vector3(0.000, -0.129, -0.163), "mag": "magazine"},  # 1.025 long
	&"burst_rifle": {"muzzle": Vector3(-0.000, 0.015, -0.579), "optic": Vector3(-0.000, 0.047, -0.047), "underbarrel": Vector3(-0.000, -0.001, -0.341), "side": Vector3(0.017, 0.015, -0.304), "magazine": Vector3(-0.000, -0.108, -0.070), "mag": "magazine"},  # 0.916 long
	&"pump_shotgun": {"muzzle": Vector3(0.0, 0.0401, -0.648), "optic": Vector3(0.0, 0.0721, -0.08), "side": Vector3(0.023, 0.025, -0.37)},
	&"drum_shotgun": {"muzzle": Vector3(0.0, 0.146, -0.326), "optic": Vector3(0.0, 0.191, 0.094), "optic_scale": 1.7, "underbarrel": Vector3(0.0, 0.060, -0.138), "side": Vector3(0.069, 0.146, -0.109)},
	&"marksman": {"muzzle": Vector3(0.0, 0.090, -0.882), "underbarrel": Vector3(0.0, 0.040, -0.595), "side": Vector3(0.121, 0.090, -0.551)},
	&"lmg": {"muzzle": Vector3(0.000, 0.100, -0.769), "optic": Vector3(0.000, 0.196, -0.128), "optic_scale": 2.0, "underbarrel": Vector3(0.000, 0.034, -0.482), "side": Vector3(0.025, 0.100, -0.438)},
	&"sniper_ph": {"optic": Vector3(0.0, 0.084, -0.074), "replaces": ["scope", "scope_lens", "scope_reticle", "scope_eyecup", "scope_eyecup_lip"], "muzzle": Vector3(0.0, 0.078, -0.804), "underbarrel": Vector3(0.0, 0.060, -0.532), "side": Vector3(0.013, 0.078, -0.490)},
	&"grenade_launcher": {"side": Vector3(0.052, 0.100, -0.410)},
	&"plasma_rifle": {"underbarrel": Vector3(0.0, -0.052, -0.375), "side": Vector3(0.081, 0.074, -0.341)},
	&"energy_rifle": {"underbarrel": Vector3(0.0, 0.03, -0.45), "side": Vector3(0.026, 0.06, -0.45)},
	&"rocket_launcher": {"warhead": Vector3(0.0, -0.015, -0.756)},
}

## The built-in optic nodes of [param model_path]'s gun that a fitted optic replaces (`replaces` in its row); empty for a gun without.
static func replaced_by_optic(model_path: String) -> Array:
	return (SOCKETS.get(model_key(model_path), {}) as Dictionary).get("replaces", [])


## The scale of a gun's optic part (`optic_scale` in its row, 1 when absent): a small gun gets a smaller sight than a rifle.
static func optic_scale(model_path: String) -> float:
	var row: Dictionary = SOCKETS.get(model_key(model_path), {})
	return float(row.get("optic_scale", 1.0))


## The tip of a launcher's loaded missile: the Rocketjump goes there.
const MOUNT_WARHEAD := &"warhead"
const MOUNTS: Array[StringName] = [&"optic", &"muzzle", &"underbarrel", &"side", &"magazine", MOUNT_WARHEAD]


## The model name a model path or a model's scene file names: `res://…/carbine.glb` -> `carbine`.
static func model_key(path: String) -> StringName:
	return StringName(path.get_file().get_basename())


## The mounts [param model_path]'s gun has, in [constant MOUNTS] order; empty for a model with none.
static func mounts_of(model_path: String) -> Array[StringName]:
	var row: Dictionary = SOCKETS.get(model_key(model_path), {})
	var out: Array[StringName] = []
	for mount in MOUNTS:
		if row.has(String(mount)):
			out.append(mount)
	return out


## Adds the `socket_<mount>` nodes [param weapon] lacks, from its scene file's row; a model that ships its own sockets keeps them.
static func ensure(weapon: Node3D) -> void:
	if weapon == null:
		return
	var row: Dictionary = SOCKETS.get(model_key(weapon.scene_file_path), {})
	for mount in MOUNTS:
		if not row.has(String(mount)):
			continue
		var name := String(AwAttachmentArt.socket_name(mount))
		if weapon.find_child(name, true, false) != null:
			continue
		var socket := Node3D.new()
		socket.name = name
		var at := Transform3D(Basis.IDENTITY, row[String(mount)])
		var parent: Node3D = weapon
		if mount == GSWeaponAttachment.MOUNT_MAGAZINE:
			# On the magazine itself, so a reload hides and carries the extension with it.
			var mag_name := str(row.get("mag", ""))
			var mag: Node3D = null
			if mag_name != "":
				mag = weapon.find_child(mag_name, true, false) as Node3D
			if mag != null:
				parent = mag
				at = _to_weapon(mag, weapon).affine_inverse() * at
		parent.add_child(socket)
		socket.transform = at


static func _to_weapon(node: Node3D, weapon: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var up: Node = node
	while up != null and up != weapon:
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf
