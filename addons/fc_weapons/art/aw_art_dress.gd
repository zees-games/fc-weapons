class_name AwArtDress
extends RefCounted

## Gives a stand-in [AwWeaponVisual] another pack's model and hold from that pack's art row
## (`{model, muzzle, motion, world_scale (third-person size), world_offset, world_rotation (a gun's third-person hold off the grip), view: {hold, rot, scale, aim, zoom, scoped, iron, sight}}`, `sight: "red_dot"` for an optic); aimed, the model's own sight is used. The hip hold is a layer of its own
## (`view_offset`, `view_rotation`, `view_scale`) that a sprint or lowered pose blends over in [AwWeaponPose]; nothing here animates.

## Weapon id -> model path the pack could not supply, so a stand-in is drawn (checked by the selftest and real-match runs).
static var fallbacks := {}

const SIGHT_RELIEF := 0.32
## The depth the view model's poses are authored at ([constant AwViewModel.REFERENCE_DEPTH]): a hold written nearer is moved out to it
## with its offsets and size scaled by the same ratio, which looks identical on a 90-degree lens and keeps the place under a narrower hands lens.
const AUTHORED_DEPTH := 0.55

## The bolt and cycle fields of [param row] onto [param art].
# hot-script: rules runs once at load or setup: dresses rows when the art table is built. Per-tick work here: WRITE IT IN RUST.
static func _bolt(art: AwWeaponVisual, row: Dictionary) -> void:
	art.bolt_node = StringName(str(row.get("bolt_node", "")))
	art.bolt_travel = float(row.get("bolt_travel", 0.0))
	art.cycle_node = StringName(str(row.get("cycle_node", art.bolt_node)))
	art.cycle_style = StringName(str(row.get("cycle_style", "")))
	art.cycle_time = float(row.get("cycle_time", 0.0))
	art.bolt_axis = row.get("bolt_axis", Vector3(0.0, 0.0, 1.0))
	art.bolt_lift = float(row.get("bolt_lift", 0.0))
	art.bolt_pivot = row.get("bolt_pivot", Vector3.ZERO)
	art.cycle_at = row.get("cycle_at", Vector3.ZERO)
	art.bolt_hand_turn = row.get("bolt_hand_turn", Vector3.ZERO)
	art.last_shot = (row.get("last_shot", {}) as Dictionary).duplicate(true)


## Applies [param row] to [param art]; a row with no readable model changes nothing.
# hot-script: rules runs once at load or setup: dresses rows when the art table is built. Per-tick work here: WRITE IT IN RUST.
static func apply(art: AwWeaponVisual, row: Dictionary) -> void:
	var model := str(row.get("model", ""))
	if not AwModelCache.exists(model):
		_missing(art, model)
		return
	fallbacks.erase(String(art.id))
	var view: Dictionary = row.get("view", {})
	var motion := str(row.get("motion", "gun"))
	art.model_path = model
	art.magazine_path = ""
	art.hide_during_reload = StringName(str(row.get("mag_node", "")))
	_bolt(art, row)
	art.attachments = []
	art.reload = (row.get("reload", {}) as Dictionary).duplicate(true)
	AwMissileArt.register_row(art.id, art.reload)

	# A melee model stands along +Y and a thrown one has no front: the stand-in's carry stays.
	art.world_scale = float(row.get("world_scale", art.world_scale if motion != "gun" else 1.0))
	art.hands_life = float(row.get("hands_life", 0.0))
	# How many hands hold it in third person (0 = the pose's): a sidearm row says 2 for a two-handed grip (FC pistol judge).
	art.hands = int(row.get("hands", art.hands))
	art.hand_axis = row.get("hand_axis", Vector3.ZERO)
	if motion != "gun":
		art.model_forward = Vector3.UP if motion == "melee" else art.model_forward
		# A blade whose origin is mid-handle, not at its butt, says where the fist goes: the measured grip, a hand's
		# width up from the origin, sat on the guard and left the handle out of the fist's bottom (FC knife judge D2).
		var socket: Variant = row.get("grip_socket")
		if socket is Vector3:
			art.grip_socket = socket
		art.world_offset = _vec(row.get("world_offset"), art.world_offset)
		art.world_rotation = _vec(row.get("world_rotation"), art.world_rotation)
		# A blade's steel mirrors the sky as saturated blue in third person too: the row's matte reaches it (FC knife judge).
		_matte(art, row)
		_loose_hold(art, view)
		return

	art.model_forward = Vector3.FORWARD
	art.muzzle_distance = float(row.get("muzzle", 0.0))
	_sockets(art, row)
	# The bore off the axis through the origin (the models' origin is the grip): the row's own `muzzle_offset`, else
	# measured from the barrel's end. A `muzzle_socket` replaces both.
	var bore: Variant = row.get("muzzle_offset")
	if bore is Array and (bore as Array).size() == 3:
		art.muzzle_offset = Vector3(float(bore[0]), float(bore[1]), float(bore[2]))
	elif bore is Vector3:
		art.muzzle_offset = bore
	else:
		art.muzzle_offset = AwModelCache.muzzle_bore(model, art.model_forward)
	art.ejects = bool(row.get("ejects", true))  # a break action or a revolver row keeps its cases (`ejects: false`)
	# The model's own sight is aimed down, nothing built over it; the built ring and post only when the row asks
	# (`iron: true`) or the model has neither a sight nor a written `aim`.
	art.sight_own = true
	art.iron_sight = bool(view.get("iron", not view.has("aim")))
	art.sight_red_dot = str(view.get("sight", "")) == "red_dot"
	# A shoulder-fired tube reaches far behind its rear sight: its row's `view.relief` stands the sight further out, so the
	# tube's back end is not at the camera's near plane, filling the screen.
	art.aim_eye_relief = float(view.get("relief", SIGHT_RELIEF))
	art.fitted_eye_relief = float(view.get("fitted_relief", 0.0))
	_world(art, row)
	art.aim_rotation = Vector3.ZERO
	art.view_scale = float(view.get("scale", 1.0))
	art.view_drop = PackedStringArray(view.get("drop", []))
	art.view_pull_min = float(view.get("pull_min", 0.0))
	art.view_aim_keep = float(view.get("aim_keep", 0.0))
	art.view_rotation = view.get("rot", Vector3.ZERO)

	if view.has("hold"):
		var hold: Vector3 = view["hold"]
		var ratio := AUTHORED_DEPTH / maxf(absf(hold.z), 0.1)
		art.view_offset = Vector3(hold.x * ratio, hold.y * ratio, -AUTHORED_DEPTH)
		art.view_scale *= ratio

	# The pack measures its aim hold at full size as `(0, 0, -relief) - sight`; a gun drawn smaller has its
	# sight proportionally nearer the grip, so the sight point is scaled and the hold derived again.
	if view.has("aim"):
		var aim: Vector3 = view["aim"]
		var sight := Vector3(-aim.x, -aim.y, -SIGHT_RELIEF - aim.z) * art.view_scale
		art.aim_offset = Vector3(-sight.x, -sight.y, -art.aim_eye_relief - sight.z)

	_aim_view(art, view)


## A row whose model the pack cannot supply. Loud: a silent return left a stand-in (the low-poly launcher on a sniper) in the
## player's hands. Except while a web shell is still streaming the late addon groups (the model's "weapon-<id>" group): the
## table was built pending and is rebuilt, re-dressing this row, once they are mounted; a model still missing then warns.
static func _missing(art: AwWeaponVisual, model: String) -> void:  # hot-script: rules runs once at load or setup: dresses rows when the art table is built. Per-tick work here: WRITE IT IN RUST.
	if model != "" and not AwModelCache.late_pending():
		fallbacks[String(art.id)] = model
		GSLog.warn(AwModelCache.CHANNEL, "weapon model is not in the pack; the stand-in is drawn", {"model": model, "weapon": String(art.id)})


## The third-person look from the row: the hold off the grip for a gun whose stock runs into the body (`world_offset`, metres
## in the hand's frame) or that the carry holds nose-down (`world_rotation`, degrees), none being the bare grip; the world
## scope; and `world_matte` (metallic cap, -1 = the model's own) with its roughness floor, specular cap and material tints.
static func _world(art: AwWeaponVisual, row: Dictionary) -> void:  # hot-script: rules runs once at load or setup: dresses rows when the art table is built. Per-tick work here: WRITE IT IN RUST.
	art.world_offset = _vec(row.get("world_offset"), Vector3.ZERO)
	art.world_rotation = _vec(row.get("world_rotation"), Vector3.ZERO)
	art.world_scope = (row.get("world_scope", {}) as Dictionary).duplicate(true)
	_matte(art, row)
	# The first-person copy's tints ride along here: one row, both models' colour read together.
	art.view_tints = (row.get("view_tints", {}) as Dictionary).duplicate()
	art.view_regions = (row.get("view_regions", {}) as Dictionary).duplicate(true)
	art.view_parts = (row.get("view_parts", {}) as Dictionary).duplicate()


## The row's zoom, scope look, arc on the way to the sight and own draw, from its `view`.
# hot-script: rules runs once at load or setup: dresses rows when the art table is built. Per-tick work here: WRITE IT IN RUST.
static func _aim_view(art: AwWeaponVisual, view: Dictionary) -> void:
	if view.has("zoom"):
		art.aim_zoom = float(view["zoom"])
	art.aim_arc = float(view.get("arc", 0.0))
	# A gun's own draw (`draw`: [t, position, rotation degrees] keys, as AwWeaponPose.DRAW_KEYS), which it holsters along too.
	if view.get("draw") is Array:
		art.draw_keys = (view["draw"] as Array).duplicate(true)
	if view.get("zoom_levels") is Array:
		art.aim_zoom_levels = (view["zoom_levels"] as Array).duplicate()
	art.aim_scoped = bool(view.get("scoped", false))
	if view.get("ads_cut") is Dictionary:
		art.ads_cut = (view["ads_cut"] as Dictionary).duplicate()
	# The gun's own scope look (`scope`: overlay exports such as lens_circle and reticle_colour), set on the overlay by its follow().
	if view.get("scope") is Dictionary:
		art.scope_style = (view["scope"] as Dictionary).duplicate()


## [param v] as a vector (a Vector3 or a 3-number array), else [param fallback].
# hot-script: rules runs once at load or setup: dresses rows when the art table is built. Per-tick work here: WRITE IT IN RUST.
static func _vec(v: Variant, fallback: Vector3) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return fallback


## A melee or thrown row's own hip hold (`hold`, `rot`, `scale`), over the stand-in's shared one; a row without them keeps the stand-in's.
# hot-script: rules runs once at load or setup: dresses rows when the art table is built. Per-tick work here: WRITE IT IN RUST.
static func _loose_hold(art: AwWeaponVisual, view: Dictionary) -> void:
	if view.has("rot"):
		art.view_rotation = view["rot"]
	if view.has("scale"):
		art.view_scale = float(view["scale"])
	if view.has("hold"):
		art.view_offset = view["hold"]


## The row's third-person finish: `world_matte` (the metallic cap, -1 = the model's own), its roughness floor, specular cap
## and per-material tints.
# hot-script: rules runs once at load or setup: dresses rows when the art table is built. Per-tick work here: WRITE IT IN RUST.
static func _matte(art: AwWeaponVisual, row: Dictionary) -> void:
	art.world_matte = float(row.get("world_matte", -1.0))
	art.world_matte_rough = float(row.get("world_matte_rough", 0.75))
	art.world_matte_specular = float(row.get("world_matte_specular", 0.3))
	art.world_lift = float(row.get("world_lift", 0.0))
	art.world_tints = (row.get("world_tints", {}) as Dictionary).duplicate()


## A row's declared sockets (model space, 3-number arrays or vectors) and hand fractions, where the mesh bounds would be measured.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _sockets(art: AwWeaponVisual, row: Dictionary) -> void:
	for key: String in ["grip_socket", "muzzle_socket", "support_grip", "world_support_grip"]:
		var v: Variant = row.get(key)
		if v is Array and (v as Array).size() == 3:
			art.set(key, Vector3(float(v[0]), float(v[1]), float(v[2])))
		elif v is Vector3:
			art.set(key, v)

	for key: String in ["belt_offset", "eject_port"]:
		var bv: Variant = row.get(key)
		if bv is Array and (bv as Array).size() == 3:
			art.set(key, Vector3(float(bv[0]), float(bv[1]), float(bv[2])))
		elif bv is Vector3:
			art.set(key, bv)
	for key: String in ["fore_along", "fore_up", "grip_along", "grip_up", "hand_scale", "forearm_scale", "scope_arms_hide", "max_lean", "eject_speed", "weight", "grip_girth"]:
		if row.has(key):
			art.set(key, float(row[key]))
	var box: Variant = row.get("clear_box")
	if box is Array and (box as Array).size() == 6:
		art.clear_box = AABB(Vector3(float(box[0]), float(box[1]), float(box[2])), Vector3(float(box[3]), float(box[4]), float(box[5])))
	elif box is AABB:
		art.clear_box = box
	art.hand_grip = (row.get("hand_grip", {}) as Dictionary).duplicate()
	if row.has("belt_feed"):
		art.belt_feed = bool(row["belt_feed"])
