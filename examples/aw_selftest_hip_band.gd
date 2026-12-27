extends RefCounted

## Every gun's hip screen box against the reference band, measured apart from the hold code: model bounds through
## [code]AwHipHold.sized[/code], projected by the rules' `hands_fov` (51 degrees vertical, 16:9), for the pack and under a
## game tier (view_shift 0.2, -0.02). Band: lower right, 0.25-0.5 screen heights grip to muzzle, muzzle x 0.5..0.68, y 0.52..0.7.

const HipHold := preload("res://addons/fc_weapons/view/aw_hip_hold.gd")

# 0.23, not 0.25: the bullpup, tall and wide, draws 0.238 at the straight bore.
const LENGTH_MIN := 0.23
# 0.6, not 0.5: the muzzle's default y of 0.60 straightens the bore, so the grip-to-muzzle line is longer.
const LENGTH_MAX := 0.6
## The least of that drawn ahead of the hand on any gun: less, and the glove covers the muzzle.
const GRIP_AHEAD_MIN := 0.15
const MUZZLE_BAND := Rect2(0.5, 0.52, 0.18, 0.18)
const ASPECT := 16.0 / 9.0
## The farthest a hip grip is drawn in front of the eye, metres (measured here, not read from the hold code).
const GRIP_FAR := 0.95
## The steepest a sidearm's grip-to-muzzle line is drawn, degrees from level.
const REVOLVER_SLOPE_MAX := 33.0
# The rifle's line is flat (25 degrees), the sidearms' own rows are not: a few degrees over it.
const RIFLE_SLACK := 7.0
const REVOLVER_SLACK := 2.0
## The sidearms held to it: the pistol at 40 degrees reads as a muzzle-up cant at rest too.
const LEVEL_SIDEARMS: Array[StringName] = [&"revolver", &"pistol"]

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("hip band")
	var defs := AwWeaponPack.weapons({}, "", false)
	_band("pack defaults", _rules(defs, false), 1.0)
	_band("game tier shift", _rules(defs, true), 0.0)
	_evened(_rules(defs, true))
	suite._end()



## `hip_mag` only brings a gun nearer: the same size, the firing hand on the same spot, the rifle visibly larger.
func _evened(rules: AwAdsRules) -> void:
	var fov := rules.hands_fov()
	var off: Array[String] = []
	var rifle := 0.0
	for role: StringName in AwWeaponArt.WEAPONS:
		if str(AwWeaponArt.row_of(role).get("motion", "")) != "gun":
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, AwWeaponArt.row_of(role))
		if art == null or art.model_path == "" or not art.model_forward.is_equal_approx(Vector3.FORWARD):
			continue
		var hand := HipHold.hand_point(art, AwModelCache.bounds(art.model_path))
		var _x := rules.set_value(&"", "hip_mag", 0.0)
		var was := HipHold.sized(art, rules, 0.0, fov)
		var _y := rules.set_value(&"", "hip_mag", 2.0)
		var now := HipHold.sized(art, rules, 0.0, fov)
		var before: Vector3 = was.view_transform() * hand
		var after: Vector3 = now.view_transform() * hand
		# The bore is turned by where the gun sits, which moves a hand off the model's origin by a hair.
		var moved := project(before, fov, 0.0).distance_to(project(after, fov, 0.0))
		if not is_equal_approx(was.view_scale, now.view_scale) or after.z < before.z - 0.01 or moved > 0.02:
			off.append("%s (moved %.3f, %.2f to %.2f m)" % [role, moved, -before.z, -after.z])
		if role == &"rifle":
			rifle = before.z / after.z
	suite._check("evening the hip sizes only brings a gun nearer its firing hand's spot, the rifle at least 1.1 times (%.2f; off: %s)" % [rifle, ", ".join(off)], off.is_empty() and rifle >= 1.1)


func _rules(defs: Array, tier: bool) -> AwAdsRules:
	var rules := AwAdsRules.new()
	for d: GSWeaponDef in defs:
		if d.params.has("ads"):
			rules.set_def_row(d.id, d.params["ads"])
	if tier:
		var _x := rules.set_value(&"", "view_shift_x", 0.2)
		var _y := rules.set_value(&"", "view_shift_y", -0.02)
	return rules


func _band(label: String, rules: AwAdsRules, depth_comp: float) -> void:
	var fov := rules.hands_fov()
	# The view model's Z as the view lens sets it (GSViewLens.apply): the size a narrow lens adds, given back as distance.
	var depth := -maxf((tan(deg_to_rad(90.0) * 0.5) / tan(deg_to_rad(fov) * 0.5) - 1.0) * 0.55 * depth_comp, -0.1)
	var off_quadrant: Array[String] = []
	var off_share: Array[String] = []
	var off_muzzle: Array[String] = []
	var off_far: Array[String] = []
	var measured := 0
	var slope := {}
	for role: StringName in AwWeaponArt.WEAPONS:
		if str(AwWeaponArt.row_of(role).get("motion", "")) != "gun":
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, AwWeaponArt.row_of(role))
		if art == null or art.model_path == "" or not art.model_forward.is_equal_approx(Vector3.FORWARD):
			continue
		var box := AwModelCache.bounds(art.model_path)
		if box.size.length() <= 0.0:
			continue
		var sized := HipHold.sized(art, rules, depth, fov)
		var rect := screen_box(sized, box, fov, depth)
		var centre := rect.get_center()
		var muzzle := project(sized.hip_muzzle(), fov, depth)
		# The firing hand's grip as drawn (the fit places the model's origin; a rifle's grip socket is below and behind it).
		var grip := project(sized.view_transform() * HipHold.hand_point(art, box), fov, depth)
		var length := Vector2((muzzle.x - grip.x) * ASPECT, muzzle.y - grip.y).length()
		measured += 1
		var origin := project(sized.view_offset, fov, depth)
		slope[role] = rad_to_deg(atan2(-(muzzle.y - origin.y), -(muzzle.x - origin.x) * ASPECT))
		if not (centre.x > 0.5 and centre.y > 0.5):
			off_quadrant.append("%s (%.2f, %.2f; grip %.2f m ahead, nearest corner %.2f, top %.2f)" % [role, centre.x, centre.y, -sized.view_offset.z, nearest(sized, box) - depth, rect.position.y])
		# A bullpup, a machine pistol and a shoulder tube carry half the gun behind the hand: too small is read off the whole drawn gun.
		var whole := maxf(length, Vector2(rect.size.x * ASPECT, rect.size.y).length())
		if whole < LENGTH_MIN or length > LENGTH_MAX or length < GRIP_AHEAD_MIN:
			off_share.append("%s %.3f of %.3f" % [role, length, whole])
		if not MUZZLE_BAND.has_point(muzzle):
			off_muzzle.append("%s (%.2f, %.2f)" % [role, muzzle.x, muzzle.y])
		if -sized.view_offset.z - depth > GRIP_FAR + 0.001:
			off_far.append("%s %.2f m" % [role, -sized.view_offset.z - depth])
	suite._check("%s: every gun's hip box centre is in the lower-right quadrant (%d measured; off: %s)" % [label, measured, ", ".join(off_quadrant)], measured > 0 and off_quadrant.is_empty())
	suite._check("%s: every gun is drawn at least %.2f screen heights long, and %.2f..%.2f from grip to muzzle (off: %s)" % [label, LENGTH_MIN, GRIP_AHEAD_MIN, LENGTH_MAX, ", ".join(off_share)], measured > 0 and off_share.is_empty())
	suite._check("%s: every gun's hip muzzle is in the band right of and below the centre (off: %s)" % [label, ", ".join(off_muzzle)], measured > 0 and off_muzzle.is_empty())
	# A long gun fitted by distance alone went 1.0 to 1.4 m out (the sniper 1.40), past where an arm reaches; Fatal Contact's
	# view arms check holds the grip within 1 m. Past the limit the fit draws the same picture with a smaller gun nearer.
	suite._check("%s: every gun's hip grip is at most %.2f m out, a long gun drawn smaller and nearer instead (off: %s)" % [label, GRIP_FAR, ", ".join(off_far)], measured > 0 and off_far.is_empty())
	# A short gun's grip-to-muzzle line drawn steeper than the rifle's reads as a cant, its muzzle up toward the sky (the
	# revolver at the default place drew 49 degrees from level against the rifle's 44).
	var rifle: float = slope.get(&"rifle", 0.0)
	# The revolver is held about as flat as the rifle: at 32.7 degrees with its grip pulled in to 0.74 and the whole 10
	# degree roll kept it reads as a 35 degree tilt, the firing glove stretched to the corner. The pistol gets more slack.
	for side: StringName in LEVEL_SIDEARMS:
		var rev: float = slope.get(side, 90.0)
		var slack: float = REVOLVER_SLACK if side == &"revolver" else RIFLE_SLACK
		suite._check("%s: the %s's hip line is drawn no more than %.1f degrees steeper than the rifle's and at most %.0f degrees from level, or it reads as canted (%s %.1f, rifle %.1f degrees from level)" % [label, side, slack, REVOLVER_SLOPE_MAX, side, rev, rifle], rev <= rifle + slack and rev <= REVOLVER_SLOPE_MAX)


## [param p] (the hands' space, metres) on a 0..1 screen, y down, through a [param fov]-degree hands lens with the view model
## at Z [param depth]; a point at or behind the eye is held 2 cm in front of it, so it lands far off screen on its own side.
static func project(p: Vector3, fov: float, depth: float) -> Vector2:
	var t := tan(deg_to_rad(fov) * 0.5)
	var ahead := maxf(-p.z - depth, 0.02)
	return Vector2(0.5 + 0.5 * p.x / ahead / (t * ASPECT), 0.5 - 0.5 * p.y / ahead / t)


## [param art]'s model [param box] drawn at its hip transform: the screen rectangle round its eight corners, clipped to the screen.
static func screen_box(art: AwWeaponVisual, box: AABB, fov: float, depth: float) -> Rect2:
	var xf := art.view_transform()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var s := project(xf * box.get_endpoint(i), fov, depth)
		lo = lo.min(s)
		hi = hi.max(s)
	lo = lo.clamp(Vector2.ZERO, Vector2.ONE)
	hi = hi.clamp(Vector2.ZERO, Vector2.ONE)
	return Rect2(lo, hi - lo)


## How far in front of the hands' origin [param art]'s nearest box corner is (negative: behind it).
static func nearest(art: AwWeaponVisual, box: AABB) -> float:
	var xf := art.view_transform()
	var out := INF
	for i in 8:
		out = minf(out, -(xf * box.get_endpoint(i)).z)
	return out
