extends RefCounted

## The composed reload in gs-sim against the script: every gun's reload, with rounds left and from empty, must put the
## hands, the bolt, the magazine and each part in the same place; a sequence that overrides a sampler must run its own.

const ReloadSequence := preload("res://addons/fc_weapons/view/aw_reload_sequence.gd")
const ReloadNative := preload("res://addons/fc_weapons/view/aw_reload_native.gd")
const ReloadTubes := preload("res://addons/fc_weapons/view/aw_reload_tubes.gd")
const FeedCover := preload("res://addons/fc_weapons/view/aw_feed_cover.gd")
const SECTION := "the native reload follows the script"
const STEPS := 97
## A 32-bit float's rounding on numbers of this size.
const TOLERANCE := 0.000002


## A game's own sequence: the left hand stays put.
class OwnHand extends "res://addons/fc_weapons/view/aw_reload_sequence.gd":
	func left_hand(_f: float) -> Vector3:
		return Vector3.ONE


var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not ClassDB.class_exists(ReloadNative.NATIVE_CLASS):
		return
	suite._begin(SECTION)
	var was := ReloadNative.native_enabled
	var rows := AwWeaponArt.weapon_rows("")
	var compared := 0
	var scripted: Array[String] = []
	var apart: Array[String] = []
	var worst := 0.0
	var sample: AwWeaponVisual = null
	for role: StringName in rows:
		if rows[role]["motion"] != "gun":
			continue
		var art := AwWeaponVisual.make(role)
		AwArtDress.apply(art, rows[role])
		if ReloadSequence.style_of(art) == &"generic":
			continue
		sample = art
		for left: int in [30, 0]:
			var seq := _composed(ReloadSequence.new(), art, left)
			ReloadNative.native_enabled = true
			if seq.answer(0.5).size() != ReloadNative.ANSWER:
				scripted.append("%s/%d" % [role, left])
				continue
			compared += 1
			var off := _difference(seq)
			worst = maxf(worst, off)
			if off > TOLERANCE:
				apart.append("%s/%d %.6f" % [role, left, off])
	suite._check("every gun's reload is asked natively %s" % [scripted], compared > 0 and scripted.is_empty())
	suite._check("%d reloads agree (%.9f) %s" % [compared, worst, apart], apart.is_empty())

	ReloadNative.native_enabled = true
	var own := _composed(OwnHand.new(), sample, 30)
	suite._check("a sequence with its own hand keeps it", own.answer(0.5).is_empty() and own.left_hand(0.5) == Vector3.ONE)
	ReloadNative.native_enabled = false
	suite._check("switched off, the script answers", _composed(ReloadSequence.new(), sample, 30).answer(0.5).is_empty())
	ReloadNative.native_enabled = was
	suite._end()


func _composed(seq: ReloadSequence, art: AwWeaponVisual, left: int) -> ReloadSequence:
	var anchors := ReloadSequence.anchors_for(Vector3.ZERO, Vector3(0, 0, -0.3), Vector3(0, 0, -0.6), null,
			art.reload.get("anchors", {}), Transform3D.IDENTITY)
	seq.compose(art, anchors, 30, left, 0.0)
	return seq


## The largest difference of any answer over the reload; infinite when a part shows on one side only.
func _difference(seq: ReloadSequence) -> float:
	var worst := 0.0
	var to_holder := Transform3D(Basis.from_euler(Vector3(0.2, -0.4, 0.1)), Vector3(0.1, -0.2, 0.3))
	var own := Transform3D(Basis.from_euler(Vector3(0.0, 0.3, 0.0)), Vector3(0.0, -0.05, 0.02))
	for step in STEPS + 1:
		var f := float(step) / STEPS
		ReloadNative.native_enabled = false
		var by_script := _all(seq, f)
		var shown := _placed_by_script(seq, f, to_holder, own)
		ReloadNative.native_enabled = true
		var by_native := _all(seq, f)
		var placed := seq.placed(f, to_holder, 1.2, true, own)
		for i in by_script.size():
			worst = maxf(worst, absf(by_script[i] - by_native[i]))
		if placed.size() != shown.size():
			return INF
		for k in placed.size():
			if (placed[k] == null) != (shown[k] == null):
				return INF
			if placed[k] == null:
				continue
			var a: Transform3D = placed[k]
			var b: Transform3D = shown[k]
			if a.origin.is_finite() != b.origin.is_finite():
				return INF
			if not a.origin.is_finite():
				continue
			worst = maxf(worst, a.origin.distance_to(b.origin))
			for axis in 3:
				worst = maxf(worst, a.basis[axis].distance_to(b.basis[axis]))
	return worst


func _all(seq: ReloadSequence, f: float) -> PackedFloat64Array:
	var hand := seq.left_hand(f)
	var grip := seq.right_offset(f)
	var bolt := seq.bolt_stroke(f)
	return PackedFloat64Array([hand.x, hand.y, hand.z, grip.x, grip.y, grip.z, bolt.x, bolt.y, seq.handle_reach(f),
			float(seq.holds_magazine(f)), float(seq.own_magazine_out(f)), ReloadTubes.drum_angle(seq, f) * 0.01,
			FeedCover.share_at(seq, f)])


## Each part as aw_reload_props.gd stands it in script.
func _placed_by_script(seq: ReloadSequence, f: float, to_holder: Transform3D, own: Transform3D) -> Array:
	var placed: Array = []
	placed.resize(seq.props.size())
	for e: Dictionary in seq.props_at(f):
		if not e.shown:
			continue
		var at: Vector3 = to_holder * (e.at as Vector3)
		var turned := Basis.from_euler((e.turn as Vector3) * (PI / 180.0))
		if e.get("own", false):
			placed[e.index] = Transform3D(turned, at) * own
		else:
			placed[e.index] = Transform3D(turned.scaled(Vector3.ONE * 1.2 * float(e.get("size", 1.0))), at)
	return placed
