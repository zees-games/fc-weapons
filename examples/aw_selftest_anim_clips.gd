extends RefCounted

## Checks born of the anim_review failures (Nightly fc-test-scenes-all-1): a clip's per-frame jumps at 60 fps.
## Split out of aw_selftest.gd for file size; reports through the suite's `_begin`, `_check` and `_end`.

const STEP := 1.0 / 60.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("anim_review clips do not jump")
	_throw_release()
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


