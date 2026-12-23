extends RefCounted


## The highest vertex under `node`, in its frame.
static func vertex(node: Node3D) -> Vector3:
	var best := Vector3(0.0, -INF, 0.0)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var at := mi.transform
		var up := mi.get_parent()
		while up != node and up is Node3D:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		for v: Vector3 in mi.mesh.get_faces():
			var p := at * v
			if p.y > best.y:
				best = p
	return best
