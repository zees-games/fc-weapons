@tool
extends "aw_world_model_ticking.gd"

## [AwWorldModel]'s exports, constants and fields, split out to keep each file small.

## How much of a weapon's recoil a watcher sees.
const RECOIL_SHARE := 0.35

@export_group("Attachment")

## The attachment point on the character to hang from: any node answering `attachment(point)`.
## The name is the character rig's to define; `right_hand` is what gs-player-char ships.
@export var mount: StringName = &"right_hand"

@export_group("Behaviour")

## Hides the model while the character is switching weapons: the third-person counterpart of the view model's deploy,
## a visibility toggle, as nobody watching can tell a holster from a deploy at range.
@export var hide_while_switching: bool = true

## Whether a shot is drawn and heard from this hand. See [method on_fired].
@export var effects: bool = true

## Whether the report is heard, when [member effects] draws the shot. Off for a game that already plays a sound for somebody else's shot
## (two reports for one shot otherwise; turning [member effects] off would lose the flash and tracer). Set with `set(&"sounds", ...)` from a delivered game,
## because a shell built before this property existed fails to parse a pack that names it.
@export var sounds: bool = true

## Whether this gun's reload is heard from the gun (API 90): on for somebody else's, off for the player's own, whose
## view model already voices it. [method AwWeaponNet.apply] turns it on; a game presenting its own remotes sets it.
@export var reload_heard: bool = false

## Pulls the weapon back and holds it low when a wall is within the gun's length, so a watcher does not see it through the wall. Off switch for a game with its own.
@export var wall_response: bool = true:
	set(v):
		wall_response = v
		_wake()
## Physics layers the wall probe stops on; the carrier's own body is skipped, and so are other characters.
@export_flags_3d_physics var wall_mask: int = 0xFFFFFFFF:
	set(v):
		wall_mask = v
		_wake()
## Furthest the gun is pulled back, in metres.
@export_range(0.0, 1.0, 0.01) var wall_max_pull: float = 0.3:
	set(v):
		wall_max_pull = v
		_wake()
## Degrees the muzzle drops per metre of pull-back.
@export_range(0.0, 400.0, 1.0) var wall_tilt_per_m: float = 150.0
## Smoothing rate of the response, per second.
@export_range(0.5, 40.0, 0.5) var wall_rate: float = 12.0:
	set(v):
		wall_rate = v
		_wake()

## Microseconds one frame may spend building watchers' weapon models; 0 (the default) builds every one at once. A respawn on a map change equips every player in one tick
## (about 4 ms each): past the budget [method equip] records the weapon ([method equipped] answers at once) and builds its model on a later frame. The first build of a frame
## always goes ahead, so a single switch never waits. Presentation only: nothing a shot, a hit or the simulation reads comes from this node.
static var equip_budget_usec := 0
static var _budget_frame := -1
static var _budget_spent := 0

const WALL_ARM := 0.45
const WALL_MARGIN := 0.04
const WALL_PROBE_EVERY := 0.05

var _wall_amount: float = 0.0
var _wall_target: float = 0.0
## The pull handed to the person's carry ([code]carry.wall_pull[/code]) while it poses the gun, eased like [member _wall_amount].
var _carry_wall: float = 0.0
var _wall_clock: float = 0.0
var _wall_was: bool = false

## True while [member _art]'s model waits for a frame with [member equip_budget_usec] to spare.
var _deferred: bool = false
const ChargeFx := preload("aw_charge_fx.gd")
const CarryClass := preload("aw_carry_class.gd")
var _charge_fx: Node3D = null
var _last_charge := 0.0

var _fx: AwShotFx = null

## Recoil offset in metres and its decay, so a watcher sees the gun move when it fires.
var _kick: float = 0.0

## The swing or throw playing: its keys, its length, and how far through it is (1 is none).
var _action_keys: Array = []
var _action_seconds: float = SWING_SECONDS
var _action: float = 1.0
var _action_hides: bool = false

var _built: bool = false

## The person this hangs from (duck-typed, see [method _person]), the sprint carry blended in (read from
## it), and the support hand's place in the holder's space, [constant Vector3.INF] for one hand.
var _owner_cache: Object = null
## What the person answers, looked up once per person rather than every frame: [member _owner_ok] goes false on
## entering or leaving the tree (the only way the ancestors change), and the carry's checks are kept for the
## object last read. [member person_cache] off resolves all of it every frame (the old path, for parity checks).
static var person_cache := true
var _owner_ok := false
var _person_grips := false
var _carry_seen: Object = null
var _carry_seen_ok := false
## The reload and switch flags last written to [member _carry]; -1 unknown.
var _told_reloading := -1
var _told_switching := -1
## [method _sprint_carry]'s offset and turn for this frame.
var _sprint_offset := Vector3.ZERO
var _sprint_turn := Basis.IDENTITY
var _sprint: float = 0.0
## Whether [method advance] hands the holder's pose arithmetic (the action keys, the Euler turns, the reload dip, the sprint carry,
## the wall tilt and the compose) to GameSpice Sim's `GSSimWorldHold` when the library is loaded. Bit for bit the script's answer;
## off (or without the library) the script does it. Reached through [ClassDB] by name only.
static var native_hold := true
## This model's `GSSimWorldHold`, made on first use; [member _hold_tried] stops a second lookup without the library.
var _hold_native: Object = null
var _hold_tried := false
## The action keys changed since the kernel was last given them.
var _hold_keys_dirty := true
var _support_sent: bool = false
var _sprint_was_on: bool = false
## Whether `GSSimWorldHoldBatch` exists, looked up once: with it and [member native_hold], every gun joins the
## ticker ([code]aw_world_ticks.gd[/code]), which poses all holders in one native call a frame.
static var _batch_known := -1
## This frame's row for the ticker's batch (see [code]GSSimWorldHoldBatch.step[/code] for the layout) and its flags.
const ROW_SIZE := 16
const ROW_ACTING := 1
const ROW_LOOKING := 2
const ROW_POSE := 4
const ROW_SUPPORT := 8
var _hold_row := PackedFloat64Array()
var _row_flags := 0
## The batch holding this gun's slot (-1 none), and what the slot was last given: the person, the
## art (rest, sprint carry) and support point, the action keys.
var _batch: Object = null
var _batch_slot := -1
var _batch_person: Object = null
var _batch_art: Object = null
var _batch_support := Vector3.INF
var _batch_art_set := false
var _batch_keys_dirty := true

## The person's gun-arm carry (gs-player-char API 22's `GSHumanoidFigure.carry`, duck-typed), the weapon id its class was last set for, and whether the character is mid-switch.
## While there is one it draws the kick, the reload roll and the sprint. Whether a held gun hands them to it (off: the model's own kick and reload dip, the clip's arms):
## on by default; a bench turns it off to price the carry.
static var person_carry := true
var _carry: Object = null
var _carry_for: StringName = &"-"
var _switching: bool = false

## Bumped whenever a rig enters or leaves the tree or builds its shot effects, so each model's
## [method _carrier_draws_its_own] answer goes stale at once. -1 in [member _draws_own_epoch]: not asked yet.
static var rig_epoch: int:
	get:
		return AwWeaponRig.rig_epoch
	set(v):
		AwWeaponRig.rig_epoch = v
var _draws_own_epoch := -1
var _draws_own := false
## The carrier's rig [method _walk_for_carrier_fx] found (its effects built), or null; asked per shot whether it draws them.
var _draws_own_rig: Node = null

## The reload a watcher sees: whether one is on, its blend in and out, time into it and one cycle's length.
var _reloading: bool = false
var _reload_blend: float = 0.0
var _reload_time: float = 0.0
var _reload_period: float = 1.5
## This gun's slot in GSSimWorldReload while its own reload sequence plays (aw_world_model_reload.gd); -1 otherwise.
var _seq_slot := -1
