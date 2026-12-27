extends RefCounted

## The hand spans of every model (IronSight.spans: bare faces and one TriangleMesh) equal the per-triangle
## ray tests (IronSight.span) they replaced, which cost 60-400 ms a weapon of GDScript at load.

const IronSight := preload("res://addons/gs_weapon/view/gs_weapon_iron_sight.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("hand spans, fast against reference")
	var holder := Node3D.new()
	suite.add_child(holder)
	var worst := 0.0
	var compared := 0
	var mismatched := PackedStringArray()
	var ref_usec := 0
	var fast_usec := 0
	var all := AwWeaponArt.weapon_rows("")
	var models := {}
	for role: StringName in all:
		var path := str((all[role] as Dictionary)["model"])
		# Stand-in rows repeat a model; each is compared once.
		var scene := load(path) as PackedScene
		if scene == null or models.has(path):
			continue
		models[path] = true
		var model := scene.instantiate() as Node3D
		holder.add_child(model)
		var forward := Vector3(0, 0, -1)
		var fractions := [0.62, 0.30]
		var t0 := Time.get_ticks_usec()
		var tris := IronSight.triangles_of(model, holder)
		var want: Array = []
		for fraction: float in fractions:
			want.append(IronSight.span(model, holder, forward, fraction, tris))
		var t1 := Time.get_ticks_usec()
		var got := IronSight.spans(IronSight.faces_of(model, holder), forward, fractions)
		var t2 := Time.get_ticks_usec()
		ref_usec += t1 - t0
		fast_usec += t2 - t1
		for k in fractions.size():
			var a: Dictionary = want[k]
			var b: Dictionary = got[k]
			compared += 1
			if a.is_empty() != b.is_empty():
				mismatched.append("%s[%d] empty %s vs %s" % [role, k, a.is_empty(), b.is_empty()])
				continue
			for key in a:
				var d := absf(float(a[key]) - float(b[key]))
				worst = maxf(worst, d)
				if d > 0.0001:
					mismatched.append("%s[%d].%s %f vs %f" % [role, k, key, a[key], b[key]])
		holder.remove_child(model)
		model.free()
	holder.queue_free()
	print("  spans: %d compared, worst difference %.7f m, reference %d ms, fast %d ms" % [compared, worst, ref_usec / 1000, fast_usec / 1000])
	suite._check("hand spans: %d compared, none differs (%s)" % [compared, ", ".join(mismatched)], compared > 20 and mismatched.is_empty())
	suite._end()
