class_name AwHandsFrame
extends RefCounted

## The frame [signal AwViewModel.hands_reached] hands its points in: the drawn weapon scaled about the eye down to
## life size, so a game's own life-size arms reach the drawn grip. The view lens and view_scale draw the weapon
## metres away and several times its size; a point scaled about the eye lands on the same pixel, so the hands still cover it.


## The weapon's drawn size over its size in a hand: the holder's scale across the view over the art's [member AwWeaponVisual.world_scale].
static func life_scale(to_holder: Transform3D, art: AwWeaponVisual) -> float:
	var across := to_holder.basis.x.length()
	var world := 1.0
	if art != null:
		world = art.hands_life if art.hands_life > 0.0 else art.world_scale
	if world <= 0.0:
		world = 1.0
	return maxf(across / world, 0.001)
