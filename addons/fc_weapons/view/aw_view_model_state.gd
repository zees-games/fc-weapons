@tool
extends Node3D

## State and constants of AwViewModel, split out for file size; no behaviour lives here.

var _source_art: AwWeaponVisual = null

var _aim_button_was: bool = false
var _arms: AwViewArms = null
var _light: DirectionalLight3D = null
## The fill light that faces the eye (see [member view_fill_energy]).
var _fill: DirectionalLight3D = null
var _animated: Node3D = null
var _aim_node: Node3D = null
var _holder: Node3D = null
var _weapon: Node3D = null
var _magazine: Node3D = null
## The scope glass of the equipped weapon (see aw_scope_glass.gd), or null: headless, or no scope.
var _scope_glass: Node3D = null
## A fitted optic replaced the model's own scope: its housing and glass are hidden and the glass is not driven (aw_view_model.gd).
var _own_scope_off := false
var _attachments: Array[Node3D] = []
var _sight: Node3D = null
## Rear aperture ring nodes of the weapon in hand (see aw_view_model.gd).
var _rear_rings: Array[Node3D] = []
## The fade last drawn on [member _rear_rings] (-1 none yet), so the walk over their meshes runs only when it changes.
var _ring_fade := -1.0
## The stock split off the gun in hand ([AwAdsStock]), faded out by the aim; null for a gun with no cut.
var _ads_stock: MeshInstance3D = null
## What the sight hole took out of the gun in hand (aw_sight_cut.gd's plugs), drawn at the hip and faded out by the aim.
var _sight_plugs: Array[MeshInstance3D] = []
## The aim the rings were last faded for, to tell a raise from a lower.
var _ring_aim_last := 0.0

## Weapons put away, built and ready ([code]aw_equip_cache.gd[/code]); [member cache_equips] says whether switching keeps them.
const EquipCache := preload("aw_equip_cache.gd")
const AwFeedKeys := preload("aw_feed_keys.gd")
var _equip_cache := EquipCache.new()
## The key the weapon in hand was built under, and what a fresh build of it looked like: set once [method equip] has built it all, "" otherwise (a prewarm, a half-built weapon).
var _build_key := ""
var _build_shape := {}
## True while [method equip] has put a kept build back instead of making one.
var _reused := false
## True inside [method prewarm]: what it builds is not kept in this view's own cache.
var _prewarming := false
## Builds a prewarm finished, kept for every view model of the process: a spare view under the loading cover builds them, and the
## player's own view takes one the first time it equips that weapon, so that equip is a put-back, not a 30-100 ms sight fit and cut.
## Keyed like [member _equip_cache], so a view whose rules or finish differ from the spare's never takes one. 0 limit: keeps every one.
static var prewarmed: RefCounted:
	get:
		if _prewarm_store == null:
			_prewarm_store = EquipCache.new()
			_prewarm_store.limit = prewarm_keep_limit
		return _prewarm_store
## How many prewarmed builds are kept (0 keeps every one); the oldest goes first. A build holds its textures, so keeping
## every one kept every weapon's textures loaded for the whole run.
static var prewarm_keep_limit: int = 18:
	set(value):
		prewarm_keep_limit = maxi(value, 0)
		prewarmed.limit = prewarm_keep_limit
## False: a prewarm drops its build, as before.
static var keep_prewarmed := true


## The weapons [param ids] (a player's loadout) stay built once built, past every limit, until another call names others;
## an empty list pins none.
static func register_loadout(ids: Array[StringName]) -> void:
	EquipCache.pinned.clear()
	for id in ids:
		EquipCache.pinned[id] = true


## Made on first use, not at load: a script that holds an instance from load cannot be reloaded, which the parse pass does.
static var _prewarm_store: RefCounted = null

## The fitted attachments (what the rig was told) and what [code]aw_attachment_dress.gd[/code] drew for them.
var _fitting: GSWeaponFitting = null
## The key of the fitting the weapon in hand was last dressed with; [method set_fitting] with the same key redraws and refits nothing.
var _worn_key := ""
var _dressed: Dictionary = {}

## The iron sight's line, measured at equip in the holder's (model) space: `rear` and `front`
## on the line, or empty when the weapon aims at its written aim_offset. See gs_weapon_iron_sight.gd.
var _sight_line: Dictionary = {}

## The holder's transform at full aim when there is a sight line: the line through the eye.
var _sight_aim := Transform3D.IDENTITY

## The camera's near plane the eye relief keeps the gun's back end in front of, plus a margin
## for the kick pushing it back. A view model under no camera assumes Godot's default.
const NEAR_MARGIN := 0.05
## Metres beyond the camera near plane that no part of the drawn model may come nearer than.
const NEAR_CLEAR := 0.02

var _pose := AwWeaponPose.make()
var _wall := AwWallSlam.new()
var _wall_excluded: Array[RID] = []
var _art: AwWeaponVisual = null
var _id: StringName = &""

## Where the right and left hands go, in the Aim node's space, measured at equip.
var _grip_at := Vector3.ZERO
var _fore_at := Vector3.ZERO
## The support hand at full aim (the fore point before its raise onto the handguard); [member _fore_at] at the hip.
var _fore_aimed_at := Vector3.ZERO

## The axis of what each hand holds (a pistol grip, a fore-end, a handle), in the same space.
var _grip_axis := Vector3.UP
var _fore_axis := Vector3.FORWARD
var _grip_radius := 0.0
## The fore-end's own half width where the support hand wraps it (view metres; 0 = wrap the grip's radius).
var _fore_radius := 0.0
## The room from the support hand's point to the fore-end's right (x) and left (y) flank, in the view's metres, within its own
## section (the hip flank hold, [method _fore_in_view]).
var _fore_flank := Vector2.ZERO
## The most the hip support hand may rise along the gun's up and still hold the fore-end's flank (view metres; INF = no limit).
var _fore_lift := INF

## Where the magazine sits at rest, in the Aim node's space (the well), or NAN-free zero
## with [member _has_well] false when the weapon has none.
var _well := Vector3.ZERO
var _has_well := false

## A round fed by hand from [member AwWeaponVisual.load_from], and its keys (`_build_feed_keys`):
## where its push starts, and the bolt's handle forward and drawn back, in the well's space.
var _feeds := false
var _entry := Vector3.ZERO
var _bolted := false
var _bolt := Vector3.ZERO
var _bolt_back := Vector3.ZERO
var _feed_keys: Array = []:
	set(keys):
		_feed_keys = keys
		_feed_rows = AwFeedKeys.rows(keys)
var _feed_rows := PackedFloat64Array()

## The share of a reload the rounds are fed in, and where in each round's share the hand has it
## at the start of its push and home. Matched by the fed weapons' keys (AwWeaponPose
## `RELOAD_KEYS_BOLT`, `_BREAK`, `_MUZZLE`), which hold the gun still across it.
const FEED_START := 0.26
const FEED_END := 0.70
const FEED_AT_ENTRY := 0.45
const FEED_AT_SEAT := 0.82

## Where a fed round is held from the palm: above it and to its right, between the fingertips,
## so the fist is below and beside the round rather than over it. Straight above the palm by
## 3.5 cm, the glove hid every round on the contact sheet.
const FEED_CARRY := Vector3(0.03, 0.06, 0.0)

## The last reload fraction handed in, for the hand that fetches the magazine.
var _reload_fraction: float = 0.0

## Where the muzzle sits in the weapon's own space, measured when the model was built.
var _muzzle := Vector3.ZERO

## The look angles last frame, so sway can be driven by how far the view moved.
var _last_look := Vector2.ZERO
var _look_seen := false

var _built: bool = false

## Posture for this frame, written by whoever drives the rig.
## Plain fields, because a remote player, bot or replay has no controller to ask; the default is standing still.
var _speed: float = 0.0
var _on_floor: bool = true
var _crouched: bool = false
var _look := Vector2.ZERO

## Sideways ground speed, m/s, positive to the right: handed in by [method drive], else
## measured from how this node moved between frames (a game that never heard of strafing
## still gets the tilt). NAN is "not handed in".
var _strafe_given: float = NAN
var _last_origin := Vector3.ZERO
var _origin_seen := false

## Whether the aim button is held, and how far the weapon has come up to the eye.
## Presentation only: never part of a command or a snapshot.
var _aim_held: bool = false
var _aim_fraction: float = 0.0

## Vertical FOV in degrees the hands are drawn at (0: the camera's); poses were set under 90, so a lens changes the gun.
## Done by scaling X and Y by tan(camera/2)/tan(this/2), exact for perspective and keeps depth sorting. Default
## [AwAdsRules]' `hands_fov`; the hip place is fitted under it, so a change refits the held weapon.
@export var hands_fov: float = 51.0:
	set(value):
		if is_equal_approx(value, hands_fov):
			return
		hands_fov = value
		# Set by hand: the rules' lens no longer replaces it.
		_lens_setting = -1.0
		if _source_art != null and _art != null:
			call(&"equip", _source_art)

## The `viewmodel_fov` setting [member hands_fov] was last derived from (horizontal at 4:3), so new rules derive it again; -1 once it was set by hand.
var _lens_setting: float = 54.0

## How much of the size a narrower [member hands_fov] adds is given back by drawing the hands farther away, 0 to 1.
## 1 keeps the size at [constant REFERENCE_FOV]; wider than the reference pulls the hands in, never past [constant MAX_PULL_IN].
@export_range(0.0, 1.0, 0.05) var hands_depth_comp: float = 1.0

## The field of view the pack's poses were authored under, vertical degrees.
const REFERENCE_FOV := GSViewLens.REFERENCE_FOV
## The depth the gun's middle sits at under the reference lens, in metres.
const REFERENCE_DEPTH := GSViewLens.REFERENCE_DEPTH

## The share of a pose's sideways and upward move kept so it lands where it was authored under [constant REFERENCE_FOV]:
## a narrow [member hands_fov] drawn near ([member hands_depth_comp] 0) magnifies the gun and each move with it, and a
## sprint or wall move sent the gun off the screen and pulled the arms out straight. 1 with full depth compensation.
func lens_move_share() -> float:
	if not get_parent() is Camera3D:
		return 1.0
	var size := GSViewLens.lens_scale(REFERENCE_FOV, hands_fov)
	if size == 1.0:
		return 1.0
	var depth := REFERENCE_DEPTH + maxf((size - 1.0) * REFERENCE_DEPTH * hands_depth_comp, -GSViewLens.MAX_PULL_IN)
	return depth / (REFERENCE_DEPTH * size)

## The most the hands are drawn closer than authored, in metres.
const MAX_PULL_IN := GSViewLens.MAX_PULL_IN

## Seconds to blend the sprint carry in or out (smoothstepped); 0.2 hopped 0.2 m in three frames at 15 fps; 0.4 left sprint_fp view_pop at 0.189 (limit 0.15), 0.6 reads 0.124.
const SPRINT_SECONDS := 0.6

## Whether sprinting changes the pose (a game's cvar to turn it off).
var sprint_pose: bool = true

var _sprinting: bool = false
var _sprint: float = 0.0


## What a bolt or pump gun's cycle after a shot keeps: its clock and the part's move (the cycle itself runs in AwViewModel's core).
var _cycle_t := -1.0
var _cycle_wait := 0.0
var _cycle_len := 0.0
var _cycle_heard := 0
## How far the part is back and where the support hand stands on it this frame (in the hands' space), for [method _support_hand].
var _cycle_back := 0.0
var _cycle_shift := Vector3.ZERO
## How far the bolt's handle is turned up (0 to 1 of its lift), and how much of the firing hand is on it (0 on the grip, 1 on the
## handle), this frame: what turns the hand with it ([method AwViewModel.bolt_hand_forward]).
var _cycle_lift := 0.0
## 0 to 1 and back over a lifted bolt's stroke: how far the gun is turned toward the eye so the handle and port read between shots.
var _cycle_cant := 0.0
var _bolt_w := 0.0
## The firing hand's axes on a turn-bolt's handle this frame, in world space; Vector3.INF when it holds the grip.
var _bolt_fwd := Vector3.INF
var _bolt_up := Vector3.INF

## Whether the rig has told this model its resting numbers (deploy, reload, charge, rounds) since it was last built, drawn
## anew or reset; false makes the rig's next presentation tick a full one.
var rig_told := false
const CYCLE_WAIT := 0.12
const CYCLE_SPLIT: Array[float] = [0.4, 0.5, 1.0]
## The cycle of each style as {cue back, cue forward}: the sounds gs-audio ships.
## An empty list to default a lookup to (read only, so no default array is made per frame): a cycle style's cues, an optic's ocular.
const NO_CUES: Array = []
const CYCLE_CUES := {&"bolt": [&"bolt_back", &"bolt_fwd"], &"pump": [&"pump_back", &"pump_fwd"]}

## A cycled gun's part moved: the handling sound of the bolt or the pump, to play at the gun.
signal cycle_cue(cue: StringName, db: float)


## How far back the part is [param f] (0 to 1) through the cycle: drawn back by 40%, held to 50%, closed by the end.
# native-twin: GSSimWeaponCycle.stroke
static func cycle_back(f: float) -> float:
	if f <= 0.0 or f >= 1.0:
		return 0.0
	if f < CYCLE_SPLIT[0]:
		return smoothstep(0.0, CYCLE_SPLIT[0], f)
	if f < CYCLE_SPLIT[1]:
		return 1.0
	return 1.0 - smoothstep(CYCLE_SPLIT[1], CYCLE_SPLIT[2], f)


## A pump's stroke: snapped back by 15%, held to 90%, run home by the end. With the bolt's split (back by 40%, held to 50%)
## quarter-second frames catch the fore-end back at most once and it reads as no pump; held to 90% of 0.68 s it is back
## about half a second, so two frames in a row show it racked.
const PUMP_SPLIT: Array[float] = [0.15, 0.85, 1.0]  # back, held long enough for two 3 fps frames (_check_pump_legible)
# native-twin: GSSimWeaponCycle.stroke
static func pump_back(f: float) -> float:
	if f <= 0.0 or f >= 1.0:
		return 0.0
	if f < PUMP_SPLIT[0]:
		return smoothstep(0.0, PUMP_SPLIT[0], f)
	if f < PUMP_SPLIT[1]:
		return 1.0
	return 1.0 - smoothstep(PUMP_SPLIT[1], PUMP_SPLIT[2], f)


## A self-loader's slide ([member AwWeaponVisual.cycle_style] `&"slide"`): the recoil throws it back at once (fully back by
## [constant SLIDE_SPLIT]) and the spring returns it over the rest. No wait, no hand on it.
const SLIDE_SPLIT := 0.25
# native-twin: GSSimWeaponCycle.stroke
static func slide_back(f: float) -> float:
	if f <= 0.0 or f >= 1.0:
		return 0.0
	if f < SLIDE_SPLIT:
		return sin(f / SLIDE_SPLIT * PI * 0.5)
	return 1.0 - smoothstep(SLIDE_SPLIT, 1.0, f)


## A bolt with a lift ([member AwWeaponVisual.bolt_lift]): its handle turns up over the first [constant LIFT_SPLIT][0], slides back
## and home between, and turns down over the last stretch. [code]x[/code] is the lift (0 to 1), [code]y[/code] how far back it is.
const LIFT_SPLIT: Array[float] = [0.15, 0.85]
# native-twin: GSSimWeaponCycle.stroke
static func lifted_stroke(f: float) -> Vector2:
	if f <= 0.0 or f >= 1.0:
		return Vector2.ZERO
	var lift := smoothstep(0.0, LIFT_SPLIT[0], f) * (1.0 - smoothstep(LIFT_SPLIT[1], 1.0, f))
	return Vector2(lift, cycle_back((f - LIFT_SPLIT[0]) / (LIFT_SPLIT[1] - LIFT_SPLIT[0])))


## A turn-bolt with a handle ([member AwWeaponVisual.bolt_lift] and [member AwWeaponVisual.cycle_at]) is worked by the firing hand,
## as a bolt rifle is, while the support hand keeps the fore-end: the support arm sent across the receiver to a handle on the far
## side read as a forearm through the stock. The grip hand leaves the grip for the handle and comes back to it ([method _bolt_hand]).
func _grip_works_bolt() -> bool:
	return _art != null and _art.bolt_lift != 0.0 and _art.cycle_style == &"bolt" and _art.cycle_at.length_squared() > 0.000001


## Where a hand-worked turn-bolt's stroke is at cycle [param f]: the handle waits for the hand until [constant _BOLT_ON] and is
## lifted, slid and turned down by [constant _BOLT_DOWN_BY], so the hand rides it until locked ([method bolt_reach] releases)
## and is back for the next shot. Its way out and back takes about 0.25 s each; 0.17 s reads at 4 fps as a popped hand.
const _BOLT_ON := 0.2
const _BOLT_DOWN_BY := 0.7
# native-twin: GSSimWeaponCycle.stroke
func _stroke_f(f: float) -> float:
	return clampf((f - _BOLT_ON) / (_BOLT_DOWN_BY - _BOLT_ON), 0.0, 1.0) if _grip_works_bolt() and f > 0.0 and f < 1.0 else f


## How much of the firing hand is on a turn-bolt's handle at the cycle's [param f]: out from the grip over the wait and up to
## [constant _BOLT_ON], on it through the stroke, back to the grip from [constant _BOLT_DOWN_BY].
static func bolt_reach(f: float, lead: float) -> float:
	if f >= 1.0:
		return 0.0
	return smoothstep(-lead, _BOLT_ON, f) * (1.0 - smoothstep(_BOLT_DOWN_BY, 1.0, f))


## How much of the support hand is on the cycled part [param f] (the cycle's own 0 to 1, below 0 before it starts): it reaches
## over the wait and the first twentieth, stays through the stroke, lets go over the last fifth.
static func cycle_reach(f: float, lead: float) -> float:
	if f >= 1.0:
		return 0.0
	var rise := smoothstep(-lead, 0.05, f)
	return rise * (1.0 - smoothstep(0.8, 1.0, f))


## Frees model scenes past [member AwModelCache.keep_scenes] once a weapon is up (a switch or a prewarm, never a frame).
## Only while the built views are capped too: a game that keeps every build (FC's prewarm) keeps its models.
func _clear_unused_models(_weapon_id: StringName, weapon: Node3D) -> void:
	if weapon != null and prewarm_keep_limit > 0 and prewarm_keep_limit <= AwModelCache.keep_scenes:
		AwModelCache.trim(_art.model_path)
