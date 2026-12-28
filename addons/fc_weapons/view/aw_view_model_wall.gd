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
## Seconds the gun still counts as in the world, so the wall-free pass does not flicker at the edge of contact.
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
				if _puller != null:
					_puller.call(&"rest")
				if _overlay != null:
					_overlay.update(false, null)


## Drawn and run, under a camera: the only state in which the wall-free pass may be on.
func _drawn_live() -> bool:
	return is_inside_tree() and is_visible_in_tree() and can_process() and get_parent() is Camera3D

## Pushes the gun off a wall, then pulls it toward the eye out of the world it still reaches into, keeps it off the near plane and off the
## eye, and eases its slide in a reload ([code]GSSimViewPull[/code]). True while it counts as in the world: the wall-free pass runs exactly then.
func _wall_and_pull(delta: float) -> bool:
	var rest := _animated.global_position
	_advance_wall(delta)
	if _puller == null:
		return false
	return _puller.call(&"advance", self, delta, rest, _aim_fraction > 0.0 and scope_body_active(), _wall_exclude())  # perf-lint: allow dynamic_call one native call does the whole step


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

## The drawn gun's distance from the eye now, as a share of where the pose puts it (1 = not pulled).
var _pull: float = 1.0

## The pull as drawn: [member _pull], faded out over the aim of a grown scope body.
var _pull_drawn: float = 1.0
## The scope body's growth of the gun about the eye at the current aim (1 = not grown).
var _grown: float = 1.0

## The drawn gun's size over its own now, both about the eye (so the picture is unchanged): the pull toward the eye,
## and at aim the scope body's growth (1 = neither).
func world_pull_share() -> float:
	return _pull_drawn * (_grown if _aim_fraction > 0.0 else 1.0)


## Slides the drawn gun straight away from the eye until no drawn part of it (not the arms) is nearer than [member body_min_distance]
## (over the aim, [member aimed_body_min_distance]); a grenade's pin is not body. Returns the slide, metres. The nearest point of each mesh's box is used, as a part
## seen edge-on reaches the eye before any corner does.
func _keep_body_off_eye() -> float:
	return _puller.call(&"keep_off_eye", self) if _puller != null else 0.0  # perf-lint: allow dynamic_call one native call does the whole step


## Whether the world is in front of any part of the drawn gun as it stands now.
func _drawn_gun_touches_world() -> bool:
	return _puller != null and float(_puller.call(&"world_share", self, _wall_exclude())) < 1.0  # perf-lint: allow dynamic_call one native call does the whole step


## How far a skinned mesh's skin reaches past its bones, metres (a forearm is about 4 cm to the bone).
const SKIN_PAD := 0.04

## gs-sim's [code]GSSimPosedBox[/code], or null without the library.
static var _boxer: RefCounted = null
static var _boxer_asked := false
## Whether the native boxer is there, looked for once.
static func _ask_boxer() -> bool:
	if not _boxer_asked:
		_boxer_asked = true
		if ClassDB.class_exists(&"GSSimPosedBox"):
			_boxer = ClassDB.instantiate(&"GSSimPosedBox")
	return _boxer != null


## A drawn mesh's box in world space, as posed. A skinned mesh's own box is its bind pose's, so the probe would miss a reaching
## forearm and the arm would vanish for a frame: it is boxed round its posed skeleton bones, grown by [constant SKIN_PAD].
## [param skeleton] is the mesh's own; null looks it up.
static func posed_bounds(mesh: MeshInstance3D, skeleton: Skeleton3D = null) -> AABB:
	if skeleton == null:
		skeleton = skeleton_of(mesh)
	if mesh.skin == null or skeleton == null or skeleton.get_bone_count() == 0 or not _ask_boxer():
		return mesh.global_transform * mesh.get_aabb()
	return _boxer.world_box(skeleton, SKIN_PAD)


## The skeleton a skinned mesh is posed by, or null. Not called per frame.
static func skeleton_of(mesh: MeshInstance3D) -> Skeleton3D:
	if mesh.skin == null:
		return null
	return mesh.get_node_or_null(mesh.skeleton) as Skeleton3D  # perf-lint: allow node_lookup asked by the suite and one-off boxes only


## The meshes under [param root], kept for some frames and walked again when one has been freed.
func _drawn_meshes(root: Node) -> Array[MeshInstance3D]:
	return _puller.call(&"meshes", root) if _puller != null else HandReach.meshes(root)  # perf-lint: allow dynamic_call one native call does the whole step


## Forgets the walked mesh lists, so the next probe walks the drawn tree again (a new weapon, a re-dress).
# native-twin: GSSimViewPull.forget
func _forget_mesh_walks() -> void:
	if _puller != null:
		_puller.forget()


## Pulls the weapon back and up when its muzzle would be inside a wall. The probe is cast against the un-retracted pose, so the answer does not feed back into itself.
# native-twin: GSSimGunSpring.settle
func _advance_wall(_delta: float) -> void:
	pass


## Slides the view model away from the eye until no part of the hands is nearer than the near plane plus a margin and no part of the weapon is cut by it where it shows
## (a cut hand or shroud shows its inside as flat white or blue-grey faces). The weapon's share of the slide is capped at what the wall pulled it back ([param rest] is where it was),
## so the clamp only undoes retraction and never shoves the gun past its free pose; the overlay draws it over the wall.
func _keep_off_near_plane(rest: Vector3 = Vector3.INF) -> void:
	var camera := get_parent() as Camera3D
	if camera == null or _puller == null:
		return
	var hand: float = _arms.nearest_hand_depth(camera.global_transform) if _arms != null else INF
	_puller.call(&"keep_off_plane", self, rest, hand)  # perf-lint: allow dynamic_call one native call does the whole step


## How far (metres) the weapon must move away from [param camera] so no drawn mesh's bounds cross the plane [param clear] in front of
## the eye inside the view (with a margin); 0 when none does.
func weapon_cut_depth(camera: Camera3D, clear: float, in_view_only: bool = true) -> float:
	return _puller.call(&"cut_depth", self, camera, clear, in_view_only) if _puller != null else 0.0  # perf-lint: allow dynamic_call one native call does the whole step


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
