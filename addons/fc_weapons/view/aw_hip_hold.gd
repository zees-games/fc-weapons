extends RefCounted

## The hip hold a view model draws a weapon at under the ADS rules: its size, its place, and the turn that
## points the barrel at the screen's centre. By path, like the iron sight: no global name for a helper.


## A copy of [param art] at [param rules]' size and place (the table's own is never changed); [param depth] is the
## view model's own Z, the lens's pull-in, and [param fov] the hands' lens (vertical degrees) it is drawn at. Null rules keep the
## art's size but still turn the barrel and fit its place by the default hip place.
static func sized(art: AwWeaponVisual, rules: AwAdsRules, depth: float, fov: float = FIT_FOV) -> AwWeaponVisual:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"hip_hold", art, rules, depth, fov, false)


## Where [param art]'s firing hand closes, in the model's own space: its grip socket, else the point
## `AwHandReach.measure` takes from the model's [param box] (a share along and up the bounds).
static func hand_point(art: AwWeaponVisual, box: AABB) -> Vector3:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"hip_hand", art, box)


## The lens a hip place is fitted under when the caller names none: the one the poses were first written at; 16:9.
const FIT_FOV := 90.0


## [param p] (the hands' space, metres) on a 0..1 screen (y down) through a [param fov]-degree hands lens with the view model at Z
## [param depth]; a point at or behind the eye is held 2 cm in front of it.
static func screen_point(p: Vector3, fov: float = FIT_FOV, depth: float = 0.0) -> Vector2:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"hip_screen", p, fov, depth)
