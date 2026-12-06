extends RefCounted

## The long guns' drawn height at the hip, against each other; split out of aw_selftest.gd for file size.
## The sniper was drawn 0.140 m tall at the hip (0.80 of the median) and read as a thin stick beside the rest.

## Share of the long guns' median height a long gun may not fall under.
const LEAST_SHARE := 0.8


## [param drawn_tall] (art view scale times the model's height) at the ADS rules' default view scale, for a primary or
## heavy gun: a row with its own `ads.view_scale` is drawn that much larger at the hip too. Negative for any other tier.
static func at_default_scale(role: StringName, drawn_tall: float) -> float:
	var src: Dictionary = AwWeaponArt.WEAPONS.get(role, {})
	if not str(src.get("tier", "")) in ["primary", "heavy"]:
		return -1.0
	var base: float = AwAdsRules.SPECS["view_scale"]["default"]
	var ads: Dictionary = src.get("ads", {})
	return drawn_tall * float(ads.get("view_scale", base)) / base


## One [label, passed] pair per long gun in [param tall] (role -> [method at_default_scale]; negatives are skipped).
static func verdicts(tall: Dictionary[StringName, float]) -> Array[Array]:
	var heights: Array[float] = []
	for role: StringName in tall:
		if tall[role] >= 0.0:
			heights.append(tall[role])
	heights.sort()
	var median: float = heights[heights.size() / 2] if not heights.is_empty() else 0.0
	var out: Array[Array] = []
	for role: StringName in tall:
		if tall[role] >= 0.0:
			out.append(["%s: drawn %.3f m tall at the hip at the default ADS view scale, at least %.1f of the long guns' median %.3f" % [role, tall[role], LEAST_SHARE, median],
				tall[role] >= LEAST_SHARE * median])
	return out
