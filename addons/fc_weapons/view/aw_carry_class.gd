extends RefCounted

## The carry class a weapon is held as, split out of [AwWorldModel]. By path, like the hip hold: no global name for a helper.


## The carry class (gs-player-char's `GSHumanoidCarry.CLASSES`) [param art] is held as: from its pose, and for a
## long gun from its sound class (the pack's own, else the one a host gave [AwWeaponSound] for a prefixed or another
## pack's id); null for a knife or a grenade, which the clip's arms hold.
static func of(art: AwWeaponVisual) -> Variant:
	if art == null:
		return null
	match art.pose:
		&"pistol":
			return &"pistol"
		&"melee", &"thrown":
			return null
	var sound: StringName = AwWeaponPack.SOUND_CLASSES.get(art.id, &"")
	if sound == &"":
		sound = AwWeaponSound.class_for(art.id, &"")
	# A sniper is a heavy-tier gun (it brings the wall tier) but is shouldered, not held at the hip like a launcher; so is a
	# stocked grenade launcher, shouldered like a shotgun: held as a tube at the shoulder it floated by the head in one hand, the
	# other at the belt (FC judge, grenade launcher carry).
	# A rocket launcher is shouldered, a minigun held at the hip: its own class (gs-player-char 112; an older one reads it as
	# "heavy"), so a game can give it a shoulder stance. As "heavy" it hung one-handed at the thigh, bell to the floor (FC judge, launcher D1).
	# The quad's four-tube box stays a hip-held "heavy": shouldered, its support palm sat 9 cm off its fore end.
	if sound == &"launcher" and not String(art.id).ends_with("quad_launcher"):
		return &"launcher"
	if art.pose == &"heavy" and sound not in [&"sniper", &"marksman", &"rail", &"grenade"]:
		return &"heavy"
	match sound:
		&"grenade":
			return &"shotgun"
		&"shotgun", &"autoshot":
			return &"shotgun"
		&"sniper", &"marksman", &"rail":
			return &"sniper"
		&"smg", &"mpistol":
			return &"smg"
		&"minigun", &"launcher":
			return &"heavy"
	return &"rifle"
