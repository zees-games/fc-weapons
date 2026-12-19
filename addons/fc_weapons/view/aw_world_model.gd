@tool
class_name AwWorldModel
extends "aw_world_model_carry.gd"

## The weapon everybody [i]else[/i] sees, hanging off a character's hand. Not a second copy of [AwViewModel]: a view model is drawn on top of the world at an exaggerated scale for one viewer,
## a world model is depth-tested, casts a shadow, is the right size, and thirty can be on screen. It attaches by duck typing (`attach_to` takes any node answering `attachment(point)`; no character class
## is named, as a missing `class_name` breaks every script that mentions it). Recoil is a fraction of the first-person kick, enough to tell a watcher the gun went off.

# No CHANNEL: a drawer. Its one failure, a model that will not load, is reported once by
# AwModelCache and handed back as a GSResult; "nowhere to attach" is headless, not wrong.

const _WorldScope := preload("aw_scope_housing.gd")
const RoundParts := preload("aw_reload_parts.gd")
const RoundStyle := preload("aw_reload_sequence.gd")


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_EXIT_TREE:
		_draws_own_epoch = -1
		_owner_ok = false
		_wall_carrier_known = false
		_wall_from = Vector3.INF
	elif what == NOTIFICATION_PREDELETE and _batch_slot >= 0 and _batch != null:
		_batch.call(&"close", _batch_slot)
		_batch_slot = -1


func _wants_central() -> bool:
	if central_tick:
		return true
	if not native_hold:
		return false
	if _batch_known < 0:
		_batch_known = int(ClassDB.class_exists(&"GSSimWorldHoldBatch"))
	return _batch_known == 1


func _ready() -> void:
	if Engine.is_editor_hint():
		return

	_build()


func _build() -> void:
	if _built:
		return

	_holder = Node3D.new()
	_holder.name = "Holder"
	add_child(_holder)
	_built = true


# --- Attaching --------------------------------------------------------------

## Hangs this model off [param character]'s [member mount] point. Returning false is not an error: a dedicated server has no character model and a 2D game
## has no hand, and a rig that treats "nowhere to attach" as a failure cannot run headless, which this family insists on being able to do.
func attach_to(character: Object) -> bool:
	if character == null or not character.has_method("attachment"):
		return false

	var point: Variant = character.call("attachment", mount)

	if not (point is Node):
		return false

	if get_parent() != null:
		get_parent().remove_child(self)

	(point as Node).add_child(self)
	transform = Transform3D.IDENTITY
	return true


# --- Weapons ----------------------------------------------------------------

## Draws [param art]'s weapon at the hand, replacing whatever was there.
func equip(art: AwWeaponVisual) -> GSResult:
	_build()
	# The same weapon again (the late group's real model replacing its stand-in, on every body in one frame) with the
	# frame's budget spent keeps the shown gun until the deferred build replaces it: clearing first left every body
	# empty-handed for as many frames as the builds took.
	if art != null and art.id == _id and _weapon != null and art.has_model() \
			and not AwModelSpares.has(art.model_path) and not _budget_left():
		if _art != null and _art.changed.is_connected(_on_art_changed):
			_art.changed.disconnect(_on_art_changed)
		_art = art
		art.changed.connect(_on_art_changed)
		_late_wait = AwModelCache.late_pending()
		_late_failed = false
		_deferred = true
		_replace_kept = true
		return GSResult.success(null)
	_replace_kept = false
	_clear_models()
	_deferred = false
	_late_wait = false

	if _art != null and _art.changed.is_connected(_on_art_changed):
		_art.changed.disconnect(_on_art_changed)
	_art = art
	if art != null:
		art.changed.connect(_on_art_changed)

	if art == null:
		_id = &""
		return GSResult.fail(GSError.CODE_INVALID, "No art to equip.")

	_id = art.id
	_holder.transform = _rest()
	_support_local = Vector3.INF
	_eject_local = Vector3.INF
	_wall_from = Vector3.INF
	_two_known = false

	if not art.has_model():
		return GSResult.success(null)

	_late_wait = AwModelCache.late_pending()
	_late_failed = false
	# A waiting spare costs nothing, so it is not held to the frame's budget.
	if not AwModelSpares.has(art.model_path) and not _budget_left():
		_deferred = true
		return GSResult.success(null)

	var built := _build_model(art)
	_late_failed = not built.ok
	return built


## Whether this frame still has [member equip_budget_usec] to spend on a model; always true for the first, or with no budget.
static func _budget_left() -> bool:
	if equip_budget_usec <= 0:
		return true
	var frame := Engine.get_process_frames()
	if frame != _budget_frame:
		_budget_frame = frame
		_budget_spent = 0
		return true
	return _budget_spent < equip_budget_usec


## Puts [param art]'s model in the hand, charging the time to this frame's budget.
func _build_model(art: AwWeaponVisual) -> GSResult:
	var started := Time.get_ticks_usec()
	_weapon = AwModelSpares.take(art.model_path)
	var spared := _weapon != null
	if not spared:
		_weapon = AwModelCache.instantiate(art.model_path)

	if _weapon == null:
		_budget_spent += Time.get_ticks_usec() - started
		return GSResult.fail(GSError.CODE_IO, "No model loads for this weapon.", art.model_path)

	_weapon.name = "Weapon"
	_holder.add_child(_weapon)

	# Attachments come across, magazines do not: a watcher cannot see a magazine fall
	# out at range, and thirty players each carrying one extra mesh they cannot see is
	# thirty meshes being culled every frame for nothing.
	_attachments.append_array(Dress.art_parts(art, _holder))
	# A model whose own scope is a stub too small to read at range has a housing built over it (`world_scope`); on the
	# holder, never under the weapon (a spare is reused), and freed with the attachments.
	if not art.world_scope.is_empty() and DisplayServer.get_name() != "headless":
		var housing := _WorldScope.build(art.world_scope)
		if housing != null:
			housing.transform = _weapon.transform * housing.transform
			_holder.add_child(housing)
			_attachments.append(housing)

	_apply_shadows()
	_apply_matte(art)
	_support_local = _support_point_for(art)
	_place_fore_end()
	_two_known = false
	if not spared:
		_budget_spent += Time.get_ticks_usec() - started
	return GSResult.success(null)


## Builds a model [method equip] left for a later frame, and dresses it with the fitting set meanwhile.
func _build_deferred() -> void:
	if not _budget_left():
		return
	_deferred = false
	if _art == null or not _built:
		return
	var fitting := _fitting
	if _replace_kept:
		# The gun kept from a same-weapon equip goes now, as the new one is built in its place.
		_replace_kept = false
		_clear_models()
		_holder.transform = _rest()
		_support_local = Vector3.INF
		_eject_local = Vector3.INF
		_wall_from = Vector3.INF
		_two_known = false
	var _res := _build_model(_art)
	if fitting != null:
		set_fitting(fitting)


func clear() -> void:
	_send_support(false)
	_clear_models()
	_deferred = false
	_replace_kept = false
	if _art != null and _art.changed.is_connected(_on_art_changed):
		_art.changed.disconnect(_on_art_changed)
	_art = null
	_two_known = false
	_id = &""


func equipped() -> StringName:
	return _id


# --- Being told what happened -----------------------------------------------

## A charged weapon's draw, 0 to 1, from the snapshot. Builds the ball on the first charge.
func on_charge(fraction: float) -> void:
	if fraction > 0.0 and _charge_fx == null and is_inside_tree() and effects:
		_charge_fx = AwFxPool.take_charge_fx()
		if _charge_fx == null:
			_charge_fx = ChargeFx.new()
		_charge_fx.name = "ChargeFx"
		_charge_fx.follow = muzzle_transform
		_charge_fx.with_light = false
		add_child(_charge_fx)
	if _charge_fx != null:
		_charge_fx.set_charge(fraction)
	_last_charge = fraction


## The charge ball, or null. For a suite.
func charge_fx() -> Node3D:
	return _charge_fx


## The weapon fired. [param recoil] is the pitch and yaw a behaviour asked for, and [param kind] a [AwWeaponNet] kind number. [param with_effects] draws the shot
## from this hand (flash, tracer, report): what a watcher sees of somebody else firing. It stands down when the carrier's own first-person rig is on this machine,
## because that rig already drew the shot from the view model's muzzle and a second report centimetres away is the same gun going off twice.
func on_fired(
	recoil: Vector2 = Vector2(0.5, 0.1),
	kind: int = AwWeaponNet.KIND_SHOT,
	with_effects: bool = true
) -> void:
	if not is_finite(recoil.x):
		return
	match kind:
		AwWeaponNet.KIND_SWING:
			swing()
		AwWeaponNet.KIND_THROW:
			throw()
		_:
			var carry := _person_carry()
			if carry != null:
				carry.call(&"fired")
			else:
				_kick = minf(_kick + recoil.x * 0.008 * RECOIL_SHARE, 0.08)

	if with_effects and effects and is_inside_tree() and not _carrier_draws_its_own():
		if _charge_fx != null:
			_charge_fx.note_fired()
		var shot := shot_transform()
		_shot_fx().play_remote(kind, shot, -shot.basis.z, _id, _last_charge)
		if kind == AwWeaponNet.KIND_SHOT and _art != null and _art.ejects and _weapon != null:
			var drawn := _weapon.global_transform.basis.get_scale()
			_shot_fx().play_eject(eject_transform(), _id, _art.eject_speed,
					(absf(drawn.x) + absf(drawn.y) + absf(drawn.z)) / 3.0)


## [method on_fired] with the carrier's [param eye] and [param aim] (world, unit): the flash and tracer start at the drawn
## muzzle and fly to the point the carrier aims at ([method shot_transform]). For a game that knows where somebody else
## looks: their gun carried low no longer shoots its tracer into the floor.
func on_fired_at(recoil: Vector2, kind: int, eye: Vector3, aim: Vector3) -> void:
	if eye.is_finite() and aim.is_finite():
		_shot_eye = eye
		_shot_aim = aim
	on_fired(recoil, kind, true)
	_shot_aim = Vector3.ZERO


## The carrier's eye and aim for the next shot's effects ([method AwWorldModel.on_fired_at]); a zero aim draws along the barrel.
var _shot_eye := Vector3.ZERO
var _shot_aim := Vector3.ZERO
## Metres the drawn muzzle may sit from the carrier's eye and still start the shot: anywhere a carried gun is, from the
## shoulder to the thigh. Further (a model not yet placed, a hand mid swap at the origin) the shot starts
## [member aim_muzzle_ahead] out along the aim from the eye instead. At 0.45 m off the aim line, a gun carried low or a
## pump shotgun's kicked muzzle started its tracer from ahead of the eye, and outside views saw it come out of the air
## above the gun and climb (FC judge, SMG and shotgun outside views, #22266).
@export_range(0.0, 5.0, 0.01) var aim_muzzle_reach: float = 1.6
## Metres ahead of the eye a shot drawn from the aim starts when the drawn muzzle is too far from the eye.
@export_range(0.0, 2.0, 0.01) var aim_muzzle_ahead: float = 0.55
## Metres along the carrier's aim the shot from the muzzle heads for: the muzzle sits below and beside the aim line, so
## a tracer from it parallel to the aim would pass under the crosshair; it converges on the aim line this far out.
@export_range(1.0, 200.0, 0.5) var aim_converge: float = 25.0


## Where a shot's flash and tracer start and which way they fly (-Z): the barrel's muzzle and direction, or with an aim set
## ([method AwWorldModel.on_fired_at]) from the drawn muzzle toward [member aim_converge] out along that aim (from ahead of
## the eye when the muzzle is further than [member aim_muzzle_reach] from it).
## A remote gun carried low pointed its barrel at the floor and drew every tracer and flash glow there (FC judge, SMG floor glow).
func shot_transform() -> Transform3D:
	var muzzle := muzzle_transform()
	if _shot_aim.is_zero_approx():
		return muzzle
	var aim := _shot_aim.normalized()
	var from := muzzle.origin
	var dir := aim
	# Placed or not is the grip's question, not the muzzle's: a long gun carried at the hip has its muzzle a metre and more from the
	# eye while it is drawn exactly there, and the test on the muzzle sent that flash and tracer to a point ahead of the head (FC judge
	# rm14, LMG D3: "flash at head height left of the helmet while the gun is held at the hip"). A hand mid swap at the origin is
	# far from the eye at the grip as well.
	var grip := _holder.global_position if _holder != null and _holder.is_inside_tree() else from
	if not from.is_finite() or not grip.is_finite() or grip.distance_to(_shot_eye) > aim_muzzle_reach:
		from = _shot_eye + aim * aim_muzzle_ahead
	else:
		var to := _shot_eye + aim * aim_converge - from
		if to.dot(aim) > 0.0:
			dir = to.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	return Transform3D(Basis.looking_at(dir, up), from)



## Plays [constant SWING_KEYS] from the top: what [method on_fired] does with a swing. A swing
## during a swing starts again, which is what a second strike looks like.
func swing() -> void:
	_start_action(SWING_KEYS, SWING_SECONDS, false)


## Plays [constant THROW_KEYS]: what [method on_fired] does with a throw. Also starts the slash
## overlay on the person this hangs from, if it hangs from one.
func throw() -> void:
	var person := _person()
	if _art != null and _art.pose == AwWeaponArtTable.POSE_THROWN:
		_start_action(LOB_KEYS, LOB_SECONDS, true)
		_action_release = LOB_RELEASE
		_action_back = LOB_BACK
		_action_back_scale = LOB_BACK_SCALE
		_ask_release(person)
		return
	_start_action(THROW_KEYS, THROW_SECONDS, true)
	if person != null:
		person.call(&"swing", &"slash")


## How far through the swing or throw playing, 0 to 1; 1 when none is.
func action_fraction() -> float:
	return _action


func _start_action(keys: Array, seconds: float, hides: bool) -> void:
	_action_keys = keys
	_hold_keys_dirty = true
	_batch_keys_dirty = true
	_action_seconds = seconds
	_action_hides = hides
	_action_release = THROW_RELEASE
	_action_back = THROW_BACK
	_action_back_scale = 1.0
	_action = 0.0
	# The kick a swing used to be is not added to the cut: a knife pushed back along its own
	# blade as it strikes reads as the hand flinching.
	_kick = 0.0


## Whether the character is mid-switch. Hides the model while they are, if asked to.
func on_switching(switching: bool) -> void:
	_switching = switching
	_tell_carry()
	if hide_while_switching:
		visible = not switching


## Whether the character is aiming down the sights: the person's carry shoulders the gun while it is on.
func on_aiming(aiming: bool) -> void:
	var carry := _person_carry()
	if carry != null:
		carry.set(&"raised", aiming)


## Whether the character is reloading (the replicated flag): plays the watcher's reload while it is on.
func on_reloading(reloading: bool) -> void:
	if reloading and not _reloading:
		_reload_time = 0.0
		_reload_period = _cycle_seconds()
		_detach_magazine()
	_reloading = reloading
	_tell_carry()


## One cycle of the support hand: the weapon's whole reload, or one round of a reload by the round.
func _cycle_seconds() -> float:
	var def: GSWeaponDef = AwWeaponCatalogue.shared().get_def(_id) if _id != &"" else null
	if def == null or def.reload_ticks <= 0:
		return 1.5
	var rate := float(def.authored_tick_rate) if def.authored_tick_rate > 0 else float(AwWeaponCatalogue.TICK_RATE)
	return clampf(float(def.reload_ticks) / rate, 0.4, 6.0)


## The model was missing at equip while a late addon group was on its way: built again once the group is mounted.
var _late_wait := false
var _late_failed := false
## A deferred build replaces the gun still shown from before a same-weapon [method equip].
var _replace_kept := false


## One frame of the gun however it is ticked.
func _tick(delta: float) -> void:
	if _budget_frame != Engine.get_process_frames() or _budget_spent == 0:
		var _topped := AwModelSpares.pump()
	if _late_wait and not AwModelCache.late_pending():
		# The group is mounted now.
		_late_wait = false
		var fresh := AwWeaponArtTable.upgraded(_art)
		if fresh != null:
			equip(fresh)
		elif _late_failed:
			_deferred = _art != null
	if _deferred:
		_build_deferred()
	# Hidden (the local player's own, a switch), one frame lets go of the support hand, then the
	# time is banked and spent in one step when it shows: every step clamps or converges, and a
	# hidden gun was still probing walls and asking the body for its sprint every frame.
	if not visible:
		if _hidden_for >= 0.0:
			_hidden_for += delta
			return
		_hidden_for = 0.0
		advance(delta)
		return
	if _hidden_for > 0.0:
		delta += _hidden_for
	_hidden_for = -1.0
	advance(delta)


## Seconds banked while hidden; below zero while shown.
var _hidden_for := -1.0


## One frame of the hand, [param delta] seconds long. [method _tick] calls it; a tool that
## freezes processing (`tools/world_sheet.gd`) calls it with a fixed step, so a frame is the
## same picture on every machine.
func advance(delta: float) -> void:
	if Engine.is_editor_hint() or not _built or _holder == null:
		return
	if not is_finite(delta) or delta < 0.0:
		return

	# Run by the ticker with its native batch: the support hand and the pose go into a row (see _post_row).
	var via: Node = _batch_via if native_hold else null
	_row_flags = 0
	_reload_blend = move_toward(_reload_blend, 1.0 if _reloading else 0.0, delta / 0.2)
	_reload_time += delta
	_follow_person(via != null)
	_advance_wall(delta)
	if _wall_amount <= 0.0 and _wall_was and _kick <= 0.00001:
		_wall_was = false
	elif _wall_amount > 0.0:
		_wall_was = true
	var told := _inspect_told
	_inspect_told = false
	var looked := _inspect_turn(delta, told)
	var looking := _inspect_shown > 0.0
	if not _wall_was and _kick <= 0.00001 and _action >= 1.0 and _sprint <= 0.0 and not _sprint_was_on and _reload_blend <= 0.0 \
			and not _reloading and not looking and not _inspect_was_on:
		if _row_flags != 0:
			_post_row(via, looked, false)
		return
	_inspect_was_on = looking
	_sprint_was_on = _sprint > 0.0

	# Decayed rather than sprung. A watcher cannot see an overshoot at twenty metres, so
	# the spring the view model runs would be arithmetic nobody ever sees the result of.
	_kick = move_toward(_kick, 0.0, _kick * 12.0 * delta + 0.0002)

	var acting := _action < 1.0
	if acting:
		_action = minf(1.0, _action + delta / maxf(_action_seconds, 0.01))
	if via != null:
		_show_in_hand(not (_action_hides and _action >= THROW_RELEASE and _action < THROW_BACK))
		_row_flags |= ROW_POSE | (ROW_ACTING if acting else 0) | (ROW_LOOKING if looking else 0)
		_post_row(via, looked, true)
		return
	if native_hold and _hold_kernel() != null:
		_show_in_hand(not (_action_hides and _action >= THROW_RELEASE and _action < THROW_BACK))
		_holder.transform = _hold_natively(acting, looking, looked)
		_finish_frame()
		return

	var turn := Basis.IDENTITY
	var moved := Vector3.ZERO
	if acting:
		var at := AwWeaponPose.sample_keys(_action_keys, _action)
		moved = at[0]
		var degrees: Vector3 = at[1]
		turn = Basis.from_euler(Vector3(
			deg_to_rad(degrees.x), deg_to_rad(degrees.y), deg_to_rad(degrees.z)
		))
	elif looking:
		moved = looked[0]
		var looked_degrees: Vector3 = looked[1]
		turn = Basis.from_euler(Vector3(
			deg_to_rad(looked_degrees.x), deg_to_rad(looked_degrees.y), deg_to_rad(looked_degrees.z)
		))
	_show_in_hand(not (_action_hides and _action >= _action_release and _action < _action_back))
	var grown := _regrown(_action_hides, _action)
	if grown < 1.0:
		turn = turn.scaled(Vector3.ONE * grown)
	if _reload_blend > 0.0 and _carry == null:
		var share := smoothstep(0.0, 1.0, _reload_blend)
		moved += RELOAD_DIP * share
		turn = turn * Basis.from_euler(RELOAD_TURN * share * (PI / 180.0))

	# About the grip, which is where the hand is: the rest transform's origin.
	var rest := _rest()
	_sprint_carry()
	var low := Basis.from_euler(Vector3(-deg_to_rad(_wall_amount * wall_tilt_per_m), 0.0, 0.0))
	_holder.transform = Transform3D(
		low * _sprint_turn * turn * rest.basis, rest.origin + moved + _sprint_offset + Vector3(0.0, 0.0, _kick + _wall_amount)
	)
	_finish_frame()


## The kernel when [member native_hold] may use it: made once through [ClassDB], null without the library.
func _hold_kernel() -> Object:
	if _hold_native == null and not _hold_tried:
		_hold_tried = true
		if ClassDB.class_exists(&"GSSimWorldHold"):
			_hold_native = ClassDB.instantiate(&"GSSimWorldHold")
	return _hold_native


## The holder's transform from the kernel, given what the script settled this frame; the same inputs the script path reads.
func _hold_natively(acting: bool, looking: bool, looked: Array[Vector3]) -> Transform3D:
	if _hold_keys_dirty:
		_hold_keys_dirty = false
		_hold_native.call(&"set_keys", _key_rows(_action_keys))  # perf-lint: allow dynamic_call GSSimWorldHold is made through ClassDB (optional library); keys change per action
	var sprint := _sprint if _art != null else 0.0
	var sprint_offset := Vector3.ZERO
	var sprint_degrees := Vector3.ZERO
	if sprint > 0.0:
		var carry := _sprint_world()
		sprint_offset = carry[0]
		sprint_degrees = carry[1]
	return _hold_native.call(&"hold", acting, _action, looking, looked[0], looked[1],  # perf-lint: allow dynamic_call GSSimWorldHold is made through ClassDB (optional library)
		_reload_blend if _carry == null else 0.0, _rest(), sprint, sprint_offset, sprint_degrees,
		_wall_amount * wall_tilt_per_m, _kick + _wall_amount)


## The art's sprint carry at full blend: its own offset and degrees, or its pose's. Needs [member _art].
func _sprint_world() -> Array[Vector3]:
	var own_offset := _art.sprint_world_offset.is_finite()
	var own_turn := _art.sprint_world_rotation.is_finite()
	var base: Array = AwWeaponArtTable.sprint_world(_art.pose) if not (own_offset and own_turn) else _NO_SPRINT  # perf-lint: allow untyped_array AwWeaponArtTable.sprint_world's row
	_sprint_world_out[0] = _art.sprint_world_offset if own_offset else base[0]
	_sprint_world_out[1] = _art.sprint_world_rotation if own_turn else base[1]
	return _sprint_world_out


## [method _sprint_world]'s answer, refilled each call: [offset, degrees]. Read it before the next call.
var _sprint_world_out: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


## The art said it changed ([signal Resource.changed]; an edit that should show live calls its
## [method Resource.emit_changed], since plain property sets do not): the batch slot gets the rest pose and sprint
## carry again on the next row. The script and single-kernel holds read the art every frame already.
func _on_art_changed() -> void:
	_batch_art_set = false
	_two_known = false


## Posts this frame's row to the ticker [param via]: the support hand when [member _row_flags] asks for it, and the
## holder's pose when [param posed] (the same inputs [method _hold_natively] passes). The slot is told about a new
## person, art, support point or action keys first. The ticker's step runs it and calls [method _finish_frame].
func _post_row(via: Variant, looked: Array[Vector3], posed: bool) -> void:
	var batch: Object = via.batch
	if _batch_slot < 0 or batch != _batch:
		_batch = batch
		_batch_slot = batch.call(&"open", _holder)  # perf-lint: allow dynamic_call GSSimWorldHoldBatch is optional (ClassDB); once per slot
		_batch_person = null
		_batch_art_set = false
		_batch_keys_dirty = true
		_hold_row.resize(ROW_SIZE)
		if not via.support_keys_set:
			via.support_keys_set = true
			batch.call(&"set_support_keys", _key_rows(RELOAD_SUPPORT_KEYS))  # perf-lint: allow dynamic_call once per batch
	if _row_flags & ROW_SUPPORT and _owner_cache != _batch_person:
		_batch_person = _owner_cache
		batch.call(&"set_person", _batch_slot, _owner_cache)  # perf-lint: allow dynamic_call only when the person changes
	if not _batch_art_set or _art != _batch_art or _support_local != _batch_support:
		_batch_art_set = true
		_batch_art = _art
		_batch_support = _support_local
		var carry: Array[Vector3] = _sprint_world() if _art != null else _NO_CARRY
		batch.call(&"set_art", _batch_slot, _rest(), carry[0], carry[1], _support_local)  # perf-lint: allow dynamic_call only when the art changes
	if posed and _batch_keys_dirty:
		_batch_keys_dirty = false
		batch.call(&"set_keys", _batch_slot, _key_rows(_action_keys))  # perf-lint: allow dynamic_call only when the action keys change
	_hold_row[0] = _batch_slot
	_hold_row[1] = _row_flags
	if posed:
		var moved: Vector3 = looked[0]
		var degrees: Vector3 = looked[1]
		_hold_row[2] = _action
		_hold_row[3] = moved.x
		_hold_row[4] = moved.y
		_hold_row[5] = moved.z
		_hold_row[6] = degrees.x
		_hold_row[7] = degrees.y
		_hold_row[8] = degrees.z
		_hold_row[9] = _reload_blend if _carry == null else 0.0
		_hold_row[10] = _sprint if _art != null else 0.0
		_hold_row[11] = _wall_amount * wall_tilt_per_m
		_hold_row[12] = _kick + _wall_amount
	_hold_row[13] = _reload_blend
	_hold_row[14] = _reload_time
	_hold_row[15] = _reload_period
	via.post(self, _hold_row, posed)


## Action keys as the kernels take them: seven floats a key (time, position, degrees).
static func _key_rows(keys: Array) -> PackedFloat64Array:  # perf-lint: allow untyped_array key rows mix a float and Vectors
	var rows := PackedFloat64Array()
	rows.resize(keys.size() * 7)
	var i := 0
	for key: Array in keys:  # perf-lint: allow untyped_array key rows mix a float and Vectors
		var pos: Vector3 = key[1]
		var rot: Vector3 = key[2]
		rows[i] = float(key[0])
		rows[i + 1] = pos.x
		rows[i + 2] = pos.y
		rows[i + 3] = pos.z
		rows[i + 4] = rot.x
		rows[i + 5] = rot.y
		rows[i + 6] = rot.z
		i += 7
	return rows


## The frame's end on either path: the magazine follows the hand, and goes back into the gun once the reload is over.
func _finish_frame() -> void:
	_carry_reload_pose()
	_move_magazine()
	_move_round()
	if _mag != null and _reload_blend <= 0.0 and not _reloading:
		# Seated again and the reload over: the gun is one mesh once more (its own node put back on its seat).
		if _mag_own and is_instance_valid(_mag):
			_mag.transform = _mag_local
		else:
			MagCarve.merge_back(_mag)
		_mag = null
		_mag_own = false


## Follows the support hand while it has the magazine: out of the well at a quarter of the cycle, down to the belt and back up with the fresh one, seated at three quarters.
## In the hand, not under the gun: dropped straight down from the well, the magazine hung in the air beside the hand meant to hold it.
## Its middle goes to the support hand's point as the hand leaves the well.
func _move_magazine() -> void:
	if _mag == null or not is_instance_valid(_mag):
		return
	_mag.transform = _mag_local
	var f := reload_fraction()
	if f < 0.25 or f >= 0.75 or not _reloading:
		return
	var at: Vector3 = AwWeaponPose.sample_keys(RELOAD_SUPPORT_KEYS, f)[0]
	var mesh := _mag as MeshInstance3D
	var middle := _mag.global_transform * (mesh.mesh.get_aabb().get_center() if mesh != null and mesh.mesh != null else Vector3.ZERO)
	var w := smoothstep(0.0, 0.3, clampf(at.y, 0.0, 1.0))
	_mag.global_position += (_support_world() - middle) * w
	# Out of the well it hangs long side down in the hand: kept at its seated turn, a gun tipped for the reload held the SMG's
	# magazine level beside the barrel, and the gun read as double-barrelled (FC judge rm14 smg D3).
	if mesh == null or mesh.mesh == null or w <= 0.0:
		return
	var box := mesh.mesh.get_aabb()
	var axis := Vector3.UP if box.size.y >= maxf(box.size.x, box.size.z) else (Vector3.RIGHT if box.size.x >= box.size.z else Vector3.BACK)
	var long := (_mag.global_basis * axis).normalized()
	var down := Vector3.DOWN if long.dot(Vector3.DOWN) >= 0.0 else Vector3.UP
	if long.dot(down) > 0.9999:
		return
	var turn := Basis(Quaternion.IDENTITY.slerp(Quaternion(long, down), w))
	var centre := _mag.global_transform * box.get_center()
	var g := _mag.global_transform
	_mag.global_transform = Transform3D(turn * g.basis, centre + turn * (g.origin - centre))


## A carried gun's reload pose (the person's carry holds the gun): lowered off the shoulder and rolled a little about its own barrel, with no
## pitch. The hand's own reload turn pitches the muzzle down about the grip, which lifts the rear: a launcher's flared bell went up onto
## the head (FC judge rm14 launcher D3). Added after the hold on either path, so the native and the script hold stay the same.
const CARRY_RELOAD_DIP := Vector3(0.0, -0.06, 0.02)
const CARRY_RELOAD_ROLL := 20.0


func _carry_reload_pose() -> void:
	if _carry == null or _reload_blend <= 0.0 or _holder == null:
		return
	var share := smoothstep(0.0, 1.0, _reload_blend)
	_holder.transform = Transform3D(
		_holder.transform.basis * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(CARRY_RELOAD_ROLL) * share),
		_holder.transform.origin + CARRY_RELOAD_DIP * share)


## Reload styles whose round is carried to the gun in the support hand and shown to a watcher.
const ROUND_STYLES: Array[StringName] = [&"rocket_muzzle", &"rear_tube"]
const ROUND_FROM := 0.25
const ROUND_TO := 0.7
var _round: Node3D = null
var _round_art: AwWeaponVisual = null
var _round_part := &""


## Builds the reload round when there is none or the art's changed (once per equip, not per frame); false when it has no part.
func _ensure_round() -> bool:
	if _round != null and is_instance_valid(_round) and _round_art == _art:
		return true
	var part := StringName(str(_art.reload.get("round", "rocket")))
	if _round != null and is_instance_valid(_round):
		_round.queue_free()
	_round_part = part
	_round_art = _art
	_round = RoundParts.build(_round_part)
	if _round == null:
		return false
	RoundParts.make_matte(_round)
	add_child(_round)
	return true


## The round a muzzle-loaded launcher is reloaded with, held at the support hand's point from a quarter to 0.7 of the cycle and gone once loaded.
## The watcher saw the launcher stay shouldered with empty hands (FC judge rm14 launcher D2).
func _move_round() -> void:
	var f := reload_fraction()
	var want := _reloading and _art != null and _weapon != null and _support_local.is_finite() and f >= ROUND_FROM and f < ROUND_TO \
		and RoundStyle.style_of(_art) in ROUND_STYLES
	if not want:
		if _round != null and _round.visible:
			_round.visible = false
		return
	if not _ensure_round():
		return
	var drawn := _weapon.global_basis.get_scale()
	var size := clampf((absf(drawn.x) + absf(drawn.y) + absf(drawn.z)) / 3.0, 0.7, 1.6)
	# Warhead toward the muzzle, in the hand's middle (the part stands along +Y with its nozzle at the origin, 43 cm long).
	var along := muzzle_direction()
	var turn := Basis(Quaternion(Vector3.UP, along)).scaled(Vector3.ONE * size)
	_round.global_transform = Transform3D(turn, _support_world() - turn * Vector3(0.0, 0.2, 0.0))
	_round.visible = true


## The magazine's long side's turn from the world's vertical, degrees, while it is in the support hand; -1 when none is.
func magazine_tilt() -> float:
	if _mag == null or not is_instance_valid(_mag) or not _reloading:
		return -1.0
	var f := reload_fraction()
	if f < 0.35 or f >= 0.65:
		return -1.0
	var mesh := _mag as MeshInstance3D
	if mesh == null or mesh.mesh == null:
		return -1.0
	var box := mesh.mesh.get_aabb()
	var axis := Vector3.UP if box.size.y >= maxf(box.size.x, box.size.z) else (Vector3.RIGHT if box.size.x >= box.size.z else Vector3.BACK)
	return rad_to_deg(acos(absf((_mag.global_basis * axis).normalized().dot(Vector3.UP))))


func _clear_models() -> void:
	if _round != null and is_instance_valid(_round):
		_round.queue_free()
	_round = null
	_mag = null
	_mag_own = false
	if _weapon != null:
		_weapon.queue_free()

	for node in _attachments:
		node.queue_free()

	_weapon = null
	_attachments.clear()
	_dressed = {}
	_fitting = null
	_fit_code = -1
	_kick = 0.0
	_action = 1.0


func describe() -> Dictionary:
	return {
		"equipped": String(_id),
		"has_model": _weapon != null,
		"attachments": _attachments.size(),
		"attached": get_parent() != null,
		"mount": String(mount),
		"action": snappedf(_action, 0.01),
		"reload": snappedf(reload_fraction(), 0.01),
	}
