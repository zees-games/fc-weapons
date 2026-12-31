@tool
extends "aw_weapon_rig_state.gd"

## Reload, fire-mode and switch callbacks of AwWeaponRig, split out for file size.

## A reload sound played (RELOAD_OUT at the start, RELOAD_IN at the end); never on a server or in a replay.
signal reload_sound(stage: StringName)

## The fire-mode selector clicked (the sound id); never on a server or in a replay.
signal mode_click(sound: StringName)

## A handling sound of a reload played, at the animation moment that makes it; never on a server or in a replay.
signal reload_cue_played(cue: StringName, weapon_id: StringName)


func _on_reload_started(slot: int) -> void:
	_rig_events.reload_started(slot, self)


## A handling sound the reload animation reached; never on a server or in a replay.
func _on_reload_cue(cue: StringName, db: float) -> void:
	_rig_events.reload_cue(cue, db, self)


## Ticks the reload motion spans: exactly the arsenal's reload, so its fraction reaches 1 as the reload ends and the gun is home again. A per-round
## reload lands its first round as the start ends and each further one a round time later: the start plus one round time per missing round after the
## first. One round time more would end the motion mid-roll and snap the gun to idle in one frame.
func reload_motion_ticks(def: GSWeaponDef, space: int) -> int:
	return GSSimRigHooks.motion_ticks(self, def, space)


func _on_fire_mode_changed(slot: int, _mode: int) -> void:
	_rig_events.fire_mode_changed(slot, _mode, self)


func _on_dry_used(slot: int) -> void:
	_rig_events.dry_used(slot, self)


# native-twin: GSSimRigHooks.stop_spin
func _stop_spin() -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"stop_spin", self)


func _listen_at() -> Vector3:
	return (_player as Node3D).global_position if _player is Node3D else Vector3.ZERO


func _on_reload_finished(slot: int, _rounds: int) -> void:
	_rig_events.reload_finished(slot, _rounds, self)


## Plays one half of a reload's sound, under the same rule as a shot's report: never on a
## server and never on a replayed tick — a correction that replayed across a reload would
## otherwise click the magazine out twice.
func _reload_sound(stage: StringName, weapon_id: StringName = &"") -> void:
	if _replaying or role == Role.SERVER:
		return

	reload_sound.emit(stage)

	if _fx != null:
		var at: Vector3 = (_player as Node3D).global_position if _player is Node3D else Vector3.ZERO
		_fx.play_reload(stage, at, weapon_id)


## Whether this rig draws its own shots (flash, tracer, brass, report) from the view model: effects exist and the view model is
## on screen, or the scope is up. With the view hidden (third person) the carrier's world model draws the shot, else the flash
## hangs beside the head at first-person size.
# hot-script: once per shot, engine visibility only
func draws_shots() -> bool:
	if _fx == null or _view == null:
		return false
	if _view.is_visible_in_tree():
		return true
	return _view.has_method(&"is_scoped") and _view.is_scoped()  # perf-lint: allow dynamic_call once per shot, as the scope check below


## The gun in the hands threw its own magazine (an emptied clip): it flies while this rig draws its shots.
func _on_part_thrown(part: Node3D, velocity: Vector3, spin: Vector3) -> void:
	if _replaying or _fx == null or not draws_shots():
		return
	_fx.first_person_layer = _view.view_layer
	_fx.play_part(part, _view.eject_transform(), velocity, spin, _view.eject_scale())


## Whether an empty hand shows bare hands: [member empty_hand_view] and weapons still carried (a thrown boomerang out).
## A carrier with nothing at all (dead, stripped) still shows nothing.
func _empty_hand_shown() -> bool:
	return empty_hand_view and arsenal != null and not arsenal.slots().is_empty()


## Bare hands with nothing in them, for a hand left empty while a thrown weapon is out.
func _empty_hand_art() -> AwWeaponVisual:
	var art := AwWeaponVisual.new()
	art.id = AwWeaponIds.FISTS
	art.pose = &"fists"
	art.aim_enabled = false
	return art


## The holster half finished and the deploy half began.
## The arsenal emits this mid-switch, not at its end; treating it as the end leaves the weapon at the screen bottom.
func _on_switched(_from: int, to: int) -> void:
	_rig_events.switched(_from, to, self)


