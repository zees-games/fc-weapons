@tool
class_name AwWorldModel
extends "aw_world_model_reload.gd"

## The weapon everybody [i]else[/i] sees, hanging off a character's hand. Not a second copy of [AwViewModel]: a view model is drawn on top of the world at an exaggerated scale for one viewer,
## a world model is depth-tested, casts a shadow, is the right size, and thirty can be on screen. It attaches by duck typing (`attach_to` takes any node answering `attachment(point)`; no character class
## is named, as a missing `class_name` breaks every script that mentions it). Recoil is a fraction of the first-person kick, enough to tell a watcher the gun went off.

# No CHANNEL: a drawer. Its one failure, a model that will not load, is reported once by
# AwModelCache and handed back as a GSResult; "nowhere to attach" is headless, not wrong.

const _WorldScope := preload("aw_scope_housing.gd")
const _ReloadHeard := preload("aw_reload_heard.gd")
var _heard: _ReloadHeard = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_EXIT_TREE:
		_draws_own_epoch = -1
		_owner_ok = false
		_wall_carrier_known = false
		_wake()
		if what == NOTIFICATION_ENTER_TREE:
			_run_stopped()  # a build deferred while the gun was out of the tree
	elif what == NOTIFICATION_PREDELETE:
		if is_instance_valid(_idle_by):
			_idle_by.forget(get_instance_id())
		if _seq_slot >= 0 and is_instance_valid(_seq_driver):
			_seq_driver.core.call(&"close", _seq_slot)
			_seq_slot = -1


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
	_wake()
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
		_replace_kept = true
		_defer_build()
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

	if art.id != _id:
		_seated_in = true
	_id = art.id
	_holder.transform = _rest()
	_support_local = Vector3.INF
	_eject_local = Vector3.INF
	_two_art = false

	if not art.has_model():
		return GSResult.success(null)

	_late_wait = AwModelCache.late_pending()
	_late_failed = false
	# A waiting spare costs nothing, so it is not held to the frame's budget.
	if not AwModelSpares.has(art.model_path) and not _budget_left():
		_defer_build()
		return GSResult.success(null)

	return _build_noted(art)


## Builds [param art]'s model, noting a miss for the late group's mount, which only the frame notices.
func _build_noted(art: AwWeaponVisual) -> GSResult:
	var built := _build_model(art)
	_late_failed = not built.ok
	_run_stopped()
	return built


## Leaves the model for a later frame, starting a stopped gun's frame to build it.
# hot-script: runs once as a build is put off, only a flag and a list membership
func _defer_build() -> void:
	_deferred = true
	_run_stopped()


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
	_build_seated(art)

	_apply_shadows()
	_apply_matte(art)
	_support_local = _support_point_for(art)
	_place_fore_end()
	_support_changed()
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
		_two_art = false
	var _res := _build_noted(_art)
	if fitting != null:
		set_fitting(fitting)


func clear() -> void:
	_wake()
	_send_support(false)
	_clear_models()
	_deferred = false
	_late_wait = false
	_replace_kept = false
	if _art != null and _art.changed.is_connected(_on_art_changed):
		_art.changed.disconnect(_on_art_changed)
	_art = null
	_two_art = false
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
			# A gun a carry holds is driven by the carry's bash, hands and all: the model's own swing on top turned it out of them.
			var holder := _person_carry() if carry_class(_art) != null else null
			if holder != null and holder.has_method(&"bashed"):  # perf-lint: allow dynamic_call an older gs-player-char has no gun bash
				holder.call(&"bashed")  # perf-lint: allow dynamic_call once per strike
			else:
				swing()
		AwWeaponNet.KIND_THROW:
			throw()
		_:
			_set_seated(false)
			var carry := _person_carry()
			if carry != null:
				carry.call(&"fired")
			else:
				_wake()
				_kick = minf(_kick + recoil.x * 0.008 * RECOIL_SHARE, 0.08)

	if with_effects and effects and is_inside_tree() and not _carrier_draws_its_own():
		if _charge_fx != null:
			_charge_fx.note_fired()
		var shot := shot_transform()
		_shot_fx().suppressed = AwAttachmentPack.suppresses(_fitting)
		_shot_fx().report_scale = AwAttachmentPack.report_scale_for(_fitting)
		_shot_fx().flash_hidden = AwAttachmentPack.hides_flash(_fitting)
		# The flash rides the barrel: the carry raises and kicks the gun after this, which left the flash under it. Not for a shot drawn from ahead of the eye.
		var barrel := muzzle_transform if shot.origin.is_equal_approx(muzzle_transform().origin) else Callable()
		_shot_fx().barrel_node = _weapon if is_visible_in_tree() else null
		_shot_fx().carrier = _weapon
		_shot_fx().play_remote(kind, shot, -shot.basis.z, _id, _last_charge, barrel)
		if kind == AwWeaponNet.KIND_SHOT and _art != null and _art.ejects and _weapon != null:
			var drawn := _weapon.global_transform.basis.get_scale()
			_shot_fx().play_eject(eject_transform(), _id, _art.eject_speed,
					(absf(drawn.x) + absf(drawn.y) + absf(drawn.z)) / 3.0, eject_follow())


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
## Metres the drawn muzzle may sit from the carrier's eye and still start the shot (shoulder to thigh). Further (an unplaced
## model, a hand mid swap at the origin) the shot starts [member aim_muzzle_ahead] out along the aim from the eye instead.
## Too tight a limit (0.45 m off the aim line) makes low or kicked guns' tracers start in the air above them.
@export_range(0.0, 5.0, 0.01) var aim_muzzle_reach: float = 1.6
## Metres ahead of the eye a shot drawn from the aim starts when the drawn muzzle is too far from the eye.
@export_range(0.0, 2.0, 0.01) var aim_muzzle_ahead: float = 0.55
## Metres along the carrier's aim the shot from the muzzle heads for: the muzzle sits below and beside the aim line, so
## a tracer from it parallel to the aim would pass under the crosshair; it converges on the aim line this far out.
@export_range(1.0, 200.0, 0.5) var aim_converge: float = 25.0


## Where a shot's flash and tracer start and fly (-Z): the muzzle and barrel, or with an aim set ([method AwWorldModel.on_fired_at])
## from the drawn muzzle toward [member aim_converge] along it (from ahead of the eye past [member aim_muzzle_reach]).
## Else a gun carried low draws every tracer and glow into the floor.
func shot_transform() -> Transform3D:
	var muzzle := muzzle_transform()
	if _shot_aim.is_zero_approx():
		return muzzle
	var aim := _shot_aim.normalized()
	var from := muzzle.origin
	var dir := aim
	# Placed or not is judged at the grip, not the muzzle: a long hip-held gun's muzzle is over a metre from the eye while
	# drawn right there, and testing it puts flash and tracer ahead of the head. A hand mid swap at the origin is far at
	# the grip too.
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
		if _awake_by != null:
			_awake_by.awake.call(&"set_throw", _awake_slot, LOB_RELEASE, LOB_BACK, LOB_BACK_SCALE)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); once per throw
		_ask_release(person)
		return
	_start_action(THROW_KEYS, THROW_SECONDS, true)
	if person != null:
		person.call(&"swing", &"slash")


## How far through the swing or throw playing, 0 to 1; 1 when none is.
func action_fraction() -> float:
	_pull_awake()
	return _action


func _start_action(keys: Array, seconds: float, hides: bool) -> void:
	if _awake_by != null:
		_awake_by.awake.call(&"start_action", _awake_slot, _key_rows(keys), seconds, hides)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); once per action
	else:
		_wake()
	_action_keys = keys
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
	_seat_on_reload(reloading)
	if reloading and not _reloading:
		_reload_time = 0.0
		_reload_period = _cycle_seconds()
		_detach_magazine()
		var _sequenced := _open_sequence()
		if reload_heard:
			_hear_reload()
	elif _reloading and not reloading and _seq_slot >= 0:
		_close_sequence()
		_rest_support()
	if reloading != _reloading:
		if _awake_by != null:
			_awake_by.awake.call(&"set_reloading", _awake_slot, reloading, _reload_period)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); as a reload starts or ends
		else:
			_wake()
	_reloading = reloading
	_run_stopped()
	if _awake_by != null:
		_tell_parts()
	_tell_carry()


func _hear_reload() -> void:
	if _heard == null:
		_heard = _ReloadHeard.new()
		add_child(_heard)
	_heard.begin(self, _id, _art)


## One cycle of the support hand: the weapon's whole reload, or one round of a reload by the round.
func _cycle_seconds() -> float:
	var def: GSWeaponDef = AwWeaponCatalogue.shared().get_def(_id) if _id != &"" else null
	if def == null or def.reload_ticks <= 0:
		return 1.5
	var rate := float(def.authored_tick_rate) if def.authored_tick_rate > 0 else float(AwWeaponCatalogue.TICK_RATE)
	return clampf(float(def.reload_ticks) / rate, 0.4, 6.0)


var _late_failed := false
## A deferred build replaces the gun still shown from before a same-weapon [method equip].
var _replace_kept := false


## What a frame does before the guns' own: the spare models are topped up.
func _awake_frame() -> void:
	if _budget_frame != Engine.get_process_frames() or _budget_spent == 0:
		var _topped := AwModelSpares.pump()


## The library's hold on this gun for [method advance]; made by the first call.
var _by_hand: WorldTicks = null
var _only_self: Array[Node] = []


## One frame of the hand, [param delta] seconds long, outside the tree's own frames. A tool that
## freezes processing (`tools/world_sheet.gd`) calls it with a fixed step, so a frame is the
## same picture on every machine.
func advance(delta: float) -> void:
	if Engine.is_editor_hint() or not _built or _holder == null:
		return
	if not is_finite(delta) or delta < 0.0:
		return
	if _by_hand == null:
		_make_by_hand()
	_by_hand.advance_all(_only_self, delta)


func _make_by_hand() -> void:
	_only_self = [self]
	_by_hand = WorldTicks.new()
	_by_hand.by_hand = true
	_by_hand.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_by_hand, false, Node.INTERNAL_MODE_BACK)


## A gun still waiting for its late addon group: built again once that has settled.
func _finish_parts(ticks: Node) -> void:
	if _late_wait and AwModelCache.late_pending():
		ticks.post(self)
	elif _late_wait:
		_late_wait = false
		var fresh := AwWeaponArtTable.upgraded(_art)
		if fresh != null:
			equip(fresh)
		elif _late_failed:
			_deferred = _art != null


## The shared frame ([param ticks]) lists the gun again while its build waits.
func _wants_central(ticks: Node) -> bool:
	return not _tick(ticks)


## Gives the gun to the library ([param ticks] holds it from here), or to rest. True once no frame of it is left to run
## in script; false while a build waits for its frame.
func _tick(ticks: Node) -> bool:
	_finish_parts(ticks)
	if _deferred:
		_build_deferred()
		if _deferred:
			return false
	if not _built or _holder == null or _weapon == null:
		return _go_idle()
	var person := _person()
	if person != null:
		_tell_carry(person)
	else:
		_carry = null
	if _lies_idle():
		return _go_idle()
	if ticks.take_awake(self):
		return true
	_holder.transform = _rest()
	return _go_idle()


## The art said it changed ([signal Resource.changed]; an edit that should show live calls its
## [method Resource.emit_changed], since plain property sets do not): the gun is handed to the library again.
func _on_art_changed() -> void:
	if _weapon == null:
		_wake()
	else:
		_support_changed()


func _clear_models() -> void:
	_close_sequence()
	if _round != null and is_instance_valid(_round):
		_round.queue_free()
	_round = null
	if _seated != null and is_instance_valid(_seated):
		_seated.queue_free()
	_seated = null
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
