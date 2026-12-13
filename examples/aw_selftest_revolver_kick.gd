extends RefCounted

## The suite's revolver kick section, measured off the pose spring with the gun's own params; reports through `_check`.
## From the hip the barrel already rakes up-left on screen, so a gun climb reads about twice as steep: the gun climbs a
## short kick and the camera carries the visible weight.

var suite: Node

## The drawn gun climb of one revolver shot, degrees.
const PEAK_MIN := 5.0
const PEAK_MAX := 9.0
## The camera's turn for one shot, degrees: the visible half of the kick.
const CAMERA_MIN := 4.0


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	var magnum := AwWeaponPack.weapons({}, "", false).filter(func(d: GSWeaponDef) -> bool: return d.id == &"revolver")[0] as GSWeaponDef
	var b := magnum.tuning as GSWeaponBallistics
	var interval := float(magnum.use_interval_ticks) / float(AwWeaponPack.TICK_RATE)
	var trace: Array[float] = suite._kick_trace(magnum.params, Vector2(b.recoil_pitch, b.recoil_yaw), interval)
	print("  revolver kick: recoil %.2f, gun peak %.2f deg, camera peak %.2f deg, back %.3f m" % [b.recoil_pitch, trace[1], trace[0], trace[2]])
	suite._check("a revolver shot kicks visibly: the camera turns %.0f+ degrees and the floor is 5+" % CAMERA_MIN,
		trace[0] >= CAMERA_MIN and float(magnum.params.get(&"view_kick_min", 0.0)) >= 5.0)
	suite._check("a revolver shot's drawn gun climb peaks between %.0f and %.0f degrees" % [PEAK_MIN, PEAK_MAX],
		trace[1] >= PEAK_MIN and trace[1] <= PEAK_MAX)
