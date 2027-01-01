extends GSWeaponAttachment
## 40 mm buckshot (M576): the launcher stops throwing a grenade and fires one spread of pellets, as a shotgun does.

const HITSCAN := "res://addons/gs_weapon/behaviour/gs_weapon_hitscan.gd"
const PELLETS := 27
const DAMAGE := 8.0
const SPREAD := 4.5
const RANGE := 35.0


func apply_to(def: GSWeaponDef) -> GSResult:  # hot-script: rules not on a traced tick path (events, setup or a script override). Per-tick work here: WRITE IT IN RUST.
	var res := super.apply_to(def)
	if not res.ok or not (def.tuning is GSWeaponBallistics):
		return res
	def.behaviour_path = HITSCAN
	var b := def.tuning as GSWeaponBallistics
	b.damage = DAMAGE
	var type := GSDamageType.new()
	type.id = &"dart"
	b.damage_type = type
	b.pellets = PELLETS
	b.fixed_pattern = true
	b.spread = SPREAD
	b.spread_moving = SPREAD
	b.spread_airborne = SPREAD
	b.spread_crouched = SPREAD
	b.max_range = RANGE
	b.splash_radius = 0.0
	b.splash_damage = 0.0
	return res
