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
	view.free()
