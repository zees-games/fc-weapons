@tool
extends "aw_view_model_reload.gd"

## AwViewModel's last shot ([member AwWeaponVisual.last_shot]): the emptied clip thrown clear, the bolt held open and the
## gun's own sound for it, until a reload seats a fresh one. Runs when the round count changes, never per frame.

## The gun threw its own magazine: [param part] is that node where it was, about to be hidden (copy it, do not keep it),
## [param velocity] metres a second and [param spin] radians a second out of the gun ([method AwShotFx.play_part]).
signal part_thrown(part: Node3D, velocity: Vector3, spin: Vector3)

const THROW := Vector3(0.6, 2.6, 0.5)
const THROW_SPIN := Vector3(9.0, 2.0, 4.0)
## The share of the reload the held bolt takes to run home once the fresh magazine is seated.
const CLOSE_SHARE := 0.03

## The round count the gun in hand was last drawn for; -1 until the rig says.
var _shot_rounds := -1


func set_rounds_in(rounds: int) -> void:
	super(rounds)
	if rounds == _shot_rounds or rounds < 0:
		return
	var last := _shot_rounds > 0 and rounds == 0
	_shot_rounds = rounds
	# During a reload its own phases draw the parts; its end settles them.
	if _art != null and not _art.last_shot.is_empty() and _seq == null:
		_settle_last_shot(last)


## Draws the gun as its round count leaves it; [param live] when the last round leaves now, false for a gun drawn empty.
func _settle_last_shot(live: bool) -> void:
	var row := _art.last_shot
	var empty := _shot_rounds == 0
	_mag_gone = false
	if row.get("eject", false):
		var own := _own_magazine()
		if own != null:
			if empty and live:
				_throw_magazine(own, row)
			own.visible = not empty
			_mag_gone = empty
	_bolt_hold = 1.0 if empty and row.get("hold_open", false) else 0.0
	_set_bolt(_bolt_hold)
	if empty and live and row.has("cue"):
		cycle_cue.emit(StringName(str(row["cue"])), float(row.get("cue_db", 0.0)))


## The listener copies [param own] as it is drawn now: without its rounds, which the gun has fired.
func _throw_magazine(own: Node3D, row: Dictionary) -> void:
	var rounds := own.find_child(str(row["rounds"]), true, false) as Node3D if row.has("rounds") else null
	if rounds != null:
		rounds.visible = false
	part_thrown.emit(own, row.get("velocity", THROW), row.get("spin", THROW_SPIN))
	if rounds != null:
		rounds.visible = true


## Leaves the gun in hand whole before another is drawn: a kept gun comes back as it was put away.
func _forget_last_shot() -> void:
	rig_told = false
	if _art != null and _shot_rounds == 0 and not _art.last_shot.is_empty() and is_instance_valid(_weapon):
		_end_sequence()
		_shot_rounds = 1
		_settle_last_shot(false)
	_shot_rounds = -1
	_mag_gone = false
	_bolt_hold = 0.0


func _clear_models() -> void:
	_forget_last_shot()
	super()


func on_reload_begin(left: int, magazine: int, start_share: float = 0.0, seconds: float = 0.0) -> void:
	# A reload begun on the tick of the last shot comes before that tick's round count.
	if _art != null and not _art.last_shot.is_empty() and _seq == null:
		set_rounds_in(left)
	super(left, magazine, start_share, seconds)


func _apply_reload(f: float) -> void:
	if _bolt_hold > 0.0 and _seq != null and _seq.held_open and f > 0.0:
		var seated: float = _seq.seated_at()
		_bolt_hold = maxf(1.0 - smoothstep(seated, seated + CLOSE_SHARE, f), 0.0001)
	super(f)


func _end_sequence() -> void:
	super()
	if _art != null and _shot_rounds >= 0 and not _art.last_shot.is_empty() and is_instance_valid(_weapon):
		_settle_last_shot(false)
