extends RefCounted

## The suite's barrel smoke and shove section: every gun that burns powder has its heat figures, a hot automatic smokes on
## after the trigger is let go, a heavy single puffs with every shot, and the drawn kick is heavier for the heavier gun.

const Heat := preload("../addons/fc_weapons/content/aw_barrel_heat.gd")
const FRAME := 1.0 / 60.0
const Smoke := preload("../addons/fc_weapons/view/aw_barrel_smoke.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("barrel smoke and shove")
	_figures()
	_kicks()
	if ClassDB.class_exists(&"GSSimBarrelSmoke"):
		_smoke()
	suite._end()


func _defs() -> Array[GSWeaponDef]:
	return AwWeaponPack.weapons({}, "", false)


func _def(id: StringName) -> GSWeaponDef:
	return _defs().filter(func(d: GSWeaponDef) -> bool: return d.id == id)[0]


func _figures() -> void:
	var missing: Array[String] = []
	for d in _defs():
		if Heat.Ballistics.fires_bullets(d) and Heat.index_for(d) < 0:
			missing.append(str(d.id))
	suite._check("every gun that fires a bullet has a barrel: %s" % ", ".join(missing), missing.is_empty())
	suite._check("a blade, a thrown thing and an energy gun have none", Heat.index_for(_def(&"knife")) < 0
		and Heat.index_for(_def(&"frag")) < 0 and Heat.index_for(_def(&"beamer")) < 0 and Heat.index_for(null) < 0)
	suite._check("five figures a class go to the library", Heat.figures().size() == Heat.CLASSES.size() * Heat.SMOKE_COLUMNS)
	var smg := Heat.shove(_def(&"smg"))
	var sniper := Heat.shove(_def(&"sniper"))
	suite._check("a sniper shoves its figure over 1.5 times an SMG's, rolls it more and settles slower",
		sniper[0] > smg[0] * 1.5 and sniper[1] > smg[1] and sniper[2] > smg[2])


## Peaks of one shot and of a one-second burst off the pose spring: [gun degrees, metres back, burst metres back, and what is
## left of either a second after].
func _kick(id: StringName) -> Array[float]:
	var d := _def(id)
	var b := d.tuning as GSWeaponBallistics
	var recoil := Vector2(b.recoil_pitch, b.recoil_yaw)
	var interval := float(d.use_interval_ticks) / float(AwWeaponPack.TICK_RATE)
	var one: Array[float] = suite._kick_trace(d.params, recoil, interval)
	var pose := AwWeaponPose.make()
	pose.tunables.apply_kick(d.params)
	pose.fire_interval = interval
	var burst := 0.0
	var next := 0.0
	for i in range(360):
		var at := i / 120.0
		if at < 1.0 and at >= next:
			next += interval
			pose.punch(recoil, true)
		pose.advance(1.0 / 120.0, Vector2.ZERO, 0.0, true)
		burst = maxf(burst, pose._kick + pose._extra_back)
	return [one[1], one[2], burst, absf(pose._kick + pose._extra_back) + absf(pose._kick_rotation.x + pose._extra_pitch)]


func _kicks() -> void:
	var peaks := {}
	for id: StringName in [&"pistol", &"revolver", &"derringer", &"machine_pistol", &"smg", &"rifle", &"battle_rifle", &"burst_rifle",
			&"lmg", &"minigun", &"shotgun", &"marksman", &"sniper", &"launcher"]:
		peaks[id] = _kick(id)
		print("  kick %-15s gun %5.2f deg, back %.3f m, burst back %.3f m, left %.4f" % ([id] + peaks[id]))
	var light := maxf(maxf(peaks[&"pistol"][1], peaks[&"smg"][1]), peaks[&"rifle"][1])
	var singles: Array[StringName] = [&"revolver", &"derringer", &"shotgun", &"marksman", &"sniper"]
	suite._check("a magnum, a shotgun, a marksman and a sniper rifle shove the drawn gun back at least twice as far as a pistol, an SMG or a rifle",
		singles.all(func(id: StringName) -> bool: return peaks[id][1] >= light * 2.0))
	suite._check("a sniper shoves the furthest of them", singles.all(func(id: StringName) -> bool: return peaks[id][1] <= peaks[&"sniper"][1]))
	suite._check("a belt gun's burst shoves further than an SMG's or a rifle's",
		peaks[&"lmg"][2] > maxf(peaks[&"smg"][2], peaks[&"rifle"][2]) * 1.25)
	suite._check("every gun is back at its rest two seconds after its last shot", peaks.values().all(func(p: Array) -> bool: return p[3] < 0.02))


## [param shots] of [param id] at its own rate from [param gun], a frame at a time.
func _hold(smoke: Smoke, id: StringName, gun: Node3D, shots: int, layer: int) -> void:
	var d := _def(id)
	var every := maxi(1, roundi(float(d.use_interval_ticks) / float(AwWeaponPack.TICK_RATE) / FRAME))
	for i in shots * every:
		if i % every == 0:
			AwShotFx._frame.smoke_on(smoke, d, gun, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -1.0)), layer, 1.0, true)
		_step(smoke)


## The puffs on the view's draw a moment after one shot of [param id].
func _single(smoke: Smoke, id: StringName, gun: Node3D) -> int:
	smoke.clear()
	AwShotFx._frame.smoke_on(smoke, _def(id), gun, Transform3D.IDENTITY, 3, 1.0, true)
	_wait(smoke, 0.1)
	return smoke.count(true)


## The strongest puff on the view's draw, 0 to 1, as the material blends it.
func _opacity(smoke: Smoke) -> float:
	var mesh := smoke._view.multimesh
	var most := 0.0
	for i in mesh.visible_instance_count:
		most = maxf(most, mesh.get_instance_color(i).a)
	return most * AwShotFx._smoke_mat().albedo_color.a


## One frame of [param smoke] as its node runs it, [constant FRAME] long.
func _step(smoke: Smoke) -> void:
	if smoke._smoke.frame(FRAME, smoke.get_viewport().get_camera_3d()) == 0:
		smoke.set_process(false)


func _wait(smoke: Smoke, seconds: float) -> void:
	for _i in roundi(seconds / FRAME):
		_step(smoke)


func _smoke() -> void:
	var gun := Node3D.new()
	suite.add_child(gun)
	var smoke := Smoke.new()
	suite.add_child(smoke)
	_hold(smoke, &"pistol", gun, 1, 0)
	suite._check("one pistol shot warms the barrel and does not set it smoking", smoke.heat(gun) > 0.0)
	smoke.clear()
	_hold(smoke, &"lmg", gun, 50, -1)
	var firing := smoke.count(false)
	suite._check("a belt gun held for 50 rounds smokes, in the world's draw only (%d puffs)" % firing,
		smoke.heat(gun) < 0.0 and firing > 0 and smoke.count(true) == 0)
	_wait(smoke, 1.5)
	suite._check("it smokes on after the trigger is let go (%d puffs)" % smoke.count(false), smoke.count(false) > 0)
	_wait(smoke, 30.0)
	suite._check("a cold barrel leaves no smoke, and the node sleeps", smoke.count(false) == 0 and not smoke.is_processing())
	_hold(smoke, &"rifle", gun, 25, 3)
	_wait(smoke, 0.4)
	suite._check("a rifle's 25-round burst leaves smoke that can be seen (strongest puff %.2f opaque)" % _opacity(smoke), _opacity(smoke) > 0.15)
	var heavy := _single(smoke, &"sniper", gun)
	var light := _single(smoke, &"smg", gun)
	suite._check("a sniper's single shot puffs more than an SMG's, on the view's draw (%d, %d)" % [heavy, light], heavy > light)
	smoke.clear()
	var was := AwShotFx.rules.barrel_smoke
	AwShotFx.rules.barrel_smoke = 0.0
	suite._check("cl_shotfx_barrel_smoke 0 draws none", _single(smoke, &"sniper", gun) == 0)
	AwShotFx.rules.barrel_smoke = was
	smoke.free()
	var fx := AwShotFx.new()
	fx.sounds = false
	fx.catalogue = GSWeaponCatalogue.new()
	fx.catalogue.add(_def(&"revolver"))
	suite.add_child(fx)
	fx.barrel_node = gun
	fx._frame.smoke(fx, Transform3D.IDENTITY, &"revolver", true, false)
	var drawn := AwFxPool.barrel_smoke(fx)
	suite._check("a revolver's first-person shot leaves its puff through the effects, and heats the drawn gun",
		drawn.count(true) > 0 and drawn.heat(gun) != 0.0 and fx.barrel_node == null)
	drawn.clear()
	fx.free()
	gun.free()
