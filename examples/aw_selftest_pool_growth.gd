extends RefCounted

## The shared quad pool does not grow without end: it is as big as the most effects in the air at once, trims back to that after a
## burst, and another shooter's wall marks are bounded per shooter (63 of them at 32 each held two thousand quads, the soak's
## 1.4k to 1.8k FxPool nodes and 150 to 350 MB of render buffers). Reports through the suite's `_check`, inside the fx section.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run(pool: AwFxPool, hand: Node3D) -> void:
	# The pool on its own: bursts of 30 in the air, a trim between them.
	var quads := AwSharedMeshPool.new()
	hand.add_child(quads)
	quads.floor_count = 10
	var mesh := QuadMesh.new()
	var sizes: Array[int] = []
	for _wave in 5:
		var held: Array[MeshInstance3D] = []
		for _i in 30:
			held.append(quads.acquire(mesh, Transform3D.IDENTITY))
		for m in held:
			quads.release(m)
		var freed_busy := quads.trim()
		sizes.append(quads.built())
		suite._check("a burst's quads are kept until the next trim, then it settles at the burst's size (%d freed)" % freed_busy,
			freed_busy == 0 and quads.built() == 30)
	var settled := quads.trim()
	suite._check("a quiet window frees the idle quads down to the prewarmed floor (%d freed, %d left)" % [settled, quads.built()],
		settled == 20 and quads.built() == 10 and quads.idle() == 10)
	suite._check("five bursts of the same size never grew the pool", sizes.all(func(n: int) -> bool: return n == 30))
	quads.free()

	# Another shooter's wall marks: bounded by cl_shotfx_remote_marks, the local gun's by MAX_MARKS.
	var rules := AwShotFx.rules
	var theirs := AwShotFx.new()
	theirs.layered_shots = false
	var mine := AwShotFx.new()
	mine.layered_shots = false
	mine.first_person = true
	hand.add_child(theirs)
	var wall := StaticBody3D.new()  # a mark stays only on what does not move
	hand.add_child(wall)
	hand.add_child(mine)
	for i in 40:
		theirs.play_impact(Vector3(i, 1, 0), Vector3.UP, wall)
		mine.play_impact(Vector3(i, 1, 0), Vector3.UP, wall)
	suite._check("another shooter keeps at most cl_shotfx_remote_marks marks (%d)" % theirs.mark_count(),
		theirs.mark_count() == rules.remote_marks and rules.remote_marks > 0)
	suite._check("the local gun keeps MAX_MARKS (%d)" % mine.mark_count(), mine.mark_count() == AwShotFx.MAX_MARKS)
	var all_marks := rules.remote_marks
	rules.remote_marks = 0
	theirs.play_impact(Vector3(99, 1, 0), Vector3.UP, wall)
	suite._check("cl_shotfx_remote_marks 0 lifts the limit to MAX_MARKS", theirs.rules.mark_cap(theirs.first_person, AwShotFx.MAX_MARKS) == AwShotFx.MAX_MARKS)
	rules.remote_marks = all_marks

	# Waves of shooters marking walls and leaving: the shot crowd stays at one wave's nodes.
	var counts: Array[int] = []
	for _wave in 4:
		var crowd: Array[AwShotFx] = []
		for _s in 6:
			var shooter := AwShotFx.new()
			shooter.layered_shots = false
			hand.add_child(shooter)
			for i in 20:
				shooter.play_impact(Vector3(i, 1, 0), Vector3.UP, wall)
			crowd.append(shooter)
		counts.append(pool._shot_crowd.get_child_count() if pool._shot_crowd != null else 0)
		for shooter in crowd:
			hand.remove_child(shooter)
			shooter.free()
	suite._check("waves of six shooters marking walls leave the shot crowd at the first wave's nodes (%s)" % str(counts),
		counts.size() == 4 and counts[1] == counts[0] and counts[2] == counts[0] and counts[3] == counts[0])
	theirs.free()
	mine.free()
