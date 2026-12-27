extends RefCounted

## Ballistics section: every gun that fires bullets gets flight figures from aw_ballistics.gd, the classes differ,
## what stays hitscan stays so, and nothing the hitscan path reads is touched. Reports through the suite's `_begin`,
## `_check` and `_end`.

const Ballistics := preload("res://addons/fc_weapons/content/aw_ballistics.gd")
const SOURCE := &"ballistics_probe"

var suite: Node


func _init(host: Node) -> void:
	suite = host


static func _probe(types: Dictionary) -> Array[GSWeaponDef]:
	var def := AwWeaponPack.pistol(types)
	def.id = &"ww2_m1911a1"
	return [def]


func run() -> void:
	suite._begin("bullet ballistics")
	var table := AwWeaponDamage.table()
	var guns: Dictionary[StringName, GSWeaponBallistics] = {}
	var others_still := true
	var all_set := true
	var hitscan_same := true
	for def in AwWeaponPack.weapons(table, "", false):
		var b := def.tuning as GSWeaponBallistics
		if Ballistics.fires_bullets(def):
			guns[def.id] = b
			all_set = all_set and b.muzzle_velocity > 0.0 and b.bullet_mass > 0.0 and b.tracer_interval > 0
			var bare := AwWeaponPack.build(def.id, table).tuning as GSWeaponBallistics
			hitscan_same = hitscan_same and b.damage == bare.damage and b.max_range == bare.max_range \
				and b.pellets == bare.pellets and b.damage_type == bare.damage_type and bare.muzzle_velocity == 0.0
		elif b != null:
			others_still = others_still and b.muzzle_velocity == 0.0

	suite._check("every bullet gun has a velocity, a mass and tracers", all_set and guns.size() == 16 + 42) # 42: the modern roster less its launchers and mine
	suite._check("rail rifle, beam, rockets, thrown and melee are left alone", others_still
		and not guns.has(&"charge_rifle") and not guns.has(&"beamer"))
	suite._check("damage, reach, pellets and type, which hitscan reads, are unchanged", hitscan_same)
	var speeds := {}
	for id: StringName in [&"pistol", &"smg", &"carbine", &"rifle", &"shotgun", &"marksman", &"sniper"]:
		speeds[guns[id].muzzle_velocity] = true
	suite._check("the classes fly at different speeds", speeds.size() == 7
		and guns[&"pistol"].muzzle_velocity < guns[&"rifle"].muzzle_velocity
		and guns[&"shotgun"].drag > guns[&"pistol"].drag)
	var sniper := guns[&"sniper"]
	var rifle := guns[&"rifle"]
	suite._check("the sniper fires a heavier round, every one a tracer", sniper.bullet_mass > rifle.bullet_mass * 4.0
		and sniper.tracer_interval == 1 and guns[&"marksman"].tracer_interval == 1 and rifle.tracer_interval > 1)
	var far := GSWeaponTrajectory.drop_at(sniper, 100.0)
	var near := GSWeaponTrajectory.drop_at(rifle, 100.0)
	suite._check("at 100 m the sniper's flight and drop show, a rifle's barely", float(far["time"]) > 0.2
		and float(far["drop"]) > 0.25 and float(near["time"]) < 0.13 and float(near["drop"]) < 0.1)

	var fresh := AwWeaponPack.shotgun(table)
	fresh.id = &"next_gun"
	Ballistics.apply(fresh)
	var own := AwWeaponPack.rifle(table)
	(own.tuning as GSWeaponBallistics).muzzle_velocity = 123.0
	Ballistics.apply(own)
	suite._check("an unknown gun takes its class's figures and a set figure stays",
		(fresh.tuning as GSWeaponBallistics).muzzle_velocity == guns[&"shotgun"].muzzle_velocity
		and (own.tuning as GSWeaponBallistics).muzzle_velocity == 123.0)

	AwWeaponCatalogue.add_source(SOURCE, _probe)
	var other := AwWeaponCatalogue.table().get(&"ww2_m1911a1") as GSWeaponDef
	AwWeaponCatalogue.remove_source(SOURCE)
	suite._check("another pack's gun gets its own cartridge through the catalogue", other != null
		and (other.tuning as GSWeaponBallistics).muzzle_velocity == 255.0)
	suite._end()
