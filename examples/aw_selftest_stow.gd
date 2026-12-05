extends RefCounted

## The suite's stow section: at deploy 0 every weapon sits in the one stowed pose (aw_view_stow.gd), so the frame a
## switch swaps one model for the next shows no jump of the gun or the hands; above the band nothing changes, and the
## blend itself turns the gun only a little a frame. Pure transform arithmetic. Reports through the suite's `_begin`,
## `_check` and `_end`.

const Stow := preload("../addons/fc_weapons/view/aw_view_stow.gd")

## The most the blend may add to the gun's turn in one frame of a 30-frame draw (degrees).
const MAX_STEP := 4.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("stow: two weapons meet in one pose at deploy 0")
	suite._check("the stow is whole at deploy 0 and gone from its band up",
			is_equal_approx(Stow.weight(0.0), 1.0) and Stow.weight(Stow.BAND) == 0.0 and Stow.weight(1.0) == 0.0 and Stow.weight(NAN) == 0.0)

	# Two rests 40 degrees and 15 cm apart, scaled differently, under two different draw offsets.
	var rifle := Transform3D(Basis.from_euler(Vector3(0.0, 0.07, 0.1)).scaled(Vector3.ONE * 0.68), Vector3(0.15, -0.09, -0.48))
	var pistol := Transform3D(Basis.from_euler(Vector3(0.5, -0.4, 0.3)).scaled(Vector3.ONE * 0.9), Vector3(0.1, -0.15, -0.35))
	var key_a := Transform3D(Basis.from_euler(Vector3(-0.6, -0.2, 0.9)), Vector3(0.03, -0.3, 0.06))
	var key_b := Transform3D(Basis.from_euler(Vector3(0.4, -0.3, 0.6)), Vector3(0.06, -0.42, 0.08))
	var a := Stow.animated(key_a, rifle, 1.0) * rifle
	var b := Stow.animated(key_b, pistol, 1.0) * pistol
	var gap := rad_to_deg(Stow.rigid(a).basis.get_rotation_quaternion().angle_to(Stow.rigid(b).basis.get_rotation_quaternion()))
	suite._check("at deploy 0 both guns are in the stowed pose (%.3f deg, %.4f m apart)" % [gap, a.origin.distance_to(b.origin)],
			gap < 0.01 and a.origin.distance_to(b.origin) < 0.0001 and Stow.rigid(a).is_equal_approx(Stow.pose()))
	suite._check("each keeps its own scale", is_equal_approx(a.basis.get_scale().x, 0.68) and is_equal_approx(b.basis.get_scale().x, 0.9))

	# A 30-frame draw of the pistol: the key's own turn shrinks linearly, the stow eases off; the gun's turn per frame stays small.
	var worst := 0.0
	var last := Quaternion.IDENTITY
	var frames := 30
	for i in frames + 1:
		var d := float(i) / frames
		var key := Transform3D.IDENTITY.interpolate_with(key_b, 1.0 - d)
		var gun := Stow.animated(key, pistol, Stow.weight(d)) * pistol
		var q := gun.basis.get_rotation_quaternion()
		if i > 0:
			var own := rad_to_deg(Transform3D.IDENTITY.interpolate_with(key_b, 1.0 - d).basis.get_rotation_quaternion().angle_to(
					Transform3D.IDENTITY.interpolate_with(key_b, 1.0 - float(i - 1) / frames).basis.get_rotation_quaternion()))
			worst = maxf(worst, rad_to_deg(q.angle_to(last)) - own)
		last = q
	var drawn := Stow.animated(Transform3D.IDENTITY, pistol, Stow.weight(1.0)) * pistol
	suite._check("the blend adds at most %.1f deg a frame to a 30-frame draw (%.2f) and none once drawn" % [MAX_STEP, worst],
			worst <= MAX_STEP and drawn.is_equal_approx(pistol))
	# Two weapons' hands frames (1.6 and 0.7 of life) are one at deploy 0, untouched once drawn, and never step past either.
	var mid := Stow.frame_scale(1.6, 0.5)
	suite._check("the hands frame is life size at deploy 0 for every weapon and its own once drawn (%.3f, %.3f; mid %.3f)" % [
			Stow.frame_scale(1.6, 1.0), Stow.frame_scale(0.7, 1.0), mid],
			is_equal_approx(Stow.frame_scale(1.6, 1.0), 1.0) and is_equal_approx(Stow.frame_scale(0.7, 1.0), 1.0)
			and Stow.frame_scale(1.6, 0.0) == 1.6 and mid > 1.0 and mid < 1.6 and Stow.frame_scale(NAN, 1.0) != 1.0)
	suite._end()
