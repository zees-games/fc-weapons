extends RefCounted

## The hip hold a view model draws a weapon at under the ADS rules: its size, its place, and the turn that
## points the barrel at the screen's centre. By path, like the iron sight: no global name for a helper.


## A copy of [param art] at [param rules]' size and place (the table's own is never changed); [param depth] is the
## view model's own Z, the lens's pull-in. Null rules keep the art's size and place but still turn the barrel.
static func sized(art: AwWeaponVisual, rules: AwAdsRules, depth: float) -> AwWeaponVisual:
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
	if rules != null and rules.hip_fit_for(art.id) and art.model_path != "":
		var want := rules.hip_fit_box_for(art.id)
		fit(out, AwModelCache.bounds(art.model_path), want.x, want.y, want.z, roll, zero, lean, depth)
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


## The lens a hip box is fitted under: the hands' authored one (the view lens keeps a model's apparent size at any other), 16:9.
const FIT_FOV := 90.0
const FIT_ASPECT := 16.0 / 9.0
## How near and far a fitted grip may come (metres in front of the eye).
const FIT_NEAR := 0.1
const FIT_FAR := 1.4


## Places [param out] (already sized and turned) by its screen box instead of its written hold: its model's box seen through
## the hands' lens starts [param left] across and [param top] down the screen (the muzzle just right of and below the
## crosshair, the gun's top in view) and covers [param share] of the screen once clipped to it, moving only the grip's place.
## A hold in metres reads very differently per model and lens, so the screen box decides where the gun is drawn.
static func fit(out: AwWeaponVisual, box: AABB, left: float, top: float, share: float, roll: float, zero: float, lean: float, depth: float) -> void:
	if box.size.length() <= 0.0 or share <= 0.0:
		return
	var t := tan(deg_to_rad(FIT_FOV) * 0.5)
	for _i in 32:
		var rect := screen_rect(out, box)
		var lo := Vector2(rect.x, rect.y)
		var clipped := rect.z
		var ahead := clampf(-out.view_offset.z, FIT_NEAR, FIT_FAR)
		# Screen fractions to metres at the grip's depth (the box's near corner is nearer, so this undershoots; the rounds close it).
		out.view_offset.x += (left - lo.x) * 2.0 * t * FIT_ASPECT * ahead
		out.view_offset.y -= (top - lo.y) * 2.0 * t * ahead
		if clipped > 0.0:
			ahead = clampf(ahead * clampf(sqrt(clipped / share), 0.85, 1.18), FIT_NEAR, FIT_FAR)
		out.view_offset.z = -ahead
		out.view_rotation = turned(out, roll, zero, lean, depth)


## The hip turn for [param out]'s place: converged on [param zero] metres, or [method hip_yaw] at zero 0.
static func turned(out: AwWeaponVisual, roll: float, zero: float, lean: float, depth: float) -> Vector3:
	if zero > 0.0:
		return converged(out, roll, zero, depth)
	return Vector3(out.view_rotation.x, hip_yaw(out.view_offset + Vector3(0.0, 0.0, depth), lean), roll)


## [param art]'s model [param box] at its hip transform through the fit lens, on a 0..1 screen (y down): its top-left corner
## unclipped (x, y) and the share of the screen it covers once clipped (z). A corner at or behind the eye is held 2 cm in front of it.
static func screen_rect(art: AwWeaponVisual, box: AABB) -> Vector3:
	var t := tan(deg_to_rad(FIT_FOV) * 0.5)
	var xf := art.view_transform()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var p := xf * box.get_endpoint(i)
		var ahead := maxf(-p.z, 0.02)
		var s := Vector2(0.5 + 0.5 * p.x / ahead / (t * FIT_ASPECT), 0.5 - 0.5 * p.y / ahead / t)
		lo = lo.min(s)
		hi = hi.max(s)
	var c_lo := lo.clamp(Vector2.ZERO, Vector2.ONE)
	var c_hi := hi.clamp(Vector2.ZERO, Vector2.ONE)
	return Vector3(lo.x, lo.y, (c_hi.x - c_lo.x) * (c_hi.y - c_lo.y))
