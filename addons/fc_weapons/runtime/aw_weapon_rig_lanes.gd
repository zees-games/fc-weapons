@tool
extends "aw_weapon_rig_aim.gd"

## Which lane a tick of [AwWeaponRig] takes: idle, cooling or the full tick. A host asks before it builds a context.


## Whether [method simulate_tick] with this command and no context takes the idle path: nothing pressed,
## nothing under way. A host asks it to skip building a context it would only throw away.
func would_idle(command: GSWeaponCommand) -> bool:
	return _ready_for_use and arsenal != null and arsenal.is_idle_for(command, _previous_command)


## Whether [method simulate_tick] on a server would only cool this tick (fc-weapons 48, gs-weapon API 59): the trigger held
## inside the weapon's cadence, nothing else pressed (the aim button neither), no switch, charge or burst, a behaviour
## whose held tick its posture row carries. [param sprinting] and [param blocks_fire] are the carrier's this tick, as the
## context would say. Then [method simulate_cooling_row] (or [method cooling_batch]) does the same as the full tick with no
## context built.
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
