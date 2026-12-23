extends RefCounted

## The suite's sidearm hands section: the pistol and revolver carry a closed finger
## curl (their hand size stays the family's, see the hands check), and the revolver is drawn well under the view-scale limit. Reports through the suite's `_check`.

const REVOLVER_TALL_MAX := 0.25
## How far outside its handle a sidearm's grip point may sit, metres.
const GRIP_AHEAD_MAX := 0.01
## Each sidearm's handle, measured from its mesh: the z span (model space, -Z is the muzzle) of the part that hangs below the frame.
const HANDLE_Z := {&"pistol": Vector2(-0.031, 0.029), &"revolver": Vector2(0.0, 0.066), &"machine_pistol": Vector2(-0.068, 0.032), &"derringer": Vector2(-0.008, 0.052)}
## A written grip socket's handle, measured from its mesh: the y span (model space) from the butt to where the handle meets the
## frame (the pistol's beavertail, the revolver's backstrap under the cylinder).
const HANDLE_Y := {&"pistol": Vector2(-0.041, 0.030), &"revolver": Vector2(-0.057, 0.0), &"machine_pistol": Vector2(-0.095, 0.0), &"derringer": Vector2(-0.053, 0.0)}
## Where on its handle's height a written grip socket may sit (0 = butt, 1 = frame): the palm's centre, so the hand covers the handle.
const GRIP_HEIGHT := Vector2(0.4, 0.7)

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
	_grip_height()
	_sidearm_view_scale()
	_rigged_support_cup()
	_no_glowing_metal()
	_pistol_slide_size()
	_break_open_hand_beside()
	_hip_knob()
	suite._end()


## The derringer is 0.1 m long: a support wrist on its breech puts the glove and forearm over the whole gun for the open,
## eject, load and close phases. The breech anchor stands on the support side (-X) and no higher than the bore.
const BREECH_BESIDE_MIN := 0.03


func _break_open_hand_beside() -> void:
	var reload: Dictionary = AwWeaponArt.weapon_rows("")[&"derringer"]["reload"]
	var at: Array = (reload["anchors"] as Dictionary)["breech"]
	suite._check("derringer breech anchor %s is at least %.3f m to the support side and not above the bore" % [at, BREECH_BESIDE_MIN], float(at[0]) <= -BREECH_BESIDE_MIN and float(at[1]) <= 0.0)


## A row's "view" hold x and y are NOT where a fitted gun is drawn at the hip: AwHipHold.fit replaces them with the screen
## place in the row's "ads" (hip_fit_grip_x, hip_fit_grip_y, hip_fit_muzzle_y). Edit those; a hold edit renders the same.
func _hip_knob() -> void:
	var art := AwWeaponVisual.make(&"shotgun")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"shotgun"])
	var moved := art.duplicate() as AwWeaponVisual
	moved.view_offset += Vector3(0.3, 0.2, 0.0)
	var Hip := preload("res://addons/fc_weapons/view/aw_hip_hold.gd")
	var a: Vector3 = Hip.sized(art, null, 0.0).view_offset
	var b: Vector3 = Hip.sized(moved, null, 0.0).view_offset
	suite._check("a fitted gun's hip place ignores its row's hold x and y (%s, %s)" % [a, b], art.model_path != "" and a.is_equal_approx(b))


## The pistol's slide, drawn at its view scale, is long and tall enough against the hand holding it. The pistol is drawn at 0.75
## while its hands stay at the family's size (HAND_SIZE_FLOOR), and its slide was 0.17 of the hand scale long, so the glove read
## twice the slide (FC judge); tools/enlarge_pistol_slide.py scales the upper half against the unchanged handle.
const SLIDE_LONG_MIN := 0.22
const SLIDE_TALL_MIN := 0.05


func _pistol_slide_size() -> void:
	var row: Dictionary = AwWeaponArt.row_of(&"pistol")
	var root := (load(str(row["model"])) as PackedScene).instantiate() as Node3D
	var slide := root.find_child("slide", true, false) as MeshInstance3D
	var box := slide.mesh.get_aabb() if slide != null else AABB()
	root.free()
	var per_hand := float((row["view"] as Dictionary).get("scale", 1.0)) / float(row.get("hand_scale", AwWeaponArt.HAND_SCALE))
	var long := box.size.z * per_hand
	var tall := box.size.y * per_hand
	suite._check("pistol slide drawn %.3f long and %.3f tall per hand scale (min %.2f, %.2f)" % [long, tall, SLIDE_LONG_MIN, SLIDE_TALL_MIN], long >= SLIDE_LONG_MIN and tall >= SLIDE_TALL_MIN)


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


## A written grip socket holds its handle at the palm's height, not at its top: at y -0.008 (0.89 of its handle) the
## revolver's glove sits on the frame while the ivory handle hangs bare below it.
func _grip_height() -> void:
	var off := {}
	for role: StringName in HANDLE_Y:
		var socket: Vector3 = AwWeaponArt.weapon_rows("")[role].get("grip_socket", Vector3.INF)
		var span: Vector2 = HANDLE_Y[role]
		var at := (socket.y - span.x) / (span.y - span.x) if socket.is_finite() else -1.0
		if at < GRIP_HEIGHT.x or at > GRIP_HEIGHT.y:
			off[role] = snappedf(at, 0.01)
	suite._check("each written sidearm grip socket sits %.1f..%.1f up its handle (off: %s)" % [GRIP_HEIGHT.x, GRIP_HEIGHT.y, off], off.is_empty())


## The revolver is drawn at least at the pistol's view scale, with a written hold: at 0.75 it reads as a toy beside the
## hands, so it is drawn at 0.9; REVOLVER_TALL_MAX still bounds its height.
func _sidearm_view_scale() -> void:
	var rows := AwWeaponArt.weapon_rows("")
	var pview: Dictionary = rows[&"pistol"]["view"]
	var rview: Dictionary = rows[&"revolver"]["view"]
	var ps := float(pview.get("scale", 1.0))
	var rs := float(rview.get("scale", 1.0))
	# weapon_rows fills a default hold; the written row is the table's own.
	var held := ((AwWeaponArt.WEAPONS[&"revolver"] as Dictionary)["view"] as Dictionary).has("hold")
	suite._check("revolver view scale %.2f is at least the pistol's %.2f and its row writes a hold (%s)" % [rs, ps, held], rs >= ps - 0.001 and held)


## A rigged pistol support hand closes over the trigger hand on the grip axis: its palm already stands its wrap radius plus
## PALM_DEPTH off its point, so the glove's 0.03 m to the left put it a palm's width beside the grip (FC revolver judge D1).
const SUPPORT_CUP_MAX_X := 0.011


func _rigged_support_cup() -> void:
	var grip := Vector3(0.12, -0.08, -0.33)
	var hands: Dictionary = AwViewArms._hands_for(&"pistol", grip, grip + Vector3(0, 0, -0.1), true)
	var dx := absf((hands["left"] as Vector3).x - grip.x)
	suite._check("rigged pistol support hand stands %.3f m beside the grip axis (max %.3f)" % [dx, SUPPORT_CUP_MAX_X], dx <= SUPPORT_CUP_MAX_X)


## No weapon's own model glows: an emissive map drawn above its texture's light (10 times on a revolver) blows chrome to
## flat white in a dark room. Lit parts (a reticle, a glowing magazine) stay at 1.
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
