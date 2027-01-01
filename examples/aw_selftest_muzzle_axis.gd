extends RefCounted

## Every gun's muzzle axis points along the aim line at the hip, measured on the drawn view model (not on the hold code):
## the bore from its drawn muzzle runs forward, turns in toward the view axis and passes through it ahead. A gun turned
## outward, pitched off or rolled into a sideways bore fails by name. Reports through the suite's `_check`.

## The most the bore may pass beside the view axis, as an angle seen from the muzzle, degrees (the minigun draws 1.3).
const MISS_MAX := 1.5
## The steepest a bore is turned against the view axis, degrees (the pistol, converged on 3 m, draws 27).
const TOE_MAX := 30.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("hip muzzle axis on the aim line")
	var rules := AwAdsRules.new()
	for d: GSWeaponDef in AwWeaponPack.weapons({}, "", false):
		if d.params.has("ads"):
			rules.set_def_row(d.id, d.params["ads"])
	var camera := Camera3D.new()
	camera.fov = 75.0
	suite.add_child(camera)
	var off: Array[String] = []
	var steep: Array[String] = []
	var measured := 0
	var guns := 0
	for role: StringName in AwWeaponArt.WEAPONS:
		var row := AwWeaponArt.row_of(role)
		if str(row.get("motion", "")) != "gun":
			continue
		guns += 1
		var view := AwViewModel.new()
		view.show_arms = false
		view.ads_rules = rules
		camera.add_child(view)
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, row)
		view.equip(art)
		for _i in 80:
			view._frame.frame(view, 0.02)
		var to_camera := camera.global_transform.affine_inverse()
		var muzzle: Vector3 = to_camera * view.muzzle_transform().origin
		var bore: Vector3 = (to_camera.basis * view._holder.global_transform.basis * Vector3(0, 0, -1)).normalized()
		# The bore line's closest approach to the view axis, `along` metres down the bore from the muzzle.
		var across := Vector2(bore.x, bore.y)
		var along := -Vector2(muzzle.x, muzzle.y).dot(across) / maxf(across.length_squared(), 1e-12)
		var miss := Vector2(muzzle.x, muzzle.y) + across * along
		var miss_deg := rad_to_deg(atan2(miss.length(), maxf(along, 0.001)))
		var toe := rad_to_deg(acos(clampf(-bore.z, -1.0, 1.0)))
		measured += 1 if muzzle.z < 0.0 else 0
		if along <= 0.0 or miss_deg > MISS_MAX:
			off.append("%s %.2f deg off, crossing %.1f m down the bore" % [role, miss_deg, along])
		if toe > TOE_MAX:
			steep.append("%s %.1f" % [role, toe])
		view.free()
	camera.free()
	suite._check("every gun's muzzle axis crosses the aim line ahead of the muzzle, within %.1f deg (%d of %d guns; off: %s)" % [MISS_MAX, measured, guns, ", ".join(off)], guns > 0 and measured == guns and off.is_empty())
	suite._check("no gun's muzzle axis is turned more than %.0f deg from the view axis (%s)" % [TOE_MAX, ", ".join(steep)], guns > 0 and steep.is_empty())
	suite._end()
