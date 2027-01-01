extends RefCounted

## Bullet flight for every gun that fires bullets: one table, from real cartridges, trimmed for small maps.
## Read only with [code]sv_ballistics_enabled[/code] on; hitscan reads none of these fields.
## The rail rifle (energy) stays hitscan, as do the beam; rockets, grenades and melee are not touched.
## Tuning falloff is kept mild because the damage type's own falloff applies on top of it.

## Columns of a row: muzzle velocity (m/s), quadratic drag (per m), gravity scale, falloff start (m), damage left at
## max range, soft-material penetration (m), bullet mass (kg), every Nth bullet a tracer, tracer width and length (m).
## Keyed by class; a gun named like its class needs no entry in [constant IDS].
const CLASSES: Dictionary[StringName, Array] = {
	&"pistol": [360.0, 0.0015, 1.0, 30.0, 0.8, 0.15, 0.008, 3, 0.03, 0.9],
	&"magnum": [430.0, 0.0014, 1.0, 40.0, 0.82, 0.3, 0.0102, 3, 0.038, 1.1],
	&"machine_pistol": [370.0, 0.0016, 1.0, 25.0, 0.75, 0.12, 0.0075, 3, 0.028, 0.9],
	&"derringer": [230.0, 0.0024, 1.0, 10.0, 0.65, 0.1, 0.013, 1, 0.035, 0.7],
	&"smg": [400.0, 0.0014, 1.0, 35.0, 0.78, 0.2, 0.008, 3, 0.033, 1.2],
	&"carbine": [760.0, 0.001, 1.0, 55.0, 0.82, 0.45, 0.004, 3, 0.042, 1.7],
	&"rifle": [880.0, 0.0008, 1.0, 70.0, 0.85, 0.55, 0.004, 3, 0.045, 2.0],
	&"battle": [820.0, 0.0006, 1.0, 100.0, 0.87, 0.8, 0.0095, 3, 0.055, 2.3],
	&"lmg": [850.0, 0.0006, 1.0, 100.0, 0.87, 0.75, 0.0095, 4, 0.058, 2.5],
	&"minigun": [840.0, 0.0007, 1.0, 80.0, 0.85, 0.7, 0.0095, 5, 0.05, 2.6],
	# 00 buck: each pellet a round ball that sheds speed fast.
	&"shotgun": [380.0, 0.006, 1.0, 12.0, 0.7, 0.08, 0.0035, 3, 0.022, 0.6],
	# Heavy, slow for their kind: flight time and drop show at range. A tracer on every shot.
	&"marksman": [550.0, 0.0004, 1.0, 120.0, 0.9, 1.1, 0.0113, 1, 0.07, 3.0],
	&"sniper": [390.0, 0.00025, 1.0, 200.0, 0.92, 1.8, 0.043, 1, 0.095, 3.6],
}

## Weapons with a cartridge of their own: id -> [class, the columns that differ, by index].
const IDS: Dictionary[StringName, Array] = {
	&"revolver": [&"magnum", {}],
	&"bullpup": [&"rifle", {0: 865.0}],
	&"burst_rifle": [&"rifle", {0: 910.0}],
	&"battle_rifle": [&"battle", {}],
	&"drum_shotgun": [&"shotgun", {0: 350.0, 1: 0.0065}],
	&"ww2_luger_p08": [&"pistol", {0: 350.0}],
	&"ww2_walther_p38": [&"pistol", {0: 355.0}],
	&"ww2_m1911a1": [&"pistol", {0: 255.0, 1: 0.0018, 6: 0.0149}],
	&"ww2_tt33": [&"pistol", {0: 430.0, 5: 0.25, 6: 0.0055}],
	&"ww2_mp40": [&"smg", {0: 390.0}],
	&"ww2_sten_mk2": [&"smg", {0: 365.0}],
	&"ww2_ppsh41": [&"smg", {0: 490.0, 5: 0.28, 6: 0.0055}],
	&"ww2_thompson_m1a1": [&"smg", {0: 285.0, 1: 0.0018, 6: 0.0149}],
	&"ww2_m3_greasegun": [&"smg", {0: 275.0, 1: 0.0018, 6: 0.0149}],
	&"ww2_m1_garand": [&"battle", {0: 850.0}],
	&"ww2_bar_m1918a2": [&"lmg", {0: 820.0}],
	&"ww2_bren_mk2": [&"lmg", {0: 745.0, 6: 0.0113}],
	&"ww2_dp27": [&"lmg", {0: 840.0}],
	&"ww2_mg42": [&"lmg", {0: 760.0, 6: 0.0128}],
	# Modern rifles (docs/modern-weapons.md).
	&"m4a1": [&"rifle", {0: 880.0, 6: 0.004}],
	&"ak12": [&"rifle", {0: 880.0, 6: 0.0034}],
	&"hk416a5": [&"rifle", {0: 890.0, 6: 0.004}],
	&"m7": [&"rifle", {0: 915.0, 5: 0.75, 6: 0.009}],
	&"aug_a3": [&"rifle", {0: 970.0, 6: 0.004}],
	&"famas_g2": [&"rifle", {0: 925.0, 6: 0.004}],
	&"mcx_rattler": [&"carbine", {0: 600.0, 6: 0.0081}],
	&"bren2": [&"rifle", {0: 850.0, 6: 0.004}],
	&"rfb": [&"rifle", {0: 840.0, 6: 0.0095}],
	&"m27": [&"rifle", {0: 884.0, 6: 0.004}],
	# Modern battle (docs/modern-weapons.md).
	&"scar_h": [&"battle", {0: 710.0, 6: 0.0095}],
	&"g28": [&"marksman", {0: 785.0, 6: 0.0095}],
	&"mk14_ebr": [&"battle", {0: 853.0, 6: 0.0095}],
	&"vss": [&"marksman", {0: 290.0, 5: 0.5, 6: 0.016}],
	&"sr25": [&"marksman", {0: 840.0, 6: 0.0095}],
	# Modern smgs (docs/modern-weapons.md).
	&"mp5a5": [&"smg", {0: 400.0, 6: 0.008}],
	&"vector45": [&"smg", {0: 290.0, 6: 0.0149}],
	&"p90": [&"smg", {0: 715.0, 5: 0.3, 6: 0.002}],
	&"mp7a2": [&"smg", {0: 735.0, 5: 0.3, 6: 0.002}],
	&"vityaz": [&"smg", {0: 380.0, 6: 0.008}],
	&"apc9k": [&"smg", {0: 370.0, 6: 0.008}],
	&"mpx": [&"smg", {0: 390.0, 6: 0.008}],
	# Modern mgs (docs/modern-weapons.md).
	&"m249": [&"lmg", {0: 915.0, 6: 0.004}],
	&"m250": [&"lmg", {0: 890.0, 5: 0.75, 6: 0.009}],
	&"pkp": [&"lmg", {0: 825.0, 6: 0.0096}],
	&"negev_ng7": [&"lmg", {0: 860.0, 6: 0.0095}],
	# Modern snipers (docs/modern-weapons.md).
	&"axmc": [&"sniper", {0: 900.0, 5: 2.0, 6: 0.0162}],
	&"mrad": [&"sniper", {0: 870.0, 5: 2.0, 6: 0.0162}],
	&"m107a1": [&"sniper", {0: 853.0, 5: 3.0, 6: 0.043}],
	&"dvl10": [&"sniper", {0: 780.0, 6: 0.0095}],
	&"m2010": [&"sniper", {0: 890.0, 6: 0.0123}],
	# Modern shotguns (docs/modern-weapons.md).
	&"m1014": [&"shotgun", {0: 408.0}],
	&"m590a1": [&"shotgun", {0: 400.0}],
	&"saiga12k": [&"shotgun", {0: 390.0}],
	&"ksg": [&"shotgun", {0: 400.0}],
	&"m26_mass": [&"shotgun", {0: 390.0}],
	# Modern pistols (docs/modern-weapons.md).
	&"m17": [&"pistol", {0: 375.0, 6: 0.008}],
	&"glock18c": [&"pistol", {0: 375.0, 6: 0.008}],
	&"five_seven": [&"pistol", {0: 650.0, 5: 0.3, 6: 0.002}],
	&"mk23": [&"pistol", {0: 270.0, 6: 0.0149}],
	&"desert_eagle": [&"pistol", {0: 470.0, 5: 0.35, 6: 0.0195}],
	&"rhino60": [&"magnum", {0: 430.0, 6: 0.0102}],
}

## The prefix a mixed host puts on this pack's ids.
const PREFIX := "aw_"
const ENERGY := &"energy"


static func fires_bullets(def: GSWeaponDef) -> bool:
	var b := def.tuning as GSWeaponBallistics
	if b == null or def.behaviour_path != AwWeaponPack.HITSCAN or def.tags.has(ENERGY):
		return false
	return b.damage_type == null or b.damage_type.id != AwWeaponIds.DAMAGE_ENERGY


## The row for [param def]: its id's, else its class from the id or a tag, else what its shape suggests.
# hot-script: rules runs when a weapon, its art or its effects are built, picked or used. Per-tick work here: WRITE IT IN RUST.
static func row(def: GSWeaponDef) -> Array:
	var id := StringName(String(def.id).trim_prefix(PREFIX))
	if IDS.has(id):
		var entry: Array = IDS[id]
		var out: Array = CLASSES[entry[0]].duplicate()
		var changes: Dictionary = entry[1]
		for column: int in changes:
			out[column] = changes[column]
		return out
	return CLASSES[_class_of(id, def)]


## The cartridge class of [param def], a key of [constant CLASSES].
static func class_of(def: GSWeaponDef) -> StringName:
	var id := StringName(String(def.id).trim_prefix(PREFIX))
	return IDS[id][0] if IDS.has(id) else _class_of(id, def)


static func _class_of(id: StringName, def: GSWeaponDef) -> StringName:
	if CLASSES.has(id):
		return id
	for tag: StringName in def.tags:
		if CLASSES.has(tag):
			return tag
		if tag == &"battle_rifle":
			return &"battle"
	var b := def.tuning as GSWeaponBallistics
	if b != null and b.pellets > 1:
		return &"shotgun"
	if def.tags.has(&"sidearm"):
		return &"pistol"
	if def.tags.has(&"scoped"):
		return &"sniper"
	if def.tags.has(&"heavy"):
		return &"lmg"
	return &"rifle"


## Fills the flight fields still at their defaults, so a source's or a profile's own figure stays.
static func apply(def: GSWeaponDef) -> void:
	if def == null or not fires_bullets(def):
		return
	var b := def.tuning as GSWeaponBallistics
	var r := row(def)
	var unset := GSWeaponBallistics.new()
	var fields: Array[StringName] = [&"muzzle_velocity", &"drag", &"bullet_gravity", &"falloff_start", &"falloff_min",
		&"penetration", &"bullet_mass", &"tracer_interval", &"tracer_width", &"tracer_length"]
	for column in fields.size():
		var field := fields[column]
		# An older gs-weapon has no tracer size: get is null and there is nothing to set.
		var now: Variant = b.get(field)
		if now != null and now == unset.get(field):
			b.set(field, r[column])
