extends Node3D

## Headless suite for the third-person reload: a real humanoid figure holds every weapon, the replicated reload flag
## goes on, and the gun plays its own first-person sequence (the hand leaves its grip point, the magazine or the parts
## move), then comes back as it was when the flag goes off.
## Run: godot --headless --path . res://examples/aw_selftest_world_reload.tscn

const SpawnProvider := preload("res://addons/fc_weapons/spawn_provider.gd")
const ReloadSequence := preload("res://addons/fc_weapons/view/aw_reload_sequence.gd")
const STEP := 1.0 / 60.0
const SETTLE := 20
## The hand or the magazine travels at least this far in a sequence, metres.
const MOVED := 0.04

var _checks := 0
var _failures := 0
var _styles := {}


func _ready() -> void:
	print("fc-weapons third-person reload self-test")
	AwAttachmentPack.register_art()
	AwWeaponPose.breathing = false
	if not ClassDB.class_exists(&"GSSimWorldReload"):
		_check("the library brings GSSimWorldReload", false)
	else:
		AwPackSource.register(&"aw_selftest_world_reload", SpawnProvider, Callable(AwSpawnProvider, &"weapon_defs"))
		var ids: Array = Array(AwWeaponCatalogue.shared().ids())
		ids.sort()
		for id: StringName in ids:
			await _play(id)
		AwPackSource.unregister(&"aw_selftest_world_reload")
		for style: StringName in [&"magazine", &"pistol", &"revolver", &"tube", &"bolt", &"belt"]:
			_check("a %s gun was played (%d)" % [style, _styles.get(style, 0)], _styles.get(style, 0) > 0)
	print("%d checks, %d failures, styles %s" % [_checks, _failures, _styles])
	get_tree().quit(1 if _failures > 0 else 0)


func _check(what: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL " + what)


func _play(id: StringName) -> void:
	var def: GSWeaponDef = AwWeaponCatalogue.shared().get_def(id)
	if def == null or def.reload_ticks <= 0:
		return
	var art := AwWeaponArtTable.get_art(id)
	var fig := GSHumanoidFigure.new()
	add_child(fig)
	fig.build(GSHumanoidLook.stock(1), 1.8)
	fig.set_hold(GSHumanoidFigure.Hold.GUN)
	var held := AwWorldModel.new()
	held._own_tick = true
	held.attach_to(fig)
	held.equip(art)
	held.set_ticking(false)
	held.set_process(false)
	for _i in SETTLE:
		held.advance(STEP)
		fig.animate(0.0, STEP)
		await get_tree().process_frame

	var style := ReloadSequence.style_of(art)
	var plain := style == &"generic" or held._carries_round() or not held._support_local.is_finite()
	var grip := fig.support_point
	var mag: Node3D = held._mag
	var mag_rest := mag.transform if mag != null else Transform3D.IDENTITY
	var held_nodes := held._holder.get_child_count()
	held.on_reloading(true)
	if plain:
		_styles[&"plain"] = _styles.get(&"plain", 0) + 1
		_check("%s: keeps the plain reload" % id, held.sequence_share() < 0.0)
	else:
		_styles[style] = _styles.get(style, 0) + 1
		_check("%s (%s): its sequence starts" % [id, style], held.sequence_share() >= 0.0)
	if held.sequence_share() >= 0.0:
		var driver: Node = held._seq_driver
		await get_tree().process_frame
		driver.set_process(false)
		# The library plays the real reload time; the plain path's cycle is capped at 6 s.
		var period := maxf(float(def.reload_ticks) / float(def.authored_tick_rate if def.authored_tick_rate > 0 else AwWeaponCatalogue.TICK_RATE), 0.4)
		var frames := ceili(period / STEP * 0.95)
		var hand := 0.0
		var magazine := 0.0
		var parts := 0
		for _i in frames:
			held.advance(STEP)
			driver.core.call(&"step", STEP)
			fig.animate(0.0, STEP)
			hand = maxf(hand, fig.support_point.distance_to(grip))
			if mag != null:
				magazine = maxf(magazine, mag.position.distance_to(mag_rest.origin))
			var shown := 0
			for part in held._seq_parts:
				shown += 1 if part.visible else 0
			parts = maxi(parts, shown)
		var share := held.sequence_share()
		_check("%s (%s): the sequence advances (%.2f)" % [id, style, share], def.reload_per_round or share > 0.8)
		_check("%s (%s): hand %.0f cm, magazine %.0f cm, %d parts" % [id, style, hand * 100.0, magazine * 100.0, parts],
			hand >= MOVED or magazine >= MOVED or parts > 0)
		driver.set_process(true)
	held.on_reloading(false)
	await get_tree().process_frame
	# The gun's plain reload dip eases out over 0.2 s, and the hand rides the gun until it has.
	for _i in SETTLE:
		held.advance(STEP)
		fig.animate(0.0, STEP)
	_check("%s: the reload closes" % id, held.sequence_share() < 0.0 and held._seq_parts.is_empty())
	if not plain:
		_check("%s: magazine seated again" % id, mag == null or mag.transform.is_equal_approx(mag_rest))
		_check("%s: no parts left (%d, %d before)" % [id, held._holder.get_child_count(), held_nodes],
			held._holder.get_child_count() <= held_nodes)
		_check("%s: hand back on the gun (%.1f cm)" % [id, fig.support_point.distance_to(grip) * 100.0],
			fig.support_point.distance_to(grip) < 0.02 if grip.is_finite() else not fig.support_point.is_finite())
	fig.free()
