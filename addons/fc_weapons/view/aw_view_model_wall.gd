@tool
extends "aw_view_model_hands_native.gd"

## Wall-retract layer of AwViewModel, split out for file size.

## Physics layers the wall probe stops on (the world and bodies; the carrier is skipped). The rig copies its shot effects' mask.
@export_flags_3d_physics var wall_mask: int = 0xFFFFFFFF

## When on, the probe passes through character bodies: a person crossing the muzzle is not a wall and must not slam the weapon.
@export var wall_ignore_characters: bool = true

var _strafe_now: float = 0.0

var _overlay: AwViewOverlay = null
## The wall-free pass's target as a fraction (0.25 to 1) of the window's 3D picture; see [method set_overlay_scale].
var overlay_scale: float = 1.0


## Sizes the wall-free pass's render target to this fraction (0.25 to 1) of the window's 3D picture. A host drawing the rig into a
## smaller area (the kill views) sets it; 1 is the full picture.
func set_overlay_scale(scale: float) -> void:
	overlay_scale = scale
	if _overlay != null:
		_overlay.size_scale = scale


## A grenade's pin ([code]aw_grenade_pin.gd[/code]), pulled on the cook; the body keep skips it.
const GrenadePin := preload("aw_grenade_pin.gd")
## Seconds the wall-free pass stays on after the drawn gun last reached into the world, so it does not flicker at the edge of contact.
const CLIP_HOLD := 0.25

var _clip_left: float = 0.0


## The wall-free pass goes off the moment this view model stops being drawn or run: its CanvasLayer ignores a hidden Node3D parent and a stopped process,
## and its camera shares the world, so left on it would keep drawing the view layer (the player's own gun) from where it last stood, a small dark copy
## of the gun hanging in the world for every parked killcam hand and hidden spare.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PREDELETE:
			# Its put-away builds outlive it in the shared store (aw_equip_cache.gd spill) for the next view to take.
			_equip_cache.spill = prewarmed
			_equip_cache.spill_all()
		NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_DISABLED, NOTIFICATION_PAUSED, NOTIFICATION_EXIT_TREE, NOTIFICATION_PARENTED, NOTIFICATION_UNPARENTED:
			if not _drawn_live():
				_clip_left = 0.0
				_pull_primed = false
				if _overlay != null:
					_overlay.update(false, null)


## Drawn and run, under a camera: the only state in which the wall-free pass may be on.
func _drawn_live() -> bool:
	return is_inside_tree() and is_visible_in_tree() and can_process() and get_parent() is Camera3D

## Whether the drawn gun is still in the world after [method _pull_out_of_world] (held [constant CLIP_HOLD] past contact). It is
## drawn larger and farther than [method _advance_wall] probes, so the wall-free pass runs exactly then (it draws the gun over
## the hands). In a reload the slide changes at most [constant RELOAD_SLIDE_RATE], else props popping into view step it.
func _wall_and_pull(delta: float) -> bool:
	var rest := _animated.global_position
	_advance_wall(delta)
	var in_world := _drawn_gun_in_world(delta)
	var camera := get_parent() as Camera3D
	if camera != null:
		var along := camera.global_basis.z
		var slid := (_animated.global_position - rest).dot(along)
		# Eased on after the reload too, until it has caught up: released at once, the launcher's held-back slide put the gun 0.073 m
		# away from the eye in the frame the reload ended (lab reload_empty #45, rm15 launcher D3).
		if (_seq != null and _reload_fraction > 0.0 and _reload_fraction < 1.0) or _slide_settling:
			_reload_slide = move_toward(_reload_slide, slid, RELOAD_SLIDE_RATE * delta)
			_animated.global_position += along * (_reload_slide - slid)
			_slide_settling = absf(_reload_slide - slid) > 0.0005
		else:
			_reload_slide = slid
	return in_world


func _drawn_gun_in_world(delta: float) -> bool:
	if _pull_out_of_world(delta):
		_clip_left = CLIP_HOLD
	else:
		_clip_left = maxf(_clip_left - delta, 0.0)
	return _clip_left > 0.0


## When on, a drawn gun the world is in front of is drawn nearer the eye, scaled about it so every point keeps its pixel, but never nearer than life size.
## Off, only the wall-free pass shows it, which on the web draws it without a depth test: inside out and over the hands, the gun "in the ground" when looking down.
@export var world_pull: bool = true

## How fast a pull lets go once the world is clear, as a share of the drawn distance per second (0 = at once).
@export var world_pull_release: float = 1.5

## How fast a pull closes on a world that came into reach, as a share of the drawn distance per second (0 = at once). Without it a walk into a
## wall snapped the gun toward the eye in one frame (a 0.09 m pop on the launcher); the wall-free pass draws it clear while it closes.
@export var world_pull_attack: float = 2.5

## The nearest any drawn part of the weapon (its body, its reload props) comes to the eye, metres (0 = no limit): after the wall push and the
## pull, a nearer part slides the whole gun straight away from the eye, which shrinks it on screen. A wall tipped a launcher's tube to 0.07 m
## and its reload sleeve over 40% of the view. Lerped to [member aimed_body_min_distance] over the aim; a grown scope body is left alone.
@export var body_min_distance: float = 0.28

## [member body_min_distance] fully aimed: the sights sit near the eye, and the slide is along the line of sight, so they stay on it.
@export var aimed_body_min_distance: float = 0.1

## Share of the way to the world the pulled gun stops at, so it stays a little in front of it.
const PULL_MARGIN := 0.92
## How far the pull goes (1 - pull) before the pulled gun is cleared of the near plane by the whole of its cut, not only the
## pull's own share: the clear fades in over it instead of shoving the gun the frame the pull starts.
const PULL_CLEAR_RAMP := 0.2
## The most the gun's net slide along the line of sight may change in a reload, metres per second.
const RELOAD_SLIDE_RATE := 0.4

## The net slide along the line of sight as drawn (see [method _wall_and_pull]).
var _reload_slide: float = 0.0
## True while [member _reload_slide] is still easing toward the drawn slide after a reload ended.
var _slide_settling := false

## The drawn gun's distance from the eye now, as a share of where the pose puts it (1 = not pulled).
var _pull: float = 1.0

## The pull as drawn: [member _pull], faded out over the aim of a grown scope body.
var _pull_drawn: float = 1.0
## The scope body's growth of the gun about the eye at the current aim (1 = not grown).
var _grown: float = 1.0

## False until the first pull after the gun was drawn: that one takes the target at once, so a gun drawn beside a wall starts
## already pulled instead of closing on it over the first frames (a 0.03 m jump at the start of the launcher's walk clip).
var _pull_primed: bool = false


## The drawn gun's size over its own now, both about the eye (so the picture is unchanged): the pull toward the eye,
## and at aim the scope body's growth (1 = neither).
func world_pull_share() -> float:
	return _pull_drawn * (_grown if _aim_fraction > 0.0 else 1.0)


## Probes the drawn gun as posed and pulls it toward the eye out of the world it reaches into. True while it is still in the world after the pull.
func _pull_out_of_world(delta: float) -> bool:
	var share := 1.0
	if _animated != null and _animated.visible and is_inside_tree() and get_world_3d() != null and get_parent() is Camera3D:
		share = _drawn_gun_world_share()
	var nearest := _life_share() if world_pull else 1.0
	if _art != null and nearest < 1.0:
		nearest = maxf(nearest, _art.view_pull_min)
	var target := clampf(share * PULL_MARGIN, nearest, 1.0) if share < 1.0 else 1.0
	var primed := _pull_primed
	_pull_primed = true
	if target < _pull:
		_pull = target if world_pull_attack <= 0.0 or not primed else maxf(target, _pull - world_pull_attack * delta)
	elif world_pull_release <= 0.0:
		_pull = target
	else:
		_pull = move_toward(_pull, target, world_pull_release * delta)
	# A scope body is grown about the eye on purpose (the stock past the near plane, the ocular filling the lens circle): pulled, it
	# was scaled back down and the near-plane clear shoved it a metre out, a pinhole lens. The pull fades out over the aim instead
	# (a snap to none jumped the gun 0.37 m on the first aim frame) and the wall-free pass draws what reaches through the plane.
	var scoped := _aim_fraction > 0.0 and scope_body_active()
	_pull_drawn = lerpf(_pull, 1.0, clampf(_aim_fraction, 0.0, 1.0)) if scoped else _pull
	if _pull_drawn < 1.0 and _animated != null:
		var about_eye := Transform3D(Basis.from_scale(Vector3.ONE * _pull_drawn), Vector3.ZERO)
		_animated.transform = transform.affine_inverse() * about_eye * transform * _animated.transform
		# The pull scales the gun about the eye after the wall pass cleared the near plane, so a long gun pulled to life size
		# against a wall (the launcher running into one) comes back through the plane: clear what the pull brought through.
		if not scoped:
			_clear_pulled_gun_of_near_plane(_pull_drawn)
	if not scoped and _keep_body_off_eye() > 0.0 and share < 1.0:
		# Slid away from the eye, the gun may now reach further into the wall: probe it as it stands.
		return _drawn_gun_world_share() < 1.0
	return share < 1.0 and _pull_drawn > share * 0.995


## The slide [method _keep_body_off_eye] last gave the gun at the hip, metres.
var _hip_slide: float = 0.0
## The weapon [method _hip_unsettled] counts on, and the frames it has stood at the hip.
var _hip_art: AwWeaponVisual = null
var _hip_frames: int = 0


## Whether a gun whose tube is cut from the aim has yet to stand at the hip since it was taken out: its first frame is drawn before its
## parts are in place, so [member _hip_slide] is right only from the second. The aim waits those two frames, even when it is already held.
func _hip_unsettled() -> bool:
	if _hip_art != _art:
		_hip_art = _art
		_hip_frames = 0
	if _art == null or _hip_frames >= 2 or not _art.ads_cut.has("past"):
		return false
	_hip_frames += 1
	return true


## Slides the drawn gun straight away from the eye until no drawn part of it (not the arms) is nearer than [member body_min_distance]
## (over the aim, [member aimed_body_min_distance]); a grenade's pin is not body. Returns the slide, metres. The nearest point of each mesh's box is used, as a part
## seen edge-on reaches the eye before any corner does.
func _keep_body_off_eye() -> float:
	var aimed := maxf(aimed_body_min_distance, _art.view_aim_keep if _art != null else 0.0)
	var keep := lerpf(body_min_distance, aimed, clampf(_aim_fraction, 0.0, 1.0))
	var camera := get_parent() as Camera3D
	if keep <= 0.0 or camera == null or _animated == null or not _animated.visible:
		return 0.0
	var total := 0.0
	# Each box's nearest point shifts along the box as it slides: a second look takes up what the first fell short by.
	for _pass in 2:
		var slide := _body_slide(camera, keep)
		if slide <= 0.0:
			break
		_animated.global_position -= camera.global_basis.z * slide
		total += slide
	if _aim_fraction <= 0.0:
		_hip_slide = total
	elif _art != null and _art.ads_cut.has("past"):
		# The tube the hip is held off the eye for is gone from the aim: the hip's slide goes with the aim's own travel, else it all
		# came back in the last third of the way down and the gun jumped 0.07 m in a frame.
		var eased := _hip_slide * (1.0 - aim_fraction()) - total
		if eased > 0.0:
			_animated.global_position -= camera.global_basis.z * eased
			total += eased
	return total


## The slide away from the eye along the view axis that puts every drawn part's nearest box point [param keep] from the eye: a point at
## depth z and off the axis by r is sqrt((z + s)^2 + r^2) away after a slide s, so s = sqrt(keep^2 - r^2) - z. 0 when nothing is nearer.
func _body_slide(camera: Camera3D, keep: float) -> float:
	var eye := camera.global_transform
	if _boxes_near():
		return _boxer.body_slide(_drawn_meshes(_animated), eye, keep, _arms, &"pin_rest")
	var inverse := eye.affine_inverse()
	var slide := 0.0
	for mesh in _drawn_meshes(_animated):
		if mesh.mesh == null or mesh.skin != null or not mesh.is_visible_in_tree() or (_arms != null and _arms.is_ancestor_of(mesh)) or GrenadePin.is_part(mesh):
			continue
		var to_mesh := mesh.global_transform
		var box := mesh.get_aabb()
		var to_box := to_mesh.affine_inverse()
		var inside := to_box * eye.origin
		var near := to_mesh * inside.clamp(box.position, box.end)
		if near.distance_squared_to(eye.origin) >= keep * keep:
			continue
		if box.has_point(inside):
			# The eye is in the part itself, which has no nearest point to go by: its back end goes [param keep] in front of the eye.
			slide = maxf(slide, _way_out(box, inside, to_box.basis * eye.basis.z) + keep)
			continue
		var at := inverse * near
		var off_axis := Vector2(at.x, at.y).length_squared()
		slide = maxf(slide, sqrt(maxf(keep * keep - off_axis, 0.0)) + at.z)
	return slide


## How far from [param at], a point inside [param box], the box ends along [param along], in lengths of that vector.
static func _way_out(box: AABB, at: Vector3, along: Vector3) -> float:
	var out := INF
	for axis in 3:
		if absf(along[axis]) > 0.000001:
			out = minf(out, ((box.end[axis] if along[axis] > 0.0 else box.position[axis]) - at[axis]) / along[axis])
	return out if out < INF else 0.0


## The drawn gun's life size as a share of its drawn size: the nearest the pull may bring it, so it never comes in front of the hands. 1 when unknown.
func _life_share() -> float:
	if _art == null or _aim_node == null or _holder == null or _animated == null:
		return 1.0
	var life := AwHandsFrame.life_scale(transform * _animated.transform * _aim_node.transform * _holder.transform, _art) / maxf(hands_scale, 0.01)
	return clampf(1.0 / life, 0.0, 1.0) if life > 0.0 and is_finite(life) else 1.0


## Whether the world is in front of any part of the drawn gun as it stands now.
func _drawn_gun_touches_world() -> bool:
	return _drawn_gun_world_share() < 1.0


## [method _drawn_gun_world_share]'s ray and its nine points, kept between frames.
var _share_query: PhysicsRayQueryParameters3D = null
var _share_points: PackedVector3Array = _nine_points()


static func _nine_points() -> PackedVector3Array:
	var points := PackedVector3Array()
	points.resize(9)
	return points


## A ray from the eye to each corner of the box round the drawn gun's meshes, and to the muzzle, stopped short of the point: the nearest
## hit as a share of its ray's length (1 = the world is in front of no part of the gun). Scaled about the eye by less than this, the gun is clear.
# native-twin: GSSimGunWall.world_share
func _drawn_gun_world_share() -> float:
	var camera := get_parent() as Node3D
	if camera == null:
		return 1.0
	var box := _drawn_box(_drawn_meshes(_animated))
	if box.size.x < 0.0:
		return 1.0
	var space := get_world_3d().direct_space_state
	var eye := camera.global_position
	_share_points[0] = muzzle_transform().origin
	for corner in 8:
		_share_points[corner + 1] = box.get_endpoint(corner)
	var native := AwWallSlam.prober()
	if native != null and not _near_overridden():
		return native.world_share(space, eye, _share_points, wall_mask, wall_ignore_characters, _wall_exclude())
	var reach := 0.0
	for point in _share_points:
		reach = maxf(reach, eye.distance_to(point))
	# In the open nothing is within the gun's reach of the eye: one sphere query answers for the nine rays.
	if not _world_near(space, eye, reach):
		return 1.0
	var share := 1.0
	if _share_query == null:
		_share_query = PhysicsRayQueryParameters3D.new()
		_share_query.collide_with_areas = false
	var query := _share_query
	query.from = eye
	query.collision_mask = wall_mask
	query.exclude = _wall_exclude()  # the query copies the list
	var skipping := false
	for point in _share_points:
		var gap := point - eye
		var length := gap.length()
		if length < 0.05:
			continue
		query.to = point - gap / length * 0.02
		if skipping:
			query.exclude = _wall_exclude()
			skipping = false
		for _hop in 4:
			var found := space.intersect_ray(query)
			if found.is_empty():
				break
			if wall_ignore_characters and found["collider"] is CharacterBody3D:
				# Exclusions are assigned whole: query.exclude hands back a copy, so appending to it excluded nothing.
				var skip: Array[RID] = query.exclude
				skip.append(found["rid"])
				query.exclude = skip
				skipping = true
				continue
			share = minf(share, eye.distance_to(found["position"]) / length)
			break
	return share


## The world box round the drawn ones of [param meshes] as posed ([method posed_bounds] of each); a size of -1 when none is drawn.
func _drawn_box(meshes: Array[MeshInstance3D]) -> AABB:
	if native_posed_box and _ask_boxer() and _boxes_lists and not _box_overridden():
		return _boxer.drawn_box(meshes, SKIN_PAD)
	var box := AABB(Vector3.ZERO, -Vector3.ONE)
	var first := true
	for mesh in meshes:
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var bounds := posed_bounds(mesh, _posed_skeleton(mesh) if mesh.skin != null else null)
		box = bounds if first else box.merge(bounds)
		first = false
	return box


## How far a skinned mesh's skin reaches past its bones, metres (a forearm is about 4 cm to the bone).
const SKIN_PAD := 0.04

## Boxes a skinned mesh with gs-sim's [code]GSSimPosedBox[/code] where the library has it; off, or without it, the script loop does.
static var native_posed_box := true
static var _boxer: RefCounted = null
static var _boxer_asked := false
## Whether the library's boxer takes a whole mesh list (newer than the class itself).
static var _boxes_lists := false
## Whether it also measures how near a mesh list comes to the eye (gs-sim API 38).
static var _boxes_slides := false
## What the native calls stand in for: a rig whose own script defines one again keeps the script loops.
const BOX_HOOKS: PackedStringArray = ["_drawn_box", "_posed_skeleton", "posed_bounds", "_way_out", "_section_meets"]
const HOOKS_PATH := "res://addons/gs_core/core/gs_native_hooks.gd"
const WALL_PATH := "res://addons/fc_weapons/view/aw_view_model_wall.gd"
## This rig's answer to [method _box_overridden]: -1 not asked yet, else 0 or 1.
var _box_own := -1


## Whether this rig's script overrides one of [constant BOX_HOOKS], looked up once. Without gs-core's lookup it counts as one that does.
func _box_overridden() -> bool:
	if _box_own < 0:
		var own: bool = not ResourceLoader.exists(HOOKS_PATH) \
				or load(HOOKS_PATH).overridden(self, load(WALL_PATH), BOX_HOOKS, "drawn gun box")
		_box_own = 1 if own else 0
	return _box_own == 1


## This rig's answer to [method _near_overridden]: -1 not asked yet, else 0 or 1.
var _near_own := -1
const NEAR_HOOKS: PackedStringArray = ["_world_near"]


## Whether this rig's script answers [method _world_near] itself, which the native world share would not ask. Looked up once.
# hot-script: asks the script's own overrides once, then returns the kept answer
func _near_overridden() -> bool:
	if _near_own < 0:
		var own: bool = not ResourceLoader.exists(HOOKS_PATH) \
				or load(HOOKS_PATH).overridden(self, load(WALL_PATH), NEAR_HOOKS, "gun world share")
		_near_own = 1 if own else 0
	return _near_own == 1


## Whether the native boxer takes the three near-eye loops for this rig.
func _boxes_near() -> bool:
	return native_posed_box and _ask_boxer() and _boxes_slides and not _box_overridden()


## Whether the native boxer is there, looked for once.
static func _ask_boxer() -> bool:
	if not _boxer_asked:
		_boxer_asked = true
		if ClassDB.class_exists(&"GSSimPosedBox"):
			_boxer = ClassDB.instantiate(&"GSSimPosedBox")
			_boxes_lists = ClassDB.class_has_method(&"GSSimPosedBox", &"drawn_box")
			_boxes_slides = ClassDB.class_has_method(&"GSSimPosedBox", &"cut_depth")
	return _boxer != null


## A drawn mesh's box in world space, as posed. A skinned mesh's own box is its bind pose's, so the probe would miss a reaching
## forearm and the arm would vanish for a frame: it is boxed round its posed skeleton bones, grown by [constant SKIN_PAD].
## [param skeleton] is the mesh's own; null looks it up.
static func posed_bounds(mesh: MeshInstance3D, skeleton: Skeleton3D = null) -> AABB:
	if skeleton == null:
		skeleton = skeleton_of(mesh)
	if mesh.skin == null or skeleton == null or skeleton.get_bone_count() == 0:
		return mesh.global_transform * mesh.get_aabb()
	if native_posed_box and _ask_boxer():
		return _boxer.world_box(skeleton, SKIN_PAD)
	var to_world := skeleton.global_transform
	var box := AABB(to_world * skeleton.get_bone_global_pose(0).origin, Vector3.ZERO)
	for bone in range(1, skeleton.get_bone_count()):
		box = box.expand(to_world * skeleton.get_bone_global_pose(bone).origin)
	return box.grow(SKIN_PAD)


## The skeleton a skinned mesh is posed by, or null. Looked up by the mesh walk (every MESH_WALK_FRAMES) and the suite, not per frame.
static func skeleton_of(mesh: MeshInstance3D) -> Skeleton3D:
	if mesh.skin == null:
		return null
	return mesh.get_node_or_null(mesh.skeleton) as Skeleton3D  # perf-lint: allow node_lookup once per mesh walk, cached in _mesh_skeletons


## A walked mesh's skeleton, from the cache the walk filled; null for an unskinned mesh or a freed skeleton.
func _posed_skeleton(mesh: MeshInstance3D) -> Skeleton3D:
	var found: Variant = _mesh_skeletons.get(mesh.get_instance_id())
	return found as Skeleton3D if is_instance_valid(found) else null


var _near_query: PhysicsShapeQueryParameters3D = null

## Frames a walked mesh list is kept before the tree under it is walked again. Equipping clears it at once; a part
## added mid-weapon (a fresh magazine) is picked up within this many frames, a freed one is dropped the frame it goes.
const MESH_WALK_FRAMES := 30

## Root instance id -> [frame walked, meshes]: the wall and near-clip probes walked the whole drawn tree twice a
## frame, allocating an array per node (about 0.1 ms of the view model's 0.37 ms a frame).
var _mesh_walks: Dictionary = {}
## Skinned mesh instance id -> its Skeleton3D, filled by the walk so the per-frame box needs no node lookup.
var _mesh_skeletons: Dictionary[int, Skeleton3D] = {}


## The meshes under [param root], walked again only every [constant MESH_WALK_FRAMES] frames or when one has been freed.
func _drawn_meshes(root: Node) -> Array[MeshInstance3D]:
	var key := root.get_instance_id()
	var frame := Engine.get_process_frames()
	var held: Array = _mesh_walks.get(key, [])
	if not held.is_empty() and frame - int(held[0]) < MESH_WALK_FRAMES:
		# Untyped loop: a freed mesh in a typed variable is an engine error before the validity check can run.
		var whole := true
		for mesh: Variant in held[1]:
			if not is_instance_valid(mesh) or not (mesh as Node).is_inside_tree():
				whole = false
				break
		if whole:
			return held[1]
	var walked := HandReach.meshes(root)
	if _mesh_walks.size() > 8:
		_mesh_walks.clear()
		_mesh_skeletons.clear()
	for mesh in walked:
		var skeleton := skeleton_of(mesh)
		if skeleton != null:
			_mesh_skeletons[mesh.get_instance_id()] = skeleton
	_mesh_walks[key] = [frame, walked]
	return walked


## Forgets the walked mesh lists, so the next probe walks the drawn tree again (a new weapon, a re-dress).
func _forget_mesh_walks() -> void:
	_mesh_walks.clear()
	_mesh_skeletons.clear()


## Whether anything the wall probe stops on lies within [param radius] of [param eye]; a ray from the eye no longer
## than that can hit nothing when this is false.
func _world_near(space: PhysicsDirectSpaceState3D, eye: Vector3, radius: float) -> bool:
	if _near_query == null:
		_near_query = PhysicsShapeQueryParameters3D.new()
		_near_query.shape = SphereShape3D.new()
		_near_query.collide_with_areas = false
	(_near_query.shape as SphereShape3D).radius = maxf(radius, 0.01)
	_near_query.transform = Transform3D(Basis.IDENTITY, eye)
	_near_query.collision_mask = wall_mask
	_near_query.exclude = _wall_exclude()
	return not space.intersect_shape(_near_query, 1).is_empty()


## Pulls the weapon back and up when its muzzle would be inside a wall. The probe is cast against the un-retracted pose, so the answer does not feed back into itself.
# native-twin: GSSimGunSpring.settle
func _advance_wall(delta: float) -> void:
	# A scope body is grown metres long about the eye: its muzzle is not where the held gun's is, and pulling it back would move the lens.
	var on: bool = feel_rules.wall_retract > 0.0 and _weapon != null and is_inside_tree() \
		and not (_aim_fraction > 0.0 and scope_body_active())
	var w := _wall_numbers()
	var target := 0.0
	if on:
		var muzzle := muzzle_transform().origin
		var cam: Node3D = (get_parent() as Node3D) if get_parent() is Node3D else self
		var to_muzzle := muzzle - cam.global_position
		var dist := to_muzzle.length()
		if dist > 0.01:
			var scale_now: float = ads_rules.view_scale_for(_art.id) if ads_rules != null and _art != null else 2.0
			var reach := AwWallSlam.reach_of(dist, scale_now, w["reach"])
			var hit := AwWallSlam.probe_row(self, reach, wall_mask, wall_ignore_characters, _wall_exclude(), to_muzzle / dist,
				w, w["spread"] / maxf(scale_now, 0.1))
			target = hit["depth"]
			if target > 0.0:
				# Walking into the wall pushes the spring's rest point deeper: force decides how far the gun gives.
				target = minf(target + clampf(_speed * 0.012, 0.0, 0.1) * w["impulse"], w["max"])
			_wall.aim_at(hit["normal"], _speed, _strafe_now)
			_wall.set_lean(hit["sides"], _screen_offset(to_muzzle, cam), w["lean"])
	_wall.step(target, delta, w["stiffness"], w["damping"], w["lean_rate"])
	if _wall.amount > 0.0:
		var rest := _animated.global_position
		# The tip turns the gun about its grip, not the eye: turned about the eye a 20 degree tip swung the whole rifle up and across
		# the screen, out of the support hand's reach. The slide (back, up, aside) is along the view axes either way.
		var slam := _wall.offset(feel_rules.wall_retract, feel_rules.wall_tilt, w["push"], w["nudge"], aim_fraction(), w["impulse"], lens_move_share())
		var grip := (_animated.transform * _aim_node.transform * _holder.transform).origin if _aim_node != null and _holder != null else _animated.transform.origin
		_animated.transform = Transform3D(Basis.IDENTITY, grip + slam.origin) * Transform3D(slam.basis, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -grip) * _animated.transform
		_keep_off_near_plane(rest)

## Slides the view model away from the eye until no part of the hands is nearer than the near plane plus a margin and no part of the weapon is cut by it where it shows
## (a cut hand or shroud shows its inside as flat white or blue-grey faces). The weapon's share of the slide is capped at what the wall pulled it back ([param rest] is where it was),
## so the clamp only undoes retraction and never shoves the gun past its free pose; the overlay draws it over the wall.
func _keep_off_near_plane(rest: Vector3 = Vector3.INF) -> void:
	var camera := get_parent() as Camera3D
	if camera == null:
		return
	var eye := camera.global_transform
	var clear := camera.near + NEAR_CLEAR
	var deficit := 0.0
	if _arms != null:
		var hand: float = clear - _arms.nearest_hand_depth(eye)
		if hand < 1.0:
			deficit = hand
	if rest != Vector3.INF:
		var pulled := (eye.affine_inverse() * rest).z - (eye.affine_inverse() * _animated.global_position).z
		deficit = maxf(deficit, minf(weapon_cut_depth(camera, clear), -pulled))
	if deficit > 0.0:
		_animated.global_position -= camera.global_basis.z * deficit

## Slides the gun pulled by [param pull] away from the eye until the near plane no longer cuts it, whatever the wall pass did. Two shares, both smooth in the pull:
## what the pull itself brought each drawn mesh through the plane, and the whole cut faded in over [constant PULL_CLEAR_RAMP]; either alone popped a gun by the cut's depth
## the frame the pull started or the magazine came into view.
func _clear_pulled_gun_of_near_plane(pull: float) -> void:
	var camera := get_parent() as Camera3D
	if camera == null or _holder == null or pull <= 0.0:
		return
	var clear := camera.near + NEAR_CLEAR
	var inverse := camera.global_transform.affine_inverse()
	var fade := smoothstep(0.0, PULL_CLEAR_RAMP, 1.0 - pull)
	if _boxes_near():
		var native: float = _boxer.pulled_cut(_drawn_meshes(_holder), inverse, clear, pull, fade)
		if native > 0.0:
			_animated.global_position -= camera.global_basis.z * native
		return
	var share := 0.0
	var whole := 0.0
	for mesh in _drawn_meshes(_holder):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var to_eye := inverse * mesh.global_transform
		var box := mesh.get_aabb()
		var nearest := INF
		for i in 8:
			nearest = minf(nearest, -(to_eye * box.get_endpoint(i)).z)
		whole = maxf(whole, clear - nearest)
		# The pull scaled every depth about the eye, so this mesh sat at nearest / pull before it.
		share = maxf(share, maxf(clear - nearest, 0.0) - maxf(clear - nearest / pull, 0.0))
	var cut := maxf(share, whole * fade)
	if cut > 0.0:
		_animated.global_position -= camera.global_basis.z * cut

## How far (metres) the weapon must move away from [param camera] so no drawn mesh's bounds cross the plane [param clear] in front of
## the eye inside the view (with a margin); 0 when none does.
func weapon_cut_depth(camera: Camera3D, clear: float, in_view_only: bool = true) -> float:
	if _holder == null:
		return 0.0
	var half_h := clear * tan(deg_to_rad(camera.fov) * 0.5) * 1.25
	var size := camera.get_viewport().get_visible_rect().size if camera.get_viewport() != null else Vector2(16.0, 9.0)
	var half := Vector2(half_h * size.x / maxf(size.y, 1.0), half_h)
	var view_rect := PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
	var inverse := camera.global_transform.affine_inverse()
	if _boxes_near():
		return _boxer.cut_depth(_drawn_meshes(_holder), inverse, clear, view_rect if in_view_only else PackedVector2Array())
	var worst := 0.0
	for mesh in _drawn_meshes(_holder):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var to_eye := inverse * mesh.global_transform
		var box := mesh.get_aabb()
		var corners: Array[Vector3] = []
		var nearest := INF
		for i in 8:
			corners.append(to_eye * box.get_endpoint(i))
			nearest = minf(nearest, -corners[i].z)
		if nearest < clear and (not in_view_only or _section_meets(corners, clear, view_rect)):
			worst = maxf(worst, clear - nearest)
	return worst

## Whether the box with view-space [param corners] (AABB.get_endpoint order: bit 0 z, bit 1 y, bit 2 x) cuts the plane [param depth]
## in front of the eye in a section that overlaps [param view_rect] (x, y on that plane).
static func _section_meets(corners: Array[Vector3], depth: float, view_rect: PackedVector2Array) -> bool:
	var section := PackedVector2Array()
	for i in 8:
		for bit: int in [1, 2, 4]:
			var j: int = i | bit
			if j == i:
				continue
			var da := -corners[i].z - depth
			var db := -corners[j].z - depth
			if (da < 0.0) == (db < 0.0):
				continue
			var p := corners[i].lerp(corners[j], da / (da - db))
			section.append(Vector2(p.x, p.y))
	var hull := Geometry2D.convex_hull(section) if section.size() >= 3 else PackedVector2Array()
	if hull.size() > 1 and hull[0] == hull[hull.size() - 1]:
		hull.remove_at(hull.size() - 1)
	return hull.size() >= 3 and not Geometry2D.intersect_polygons(hull, view_rect).is_empty()

## Where the muzzle sits on the screen relative to the crosshair, as a view-space slope (x right, y up).
# native-twin: GSSimGunSpring.settle
func _screen_offset(to_muzzle: Vector3, cam: Node3D) -> Vector2:
	var local := cam.global_basis.inverse() * to_muzzle
	var depth := maxf(-local.z, 0.05)
	return Vector2(local.x, local.y) / depth

## Whether a scope body is shown about the eye; the scope layer says when.
func scope_body_active() -> bool:
	return false


## The wall response's numbers for the held weapon (the profile's, or the defaults).
func _wall_numbers() -> Dictionary:
	if ads_rules != null and _art != null:
		return ads_rules.wall_for(_art.id)
	if _default_wall_numbers.is_empty():
		_default_wall_numbers = _make_default_wall_numbers()
	return _default_wall_numbers


## The defaults' numbers, built once and only read after.
static var _default_wall_numbers: Dictionary = {}  # perf-lint: allow untyped_array same shape as AwAdsRules.wall_for's row
## The wall response's number names.
const WALL_KEYS: Array[String] = ["reach", "margin", "stiffness", "damping", "push", "nudge", "max", "floor_look", "lean", "spread", "lean_rate", "cast", "impulse"]


static func _make_default_wall_numbers() -> Dictionary:  # perf-lint: allow untyped_array same shape as AwAdsRules.wall_for's row
	var out := {}  # perf-lint: allow untyped_array same shape as AwAdsRules.wall_for's row
	for key: String in WALL_KEYS:
		out[key] = float(AwAdsRules.SPECS["wall_" + key]["default"])
	return out

## The carrier's own body, so the probe never stops on the player it hangs from.
func _wall_exclude() -> Array[RID]:
	if _wall_excluded.is_empty():
		var node: Node = get_parent()
		while node != null and not (node is CollisionObject3D):
			node = node.get_parent()
		if node != null:
			_wall_excluded.append((node as CollisionObject3D).get_rid())
	return _wall_excluded

## The retract and pitch the wall asks of the weapon now, for a suite and a tool.
func wall_amount() -> float:
	return _wall.amount

## The wall's eased lean for a suite and a tool: x positive turns the barrel left, y positive tips it up.
func wall_lean() -> Vector2:
	return _wall.lean
