@tool
class_name AwWeaponVisual
extends Resource

## How one weapon looks and where it sits: everything a dedicated server can do without (model path, offsets, scale), kept
## out of [GSWeaponDef]. Paths, never [PackedScene] refs: a gs-cloud pack mounts at runtime, so [AwModelCache] resolves them
## on first draw. View and world transforms differ: the first-person gun is oversized and close to read at a 90-degree FOV.

## The art table's and the attachment dress's scripts, loaded at first use instead of named: both
## name this resource, so naming them here closed a parser reference cycle Godot 4.7 never frees.
## By path, not uid: a mounted pack overlay does not register its uids, so a uid load fails there.
const _TABLE_PATH := "res://addons/fc_weapons/art/aw_weapon_art_table.gd"
const _DRESS_PATH := "res://addons/fc_weapons/view/aw_attachment_dress.gd"
static var _dress_script: Script = null


@export_group("Identity")

## The weapon id this art belongs to. Must match a [member GSWeaponDef.id].
@export var id: StringName = &""

@export_group("Model")

## The weapon mesh. Empty is legal and means the weapon draws nothing — which is what
## bare fists are, and is why this is not required.
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var model_path: String = ""

## Which way the mesh points in its own space, before any rotation below. Kenney's blasters point along +Z, Godot's forward is -Z.
## A vector rather than a rotation baked into
## [member view_rotation], because the muzzle derives from it: wrong and shots leave the stock.
@export var model_forward: Vector3 = Vector3.BACK

## Metres from the mesh origin to the muzzle, along [member model_forward]. Zero means measure it ([AwModelCache] takes the
## far end of the bounding box), which also suits an origin at the stock. Override only if the barrel is not the longest part.
@export_range(0.0, 4.0, 0.001, "or_greater") var muzzle_distance: float = 0.0

## Sideways and vertical nudge of the muzzle from the barrel line, in metres.
@export var muzzle_offset: Vector3 = Vector3.ZERO

@export_group("First person")

## Where the weapon sits relative to the camera, in metres. +X is right, +Y is up,
## -Z is forward.
@export var view_offset: Vector3 = Vector3(0.22, -0.2, -0.45)

@export var view_rotation: Vector3 = Vector3.ZERO

@export_range(0.05, 8.0, 0.01) var view_scale: float = 1.0

## Which way the hands hold it; drives the arm pose only. A [StringName] so a game can add a pose without editing this addon;
## [AwViewArms] falls back to [constant POSE_RIFLE] for one it does not know.
@export var pose: StringName = &"rifle"

## How much this weapon sways and bobs, as a multiple of the rig's settings (a heavy gun moving like a pistol reads weightless).
## One number, not six sliders per weapon.
@export_range(0.0, 3.0, 0.05) var weight: float = 1.0

@export_group("Aim")

## Whether the weapon can be aimed down at all. Off for melee and anything thrown: there is
## nothing to look along.
@export var aim_enabled: bool = true

## The field of view at full aim as a fraction of the unaimed one (1 = no zoom). A scale, not degrees: the game owns the base
## FOV, and an absolute aim FOV would zoom a 110-degree player less than a 70-degree one.
@export_range(0.05, 1.0, 0.01) var aim_zoom: float = 0.8
## A scope's zoom levels as fields of view in degrees against the 90 degree hip, widest first (an AWP 40 then 10, a scout 40 then 15);
## empty keeps the single [member aim_zoom]. The aim key `zoom_cycle` steps through them ([method AwViewModel.cycle_zoom]).
@export var aim_zoom_levels: Array = []
## Where the stock is cut off the body mesh so the aim can fade it out ({"node": mesh name, "z": model metres behind which a
## triangle is stock, "also": more mesh names cut there, "grip": [y, z] kept whole below y and ahead of z, "bore": depth of the closed end}); empty leaves the gun whole. See [AwAdsStock].
@export var ads_cut: Dictionary = {}

## Whether full aim looks through a scope: the model is hidden and the game draws a scope
## over the screen ([AwScopeOverlay]). For the long-range weapons.
@export var aim_scoped: bool = false

## AwScopeOverlay properties this weapon sets over the default look (`{"glass_tint": Color(...), "mil_ticks": false}`).
@export var scope_style: Dictionary = {}

## Where the holder sits at full aim, in place of [member view_offset]: centred, so the
## weapon's top lines up under the crosshair. Tuned per pose like the resting place.
@export var aim_offset: Vector3 = Vector3(0.0, -0.11, -0.42)

## The weapon's rotation at full aim, in place of [member view_rotation]: straight down the
## sight, so zero. The hip hold is canted and turned to show the weapon's side, and a gun
## brought to the eye still canted is drawn end-on and crooked.
@export var aim_rotation: Vector3 = Vector3.ZERO

## Whether aiming looks along an iron sight measured from the mesh and built on it (gs-weapon `view/gs_weapon_iron_sight.gd`).
## A measured line replaces [member aim_offset] and [member aim_rotation], putting the front sight on the crosshair.
## Off, scoped, or with no mesh to measure, aim is the written [member aim_offset].
@export var iron_sight: bool = true

## Whether aiming looks along the model's own sight, read off its mesh (`view/aw_own_sight.gd`), with nothing built over it.
## Found, it wins over [member iron_sight]; not found, [member iron_sight] decides between the built sight and [member aim_offset].
@export var sight_own: bool = false

## Model parts left out of the first-person model, by node name (the art row's `view` `drop`): a part the sight cut would carve
## into a floating piece, such as the launcher's rear sight leaf. The world model keeps them.
@export var view_drop: PackedStringArray = []

## The least share of its drawn distance the world pull may bring the first-person gun to (0 = as near as life size); a long gun pulled all the way in against a wall swallows the screen and the hands.
@export var view_pull_min: float = 0.0
## The nearest the aimed body may come to the eye, metres, above the view model's own floor; 0 leaves that floor.
@export var view_aim_keep: float = 0.0

## Whether the sight is a red dot: a glowing dot on the aim axis in a lens window cut through the housing (ADS rules `red_dot_*`).
@export var sight_red_dot: bool = false

## Metres from the eye to the rear sight at full aim, before the view model pushes it out
## far enough that the gun's back end stays in front of the near plane.
@export_range(0.05, 1.2, 0.01) var aim_eye_relief: float = 0.2

## The same with an optic fitted: its window fills less of the view the further off the eye is. 0 keeps [member aim_eye_relief].
@export_range(0.0, 1.0, 0.01) var fitted_eye_relief: float = 0.0

## Seconds from hip to full aim (and back).
@export_range(0.01, 1.0, 0.01) var aim_time: float = 0.16

## Metres the gun moves forward halfway between hip and aim (a sine over the move, none at either end), so a long stock
## swinging across the view on the way in or out stays clear of the near plane. 0 is the straight move.
@export_range(0.0, 0.3, 0.005) var aim_arc: float = 0.0

@export_group("Motion")

## The draw, as [AwWeaponPose] keys ([t, position, rotation degrees] from holstered at 0 to
## in hand at 1). Empty takes [constant AwWeaponPose.DRAW_KEYS].
@export var draw_keys: Array = []

## The reload, as [AwWeaponPose] keys over its fraction. Empty takes the pose's
## ([method AwWeaponArtTable.reload_keys]).
@export var reload_keys: Array = []

## The reload's phases (view/aw_reload_sequence.gd): `style` and its parts, timing weights, hand targets, anchors.
## Empty: the style the rest of this art implies.
@export var reload: Dictionary = {}

@export_group("Third person")

## Where the weapon sits relative to the character's hand attachment point.
@export var world_offset: Vector3 = Vector3.ZERO

@export var world_rotation: Vector3 = Vector3.ZERO

@export_range(0.05, 8.0, 0.01) var world_scale: float = 1.0

## The size the first-person hands frame takes as life size; 0 takes [member world_scale], so a third-person size can change without moving the view model's hands.
@export_range(0.0, 8.0, 0.01) var hands_life: float = 0.0

## How many hands hold it in third person: 0 takes the pose's (a pistol one, a long gun two), 1 or 2 says.
@export_range(0, 2, 1) var hands: int = 0

## Where the support hand goes, in the weapon model's own space. [constant Vector3.INF] derives it
## from [member fore_along] and [member fore_up] over the mesh's bounds.
@export var support_grip: Vector3 = Vector3.INF

## Where the third-person support hand goes, in the weapon model's own space, when the world model wants it somewhere
## else than the first-person [member support_grip] (out on the fore-end, clear of the magazine). [constant Vector3.INF] keeps [member support_grip].
@export var world_support_grip: Vector3 = Vector3.INF

## A scope housing built on the third-person model ([code]view/aw_scope_housing.gd[/code]'s style: `ocular`, `housing`,
## `housing_sides`), for a model whose own scope is too small to read at range. Empty builds none.
@export var world_scope: Dictionary = {}

## The third-person model's metal is capped at this metallic and [member world_matte_rough] roughness floor (-1 = as imported).
## Dark metallic paint under an open sky mirrors it as saturated blue, or reads flat black on a dark vest; matte shades right.
@export var world_matte: float = -1.0
@export var world_matte_rough: float = 0.75
## The matte copy's specular at most this: a dark scope body still showed the open sky as a blue-grey sheen at 0.3 (FC carry
## judge, marksman scope).
@export var world_matte_specular: float = 0.3
## How much of a flat dark grey (AwWorldModel LIFT_TONE) is mixed into the matte copy's texture (0 = none): near-black texels
## come up while the average stays, for a texture that is a black cut-out in a real match's shade (bullpup, plasma beamer).
@export_range(0.0, 1.0) var world_lift: float = 0.0
## The matte copy's base colour by the imported material's name (`part_scope`: Color), its texture kept: a near-black scope
## body with a blue bias read slate blue against a tan gun under an open sky (FC carry judge, marksman scope). Empty tints none.
@export var world_tints: Dictionary = {}
## The first-person copy's base colour by imported material name, multiplied into the authored one (maps kept): the revolver's
## painted nickel clips to chalk white under the unshadowed view light and outshines a dark room. Empty tints none.
@export var view_tints: Dictionary = {}
## The first-person copy's texture painted over by material name: a list of `[Rect2 (UVs), Color (alpha = strength)]`. One
## material has no per-part colour, and the revolver's pearl grips read as a pale plank wider than the hand, so they are
## painted dark wood, grain kept. Empty paints none.
@export var view_regions: Dictionary = {}
## The first-person copy's base colour by mesh node name, replacing that part's texture (its normal map kept): a part that
## moves in the cycle shares the gun's one dark material, so the shotgun's pump stroke never read in a real match (FC judge
## rm11, shotgun D2/D4). Empty colours none.
@export var view_parts: Dictionary = {}

## Where the firing hand's palm goes and where the bore ends, in the weapon model's own space; [constant Vector3.INF] measures them.
@export var grip_socket: Vector3 = Vector3.INF
@export var muzzle_socket: Vector3 = Vector3.INF

## Size of the first-person hands on this weapon (a small gun wants smaller hands); 0 keeps the arms' own.
@export var hand_scale: float = 0.0
## The least radius the pack gloves close round, view metres: a slim grip under a heavy gun would draw them as small as a child's. 0 keeps the measured one.
@export var grip_girth: float = 0.0
## How the first-person hands close on this weapon: `curl` and `support_curl` (finger bend, degrees), `support`
## (`under` the fore-end, palm up, or `side`, palm in, as on a pistol). Empty keeps the game's defaults.
@export var hand_grip: Dictionary = {}
## The line the first-person fist closes round, in model space; zero closes it round [member model_forward]. A knife
## whose handle is raked off the model's +Y needs it, or the fist closes across the handle and the blade comes out
## through its side (FC knife judge D2).
@export var hand_axis: Vector3 = Vector3.ZERO
## Aim fraction at which this weapon's arms hide behind a scope; below 0 keeps [member AwViewModel.scope_arms_hide].
@export var scope_arms_hide: float = -1.0
## Most the first-person arms lean toward an out-of-reach hand with this weapon; below 0 keeps the arms' own.
@export var max_lean: float = -1.0
## The box (weapon node space: origin at the grip, muzzle toward -Z) the first-person arms keep their elbows out of,
## when the model's mesh bounds are wider than the gun (an L-shaped single mesh: the bounds take in the air behind the
## grip where the forearm sits). A zero-size box (the default) keeps the measured bounds.
@export var clear_box: AABB = AABB()

## Size of the first-person forearm on this weapon (a short grip near the eye wants a slimmer one); 0 keeps the arms' own.
@export var forearm_scale: float = 0.0

@export_group("Sprint")

## The sprint carry, a layer over the hip hold: [constant Vector3.INF] takes the pose's default
## ([method AwWeaponArtTable.sprint_view] first person, [method AwWeaponArtTable.sprint_world] third).
## Offsets in metres, rotations in degrees (pitch up, yaw muzzle-left, roll counter-clockwise), turned about the grip.
@export var sprint_offset: Vector3 = Vector3.INF
@export var sprint_rotation: Vector3 = Vector3.INF
@export var sprint_world_offset: Vector3 = Vector3.INF
@export var sprint_world_rotation: Vector3 = Vector3.INF

@export_group("Magazine")

## The magazine mesh, dropped and replaced during a reload (a separate model in this kit), so a reload reads at a glance.
## Empty means the reload is the weapon tipping out of frame and back, with nothing leaving it.
@export_file("*.glb", "*.gltf", "*.tscn", "*.scn") var magazine_path: String = ""

## Where the magazine sits in the weapon, in the weapon's own space.
@export var magazine_offset: Vector3 = Vector3.ZERO

@export var magazine_rotation: Vector3 = Vector3.ZERO

## Where the support hand holds the gun, as fractions of its bounds: stock (0) to muzzle (1), and up from the bottom.
## Defaults suit a plain body; with a tall scope, 45% up lands inside the scope and the glove covers barrel and scope.
@export var fore_along: float = 0.62
@export var fore_up: float = 0.45

## The firing hand's place, in the same fractions as [member fore_along]: a long gun's trigger is not 30% from its back.
@export var grip_along: float = 0.30
@export var grip_up: float = 0.30

## Where a magazine is held from the support hand while carried in, view space (+Y up, +Z to the eye): above the palm by
## default. A pistol's well is under the fist, so it lifts and nears the eye to stay visible; it eases back as it seats.
@export var magazine_carry: Vector3 = Vector3(0.0, 0.035, 0.0)

## The "magazine" is a loose round fed by hand (shell, cartridge, grenade, rocket): nothing drops out, and it is drawn only
## while the support hand carries it in, so guns with no separate magazine still get a visible load.
@export var magazine_loose: bool = false

## A node of the weapon's own model (e.g. `magazine`) hidden from the pull until the fresh one seats, so the carried
## [member magazine_path] part replaces it instead of meeting a second magazine. Empty draws the model whole.
@export var hide_during_reload: StringName = &""

## A node of the weapon's own model (a rebuilt rifle's `bolt`) drawn back by [member bolt_travel]
## metres along +Z (toward the stock) while the reload charges it, then released home.
## Empty leaves the model still: the hand alone mimes the pull.
@export var bolt_node: StringName = &""

## How far [member bolt_node] travels back when charged, in the model's own metres.
@export var bolt_travel: float = 0.0

## The part a shot throws and an empty gun holds back, when that is not [member bolt_node]: a rifle whose charging handle
## stays put while its bolt runs. It travels [member bolt_travel] too. A row without one gets its `bolt_node`.
@export var cycle_node: StringName = &""

## The action after each shot: `&"bolt"`, `&"pump"`, `&"slide"` (blown back and sprung home, no hand), or empty (not shown).
## [member bolt_node] moves; the support hand works a pump or straight-pull bolt, the firing hand a turn-bolt (one with a
## [member bolt_lift]) while the support hand keeps the fore-end (see [member cycle_at]).
@export var cycle_style: StringName = &""

## Seconds the cycle takes at most, starting a beat after the recoil; the view model shortens it to
## fit inside the fire interval, so the action is closed before the next shot can leave.
@export var cycle_time: float = 0.0

## What the gun does as its last round leaves (the row's `last_shot`), empty for nothing: `eject` throws the gun's own magazine
## node (`mag_node`) clear, less its child node named by `rounds`, `hold_open` keeps [member bolt_node] back until the reload has seated, `cue` (level `cue_db`) is a
## handling sound the gun's pack registered ([method AwWeaponSound.set_stage_stream]), `velocity` the thrown part's metres a
## second out of the gun (right, up, back) and `spin` its turn in radians a second.
@export var last_shot: Dictionary = {}

## Which way [member bolt_node] slides, in its parent's space: toward the stock for a bolt (+Z in a model made muzzle -Z).
@export var bolt_axis: Vector3 = Vector3(0.0, 0.0, 1.0)

## Degrees a bolt's handle turns up about [member bolt_axis] before it slides and down after it closes
## (a bolt-action's lift and lock); 0 slides it straight. The turn is about [member bolt_pivot].
@export var bolt_lift: float = 0.0

## The bolt's own axis, a point on it in its parent's space: what [member bolt_lift] turns the bolt about.
@export var bolt_pivot: Vector3 = Vector3.ZERO

## Where the hand takes hold of a bolt's handle (the knob), in the model's own space: the firing hand's on a turn-bolt, the
## support hand's otherwise; zero keeps the hand on the fore-end (a pump's fore-end is where the hand already is).
@export var cycle_at: Vector3 = Vector3.ZERO

## How the firing hand turns on a turn-bolt's handle, in degrees (Euler, the model's own axes), over the turn the handle's own
## lift already gives it: zero closes the fist round the handle as it closes round the grip, turned with the bolt.
@export var bolt_hand_turn: Vector3 = Vector3.ZERO

## A part built in code (`&"cell"`, `&"ammo_box"`: `view/aw_reload_parts.gd`), used when [member magazine_path] is empty.
## Built, not vendored: each game carries its own `assets/` copy, while a code part arrives with the addon.
@export var magazine_part: StringName = &""

## How much larger than its file the magazine or round is drawn. A real round is 5-10 cm and
## the gun is drawn at half size, so a round at 1.0 is a few pixels inside the fist.
@export_range(0.1, 6.0, 0.05) var magazine_scale: float = 1.0

## Where a hand-fed round starts its push in, offset from its seat ([member magazine_offset]) in model space: above for a
## top-loaded round, ahead of the muzzle for a rocket. Zero keeps it in the hand until it is in.
@export var load_from: Vector3 = Vector3.ZERO

## How many rounds the hand feeds in one reload, one after another.
@export_range(1, 6, 1) var load_count: int = 1

## A bolt the support hand works before the rounds go in and after: where its handle is, in the
## model's own space, and how far (and which way) it is drawn back. A zero pull is no bolt.
@export var bolt_at: Vector3 = Vector3.ZERO
@export var bolt_pull: Vector3 = Vector3.ZERO

@export_group("Effects")

## Whether a shot throws a spent case from the ejection port ([method AwViewModel.eject_transform],
## [method AwShotFx.play_eject]). On for the real-world guns; the foam blasters fire darts and
## leave nothing behind. Which class of case is the weapon's sound class's ([constant AwShotFx.FLASH]).
@export var ejects: bool = false

## Draw the belt moving from the box into the feed tray, one round per shot ([AwBeltFeed]). Belt-fed guns.
@export var belt_feed: bool = false

## Where the belt's box end sits, as an offset in the model's space on top of the left side of the receiver; the tray end is the receiver's.
@export var belt_offset: Vector3 = Vector3.ZERO

## Where the ejection port sits as fractions of the model's bounds (x out of the right, y up, z along the bore, 0 at the stock), and the case's speed as a multiple. A zero port is the default, `(0.9, 0.72, 0.55)`.
@export var eject_port: Vector3 = Vector3.ZERO
@export_range(0.0, 3.0, 0.05) var eject_speed: float = 1.0

@export_group("Attachments")

## Extra meshes parented to the weapon (scope, silencer, drum), each `{"path": String, "offset": Vector3, "rotation": Vector3}`.
## A dictionary, not a resource per attachment: three values do not need sixty files.
@export var attachments: Array[Dictionary] = []


static func make(p_id: StringName, p_model: String = "") -> AwWeaponVisual:
	var art := AwWeaponVisual.new()
	art.id = p_id
	art.model_path = p_model
	return art


## Adds an attachment and returns self, so a table can be written as a chain.
func with_attachment(
	path: String, offset: Vector3 = Vector3.ZERO, rotation: Vector3 = Vector3.ZERO
) -> AwWeaponVisual:
	attachments.append({"path": path, "offset": offset, "rotation": rotation})
	return self


## Sets the magazine and returns self.
func with_magazine(path: String, offset: Vector3 = Vector3.ZERO) -> AwWeaponVisual:
	magazine_path = path
	magazine_offset = offset
	return self


## The first-person transform, before any animation: [param row] (profile `extra: art:`; vectors as 3 numbers) over a copy of
## this art, or this art when empty. Keys: `hands`, `support_grip`, `grip_socket`, `muzzle_socket`, `fore_along`, `fore_up`, `grip_along`, `grip_up`, `muzzle_distance`, `hand_scale`, `forearm_scale`, `clear_box` (position then size of the elbow-clearance box, for a one-mesh gun whose bounds cover a notch), `sprint_offset`, `sprint_rotation`,
## `sprint_world_offset`, `sprint_world_rotation`, `world_scale`, `reload` (merged over the art's).
func with_overrides(row: Variant) -> AwWeaponVisual:
	if not (row is Dictionary) or (row as Dictionary).is_empty():
		return self
	var out := duplicate() as AwWeaponVisual
	for key: String in (row as Dictionary):
		var value: Variant = row[key]
		match key:
			"hands":
				out.hands = int(value)
			"world_scale":
				out.world_scale = float(value)
			"fore_along", "fore_up", "grip_along", "grip_up", "muzzle_distance", "hand_scale", "forearm_scale", "scope_arms_hide", "max_lean", "eject_speed":
				out.set(key, float(value))
			"support_grip", "grip_socket", "muzzle_socket", "sprint_offset", "sprint_rotation", "sprint_world_offset", "sprint_world_rotation", "belt_offset", "eject_port":
				if value is Array and (value as Array).size() == 3:
					out.set(key, Vector3(float(value[0]), float(value[1]), float(value[2])))
				elif value is Vector3:
					out.set(key, value)
			"clear_box":
				if value is Array and (value as Array).size() == 6:
					out.clear_box = AABB(Vector3(float(value[0]), float(value[1]), float(value[2])), Vector3(float(value[3]), float(value[4]), float(value[5])))
				elif value is AABB:
					out.clear_box = value
			"belt_feed":
				out.belt_feed = bool(value)
			"reload_class":
				var table: Array = load(_TABLE_PATH).named_reload_keys(String(value))
				if not table.is_empty():
					out.reload_keys = table
			"reload":
				if value is Dictionary:
					var merged := out.reload.duplicate(true)
					merged.merge(value as Dictionary, true)
					out.reload = merged
			"reload_keys":
				var parsed := _parse_keys(value)
				if not parsed.is_empty():
					out.reload_keys = parsed
	return out


## `[[t, [x, y, z], [rx, ry, rz]], ...]` from a profile, as the Vector3 keys a pose samples. Empty if malformed.
static func _parse_keys(value: Variant) -> Array:
	var out: Array = []
	if not (value is Array):
		return out
	for k: Variant in value:
		if not (k is Array and (k as Array).size() == 3 and k[1] is Array and k[2] is Array and (k[1] as Array).size() == 3 and (k[2] as Array).size() == 3):
			return []
		out.append([float(k[0]), Vector3(float(k[1][0]), float(k[1][1]), float(k[1][2])), Vector3(float(k[2][0]), float(k[2][1]), float(k[2][2]))])
	return out if out.size() >= 2 else []


func view_transform() -> Transform3D:
	return _transform(view_offset, view_rotation, view_scale)


## The muzzle at the hip in view space, from the art alone (no scene needed beyond the measured bounds), so a server places it where the view model does; a muzzle attachment in [param fitting] lengthens it as it does there.
func hip_muzzle(fitting: GSWeaponFitting = null) -> Vector3:
	var local: Vector3
	if muzzle_socket.is_finite():
		local = muzzle_socket
	else:
		var d := muzzle_distance if muzzle_distance > 0.0 else AwModelCache.muzzle_distance(model_path, model_forward)
		if _dress_script == null:
			_dress_script = load(_DRESS_PATH)
		d = maxf(d, _dress_script.muzzle_reach(self, fitting))
		local = model_forward.normalized() * d + muzzle_offset
	return view_transform() * local


## The third-person transform, relative to the hand it hangs off.
func world_transform() -> Transform3D:
	return _transform(world_offset, world_rotation, world_scale)


## The first-person transform at full aim.
func aim_transform() -> Transform3D:
	return _transform(aim_offset, aim_rotation, view_scale)


func magazine_transform() -> Transform3D:
	return _transform(magazine_offset, magazine_rotation, magazine_scale)


## The rotation that turns [member model_forward] into Godot's -Z. Derived, not authored, so a table states only which way the
## mesh points and the two cannot drift apart.
func orientation() -> Basis:
	var forward := model_forward.normalized()

	# Already pointing the way Godot does. Nothing to correct.
	if forward.is_equal_approx(Vector3.FORWARD):
		return Basis.IDENTITY

	# Exactly backwards (every blaster in this kit): handled first, because opposite vectors have a zero cross product, so
	# the axis below would be zero, the basis NaN, and a NaN transform draws nothing with no error.
	if forward.is_equal_approx(Vector3.BACK):
		return Basis(Vector3.UP, PI)

	# Anything else: the shortest rotation taking the model's forward onto -Z.
	var axis := forward.cross(Vector3.FORWARD)

	if axis.length_squared() < 0.000001:
		return Basis(Vector3.UP, PI)

	return Basis(axis.normalized(), forward.angle_to(Vector3.FORWARD))


func has_model() -> bool:
	return model_path != ""


func has_magazine() -> bool:
	return magazine_path != "" or magazine_part != &""


func _transform(offset: Vector3, rotation: Vector3, scale: float) -> Transform3D:
	var basis := orientation() * Basis.from_euler(
		Vector3(
			deg_to_rad(rotation.x), deg_to_rad(rotation.y), deg_to_rad(rotation.z)
		)
	)
	return Transform3D(basis.scaled(Vector3.ONE * scale), offset)


## Checks the document without loading a mesh, as [GSWeaponDef.validate]: a server with no art installed still catches a
## bad scale or zeroed forward vector at boot.
func validate() -> GSResult:
	if id == &"":
		return GSResult.fail(GSError.CODE_INVALID, "Weapon art needs an id.")

	var where := String(id)

	if model_forward.length_squared() < 0.000001:
		return GSResult.fail(
			GSError.CODE_INVALID,
			"model_forward is zero, so there is no way to tell which end the muzzle is.",
			where
		)

	if view_scale <= 0.0 or world_scale <= 0.0:
		return GSResult.fail(
			GSError.CODE_INVALID, "A scale of zero draws nothing at all.", where
		)

	if has_magazine() and not has_model():
		return GSResult.fail(
			GSError.CODE_INVALID,
			"A magazine with no weapon to come out of.",
			where
		)

	for i in range(attachments.size()):
		var entry: Dictionary = attachments[i]
		if str(entry.get("path", "")) == "":
			return GSResult.fail(
				GSError.CODE_INVALID,
				"Attachment %d has no path." % i,
				where
			)

	return GSResult.success(null)


func describe() -> Dictionary:
	return {
		"id": String(id),
		"model": model_path,
		"pose": String(pose),
		"weight": weight,
		"attachments": attachments.size(),
		"magazine": magazine_path if magazine_path != "" else String(magazine_part),
		"aim": ("scoped x%.2f" % aim_zoom) if aim_scoped else (
			("x%.2f" % aim_zoom) if aim_enabled else "no"
		),
	}


func _to_string() -> String:
	return "AwWeaponVisual(%s, %s)" % [
		String(id), model_path.get_file() if model_path != "" else "no model"
	]
