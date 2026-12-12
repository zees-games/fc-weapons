extends RefCounted

## The suite's sidearm hands section: the pistol and revolver carry a closed finger
## curl (their hand size stays the family's, see the hands check), and the revolver is drawn well under the view-scale limit. Reports through the suite's `_check`.

const REVOLVER_TALL_MAX := 0.25
## How far outside its handle a sidearm's grip point may sit, metres.
const GRIP_AHEAD_MAX := 0.01
## Each sidearm's handle, measured from its mesh: the z span (model space, -Z is the muzzle) of the part that hangs below the frame.
const HANDLE_Z := {&"pistol": Vector2(-0.031, 0.029), &"revolver": Vector2(0.0, 0.066), &"machine_pistol": Vector2(-0.068, 0.032), &"derringer": Vector2(-0.008, 0.052)}

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("sidearm hands: closed finger curl on the pistol and revolver, revolver drawn at most %.2f m tall" % REVOLVER_TALL_MAX)
	for role: StringName in [&"pistol", &"revolver"]:
		var row: Dictionary = AwWeaponArt.weapon_rows("")[role]
		var grip: Dictionary = row.get("hand_grip", {})
		var curl := float(grip.get("curl", 0.0))
		suite._check("%s: fingers curl %.0f degrees round the grip" % [role, curl], curl >= 45.0)
	var rrow: Dictionary = AwWeaponArt.weapon_rows("")[&"revolver"]
	var scene := load(str(rrow["model"])) as PackedScene
	var node := scene.instantiate() as Node3D
	var box := suite._aabb(node, Transform3D.IDENTITY) as AABB
	node.free()
	var tall := box.size.y * float((rrow["view"] as Dictionary).get("scale", 1.0))
	suite._check("revolver: drawn %.3f m tall at the hip, at most %.2f" % [tall, REVOLVER_TALL_MAX], tall <= REVOLVER_TALL_MAX)
	_grip_on_handle()
	_no_glowing_metal()
	suite._end()


## Every sidearm's firing hand closes on its handle: the grip point sits within the handle's z span (HANDLE_Z) and not above the
## origin, not ahead of the handle on the frame, where the revolver's measured grip put the glove beside the cylinder with the handle bare below it (FC judge).
func _grip_on_handle() -> void:
	var Reach := preload("res://addons/fc_weapons/view/aw_hand_reach.gd")
	var off := {}
	var measured := {}
	for role: StringName in [&"pistol", &"revolver", &"machine_pistol", &"derringer"]:
		var row: Dictionary = AwWeaponArt.weapon_rows("")[role]
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, row)
		var holder := Node3D.new()
		var weapon := (load(str(row["model"])) as PackedScene).instantiate() as Node3D
		holder.add_child(weapon)
		var grip: Vector3 = Reach.measure(art, weapon, holder)["grip"]
		var socket := art.grip_socket
		art.grip_socket = Vector3.INF
		measured[role] = Reach.measure(art, weapon, holder)["grip"]
		art.grip_socket = socket
		holder.free()
		var span: Vector2 = HANDLE_Z[role]
		if grip.z < span.x - GRIP_AHEAD_MAX or grip.z > span.y + GRIP_AHEAD_MAX or grip.y > GRIP_AHEAD_MAX:
			off[role] = grip
	suite._check("each sidearm's grip point is on its handle, within %.3f m of its handle's z span and not above the origin (off: %s; from the mesh alone: %s)" % [GRIP_AHEAD_MAX, off, measured], off.is_empty())


## No weapon's own model glows: an emissive map drawn above its texture's light (the revolver's at 10 times) blew its chrome to
## flat white in a dark room (FC judge, real_match 2026-12-11). Lit parts (a reticle, a glowing magazine) stay at 1.
const EMISSION_MAX := 1.0


func _no_glowing_metal() -> void:
	var hot := {}
	for role: StringName in AwWeaponArt.weapon_rows(""):
		var path := str(AwWeaponArt.weapon_rows("")[role].get("model", ""))
		if not path.ends_with(".glb") or hot.has(path) or not ResourceLoader.exists(path):
			continue
		var root := (load(path) as PackedScene).instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count():
				var mat := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if mat != null and mat.emission_enabled and mat.emission_texture != null and mat.emission_energy_multiplier > EMISSION_MAX:
					hot[path] = mat.emission_energy_multiplier
		root.free()
	hot.erase("")
	suite._check("no weapon model's emissive map glows above %.1f (over: %s)" % [EMISSION_MAX, hot], hot.is_empty())
