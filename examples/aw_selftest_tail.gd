extends RefCounted

## The suite's last sections (throw, lens, equip cache, sight slices, bake), run in this order at the end of
## aw_selftest.gd's _ready; split out so _ready stays within the function size gate.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	preload("aw_selftest_throw.gd").new(suite).run()
	preload("aw_selftest_anim_clips.gd").new(suite).run()
	preload("aw_selftest_lens.gd").new(suite).run()
	await preload("aw_selftest_equip_cache.gd").new(suite).run()
	preload("aw_selftest_model_spares.gd").new(suite).run()
	await preload("aw_selftest_trace_ray.gd").new(suite).run()
	var slices := preload("aw_selftest_sight_slices.gd").new(suite)
	slices.run()
	slices.front()
	slices.posed()
	slices.refit()
	preload("aw_selftest_sight_plug.gd").new(suite).run()
	preload("aw_selftest_face_extent.gd").new(suite).run()
	preload("aw_selftest_sight_job.gd").new(suite).run()
	preload("aw_selftest_mag_carve.gd").new(suite).run()
	preload("aw_selftest_cycle.gd").new(suite).run()
	preload("aw_selftest_bake.gd").new(suite).run()
	preload("aw_selftest_ads_respawn.gd").new(suite).run()
	preload("aw_selftest_ads_respawn.gd").new(suite).lens_order()
	preload("aw_selftest_ads_respawn.gd").new(suite).menu_change()
	preload("aw_selftest_ads_respawn.gd").new(suite).rigs()
	preload("aw_selftest_ads_respawn.gd").new(suite).sprinting()
