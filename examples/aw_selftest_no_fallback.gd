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
	return out
