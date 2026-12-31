@tool
extends "aw_weapon_rig_aim.gd"

## Which lane a tick of [AwWeaponRig] takes: idle, cooling or the full tick. A host asks before it builds a context.


## Whether [method simulate_tick] with this command and no context takes the idle path: nothing pressed,
## nothing under way. A host asks it to skip building a context it would only throw away.
func would_idle(command: GSWeaponCommand) -> bool:
	return _ready_for_use and arsenal != null and arsenal.is_idle_for(command, _previous_command)


## Whether a server [method simulate_tick] would only cool this tick (gs-weapon API 59): trigger held inside the cadence, nothing
## else pressed, no switch, charge or burst, a behaviour its posture row carries. [param sprinting], [param blocks_fire]: the
## carrier's this tick. Then [method simulate_cooling_row] (or gs-sim's GSSimRigIdle.run) equals the full tick with no context built.
func would_cool(command: GSWeaponCommand, tick: int, sprinting: bool, blocks_fire: bool) -> bool:
	return _ready_for_use and role == Role.SERVER and arsenal != null and (command.buttons & ads_button) == 0 \
		and arsenal.cooling_row_for(command, _previous_command, tick, sprinting, blocks_fire)


## [method would_idle] and [method would_cool] in one ask (fc-weapons 74): 1 idle, 2 cooling, 0 the full tick.
## [param cool_ok] is the host's own cooling switch. The native arsenal reads the packed lane row.
func lane_for(command: GSWeaponCommand, tick: int, sprinting: bool, blocks_fire: bool, cool_ok: bool) -> int:
	return GSSimArsenalTurn.rig_lane_for(self, command, tick, sprinting, blocks_fire, cool_ok)
