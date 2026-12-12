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
		# A written aim hold grows about the eye with the gun, or the sight drops below the line of sight.
		out.aim_offset = art.aim_offset * rules.view_scale_for(art.id)
		lean = rules.hip_lean_for(art.id)
		cant = rules.hip_cant_for(art.id)
		zero = rules.hip_zero_for(art.id)
	var roll := art.view_rotation.z * cant
	out.view_rotation = turned(out, roll, zero, lean, depth)
	# Null rules still fit, by the SPECS defaults: every caller (the game, the lab, a kill view) draws the same hip place.
	var fits: bool = rules.hip_fit_for(art.id) if rules != null else bool(AwAdsRules.SPECS["hip_fit"]["default"])
	if fits and art.model_path != "":
		var want := rules.hip_fit_place_for(art.id) if rules != null else AwAdsRules.default_hip_fit_place()
		var clear: float = rules.hip_fit_clear_for(art.id) if rules != null else float(AwAdsRules.SPECS["hip_fit_clear"]["default"])
		fit(out, AwModelCache.bounds(art.model_path), Vector2(want.x, want.y), want.z, clear, roll, zero, lean, depth, fov)
	return out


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


## Places [param out] (already sized) by where it is drawn instead of its written hold: the grip (the model's origin) at
## [param grip] on a 0..1 screen (y down) through the hands' lens ([param fov] degrees, the view model at Z [param depth]), and the grip as deep as puts the muzzle, turned by the hip
## turn toward the crosshair, [param muzzle_y] down the screen. So the gun runs from the lower right up toward the centre
## and its side shows, the same size on screen whatever the model's metres. A model whose [param box] reaches back past
## the eye from there is held further out, [param clear] in front of it (so no part is drawn through the head), and drawn shorter.
static func fit(out: AwWeaponVisual, box: AABB, grip: Vector2, muzzle_y: float, clear: float, roll: float, zero: float, lean: float, depth: float, fov: float = FIT_FOV) -> void:
	var want := grip.y - muzzle_y
	if want <= 0.0:
		return
	var t := tan(deg_to_rad(fov) * 0.5)
	# The far limit is as drawn under the authored lens: a narrower one draws the same picture with the gun further out.
	var far := FIT_FAR * tan(deg_to_rad(FIT_FOV) * 0.5) / t
	var ahead := clampf(-out.view_offset.z - depth, FIT_NEAR, far)
	# A corner near the eye is drawn as far off the axis as under the authored lens only as many times further out as the
	# lens is narrower; behind the eye (a shoulder tube's rear) it is not drawn at all, and the rule stands as written.
	var room := clear * tan(deg_to_rad(FIT_FOV) * 0.5) / t if clear > 0.0 else clear
	for i in 33:
		out.view_offset = Vector3((grip.x - 0.5) * 2.0 * t * FIT_ASPECT * ahead, -(grip.y - 0.5) * 2.0 * t * ahead, -ahead - depth)
		out.view_rotation = turned(out, roll, zero, lean, depth)
		if i == 32:
			break
		var have := grip.y - screen_point(out.hip_muzzle(), fov, depth).y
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
