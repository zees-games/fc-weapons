extends RefCounted

## Slims the rigged arm's sleeve to a forearm's proportions in code (no new asset): the file's fat cone reads as a pole twice
## the fist's width. A bone scale cannot (uniform grows the length, non-uniform shears with the wrist), so sleeve vertices move
## toward the bone line, [constant UPPER] to [constant WRIST]; glove and cuff stay. Once per source mesh, shared by both arms.

const UPPER := 0.6
## The upper arm's factor where it meets the elbow.
const UPPER_ELBOW := 0.7
## The forearm's factors at the elbow and the wrist as drawn: divided by [code]AwRiggedArm.FOREARM_SCALE[/code]
## here, so the forearm is 9 cm across at the elbow and 7 cm at the wrist whatever that scale is.
const ELBOW := 0.71
const WRIST := 0.85
const SLEEVE := "Sleeve"

static var _cache := {}


## Puts the slim mesh on every skinned mesh under [param root] that has a sleeve surface.
## [param fore_scale] is the forearm bone's pose scale.
static func apply(root: Node, skeleton: Skeleton3D, fore_scale: float) -> void:
	GSSimRigHooks.arm_slim(root, skeleton, fore_scale)


## The slimmed copy of [param mesh] (cached by source and scale); the source itself when its bones are not found.
static func slim(mesh: ArrayMesh, skin: Skin, skeleton: Skeleton3D, fore_scale: float) -> ArrayMesh:
	return GSSimRigHooks.slim_mesh(mesh, skin, skeleton, fore_scale)


## Moves each vertex toward its nearest point on shoulder [param a] - elbow [param b] - wrist [param c],
## and turns its normal the way that radial squeeze turns a surface.
static func _slim_arrays(arrays: Array, a: Vector3, b: Vector3, c: Vector3, fore_scale: float) -> void:
	GSSimRigHooks.slim_verts(arrays, a, b, c, fore_scale)


## A bone's rest position in the mesh's own space (from the skin's bind pose); NAN when it is not bound.
static func _bone_at(skin: Skin, skeleton: Skeleton3D, bone_name: String) -> Vector3:
	return GSSimRigHooks.slim_bone(skin, skeleton, bone_name)


