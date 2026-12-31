extends RefCounted

## Spare remote-hand models: stocked ahead, taken fresh and parentless, topped up one a frame, freed with the
## model cache, and used by an AwWorldModel equip without charging the frame's budget. Reports through the
## suite's `_begin`, `_check` and `_end`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("spare remote-hand models")
	var rows := AwWeaponArt.weapon_rows("")
	var path := str((rows[rows.keys()[0]] as Dictionary)["model"])
	AwModelSpares.clear()
	AwModelSpares.enabled = true
	AwModelSpares.depth = 1
	suite._check("nothing waits at first", AwModelSpares.count(path) == 0 and AwModelSpares.take(path) == null)
	suite._check("stock builds one", AwModelSpares.stock(path) and AwModelSpares.count(path) == 1 and AwModelSpares.has(path))
	suite._check("stock does not build past the wanted count", not AwModelSpares.stock(path) and AwModelSpares.count(path) == 1)
	var spare := AwModelSpares.take(path)
	suite._check("take hands over a parentless node and empties the shelf",
		spare != null and spare.get_parent() == null and AwModelSpares.count(path) == 0)
	if spare != null:
		spare.free()
	suite._check("the take marked the path wanted, so pump refills it", _pump() and AwModelSpares.count(path) == 1)
	suite._check("and only once a frame", not _pump())
	AwModelSpares.enabled = false
	suite._check("off, take gives null and has is false", AwModelSpares.take(path) == null and not AwModelSpares.has(path))
	AwModelSpares.enabled = true
	AwModelCache.clear()
	suite._check("clearing the model cache frees the spares", AwModelSpares.total() == 0)
	suite._end()


func _pump() -> bool:
	return ClassDB.class_call_static(&"GSSimModelSpares", &"pump", AwModelSpares)
