@tool
extends "aw_view_model_state.gd"

## Hands, feed and muzzle layer of AwViewModel, split out for file size.

## By path, not by class_name: see the file's own header.
const SightFit := preload("aw_sight_fit.gd")

const HandReach := preload("aw_hand_reach.gd")
const Stow := preload("aw_view_stow.gd")

## How much of the common stow this frame ([code]aw_view_stow.gd[/code]): 1 at deploy 0, 0 from its band up.
var _stow_w := 0.0

## The server's amounts for sway, strafe tilt, bob and the landing (the `mp_vm_*` cvars). One
## object per view model, shared with its pose; assign a game's own to share it between rigs.
var feel_rules := AwViewFeel.new():
	set(value):
		feel_rules = value if value != null else AwViewFeel.new()
		if _pose != null:
			_pose.rules = feel_rules

## The server's aiming rules (enabled, time, zoom, sway, hold or toggle); null aims by the art alone.
var ads_rules: AwAdsRules = null:
	set(value):
		ads_rules = value
		_equip_cache.clear()
		# The rules carry the hands' lens; one derived from the menu's setting follows them (one set by hand stays).
		if _lens_setting >= 0.0:
			var held := _source_art
			_source_art = null
			call(&"set_hands_fov_at_4_3", _lens_setting)
			_source_art = held
		if _source_art != null and _art != null:
			call(&"equip", _source_art)

## Every frame, where the hands belong: [param grip] and [param fore] in [param anchor]'s space, for a game that draws its own arms (with [member show_arms] off).
## With [member hands_scale] or [member hands_min_distance] set, the anchor is the drawn weapon scaled about the eye to
## that share of life size ([AwHandsFrame]), so a game's own arms reach it; otherwise the drawn weapon itself.
signal hands_reached(anchor: Node3D, grip: Vector3, fore: Vector3, pose: StringName)

const ReloadSequence := preload("aw_reload_sequence.gd")

## The reload being played as phases (aw_reload_sequence.gd), or null for the generic one.
var _seq: ReloadSequence = null

var _hands_frame: Node3D = null

## The near-limit's share of the hands' life size, eased over frames ([method _place_hands]); 0 until the first frame.
var _keep_eased: float = 0.0

## The recoil's carry of the hands in the gun's own space, and the node it is taken in ([method hands_kick]).
var _hands_carry := Transform3D.IDENTITY
var _hands_anchor: Node3D = null

## How far the support hand is on a bolt's handle (0 to 1), so the arms can pinch it instead of fanning open; set by [method _cycle_hand].
var _cycle_grip: float = 0.0

## The size of a game's own arms against life size: [signal hands_reached]'s anchor shrinks the weapon to match, about the eye.
@export var hands_scale: float = 1.0

## The nearest the hands frame brings either hand (the grip and the support hand, on a reload too) to the eye, metres (0 = no limit):
## a weapon drawn close, a pistol, would otherwise put a life-size hand over the whole view.
@export var hands_min_distance: float = 0.0

## The shallowest the hands frame brings either hand in front of the eye along the view, metres (0 = no limit): a game whose
## arms keep each wrist at least this deep sets it, so a hip grip far off the view's axis (the revolver, low right) is
## held out where those arms leave the hand on it. The distance limit alone held the revolver's grip 0.252 m deep under
## arms that keep 0.28, and the hand slid 4 cm forward under the cylinder (FC judge round 11, D1).
@export var hands_min_depth: float = 0.0

## Most the depth limit ([member hands_min_depth]) may shrink the frame's scale, as a fraction of the scale before it.
const DEPTH_KEEP_FLOOR := 0.7

## The hip support hand's place against the view, shared by every gun: how far above the bottom of the screen (a share of its
## height) its target stays so the palm and fingers show, and on a gun wider than [constant SUPPORT_WRAP] a hand moved onto the
## flank that faces the camera. 0 turns both off. A big gun's fore-end hold sat under its drum: the hand was hidden and cut by
## the frame, and only the grip hand showed (FC judge, grenade launcher).
@export var support_screen_margin: float = 0.18
## The most the hip support hand is lifted along the gun's up to come into view, metres in the model's space; never past the
## fore-end section's middle ([member _fore_lift]), so it holds the flank and not the air over it.
const SUPPORT_LIFT_MAX := 0.12
## Half the width a support hand wraps from underneath with its fingers showing over the side; a wider fore-end hides the
## cupped hand, so it holds the flank instead, by the room past this in the fore-end's own section ([member _fore_flank]),
## in the view's metres.
const SUPPORT_WRAP := 0.025


## [param fore] (the animated node's space) moved onto the camera-facing flank of a wide fore-end along [param right], then lifted
## along [param up] (at most to the fore-end's middle) until it is drawn [member support_screen_margin] above the
## screen's bottom, both eased out down the sights
## (the aimed hold keeps the hand low on purpose); unchanged with no camera parent, or on a sidearm (its support hand wraps the grip).
func _fore_in_view(fore: Vector3, up: Vector3, right: Vector3) -> Vector3:
	var camera := get_parent() as Camera3D
	var hip := 1.0 - (smoothstep(0.0, 1.0, clampf(_aim_fraction, 0.0, 1.0)) if is_finite(_aim_fraction) else 0.0)
	# A sidearm's support hand wraps the firing hand: lifted into view it rode up beside the slide, 0.03-0.08 m above the
	# firing hand, and the back of its fist covered the gun (FC judge, real_match 2026-12-11: "mitten" support hands).
	var wraps := _art != null and _art.pose == AwWeaponArtTable.POSE_PISTOL
	if camera == null or support_screen_margin <= 0.0 or hip <= 0.0 or wraps or not up.is_finite() or not right.is_finite():
		return fore
	var to_cam := transform * _animated.transform
	var eye := to_cam.affine_inverse().origin
	var to_right := (eye - fore).dot(right) >= 0.0
	var side := ((_fore_flank.x if to_right else _fore_flank.y) - SUPPORT_WRAP) * hip
	if side > 0.0:
		fore += right * (side if to_right else -side)
	var lift_max := minf(SUPPORT_LIFT_MAX, _fore_lift)
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	var floor_y := -(1.0 - 2.0 * support_screen_margin) * t  # the lowest y/depth that is still in the margin
	var lift := 0.0
	for _i in 4:
		var p := to_cam * (fore + up * lift)
		var depth := -p.z
		if depth <= 0.01:
			return fore
		var over := floor_y - p.y / depth  # > 0: below the line
		if over <= 0.0005:
			break
		var rate := (to_cam.basis * up).y / depth
		if rate <= 0.0001:
			break
		lift = minf(lift + over / rate, lift_max)
	return fore + up * (lift * hip)


## Every frame, the arms onto the hands: the hands follow the gun while the built arms' shoulders stay
## put in the view, so neither a wall's pull-back nor a reload swings them up into view or past the near plane.
func _place_hands() -> void:
	if _art == null or _aim_node == null:
		return
	var aim := _aim_node.transform
	var pose := _art.pose if _art.has_model() else &"fists"
	var fore := aim * _support_hand()
	var in_seq := _seq != null and _reload_fraction > 0.0 and _reload_fraction < 1.0
	# A pump's handle is the fore-end (no cycle_at): the hand stays on it through the stroke, so it keeps the in-view shift too.
	# Dropped over the cycle, the support hand jumped off the fore-end toward the muzzle on every shot (FC judge, shotgun).
	var rides_fore := _cycle_t >= 0.0 and _art.cycle_at.length_squared() <= 0.000001 and not _grip_works_bolt()
	if (_cycle_t < 0.0 or rides_fore) and (not in_seq or seq_edge_weight(_reload_fraction) > 0.0):
		var gun := aim.basis * _holder.transform.basis
		var kept := _fore_in_view(fore, (gun * Vector3.UP).normalized(), (gun * Vector3.RIGHT).normalized())
		# Inside a reload the shift fades out over its first and last stretch: idle hands carry it, the reload path does not,
		# so dropping it at the edge jumped the support hand (0.04 m on the launcher's wide body).
		fore = kept if not in_seq else fore.lerp(kept, seq_edge_weight(_reload_fraction))
	var on_bolt := (in_seq and _seq.style == &"bolt" or _cycle_t >= 0.0 and not in_seq) and _grip_works_bolt()
	var grip := aim * (_bolt_hand() if on_bolt else _grip_at + (_seq.right_offset(_reload_fraction) if in_seq else Vector3.ZERO))
	_turn_bolt_hand(on_bolt)
	var grip_axis := aim.basis * _grip_axis
	var fore_axis := aim.basis * _fore_axis
	if _stow_w > 0.0:
		# Near deploy 0 the hands go to the same places on the stowed gun for every weapon (aw_view_stow.gd).
		var gun := Stow.rigid(aim * _holder.transform * (_weapon.transform if _weapon != null else Transform3D.IDENTITY))
		grip = grip.lerp(gun.origin, _stow_w)
		fore = fore.lerp(gun * Stow.FORE, _stow_w)
		grip_axis = grip_axis.normalized().slerp((gun.basis * Stow.GRIP_AXIS).normalized(), _stow_w)
		fore_axis = fore_axis.normalized().slerp((gun.basis * Stow.FORE_AXIS).normalized(), _stow_w)
	var anchor := _animated
	if hands_scale != 1.0 or hands_min_distance > 0.0 or hands_min_depth > 0.0:
		var to_holder := transform * _animated.transform * aim * _holder.transform
		var scale := AwHandsFrame.life_scale(to_holder, _art) / maxf(hands_scale, 0.01)
		# Both hands: the support hand on a reload's prop, or a derringer's breech tipped up by a wall, came nearer than the grip.
		var to_eye := transform * _animated.transform
		var raw := scale
		var near_grip := to_eye * grip
		var near_fore := to_eye * fore
		scale = AwHandsFrame.keep_distance(scale, minf(near_grip.length(), near_fore.length()), hands_min_distance)
		# The firing grip only, as the arms keep only the firing wrist deep; bounded, so a grip swung near the eye's plane
		# (a reload) never blows the frame up (headless_viewarms derringer reload: hands 1.06 m off with the support hand counted).
		scale = maxf(AwHandsFrame.keep_depth(scale, -near_grip.z, hands_min_depth), scale * DEPTH_KEEP_FLOOR)
		scale = _eased_keep(raw, scale, minf(near_grip.length(), near_fore.length()))
		scale = Stow.frame_scale(scale, _stow_w)
		AwHandsFrame.place(_hands_frame, self, _animated, scale)
		anchor = _hands_frame
	var carry := _pose.kick_carry()
	_hands_carry = carry
	_hands_anchor = anchor
	hands_reached.emit(anchor, grip, fore, pose)
	if _arms == null:
		return
	var into := Transform3D.IDENTITY
	if _arms.get_parent() == _animated:
		# The shoulders stay put in the view, but ride the recoil with the gun: held still, the forearm swung into it on every shot.
		_arms.transform = carry * _animated.transform.affine_inverse()
		into = _arms.transform.affine_inverse()
	aim = into * aim
	grip = into * grip
	fore = into * fore
	grip_axis = into.basis * grip_axis
	fore_axis = into.basis * fore_axis
	# _arms is an AwViewArms: its fields and reach are set directly (no lookup by name each frame).
	_arms.run = _pose.run_amount()
	_arms.run_phase = _pose.run_phase()
	if _arms_cycle_grip:
		_arms.set(&"cycle_grip", _cycle_grip if _cycle_t >= 0.0 else 0.0)  # perf-lint: allow dynamic_call a game's arms subclass may add it; looked up once per arms
		_arms.set(&"bolt_grip", _bolt_w)  # perf-lint: allow dynamic_call same gate as cycle_grip
	_arms.throw_grip = _pose.windup_fraction()
	_arms.support_free = in_seq or (_has_well and not _feeds and _reload_fraction > 0.0 and _reload_fraction < 1.0)
	_arms.reach(grip, fore, pose, grip_axis, fore_axis, _grip_radius, _fore_radius)


## [param raw], shrunk toward [param kept] over time: the support hand's distance to the eye jumps as the bolt cycles and the recoil
## kicks, and the glove changed size between frames. A hand [param drawn] metres off never waits for it nearer than [constant KEEP_HARD]
## of the limit: a pose that moved to the eye in one frame (a wall, a swap) drew the hand over half the picture until the easing caught up.
func _eased_keep(raw: float, kept: float, drawn: float) -> float:
	var keep := kept / maxf(raw, 0.0001)
	_keep_eased = keep if _keep_eased <= 0.0 else lerpf(_keep_eased, keep, 1.0 - exp(-14.0 * get_process_delta_time()))
	var scale := AwHandsFrame.keep_distance(raw * _keep_eased, drawn, hands_min_distance * KEEP_HARD)
	_keep_eased = scale / maxf(raw, 0.0001)
	return scale

const KEEP_HARD := 0.7


## How much of the idle in-view shift of the support hand a reload still carries: all of it at either end, none in the middle.
static func seq_edge_weight(f: float) -> float:
	return maxf(1.0 - smoothstep(0.0, SEQ_EDGE, f), smoothstep(1.0 - SEQ_EDGE, 1.0, f))

const SEQ_EDGE := 0.1

## How the recoil moved the hands this frame, in world space: a game that draws its own arms (with [member show_arms] off) applies it
## on top of their shoulders ([code]arms.global_transform = hands_kick() * arms.global_transform[/code]), so the arm rides the kick
## with the gun and keeps its idle pose on it, instead of the hands moving off still shoulders and the forearm swinging into the gun.
## Taken in the anchor's place when asked: arms that tick before the view model would otherwise carry last frame's camera,
## and a shot's view punch turned the shoulders several centimetres off the gun.
func hands_kick() -> Transform3D:
	if _hands_anchor == null or not is_instance_valid(_hands_anchor) or _hands_carry.is_equal_approx(Transform3D.IDENTITY):
		return Transform3D.IDENTITY
	var at := _hands_anchor.global_transform
	return at * _hands_carry * at.affine_inverse()


## Whether [member _arms] has a `cycle_grip` field (AwViewArms has none; a game's subclass may), asked once per arms node.
var _arms_cycle_grip: bool:
	get:
		if _arms != _arms_cycle_of:
			_arms_cycle_of = _arms
			_arms_cycle_known = _arms != null and "cycle_grip" in _arms
		return _arms_cycle_known
var _arms_cycle_of: Object = null
var _arms_cycle_known := false

## Where the support hand is this frame: on the fore-end, or, through a reload of a weapon with
## a magazine, to the well, down with the old magazine and out of sight, back up with the next
## one, and back to the fore-end. Keys in the same shape as the gun's, so the two agree.
func _support_hand() -> Vector3:
	var f := _reload_fraction
	if _seq != null and f > 0.0 and f < 1.0:
		return _seq.left_hand(f)
	if _cycle_t >= 0.0 and _art != null and _art.cycle_style != &"slide" and not _grip_works_bolt():
		return _cycle_hand()
	var rest := _fore_at.lerp(_fore_aimed_at, clampf(_aim_fraction, 0.0, 1.0)) if is_finite(_aim_fraction) else _fore_at
	if not _has_well or f <= 0.0 or f >= 1.0:
		return rest
	if _feeds:
		return AwWeaponPose.sample_keys(_feed_keys, f)[0]
	# gs-player-char's magazine change on this pack's timings (_animate_magazine); the hand holds the
	# magazine GENERIC_GRAB below the well, where the fresh one is drawn from the hand to its seat.
	_generic_reload.well = _well + Vector3.UP * (_generic_reload.length * 0.55 - GENERIC_GRAB)
	_generic_reload.sample(f, rest)
	return _generic_reload.hand


## Whether the support hand has a magazine closed in it this frame, for a game's hand pose ([constant GSViewHandPoses.MAGAZINE]):
## through a sequenced reload ([method AwReloadSequence.holds_magazine]) or the generic magazine change ([member GSViewReload.holding]).
func support_holds_magazine() -> bool:
	var f := _reload_fraction
	if not (f > 0.0 and f < 1.0):
		return false
	if _seq != null:
		return _seq.holds_magazine(f)
	if _has_well and not _feeds:
		_generic_reload.sample(f, _fore_at)
		return _generic_reload.holding
	return false


## The generic reload's support hand ([GSViewReload]): its grab below the well, and marks on this pack's magazine
## timings (on the magazine at 0.16, fetched by 0.36, seated at 0.58, home by 0.78).
const GENERIC_GRAB := 0.035
var _generic_reload := _make_generic_reload()


static func _make_generic_reload() -> GSViewReload:
	var r := GSViewReload.for_magazine(Vector3.ZERO, 0.15)
	r.away = Vector3(0.0, -0.205, 0.08)
	r.marks = PackedFloat32Array([0.16, 0.24, 0.36, 0.5, 0.58, 0.78])
	return r

## The support hand through a bolt's or pump's cycle: from the fore-end to the handle, riding it back and home, and away again. A pump's
## handle is the fore-end itself ([member AwWeaponVisual.cycle_at] empty), so the hand stays and travels with it.
func _cycle_hand() -> Vector3:
	var rest := _fore_at.lerp(_fore_aimed_at, clampf(_aim_fraction, 0.0, 1.0)) if is_finite(_aim_fraction) else _fore_at
	var handle := rest
	if _art.cycle_at.length_squared() > 0.000001:
		handle = _holder.transform * _art.cycle_at
	var f := (_cycle_t - _cycle_wait) / _cycle_len
	var w := cycle_reach(f, _cycle_wait / _cycle_len)
	_cycle_grip = w if _art.cycle_at.length_squared() > 0.000001 else 0.0
	return rest.lerp(handle + _cycle_shift, w)


## How far out (+x, away from the stock) the firing hand bows on its way between the grip and a turn-bolt's handle, at its
## widest halfway, in the hands' space: straight, the knuckles and wrist went through the stock's comb and cheek riser; bowed
## up as well, the hand crossed the scope's rear bell, so it bows out and a little down, under the scope's eyepiece.
const _BOLT_ARC := Vector3(0.06, -0.02, 0.0)

## Where the firing hand's anchor sits from the handle's knob while it works it, in the hands' space: out and below, so the
## fingers close on the knob from the side. On the knob itself the palm lay flat on top of the scope's rear bell; 3 cm out
## and 2.5 cm down the knuckles still rose over the scope's tube on a low-mounted scope (FC judge, sniper). The rifles' rows turn the
## hand back against most of the handle's 60 degree lift (bolt_hand_turn -45): rolled with it the hand tipped over the
## scope's eyepiece, rolled -130 it lay open palm up beside it (FC stills 2026-12-07); kept near the stock-wrist pose it
## closes on the knob from the right with the palm toward the gun.
const _BOLT_GRASP := Vector3(0.03, -0.03, 0.0)

## The firing hand through a turn-bolt's cycle or reload ([method _grip_works_bolt]): off the grip over the recoil's beat, out round the
## stock to the handle, lifting it, drawing it back and pushing it home, turning it down, and back onto the grip by the next shot.
## It is on the gun the whole way: at the grip, on the handle, or travelling between the two.
func _bolt_hand() -> Vector3:
	var handle := _holder.transform * _art.cycle_at + _cycle_shift
	var w := 0.0
	if _seq != null and _reload_fraction > 0.0 and _reload_fraction < 1.0:
		w = _seq.handle_reach(_reload_fraction)
	else:
		w = bolt_reach((_cycle_t - _cycle_wait) / _cycle_len, _cycle_wait / _cycle_len)
	_bolt_w = w
	_cycle_grip = 0.0  # the support hand's pinch; that hand stays on the fore-end here
	var e := smoothstep(0.0, 1.0, w)  # eased so the hand settles onto the knob instead of sliding on linearly
	return _grip_at.lerp(handle + _BOLT_GRASP, e) + _BOLT_ARC * sin(PI * w)


## The firing hand's axes while it works a turn-bolt's handle, in world space ([member _bolt_fwd], [member _bolt_up]): the grip's
## own axes turned with the handle's lift about [member AwWeaponVisual.bolt_axis] and the art's [member AwWeaponVisual.bolt_hand_turn],
## eased in as the hand reaches the handle. Kept as the grip's ([code]Vector3.INF[/code]) while [param on_bolt] is false.
func _turn_bolt_hand(on_bolt: bool) -> void:
	if not on_bolt or _bolt_w <= 0.0 or _weapon == null:
		_bolt_w = 0.0
		_bolt_fwd = Vector3.INF
		_bolt_up = Vector3.INF
		return
	var lift := Basis(_art.bolt_axis.normalized(), deg_to_rad(_art.bolt_lift * _cycle_lift))
	var turn := Quaternion(lift * Basis.from_euler(_art.bolt_hand_turn * (PI / 180.0)))
	var eased := Quaternion.IDENTITY.slerp(turn.normalized(), clampf(_bolt_w, 0.0, 1.0))
	var b := _weapon.global_transform.basis.orthonormalized()
	var axis := _art.hand_axis if _art.hand_axis.length() > 0.001 else _art.model_forward  # AwViewModel.hand_axis_of, a subclass's
	_bolt_fwd = (b * (eased * axis.normalized())).normalized()
	_bolt_up = (b * (eased * Vector3.UP)).normalized()


## The firing hand's forward (the line its fist closes round) this frame while it works a turn-bolt's handle, in world space;
## [code]Vector3.INF[/code] while it holds the grip ([method art_hand_grip]'s axes then). A game drawing its own arms turns the hand by it.
func bolt_hand_forward() -> Vector3:
	return _bolt_fwd


## The firing hand's up (the back of the hand) with [method bolt_hand_forward]; [code]Vector3.INF[/code] while it holds the grip.
func bolt_hand_up() -> Vector3:
	return _bolt_up


## How far the firing hand has closed from its grip to the turn-bolt's hooked knob grip (0 off the bolt's cycle and reload), for a game
## drawing its own arms (they have no `bolt_grip` to set here: [member _arms] is the model's own hidden one).
func bolt_grip_amount() -> float:
	return _bolt_w


## How far the support hand has closed to the bolt handle's pinch (0 off the cycle), with [method bolt_grip_amount].
func cycle_grip_amount() -> float:
	return _cycle_grip if _cycle_t >= 0.0 else 0.0

## The support hand's keys for a gun fed by hand ([member AwWeaponVisual.load_from]): bolt back, each round fetched, carried and pushed home, bolt closed. Built once per weapon.
## The round is drawn at the hand ([constant FEED_CARRY] above it) for the whole trip, because [method _animate_magazine] reads the hand and the two must not part.
func _build_feed_keys(art: AwWeaponVisual) -> Array:
	var carry := FEED_CARRY
	var keys: Array = [[0.0, _fore_at, Vector3.ZERO], [0.06, _fore_at, Vector3.ZERO]]
	var start := FEED_START
	if _bolted:
		keys.append([0.12, _bolt, Vector3.ZERO])
		keys.append([0.20, _bolt_back, Vector3.ZERO])
	# Fetched from below the gun, out of frame the first time and from a pouch nearer for the
	# next, so a round at a time does not send the hand off screen between each.
	var far := _well + Vector3(0.0, -0.26, 0.06)
	var near := _entry - carry + Vector3(0.0, -0.13, 0.05)
	var count := maxi(1, art.load_count)
	var span := (FEED_END - start) / float(count)
	for i in count:
		var a := start + span * float(i)
		keys.append([a, far if i == 0 else near, Vector3.ZERO])
		keys.append([a + span * FEED_AT_ENTRY, _entry - carry, Vector3.ZERO])
		keys.append([a + span * FEED_AT_SEAT, _well - carry, Vector3.ZERO])
	if _bolted:
		keys.append([0.75, _bolt_back, Vector3.ZERO])
		keys.append([0.82, _bolt, Vector3.ZERO])
		keys.append([0.92, _fore_at, Vector3.ZERO])
	else:
		keys.append([0.84, _fore_at, Vector3.ZERO])
	keys.append([1.0, _fore_at, Vector3.ZERO])
	return keys

## A fed round in the hand: where it is this frame in the holder's (model) space, and whether
## it is drawn; Vector3.INF when it is in the gun or not yet fetched.
func _fed_round(fraction: float) -> Vector3:
	var count := maxi(1, _art.load_count)
	var span := (FEED_END - FEED_START) / float(count)
	var into := fraction - FEED_START
	if into < 0.0 or fraction >= FEED_END:
		return Vector3.INF
	var local := fmod(into, span) / span
	if local >= FEED_AT_SEAT:
		return Vector3.INF
	var hand := _support_hand() + FEED_CARRY
	var at := _holder.transform.affine_inverse() * hand
	return at if at.is_finite() else Vector3.INF

## Where the muzzle is right now in world space, for a flash, a tracer and a shell; the simulation never reads it.
func muzzle_transform() -> Transform3D:
	if _weapon == null:
		return global_transform

	return _weapon.global_transform * Transform3D(Basis.IDENTITY, _muzzle)

## 0 at the hip to 1 at full aim: how far the gun is along its aim-in, eased as the gun moves. A game's arms size their
## hands by it; on the raw timer they kept moving 4 cm a frame after the gun had slowed, then stopped dead (charge_rifle ads #14).
func aim_fraction() -> float:
	return smoothstep(0.0, 1.0, _aim_fraction)




## Sideways speed this frame, m/s, to the right of the view. Measured as the camera's world
## movement across its own right axis when the game did not say; a teleport (a jump of more
## than 30 m/s) is no strafe, and the first frame has nothing to compare with.
func _strafe_speed(delta: float) -> float:
	if not is_nan(_strafe_given):
		return _strafe_given
	if not is_inside_tree():
		return 0.0
	var origin := global_position
	var moved := origin - _last_origin
	var seen := _origin_seen
	_last_origin = origin
	_origin_seen = true
	if not seen or delta <= 0.0:
		return 0.0
	var side := moved.dot(global_transform.basis.x.normalized()) / delta
	return side if absf(side) < 30.0 else 0.0


func _look_delta() -> Vector2:
	if not _look_seen:
		_look_seen = true
		_last_look = _look
		return Vector2.ZERO

	# Yaw wraps, and the wrap is the bug: turning from 179 to -179 degrees is two
	# degrees of movement and reads as 358 without this, which throws the weapon clear
	# off the screen once per full turn.
	var delta := Vector2(
		wrapf(_look.x - _last_look.x, -180.0, 180.0), _look.y - _last_look.y
	)
	_last_look = _look
	return delta
