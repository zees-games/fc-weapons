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


## The spread tick of every rig's hitscan weapons in native code (gs-sim's GSSimWeaponSpread, through gs-weapon 42's [member GSWeaponHitscan.native_tick]) or in GDScript.
## Both leave the same state and cone bit for bit, so this is a speed switch, for an A/B or a box without gs-sim; a missing native class falls back to GDScript on its own.
## Process-wide: it is gs-weapon's one static, so it reads back whatever was set last on either side.
static var native_spread: bool:
	set(v):
		GSWeaponHitscan.native_tick = v
	get:
		return GSWeaponHitscan.native_tick


## Whether the spread tick runs natively right now: the switch is on and gs-sim's class is loaded.
static func native_spread_active() -> bool:
	return GSWeaponHitscan.native_tick and ClassDB.class_exists(&"GSSimWeaponSpread")


## Microseconds per part of [method simulate_tick], summed while [member phase_timers] is on (a profiler recording's
## sub-spans, the bench); [member phase_calls] counts the idle and the full ticks they cover.
## They only read clocks: a joined batch entry still joins, and the host times the batch call.
const PHASES: Array[StringName] = [&"idle_pre", &"idle_arsenal", &"aim", &"arsenal", &"use", &"bash", &"present", &"copy"]
enum { PH_IDLE_PRE, PH_IDLE_ARSENAL, PH_AIM, PH_ARSENAL, PH_USE, PH_BASH, PH_PRESENT, PH_COPY }
static var phase_us := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])
static var phase_calls := PackedInt64Array([0, 0])
static var phase_timers := false
static var _lap_at := 0


static func _lap(phase: int) -> void:
	var now := Time.get_ticks_usec()
	phase_us[phase] += now - _lap_at
	_lap_at = now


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

	_last_tick = tick
	var prof := phase_timers
	if prof:
		_lap_at = Time.get_ticks_usec()

	# A shooter with nothing pressed and nothing under way: no context to build, no command to copy.
	if ctx == null and arsenal.is_idle_for(command, _previous_command):
		if prof:
			phase_calls[0] += 1
		return _idle_tick(command, tick, prof)

	var context := ctx if ctx != null else _context_for(tick)
	context.tick = tick
	context.authority = authority
	if _view != null:
		_view.set_sprinting(context.sprinting)
	_aim_along_sprint_barrel(context)
	# The wall turns an aim only a use, a release or a bash reads: a trigger held inside the cadence has none of them, so no ray is cast.
	if not _aim_unread(command, context):
		_aim_along_wall_barrel(context)

	_notice_holster(tick)
	if prof:
		phase_calls[1] += 1
		_lap(PH_AIM)

	var outcome := _simulate_aimed(command, context)
	if prof:
		_lap(PH_ARSENAL)

	_notice_switch_end()

	if outcome.used:
		_record_use(outcome)
	if prof:
		_lap(PH_USE)

	var bash_outcome := _advance_bash(command, context, tick)

	if bash_outcome != null and bash_outcome.used:
		_record_use(bash_outcome)
		bashed.emit(bash_outcome)
		outcome = bash_outcome
	if prof:
		_lap(PH_BASH)

	_advance_charge(command, tick)
	_trigger_down = command.is_pressed(GSWeaponCommand.BUTTON_ATTACK)
	_update_presentation(tick)
	if prof:
		_lap(PH_PRESENT)

	_keep_previous(command)
	if prof:
		_lap(PH_COPY)
	return outcome


## Cvar [code]fc_weapon_empty_hands[/code]: 1 lets [method simulate_empty] take a carrier with nothing in hand; 0 makes
## it answer null, so the host builds the context and calls [method simulate_tick] as before.
static var empty_hands := true


## [method simulate_tick] for a carrier that carries nothing (no slot at all, nothing switching or reloading), whatever is
## pressed: the same rig state without a context, which nothing in that tick reads (no aim, bash, charge or use without
## a weapon). Null, with nothing done, when the hands are not empty; the host then ticks as before (API 60).
func simulate_empty(command: GSWeaponCommand, tick: int) -> GSWeaponOutcome:
	if not empty_hands or not _ready_for_use or arsenal == null or arsenal.disabled or arsenal.current() != null \
			or arsenal.is_switching() or arsenal.is_reloading() or not arsenal.slots().is_empty():
		# Something carried but not in hand: a slot or next/previous press would start a draw; simulate_tick does it.
		return null
	_last_tick = tick
	# simulate_tick's view sprint and holster notice, and _simulate_aimed's reset for no weapon.
	_idle_before(tick)
	_notice_switch_end()
	_charge_started = -1
	_trigger_down = command.is_pressed(GSWeaponCommand.BUTTON_ATTACK)
	_update_presentation(tick)
	_keep_previous(command)
	return GSWeaponOutcome.nothing("Nothing in hand.")


## [method simulate_tick] with no context, for a host whose [method would_idle] just answered true for this
## command: the same idle tick without asking the arsenal a second time. Call it only then.
func simulate_idle(command: GSWeaponCommand, tick: int) -> GSWeaponOutcome:
	_last_tick = tick
	var prof := phase_timers
	if prof:
		_lap_at = Time.get_ticks_usec()
		phase_calls[0] += 1
	return _idle_tick(command, tick, prof)


## [method simulate_idle] with the arsenal's [member GSWeaponArsenal.idle_posture] context handed in as a row and its [member GSWeaponArsenal.idle_still] answer as [param still] (both what those callables would say this tick), so a native weapon takes the whole idle tick in one call (gs-weapon API 44, [method GSWeaponArsenal.idle_tick_row]).
## With an older gs-weapon it is [method simulate_idle]. Same result either way.
func simulate_idle_row(command: GSWeaponCommand, tick: int, row: PackedFloat64Array, still: bool) -> GSWeaponOutcome:
	_last_tick = tick
	var prof := phase_timers
	if prof:
		_lap_at = Time.get_ticks_usec()
		phase_calls[0] += 1
	return _idle_tick(command, tick, prof, row, still)


## What [method simulate_tick] does when [method GSWeaponArsenal.is_idle_for] holds: with no button
## down there is no aim, bash or use, so only the bookkeeping that every tick does is left.
func _idle_tick(command: GSWeaponCommand, tick: int, prof: bool = false, row := PackedFloat64Array(), still := false) -> GSWeaponOutcome:
	_idle_before(tick)
	if prof:
		_lap(PH_IDLE_PRE)
	var outcome: GSWeaponOutcome
	if not row.is_empty():
		outcome = arsenal.idle_tick_row(row, still)
	else:
		outcome = arsenal.idle_tick()
	if prof:
		_lap(PH_IDLE_ARSENAL)
	_idle_after(command, tick, prof)
	return outcome


## The idle tick's bookkeeping before the arsenal's step.
func _idle_before(tick: int) -> void:
	# Sprinting is just movement: no button is down, so this is the path a sprint usually takes.
	if _view != null and _player != null:
		_view.set_sprinting(GSWeaponPlayerBridge.posture_for(_player, tick).sprinting)
	_notice_holster(tick)
	_ads_move = 1.0
	_ads_progress = 0.0
	_aim_ticks = 0


## The idle tick's bookkeeping after the arsenal's step.
func _idle_after(command: GSWeaponCommand, tick: int, prof: bool = false) -> void:
	_notice_switch_end()
	_advance_charge(command, tick)
	_trigger_down = command.is_pressed(GSWeaponCommand.BUTTON_ATTACK)
	_update_presentation(tick)
	if prof:
		_lap(PH_PRESENT)

	# The previous command is only read for its buttons and slot; copy it only when they differ.
	if _previous_command == null or _previous_command.buttons != command.buttons or _previous_command.slot != command.slot:
		_keep_previous(command)
	if prof:
		_lap(PH_COPY)


## [method simulate_idle_row] on a server with its native idle call batched (gs-weapon API 57): appends to [param entries] for
## [code]GSSimWeaponIdleBatch.run[/code] (row [param k], still flag [code][9][/code]) and does the rest of the idle tick. Null
## if it cannot join (then call simulate_idle_row). Run the batch before reading state; declined: [method idle_batch_declined].
func idle_batch(command: GSWeaponCommand, tick: int, entries: Array, k: int) -> GSWeaponOutcome:
	if role != Role.SERVER:
		return null
	# Typed calls, not call(&"...") (GS_WEAPON_MIN is past every level these need): one dispatch less per join.
	var outcome := arsenal.idle_batch_add(entries, k)
	if outcome == null:
		return null
	_batch_cooling = false
	_last_tick = tick
	if not idle_batch_lean or _view != null or command.buttons != 0:
		_idle_before(tick)
		_idle_after(command, tick)
		return outcome
	# _idle_before and _idle_after for a joined server weapon: would_idle held this tick, so no button is down now or in
	# the previous command and no switch or charge is under way; what they would do comes down to these writes.
	_was_switching = false
	_switch_started = -1
	_ads_move = 1.0
	_ads_progress = 0.0
	_aim_ticks = 0
	_charge_started = -1
	_trigger_down = false
	if _previous_command == null or _previous_command.buttons != command.buttons or _previous_command.slot != command.slot:
		_keep_previous(command)
	return outcome


## Whether [method idle_batch] writes its bookkeeping straight (true) or through [method _idle_before] and
## [method _idle_after] (false: the fallback, same result). A game cvar may set it.
static var idle_batch_lean := true


## The script step for an entry [method idle_batch] or [method cooling_batch] joined and the batch declined (a decline
## changed nothing).
func idle_batch_declined() -> void:
	if _batch_cooling:
		arsenal.cooling_batch_declined()
	else:
		arsenal.idle_tick()


## Whether the entry this rig last joined to a batch was a cooling one ([method cooling_batch]), for [method idle_batch_declined].
var _batch_cooling := false


## [method simulate_tick] for a command [method would_cool] just answered true for, with the arsenal's
## [member GSWeaponArsenal.idle_posture] as [param row] (as [method simulate_idle_row] takes it): one native idle-row call.
func simulate_cooling_row(command: GSWeaponCommand, tick: int, row: PackedFloat64Array) -> GSWeaponOutcome:
	_last_tick = tick
	_cool_before(tick)
	var outcome := arsenal.cooling_tick_row(tick, row)
	_cool_after(command, tick)
	return outcome


## [method simulate_cooling_row] joined to a GSSimWeaponIdleBatch like [method idle_batch] (same entries and rows; call
## [method idle_batch_declined] for a declined entry). Null when it cannot join (a reload finishing, a
## weapon with no twin): then [method simulate_cooling_row].
func cooling_batch(command: GSWeaponCommand, tick: int, entries: Array, k: int) -> GSWeaponOutcome:
	var outcome := arsenal.cooling_batch_add(entries, k, tick)
	if outcome == null:
		return null
	_batch_cooling = true
	_last_tick = tick
	_cool_before(tick)
	_cool_after(command, tick)
	return outcome


## What [method simulate_tick] does around the arsenal on a cooling tick: no aim (the aim button is up), no use, no bash.
func _cool_before(tick: int) -> void:
	if _view != null and _player != null:
		_view.set_sprinting(GSWeaponPlayerBridge.posture_for(_player, tick).sprinting)
	_notice_holster(tick)
	_ads_move = 1.0
	_ads_progress = 0.0
	var def := arsenal.current_def()
	if def != null and ads_rules != null:
		ads_rules.set_def_row(def.id, def.params.get("ads"))
	_aim_ticks = 0


func _cool_after(command: GSWeaponCommand, tick: int) -> void:
	_notice_switch_end()
	_advance_charge(command, tick)
	_trigger_down = true
	_update_presentation(tick)
	_keep_previous(command)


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


## The alt-fire, simulated here because gs-weapon's arsenal routes one button (see [AwWeaponBash]).
## The cooldown lives in [member _bash_ready_tick], travels in [method snapshot] and rolls back, so a correction cannot bash twice.
func _advance_bash(
	command: GSWeaponCommand, context: GSWeaponContext, tick: int
) -> GSWeaponOutcome:
	if _bash == null or not allow_bash:
		return null

	if not command.just_pressed(GSWeaponCommand.BUTTON_ALT, _previous_command):
		return null

	if arsenal.is_switching() or tick < _bash_ready_tick:
		return null

	var def := arsenal.current_def()

	if not AwWeaponBash.can_bash(def):
		return null

	_bash.for_def(def)

	# A bash interrupts a reload, the same as firing does. Unlike firing, it can always
	# afford to: a bash spends nothing, so there is no order-of-operations trap here of
	# the kind that made gs-weapon's `_try_use` check payment before cancelling.
	arsenal.cancel_reload()
	_reload_started = -1

	var outcome := _bash.use(context)

	if outcome.used:
		# The bash's cooldown is in the row's ticks, like any outcome's; the arsenal does not
		# see this outcome, so the rig scales it by the same rule the arsenal would.
		_bash_ready_tick = tick + maxi(1, arsenal.ticks_for(def, outcome.cooldown_ticks))

	return outcome


## Everything the player sees, from state the simulation has already settled.
## Skipped during a replay: the simulation re-runs after a correction, a model rebuild, punch and sound must not.
func _update_presentation(tick: int) -> void:
	if _replaying or role == Role.SERVER:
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


## Whether this rig draws its own shots (flash, tracer, brass, report) from the view model: effects exist and the view model is
## on screen, or the scope is up. With the view hidden (third person) the carrier's world model draws the shot, else the flash
## hangs beside the head at first-person size.
func draws_shots() -> bool:
	if _fx == null or _view == null:
		return false
	if _view.is_visible_in_tree():
		return true
	return _view.has_method(&"is_scoped") and _view.is_scoped()  # perf-lint: allow dynamic_call once per shot, as the scope check below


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
			_fx.rail_charge = charge_shown
			_fx.suppressed = AwAttachmentPack.suppresses(arsenal.fitting_at(arsenal.current_slot()))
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
