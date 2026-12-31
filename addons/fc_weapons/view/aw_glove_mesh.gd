extends RefCounted

## The built gloved hand, the sleeve stretch and the flat material of [AwViewArms]. No `class_name`: it preloads this by path.

## The radius of the cylinder a fist closes round.
const GRIP_RADIUS := 0.017


## A gloved fist closed round a cylinder of [constant GRIP_RADIUS] along +Y, forearm leaving along +Z.
## Twelve merged boxes in the world's blocky style: no model to license, one draw.
static func mesh() -> ArrayMesh:
	return GSSimRigHooks.glove_mesh()


## Stretches a unit cylinder (height 1 along Y, radius 0.5) between [param from] and [param to].
static func tube(node: Node3D, from: Vector3, to: Vector3, width: float) -> void:
	var along := to - from
	var length := along.length()
	if length < 0.001:
		node.visible = false
		return
	node.visible = true
	var y := along / length
	var side := y.cross(Vector3.BACK)
	if side.length() < 0.01:
		side = y.cross(Vector3.RIGHT)
	side = side.normalized()
	var depth := side.cross(y).normalized()
	# The cylinder's top (+Y, the wider end) at the shoulder.
	node.transform = Transform3D(Basis(side * width, y * length, depth * width), (from + to) * 0.5)


static func flat(colour: Color, roughness: float) -> StandardMaterial3D:
	return GSSimRigHooks.glove_flat(colour, roughness)


