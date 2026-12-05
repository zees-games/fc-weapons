extends RefCounted

## How [AwViewArms] holds a weapon with the rigged arm ([AwRiggedArm]): the hand's size against a rifle's, its frame on
## what it holds and the fingers' openness. No `class_name`: [AwViewArms] preloads it by path.

const Glove := preload("aw_glove_mesh.gd")

## The rigged arm's scale against the file (a 0.52 m arm and a 0.19 m hand): the weapons are
## drawn at about half size and the hand must not be a giant's beside them.
const RIGGED_SCALE := 1.0
## The smallest a rigged hand is drawn against a rifle's, however thin what it holds (see [method hand_size]).
const RIGGED_MIN_SIZE := 0.9
## How far a trigger hand's frame turns from the gun's rear toward the shoulder (0 = straight along the gun).
const GRIP_WRIST_TURN := 0.15
## What an empty hand closes on: small enough that every joint folds to its limit, a real fist.
const FIST_RADIUS := 0.004
## The fingers' openness by what is held: a ball is held open, an empty fist is shut.
const OPEN_BY_POSE := {&"thrown": 0.1, &"fists": 0.0}


## The hand's size against a rifle's for a grip of [param grip_radius] (0 = unknown, a rifle's).
## [b]The rigged fingers wrap whatever radius they hold[/b], so a thin handle does not shrink the hand the way it shrinks a
## glove: at the glove's 0.6 a knife's fist was 60 percent of a rifle's at the end of a full-length forearm.
static func hand_size(grip_radius: float) -> float:
	return clampf(grip_radius / Glove.GRIP_RADIUS, RIGGED_MIN_SIZE, 1.2) if grip_radius > 0.0 else 1.0


## Poses [param arm] from [param shoulder] to [param hand] in the glove's frame (Y along [param axis], Z the way the
## forearm leaves, mirrored for the left), so both styles hold a weapon in the same place. [param rear] is a gun's
## rear, which a trigger hand lies along; [param offset] is the arms' nudge.
static func pose(
	arm: Node3D, shoulder: Vector3, hand: Vector3, axis: Vector3, mirror: bool, size: float,
	square: bool, radius: float, open: float, offset: Vector3, rear: Vector3 = Vector3.ZERO
) -> void:
	var rigged := arm as AwRiggedArm
	if rigged == null:
		return
	var y := axis.normalized() if axis.length() > 0.001 else Vector3.UP
	var toward := shoulder - hand
	if toward.length() < 0.001:
		toward = Vector3.BACK
	var z := toward - y * toward.dot(y)
	var back := rear - y * rear.dot(y)
	if back.length() > 0.3:
		# The wrist bends to the shoulder; the palm stays on the grip's back, turned a little to the shoulder's side.
		z = back.normalized().slerp(z.normalized(), GRIP_WRIST_TURN) if z.length() > 0.001 else back
	if z.length() < 0.001:
		z = y.cross(Vector3.RIGHT)
	z = z.normalized()
	var x := y.cross(z)
	if square:
		shoulder = hand + z * toward.length()
		shoulder.z = minf(shoulder.z, -0.09)
	if mirror:
		x = -x
	rigged.pose_arm(
		Basis(x, y, z), hand + offset, shoulder + offset, radius, RIGGED_SCALE * size,
		open, -1.0 if mirror else 1.0
	)
