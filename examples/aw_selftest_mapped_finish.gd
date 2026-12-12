extends RefCounted

## The suite's mapped-finish section: a model whose material the finish does not know by name but which carries its own
## metal map (the revolver, the service pistol, the grenade launcher's body) is drawn in first person with its metallic
## factor no higher than the finish's bare metal. Left at the import's 1.0 the revolver's bright map clipped to white
## chrome in the sun and the launcher's dark one mirrored the sky as flat navy (FC judge, 2026-12-12). Reports through
## the suite's `_begin`, `_check` and `_end`.

const MODELS := ["revolver", "pistol_ph", "grenade_launcher"]
## The view model's default bare-metal factor (aw_view_model_materials.gd, finish_metal).
const METAL := 0.4

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("mapped finish: a model's own metal map is not drawn as a mirror")
	var worst := 0.0
	var worst_at := ""
	var mapped := 0
	for model in MODELS:
		var scene := load("res://addons/fc_weapons/assets/models/%s.glb" % model) as PackedScene
		if scene == null:
			continue
		var root := scene.instantiate()
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if source == null or source.metallic_texture == null or AwWeaponFinish.kind_of(source.resource_name) != &"":
					continue
				mapped += 1
				var drawn := source.duplicate() as BaseMaterial3D
				AwWeaponFinish.apply(drawn, METAL, 0.38, 0.6, 0.85, 1.4)
				if drawn.metallic > worst:
					worst = drawn.metallic
					worst_at = "%s/%s" % [model, source.resource_name]
		root.free()
	suite._check("each of the three models has a mapped material, and none is drawn above bare metal's %.2f (%d mapped, worst %.2f %s)"
			% [METAL, mapped, worst, worst_at], mapped >= 3 and worst <= METAL + 0.001)
	suite._end()
