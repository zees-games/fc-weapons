extends "aw_selftest_grenades.gd"

## Idle-path parity helpers of the self-test (simulate_idle and the native idle batch); split out of aw_selftest_fx.gd for file size.


## simulate_idle after would_idle leaves the rig and the weapon's state where simulate_tick(cmd, tick, null) does.
func _idle_parity(r2: AwWeaponRig, cat: GSWeaponCatalogue, cmd: GSWeaponCommand) -> void:
	var r3 := AwWeaponRig.new()
	r3.catalogue = cat
	add_child(r3)
	var same := r3.setup().ok and r2.arsenal.current() != null
	if same:
		r3.give_everything()
		r3.arsenal.equip(r2.arsenal.current_slot())
		for tick in range(10, 20):
			var a := r2.simulate_tick(cmd, tick, null)
			var b := r3.simulate_idle(cmd, tick) if r3.would_idle(cmd) else null
			same = same and b != null and a.used == b.used and a.kind == b.kind and a.refusal == b.refusal \
				and r2.arsenal.current().behaviour.state == r3.arsenal.current().behaviour.state
	_check("simulate_idle after would_idle matches simulate_tick with no context", same)
	_aim_ramp(r3)
	r3.queue_free()


## Holding the aim button walks the rig's aim to 1 one tick at a time and leaves the tuning as it was.
func _aim_ramp(rig: AwWeaponRig) -> void:
	if not ClassDB.class_exists(&"GSSimRigTurn"):
		return
	rig.ads_rules = AwAdsRules.new()
	var aim := GSWeaponCommand.new()
	aim.buttons = rig.ads_button
	var tuning := rig.current_def().tuning as GSWeaponBallistics
	var before: Array = [tuning.spread, tuning.spread_aim, tuning.recoil_pitch] if tuning != null else []
	var last := 0.0
	var rising := before.size() == 3
	for tick in range(200, 200 + rig.tick_rate * 2):
		rig.simulate_tick(aim, tick, GSWeaponContext.new())
		rising = rising and rig.ads_progress() >= last
		last = rig.ads_progress()
	_check("holding aim raises the rig's aim to 1 and puts the tuning back", rising and last == 1.0
		and before == [tuning.spread, tuning.spread_aim, tuning.recoil_pitch])


## With nothing in hand, simulate_empty leaves the rig where simulate_tick with a context does, tick by tick over attack,
## aim, alt and slot presses (the rig fields and the outcome), then answers null once a weapon is given and switching.
func _empty_parity(cat: GSWeaponCatalogue) -> void:
	var rigs: Array[AwWeaponRig] = []
	var same := true
	for i in 2:
		var r := AwWeaponRig.new()
		r.catalogue = cat
		r.role = AwWeaponRig.Role.SERVER
		add_child(r)
		same = same and r.setup().ok and r.arsenal.current() == null
		rigs.append(r)
	var presses := [0, GSWeaponCommand.BUTTON_ATTACK, GSWeaponCommand.BUTTON_ATTACK, GSWeaponCommand.BUTTON_AIM | GSWeaponCommand.BUTTON_ATTACK,
		GSWeaponCommand.BUTTON_ALT, 0, GSWeaponCommand.BUTTON_ATTACK | GSWeaponCommand.BUTTON_RELOAD, 0]
	var took := 0
	for tick in range(10, 10 + presses.size() * 2):
		var cmd := GSWeaponCommand.new()
		cmd.buttons = presses[tick % presses.size()]
		cmd.slot = 2 if tick % 3 == 0 else 0
		var a := rigs[0].simulate_tick(cmd, tick, GSWeaponContext.new())
		var b := rigs[1].simulate_empty(cmd, tick) if same else null
		took += 1 if b != null else 0
		same = same and b != null and a.used == b.used and a.kind == b.kind and a.refusal == b.refusal \
			and _rig_fields(rigs[0]) == _rig_fields(rigs[1]) and rigs[0].arsenal.current() == null
	_check("simulate_empty with nothing in hand matches simulate_tick with a context (%d ticks)" % took, same and took == presses.size() * 2)
	var r := rigs[1]
	r.give_everything()
	var armed := r.arsenal.current() != null or r.arsenal.is_switching()
	_check("simulate_empty answers null once the hands hold or draw a weapon", armed and r.simulate_empty(GSWeaponCommand.new(), 40) == null)
	# Carried but holstered (nothing in hand, no switch): a slot press must draw, so simulate_tick takes it.
	r.arsenal.set(&"_current", 0)
	r.arsenal.set(&"_switch_done_tick", -1)
	r.arsenal.set(&"_holstering", false)
	var press := GSWeaponCommand.new()
	press.slot = r.arsenal.slots()[0]
	_check("simulate_empty answers null for a carrier holding nothing but carrying a weapon (a slot press draws)",
		r.arsenal.current() == null and not r.arsenal.is_switching() and r.simulate_empty(press, 42) == null)
	AwWeaponRig.empty_hands = false
	var off := rigs[0].simulate_empty(GSWeaponCommand.new(), 41) == null
	AwWeaponRig.empty_hands = true
	_check("empty_hands off: simulate_empty answers null", off)
	for x in rigs:
		x.queue_free()


## The rig's idle bookkeeping fields, for the parity runs.
func _rig_fields(r: AwWeaponRig) -> Array:
	var prev: GSWeaponCommand = r.get(&"_previous_command")
	var out := [r.get(&"_last_tick"), prev.slot if prev != null else -9, prev.buttons if prev != null else -9]
	for f in [&"_was_switching", &"_switch_started", &"_ads_move", &"_ads_progress", &"_aim_ticks", &"_charge_started", &"_trigger_down"]:
		out.append(r.get(f))
	return out


## On a server rig with an idle posture, one GSSimRigIdle.run leaves the rig, the outcome and the weapon's state where
## simulate_idle_row does, over moving and settled postures (skipped without that gs-sim class).
func _batch_parity(cat: GSWeaponCatalogue, slot: int) -> void:
	if not ClassDB.class_exists(&"GSSimRigIdle"):
		_check("skip: GSSimRigIdle missing", true)
		return
	var batch: Object = ClassDB.instantiate(&"GSSimRigIdle")
	var ctx := GSWeaponContext.new()
	var still := [false]
	var rigs: Array[AwWeaponRig] = []
	var same := true
	for i in 2:
		var r := AwWeaponRig.new()
		r.catalogue = cat
		r.role = AwWeaponRig.Role.SERVER
		add_child(r)
		same = same and r.setup().ok
		r.give_everything()
		r.arsenal.equip(slot)
		r.arsenal.idle_posture = func() -> GSWeaponContext: return ctx
		r.arsenal.idle_still = func() -> bool: return still[0]
		rigs.append(r)
	var cmd := GSWeaponCommand.new()
	var joined := 0
	for tick in range(10, 90):
		# Slot 0 (keep what is in hand) on some ticks, so the previous command is copied on the change.
		cmd.slot = 0 if tick % 13 < 4 else slot
		ctx.tick = tick
		ctx.speed = 0.0 if tick % 20 < 10 else 4.0 + tick % 3
		ctx.crouched = tick % 7 == 0
		still[0] = ctx.speed == 0.0
		var row := PackedFloat64Array([ctx.speed, 0.0, 1.0 if ctx.crouched else 0.0, 0.0, 0.0, 0.0, 0.0, tick, ctx.hurt_tick])
		var a := rigs[0].simulate_idle_row(cmd, tick, row, still[0])
		row.append(1.0 if still[0] else 0.0)
		var outs: Array = batch.call(&"run", [rigs[1]], [cmd], PackedInt64Array([tick]), PackedByteArray([0]), row, 10, GSWeaponBehaviour.idle_gate != 0)
		var b: GSWeaponOutcome = outs[0]
		if b == null:
			b = rigs[1].simulate_idle_row(cmd, tick, row.slice(0, 9), still[0])
		else:
			joined += 1
		same = same and a.used == b.used and a.kind == b.kind and a.refusal == b.refusal \
			and rigs[0].arsenal.current().behaviour.state == rigs[1].arsenal.current().behaviour.state \
			and rigs[0].arsenal.snapshot() == rigs[1].arsenal.snapshot() and _rig_fields(rigs[0]) == _rig_fields(rigs[1])
	_check("GSSimRigIdle.run matches simulate_idle_row on a server rig, rig fields too (%d of 80 ticks joined)" % joined, same and joined > 40)
	for r in rigs:
		r.queue_free()


## On a server rig, would_cool then simulate_cooling_row (or one GSSimRigIdle.run) leaves
## the outcome, the weapon's state, the arsenal's snapshot and the rig's fields where simulate_tick with the same posture
## does, over every carried weapon, a trigger held and let go, aimed now and then (skipped before gs-weapon API 59).
func _cool_parity(cat: GSWeaponCatalogue) -> void:
	if preload("res://addons/gs_weapon/gs_weapon_api.gd").LEVEL < 59:
		_check("skip: gs-weapon API 59 missing", true)
		_check("skip: gs-weapon API 59 missing", true)
		return
	_cool_parity_run(cat, false)
	if ClassDB.class_exists(&"GSSimRigIdle"):
		_cool_parity_run(cat, true)
	else:
		_check("skip: GSSimRigIdle missing", true)


func _cool_posture(tick: int) -> GSWeaponContext:
	var ctx := GSWeaponContext.new()
	ctx.tick = tick
	ctx.speed = 0.0 if tick % 23 < 9 else 3.0 + tick % 4
	ctx.crouched = tick % 11 == 0
	ctx.airborne = tick % 37 == 5
	return ctx


func _cool_parity_run(cat: GSWeaponCatalogue, batched: bool) -> void:
	var batch: Object = ClassDB.instantiate(&"GSSimRigIdle") if batched else null
	var rigs: Array[AwWeaponRig] = []
	var same := true
	for i in 2:
		var r := AwWeaponRig.new()
		r.catalogue = cat
		r.role = AwWeaponRig.Role.SERVER
		add_child(r)
		same = same and r.setup().ok
		r.give_everything()
		r.arsenal.idle_posture = func() -> GSWeaponContext: return _cool_posture(_cool_now[0])
		r.arsenal.idle_still = func() -> bool: return _cool_posture(_cool_now[0]).speed == 0.0
		rigs.append(r)
	var cooled := 0
	var detail := ""
	var tick := 10
	for slot in rigs[0].arsenal._slots.keys():
		for r in rigs:
			r.arsenal.equip(slot)
		for n in 160:
			tick += 1
			_cool_now[0] = tick
			var cmd := GSWeaponCommand.new()
			var phase := tick % 40
			cmd.buttons = GSWeaponCommand.BUTTON_ATTACK if phase < 30 else 0
			if phase >= 24 and phase < 27:
				cmd.buttons |= GSWeaponCommand.BUTTON_AIM
			var a := rigs[0].simulate_tick(cmd, tick, _cool_posture(tick))
			var post := _cool_posture(tick)
			var b: GSWeaponOutcome = null
			var asked := 1 if rigs[1].would_idle(cmd) else (2 if rigs[1].would_cool(cmd, tick, post.sprinting, post.sprint_blocks_fire) else 0)
			var lane := rigs[1].lane_for(cmd, tick, post.sprinting, post.sprint_blocks_fire, true)
			if lane != asked and same:
				detail = "lane_for %d, two asks %d, slot %d tick %d" % [lane, asked, slot, tick]
			same = same and lane == asked
			if rigs[1].would_cool(cmd, tick, post.sprinting, post.sprint_blocks_fire):
				cooled += 1
				var row := PackedFloat64Array([post.speed, 1.0 if post.airborne else 0.0, 1.0 if post.crouched else 0.0, 0.0, 0.0, 0.0, 0.0, tick, post.hurt_tick])
				if batched:
					row.append(1.0 if post.speed == 0.0 else 0.0)
					var outs: Array = batch.call(&"run", [rigs[1]], [cmd], PackedInt64Array([tick]), PackedByteArray([1]), row, 10, GSWeaponBehaviour.idle_gate != 0)
					b = outs[0]
				if b == null:
					b = rigs[1].simulate_cooling_row(cmd, tick, row.slice(0, 9))
			else:
				b = rigs[1].simulate_tick(cmd, tick, _cool_posture(tick))
			var ok := a.used == b.used and a.kind == b.kind and a.refusal == b.refusal \
				and rigs[0].arsenal.current().behaviour.state == rigs[1].arsenal.current().behaviour.state \
				and rigs[0].arsenal.snapshot() == rigs[1].arsenal.snapshot() and _rig_fields(rigs[0]) == _rig_fields(rigs[1])
			if not ok and same:
				detail = "slot %d tick %d buttons %d" % [slot, tick, cmd.buttons]
			same = same and ok
	_check("would_cool then %s matches simulate_tick on a server rig, rig fields too (%d cooled ticks)" \
		% ["one GSSimRigIdle.run" if batched else "simulate_cooling_row", cooled] + ("; first differs at " + detail if detail != "" else ""), same and cooled > 100)
	for r in rigs:
		r.queue_free()


## The tick [method _cool_parity_run]'s idle posture answers for.
var _cool_now := [0]

