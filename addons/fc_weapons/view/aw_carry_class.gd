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
	# A sniper and a stocked grenade launcher are heavy-tier but shouldered; held as a tube they float by the head.
	# A rocket launcher is shouldered and a minigun hip-held: its own class (gs-player-char 112, older reads "heavy"), so a game
	# can give it a shoulder stance. The quad's four-tube box stays "heavy": shouldered, its support palm sits 9 cm off.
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
