extends RefCounted

## Bare-steel section: the metal of a gun is neither one flat tone nor a pale slab. Judged on the metal texels alone (the metal map
## over a half), since a whole-atlas mean mixes in wood, polymer and unused space.

const _MODELS := "res://addons/fc_weapons/assets/models/"
## Texels skipped between samples, each way.
const _STRIDE := 4
## The least a launcher body varies (deviation over mean): at 0.14 it was one flat blue-grey box, with no worn edge or panel line.
const SPREAD_MIN := 0.2
## Per gun: its material, base colour and metal map, and the brightest its metal draws (75th percentile, sRGB texture times colour
## and `view_tints`). The rifle drew at 0.51, the smg at 0.61 and the battle rifle at 0.45: pale receivers.
const STEEL := {
	&"battle_rifle": ["15_defaultMatc", "battle_rifle_0.jpg", "battle_rifle_1.jpg", 0.4],
	&"rifle": ["own_ak_steel", "rifle_0.jpg", "rifle_1.jpg", 0.48],
	&"smg": ["smg_receiver", "smg_receiver_baseColor.jpg", "smg_receiver_metallicRoughness.jpg", 0.56],
}
## Per gun with wood: its material, base colour and metal map. The wood drew at 0.49 on the shotgun and 0.52 on the launcher:
## glowing orange under `view_tints` meant for the steel.
const WOOD := {
	&"launcher": ["VR_DefaultMaterial", "rocket_launcher_VR_DefaultMaterial_baseColor.jpg", "rocket_launcher_VR_DefaultMaterial_metallicRoughness.jpg"],
	&"shotgun": ["R870", "pump_shotgun_R870_baseColor.jpg", "pump_shotgun_R870_metallicRoughness.jpg"],
}
## The brightest oiled wood draws (75th percentile, as for the steel).
const WOOD_MOST := 0.38

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("bare steel: worn, not flat; dark, not washed out")
	var body := _metal_tones("grenade_launcher_0.jpg", "grenade_launcher_1.jpg")
	var spread := _spread(body)
	suite._check("the grenade launcher's metal varies by at least %.2f of its tone (%.2f over %d texels)" % [SPREAD_MIN, spread, body.size()],
			body.size() > 1000 and spread >= SPREAD_MIN)
	for id: StringName in STEEL:
		var want: Array = STEEL[id]
		var tones := _metal_tones(want[1], want[2])
		var drawn := _drawn_colour(id, want[0])
		var tone := -1.0 if tones.is_empty() else tones[tones.size() * 3 / 4] * drawn.get_luminance()
		suite._check("the %s's metal draws at most %.2f (%.2f)" % [id, want[3], tone], tone > 0.0 and tone <= float(want[3]))
	for id: StringName in WOOD:
		var want: Array = WOOD[id]
		var tones := _metal_tones(want[1], want[2], true)
		var tone := -1.0 if tones.is_empty() else tones[tones.size() * 3 / 4] * _drawn_colour(id, want[0]).get_luminance()
		suite._check("the %s's wood draws at most %.2f (%.2f over %d texels)" % [id, WOOD_MOST, tone, tones.size()],
				tones.size() > 1000 and tone > 0.0 and tone <= WOOD_MOST)
	var pump: Color = (AwWeaponArt.row_of(&"shotgun")["view_parts"] as Dictionary)["shotgunpomp"]
	suite._check("the shotgun's pump is the tone of its stock, at most %.2f (%.2f)" % [WOOD_MOST, pump.get_luminance()],
			AwWeaponFinish.is_wood_colour(pump) and pump.get_luminance() <= WOOD_MOST)
	suite._end()


## The sRGB tones of the metal texels of [param base], sorted; with [param wood] its orange non-metal ones. Read off the source files: a headless run's imported texture is a stub.
static func _metal_tones(base: String, metal: String, wood := false) -> PackedFloat32Array:
	var tones := PackedFloat32Array()
	var colour := Image.new()
	var map := Image.new()
	if colour.load_jpg_from_buffer(FileAccess.get_file_as_bytes(_MODELS + base)) != OK \
			or map.load_jpg_from_buffer(FileAccess.get_file_as_bytes(_MODELS + metal)) != OK or colour.get_size() != map.get_size():
		return tones
	for y in range(0, colour.get_height(), _STRIDE):
		for x in range(0, colour.get_width(), _STRIDE):
			var texel := colour.get_pixel(x, y)
			var is_metal := map.get_pixel(x, y).b > 0.5
			if (not is_metal and texel.h > 0.01 and texel.h < 0.11 and texel.s > 0.34 and texel.v > 0.1) if wood else is_metal:
				tones.append(texel.get_luminance())
	tones.sort()
	return tones


static func _spread(tones: PackedFloat32Array) -> float:
	if tones.is_empty():
		return 0.0
	var mean := 0.0
	for tone in tones:
		mean += tone / tones.size()
	var square := 0.0
	for tone in tones:
		square += (tone - mean) * (tone - mean) / tones.size()
	return sqrt(square) / mean


## The colour [param named] of gun [param id] is multiplied by in first person: its own, through the finish and the gun's `view_tints`.
static func _drawn_colour(id: StringName, named: String) -> Color:
	var row := AwWeaponArt.row_of(id)
	var root := (load(str(row["model"])) as PackedScene).instantiate()
	var colour := Color.BLACK
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if source != null and source.resource_name == named:
				var drawn := source.duplicate() as BaseMaterial3D
				AwWeaponFinish.apply(drawn, 0.4, 0.38, 0.6, 0.85, 1.4)
				AwWeaponFinish.tint(drawn, (row["view_tints"] as Dictionary)[named])
				colour = drawn.albedo_color
	root.free()
	return colour
