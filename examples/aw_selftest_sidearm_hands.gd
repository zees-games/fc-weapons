extends RefCounted

## The suite's sidearm hands section: the pistol and revolver carry a closed finger
## curl (their hand size stays the family's, see the hands check), and the revolver is drawn well under the view-scale limit. Reports through the suite's `_check`.

const HAND_MAX := 0.5
const REVOLVER_TALL_MAX := 0.25

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("sidearm hands: closed finger curl on the pistol and revolver, revolver drawn at most %.2f m tall" % REVOLVER_TALL_MAX)
	for role: StringName in [&"pistol", &"revolver"]:
		var row: Dictionary = AwWeaponArt.weapon_rows("")[role]
		var grip: Dictionary = row.get("hand_grip", {})
		var curl := float(grip.get("curl", 0.0))
		suite._check("%s: fingers curl %.0f degrees round the grip" % [role, curl], curl >= 45.0)
	var rrow: Dictionary = AwWeaponArt.weapon_rows("")[&"revolver"]
	var scene := load(str(rrow["model"])) as PackedScene
	var node := scene.instantiate() as Node3D
	var box := suite._aabb(node, Transform3D.IDENTITY) as AABB
	node.free()
	var tall := box.size.y * float((rrow["view"] as Dictionary).get("scale", 1.0))
	suite._check("revolver: drawn %.3f m tall at the hip, at most %.2f" % [tall, REVOLVER_TALL_MAX], tall <= REVOLVER_TALL_MAX)
	suite._end()
