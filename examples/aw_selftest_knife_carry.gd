extends RefCounted

## The knife's third-person size, so it does not reach past the knee, read as a machete or lie across the thigh on the run;
## split out of aw_selftest.gd for file size.
## Reports through the suite's `_check`, inside the section that calls it.

var suite: Node

## The guns drawn above life size in other players' hands on purpose: the shoulder tube, the rotary gun, and the
## derringer, which at its model's size sits inside the fist (aw_selftest_tp_support holds it in sight).
const OVERSIZED: Array[StringName] = [&"launcher", &"minigun", &"derringer"]


func _init(host: Node) -> void:
	suite = host


## A combat knife is about 0.30 m end to end, a little longer than a hand and shorter than a forearm (~0.26 m plus the
## fist). Measured on the mesh along its length (+Y, the melee models' axis) times the carry's `world_scale`.
func run() -> void:
	var row := AwWeaponArt.row_of(&"knife")
	var art := AwWeaponVisual.new()
	AwArtDress.apply(art, row)
	var size := AwModelCache.bounds(art.model_path).size
	suite._check("the knife model loads for its carry size", art.model_path != "" and size != Vector3.ZERO)
	var drawn := size.y * art.world_scale
	suite._check("the carried knife draws combat-knife long, not a machete past the knee (%.3f m at scale %.2f)" % [drawn, art.world_scale],
		drawn > 0.24 and drawn < 0.33)
	# The view hands draw at view scale / hands_life, never world_scale: 0.8 is their tuned size (1217 lowered both the
	# view scale and hands_life so the knife shrinks inside a fist of the same size).
	var view_scale := float((row.get("view", {}) as Dictionary).get("scale", 1.0))
	var hands_drawn := view_scale / maxf(art.hands_life, 0.001)
	suite._check("the first-person hands keep their size, so the carry size does not move the view hands (view %.2f / life %.2f = %.2f, want 0.80)" % [view_scale, art.hands_life, hands_drawn],
		absf(hands_drawn - 0.8) < 0.005)
	_guns_life_size()
	_grenades_life_size()


## The machine pistol was carried 0.84 m long, twice its model, because its `world_scale` was
## tuned for an older, smaller mesh and stayed when the model was rebuilt at life size.
func _guns_life_size() -> void:
	var wrong := PackedStringArray()
	for id: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(id)
		if String(row.get("motion", "gun")) != "gun" or AwWeaponPack.Modern.resolve(id) in OVERSIZED:
			continue
		var scale := float(row.get("world_scale", 1.0))
		if scale < 0.75 or scale > 1.15:
			wrong.append("%s x%.2f" % [id, scale])
	suite._check("every carried gun is drawn about its model's own size (%s)" % ", ".join(wrong), wrong.is_empty())


## Thrown charges that are not grenades, at their real size in metres: the M18A1 mine is a 0.216 m slab on 0.2 m of body and legs, 3.5 cm thick.
const FLAT_CHARGES: Dictionary[StringName, Vector3] = {&"claymore": Vector3(0.22, 0.22, 0.04)}


## A grenade in another player's hand is one a hand closes round, its middle in the palm rather than at the wrist.
func _grenades_life_size() -> void:
	var wrong := PackedStringArray()
	var unturned := PackedStringArray()
	for id: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(id)
		if String(row.get("motion", "gun")) != "throw":
			continue
		var art := AwWeaponVisual.new()
		AwArtDress.apply(art, row)
		var size := AwModelCache.bounds(art.model_path).size * art.world_scale
		var limit: Vector3 = FLAT_CHARGES.get(id, Vector3(0.09, 0.16, 0.09))
		if size.length() <= 0.0 or size.x > limit.x or size.y > limit.y or size.z > limit.z or art.world_offset.length() < 0.05:
			wrong.append("%s %.3v" % [id, size])
		if art.world_rotation.is_zero_approx() or not art.world_rotation.is_equal_approx(row["world_rotation"]):
			unturned.append("%s %.1v" % [id, art.world_rotation])
	suite._check("every carried grenade is turned across the fist by its row (%s)" % ", ".join(unturned), unturned.is_empty())
	suite._check("every carried grenade is hand sized and sits in the palm (%s)" % ", ".join(wrong), wrong.is_empty())
