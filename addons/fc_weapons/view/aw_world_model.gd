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
# hot-script: rules runs once at load or setup: attach. Per-tick work here: WRITE IT IN RUST.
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
	return ClassDB.class_call_static(&"GSSimRigHooks", &"aw_equip", self, art)


# hot-script: runs once as a build is put off, only a flag and a list membership
## Builds a model [method equip] left for a later frame, and dresses it with the fitting set meanwhile.
func _build_deferred() -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"aw_deferred", self)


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
	ClassDB.class_call_static(&"GSSimRigHooks", &"aw_world_charge", self, fraction)


## The charge ball, or null. For a suite.
func charge_fx() -> Node3D:
	return _charge_fx


## The weapon fired. [param recoil] is the pitch and yaw a behaviour asked for, and [param kind] a [AwWeaponNet] kind number. [param with_effects] draws the shot
## from this hand (flash, tracer, report): what a watcher sees of somebody else firing. It stands down when the carrier's own first-person rig is on this machine,
## because that rig already drew the shot from the view model's muzzle and a second report centimetres away is the same gun going off twice.
# native-twin: GSSimRigHooks.world_fired
func on_fired(
	recoil: Vector2 = Vector2(0.5, 0.1),
	kind: int = AwWeaponNet.KIND_SHOT,
	with_effects: bool = true
) -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"world_fired", self, recoil, kind, with_effects)


## [method on_fired] with the carrier's [param eye] and [param aim] (world, unit): the flash and tracer start at the drawn
## muzzle and fly to the point the carrier aims at ([method shot_transform]). For a game that knows where somebody else
## looks: their gun carried low no longer shoots its tracer into the floor.
# native-twin: GSSimRigHooks.world_fired_at
func on_fired_at(recoil: Vector2, kind: int, eye: Vector3, aim: Vector3) -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"world_fired_at", self, recoil, kind, eye, aim)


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
# native-twin: GSSimRigHooks.world_line
func shot_transform() -> Transform3D:
	return ClassDB.class_call_static(&"GSSimRigHooks", &"world_line", self)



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
	_action_keys_native = GSSimWeaponArt.key_rows(keys)
	if _awake_by != null:
		_awake_by.awake.call(&"start_action", _awake_slot, _action_keys_native, seconds, hides)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); once per action
	else:
		_wake()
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
	GSSimRigPicture.world_switching(self, switching)


## Whether the character is aiming down the sights: the person's carry shoulders the gun while it is on.
func on_aiming(aiming: bool) -> void:
	var carry := _person_carry()
	if carry != null:
		carry.set(&"raised", aiming)


## Whether the character is reloading (the replicated flag): plays the watcher's reload while it is on.
func on_reloading(reloading: bool) -> void:
	GSSimRigPicture.world_reloading(self, reloading)


func _hear_reload() -> void:
	GSSimRigHooks.aw_hear_reload(self)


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


## The library's hold on this gun for [method advance]; made by the first call.
var _by_hand: WorldTicks = null
var _only_self: Array[Node] = []


## One frame of the hand, [param delta] seconds long, outside the tree's own frames. A tool that
## freezes processing (`tools/world_sheet.gd`) calls it with a fixed step, so a frame is the
## same picture on every machine.
func advance(delta: float) -> void:
	if Engine.is_editor_hint() or not _built or _holder == null:
		return
	if _by_hand == null:
		_make_by_hand()
	_by_hand.advance_all(_only_self, delta)
	_by_hand._models.clear()


func _make_by_hand() -> void:
	_only_self = [self]
	_by_hand = WorldTicks.new()
	_by_hand.by_hand = true
	_by_hand.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_by_hand, false, Node.INTERNAL_MODE_BACK)


## A late mount finished. Only the art change needs to re-enter the loader.
# hot-script: rules runs when the weapon model or its keys are built. Per-tick work here: WRITE IT IN RUST.
func _finish_late_mount() -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"aw_late", self)


## The art said it changed ([signal Resource.changed]; an edit that should show live calls its
## [method Resource.emit_changed], since plain property sets do not): the gun is handed to the library again.
func _on_art_changed() -> void:
	if _weapon == null:
		_wake()
	else:
		_cache_motion()
		_support_changed()


func _clear_models() -> void:
	ClassDB.class_call_static(&"GSSimRigHooks", &"aw_clear_models", self)


