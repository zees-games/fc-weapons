class_name AwWeaponDamage
extends RefCounted

## The five damage types this pack's weapons produce, built in code.
##
## [b]Built once and shared, not built per weapon.[/b] A [GSDamageType] is a document
## describing a rule — how armour behaves, whether hit groups apply, what falloff looks
## like — and twenty-seven weapons that each build their own copy of "dart" are
## twenty-seven places for that rule to drift. [method table] builds them once and every
## weapon in [AwWeaponCatalogue] takes a reference.
##
## [b]A game may replace any of them.[/b] Hand [method AwWeaponCatalogue.catalogue] your own
## table and the pack's weapons take yours; the ids in [AwWeaponIds] are the whole
## contract. That is the seam a game uses to make armour worth more, to turn falloff
## off for an FC mode, or to add a resistance its own characters have.

const CHANNEL := "aw.damage"


## Foam darts. What seventeen of the eighteen blasters send down range.
##
## [b]Falloff exists and the floor is high.[/b] Starting at 30 m and ending at 70 m
## punishes cross-map plinking, and a floor of 0.6 means a long shot is worth taking and
## is not worth spamming. A floor of zero would be the same weapon with a hard range
## limit nobody can see, which players read as the gun being broken.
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


## Melee.
##
## [b]Armour barely helps and there is no falloff[/b], because a melee weapon already
## has the shortest range in the game and taking damage off it for distance would be
## charging it twice for the same weakness.
static func strike() -> GSDamageType:
	var type := GSDamageType.make(AwWeaponIds.DAMAGE_STRIKE, "Strike")
	type.armour_share = 0.15
	type.armour_wear = 0.5
	type.self_scale = 0.0
	return type


## The beam and the charge rifle.
##
## Shares the dart's armour behaviour and has no falloff at all: a beam that weakened
## with distance would be a beam whose damage depends on a number the player cannot see,
## and the beam's whole cost is already that it has to be held on a target.
static func energy() -> GSDamageType:
	var type := GSDamageType.make(AwWeaponIds.DAMAGE_ENERGY, "Energy")
	type.armour_share = 0.5
	type.armour_wear = 2.0
	type.self_scale = 0.0
	return type


## Fire: the incendiary's burning zone, a pulse every half second.
##
## [b]Armour helps a little, nothing falls off with distance and no hit group applies[/b]: the flames stand where
## they are and burn whoever is in them, so a headshot or a range would be a rule nobody can see. Half to the thrower,
## as with a blast, so standing in your own fire costs something.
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
static func table() -> Dictionary:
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


## One type out of a table, falling back to the pack's own when a game's table omits it.
##
## [b]A missing type is a warning rather than a failure.[/b] A game that supplies three
## of the four has made a mistake worth hearing about, and refusing to build the
## catalogue over it would mean a game cannot adopt the pack one damage type at a time.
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
