class_name AwShotFxRules
extends GSWeaponCvarRules

## Client cvars (`cl_shotfx_*`) for what other people's shots cost: a bot's or another player's report, flash, tracer
## and impact. The local player's own gun is never limited by these. One shared instance: [member AwShotFx.rules].

## Most effects one other shooter keeps alive at once (the local gun keeps [constant AwShotFx.MAX_LIVE]).
var remote_live: int = 16
## Most scorch marks one other shooter keeps on the walls at once (the local gun keeps [constant AwShotFx.MAX_MARKS]); 0 = no limit
## below that. Sixty-three shooters at 32 each held two thousand quads.
var remote_marks: int = 8
## Most flash lights one other shooter holds at once.
var remote_lights: int = 1
## Another shooter's flash carries no light when the camera is farther than this many metres; 0 never drops it.
var light_distance: float = 30.0
## Another shooter's flash, tracer and impacts are not drawn when the camera is farther than this many metres; 0 never culls.
var fx_distance: float = 120.0
## Most report voices one other shooter holds at once (a new report cuts its oldest).
var remote_voices: int = 2
## Another shooter's sounds are not played when the camera is farther than this many metres; 0 never culls.
var voice_distance: float = 200.0
## Most other shooters' shots drawn (flash, tracer, impacts) in one frame across every shooter; a shot past it this frame
## only sounds. 0 never limits.
var crowd_frame: int = 0
## Most pooled flash kinds (weapon flash art by view) one shooter keeps built; a new kind past it frees the least recently
## fired one. Each is three particle systems and about 1 MB of buffer, and a killcam's one shooter meets every weapon in a
## match, so unbounded it grew by a flash per new gun. 0 keeps every kind.
var flash_keep: int = 6
## How much smoke barrels give off, every gun's: 1 as made, 0 none.
var barrel_smoke: float = 1.0
## Another shooter's barrel smoke is not drawn when the camera is farther than this many metres; 0 never culls.
var smoke_distance: float = 40.0
## Most puffs alive at once across every shooter; 0 = no limit.
var smoke_limit: int = 0


## Marks one shooter keeps: [param cap] for the local gun, [member remote_marks] (when set) for another's.
func mark_cap(local: bool, cap: int) -> int:
	return cap if local or remote_marks <= 0 else mini(remote_marks, cap)


func fields() -> Dictionary:
	return {
		&"remote_live": [16, 2, 48, "Most effects one other shooter keeps alive at once"],
		&"remote_marks": [8, 0, 32, "Most wall marks one other shooter keeps at once; 0 keeps the most there is"],
		&"remote_lights": [1, 0, 4, "Most flash lights one other shooter holds at once"],
		&"light_distance": [30.0, 0.0, 500.0, "Another shooter's flash has no light beyond this many metres from the camera; 0 never"],
		&"fx_distance": [120.0, 0.0, 1000.0, "Another shooter's flash, tracer and impacts are not drawn beyond this many metres; 0 never"],
		&"remote_voices": [2, 1, 6, "Most report voices one other shooter holds at once"],
		&"voice_distance": [200.0, 0.0, 1000.0, "Another shooter's sounds are not played beyond this many metres; 0 never"],
		&"flash_keep": [6, 0, 64, "Most pooled flash kinds one shooter keeps built; the least recently fired is freed past it; 0 keeps every kind"],
		&"barrel_smoke": [1.0, 0.0, 3.0, "How much smoke barrels give off, a puff a shot and a wisp once hot; 0 none"],
		&"smoke_distance": [40.0, 0.0, 1000.0, "Another shooter's barrel smoke is not drawn beyond this many metres; 0 never"],
		&"smoke_limit": [0, 0, 1000000, "Most puffs of barrel smoke alive at once; 0 no limit"],
		&"crowd_frame": [0, 0, 1000000, "Most other shooters' shots drawn in one frame across the crowd (the rest only sound); 0 never"],
	}


func prefix() -> String:
	return "cl_shotfx"
