extends RefCounted

## The aim-in holds the same sight picture after a map change: a view model freed and built again (the player's next life), after other
## weapons were drawn and put away, aims the gun where a fresh process does. Reports through the suite's `_begin`, `_check` and `_end`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func _art(id: StringName) -> AwWeaponVisual:
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[id])
	return art


## The gun's transform in the camera's space at full aim, after the aim has settled.
func _aimed(id: StringName, others: Array[StringName], keep: Array, setting: float = 54.0, before: float = -1.0) -> Transform3D:
	var port := SubViewport.new()
	port.size = Vector2i(1280, 540)
	suite.add_child(port)
	var camera := Camera3D.new()
	camera.fov = 75.0
	port.add_child(camera)
	var view := AwViewModel.new()
	view.show_arms = false
	camera.add_child(view)
	if before > 0.0:
		view.set_hands_fov_at_4_3(before)
		view.equip(_art(id))
		view.aim(true)
		for _i in 10:
			view._frame.frame(view, 0.02)
		view.aim(false)
	view.set_hands_fov_at_4_3(setting)
	for other in others:
		view.equip(_art(other))
		view.aim(true)
		for _i in 10:
			view._frame.frame(view, 0.02)
		view.aim(false)
	view.equip(_art(id))
	view.aim(true)
	for _i in 80:
		view._frame.frame(view, 0.02)
	var seen: Transform3D = camera.global_transform.affine_inverse() * view._holder.global_transform
	keep.append(port)
	return seen


func _same(a: Transform3D, b: Transform3D) -> float:
	return maxf((a.origin - b.origin).length(), (a.basis.x - b.basis.x).length() + (a.basis.y - b.basis.y).length() + (a.basis.z - b.basis.z).length())


## Forgets what the process measured, as a fresh start does.
func _forget() -> void:
	preload("res://addons/fc_weapons/view/aw_own_sight.gd")._cache.clear()
	preload("res://addons/fc_weapons/view/aw_sight_fit.gd")._lines.clear()


## The sight a weapon is first measured under must not decide where it aims under another lens: built under the menu's other
## viewmodel fields of view first, a gun aims where it does when it is the first built.
func lens_order() -> void:
	suite._begin("ADS: the first measure under another lens leaves the aim alone")
	var ports: Array = []
	var none: Array[StringName] = []
	for id in [&"smg", &"rifle", &"pistol", &"lmg", &"sniper"]:
		for first in [90.0, 40.0]:
			_forget()
			var fresh := _aimed(id, none, ports, 54.0)
			_forget()
			_aimed(id, none, ports, first)
			var after := _aimed(id, none, ports, 54.0)
			var d := _same(fresh, after)
			print("ads lens order %s first %.0f: %.5f" % [id, first, d])
			suite._check("%s: built under %.0f first, it aims as when built alone (%.5f)" % [id, first, d], d < 0.001)
	for port: Node in ports:
		port.queue_free()
	suite._end()


func run() -> void:
	suite._begin("ADS after a respawn: the gun aims where a fresh start aims it")
	var ports: Array = []
	var none: Array[StringName] = []
	for id in [&"smg", &"rifle", &"pistol", &"lmg"]:
		var fresh := _aimed(id, none, ports)
		var again := _aimed(id, none, ports)
		var churned := _aimed(id, [&"rifle", &"sniper", &"lmg", &"smg", &"pistol"] as Array[StringName], ports)
		var d_again := _same(fresh, again)
		var d_churn := _same(fresh, churned)
		print("ads respawn %s: rebuilt %.5f, after other weapons %.5f" % [id, d_again, d_churn])
		suite._check("%s: a rebuilt view aims as the first did (%.5f)" % [id, d_again], d_again < 0.001)
		suite._check("%s: after other weapons it aims as the first did (%.5f)" % [id, d_churn], d_churn < 0.001)
	for port: Node in ports:
		port.queue_free()
	suite._end()


## The viewmodel_fov setting changed in the menu mid-life: the gun equipped next aims as one built at the new setting.
func menu_change() -> void:
	suite._begin("ADS: a viewmodel fov changed in the menu is aimed as built at it")
	var ports: Array = []
	var none: Array[StringName] = []
	for id in [&"smg", &"rifle", &"pistol", &"lmg", &"sniper"]:
		for before in [90.0, 40.0]:
			var fresh := _aimed(id, none, ports, 54.0)
			var changed := _aimed(id, none, ports, 54.0, before)
			var d := _same(fresh, changed)
			print("ads menu change %s from %.0f: %.5f" % [id, before, d])
			suite._check("%s: set from %.0f to 54 and equipped again, it aims as built at 54 (%.5f)" % [id, before, d], d < 0.001)
	for port: Node in ports:
		port.queue_free()
	suite._end()


## A 2.3:1 window, the viewmodel fov raised the way an ultra-wide player sets it, and the game's other rigs alive beside the player's.
## One rig at a time: a spare that prewarms (built under the default lens, handing its build on), a kill-view rig that drew other
## guns, the rules replaced for the next map. The gun the player aims next is where a fresh view at that setting aims it.
func rigs() -> void:
	suite._begin("ADS: an ultra-wide window with the prewarm spare, a kill rig and new map rules aims as a fresh view")
	var keep: Array = []
	for id in [&"smg", &"rifle", &"pistol", &"lmg", &"sniper"]:
		for setting in [54.0, 90.0, 110.0]:
			var fresh := _wide(id, setting, "", keep)
			for mode in ["spare", "kill", "rules"]:
				var d := _same(fresh, _wide(id, setting, mode, keep))
				print("ads rigs %s setting %.0f %s: %.5f" % [id, setting, mode, d])
				suite._check("%s at %.0f, ultra-wide with the %s: as a fresh view (%.5f)" % [id, setting, mode, d], d < 0.001)
	for port: Node in keep:
		port.queue_free()
	suite._end()


## Sprint may stay held while aiming: the sprint carry turns and lowers a hip gun, and none of it shows at the sight.
func sprinting() -> void:
	suite._begin("ADS: aiming while sprinting holds the gun where aiming holds it")
	var keep: Array = []
	for id in [&"smg", &"rifle", &"pistol", &"lmg", &"sniper"]:
		for aimed in [true, false]:
			var walking := _carried(id, aimed, false, keep)
			var sprinted := _carried(id, aimed, true, keep)
			var d := _same(walking, sprinted)
			print("ads sprint %s aimed %s: %.5f" % [id, aimed, d])
			if aimed:
				suite._check("%s: sprinting at the sight moves the gun nowhere (%.5f)" % [id, d], d < 0.001)
			else:
				suite._check("%s: sprinting at the hip still carries the gun (%.5f)" % [id, d], d > 0.05)
	for port: Node in keep:
		port.queue_free()
	suite._end()


## The gun in the camera's space after standing with the sprint flag as given.
func _carried(id: StringName, aimed: bool, sprint: bool, keep: Array) -> Transform3D:
	var port := SubViewport.new()
	suite.add_child(port)
	var camera := Camera3D.new()
	camera.fov = 75.0
	port.add_child(camera)
	var view := AwViewModel.new()
	view.show_arms = false
	camera.add_child(view)
	view.equip(_art(id))
	view.aim(aimed)
	view.set_sprinting(sprint)
	for _i in 80:
		view._frame.frame(view, 0.02)
	keep.append(port)
	return camera.global_transform.affine_inverse() * view._holder.global_transform


func _wide(id: StringName, setting: float, mode: String, keep: Array) -> Transform3D:
	var port := SubViewport.new()
	port.size = Vector2i(2560, 1080)
	suite.add_child(port)
	var camera := Camera3D.new()
	camera.fov = 75.0
	port.add_child(camera)
	var view := AwViewModel.new()
	view.show_arms = false
	view.ads_rules = AwAdsRules.new()
	camera.add_child(view)
	view.set_hands_fov_at_4_3(setting)
	var art := _art(id)
	if mode == "spare":
		var spare := AwViewModel.new()
		spare.visible = false
		camera.add_child(spare)
		spare.prewarm(art)
	elif mode == "kill":
		var kill := AwViewModel.new()
		kill.show_arms = false
		camera.add_child(kill)
		kill.set_hands_fov_at_4_3(setting)
		kill.equip(_art(&"rifle"))
		kill.equip(art)
	elif mode == "rules":
		view.equip(_art(&"pistol"))
		view.ads_rules = AwAdsRules.new()
	view.equip(art)
	view.aim(true)
	for _i in 80:
		view._frame.frame(view, 0.02)
	var seen: Transform3D = camera.global_transform.affine_inverse() * view._holder.global_transform
	keep.append(port)
	return seen
