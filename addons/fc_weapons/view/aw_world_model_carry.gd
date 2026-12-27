@tool
extends "aw_world_model_state.gd"

## [AwWorldModel]'s wall pull-back, sprint carry, support hand and carrier handling, split out to keep each file small.


const BarrelHeat := preload("../content/aw_barrel_heat.gd")


## Metres the gun must be pulled back for a wall [param hit] away from a ray that starts [param arm] behind the hand (INF for none).
static func wall_pull(hit: float, gun_length: float, arm: float = WALL_ARM, margin: float = WALL_MARGIN, max_pull: float = 0.3) -> float:
	if not is_finite(hit) or not is_finite(gun_length):
		return 0.0
	return clampf(arm + gun_length + margin - hit, 0.0, maxf(max_pull, 0.0))


## Probes forward from behind the hand every [constant WALL_PROBE_EVERY] and eases toward the answer.
func _advance_wall(delta: float) -> void:
	_wall_clock += delta
	if wall_response and _wall_clock >= WALL_PROBE_EVERY and _weapon != null and _weapon.visible and is_inside_tree():
		_wall_still += _wall_clock
		_wall_clock = 0.0
		_wall_target = _probe_wall()
	elif not wall_response or _weapon == null:
		_wall_target = 0.0
	# The person's carry poses the arms and the gun with them: a pull here, pitched about the grip in the hand's frame,
	# tipped the barrel to the floor out of the hand (the third-person "rod" against a wall). The carry draws the arm back
	# instead (gs-player-char API 95, carry.wall_pull); the probe measures from where the hand was before it drew back.
	if _carry != null:
		_advance_carry_wall(delta)
		_wall_amount = 0.0
		return
	# Settled away from any wall (nearly every gun nearly every frame): nothing to ease, so no exp.
	if _wall_target == 0.0 and _wall_amount == 0.0:
		return
	_wall_amount = lerpf(_wall_amount, _wall_target, 1.0 - exp(-wall_rate * clampf(delta, 0.0, 0.25)))
	if _wall_target == 0.0 and _wall_amount < 0.002:
		_wall_amount = 0.0

## The carry's own draw-back before it raises the muzzle instead (gs-player-char's WALL_DRAW, mirrored here).
const CARRY_WALL_DRAW := 0.15


## Eases the person carry's wall pull toward the probe's answer and hands it over when it changes; zero once the carry lets go.
func _advance_carry_wall(delta: float) -> void:
	var target := _wall_target
	if target == 0.0 and _carry_wall == 0.0:
		return
	_carry_wall = lerpf(_carry_wall, target, 1.0 - exp(-wall_rate * clampf(delta, 0.0, 0.25)))
	if target == 0.0 and _carry_wall < 0.002:
		_carry_wall = 0.0
	_carry.set(&"wall_pull", _carry_wall)


## Seconds a hand that has not moved since the last probe keeps that answer, so a door closing in front of a still
## player still shows within this long.
const WALL_STILL_SECONDS := 0.5

var _wall_query: PhysicsRayQueryParameters3D
## The probe's exclusions, assigned whole: [code]query.exclude[/code] hands back a copy, so appending to it excluded nothing.
## The carrier's body first (looked up once per tree entry), then any character a hop passed this probe.
var _wall_exclude: Array[RID] = []
var _wall_carrier := RID()
var _wall_carrier_known := false
var _wall_exclude_grown := true
## The last probe's ray start and direction, its answer and the seconds since it was asked of the physics server.
var _wall_from := Vector3.INF
var _wall_forward := Vector3.ZERO
var _wall_last := 0.0
var _wall_still := 0.0


func _probe_wall() -> float:
	var world := get_world_3d()
	if world == null:
		return 0.0
	var person := _person()
	var facing: Node3D = person if person is Node3D else self
	var forward := -facing.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return 0.0
	forward = forward.normalized()
	# Where the hand stands before the carry drew it back, so the answer does not shrink as the arm folds from the wall:
	# measured from the pulled grip it settles at half the pull and a rifle's muzzle stays in the pillar.
	var hand := _holder.global_position + forward * (minf(_carry_wall, CARRY_WALL_DRAW) if _carry != null else _wall_amount)
	var from := hand - forward * WALL_ARM
	if from == _wall_from and forward == _wall_forward and _wall_still < WALL_STILL_SECONDS:
		return _wall_last
	_wall_from = from
	_wall_forward = forward
	_wall_still = 0.0
	_wall_last = _cast_wall(world.direct_space_state, from, forward, _holder.global_position.distance_to(muzzle_transform().origin))
	return _wall_last


## The pull for a ray from [param from] along [param forward], past the carrier's own body and any character.
func _cast_wall(space: PhysicsDirectSpaceState3D, from: Vector3, forward: Vector3, length: float) -> float:
	if _wall_query == null:
		_wall_query = PhysicsRayQueryParameters3D.new()  # perf-lint: allow alloc made once, then reused
		_wall_query.collide_with_areas = false
	var query := _wall_query
	query.from = from
	query.to = from + forward * (WALL_ARM + length + WALL_MARGIN)
	query.collision_mask = wall_mask
	_know_wall_carrier()
	if _wall_exclude_grown:
		_wall_exclude_grown = false
		_wall_exclude.clear()
		if _wall_carrier.is_valid():
			_wall_exclude.append(_wall_carrier)
		query.exclude = _wall_exclude
	for _hop in range(6):
		var found := space.intersect_ray(query)
		if found.is_empty():
			return 0.0
		if found["collider"] is CharacterBody3D:
			_wall_exclude.append(found["rid"])
			query.exclude = _wall_exclude
			_wall_exclude_grown = true
			continue
		return wall_pull(from.distance_to(found["position"]), length, WALL_ARM, WALL_MARGIN, wall_max_pull)
	return 0.0


## Looks the carrier's body up once per tree entry.
func _know_wall_carrier() -> void:
	if _wall_carrier_known:
		return
	_wall_carrier_known = true
	var body := _carrier_body()
	_wall_carrier = (body as CollisionObject3D).get_rid() if body is CollisionObject3D else RID()
	_wall_exclude_grown = true


## Gives [param slot]'s wall probe to the library, which then asks for no script unless a settled gun meets a wall. A
## model with a script of its own keeps [method _probe_wall], so whatever that script overrides still runs.
func _open_wall_probe(native: Object, slot: int, person: Object) -> void:
	if not native_wall_probe or not wall_response or not native.has_method(&"set_wall_probe"):  # perf-lint: allow dynamic_call once as a gun joins a library loop
		return
	if not (get_script() as Script).resource_path.ends_with("/aw_world_model.gd"):
		return
	_know_wall_carrier()
	# The library's answers are not seen here, so the script's next probe asks anew.
	_wall_still = INF
	native.call(&"set_wall_probe", slot, person if person is Node3D else self, _wall_carrier, wall_mask, wall_max_pull,  # perf-lint: allow dynamic_call optional in the library; once as a gun joins one
		_muzzle_local())


## The pull-back now, for a suite and a tool.
func wall_amount() -> float:
	return _wall_amount


## The art's third-person transform, scaled by its pose's share of the figure's hand scale.
func _rest() -> Transform3D:
	if _art == null:
		return Transform3D.IDENTITY
	var rest := _art.world_transform()
	return Transform3D(rest.basis.scaled(Vector3.ONE * AwWeaponArtTable.pose_world_factor(_art.pose)), rest.origin)


## The sprint carry at the current blend into [member _sprint_offset] and [member _sprint_turn], in the hand's frame, about the grip.
func _sprint_carry() -> void:
	if _art == null or _sprint <= 0.0:
		_sprint_offset = Vector3.ZERO
		_sprint_turn = Basis.IDENTITY
		return
	var own_offset := _art.sprint_world_offset.is_finite()
	var own_turn := _art.sprint_world_rotation.is_finite()
	var base: Array = AwWeaponArtTable.sprint_world(_art.pose) if not (own_offset and own_turn) else _NO_SPRINT  # perf-lint: allow untyped_array AwWeaponArtTable.sprint_world's row
	var offset: Vector3 = _art.sprint_world_offset if own_offset else base[0]
	var degrees: Vector3 = _art.sprint_world_rotation if own_turn else base[1]
	degrees *= _sprint
	_sprint_offset = offset * _sprint
	_sprint_turn = Basis.from_euler(Vector3(deg_to_rad(degrees.x), deg_to_rad(degrees.y), deg_to_rad(degrees.z)))


const _NO_SPRINT: Array = []  # perf-lint: allow untyped_array matches AwWeaponArtTable.sprint_world's row
const _NO_CARRY: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


## Whether the art held now takes a support hand ([member _two_art]); asked again after an equip, a model or an art edit.
var _two_known := false
var _two_art := false


## Reads the person's sprint blend and tells it where the support hand goes: every frame, because the holder moves.
func _follow_person(batching: bool = false) -> void:
	var person := _person()
	if person == null:
		_sprint = 0.0
		_carry = null
		return
	_tell_carry(person)
	var blend: Variant = person.get(&"sprint_blend")
	_sprint = clampf(float(blend), 0.0, 1.0) if blend != null else 0.0
	_fold_bipod(person)
	if _seq_slot >= 0 or not (_person_grips if person_cache else person.has_method(&"set_support_grip")):  # The library's reload has the hand.
		return
	if not _two_known:
		_two_known = true
		_two_art = _art != null and _support_local.is_finite() \
			and (_art.hands == 2 or (_art.hands == 0 and AwWeaponArtTable.pose_two_handed(_art.pose)))
	var two := _two_art and _weapon != null and visible and _weapon.visible
	if two and _arm_reach(person) > 0.0:
		person.call(&"set_support_grip", _reachable(_support_world(), person))
		_support_sent = true
	elif two and batching:
		# The ticker's step computes _support_world natively and calls set_support_grip.
		_row_flags |= ROW_SUPPORT
		_support_sent = true
	elif two:
		person.call(&"set_support_grip", _support_world())
		_support_sent = true
	else:
		_send_support(false)


## Stopped while hidden or before its model came, a gun had told the person "no foregrip", so a far body's hand stayed open beside it.
func _rest_support() -> void:
	if visible and _built and _holder != null and is_inside_tree():
		_follow_person()


## How far a third-person attachment's seat tone is mixed back toward the guns' grey: the tone was made for the first
## person's finish, and without that finish a fitted part read as a flat black hole beside the gun.
const ATTACHMENT_LIFT := 0.5


func set_fitting(fitting: GSWeaponFitting) -> void:
	super(fitting)
	if _weapon == null or _art == null:
		return
	_lift_attachments()
	# A fitted foregrip takes the support hand; without one it goes back to the gun's own point.
	var grip := _foregrip_point()
	var at := grip if grip.is_finite() else _support_point_for(_art)
	if at != _support_local:
		_support_local = at
		_place_fore_end()
		_support_changed()


## The middle of the fitted underbarrel grip in the holder's space; INF with none.
func _foregrip_point() -> Vector3:
	var socket := _weapon.find_child("socket_underbarrel", true, false)
	if socket == null or _fitting == null or not _fitting.mounts().has(&"underbarrel"):
		return Vector3.INF
	var box := AABB()
	var seeded := false
	for mi: MeshInstance3D in socket.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.is_queued_for_deletion():
			continue
		var to_holder := mi.transform
		var walk := mi.get_parent()
		while walk != null and walk != _holder:
			if walk is Node3D:
				to_holder = (walk as Node3D).transform * to_holder
			walk = walk.get_parent()
		var part := to_holder * mi.mesh.get_aabb()
		box = part if not seeded else box.merge(part)
		seeded = true
	return box.get_center() if seeded else Vector3.INF


func _lift_attachments() -> void:
	for socket: Node in _weapon.find_children("socket_*", "Node3D", true, false):
		for mi: MeshInstance3D in socket.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null:
				continue
			for surface in mi.mesh.get_surface_count():
				var toned := mi.get_surface_override_material(surface) as BaseMaterial3D
				if toned == null or not toned.has_meta(&"src"):
					continue
				var lifted := _matte_of(toned, 0.2, 0.6, 0.3, Dress.full_tone(toned), ATTACHMENT_LIFT)
				if lifted != null:
					mi.set_surface_override_material(surface, lifted)


## After a build: the art's support hand is looked up again, and told at once by a gun with no frame of its own.
func _support_changed() -> void:
	_two_known = false
	if not is_ticking():
		_rest_support()


## The longest the person's support arm can stretch from its shoulder, in metres; 0 for a person with no skeleton to ask (a stub, a 2D game).
## The figure lengthens the forearm by at most [constant REACH_STRETCH] (gs-player-char's own constant, mirrored here), so a foregrip further off
## than that leaves the hand floating in the air in front of the fore-end. Cached per skeleton.
const REACH_STRETCH := 1.25
const SHOULDER_BONE := &"UpperArm.L"
const WRIST_BONE := &"Middle1.L"
const REACH_MARGIN := 0.93
var _arm_skeleton: Skeleton3D = null
var _arm_bones := PackedInt32Array()
var _arm_rest := 0.0


func _arm_reach(person: Object) -> float:
	if not person.has_method(&"skeleton"):
		return 0.0
	var sk := person.call(&"skeleton") as Skeleton3D  # perf-lint: allow dynamic_call cached per skeleton below
	if sk == null:
		return 0.0
	if sk != _arm_skeleton:
		_arm_skeleton = sk
		_arm_bones = PackedInt32Array([sk.find_bone(SHOULDER_BONE), sk.find_bone(WRIST_BONE)])
		_arm_rest = 0.0
		if _arm_bones[0] >= 0 and _arm_bones[1] >= 0:
			var at := _arm_bones[1]
			while at >= 0 and at != _arm_bones[0]:
				_arm_rest += sk.get_bone_rest(at).origin.length()
				at = sk.get_bone_parent(at)
	return _arm_rest * REACH_STRETCH * REACH_MARGIN * sk.global_transform.basis.get_scale().x


## [param point] pulled back along the gun toward the hand holding it until the support arm reaches it: a hand on the fore-end
## when it can be, on the receiver or handguard when the fore-end is out of reach, never in the air past the gun.
func _reachable(point: Vector3, person: Object) -> Vector3:
	var reach := _arm_reach(person)
	if reach <= 0.0 or not point.is_finite():
		return point
	var shoulder := _arm_skeleton.global_transform * _arm_skeleton.get_bone_global_pose(_arm_bones[0]).origin
	var over := point.distance_to(shoulder) - reach
	if over <= 0.0:
		return point
	var hand := _holder.global_position
	if hand.distance_to(shoulder) > reach:
		# Even the gripping hand is out of reach (a heavy gun held far out): the nearest the arm gets, toward it.
		return shoulder + (hand - shoulder).normalized() * reach
	var low := 0.0
	var high := 1.0
	for _step in 8:
		var mid := (low + high) * 0.5
		if point.lerp(hand, mid).distance_to(shoulder) > reach:
			low = mid
		else:
			high = mid
	return point.lerp(hand, high)


## Folds the bipod while sprinting: a separable `bipod` mesh node (marksman) swings its legs back about its top over the
## middle half of the sprint blend, and out again after. A non-mesh node has no hinge and is scaled to zero; a model
## without one costs a cached miss.
func _fold_bipod(person: Object) -> void:
	if _weapon == null:
		return
	if _bipod_for != _weapon:
		_bipod_for = _weapon
		_bipod = _weapon.find_child("bipod", true, false) as Node3D
		_bipod_rest = _bipod.transform if _bipod != null else Transform3D.IDENTITY
		var mesh := _bipod as MeshInstance3D
		_bipod_hinge = Vector3.INF
		if mesh != null and mesh.mesh != null:
			var box := mesh.mesh.get_aabb()
			_bipod_hinge = _bipod_rest * (box.position + Vector3(box.size.x * 0.5, box.size.y, box.size.z * 0.5))
	if _bipod == null:
		return
	if not _bipod_hinge.is_finite():
		_bipod.scale = Vector3.ZERO if _sprint >= 0.5 else Vector3.ONE
		return
	# The person's own sprint, not `sprint_blend`: that is 0 whenever the figure draws the carry, and the fold never fired.
	var raw: Variant = person.get(&"sprint_raw")
	var sprint := clampf(float(raw), 0.0, 1.0) if raw != null else _sprint
	# Folded too unless the carrier is crouched: a standing carry draws the legs tucked under the gun, not splayed past the hips (FC judge, marksman carry).
	var crouch: Variant = person.get(&"crouch_amount")
	var stowed := 1.0 - smoothstep(0.4, 0.8, float(crouch)) if crouch != null else 0.0
	# A figure that draws a carry has the gun held at the chest, where a deployed bipod reads as a broken silhouette: tucked there too.
	var carried := 1.0 if person.get(&"carry") != null else 0.0
	var fold := maxf(maxf(smoothstep(0.25, 0.75, sprint), stowed), carried)
	# About the gun's sideways axis through the hinge: the legs' feet go from below it to behind it (the muzzle is -Z).
	var swing := Transform3D(Basis(Vector3.RIGHT, FOLD_ANGLE * fold), Vector3.ZERO)
	_bipod.transform = Transform3D(Basis(), _bipod_hinge) * swing * Transform3D(Basis(), -_bipod_hinge) * _bipod_rest
	# Folded all the way it is not drawn: the swung legs stand out of the fore-end as a spike from the front and hang
	# below it from behind, and a folded bipod is not something an opponent reads at range.
	_bipod.visible = fold < 0.999


const FOLD_ANGLE := PI * 0.5
var _bipod_for: Node3D = null
var _bipod: Node3D = null
var _bipod_rest := Transform3D.IDENTITY
var _bipod_hinge := Vector3.INF


## The support hand's point in the world: on the fore-end, or on the reload's path (well, belt) while one shows.
func _support_world() -> Vector3:
	var fore := _holder.global_transform * _support_local
	if _reload_blend <= 0.0:
		return fore
	var well := _holder.global_transform * (_support_local * 0.45)
	var belt := well + Vector3.DOWN * 0.28
	var at: Vector3 = AwWeaponPose.sample_field(RELOAD_SUPPORT_KEYS, _reload_at(), 1)
	var path := fore.lerp(well, clampf(at.x, 0.0, 1.0)).lerp(belt, clampf(at.y, 0.0, 1.0))
	return fore.lerp(path, smoothstep(0.0, 1.0, _reload_blend))


## The person's carry, if it has one and [member person_carry] is on (or [param any]): an object answering `fired`
## and `set_class` on its `carry` property.
func _person_carry(any: bool = false, known: Object = null) -> Object:
	var person := known if known != null else _person()
	if person == null or not (person_carry or any):
		return null
	var carry: Variant = person.get(&"carry")
	if not (carry is Object):
		return null
	if not person_cache or not is_same(carry, _carry_seen):
		_carry_seen = carry
		_carry_seen_ok = (carry as Object).has_method(&"fired") and (carry as Object).has_method(&"set_class")
	return carry if _carry_seen_ok else null


## Gives the person's carry the class of the gun in hand when either changes, and the reload and switch flags.
func _tell_carry(person: Object = null) -> void:
	var carry := _person_carry(true, person)
	if carry != null and not person_carry:
		if _carry_for != &"off":
			carry.call(&"set_class", null)
			_carry_for = &"off"
		carry = null
	if _awake_by != null and (carry == null or carry != _carry or _carry_for != _id):
		_wake()
	if carry == null:
		_drop_carry_wall()
		_carry = null
		return
	if carry != _carry or _carry_for != _id:
		_drop_carry_wall()
		_carry = carry
		_carry_for = _id
		_told_reloading = -1
		_told_switching = -1
		carry.call(&"set_class", carry_class(_art))
		if carry.has_method(&"set_kick"):
			# The figure's shove is this gun's own, from its recoil; an older gs-player-char keeps the class's.
			carry.callv(&"set_kick", BarrelHeat.shove(AwWeaponCatalogue.shared().get_def(_id) if _id != &"" else null))
	# Written when they change: nothing else writes them, and two property sets by name a frame per gun added up.
	var reloading := int(_reloading)
	if reloading != _told_reloading or not person_cache:
		_told_reloading = reloading
		carry.set(&"reloading", _reloading)
	var switching := int(_switching)
	if switching != _told_switching or not person_cache:
		_told_switching = switching
		carry.set(&"switching", _switching)


## Lets the carry's wall pull go when the carry or the gun changes, so a figure never keeps a stale draw-back.
func _drop_carry_wall() -> void:
	if _carry_wall > 0.0 and _carry != null:
		_carry.set(&"wall_pull", 0.0)
	_carry_wall = 0.0


## The carry class (gs-player-char's `GSHumanoidCarry.CLASSES`) [param art] is held as; see [code]aw_carry_class.gd[/code].
static func carry_class(art: AwWeaponVisual) -> Variant:
	return CarryClass.of(art)


func _send_support(_on: bool) -> void:
	if not _support_sent:
		return
	_support_sent = false
	var person := _person()
	if person != null and person.has_method(&"set_support_grip"):
		person.call(&"set_support_grip", Vector3.INF)


var _spent := false


## A thrown weapon with none left: the hand stays empty whatever its action says.
func set_spent(spent: bool) -> void:
	if spent or _spent:
		_spent = spent
		_show_in_hand(not spent)


func _show_in_hand(shown: bool) -> void:
	shown = shown and not _spent
	if _weapon != null and _weapon.visible != shown:
		_weapon.visible = shown
	for part in _attachments:
		if part.visible != shown:
			part.visible = shown


# Internals

## The effects node, taken from [AwFxPool] the first time this hand fires, or built then
## when no pool has one parked.
func _shot_fx() -> AwShotFx:
	if _fx != null and is_instance_valid(_fx):
		# Read every shot, not only at creation: a game that turns sounds off after the
		# first shot (a settings change) would otherwise keep hearing them.
		_fx.sounds = sounds
		return _fx

	_fx = AwFxPool.take_shot_fx()
	if _fx == null:
		_fx = AwShotFx.new()
	_fx.name = "ShotFx"
	_fx.sounds = sounds
	add_child(_fx)
	_fx.exclude_carrier(_carrier_body())
	return _fx


## The nearest physics body above this hand: the character carrying it, whose own capsule
## the barrel starts inside.
func _carrier_body() -> Node:
	var node := get_parent()
	var depth := 0

	while node != null and depth < 8:
		if node is CollisionObject3D:
			return node
		node = node.get_parent()
		depth += 1

	return null


## Whether a first-person rig with effects carries this hand here: asked of the tree, not configured (a forgotten world model
## would play every shot twice), cached until [member rig_epoch] or this model moves. The rig is asked each shot
## ([code]draws_shots[/code]): with its view model hidden (third person) this hand draws the shot from its own muzzle.
func _carrier_draws_its_own() -> bool:
	if _draws_own_epoch != rig_epoch:
		_draws_own = _walk_for_carrier_fx()
		_draws_own_epoch = rig_epoch
	if not _draws_own:
		return false
	if is_instance_valid(_draws_own_rig) and _draws_own_rig.has_method(&"draws_shots"):
		return bool(_draws_own_rig.call(&"draws_shots")) or not is_visible_in_tree()  # perf-lint: allow dynamic_call by method: naming the rig here closes a parser cycle; once per shot
	return true


func _walk_for_carrier_fx() -> bool:
	_draws_own_rig = null
	var node := get_parent()
	var depth := 0

	while node != null and depth < 8:
		for child in node.get_children():
			# By method, not by class: the rig names this script, so naming the rig here closed a parser cycle.
			if child.has_method(&"shot_fx") and child.call(&"shot_fx") != null:
				_draws_own_rig = child
				return true
		node = node.get_parent()
		depth += 1

	return false


## The muzzle in the weapon's own space, a fitted suppressor included. Needs [member _art].
func _muzzle_local() -> Vector3:
	var distance := _art.muzzle_distance
	if distance <= 0.0:
		distance = AwModelCache.muzzle_distance(_art.model_path, _art.model_forward)
	distance = maxf(distance, float(_dressed.get("reach", 0.0)))  # perf-lint: allow dynamic_call Dictionary.get (the fitted optic's row)
	return _art.model_forward.normalized() * distance + _art.muzzle_offset


## Where this weapon's muzzle is in the world, for an effect a watcher can see.
func muzzle_transform() -> Transform3D:
	if _weapon == null or _art == null:
		return global_transform

	var at: Vector3 = _weapon.global_transform * _muzzle_local()
	# Looks down the barrel, unscaled: the weapon's own basis is its model's (the art's forward is rarely -Z and the fit scales it), and a flash given that
	# basis was drawn at the gun's scale and turned across the barrel (FC avatar judge: "flash sideways and tiny").
	var forward := muzzle_direction()
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	return Transform3D(Basis.looking_at(forward, up), at)


## The person this hand belongs to: the nearest node above it that answers both `swing(which)` and `set_hold(kind)`, which gs-player-char's figure does.
## Asked for a throw only, and duck-typed for [method attach_to]'s reason: every game already plays the slash on a swing itself, and the figure has no throw clip,
## so empty-handed arms are what a thrown weapon is held with.
func _person() -> Object:
	if _owner_ok and person_cache and is_instance_valid(_owner_cache):
		return _owner_cache
	if _owner_cache != null and is_instance_valid(_owner_cache) and _owner_cache is Node and (_owner_cache as Node).is_ancestor_of(self):
		_owner_ok = true
		return _owner_cache
	_owner_cache = null
	_owner_ok = false
	var node := get_parent()
	var depth := 0
	while node != null and depth < 10:
		if node.has_method(&"swing") and node.has_method(&"set_hold"):
			_owner_cache = node
			_owner_ok = true
			_person_grips = node.has_method(&"set_support_grip")  # perf-lint: allow dynamic_call once per owner, cached
			return node
		node = node.get_parent()
		depth += 1
	return null


## How far into the watcher's reload, 0 to 1 per cycle; -1 when none is showing.
func reload_fraction() -> float:
	_pull_awake()
	return _reload_at()


## [method reload_fraction] from the state at hand, for the frame itself.
func _reload_at() -> float:
	return fposmod(_reload_time / _reload_period, 1.0) if _reload_blend > 0.0 else -1.0


## The magazine's long side's turn from the world's vertical, degrees, while it is in the support hand; -1 when none is.
func magazine_tilt() -> float:
	if _mag == null or not is_instance_valid(_mag) or not _reloading:
		return -1.0
	var f := reload_fraction()
	if f < 0.35 or f >= 0.65:
		return -1.0
	var mesh := _mag as MeshInstance3D
	if mesh == null or mesh.mesh == null:
		return -1.0
	var box := mesh.mesh.get_aabb()
	var axis := Vector3.UP if box.size.y >= maxf(box.size.x, box.size.z) else (Vector3.RIGHT if box.size.x >= box.size.z else Vector3.BACK)
	return rad_to_deg(acos(absf((_mag.global_basis * axis).normalized().dot(Vector3.UP))))


func describe() -> Dictionary:
	_pull_awake()
	return {
		"equipped": String(_id),
		"has_model": _weapon != null,
		"attachments": _attachments.size(),
		"attached": get_parent() != null,
		"mount": String(mount),
		"action": snappedf(_action, 0.01),
		"reload": snappedf(reload_fraction(), 0.01),
	}


# At rest (see aw_world_model_settle.gd)

## The switches a settled gun stands on; the ticker asks one gun a frame, so turning any off hands every gun back.
func _settle_allowed() -> bool:
	return native_settle and _hand_over_allowed()


## The switches any gun in the library's loops stands on, settled or awake.
func _hand_over_allowed() -> bool:
	return native_hold and person_carry and person_cache and _wants_central()


## Whether every later frame of this gun would only send the same support point and probe for a wall:
## [method AwWorldModel.advance] asks once nothing is animating.
func _at_rest() -> bool:
	if _wall_target != 0.0 or _carry_wall != 0.0 or not native_settle:
		return false
	if _settle_known < 0:
		_settle_known = int(ClassDB.class_exists(&"GSSimWorldSettled"))
	return _settle_known == 1 and _can_hand_over()


## Nothing is animating: tells the ticker which list, if any, the gun's next frames belong on.
func _ask_rest() -> void:
	_idle_want = _lies_idle()
	_settle_want = not _idle_want and _at_rest()


## Whether every later frame of this gun would do nothing: it lies in nobody's hand (a dropped weapon), probes for no wall
## and waits for no model. It needs no library: no frame runs at all until [method _wake].
func _lies_idle() -> bool:
	return _carry == null and not wall_response and not _deferred and not _waits_late() and _settle_allowed() and _person() == null


## Whether the library can run this gun at all: a carried gun in the hand, on a person who tells of its sprint.
func _can_hand_over() -> bool:
	if not _central or _carry == null or _deferred or not _hand_over_allowed():
		return false
	if not visible or _weapon == null or not _weapon.visible:
		return false
	var person := _person()
	if not person.has_signal(&"sprint_shown_changed"):
		return false
	# A two-handed gun on a person whose arm cannot be measured yet asks again every frame.
	return not (_two_art and _person_grips and person.has_method(&"skeleton") and _arm_reach(person) <= 0.0)  # perf-lint: allow dynamic_call once as a gun settles


## Opens this gun's slot in [param native] (a `GSSimWorldSettled`) and listens for the person's sprint.
func _open_settled(native: Object) -> int:
	var person := _person()
	var two := _two_art and _person_grips
	var slot := int(native.call(&"open", self, _holder, _weapon, person if two else null,  # perf-lint: allow dynamic_call GSSimWorldSettled is optional (ClassDB); once as a gun settles
		_support_local if two else Vector3.ZERO, wall_response, _wall_clock))
	_open_arm(native, slot, person, two)
	return slot


## The rest of a slot either library loop is given: the support arm, and the person's sprint to listen for.
func _open_arm(native: Object, slot: int, person: Object, two: bool) -> void:
	if two and _arm_reach(person) > 0.0:
		native.call(&"set_arm", slot, _arm_skeleton, _arm_bones[0], _arm_rest)  # perf-lint: allow dynamic_call the library's classes are optional (ClassDB); once as a gun joins one
	_open_wall_probe(native, slot, person)
	if not person.is_connected(&"sprint_shown_changed", _on_person_sprint):
		person.connect(&"sprint_shown_changed", _on_person_sprint)


func _on_person_sprint(shown: bool) -> void:
	if _awake_by != null:
		_awake_by.awake.call(&"set_sprinting", _awake_slot, shown)  # perf-lint: allow dynamic_call GSSimWorldAwake is optional (ClassDB); as a sprint starts or ends
	elif shown:
		_wake()


## A settled gun's wall probe, [param clock] seconds after the last. A wall wakes the gun, its frame already done.
func _settled_probe(clock: float, frame: int, delta: float) -> void:
	_wall_still += clock
	_wall_target = _probe_wall()
	if _wall_target == 0.0:
		return
	_ticked_frame = frame
	_wake()
	_advance_carry_wall(delta)
