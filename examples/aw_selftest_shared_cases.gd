extends RefCounted

## Ejected cases of a crowd are borrowed from the pool's shared quads while they fly and given back, never kept per shooter
## (63 remote shooters held ten each: about 630 nodes built inside the figure hitches).
## Split out of aw_selftest_fx.gd for file size; reports through the suite's `_check`, inside the section that calls it.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run(pool: AwFxPool, hand: Node3D) -> void:
	var meshes: GSFxMeshPool = pool.get_node("SharedMeshes")
	var cases_a := AwShotFx.new()
	var cases_b := AwShotFx.new()
	for shooter: AwShotFx in [cases_a, cases_b]:
		shooter.layered_shots = false
		hand.add_child(shooter)
	var port := Transform3D(Basis.IDENTITY, Vector3(0, 1, 0))
	var idle_before := meshes.idle()
	var nodes_before := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	cases_a.play_eject(port, &"rifle")
	cases_b.play_eject(port, &"rifle")
	suite._check("two remote shooters' first cases build no node (prewarmed shells)",
		cases_a.shell_count() == 1 and cases_b.shell_count() == 1
		and int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) == nodes_before
		and meshes.idle() == idle_before - 2)
	for _i in 120:
		cases_a.advance(1.0 / 60.0)
		cases_b.advance(1.0 / 60.0)
	suite._check("a landed case goes back to the shared pool, not a per-shooter one",
		cases_a.shell_count() == 0 and (cases_a.get("_shell_pool") as Array).is_empty()
		and meshes.idle() == idle_before)
	cases_a.play_eject(port, &"rifle")
	cases_a.free()
	suite._check("a freed shooter gives its case in flight back", meshes.idle() == idle_before and cases_b.shell_count() == 0)
	suite._check("the prewarm built the shells ahead (%d quads)" % pool.shared_mesh_count(),
		pool.shared_mesh_count() >= pool.shared_meshes + pool.shared_shells)
