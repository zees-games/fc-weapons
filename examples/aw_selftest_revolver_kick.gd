extends RefCounted

## The suite's revolver kick section, measured off the pose spring with the gun's own params; reports through `_check`.
## From the hip the barrel already rakes up on screen, so a gun climb reads about three times as steep (a 9 degree climb
## raked it 25-45 degrees in the real match): the gun climbs a short capped kick and the camera carries the visible weight.

var suite: Node

## The drawn gun climb of one revolver shot, degrees.
const PEAK_MIN := 2.5
const PEAK_MAX := 4.0
## The camera's turn for one shot, degrees: the visible half of the kick.
const CAMERA_MIN := 4.0
## An automatic's drawn climb, degrees: a held trigger stacks kicks, and from the hip a stacked 6 degree climb raked the rifle's
## line 15 degrees up on screen, read as canted about 40 degrees (rm14, rm18 rifle D1). Capped like the belt gun's.
const AUTO_PEAK_MAX := 3.0


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	var magnum := AwWeaponPack.weapons({}, "", false).filter(func(d: GSWeaponDef) -> bool: return d.id == &"revolver")[0] as GSWeaponDef
	var b := magnum.tuning as GSWeaponBallistics
	var interval := float(magnum.use_interval_ticks) / float(AwWeaponPack.TICK_RATE)
	var trace: Array[float] = suite._kick_trace(magnum.params, Vector2(b.recoil_pitch, b.recoil_yaw), interval)
	print("  revolver kick: recoil %.2f, gun peak %.2f deg, camera peak %.2f deg, back %.3f m" % [b.recoil_pitch, trace[1], trace[0], trace[2]])
	var most := float(magnum.params.get(&"view_kick_max", 0.0))
	suite._check("a revolver shot kicks visibly: the camera turns %.0f+ degrees and the floor reaches the cap" % CAMERA_MIN,
		trace[0] >= CAMERA_MIN and most > 0.0 and float(magnum.params.get(&"view_kick_min", 0.0)) >= most)
	suite._check("a revolver shot's drawn gun climb peaks between %.0f and %.0f degrees" % [PEAK_MIN, PEAK_MAX],
		trace[1] >= PEAK_MIN and trace[1] <= PEAK_MAX)
	var loose: Array[String] = []
	for d: GSWeaponDef in AwWeaponPack.weapons({}, "", false):
		if &"sidearm" in d.tags:
			var cap := float(d.params.get(&"view_kick_max", 0.0))
			if cap <= 0.0 or cap > PEAK_MAX:
				loose.append(str(d.id))
	suite._check("every sidearm's drawn climb is capped at %.0f degrees or less: %s" % [PEAK_MAX, ", ".join(loose)], loose.is_empty())
	var stacked: Array[String] = []
	for d: GSWeaponDef in AwWeaponPack.weapons({}, "", false):
		if d.fire_mode == GSWeaponDef.Fire.AUTO and not &"sidearm" in d.tags:
			var cap := float(d.params.get(&"view_kick_max", 0.0))
			if cap <= 0.0 or cap > AUTO_PEAK_MAX:
				stacked.append(str(d.id))
	suite._check("every automatic's drawn climb is capped at %.0f degrees or less, so a held burst stays on its hip line: %s" % [AUTO_PEAK_MAX, ", ".join(stacked)], stacked.is_empty())
	_stream_tremble()


## A held stream asks for no recoil: its gun trembles over a second of fire, small, and the camera does not turn at all.
func _stream_tremble() -> void:
	var beamer := AwWeaponPack.weapons({}, "", false).filter(func(d: GSWeaponDef) -> bool: return d.id == &"beamer")[0] as GSWeaponDef
	var b := beamer.tuning as GSWeaponBallistics
	var pose := AwWeaponPose.make()
	pose.tunables.apply_kick(beamer.params)
	var every := maxi(1, roundi(120.0 * float(beamer.use_interval_ticks) / float(AwWeaponPack.TICK_RATE)))
	var tilt := 0.0
	var turned := 0.0
	for i in range(120):
		if i % every == 0:
			pose.punch(Vector2(b.recoil_pitch, b.recoil_yaw), true)
		pose.advance(1.0 / 120.0, Vector2.ZERO, 0.0, true)
		tilt = maxf(tilt, absf(pose._extra_pitch))
		turned = maxf(turned, pose.view_punch().length())
	print("  beamer tremble: gun %.2f deg, camera %.3f deg" % [tilt, turned])
	suite._check("the beam's gun trembles while it fires and the camera stays still", tilt > 0.1 and tilt < 2.0 and turned < 0.001)
