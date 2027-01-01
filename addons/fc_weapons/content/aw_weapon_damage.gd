class_name AwWeaponDamage
extends RefCounted

## This pack's five damage types, built in code once by [method table] and shared so a rule cannot drift across weapons.
## A game may hand [method AwWeaponCatalogue.catalogue] its own table (ids in [AwWeaponIds] are the whole contract), e.g.
## to make armour worth more, drop falloff in an FC mode or add its own resistance.

const CHANNEL := "aw.damage"


## Foam darts, what most blasters fire. Falloff from 30 m to 70 m discourages cross-map plinking; the 0.6 floor keeps a long
## shot worth taking (a zero floor is an invisible range limit that reads as a broken gun).
# hot-script: rules runs once at load or setup: built when weapons, art or parts load. Per-tick work here: WRITE IT IN RUST.
static func dart() -> GSDamageType:
	var type := GSDamageType.make(AwWeaponIds.DAMAGE_DART, "Dart")
	type.armour_share = 0.5
	type.armour_wear = 1.0
	type.falloff_start = 30.0
	type.falloff_end = 70.0
	type.falloff_floor = 0.6
	# A dart cannot hurt the person who fired it. Nothing in the pack reflects one, and
	# a non-zero self scale here would only ever fire on a bug.
	type.self_scale = 0.0
	return type


## Explosions: the launcher, the rocket, both grenades.
# hot-script: rules runs once at load or setup: built when weapons, art or parts load. Per-tick work here: WRITE IT IN RUST.
static func blast() -> GSDamageType:
	var type := GSDamageType.make(AwWeaponIds.DAMAGE_BLAST, "Blast")
	type.armour_share = 0.75
	type.armour_wear = 1.5
	# [b]Hit groups off.[/b] A splash sphere touches whatever hitbox is nearest, and a
	# grenade at somebody's feet landing a headshot because the sphere reached a head
	# box first is damage nobody can explain and nobody can play around.
	type.uses_hit_groups = false
	# Half damage to yourself, which is the number every game with rocket jumping has
	# arrived at independently: enough that the jump costs something, not so much that
	# the mobility is unusable.
	type.self_scale = 0.5
	type.knockback_per_point = 0.35
	return type


## Melee. Armour barely helps and there is no falloff: it already has the shortest range, so distance is not charged twice.
# hot-script: rules runs once at load or setup: built when weapons, art or parts load. Per-tick work here: WRITE IT IN RUST.
static func strike() -> GSDamageType:
	var type := GSDamageType.make(AwWeaponIds.DAMAGE_STRIKE, "Strike")
	type.armour_share = 0.15
	type.armour_wear = 0.5
	type.self_scale = 0.0
	return type


## The beam and the charge rifle: the dart's armour behaviour and no falloff, since the player cannot see a distance number
## and the beam already pays by having to be held on target.
# hot-script: rules runs once at load or setup: built when weapons, art or parts load. Per-tick work here: WRITE IT IN RUST.
static func energy() -> GSDamageType:
	var type := GSDamageType.make(AwWeaponIds.DAMAGE_ENERGY, "Energy")
	type.armour_share = 0.5
	type.armour_wear = 2.0
	type.self_scale = 0.0
	return type


## Fire: the incendiary's burning zone, a pulse every half second. Armour helps a little; no falloff or hit groups, since the
## flames burn whoever stands in them. Half to the thrower, as with a blast.
static func fire() -> GSDamageType:
	var type := GSDamageType.make(AwWeaponIds.DAMAGE_FIRE, "Fire")
	type.armour_share = 0.25
	type.armour_wear = 0.5
	type.uses_hit_groups = false
	type.self_scale = 0.5
	return type


## Every type, keyed by id, built once.
##
## What [method AwWeaponCatalogue.catalogue] takes, and what a game overrides an entry of.
static func table() -> Dictionary:  # hot-script: rules runs once at load or setup: built when weapons, art or parts load. Per-tick work here: WRITE IT IN RUST.
	return {
		AwWeaponIds.DAMAGE_DART: dart(),
		AwWeaponIds.DAMAGE_BLAST: blast(),
		AwWeaponIds.DAMAGE_STRIKE: strike(),
		AwWeaponIds.DAMAGE_ENERGY: energy(),
		AwWeaponIds.DAMAGE_FIRE: fire(),
	}


## Every type as a list, for gs-combat's manager, which registers them that way.
static func all() -> Array[GSDamageType]:
	return [dart(), blast(), strike(), energy(), fire()]


## One type out of a table, falling back to the pack's own when a game's table omits it. A warning, not a failure, so a game
## can adopt the pack one damage type at a time.
static func from(table_in: Dictionary, id: StringName) -> GSDamageType:
	var found: Variant = table_in.get(id, null)

	if found is GSDamageType:
		return found

	GSLog.warn(
		CHANNEL,
		"no damage type supplied for '%s'; using the pack's own" % String(id),
		{"supplied": table_in.keys().size()}
	)

	return table()[id]
