extends RefCounted

## No weapon may resolve to a stand-in; split out of aw_selftest.gd for file size.
## A missing pack model used to fall back silently: the sniper (tagged heavy) drew the vendored low-poly launcher.


## One [label, passed] pair per check: nothing fell back, and the sniper draws its own model.
static func verdicts() -> Array[Array]:
	AwArtDress.fallbacks.clear()
	var stood := AwPackSource.stand_in_art(AwSpawnProvider.weapon_defs(), AwSpawnProvider)
	var out: Array[Array] = []
	out.append(["no weapon art fell back to a stand-in: %s" % str(AwArtDress.fallbacks), AwArtDress.fallbacks.is_empty()])
	var sniper_art: AwWeaponVisual = null
	for a: AwWeaponVisual in stood:
		if str(a.id).ends_with("sniper"):
			sniper_art = a
	var own: bool = sniper_art != null and not sniper_art.model_path.begins_with("res://assets/low-poly-guns/") and sniper_art.model_path.contains("sniper")
	out.append(["the sniper draws its own model, not the vendored low-poly guns (%s)" % (sniper_art.model_path if sniper_art else "no row"), own])
	# A model in a late addon group the web shell is still streaming is not a fallback yet: the table is rebuilt once it is mounted.
	var missing := {"model": "res://addons/fc_weapons/assets/models/__late_group_probe__.glb"}
	var art := AwWeaponVisual.new()
	art.id = &"__late_probe__"
	var was: Variant = ProjectSettings.get_setting(AwModelCache.LATE_PENDING, false)
	ProjectSettings.set_setting(AwModelCache.LATE_PENDING, true)
	AwArtDress.apply(art, missing)
	var quiet_while_pending := not AwArtDress.fallbacks.has("__late_probe__")
	ProjectSettings.set_setting(AwModelCache.LATE_PENDING, false)
	AwArtDress.apply(art, missing)
	var loud_after := AwArtDress.fallbacks.has("__late_probe__")
	ProjectSettings.set_setting(AwModelCache.LATE_PENDING, was)
	AwArtDress.fallbacks.erase("__late_probe__")
	out.append(["a model missing while late groups stream is not a fallback, and is one once they are mounted", quiet_while_pending and loud_after])
	return out
