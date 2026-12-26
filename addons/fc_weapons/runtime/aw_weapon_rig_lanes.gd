@tool
extends "aw_weapon_rig_aim.gd"

## Which lane a tick of [AwWeaponRig] takes: idle, cooling or the full tick. A host asks before it builds a context.


## Whether [method simulate_tick] with this command and no context takes the idle path: nothing pressed,
## nothing under way. A host asks it to skip building a context it would only throw away.
func would_idle(command: GSWeaponCommand) -> bool:
	return _ready_for_use and arsenal != null and arsenal.is_idle_for(command, _previous_command)


## Whether a server [method simulate_tick] would only cool this tick (gs-weapon API 59): trigger held inside the cadence, nothing
## else pressed, no switch, charge or burst, a behaviour its posture row carries. [param sprinting], [param blocks_fire]: the
## carrier's this tick. Then [method simulate_cooling_row] or [method cooling_batch] equals the full tick with no context built.
func would_cool(command: GSWeaponCommand, tick: int, sprinting: bool, blocks_fire: bool) -> bool:
	return _ready_for_use and role == Role.SERVER and arsenal != null and (command.buttons & ads_button) == 0 \
		and arsenal.cooling_row_for(command, _previous_command, tick, sprinting, blocks_fire)


## [method would_idle] and [method would_cool] in one ask (fc-weapons 74): 1 idle, 2 cooling, 0 the full tick.
## [param cool_ok] is the host's own cooling switch. gs-weapon 79 answers from its packed state row, in one native call
## with gs-sim's weapon_lanes ([code]GSWeaponArsenal.native_lanes[/code]); an older one is asked twice. The same answer.
func lane_for(command: GSWeaponCommand, tick: int, sprinting: bool, blocks_fire: bool, cool_ok: bool) -> int:
	if not _ready_for_use or arsenal == null:
		return 0
	var cool := cool_ok and role == Role.SERVER and (command.buttons & ads_button) == 0
	if GSWeaponApi.LEVEL >= 79:
		return arsenal.call(&"lane_for", command, _previous_command, tick, sprinting, blocks_fire, cool)  # perf-lint: allow dynamic_call gs-weapon below 79 has no lane_for
	if arsenal.is_idle_for(command, _previous_command):
		return 1
	return 2 if cool and arsenal.cooling_row_for(command, _previous_command, tick, sprinting, blocks_fire) else 0


## Whether a presentation tick with nothing new to tell the models is skipped (gs-sim's weapon_show, gs-weapon 79 or newer).
## False tells them the same resting numbers every tick, as without the library.
static var native_show := true

## A GSSimWeaponShow of this rig's own, or null; looked for once.
var _show_gate: RefCounted = null
var _show_asked := false


## True when the view and world models already hold what this tick would tell them. Anything moving is told every tick by
## the script, so its fraction methods stay open to a subclass; a rest is told again every 16 ticks.
# native-twin: GSSimWeaponShow.quiet
func _quiet_tick() -> bool:
	if not native_show or arsenal == null:
		return false
	if not _show_asked:
		_show_asked = true
		if GSWeaponApi.LEVEL >= 79 and ClassDB.class_exists(&"GSSimWeaponShow"):
			_show_gate = ClassDB.instantiate(&"GSSimWeaponShow")
	if _show_gate == null:
		return false
	var busy: bool = _switch_started >= 0 or _charge_started >= 0 or _spin.active() \
			or (_view != null and not _view.rig_told)
	return _show_gate.call(&"quiet", arsenal.lane_row, arsenal.revision(), _trigger_down, busy)  # perf-lint: allow dynamic_call gs-sim is optional


## The next presentation tick tells the models everything.
func _tell_again() -> void:
	if _show_gate != null:
		_show_gate.call(&"forget")
