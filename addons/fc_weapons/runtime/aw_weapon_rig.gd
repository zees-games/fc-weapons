@tool
class_name AwWeaponRig
extends "aw_weapon_rig_lanes.gd"

## One player's weapons: the arsenal, the bash, the view model and the world model, driven from one command a tick.
## The one node a game adds. The same code runs in all three roles; [member role] only changes what is drawn.
## Order matters (arsenal before presentation, no drawing in a replay, the bash rolls back) and breaking it is silent.

## A use happened. Carries the whole outcome, so a listener can tell a swing from a shot.
signal used(outcome: GSWeaponOutcome)

## A bash happened; separate from [signal used] (different animation, sound and statistic).
signal bashed(outcome: GSWeaponOutcome)

## The weapon in hand changed, once the deploy has finished.
signal equipped(id: StringName)


## A world model near this rig asks whether it draws its own shots ([method AwWorldModel._carrier_draws_its_own])
## and keeps the answer until this moves.
func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_EXIT_TREE:
		rig_epoch += 1


func _ready() -> void:
	if Engine.is_editor_hint():
		return

	if arsenal == null:
		setup()


func is_ready() -> bool:
	return _ready_for_use


## Gives the carrier a weapon, by id.
func give(id: StringName, full: bool = true) -> GSResult:
	if not _ready_for_use:
		return GSResult.fail(GSError.CODE_STATE, "setup() has not been called.")

	return arsenal.give(id, full)


## Gives the carrier everything in the pack. For a test range and a sandbox mode.
func give_everything() -> int:
	var given := 0

	for id in AwWeaponIds.all():
		if arsenal.give(id).ok:
			given += 1

	return given


## Kept for tools that still set it: gs-weapon runs the spread tick only in gs-sim, so this changes nothing.
static var native_spread := true


## Whether gs-sim's spread class is loaded.
static func native_spread_active() -> bool:
	return ClassDB.class_exists(&"GSSimWeaponSpread")


## Microseconds per part of [method simulate_tick], summed while [member phase_timers] is on (a profiler recording's
## sub-spans, the bench); [member phase_calls] counts the idle and the full ticks they cover.
## They only read clocks: a joined batch entry still joins, and the host times the batch call.
const PHASES: Array[StringName] = [&"idle_pre", &"idle_arsenal", &"aim", &"arsenal", &"use", &"bash", &"present", &"copy"]
static var phase_us := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])
static var phase_calls := PackedInt64Array([0, 0])
static var phase_timers := false


## One tick of one command: the arsenal, then the bash, then the picture.
## [param ctx] is optional; left null, one is built from the player through [GSWeaponPlayerBridge].
## The order is load-bearing: presentation first shows the previous tick, and a bash first can fire through a weapon being holstered.
func simulate_tick(
	command: GSWeaponCommand,
	tick: int,
	ctx: GSWeaponContext = null
) -> GSWeaponOutcome:
	if not _ready_for_use:
		return GSWeaponOutcome.nothing("setup() has not been called.")
	if _turn == null:
		return GSWeaponOutcome.nothing("gs-sim is not loaded.")
	var out: GSWeaponOutcome = _turn.call(&"tick", self, command, tick, ctx, GSWeaponBehaviour.idle_gate != 0,
		AwWallSlam.bound_first, phase_timers)  # perf-lint: allow dynamic_call one native call runs the whole step
	if phase_timers:
		_take_phases()
	return out if out != null else GSWeaponOutcome.nothing("The tick did not run.")


## Adds the native tick's part times to [member phase_us] and [member phase_calls].
static func _take_phases() -> void:
	var taken: PackedInt64Array = _turn.call(&"take_phases")
	for i in phase_us.size():
		phase_us[i] += taken[i]
	for i in phase_calls.size():
		phase_calls[i] += taken[phase_us.size() + i]


## Cvar [code]fc_weapon_empty_hands[/code]: 1 lets [method simulate_empty] take a carrier with nothing in hand; 0 makes
## it answer null, so the host builds the context and calls [method simulate_tick] as before.
static var empty_hands := true


## [method simulate_tick] for a carrier that carries nothing (no slot at all, nothing switching or reloading), whatever is
## pressed: the same rig state without a context, which nothing in that tick reads (no aim, bash, charge or use without
## a weapon). Null, with nothing done, when the hands are not empty; the host then ticks as before (API 60).
func simulate_empty(command: GSWeaponCommand, tick: int) -> GSWeaponOutcome:
	if not empty_hands or not _ready_for_use or arsenal == null or _turn == null:
		return null
	return _turn.call(&"empty", self, command, tick)  # perf-lint: allow dynamic_call one native call runs the whole step


## [method simulate_tick] with no context, for a host whose [method would_idle] just answered true for this
## command: the same idle tick without asking the arsenal a second time. Call it only then.
func simulate_idle(command: GSWeaponCommand, tick: int) -> GSWeaponOutcome:
	return simulate_idle_row(command, tick, PackedFloat64Array(), false)


## [method simulate_idle] with the arsenal's [member GSWeaponArsenal.idle_posture] context handed in as a row and its [member GSWeaponArsenal.idle_still] answer as [param still] (both what those callables would say this tick), so a native weapon takes the whole idle tick in one call (gs-weapon API 44, [method GSWeaponArsenal.idle_tick_row]).
func simulate_idle_row(command: GSWeaponCommand, tick: int, row: PackedFloat64Array, still: bool) -> GSWeaponOutcome:
	if _turn == null:
		return GSWeaponOutcome.nothing("gs-sim is not loaded.")
	var out: GSWeaponOutcome = _turn.call(&"idle_tick", self, command, tick, row, still, phase_timers)  # perf-lint: allow dynamic_call one native call runs the whole step
	if phase_timers:
		_take_phases()
	return out


## [method simulate_tick] for a command [method would_cool] just answered true for, with the arsenal's
## [member GSWeaponArsenal.idle_posture] as [param row] (as [method simulate_idle_row] takes it): one native idle-row call.
func simulate_cooling_row(command: GSWeaponCommand, tick: int, row: PackedFloat64Array) -> GSWeaponOutcome:
	if _turn == null:
		return GSWeaponOutcome.nothing("gs-sim is not loaded.")
	return _turn.call(&"cooling_tick", self, command, tick, row)  # perf-lint: allow dynamic_call one native call runs the whole step


## Copies [param command] into the rig's own previous command: nothing outside the rig holds that object, so it is
## overwritten instead of replaced by a new one per shooter per tick.
func _keep_previous(command: GSWeaponCommand) -> void:
	if _previous_command == null or _previous_command == command:
		_previous_command = command.duplicate_command()
		return
	_previous_command.slot = command.slot
	_previous_command.buttons = command.buttons
	_previous_command.yaw = command.yaw
	_previous_command.pitch = command.pitch


## Marks the start of a reconciliation replay.
## Everything still simulates; the drawing stops, or the view model would rebuild its meshes and the recoil spring re-punch on every correction.
func begin_replay() -> void:
	_replaying = true
	arsenal.begin_replay()


func end_replay() -> void:
	_replaying = false
	arsenal.end_replay()


func is_replaying() -> bool:
	return _replaying


## Everything the player sees, from state the simulation has already settled.
## Skipped during a replay: the simulation re-runs after a correction, a model rebuild, punch and sound must not.
# hot-script: runs only when gs-sim's weapon_show finds something moved; then it is calls on models a game may extend
func _update_presentation(tick: int) -> void:
	if _replaying or role == Role.SERVER or _quiet_tick():
		return

	var def := arsenal.current_def()
	var id := def.id if def != null else &""

	if id != _shown:
		_shown = id
		var art: AwWeaponVisual = AwWeaponArtTable.table().get(id, null)
		# A profile's `extra: art:` overrides the table's art, as a figure's held gun does.
		if art != null and def != null and def.params.get("art") is Dictionary:
			art = art.with_overrides(def.params["art"])
		var view_art := art
		if view_art == null and _empty_hand_shown():
			view_art = _empty_hand_art()

		if def != null and ads_rules != null:
			ads_rules.set_def_row(def.id, def.params.get("ads"))

		if _view != null:
			_view.equip(view_art)
			_view.set_kick_params(def.params if def != null else {})

		if _world != null:
			_world.equip(art)

		_shown_fit = ""
		equipped.emit(id)
		if _fx != null and _fx_origin_known and id != &"":
			_fx.play_equip(_listen_at(), def != null and AwWeaponIds.TAG_THROWN in def.tags, id)

	_show_fitting()
	_fx_origin_known = true
	_per_round_sound()
	_spin_sound()

	var spent := role == Role.LOCAL and _spent(def)

	if _view != null:
		_view.set_spent(spent)
		_view.on_deploy(_deploy_fraction(tick), _deploy_per_tick())
		var held := arsenal.current()
		_view.on_reload(_reload_fraction(tick), 1.0 / float(maxi(_reload_ticks, 1)), held.magazine if held != null else -1)
		charge_shown = _charge_fraction(tick, def)
		_view.on_charge(charge_shown, _strain_fraction(tick, def))

	if _world != null:
		_world.set_spent(spent)
		_world.on_switching(arsenal.is_switching())
		_world.on_reloading(arsenal.is_reloading())
	if _view != null:
		_view.rig_told = true


## A thrown weapon with none left: its slot stays in hand until something else is picked, so it is not drawn.
func _spent(def: GSWeaponDef) -> bool:
	if def == null or AwWeaponIds.TAG_THROWN not in def.tags or not def.uses_ammo() or def.uses_magazine():
		return false
	return not def.infinite_reserve and not arsenal.ammo().has(def.ammo_type, def.cost_per_use)


## Tells both models what is fitted to the weapon in hand, when that changes.
func _show_fitting() -> void:
	if _world != null:
		_world.attachments = arsenal.attachments
	var fitting := arsenal.fitting_at(arsenal.current_slot())
	if fitting.key() == _shown_fit:
		return
	_shown_fit = fitting.key()
	if _view != null:
		_view.set_fitting(fitting)
	if _world != null:
		_world.set_fitting(fitting)


## Drives the view model's sway and bob from the carrier's motion.
## Called on a render frame, not a tick, so sway is not quantised to the tick rate.
## [param strafe] is sideways speed in m/s, positive right; left out, the view model measures it.
func drive_view(look: Vector2, speed: float, on_floor: bool, crouched: bool, strafe: float = NAN) -> void:
	if not is_nan(strafe):
		_drive_strafe = strafe
	if _view != null:
		_view.drive(look, speed, on_floor, crouched, strafe)


## The amounts for the view model's motion, and the `mp_vm_*` cvars: `feel_rules().bind_cvars(
## add_cvar, flags)` on a server, `follow_cvars(link)` on a client. A fresh set when there is no
## view model (a server rig), so a module can bind before anything is built.
func feel_rules() -> AwViewFeel:
	if _view != null:
		return _view.feel_rules
	if _standalone_feel == null:
		_standalone_feel = AwViewFeel.new()
	return _standalone_feel


## A landing, for the view model's dip.
func on_landed(impact: float) -> void:
	if _view != null:
		_view.on_landed(impact)


## Everything back to rest: a respawn, a teleport, a correction that moved the carrier.
func on_reset() -> void:
	_bare_after_throw = false
	_trigger_down = false
	_stop_spin()
	_tell_again()
	if _fx != null:
		_fx.stop_flashes()
	if _view != null:
		_view.on_reset()


## Hangs the world model off the carrier's character, if they have one.
## Duck-typed; false is not an error (a server has no model).
func attach_world_model(character: Object = null) -> bool:
	if _world == null:
		return false

	var target := character if character != null else _player
	return _world.attach_to(target)


## An AwViewModel, or null.
func view_model() -> Node3D:
	return _view


## The shot effects, or null on a server, without a view model, or with [member effects]
## off. For a game that wants to set the bus or turn the sound down.
func shot_fx() -> Node3D:
	return _fx


## How far recoil should turn the camera this frame, in degrees: x pitch up, y yaw.
## Presentation, added after the controller writes the camera and never to the command's angles; see [method AwViewModel.view_punch].
func view_punch() -> Vector2:
	return _view.view_punch() if _view != null else Vector2.ZERO


func world_model() -> Node3D:
	return _world


## Where the muzzle is, for an effect. Never for a shot — see
## [method AwViewModel.muzzle_transform]. The world model's while the view model is hidden (see [method draws_shots]).
func muzzle_transform() -> Transform3D:
	if _view != null and (_world == null or _view.is_visible_in_tree()):
		return _view.muzzle_transform()

	if _world != null:
		return _world.muzzle_transform()

	return Transform3D.IDENTITY


# Counted here, not read off the arsenal: it keeps reload progress private, and exposing a fraction would tie
# the simulation's interface to one animation. The rig listens to the signals and counts ticks itself.

func _deploy_fraction(tick: int) -> float:
	if _switch_started < 0 or _switch_ticks <= 0:
		return 1.0

	var through := clampf(
		float(tick - _switch_started) / float(_switch_ticks), 0.0, 1.0
	)

	# A holster runs the animation down and a deploy runs it back up. One number for
	# both is why this is a fraction rather than a flag.
	return through if _switch_deploying else 1.0 - through


func _deploy_per_tick() -> float:
	return 0.0 if _switch_started < 0 or _switch_ticks <= 0 else (1.0 if _switch_deploying else -1.0) / float(_switch_ticks)


func _reload_fraction(tick: int) -> float:
	# The arsenal decides whether a reload runs; this rig only times it. Firing, a switch, a drop and a rollback end a reload
	# without announcing it, so a start tick kept past its end would play the reload pose for ever.
	if _reload_started < 0 or _reload_ticks <= 0 or not arsenal.is_reloading():
		return 0.0

	return fposmod(float(tick - _reload_started) / float(_reload_ticks), 1.0)


func _charge_fraction(tick: int, def: GSWeaponDef) -> float:
	if _charge_started < 0 or def == null or not def.is_charged():
		return 0.0

	return arsenal.charge_for(def, tick - _charge_started)


## How near a held charge is to letting go, 0 to 1: of the max hold when the weapon has one, else of the draw.
func _strain_fraction(tick: int, def: GSWeaponDef) -> float:
	if _charge_started < 0 or def == null or not def.is_charged():
		return 0.0
	# By name: gs-weapon older than API 93 has no max hold, and a direct call stops every script here compiling.
	var hold: int = arsenal.call(&"max_hold_ticks", def) if arsenal.has_method(&"max_hold_ticks") else 0  # perf-lint: allow dynamic_call charged guns only; a direct call does not compile on the shipped gs-weapon (API 91)
	if hold <= 0:
		return arsenal.charge_for(def, tick - _charge_started)
	return clampf(float(tick - _charge_started) / float(hold), 0.0, 1.0)


## Tracks a charged weapon's draw, so the view model can pull the weapon back. The arsenal's own where it says (gs-weapon
## API 93): nothing shows while it holds no charge (refused, empty, or fired itself at its max hold with the trigger still
## down). An older one does not say, so the draw is timed from the trigger.
func _advance_charge(command: GSWeaponCommand, tick: int) -> void:
	var def := arsenal.current_def()
	if def == null or not def.is_charged():
		_charge_started = -1
	elif arsenal.has_method(&"charging_since"):  # perf-lint: allow dynamic_call charged guns only; a direct call does not compile on the shipped gs-weapon (API 91)
		_charge_started = arsenal.call(&"charging_since")  # perf-lint: allow dynamic_call charged guns only; a direct call does not compile on the shipped gs-weapon (API 91)
	elif not command.is_pressed(GSWeaponCommand.BUTTON_ATTACK):
		_charge_started = -1
	elif _charge_started < 0:
		_charge_started = tick


## Catches the start of a switch, which no signal announces.
## [signal GSWeaponArsenal.switched] fires between holster and deploy, so the holster half is noticed by watching
## [method GSWeaponArsenal.is_switching] go true on the tick before the arsenal runs.
func _notice_holster(tick: int) -> void:
	var switching := arsenal.is_switching()

	if switching and not _was_switching:
		var carried := arsenal.current()
		_switch_started = tick
		_switch_deploying = false
		_switch_ticks = maxi(1, arsenal.ticks_for(carried.def, carried.def.holster_ticks) if carried != null else 1)

	_was_switching = switching


## Puts the switch animation away once the arsenal says the switch is over.
## Otherwise the deploy fraction stays pinned at 1.0 from a stale start tick, and a rollback animates the weapon back down.
func _notice_switch_end() -> void:
	if _switch_started >= 0 and not arsenal.is_switching():
		_switch_started = -1
		_was_switching = false


func _context_for(tick: int) -> GSWeaponContext:
	if _player != null:
		var ctx := GSWeaponPlayerBridge.context_for(_player, tick)
		ctx.authority = authority
		return ctx

	var made := GSWeaponContext.new()
	made.tick = tick
	made.authority = authority
	return made


func _record_use(outcome: GSWeaponOutcome) -> void:
	fire_seq += 1
	fire_kind = AwWeaponNet.kind_number(outcome.kind)

	if not _replaying:
		used.emit(outcome)

		if _view != null:
			var shot_def := arsenal.current_def()
			if shot_def != null and shot_def.use_interval_ticks > 0:
				_view.fire_interval = float(arsenal.ticks_for(shot_def, shot_def.use_interval_ticks)) / float(tick_rate)
			_view.on_used(outcome)

		if draws_shots():
			var def := arsenal.current_def()
			var weapon_id: StringName = def.id if def != null else &""
			_fx.first_person_flash_scale = _view.flash_scale()
			_fx.first_person_layer = _view.view_layer if "view_layer" in _view else 0
			_fx.barrel_node = _view.barrel_node() if _view.has_method(&"barrel_node") else null
			_fx.rail_charge = charge_shown
			_fx.suppressed = AwAttachmentPack.suppresses(arsenal.fitting_at(arsenal.current_slot()))
			_fx.flash_hidden = AwAttachmentPack.hides_flash(arsenal.fitting_at(arsenal.current_slot()))
			_view.note_fired()
			if _view.has_method(&"is_scoped") and _view.is_scoped():
				# Through a scope the gun is drawn magnified and off the line of sight, so its muzzle is not where the barrel looks from:
				# the streak and flash start on the sight line, just ahead of the eye, and are not tied to the model.
				var through: Transform3D = _view.muzzle_transform()
				var eye: Transform3D = _view.global_transform
				through.origin = eye.origin - eye.basis.z.normalized() * 0.6 - eye.basis.y.normalized() * 0.02
				_fx.play_use(outcome, through, weapon_id)
			else:
				# Followed through the rig, not the view: once the view is hidden (third person) a beam still on screen
				# re-seats on the world model's muzzle, where that camera sees the gun.
				_fx.play_use(outcome, _view.muzzle_transform(), weapon_id, muzzle_transform)
			if outcome.kind == GSWeaponOutcome.KIND_SHOT and _view.has_method(&"ejects") and _view.ejects():
				_fx.play_eject(_view.eject_transform(), weapon_id, _view.eject_speed() if _view.has_method(&"eject_speed") else 1.0,
						_view.eject_scale() if _view.has_method(&"eject_scale") else 1.0,
						_view.eject_follow() if _view.has_method(&"eject_follow") else Callable())

		if _world != null:
			# The world model draws the shot itself only when nothing here did.
			_world.on_fired(
				outcome.recoil, AwWeaponNet.kind_number(outcome.kind), effects and not draws_shots()
			)


## Everything that has to travel and everything a rollback has to restore.
## The arsenal's snapshot plus the rig's own: the bash cooldown and charge live here, and omitting them hands a free bash on correction.
func snapshot() -> Dictionary:
	return {
		"arsenal": arsenal.snapshot() if arsenal != null else {},
		"bash_ready": _bash_ready_tick,
		"charge_started": _charge_started,
		"fire_seq": fire_seq,
		"fire_kind": fire_kind,
		# The previous command's buttons are simulation state: the bash, reload and semi-automatic weapons are edge-triggered against them,
		# so a snapshot without them refuses the next press once. The arsenal is handed the previous command; the rig keeps one, so it saves it.
		"prev_buttons": _previous_command.buttons if _previous_command != null else 0,
		"prev_slot": _previous_command.slot if _previous_command != null else 0,
		"aim_ticks": _aim_ticks,
	}


func restore(state: Dictionary) -> GSResult:
	if not _ready_for_use:
		return GSResult.fail(GSError.CODE_STATE, "setup() has not been called.")

	var res := arsenal.restore(state.get("arsenal", {}))

	if not res.ok:
		return res

	_bash_ready_tick = int(state.get("bash_ready", 0))
	_charge_started = int(state.get("charge_started", -1))
	fire_seq = int(state.get("fire_seq", fire_seq))
	fire_kind = int(state.get("fire_kind", AwWeaponNet.KIND_NONE))

	_aim_ticks = int(state.get("aim_ticks", 0))
	_previous_command = GSWeaponCommand.new()
	_previous_command.buttons = int(state.get("prev_buttons", 0))
	_previous_command.slot = int(state.get("prev_slot", 0))

	# The switch bookkeeping is presentation only, but it is derived from ticks that have
	# just moved backwards. Left alone it animates a switch that already finished.
	_was_switching = arsenal.is_switching()
	_switch_started = -1
	# A correction mid-reload must not end the reload motion while the arsenal is still reloading.
	var kept := _reload_started
	_reload_started = (kept if kept >= 0 else _last_tick) if arsenal.is_reloading() else -1

	return GSResult.success(null)


## Copies this rig's state onto a replicating object. See [AwWeaponNet].
func pull_net(target: Object) -> void:
	AwWeaponNet.pull(self, target)


func describe() -> Dictionary:
	return {
		"ready": _ready_for_use,
		"role": Role.keys()[role],
		"authority": authority,
		"showing": String(_shown),
		"fire_seq": fire_seq,
		"bash_ready": _bash_ready_tick,
		"arsenal": arsenal.describe() if arsenal != null else {},
		"view": _view.describe() if _view != null else {},
		"fx": _fx.describe() if _fx != null else {},
		"world": _world.describe() if _world != null else {},
	}


func describe_lines() -> PackedStringArray:
	var out := PackedStringArray()
	out.append("rig: %s%s, showing %s" % [
		Role.keys()[role],
		" (authority)" if authority else "",
		String(_shown) if _shown != &"" else "(nothing)",
	])

	if arsenal != null:
		out.append_array(arsenal.describe_lines())

	if _view != null:
		out.append_array(_view.describe_lines())

	return out
