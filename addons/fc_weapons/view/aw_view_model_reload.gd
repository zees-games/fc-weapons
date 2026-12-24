@tool
extends "aw_view_model_core.gd"

## AwViewModel's reload: the weapon's own phases, the parts the hand carries and the handling-sound cues.

const ReloadCues := preload("aw_reload_cues.gd")
const FeedCover := preload("aw_feed_cover.gd")
const Tubes := preload("aw_reload_tubes.gd")

## A handling sound is due: the reload reached the part of the animation that makes it (see AwReloadCues).
## Emitted once per cue, on the first update at or after its moment, so it is at most one update late.
signal reload_cue(cue: StringName, db: float)

## How far through a reload, 0 to 1 (the magazine uses it too). [param per_tick] is one sim tick's advance, played out across
## the frames between (see [method smooth_reload]) so 66 Hz drawn at 60 fps does not double-step the hands. [param rounds]
## is the rig's rounds-in-gun count (see [method set_rounds_in]); -1 leaves it.
func on_reload(fraction: float, per_tick: float = 0.0, rounds: int = -1) -> void:
	if rounds >= 0:
		set_rounds_in(rounds)
	_reload_base = clampf(fraction, 0.0, 1.0) if is_finite(fraction) else 0.0
	_reload_per_tick = maxf(per_tick, 0.0) if is_finite(per_tick) else 0.0
	_apply_reload(_reload_base)


## Once a frame (not from a tool that steps the view by hand): the reload fraction the simulation set, plus the share of the
## next tick that has run since. Held under 1 so only the simulation ends a reload.
func smooth_reload() -> void:
	if _reload_per_tick > 0.0 and _reload_base > 0.0 and _reload_base < 1.0:
		_apply_reload(sub_tick(_reload_base, _reload_per_tick))


## How far through a switch, 1 fully in hand and 0 fully out of frame. [param per_tick] is how far one simulation tick moves it
## (negative for a holster); the frames in between play the part of a tick that has passed, as a reload does.
func on_deploy(fraction: float, per_tick: float = 0.0) -> void:
	_deploy_base = fraction if is_finite(fraction) else 1.0
	_deploy_per_tick = per_tick if is_finite(per_tick) else 0.0
	_pose.set_deploy(_deploy_base)


func smooth_deploy() -> void:
	if _deploy_per_tick != 0.0:
		_pose.set_deploy(sub_tick(_deploy_base, _deploy_per_tick))


## [param base] moved on by the share of a tick that has run since the simulation set it ([param per_tick] a tick's step,
## negative when the number runs down), kept off the end it moves toward (0.0001 or 0.9999) so only the simulation reaches it.
static func sub_tick(base: float, per_tick: float) -> float:
	var next := base + per_tick * clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	if per_tick > 0.0:
		return minf(next, maxf(base, 0.9999))
	return maxf(next, minf(base, 0.0001))


## The round loaded in a muzzle-loaded launcher (style `rocket_muzzle`), its booster in the tube and its warhead out of
## the muzzle, the way the real one is carried loaded; null for any other gun. Without it the launcher looked the same
## loaded or empty, and a reload showed nothing for its work.
var _loaded_round: Node3D = null
## Rounds in the gun as the rig last said ([method set_rounds_in]); -1 until it says, drawn loaded.
var _rounds_in := -1


## The rig's rounds-in-the-gun count, every tick: the loaded round shows only while there is one.
func set_rounds_in(rounds: int) -> void:
	_rounds_in = rounds
	_show_loaded_round()


## Whether the thrown weapon in hand has none left.
var _spent := false


## A thrown weapon with none left is not drawn. The rig says so every tick; the grenade pin's follow hides and shows it.
func set_spent(spent: bool) -> void:
	_spent = spent


## The loaded round on the gun in hand, or null. Looked up again after a switch: a gun kept from an earlier equip comes
## back whole with its round, its stages (and so [method _build_loaded_round]) not run again.
func loaded_round() -> Node3D:
	if _loaded_round == null or not is_instance_valid(_loaded_round) or _loaded_round.get_parent() != _weapon:
		_loaded_round = _weapon.get_node_or_null(^"LoadedRound") as Node3D if _weapon != null else null
	return _loaded_round


func _build_loaded_round(art: AwWeaponVisual) -> void:
	_loaded_round = null
	_empty_bores = null
	if art == null or _weapon == null:
		return
	if ReloadSequence.style_of(art) == &"rear_tube":
		_build_empty_bores(art)
		return
	if ReloadSequence.style_of(art) != &"rocket_muzzle":
		return
	var rocket := preload("aw_reload_parts.gd").loaded_round(StringName(str(art.reload.get("round", "rocket"))))
	if rocket == null:
		return
	# Built along its own +Y with the nozzle at the origin: turned to point out of the muzzle (-Z), and set back so the
	# warhead's base cone fills the tube's mouth (3.1 cm out at 22 cm up) and the rest of it stands out. The gun is modelled in metres (`prop_real`).
	rocket.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), _muzzle + Vector3(0.0, 0.0, ReloadSequence.ROCKET_INSET))
	_weapon.add_child(rocket)
	# Built after the gun was dressed onto the view layer, as the belt is: left on layer 1, other cameras saw it.
	if view_layer > 0:
		for node in rocket.find_children("*", "VisualInstance3D", true, false):
			(node as VisualInstance3D).layers = 1 << (view_layer - 1)
	_loaded_round = rocket
	_show_loaded_round()


## The dark mouths of a tube cluster's spent tubes, one per bore of its row (`rear_tube`): the model's own tubes are capped
## with loaded rockets, so without them the launcher looked full at 0. Null for any other gun; kept with the gun over a switch.
var _empty_bores: Node3D = null


# hot-script: hands back one kept node; the lookup runs only when the gun in hand changed
func empty_bores() -> Node3D:
	if _empty_bores == null or not is_instance_valid(_empty_bores) or _empty_bores.get_parent() != _weapon:
		_empty_bores = _weapon.get_node_or_null(^"EmptyBores") as Node3D if _weapon != null else null  # perf-lint: allow node_lookup once per gun switched to
	return _empty_bores


func _build_empty_bores(art: AwWeaponVisual) -> void:
	var root := Node3D.new()
	root.name = "EmptyBores"
	for at: Array in art.reload.get("bores", []):  # perf-lint: allow untyped_array a row of the art table
		var bore := ReloadSequence.ReloadParts.build(&"open_bore")
		var mouth := Vector3(float(at[0]), float(at[1]), float(at[2]) + Tubes.BORE_LIFT)
		bore.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * Tubes.TUBE_BORE / ReloadSequence.ReloadParts.OPEN_BORE), mouth)
		root.add_child(bore)
	_weapon.add_child(root)
	if view_layer > 0:
		for node in root.find_children("*", "VisualInstance3D", true, false):
			(node as VisualInstance3D).layers = 1 << (view_layer - 1)
	_empty_bores = root
	_show_empty_bores()


## Tubes fire from the last to the first, as the reload fills them from the first up. A reload draws its own as it goes.
# hot-script: sets up to five visible flags on scene nodes, no computing to move
func _show_empty_bores() -> void:
	var bores := empty_bores()
	if bores == null:
		return
	bores.visible = _rounds_in >= 0 and (_seq == null or _reload_fraction <= 0.0 or _reload_fraction >= 1.0)
	for i in bores.get_child_count():
		(bores.get_child(i) as Node3D).visible = i >= _rounds_in


## Drawn while the gun holds a round and no reload is carrying one: in a reload, from the moment the hand has seated it.
# hot-script: sets visible flags on scene nodes, no computing to move
func _show_loaded_round() -> void:
	_show_empty_bores()
	var drawn := loaded_round()
	if drawn == null:
		return
	var shown := _rounds_in != 0
	if _seq != null and _reload_fraction > 0.0 and _reload_fraction < 1.0:
		shown = _reload_fraction >= _seq.loaded_from()
	drawn.visible = shown


func _apply_reload(f: float) -> void:
	_reload_fraction = f
	_show_loaded_round()
	if _seq != null:
		if _reload_fraction > 0.0:
			_seq_ran = true
		elif _seq_ran:
			_end_sequence()
	_pose.set_reload(_reload_fraction)
	_animate_magazine(_reload_fraction)
	if _seq != null:
		_swing_cover(FeedCover.share_at(_seq, _reload_fraction))
		_turn_drum(Tubes.drum_angle(_seq, _reload_fraction))
	_fire_cues(_reload_fraction)


## True while a reload plays its handling sounds from the animation: the rig then leaves the two fixed reload sounds out.
func has_reload_cues() -> bool:
	return not _cue_plan.is_empty()


## The cue plan of the reload playing now (see [method AwReloadCues.plan]).
func reload_cue_plan() -> Array:
	return _cue_plan


func _fire_cues(f: float) -> void:
	if _cue_plan.is_empty() or f <= 0.0:
		return
	var step: Dictionary = ReloadCues.due(_cue_plan, _cue_next, f)
	_cue_next = int(step.next)
	for c: Dictionary in step.due:
		reload_cue.emit(c.cue, float(c.db))

var _seq_ran := false
var _reload_base := 0.0
var _reload_per_tick := 0.0
var _deploy_base := 1.0
var _deploy_per_tick := 0.0
var _cue_plan: Array = []
var _cue_next := 0


## A reload began with [param left] of [param magazine] rounds in: plays the weapon's own phases, sized to what is there.
## [param start_share] is the part before the first round of a reload by the round. Off under `cl_vm_reload_detail` 0.
func on_reload_begin(left: int, magazine: int, start_share: float = 0.0, seconds: float = 0.0) -> void:
	_end_sequence()
	if _art == null or _weapon == null or _holder == null or feel_rules.reload_detail <= 0.0:
		return
	if ReloadSequence.style_of(_art) == &"generic":
		return
	var to_aim := _holder.transform
	var well: Variant = _well if _has_well and _art.reload.is_empty() else null
	var own := _own_magazine()
	if own != null and not (_art.reload.get("anchors", {}) as Dictionary).has("well"):
		well = to_aim * _in_holder(own) * HandReach.bounds_in(own, own).get_center()
	var anchors := ReloadSequence.anchors_for(_grip_at, _fore_at, to_aim * (_weapon.transform * _muzzle), well, _art.reload.get("anchors", {}), to_aim)
	anchors[&"to_aim"] = to_aim * _weapon.transform
	anchors[&"model_scale"] = (to_aim * _weapon.transform).basis.get_scale().x
	var seq := ReloadSequence.new()
	seq.drop_always = feel_rules.reload_drop >= 0.5
	seq.charge_always = feel_rules.reload_charge >= 0.5
	seq.compose(_art, anchors, magazine, left, start_share, seconds)
	if seq.phases.is_empty():
		return
	_seq = seq
	if _art.reload.has("drum"):
		_drum = _weapon.find_child(String(_art.reload.drum.node), true, false) as Node3D
		_drum_rest = _drum.transform if _drum != null else Transform3D.IDENTITY
	_seq_ran = false
	_cue_plan = ReloadCues.plan(seq)
	_cue_next = 0
	_pose.tunables.reload_keys = seq.gun_keys
	var props := ReloadProps.new()
	props.name = "ReloadProps"
	props.on_top = _set_on_top
	if own != null:
		props.use_own(own, _in_holder(own))
	_holder.add_child(props)
	_props = props


## The gun's own magazine node (the row's `mag_node`), which the reload carries out and back in, or null.
func _own_magazine() -> Node3D:
	if _carved != null and is_instance_valid(_carved):
		return _carved
	if _art.hide_during_reload == &"" or _weapon == null:
		return null
	return _weapon.find_child(String(_art.hide_during_reload), true, false) as Node3D


## [param node]'s transform in the holder's space.
func _in_holder(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var walk: Node = node
	while walk != null and walk != _holder:
		if walk is Node3D:
			t = (walk as Node3D).transform * t
		walk = walk.get_parent()
	return t


## How many magazines are in sight now: the gun's own plus any built one. Exactly one in a sound reload, bar the moment the hand is fetching the next.
func reload_magazines_visible() -> int:
	if _props != null:
		return _props.magazines_visible()
	return 1 if _own_magazine() != null and _own_magazine().is_visible_in_tree() else 0


## The sequence playing now, or null.
func reload_sequence() -> ReloadSequence:
	return _seq


## How many reload parts named [param part] are drawn now (every part when empty).
func reload_parts_shown(part: StringName = &"") -> int:
	return _props.shown(part) if _props != null else 0


func _swing_cover(share: float) -> void:
	if _art == null or not is_instance_valid(_weapon):
		return
	var row := _art.reload
	if row.has("cover"):
		FeedCover.swing(_weapon, row["cover"], share)


## The drum of a gun whose row names one (`drum`), as its reload turns it; its own place at 0.
var _drum: Node3D = null
var _drum_rest := Transform3D.IDENTITY


func _turn_drum(degrees: float) -> void:
	if _drum != null and is_instance_valid(_drum):
		Tubes.turn(_drum, _drum_rest, _art.reload.drum.axis, degrees)


func _end_sequence() -> void:
	_set_bolt(0.0)
	_swing_cover(0.0)
	_turn_drum(0.0)
	_drum = null
	_seq = null
	_cue_plan = []
	_cue_next = 0
	_seq_ran = false
	if _props != null:
		_props.restore_own()
		_props.queue_free()
		_props = null
	if _art != null:
		_pose.tunables.reload_keys = _default_reload_keys()
		if _carved != null and is_instance_valid(_carved):
			_carved.visible = true
		if _magazine != null:
			_magazine.visible = true
			_magazine.transform = _art.magazine_transform()


func _default_reload_keys() -> Array:
	return _art.reload_keys if not _art.reload_keys.is_empty() else AwWeaponArtTable.reload_keys(_art.pose)
