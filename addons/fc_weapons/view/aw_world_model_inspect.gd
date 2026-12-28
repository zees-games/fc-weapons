@tool
extends "aw_world_model_settle.gd"

## AwWorldModel's third-person inspect: the state (GameSpice Sim's `GSSimWorldAwake` turns the gun), split out for file size.

## The inspect a watcher sees ([method on_inspect]): the fraction last told (1 is none) and how much of it shows.
var _inspect: float = 1.0
var _inspect_shown: float = 0.0
var _inspect_told: bool = false
var _inspect_was_on: bool = false


## How far through looking the gun over, 0 to 1 (1 is none): `AwViewModel.inspect_fraction`, so the hand in the world
## turns the gun the way the eye sees it turned. Not replicated, like aiming. An inspect cut short (1 told mid-way)
## eases out.
func on_inspect(fraction: float) -> void:
	var f := clampf(fraction, 0.0, 1.0) if is_finite(fraction) else 1.0
	if f < 1.0:
		_inspect = f
		_inspect_shown = 1.0
		_inspect_told = true
		if _awake_by != null:
			_awake_by.awake.call(&"inspect", _awake_slot, f)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); while the owner looks the gun over
		else:
			_wake()


## How far through the watcher's inspect, 0 to 1; 1 when none is showing.
func inspect_fraction() -> float:
	_pull_awake()
	return _inspect if _inspect_shown > 0.0 else 1.0
