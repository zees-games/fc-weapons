@tool
extends "aw_world_model_awake.gd"

## AwWorldModel's reload round, split out for file size: a launcher's watcher sees the support hand take a round from the
## belt, carry it to the mouth it loads by and push it in. The hand and the round share one point on every frame.

const RoundParts := preload("aw_reload_parts.gd")

const Tubes := preload("aw_reload_tubes.gd")

## The share of the cycle a gun that takes one round has it pushed in by, and of a round's own share it is on its line behind
## the bore by. GSSimWorldRound has the rest of the path.
const ROUND_TO := 0.7
const ROUND_LINED := 0.55
## Where each part is held, metres up its own +Y from its base: its middle.
const ROUND_HELD_ROCKET := 0.2
const ROUND_HELD_GRENADE := 0.045

## Carries the round: the support hand's path, the round in it and the drum, one call a frame.
static var _carrier: Object = GSNativeHooks.make(&"GSSimWorldRound", "others see a launcher reloaded with no round")

## The knuckle the round is held by on [member _knuckle_of], found by the library.
var _knuckle_of: Skeleton3D = null
var _knuckle := -1
var _round: Node3D = null
var _round_art: AwWeaponVisual = null
var _round_part := &""
var _round_size := 1.0
## The round's own length and how far up it the hand holds it (metres), and the mouths it goes in by, in the gun's space.
var _round_long := Tubes.GRENADE_LONG
var _round_held_at := ROUND_HELD_GRENADE
var _round_mouths := PackedVector3Array()
## How many rounds a reload shows: one to each tube or chamber (a watcher is not sent the count).
var _rounds := 1
## The drum of a gun whose row names one, turned a chamber a round as in the hands' own view, and its rest.
var _round_drum: Node3D = null
var _round_drum_rest := Transform3D.IDENTITY
## The round in a muzzle loader's tube. A watcher is not sent the ammunition, so it is what they saw: loaded when drawn, empty
## from the shot, loaded again once the reload has pushed the next one in.
var _seated: Node3D = null
var _seated_in := true


## Builds the round in the tube's mouth, on the holder and never under the weapon (a spare is reused).
func _build_seated(art: AwWeaponVisual) -> void:
	GSSimRigHooks.seated_rocket(self, art)


## Where round [param i] goes into this gun, in the world: the bore's end for a muzzle loader, else the row's own mouth of that tube.
func round_mouth(i: int = 0) -> Vector3:
	return _carrier.call(&"mouth", self, i) if _carrier != null else muzzle_transform().origin  # perf-lint: allow dynamic_call one native call does the whole step


## Which round is in hand at [param f] and how far through its own share it is ([method _round_hand]); x -1 before the first.
func _round_share(f: float) -> Vector2:
	return _carrier.call(&"share", _rounds, f) if _carrier != null else Vector2(-1.0, 0.0)  # perf-lint: allow dynamic_call one native call does the whole step


## The support hand's point [param f] of the way through the cycle: fore-end, then for each round the belt, up under its line, onto
## the line, straight in along the bore; then the fore-end.
func _round_hand(f: float) -> Vector3:
	return _carrier.call(&"hand", self, f) if _carrier != null else Vector3.ZERO  # perf-lint: allow dynamic_call one native call does the whole step
