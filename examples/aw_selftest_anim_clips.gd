extends RefCounted

## Checks born of the anim_review failures (Nightly fc-test-scenes-all-1): a clip's per-frame jumps at 60 fps.
## Split out of aw_selftest.gd for file size; reports through the suite's `_begin`, `_check` and `_end`.

const STEP := 1.0 / 60.0
const FeedCover := preload("../addons/fc_weapons/view/aw_feed_cover.gd")
const ReloadSequence := preload("../addons/fc_weapons/view/aw_reload_sequence.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("anim_review clips do not jump")
	_throw_release()
	_pin_off_body()
	_aim_eases_in()
	_belt_left_off_grip()
	_feed_cover()
	_reload_framing()
	suite._end()


## A grenade thrown, tapped or released from a cook, whips forward, but not in a frame: anim_review fails a fire clip whose
## weapon moves over 0.09 m between frames (smoke fire jumped 0.104 m). Measured on the view model's own animated node, with
## the cook ramping the way the game's charge does, since the pose alone reads smaller than what the camera sees.
func _throw_release() -> void:
	var worst := 0.0
	for cook_frames in [0, 4, 9, 30] as Array[int]:
		var view := AwViewModel.new()
		view.show_arms = false
		suite.add_child(view)
		var art := AwWeaponVisual.make(&"smoke")
		AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"smoke"])
		art.pose = AwWeaponArtTable.POSE_THROWN
		view.equip(art)
		for i in 10:
			view.advance(STEP)
		for i in cook_frames:
			view.on_charge(float(i + 1) / maxf(float(cook_frames), 9.0))
			view.advance(STEP)
		if cook_frames > 0:
			view.on_charge(-1.0)
		view._pose.throw()
		var prev: Vector3 = view._animated.transform.origin
		for i in 60:
			view.advance(STEP)
			var now: Vector3 = view._animated.transform.origin
			worst = maxf(worst, now.distance_to(prev))
			prev = now
		view.queue_free()
	suite._check("a grenade's throw, tapped or cooked, moves its hand under 9 cm a frame (the lab limit) at 60 fps (%.3f m)" % worst, worst < 0.088)
	_tap_mid_release()


## The lab's fire clip cooks, releases, and taps again 20 frames into the release: the tap's cook must not cut the release
## and snap the hand to rest. Cook and release are the rig's calls.
func _tap_mid_release() -> void:
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	var art := AwWeaponVisual.make(&"smoke")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"smoke"])
	art.pose = AwWeaponArtTable.POSE_THROWN
	view.equip(art)
	for i in 10:
		view.advance(STEP)
	var moves: Array[float] = []
	var turns: Array[float] = []
	var prev := Transform3D()
	# 40 frames cooking, the release, then a 6-frame tap press 20 frames into it, twice over.
	for frame in 160:
		var cook := -1.0
		if frame < 40:
			cook = minf(1.0, float(frame + 1) / 40.0)
		elif frame >= 60 and frame < 66:
			cook = 0.0125 * float(frame - 59)
		elif frame >= 76 and frame < 82:
			cook = 0.0125 * float(frame - 75)
		view.on_charge(cook)
		if frame == 40 or frame == 66 or frame == 82:
			view._pose.throw()
		view.advance(STEP)
		var node := view.weapon_node()
		var now: Transform3D = view.global_transform.affine_inverse() * node.global_transform if node != null else prev
		if frame > 0:
			moves.append(now.origin.distance_to(prev.origin))
			turns.append(rad_to_deg(now.basis.get_rotation_quaternion().angle_to(prev.basis.get_rotation_quaternion())))
		prev = now
	view.queue_free()
	var snap := _spike(moves, 0.088)
	var whip := _spike(turns, 12.5)
	suite._check("a tap 20 frames into a cooked release eases in: no frame over 9 cm or 12.5 degrees and 3 times its neighbours (%.3f m, %.1f deg)" % [snap, whip],
		moves.size() == 159 and snap == 0.0 and whip == 0.0)


## The pin pulled on a cook swings near the eye: kept off the eye like the grenade's body, it slid the grenade 10 cm
## forward until the pin hid, then the grenade snapped back (smoke fire #18, 0.104 m). The pin is not body.
func _pin_off_body() -> void:
	var cam := Camera3D.new()
	suite.add_child(cam)
	var view := AwViewModel.new()
	view.show_arms = false
	cam.add_child(view)
	var art := AwWeaponVisual.make(&"smoke")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"smoke"])
	art.pose = AwWeaponArtTable.POSE_THROWN
	view.equip(art)
	for i in 10:
		view.advance(STEP)
	view.on_charge(0.1)
	view.advance(STEP)
	var ring := view.weapon_node().find_child("pull_ring", true, false) as Node3D
	var body := view.weapon_node().global_position.distance_to(cam.global_position)
	var slide := -1.0
	if ring != null:
		ring.global_position = cam.global_position + Vector3(0.0, -0.05, -0.05)
		slide = view._keep_body_off_eye()
	cam.queue_free()
	suite._check("a pulled pin at the eye does not slide the grenade off it (slide %.3f m, body %.2f m away)" % [slide, body],
		ring != null and body > view.body_min_distance and slide == 0.0)


## A game's arms size the hands by `aim_fraction()`: on the raw timer the hand kept moving 4 cm a frame after the gun had
## slowed and stopped dead at full aim (charge_rifle ads #14, Middle1.R 0.042 m). It eases like the gun: the last step in is
## a small part of the largest.
func _aim_eases_in() -> void:
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	var art := AwWeaponVisual.make(&"charge_rifle")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"charge_rifle"])
	view.equip(art)
	for i in 30:
		view.advance(STEP)
	var steps: Array[float] = []
	var prev := view.aim_fraction()
	view.aim(true)
	for i in 120:
		view.advance(STEP)
		var now := view.aim_fraction()
		if now > prev:
			steps.append(now - prev)
		prev = now
	view.queue_free()
	var peak := 0.0
	for s in steps:
		peak = maxf(peak, s)
	var last: float = steps[-1] if not steps.is_empty() else 1.0
	suite._check("the aim fraction a game's arms follow eases into full aim (last step %.3f of peak %.3f, ends at %.2f)" % [last, peak, prev],
		steps.size() > 4 and is_equal_approx(prev, 1.0) and last < 0.35 * peak)


## The lmg's belt reload lifts, opens and slaps the feed cover with the left hand: with the cover just ahead of the grip the
## left hand came nearer the grip than the right (lmg reload_empty, 13 wrong-hand frames from #27). Measured on the view
## model's own anchors, the left hand's target on the cover stays 0.11 m clear of the grip through every phase the right hand holds it.
func _belt_left_off_grip() -> void:
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	var art := AwWeaponVisual.make(&"lmg")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"lmg"])
	view.equip(art)
	view.advance(STEP)
	var to_aim: Transform3D = view._holder.transform
	var anchors := ReloadSequence.anchors_for(view._grip_at, view._fore_at, to_aim * (view._weapon.transform * view._muzzle), null, art.reload.get("anchors", {}), to_aim)
	view.queue_free()
	var nearest := _cover_nearest(art, anchors)
	suite._check("the lmg's belt reload keeps the left hand on the feed cover 0.11 m off the grip the right hand holds (nearest %.3f m; 0.074 failed the lab)" % nearest,
		nearest >= 0.11)


## The lmg's feed cover lifts with the hand and is shut again when the reload ends or is cut short, on the very meshes it came
## with, and one hand holds the gun throughout (the row once sent both to the charging handle and the gun hung in the air).
func _feed_cover() -> void:
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	var art := AwWeaponVisual.make(&"lmg")
	AwArtDress.apply(art, AwWeaponArt.weapon_rows("")[&"lmg"])
	view.equip(art)
	view.advance(STEP)
	var body := view._weapon.find_child("body", true, false) as MeshInstance3D
	var seated := body.mesh
	view.on_reload_begin(0, 100)
	var seq: RefCounted = view._seq
	var open := 0.0
	var loose := 0.0
	for i in range(1, 100):
		var f := float(i) / 100.0
		view.on_reload(f)
		open = maxf(open, FeedCover.opened(view._weapon))
		var left: float = minf(seq.left_hand(f).distance_to(seq._anchors[&"fore"]), seq.left_hand(f).distance_to(seq._anchors[&"grip"]))
		loose = maxf(loose, minf(left, seq.right_offset(f).length()))
	view.on_reload(0.0)
	var ended := FeedCover.opened(view._weapon) == 0.0 and body.mesh == seated
	view.on_reload_begin(0, 100)
	view.on_reload(0.4)
	var lifted := FeedCover.opened(view._weapon) > 40.0 and body.mesh != seated and body.mesh != null \
		and body.mesh.get_faces().size() > seated.get_faces().size() / 2
	view._end_sequence()
	var cut := FeedCover.opened(view._weapon) == 0.0 and body.mesh == seated
	view.queue_free()
	suite._check("the lmg's feed cover opens in the reload (%.0f degrees, at least 40)" % open, open >= 40.0)
	suite._check("the lmg's feed cover is shut on its own meshes after a reload (%s) and one cut short (%s)" % [ended, cut],
		ended and lifted and cut)
	suite._check("the lmg is never let go by both hands in a reload (the nearer hand at most %.3f m off its hold, 0.05)" % loose, loose <= 0.05)


## Reload framing seen in the game's frames: the lmg raised by the "heavy" pose put a sleeve over half the view on the cover
## phases, and the marksman's magazine changed hands under the bottom of the screen.
func _reload_framing() -> void:
	var rows := AwWeaponArt.weapon_rows("")
	var lmg := AwWeaponVisual.make(&"lmg")
	AwArtDress.apply(lmg, rows[&"lmg"])
	var seq := ReloadSequence.new()
	var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0.0, 0.0, -0.3), Vector3(0.0, 0.0, -0.6), null, {}, Transform3D.IDENTITY)
	seq.compose(lmg, anchors, 100, 0)
	var raised := 0.0
	for key: Array in seq.gun_keys:
		raised = maxf(raised, (key[1] as Vector3).y)
	suite._check("the lmg's belt reload raises the gun at most 0.04 m (%.3f; 0.09 filled the view with its arm)" % raised, raised <= 0.04)
	var thin: float = minf(float(rows[&"lmg"].get("forearm_scale", 1.0)), 1.0)
	var bolt: float = float(rows[&"sniper"].get("forearm_scale", 1.0))
	var spun: float = float(rows[&"minigun"].get("forearm_scale", 1.0))
	var relief: float = float((rows[&"minigun"]["view"] as Dictionary).get("relief", 0.0))
	suite._check("the lmg and sniper arms are not large and the minigun's sit off its gun aimed (%.2f, %.2f, %.2f, held %.2f m out; at most 0.6, 0.65, 0.5, at least 0.45)" % [thin, bolt, spun, relief], thin <= 0.6 and bolt <= 0.65 and spun <= 0.5 and relief >= 0.45)
	var held: Dictionary = rows[&"minigun"]
	var bore := (held["muzzle_offset"] as Vector3).y
	var firing := (held["grip_socket"] as Vector3).y
	var carrying := (held["support_grip"] as Vector3).y
	suite._check("the minigun is held from under its barrels, so neither forearm crosses the gun (grip %.3f, support %.3f, bore %.3f; both below)" % [firing, carrying, bore], firing < bore and carrying < bore)
	var spec: Dictionary = rows[&"marksman"].get("reload", {}).get("anchors", {})
	var low := minf(float(spec.get("below", [0, 0, 0])[1]), float(spec.get("pouch", [0, 0, 0])[1]))
	suite._check("the marksman's magazine is pulled and fetched no lower than 0.16 m under the gun (%.2f; -0.21 and lower was off screen)" % low, low >= -0.16)


## The nearest the left hand's target comes to the grip where it rests on the feed cover, the right hand on the grip.
func _cover_nearest(art: AwWeaponVisual, anchors: Dictionary) -> float:
	var seq := ReloadSequence.new()
	seq.compose(art, anchors, 0, 0)
	var grip: Vector3 = anchors[&"grip"]
	var nearest := INF
	for phase in [&"lift", &"cover_open", &"belt_lay", &"cover_close", &"slap"] as Array[StringName]:
		nearest = minf(nearest, seq.left_hand(seq._t1(phase)).distance_to(grip))
	return nearest


## The lab's pop rule (anim_review `_spikes`): the worst step over [param limit] and over 3 times both neighbours, 0 when none.
func _spike(steps: Array[float], limit: float) -> float:
	var worst := 0.0
	for i in steps.size():
		var near := maxf(steps[i - 1] if i > 0 else 0.0, steps[i + 1] if i + 1 < steps.size() else 0.0)
		if steps[i] > limit and steps[i] > 3.0 * maxf(near, limit * 0.1):
			worst = maxf(worst, steps[i])
	return worst
