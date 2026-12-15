extends RefCounted

## The suite's third-person section. A carried gun pressed against a wall stays in the person's hand, level: the person's
## carry poses the arms, so the wall pull (back along the barrel, pitched down about the grip) would tip the barrel
## to the floor out of the hand: the pull goes to the carry instead ([code]carry.wall_pull[/code]), which folds the arm back. With the view model hidden (a third-person camera) the rig draws no shot, and the
## carrier's world model (the gun that camera sees) draws it from its own muzzle. Reports through the suite's `_begin`,
## `_check` and `_end`.

const Hold := preload("aw_selftest_world_hold.gd")
const STEP := 1.0 / 60.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	await _carried_wall()
	_hidden_view_shots()
	carrier_cache()


## The barrel's downward share, the gun's own pull and the pull handed to the person's carry after [param frames] frames
## held against a wall, carry [param carry].
func _against_wall(carry: bool, frames: int) -> Vector3:
	var was := AwWorldModel.person_carry
	AwWorldModel.person_carry = carry
	var person := Hold.Person.new()
	suite.add_child(person)
	var held := AwWorldModel.new()
	held._own_tick = true
	person.add_child(held)
	held.equip(suite._dressed(&"rifle"))
	held.set_ticking(false)
	held.set_process(false)
	var hand := held._holder.global_position
	var length := hand.distance_to(held.muzzle_transform().origin)
	var wall := Hold._box(suite, hand + Vector3.FORWARD * (length * 0.5), Vector3(4.0, 4.0, 0.1))
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	var most := 0.0
	var handed := 0.0
	for _frame in range(frames):
		# The person's carry draws the hand back by up to its WALL_DRAW; this stub person moves the gun the same way.
		held.position = Vector3.BACK * minf(person.carry.wall_pull, AwWorldModel.CARRY_WALL_DRAW)
		held.advance(STEP)
		most = maxf(most, held.wall_amount())
		handed = maxf(handed, person.carry.wall_pull)
	var down := -held.muzzle_direction().y
	wall.free()
	person.free()
	AwWorldModel.person_carry = was
	return Vector3(down, most, handed)


func _carried_wall() -> void:
	suite._begin("a carried gun against a wall stays level in the hand")
	var bare := await _against_wall(false, 40)
	suite._check("without a carry the wall pulls the gun (pull %.3f)" % bare.y, bare.y > 0.05)
	var carried := await _against_wall(true, 40)
	suite._check("with the person's carry the wall leaves the gun in the hand (pull %.3f) and level (barrel down %.2f)"
		% [carried.y, carried.x], carried.y == 0.0 and carried.x < 0.25)
	# The carry folds the arm back instead: before, the pull was dropped and the barrel went into the wall (Rail Rifle judge).
	# The bare gun's muzzle comes back with its pull, so its probe settles short; the carry's arm keeps the gun whole, so
	# its pull is at least the bare one and never past the cap.
	suite._check("with the person's carry the wall pull goes to the carry (%.3f, at least the bare gun's %.3f, at most 0.3)"
		% [carried.z, bare.y], carried.z > 0.05 and carried.z >= bare.y - 0.01 and carried.z <= 0.3 + 0.001)
	suite._end()


func _hidden_view_shots() -> void:
	suite._begin("with the view model hidden the world model draws the shot")
	var carrier := Node3D.new()
	suite.add_child(carrier)
	var rig := AwWeaponRig.new()
	carrier.add_child(rig)
	var view := Node3D.new()
	rig.add_child(view)
	rig._view = view
	rig._fx = Node3D.new()
	rig.add_child(rig._fx)
	var held := AwWorldModel.new()
	carrier.add_child(held)
	held.equip(suite._dressed(&"rifle"))
	held.set_ticking(false)
	held.set_process(false)
	var asks := rig.has_method(&"draws_shots")
	suite._check("the rig answers whether it draws its shots", asks)
	suite._check("with the view on screen the rig draws and the world model stands down",
		asks and bool(rig.call(&"draws_shots")) and held._carrier_draws_its_own())
	view.visible = false
	suite._check("with the view hidden the rig draws nothing and the world model draws from its own muzzle",
		asks and not bool(rig.call(&"draws_shots")) and not held._carrier_draws_its_own())
	carrier.free()
	suite._end()


## A held gun asks once whether a rig beside it draws its shots, and asks again when a rig comes or goes or the gun moves.
func carrier_cache() -> void:
	suite._begin("world model: whether its carrier draws its own shots")
	var carrier := Node3D.new()
	var bare := Node3D.new()
	suite.add_child(carrier)
	suite.add_child(bare)
	var held := AwWorldModel.new()
	held.effects = false
	carrier.add_child(held)
	var before := held._carrier_draws_its_own()
	var rig := AwWeaponRig.new()
	rig._fx = AwShotFx.new()
	carrier.add_child(rig)
	rig._view = Node3D.new()  # set after its setup ran, as setup leaves it: on screen, so the rig draws
	rig.add_child(rig._view)
	suite._check("a rig with its own effects arriving beside the gun is seen", held._carrier_draws_its_own())
	held.reparent(bare)
	suite._check("the gun moved away from that rig asks again", held._carrier_draws_its_own() == before)
	held.reparent(carrier)
	suite._check("and back beside it, sees it again", held._carrier_draws_its_own())
	var fx := rig._fx
	carrier.remove_child(rig)
	suite._check("the rig gone, the gun draws its own again", held._carrier_draws_its_own() == before)
	rig.free()
	fx.free()
	carrier.queue_free()
	bare.queue_free()
	suite._end()
