extends RefCounted

## The suite's revolver kick section: the judge saw the revolver's flash but no recoil at 6 degrees and the default 2 degree floor
## (real match 2026-12-11). Reports through the suite's `_check`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	var magnum := AwWeaponPack.weapons({}, "", false).filter(func(d: GSWeaponDef) -> bool: return d.id == &"revolver")[0] as GSWeaponDef
	suite._check("a revolver shot kicks visibly: climb 10+, floor 5+, a third of it on the camera",
		float(magnum.params.get(&"view_kick_pitch", 0.0)) >= 10.0 and float(magnum.params.get(&"view_kick_min", 0.0)) >= 5.0
		and float(magnum.params.get(&"view_camera_share", 0.0)) >= 0.35)
