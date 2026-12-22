extends RefCounted

## The carry class a weapon is held as, split out of [AwWorldModel]. By path, like the hip hold: no global name for a helper.


## The carry class (gs-player-char's `GSHumanoidCarry.CLASSES`) [param art] is held as: from its pose, and for a
## long gun from its sound class (the pack's own, else the one a host gave [AwWeaponSound] for a prefixed or another
## pack's id); null for a knife or a grenade, which the clip's arms hold.
static func of(art: AwWeaponVisual) -> Variant:
	if art == null:
		return null
	if art.pose in [&"melee", &"thrown"]:
		return null
	var sound: StringName = AwWeaponPack.SOUND_CLASSES.get(art.id, &"")
	if sound == &"":
		sound = AwWeaponSound.class_for(art.id, &"")
	# A machine pistol has a front grip: at a sidearm's arm's length the left hand cannot reach it.
	if art.pose == &"pistol" and sound != &"mpistol":
		return &"pistol"
	# Each launcher rides the shoulder: at the hip a rocket launcher hung bell to the floor and the quad's box ran
	# through the body. A sniper and a stocked grenade launcher are heavy-tier guns that are shouldered like long guns.
	# A minigun alone is carried at the hip.
	if sound == &"launcher":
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
