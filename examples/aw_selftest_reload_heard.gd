extends RefCounted

## The suite's remote-reload section: somebody else's reload is heard from their gun on the shooter's cues, stops with
## the reload, and the player's own world model stays quiet (its view model voices it).

var suite: Node
var _streams: Array = []


func _init(of: Node) -> void:
	suite = of


func run() -> void:
	suite._begin("somebody else's reload is heard from their gun")
	AwWeaponCatalogue.add_source(&"aw_selftest_heard", Callable(AwSpawnProvider, &"weapon_defs"))
	var rifle := _reload(&"aw_rifle", true)
	suite._check("a watcher's rifle reload plays its cues (%d sounds)" % rifle.size(), rifle.size() >= 3 and _distinct(rifle) >= 3)
	suite._check("the player's own gun model stays quiet", _reload(&"aw_rifle", false).is_empty())
	var shells := _reload(&"aw_shotgun", true).size()
	suite._check("a by-the-round reload is heard shell by shell (%d)" % shells, shells >= 3)
	var cut := _reload(&"aw_rifle", true, 0.3)
	suite._check("a cancelled reload goes quiet (%d of %d sounds)" % [cut.size(), rifle.size()], cut.size() < rifle.size())

	var gun := AwWorldModel.new()
	suite.add_child(gun)
	var source := Source.new()
	var _seen := AwWeaponNet.apply(source, gun, 0)
	suite._check("AwWeaponNet.apply voices the watched gun's reload", gun.get(&"reload_heard") == true)
	source.free()
	gun.free()
	AwWeaponCatalogue.remove_source(&"aw_selftest_heard")
	suite._end()


## The sounds [param id]'s reload makes over six seconds, the reload cancelled after [param cancel_at] of them.
func _reload(id: StringName, heard: bool, cancel_at: float = INF) -> Array:
	var gun := AwWorldModel.new()
	suite.add_child(gun)
	var _drawn: GSResult = gun.equip(suite._dressed(id))
	gun.set(&"reload_heard", heard)
	_streams = []
	var fx: AwShotFx = gun.call(&"_shot_fx")
	var _connected := fx.heard.connect(_keep)
	gun.on_reloading(true)
	var clock := 0.0
	while clock < 6.0:
		clock += 0.05
		if clock >= cancel_at:
			gun.on_reloading(false)
		for child in gun.get_children():
			if child != fx and child.has_method(&"begin") and child.is_processing():
				AwShotFx._frame.reload(child, 0.05)
	fx.heard.disconnect(_keep)
	gun.free()
	return _streams


func _keep(stream: AudioStream) -> void:
	_streams.append(stream)


func _distinct(streams: Array) -> int:
	var seen := {}
	for stream in streams:
		seen[stream] = true
	return seen.size()


class Source extends Object:
	var net_fire_seq := 0
	var net_fire_kind := 0
	var net_switching := false
	var net_reloading := false
