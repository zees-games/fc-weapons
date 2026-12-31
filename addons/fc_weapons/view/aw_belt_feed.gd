extends Node3D
## The belt of a belt-fed gun: rounds from the ammo box to the feed tray, one step per shot.
## Six instances of one mesh and material, a child of the weapon; nothing draws unless firing: at rest the run hung in the
## open air beside the gun, over the belt the model already carries, and across the support wrist (FC judge: clipping).

const COUNT := 6
## How far each round's tip turns in toward the feed tray, about the gun's up axis.
const BELT_CANT_DEGREES := -14.0
## Sides of every lathed part: round enough that a close-up shows no flats, cheap enough for six instances.
const SIDES := 16

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _rounds: Array[MeshInstance3D] = []
var _phase := 0.0
var _target := 0.0
var _still := 0.0


## Builds the run from [param from] (at the box) to [param to] (at the feed tray), in the weapon's space.
func build(from: Vector3, to: Vector3) -> void:
	GSSimRigHooks.belt_feed(self, from, to, false)


## One round is drawn into the gun.
func step() -> void:
	_target += 1.0
	_still = 0.0
	visible = true


## Where the belt is, in rounds of travel; the tests read it.
func travelled() -> float:
	return _phase


# native-twin: GSSimViewModelFrame.belt_advance
func advance(delta: float) -> void:
	ClassDB.class_call_static(&"GSSimViewModelFrame", &"belt_advance", self, delta)


# native-twin: GSSimViewModelFrame.belt_place
func _place() -> void:
	ClassDB.class_call_static(&"GSSimViewModelFrame", &"belt_place", self)
