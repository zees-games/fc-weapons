extends RefCounted

## The hip hold a view model draws a weapon at under the ADS rules: its size, its place, and the turn that
## points the barrel at the screen's centre. By path, like the iron sight: no global name for a helper.


## A copy of [param art] at [param rules]' size and place (the table's own is never changed); [param depth] is the
## view model's own Z, the lens's pull-in, and [param fov] the hands' lens (vertical degrees) it is drawn at. Null rules keep the
## art's size but still turn the barrel and fit its place by the default hip place.
static func sized(art: AwWeaponVisual, rules: AwAdsRules, depth: float, fov: float = FIT_FOV) -> AwWeaponVisual:
	# A knife or a grenade sized like a rifle is a fist round a log: a grenade has its own span, a knife none.
	if art.pose == AwWeaponArtTable.POSE_THROWN:
		return sized_thrown(art, rules)
	if not art.model_forward.is_equal_approx(Vector3.FORWARD):
		return art
	var out := art.duplicate() as AwWeaponVisual
	var lean: float = AwAdsRules.SPECS["hip_lean"]["default"]
	var cant: float = AwAdsRules.SPECS["hip_cant"]["default"]
	var zero: float = AwAdsRules.SPECS["hip_zero"]["default"]
	if rules != null:
		out.view_scale = art.view_scale * rules.view_scale_for(art.id)
		out.view_offset = art.view_offset + rules.view_shift_for(art.id)
		lean = rules.hip_lean_for(art.id)
		cant = rules.hip_cant_for(art.id)
		zero = rules.hip_zero_for(art.id)
		var back := float(rules.value_for(art.id, "aim_relief")) - art.aim_eye_relief
		if back > 0.0:  # the offset moves with it: the sight fit reads the authored line from the two together
			out.aim_eye_relief += back
			out.aim_offset.z -= back
	var roll := art.view_rotation.z * cant
	out.view_rotation = turned(out, roll, zero, lean, depth)
	# Null rules still fit, by the SPECS defaults: every caller (the game, the lab, a kill view) draws the same hip place.
	var fits: bool = rules.hip_fit_for(art.id) if rules != null else bool(AwAdsRules.SPECS["hip_fit"]["default"])
	if fits and art.model_path != "":
		var want := rules.hip_fit_place_for(art.id) if rules != null else AwAdsRules.default_hip_fit_place()
		var clear: float = rules.hip_fit_clear_for(art.id) if rules != null else float(AwAdsRules.SPECS["hip_fit_clear"]["default"])
		var box := AwModelCache.bounds(art.model_path)
		var across: float = rules.hip_fit_muzzle_x_for(art.id) if rules != null else float(AwAdsRules.SPECS["hip_fit_muzzle_x"]["default"])
		fit(out, box, Vector2(want.x, want.y), want.z, clear, roll, zero, lean, depth, fov, across)
		var cover := rules.hip_cover_for(art.id) if rules != null else Vector2(float(AwAdsRules.SPECS["hip_cover_w"]["default"]), float(AwAdsRules.SPECS["hip_cover_h"]["default"]))
		covered(out, box, cover, depth, fov, across)
		var keep := rules.hip_grip_most_for(art.id) if rules != null else Vector2(float(AwAdsRules.SPECS["hip_grip_most_x"]["default"]), float(AwAdsRules.SPECS["hip_grip_most_y"]["default"]))
		var hands: Array[Vector3] = [hand_point(art, box)]
		if art.support_grip.is_finite():
			hands.append(art.support_grip)
		grip_kept(out, hands, keep, depth, fov)
		var mag: float = rules.hip_mag_for(art.id) if rules != null else float(AwAdsRules.SPECS["hip_mag"]["default"])
		evened(out, box, hands[0], mag, cover, clear, depth, fov)
	# A written aim hold grows and shrinks about the eye with the gun, by whatever the rules AND the fits above made of it:
	# left at the rules' size over a gun the fit drew smaller, the aimed minigun stood at twice its eye relief, past the arms' reach.
	out.aim_offset = art.aim_offset * (out.view_scale / art.view_scale)
	return out


## Where [param art]'s firing hand closes, in the model's own space: its grip socket, else the point
## `AwHandReach.measure` takes from the model's [param box] (a share along and up the bounds).
static func hand_point(art: AwWeaponVisual, box: AABB) -> Vector3:
	if art.grip_socket.is_finite():
		return art.grip_socket
	if box.size.length() <= 0.0:
		return Vector3.ZERO
	# The model's -Z is forward: along runs from its rear (largest Z) to its front.
	var rear := box.position.z + box.size.z
	return Vector3(0.0, box.position.y + box.size.y * art.grip_up, lerpf(rear, box.position.z, art.grip_along))


## Draws [param out] smaller about its hip muzzle (which stays put) until every one of [param hands] (model space: the firing
## hand's grip, the support hand's) is drawn no further right or down than [param most] (0..1 screen, y down; 0 = no
## limit) through the hands' lens. The fit places the model's origin; a grip below and behind it was drawn under the bottom edge and the support hand alone read as the grip hand.
static func grip_kept(out: AwWeaponVisual, hands: Array[Vector3], most: Vector2, depth: float, fov: float = FIT_FOV) -> void:
	if (most.x <= 0.0 and most.y <= 0.0) or kept_hand(out, hands, most, depth, fov):
		return
	var scale := out.view_scale
	var offset := out.view_offset
	var muzzle := out.hip_muzzle()
	# Shrunk about the muzzle the hand also goes deeper, so it moves further on screen than its share: the largest size that
	# keeps it in is reached by halving (a ratio step overshoots, rifle y 0.97 to 0.82).
	var lo := 0.2
	var hi := 1.0
	for i in 14:
		var k := (lo + hi) * 0.5
		out.view_scale = scale * k
		out.view_offset = offset
		out.view_offset += muzzle - out.hip_muzzle()
		if kept_hand(out, hands, most, depth, fov):
			lo = k
		else:
			hi = k
	out.view_scale = scale * lo
	out.view_offset = offset
	out.view_offset += muzzle - out.hip_muzzle()
	# Shrunk about a far muzzle the grip went further out: the same picture, nearer.
	nearer(out, GRIP_FAR, depth)


## The closest a gun brought nearer by [method evened] draws its muzzle to the screen's centre (0..1 screen).
const EVEN_MUZZLE_MIN := Vector2(0.53, 0.53)


## Brings a gun drawn smaller than [param mag] (its `view_scale` per metre to the firing [param hand]; 0 = off) nearer along the eye's line to
## that hand, so guns draw alike and the hand stays put on screen; stops at [param cover], near the centre or [param clear] metres from the eye.
# hot-script: placement math, once per equip or fitting change
static func evened(out: AwWeaponVisual, box: AABB, hand: Vector3, mag: float, cover: Vector2, clear: float, depth: float, fov: float) -> void:
	var at: Vector3 = out.view_transform() * hand + Vector3(0.0, 0.0, depth)
	var ahead := -at.z
	if mag <= 0.0 or ahead <= FIT_NEAR or out.view_scale >= mag * ahead:
		return
	var offset := out.view_offset
	var size := screen_size(out, box, depth, fov)
	var limit := Vector2(maxf(cover.x, size.x) if cover.x > 0.0 else 1.0, maxf(cover.y, size.y) if cover.y > 0.0 else 1.0)
	var muzzle := screen_point(out.hip_muzzle(), fov, depth).min(EVEN_MUZZLE_MIN)
	var near := minf(nearest_corner(out, box, depth), maxf(clear, FIT_NEAR))
	var lo := 1.0
	var hi := mag * ahead / out.view_scale
	for i in 12:
		var k := (lo + hi) * 0.5
		out.view_offset = offset + at / k - at
		var drawn := screen_size(out, box, depth, fov)
		var tip := screen_point(out.hip_muzzle(), fov, depth)
		if drawn.x <= limit.x and drawn.y <= limit.y and tip.x >= muzzle.x and tip.y >= muzzle.y and nearest_corner(out, box, depth) >= near:
			lo = k
		else:
			hi = k
	out.view_offset = offset + at / lo - at


## How far in front of the eye [param out]'s nearest [param box] corner is drawn, metres.
# hot-script: placement math, once per equip or fitting change
static func nearest_corner(out: AwWeaponVisual, box: AABB, depth: float) -> float:
	var xf := out.view_transform()
	var least := INF
	for c in 8:
		least = minf(least, -(xf * box.get_endpoint(c)).z - depth)
	return least


## Whether every one of [param hands] on [param out] is drawn within [param most] (0 = no limit on that axis).
static func kept_hand(out: AwWeaponVisual, hands: Array[Vector3], most: Vector2, depth: float, fov: float) -> bool:
	var xf := out.view_transform()
	for p in hands:
		var at := screen_point(xf * p, fov, depth)
		if (most.x > 0.0 and at.x > most.x) or (most.y > 0.0 and at.y > most.y):
			return false
	return true


## A grenade drawn so its longest side is the rules' `thrown_span`, whatever model the table or a pack gives it.
static func sized_thrown(art: AwWeaponVisual, rules: AwAdsRules) -> AwWeaponVisual:
	if rules == null or art.model_path == "":
		return art
	var size := AwModelCache.bounds(art.model_path).size
	var extent := maxf(size.x, maxf(size.y, size.z))
	if extent <= 0.0:
		return art
	var out := art.duplicate() as AwWeaponVisual
	out.view_scale = rules.thrown_span_for(art.id) / extent
	return out


## The hip rotation (degrees: pitch, yaw muzzle-in, [param roll]) whose bore, from [param art]'s muzzle, passes through
## the point [param zero] metres down the view axis. The lens scales X and Y about that axis, so the point is lens-free.
static func converged(art: AwWeaponVisual, roll: float, zero: float, depth: float = 0.0) -> Vector3:
	var reach := art.muzzle_distance
	if reach <= 0.0 and art.model_path != "":
		reach = AwModelCache.muzzle_distance(art.model_path, art.model_forward)
	var muzzle := art.model_forward.normalized() * reach + art.muzzle_offset
	var target := Vector3(0.0, 0.0, -zero - depth)
	var rot := Vector3(0.0, 0.0, roll)
	# The muzzle moves as the gun turns about the grip; ten rounds settle it even for a near zero.
	for _i in 10:
		var basis := Basis.from_euler(rot * (PI / 180.0)).scaled(Vector3.ONE * art.view_scale)
		var to := (target - (art.view_offset + basis * muzzle)).normalized()
		rot.x = rad_to_deg(asin(clampf(to.y, -1.0, 1.0)))
		rot.y = rad_to_deg(atan2(-to.x, -to.z))
	return rot


## The hip yaw (degrees, positive muzzle-in) that draws a barrel held at [param hold] leaning [param lean] degrees
## toward the screen's middle: the `hip_zero` 0 hold, which stands the barrel up instead of pointing it at the centre.
static func hip_yaw(hold: Vector3, lean: float) -> float:
	var depth := maxf(-hold.z, 0.05)
	var below := maxf(-hold.y, 0.0)
	return -rad_to_deg(atan((hold.x - below * tan(deg_to_rad(lean))) / depth))


## The lens a hip place is fitted under when the caller names none: the one the poses were first written at; 16:9.
const FIT_FOV := 90.0
const FIT_ASPECT := 16.0 / 9.0
## How near and far a fitted grip may come (metres in front of the eye, as drawn: the hands' Z plus the lens's pull).
const FIT_NEAR := 0.1
const FIT_FAR := 1.4
## The farthest a fitted grip is drawn in front of the eye, metres, whatever the lens. A long gun fitted by distance alone went
## 1.0 to 1.4 m out (the sniper 1.40), past where an arm reaches; past this the same picture is drawn with a smaller gun nearer.
const GRIP_FAR := 0.95


## Places sized [param out] as drawn: grip at [param grip] (0..1 screen, y down; lens [param fov], view Z [param depth]), deep enough that the turned muzzle is [param muzzle_y] down.
## A model whose [param box] reaches back past the eye is held [param clear] in front of it and drawn shorter. With [param muzzle_x]
## above 0 the grip slides right until the muzzle is drawn that far across too.
static func fit(out: AwWeaponVisual, box: AABB, grip: Vector2, muzzle_y: float, clear: float, roll: float, zero: float, lean: float, depth: float, fov: float = FIT_FOV, muzzle_x: float = 0.0) -> void:
	var want := grip.y - muzzle_y
	if want <= 0.0:
		return
	var t := tan(deg_to_rad(fov) * 0.5)
	# The far limit is as drawn under the authored lens: a narrower one draws the same picture with the gun further out.
	var far := FIT_FAR * tan(deg_to_rad(FIT_FOV) * 0.5) / t
	var ahead := clampf(-out.view_offset.z - depth, FIT_NEAR, far)
	# A corner near the eye is drawn as far off the axis as under the authored lens only as many times further out as the
	# lens is narrower; behind the eye (a shoulder tube's rear) it is not drawn at all, and the rule stands as written.
	var start_x := grip.x
	var room := clear * tan(deg_to_rad(FIT_FOV) * 0.5) / t if clear > 0.0 else clear
	for i in 33:
		out.view_offset = Vector3((grip.x - 0.5) * 2.0 * t * FIT_ASPECT * ahead, -(grip.y - 0.5) * 2.0 * t * ahead, -ahead - depth)
		out.view_rotation = turned(out, roll, zero, lean, depth)
		if i == 32:
			break
		var drawn := screen_point(out.hip_muzzle(), fov, depth)
		var have := grip.y - drawn.y
		if muzzle_x > 0.0:
			# Only ever further right: a muzzle already right of the mark is shallow enough, and steering it left shortens it.
			grip.x = clampf(grip.x + (muzzle_x - drawn.x), start_x, 1.0)
		# Nearer draws the grip-to-muzzle line longer; a muzzle at or below the grip means far too far.
		var step := 0.8 if have <= 0.001 else clampf(have / want, 0.8, 1.25)
		var xf := out.view_transform()
		var nearest := INF
		for c in 8:
			nearest = minf(nearest, -(xf * box.get_endpoint(c)).z - depth)
		# Moving the grip along the view moves every corner as far: never step nearer than leaves the box [param clear] out.
		# (Stepping first and pushing by the old gap let the last step pull a long stock to 3 cm from the eye.)
		ahead = clampf(maxf(ahead * step, ahead + room - nearest), FIT_NEAR, far)
	nearer(out, GRIP_FAR, depth)


## Draws [param out] smaller about its hip muzzle (which stays put) until its [param box] covers at most
## [param most] (width, height; 0 = no limit) of a 0..1 screen through the hands' lens. A gun whose rear housing reaches
## back toward the eye fills the corner whatever its fitted depth (the minigun 0.65 of the width).
static func covered(out: AwWeaponVisual, box: AABB, most: Vector2, depth: float, fov: float = FIT_FOV, muzzle_x: float = 0.0) -> void:
	if box.size.length() <= 0.0 or (most.x <= 0.0 and most.y <= 0.0):
		return
	# Too tall, the gun first sinks (the screen's bottom edge clips its stock and grip, the reference look) as far as the
	# muzzle may: shrinking alone took a tall launcher shorter than the hip band's shortest gun.
	var size := screen_size(out, box, depth, fov)
	if most.y > 0.0 and size.y > most.y:
		var drawn := screen_point(out.hip_muzzle(), fov, depth)
		shifted(out, Vector2(0.0, clampf(size.y - most.y, 0.0, maxf(SINK_MOST - drawn.y, 0.0))), fov, depth)
	for i in 8:
		size = screen_size(out, box, depth, fov)
		var k := 1.0
		if most.x > 0.0 and size.x > most.x:
			k = minf(k, most.x / size.x)
		if most.y > 0.0 and size.y > most.y:
			k = minf(k, most.y / size.y)
		if k >= 0.999:
			return
		# Clipped at the screen's edge the box shrinks slower than the gun: step a little past the ratio. The muzzle stays
		# put (the grip slides toward it along the bore): shrunk about the grip, a long gun's muzzle fell out of its band.
		var muzzle := out.hip_muzzle()
		out.view_scale *= k * 0.98
		out.view_offset += muzzle - out.hip_muzzle()
		# The bore's slope is the muzzle's place across: a shrunk gun's muzzle is kept at least [param muzzle_x] across.
		if muzzle_x > 0.0:
			var at := screen_point(out.hip_muzzle(), fov, depth)
			shifted(out, Vector2(maxf(muzzle_x - at.x, 0.0), 0.0), fov, depth)


## The lowest a gun sunk to fit its height budget may draw its muzzle (0..1 down the screen).
## (At 0.69 the tall guns' bore draws at 34-36 degrees; it must look straighter.)
const SINK_MOST := 0.63


## Moves [param out] by [param by] of a 0..1 screen as drawn at its muzzle's depth.
static func shifted(out: AwWeaponVisual, by: Vector2, fov: float, depth: float) -> void:
	if by.is_zero_approx():
		return
	var t := tan(deg_to_rad(fov) * 0.5)
	var ahead := maxf(-out.hip_muzzle().z - depth, 0.02)
	out.view_offset += Vector3(by.x * 2.0 * t * FIT_ASPECT * ahead, -by.y * 2.0 * t * ahead, 0.0)


## The screen size of [param out]'s [param box] as drawn, clipped to a 0..1 screen.
static func screen_size(out: AwWeaponVisual, box: AABB, depth: float, fov: float = FIT_FOV) -> Vector2:
	var xf := out.view_transform()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in 8:
		var s := screen_point(xf * box.get_endpoint(c), fov, depth)
		lo = lo.min(s)
		hi = hi.max(s)
	return hi.clamp(Vector2.ZERO, Vector2.ONE) - lo.clamp(Vector2.ZERO, Vector2.ONE)


## Draws [param out] no further than [param most] metres in front of the eye (at Z -[param depth] in the hands' space) without
## changing the picture: place, size and aim hold shrink together about the eye, and a perspective draws that the same.
static func nearer(out: AwWeaponVisual, most: float, depth: float) -> void:
	var ahead := -out.view_offset.z - depth
	if most <= 0.0 or ahead <= most:
		return
	var k := most / ahead
	var eye := Vector3(0.0, 0.0, -depth)
	out.view_offset = eye + (out.view_offset - eye) * k
	out.view_scale *= k
	out.aim_offset *= k


## [param p] (the hands' space, metres) on a 0..1 screen (y down) through a [param fov]-degree hands lens with the view model at Z
## [param depth]; a point at or behind the eye is held 2 cm in front of it.
static func screen_point(p: Vector3, fov: float = FIT_FOV, depth: float = 0.0) -> Vector2:
	var t := tan(deg_to_rad(fov) * 0.5)
	var ahead := maxf(-p.z - depth, 0.02)
	return Vector2(0.5 + 0.5 * p.x / ahead / (t * FIT_ASPECT), 0.5 - 0.5 * p.y / ahead / t)


## The hip turn for [param out]'s place: converged on [param zero] metres, or [method hip_yaw] at zero 0.
static func turned(out: AwWeaponVisual, roll: float, zero: float, lean: float, depth: float) -> Vector3:
	if zero > 0.0:
		return converged(out, roll, zero, depth)
	return Vector3(out.view_rotation.x, hip_yaw(out.view_offset + Vector3(0.0, 0.0, depth), lean), roll)
