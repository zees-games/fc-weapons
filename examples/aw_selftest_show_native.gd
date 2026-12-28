extends RefCounted

## The rig's presentation tick with gs-sim's weapon_show against the plain one: two first-person rigs run the same
## commands (idle, shots, a reload, switches, a reset, a gun drawn anew) and their view models must hold the same
## numbers after every tick, while the native one is told far less often. Reports through the suite's `_begin`, `_end`.

const SECTION := "a resting weapon's presentation is skipped, not changed"
const CLASS := &"GSSimWeaponShow"
const TICKS := 900


## A view model that keeps what it was last told.
class ToldView extends AwViewModel:
	var told: Dictionary[StringName, Variant] = {}
	var calls := 0

	func on_deploy(fraction: float, per_tick: float = 0.0) -> void:
		calls += 1
		told[&"deploy"] = Vector2(fraction, per_tick)
		super(fraction, per_tick)

	func on_reload(fraction: float, per_tick: float = 0.0, rounds: int = -1) -> void:
		told[&"reload"] = Vector3(fraction, per_tick, rounds)
		super(fraction, per_tick, rounds)

	func on_charge(fraction: float, strain: float = 0.0) -> void:
		told[&"charge"] = Vector2(fraction, strain)
		super(fraction, strain)

	func set_spent(spent: bool) -> void:
		told[&"spent"] = spent
		super(spent)


var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(CLASS):
		return
	suite._begin(SECTION)
	var was := AwWeaponRig.native_show
	AwPackSource.register(&"aw_show_native", AwSpawnProvider, Callable(AwSpawnProvider, &"weapon_defs"))
	var cat := GSWeaponCatalogue.new()
	for def: GSWeaponDef in AwWeaponPack.weapons(AwWeaponDamage.table(), AwSpawnProvider.id_prefix):
		cat.add(def)
	var camera := Camera3D.new()
	suite.add_child(camera)
	var rigs: Array[AwWeaponRig] = []
	var views: Array[ToldView] = []
	for i: int in 2:
		var view := ToldView.new()
		camera.add_child(view)
		views.append(view)
		var rig := AwWeaponRig.new()
		rig.catalogue = cat
		rig.role = AwWeaponRig.Role.LOCAL
		rig.view_model_ref = null
		rig.world_model_ref = null
		suite.add_child(rig)
		suite._check("rig %d sets up" % i, rig.setup().ok)
		rig._view = view
		# The catalogue's own ids: they carry the pack's prefix, which give_everything's do not.
		for id: StringName in cat.ids():
			var _given := rig.give(id)
		rigs.append(rig)
	var apart := ""
	var slots := rigs[0].arsenal.slots()
	suite._check("both rigs carry the same weapons (%d slots)" % slots.size(),
		slots.size() >= 3 and slots == rigs[1].arsenal.slots())
	var seen: Dictionary[String, bool] = {}
	for tick: int in TICKS if not slots.is_empty() else 0:
		var cmd := GSWeaponCommand.new()
		cmd.slot = slots[(tick / 300) % slots.size()] if tick % 300 < 2 else 0
		if tick % 300 > 120 and tick % 300 < 180 and tick % 12 < 3:
			cmd.buttons = GSWeaponCommand.BUTTON_ATTACK
		elif tick % 300 == 190:
			cmd.buttons = GSWeaponCommand.BUTTON_RELOAD
		for i: int in 2:
			AwWeaponRig.native_show = i == 1
			var ctx := GSWeaponContext.new()
			ctx.tick = tick
			rigs[i].simulate_tick(cmd, tick, ctx)
			if tick % 300 == 285:
				rigs[i].on_reset()
		seen[str(views[0].told)] = true
		if apart == "" and (views[0].told != views[1].told or views[0]._shot_rounds != views[1]._shot_rounds
				or rigs[0].charge_shown != rigs[1].charge_shown):
			apart = "tick %d: %s against %s" % [tick, views[0].told, views[1].told]
	AwWeaponRig.native_show = was
	suite._check("the view model holds the same numbers after each of %d ticks %s" % [TICKS, apart], apart == "")
	suite._check("the run moved the numbers (%d different sets)" % seen.size(), seen.size() > 20)
	suite._check("the native rig told its model less (%d against %d)" % [views[1].calls, views[0].calls],
		views[1].calls < views[0].calls * 0.7)
	for rig: AwWeaponRig in rigs:
		rig._view = null
		rig.queue_free()
	camera.queue_free()
	AwPackSource.unregister(&"aw_show_native")
	suite._end()
	preload("aw_selftest_reticle_ray.gd").new(suite).run()
