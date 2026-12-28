extends RefCounted
## Swings a belt gun's feed cover open for its reload; the row's `reload.cover` names its material, hinge line and opening.
## Off its seat the cover is a node of its own and the body (and the stock split off it, aw_ads_stock.gd) are copies without
## it; seated, the gun draws exactly the meshes it came with.

const ReloadNative := preload("aw_reload_native.gd")
const AdsStock := preload("aw_ads_stock.gd")
const NATIVE := &"GSSimFeedCover"
## The cover's own node, the optic's mount, and where it stands with the cover shut (gs-sim's `feed_cover.rs` names them).
const NODE_NAME := "feed_cover"
const OPTIC := "socket_optic"
const OPTIC_REST := &"aw_optic_rest"


## How far open the cover is (0 shut, 1 open) at [param f] of the reload [param seq]: up with the hand through `cover_open`,
## held through the belt, down through `slap`. 0 for a reload without those phases.
static func share_at(seq: RefCounted, f: float) -> float:
	var reload := seq as ReloadNative
	return reload.frame(f)[ReloadNative.COVER] if reload != null else 0.0


## Takes the cover of [param weapon] off its seat, a node of its own named by [param row] (`material`): the library swings it
## about the row's `hinge` and carries the optic from [constant OPTIC_REST].
# native-twin: GSSimFeedCover.lift
static func lift(weapon: Node3D, row: Dictionary) -> void:
	if ClassDB.class_exists(NATIVE):
		ClassDB.class_call_static(NATIVE, &"lift", weapon, row)


## Puts the cover of [param weapon] back.
# native-twin: GSSimFeedCover.seat
static func seat(weapon: Node3D) -> void:
	if ClassDB.class_exists(NATIVE):
		ClassDB.class_call_static(NATIVE, &"seat", weapon)


## Takes the cover off the gun [param view] holds (the row's `cover`), gs-sim's [code]GSSimFeedCover[/code].
# native-twin: GSSimFeedCover.lift_of
static func lift_of(view: Object) -> void:
	if ClassDB.class_exists(NATIVE):
		ClassDB.class_call_static(NATIVE, &"lift_of", view)


## Seats the cover of the gun [param view] holds.
# native-twin: GSSimFeedCover.seat_of
static func seat_of(view: Object) -> void:
	if ClassDB.class_exists(NATIVE):
		ClassDB.class_call_static(NATIVE, &"seat_of", view)


## The angle in degrees the cover of [param weapon] stands open at (0 seated).
# native-twin: GSSimFeedCover.opened
static func opened(weapon: Node3D) -> float:
	return float(ClassDB.class_call_static(NATIVE, &"opened", weapon)) if ClassDB.class_exists(NATIVE) else 0.0
