extends RefCounted

## The suite's posed bounds section: the wall probe boxes a skinned mesh round its posed bones, not its bind pose. The
## rigged arm reaches away from its bind pose, so a wall over the forearm was missed, the wall-free pass stayed off and
## the knife's arm vanished for a frame in a real match. Reports through the suite's `_begin`, `_check` and `_end`.

## Where the stand-in's second bone is posed, the skeleton's space: well outside the 0.1 m bind-pose box.
const POSED := Vector3(0.0, -0.2, -0.6)

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("the wall probe boxes a skinned arm as it is posed")
	var root := Node3D.new()
	root.position = Vector3(1.0, 2.0, 3.0)
	suite.add_child(root)
	var skeleton := Skeleton3D.new()
	root.add_child(skeleton)
	var upper := skeleton.add_bone("upper_arm")
	var fore := skeleton.add_bone("forearm")
	skeleton.set_bone_parent(fore, upper)
	skeleton.set_bone_rest(fore, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.05)))
	skeleton.reset_bone_poses()
	skeleton.set_bone_pose_position(fore, POSED)
	var skinned := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3.ONE * 0.1
	skinned.mesh = shape
	var skin := Skin.new()
	skin.add_named_bind("upper_arm", Transform3D.IDENTITY)
	skin.add_named_bind("forearm", Transform3D.IDENTITY)
	skinned.skin = skin
	skeleton.add_child(skinned)
	skinned.skeleton = skinned.get_path_to(skeleton)
	var plain := MeshInstance3D.new()
	plain.mesh = shape
	root.add_child(plain)

	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(fore).origin
	var bind_box := skinned.global_transform * skinned.get_aabb()
	var posed := AwViewModel.posed_bounds(skinned)
	suite._check("the stand-in's bind-pose box misses its posed forearm (%s)" % hand, not bind_box.grow(0.01).has_point(hand))
	suite._check("the probe's box holds the posed forearm with its skin (%s in %s)" % [hand, posed],
		posed.has_point(hand) and posed.grow(-AwViewModel.SKIN_PAD + 0.005).has_point(hand))
	suite._check("an unskinned part keeps its own box", AwViewModel.posed_bounds(plain).is_equal_approx(plain.global_transform * plain.get_aabb()))
	suite._check("the walk's cached skeleton boxes the same as a lookup, and an unskinned part has none",
		AwViewModel.skeleton_of(skinned) == skeleton and AwViewModel.posed_bounds(skinned, skeleton).is_equal_approx(posed)
		and AwViewModel.skeleton_of(plain) == null)
	root.queue_free()
	suite._end()
