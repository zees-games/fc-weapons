extends RefCounted

## Painted-art checks, run inside the mapped-finish section: the textures tools/view_finish_bake.py evens and the parts
## tools/add_minigun_grip.py adds.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	_view_finish()
	_minigun_grip()


## The textures tools/view_finish_bake.py evens: no pale cloud on the pistol's backstrap, brown walnut on the derringer (near black it was a
## dark ring round the grip), and no black mesh or hole in the bullpup's butt.
func _view_finish() -> void:
	var strap := _texels("pistol_ph_0.jpg", Rect2(0.898, 0.79, 0.04, 0.18))
	var cloudy := _share_outside(strap, 0.33, 0.46)
	suite._check("the pistol's backstrap is one even steel (%.2f of it off tone, at most 0.10)" % cloudy, not strap.is_empty() and cloudy <= 0.1)
	var wood := _texels("derringer_M_GUN1_baseColor.jpg", Rect2(0, 0, 1, 1), 0.35)
	var black := _share_outside(wood, 0.15, 1.0)
	suite._check("the derringer's walnut reads as wood, not black (%.2f of it dark, at most 0.10)" % black, wood.size() > 1000 and black <= 0.1)
	var pad := _texels("bullpup_04___Default_baseColor.jpg", Rect2(0.927, 0.063, 0.073, 0.187))
	var holes := _share_outside(pad, 0.04, 1.0)
	suite._check("the bullpup's butt pad has no black mesh (%.2f of it black, at most 0.08)" % holes, not pad.is_empty() and holes <= 0.08)
	var socket := _texels("bullpup_04___Default_baseColor.jpg", Rect2(0.883, 0.041, 0.027, 0.027))
	var hollow := _share_outside(socket, 0.08, 1.0)
	suite._check("the bullpup's sling socket is steel, not a black hole (%.2f of it black, at most 0.25)" % hollow, not socket.is_empty() and hollow <= 0.25)


## The luminance of every fourth texel each way of [param file]'s [param part] (shares of the picture), of those at least [param least_colour]
## saturated. Reads the picture itself: a headless run's imported one is a 4 px stub.
static func _texels(file: String, part: Rect2, least_colour: float = 0.0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var image := Image.new()
	if image.load_jpg_from_buffer(FileAccess.get_file_as_bytes("res://addons/fc_weapons/assets/models/" + file)) != OK:
		return out
	var from := Vector2i(part.position * Vector2(image.get_size()))
	var to := Vector2i(part.end * Vector2(image.get_size()))
	for y in range(from.y, to.y, 4):
		for x in range(from.x, to.x, 4):
			var texel := image.get_pixel(x, y)
			if texel.s >= least_colour:
				out.append(texel.get_luminance())
	return out


static func _share_outside(tones: PackedFloat32Array, low: float, high: float) -> float:
	var off := 0
	for tone in tones:
		off += 1 if tone < low or tone > high else 0
	return float(off) / maxi(tones.size(), 1)


## The minigun's added pistol grip is black rubber with ribs: as bare sight metal it was one flat blue-grey block in the hand.
func _minigun_grip() -> void:
	var root := (load("res://addons/fc_weapons/assets/models/minigun.glb") as PackedScene).instantiate()
	var parts := 0
	var ribs := 0
	var bare := ""
	for mesh: MeshInstance3D in root.find_children("aw_part_grip_*", "MeshInstance3D", true, false):
		parts += 1
		ribs += 1 if String(mesh.name).begins_with("aw_part_grip_rib") else 0
		var mat := mesh.mesh.surface_get_material(0) as BaseMaterial3D
		if mat == null or mat.resource_name != "part_rubber" or mat.metallic > 0.0:
			bare += " " + String(mesh.name)
	root.free()
	suite._check("the minigun's pistol grip is ribbed black rubber (%d parts, %d ribs; bare:%s)" % [parts, ribs, bare], ribs >= 5 and parts > ribs and bare == "")
