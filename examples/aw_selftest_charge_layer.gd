extends RefCounted

## A held gun's charge ball is on the view model's layer like the gun: on the world layer the scope's lens camera
## drew it, enlarged, as a pale blue blob in the lower lens of the Rail Rifle (owner footage 2026-12-14).
## Split out of aw_selftest_fx.gd for file size; reports through the suite's `_check`, inside the section that calls it.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	var art := AwWeaponArtTable.rifle()
	art.id = &"charge_rifle"
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("").get(art.id, {}))
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	view.equip(art)
	view.on_charge(0.5)
	var ball := view.charge_fx()
	var want := 1 << (view.view_layer - 1)
	var meshes := 0
	var wrong := 0
	if ball != null:
		for node: Node in ball.find_children("*", "GeometryInstance3D", true, false):
			meshes += 1
			if (node as GeometryInstance3D).layers != want:
				wrong += 1
	suite._check("a held gun's charge ball is drawn on the view layer only (%d meshes, %d off it)" % [meshes, wrong],
		ball != null and meshes > 0 and wrong == 0)
	_baked_glass(view)
	_dark_scoped(view)
	view.free()
	_pull_unaimed()


## Charging through the scope, the ball's blue light lit the matte housing round the lens a bright steel-blue ring
## (owner footage 2026-12-14): a scoped view keeps the light off, and the hip view still has it.
func _dark_scoped(view: Node) -> void:
	var ball: Node = view.charge_fx()
	view.set("_aim_fraction", 1.0)
	view.on_charge(1.0)
	ball.advance(0.1)
	var scoped_lit: bool = ball.lit()
	var scoped: bool = view.is_scoped()
	view.set("_aim_fraction", 0.0)
	ball.advance(0.1)
	suite._check("a charging Rail Rifle's light is off through the scope and on at the hip (lit scoped %s, lit at hip %s, scoped %s)"
		% [scoped_lit, ball.lit(), scoped], scoped and not scoped_lit and ball.lit())
	view.on_charge(0.0)


## The charge draw pulled the gun 6 cm toward the eye even fully aimed, so a scope's tube grew to fill the screen:
## aimed, a full charge leaves the gun where it was; at the hip it still draws back.
func _pull_unaimed() -> void:
	var pose := AwWeaponPose.make()
	pose.set_aim(1.0)
	var rest := pose.offset(false).origin
	pose.set_charge(1.0)
	var aimed := pose.offset(false).origin.distance_to(rest)
	pose.set_aim(0.0)
	var hip_rest := pose.offset(false).origin
	pose.set_charge(0.0)
	var hip := pose.offset(false).origin.distance_to(hip_rest)
	suite._check("a full charge moves an aimed gun nowhere and draws a hip gun back (aimed %.4f m, hip %.4f m)" % [aimed, hip],
		aimed < 0.0005 and hip > 0.01)


## The Rail Rifle's model is one mesh whose scope glass is a translucent steel-blue surface ("Glass") inside the housing:
## scoped, the housing's open eye end looked down that glass, a light-blue ring round the overlay's lens (a second scope,
## owner footage 2026-12-14). The style's `baked_glass` names it, and the view model must draw it nowhere.
func _baked_glass(view: Node) -> void:
	var names: Array = AwWeaponArt.weapon_rows("").get(&"charge_rifle", {}).get("view", {}).get("scope", {}).get("baked_glass", ["Glass"])
	var found := 0
	var shown := 0
	for node: Node in view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var own := mi.mesh.surface_get_material(i)
			if own == null or not names.has(own.resource_name):
				continue
			found += 1
			var active := mi.get_active_material(i) as BaseMaterial3D
			var hidden := active != null and active.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and active.albedo_color.a <= 0.0
			if mi.is_visible_in_tree() and not hidden:
				shown += 1
	suite._check("the Rail Rifle's baked scope glass is not drawn under its housing (%d surfaces, %d shown)" % [found, shown],
		found > 0 and shown == 0)
