extends RefCounted

## Puts a fitting's models on a gun's sockets, in the view model and the world model alike. No `class_name`: both preload it by path.
## The state it returns is a Dictionary: `parts` and `hidden` (nodes to undo), `magazine` (the fitted part that stands in for the gun's own magazine, or null), `reach` (the muzzle's end along the gun's forward),
## `scoped` and `zoom` (an optic's), `ocular` ([x, y, z, radius] of a scoped optic's eye end in the gun's space, for the scope body view), and `line` (`rear` and `front` through an optic's glass in the gun's space, and `scoped`).

const Laser := preload("res://addons/fc_weapons/view/aw_laser_sight.gd")


## Draws [param art]'s own extra models (its `attachments` rows) on [param parent].
static func art_parts(art: AwWeaponVisual, parent: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for entry in art.attachments:
		var part := AwModelCache.instantiate_merged(str(entry.get("path", "")))
		if part == null:
			continue
		var turn: Vector3 = entry.get("rotation", Vector3.ZERO)
		parent.add_child(part)
		part.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), deg_to_rad(turn.z))), entry.get("offset", Vector3.ZERO))
		out.append(part)
	return out


## The narrowest eye end a fitted scope is given, in model metres: its real one is the glass's radius (built-ins: 0.0145 to
## 0.027). A smaller cue grows the body about the eye until the eye is inside the eyepiece (a ring round the lens) and the
## mounts fill the screen.
const OCULAR_RADIUS := 0.006

## Replaces [param before] with [param fitting]'s models on [param weapon]'s sockets; a mount with no socket or no art draws nothing.
static func apply(weapon: Node3D, fitting: GSWeaponFitting, forward: Vector3, before: Dictionary) -> Dictionary:
	clear(before)
	var out := {"parts": [], "hidden": [], "magazine": null, "reach": 0.0, "scoped": false, "zoom": 0.0, "line": {}, "replaced": false, "ocular": []}
	if weapon == null or fitting == null:
		return out
	AwAttachmentSockets.ensure(weapon)
	var f := forward.normalized()
	var covered: bool = weapon.find_child("socket_barrel", true, false) != null and fitting.mounts().has(&"barrel") and AwAttachmentArt.of(fitting.attachment_on(&"barrel")).get("whole_barrel", false)
	for mount in fitting.mounts():
		var entry := AwAttachmentArt.of(fitting.attachment_on(mount))
		if mount == GSWeaponAttachment.MOUNT_MUZZLE and covered:
			continue  # the full-length suppressor covers the thread
		var socket := weapon.find_child(String(AwAttachmentArt.socket_name(mount)), true, false) as Node3D
		if mount == &"canted":
			if not entry.is_empty():
				out.canted = {"zoom": float(entry.get("zoom", 0.0))}
			if socket == null:
				socket = _make_canted_socket(weapon, f)
		var part := AwModelCache.instantiate_merged(str(entry.get("path", ""))) if socket != null else null
		if part == null:
			continue
		socket.add_child(part)
		# A sleeve reaches up the magazine it extends, so a socket a little under the floorplate leaves no gap.
		part.position.y += float(entry.get("overlap", 0.0))
		if mount == GSWeaponAttachment.MOUNT_OPTIC or mount == &"canted":
			part.scale = Vector3.ONE * AwAttachmentSockets.optic_scale(weapon.scene_file_path, entry.get("aim", &"") == &"scoped")
		elif mount == GSWeaponAttachment.MOUNT_MAGAZINE and not entry.get("true_size", false):
			part.scale = AwAttachmentSockets.magazine_scale(weapon.scene_file_path)
		elif mount == GSWeaponAttachment.MOUNT_SIDE:
			part.scale = Vector3.ONE * AwAttachmentSockets.side_scale(weapon.scene_file_path)
		elif mount == &"barrel":
			part.scale = AwAttachmentSockets.barrel_scale(weapon.scene_file_path, entry.get("whole_barrel", false))
		elif mount == &"grip":
			part.scale = AwAttachmentSockets.grip_scale(weapon.scene_file_path)
		elif mount == &"stock":
			part.scale = AwAttachmentSockets.stock_scale(weapon.scene_file_path)
		out.parts.append(part)
		light_reticles(part)
		if entry.get("aim", &"") == &"glass":
			clear_lenses(part)
		tone_to_gun(part)
		if entry.has("beam"):
			part.add_child(Laser.make(entry["beam"]))
		for hide: StringName in entry.get("hides", []):
			var node := weapon.find_child(String(hide), true, false) as Node3D
			if node != null:
				node.visible = false
				out.hidden.append(node)
				if mount == GSWeaponAttachment.MOUNT_MAGAZINE:
					out.magazine = part
		if mount == GSWeaponAttachment.MOUNT_OPTIC:
			for built in AwAttachmentSockets.replaced_by_optic(weapon.scene_file_path):
				var old := weapon.find_child(String(built), true, false) as Node3D
				if old != null:
					old.visible = false
					out.hidden.append(old)
					out.replaced = true
		if mount == GSWeaponAttachment.MOUNT_MUZZLE or entry.get("whole_barrel", false):
			out.reach = muzzle_reach_in(weapon, part, f)
		var aim: StringName = entry.get("aim", &"")
		var glass := _glass_of(part)
		if mount == GSWeaponAttachment.MOUNT_OPTIC and entry.has("zooms"):
			out.zooms = entry.zooms
		if aim != &"" and glass != null:
			var box := _bounds(glass, weapon)
			var middle := box.get_center()
			middle -= f * middle.dot(f)
			if mount == &"canted":
				out.canted.line = {"rear": middle + f * _near_end(box, f), "front": middle + f * _far_end(box, f), "scoped": false}
				continue
			out.line = {"rear": middle + f * _near_end(box, f), "front": middle + f * _far_end(box, f)}
			out.scoped = aim == &"scoped"
			out.line.scoped = out.scoped
			if out.scoped:
				var rear: Vector3 = out.line.rear
				out.ocular = [rear.x, rear.y, rear.z, ocular_radius(box, f)]
			out.zoom = float(entry.get("zoom", 0.0))
	return out


## A canted sight's socket, on a gun whose model has none of its own: beside the optic's, rolled outward.
static func _make_canted_socket(weapon: Node3D, forward: Vector3) -> Node3D:
	var optic := weapon.find_child(String(AwAttachmentArt.socket_name(GSWeaponAttachment.MOUNT_OPTIC)), true, false) as Node3D
	if optic == null:
		return null
	var socket := Node3D.new()
	socket.name = String(AwAttachmentArt.socket_name(&"canted"))
	optic.get_parent().add_child(socket)
	socket.transform = Transform3D(Basis(forward, PI / 4.0), optic.position + forward.cross(Vector3.UP) * 0.03)
	return socket


## The magazine a reload carries on a gun dressed as [param state]: [param own], or when the fitting hid that one the fitted
## magazine in its place (null when nothing stands in for it).
# hot-script: asked when a reload starts or a part is fitted, not per frame while a reload has its props
static func carried_magazine(own: Node3D, state: Dictionary) -> Node3D:  # perf-lint: allow untyped_array the state mixes nodes, numbers and lists
	var hidden: Variant = state.get("hidden")
	if own == null or hidden == null or not own in hidden:
		return own
	var fitted: Variant = state.get("magazine")
	return fitted as Node3D if is_instance_valid(fitted) else null


## The radius of a scope glass [param box] across [param f]: half its narrower width, the eye end the lens circle is filled with.
static func ocular_radius(box: AABB, f: Vector3) -> float:
	var across := box.size - (box.size * f).abs()
	var wide := Vector3(across.x if absf(f.x) < 0.5 else INF, across.y if absf(f.y) < 0.5 else INF, across.z if absf(f.z) < 0.5 else INF)
	return maxf(OCULAR_RADIUS, minf(wide.x, minf(wide.y, wide.z)) * 0.5)


## The lit red of a red-dot or holographic reticle: unshaded, so the dot glows in a dark corner as in shade.
const RETICLE_RED := Color(1.0, 0.13, 0.08)
## Above the sight's glass (0), which is see-through and drawn after the gun: the dot is never dimmed or hidden by it.
const RETICLE_PRIORITY := 2

static var _reticle: StandardMaterial3D


## The one lit reticle material every sight's `reticle*` surface draws with (named `reticle_lit`, so the view finish leaves it).
static func reticle_material() -> StandardMaterial3D:
	if _reticle == null:
		var m := StandardMaterial3D.new()
		m.resource_name = "reticle_lit"
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = RETICLE_RED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.render_priority = RETICLE_PRIORITY
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.disable_receive_shadows = true
		_reticle = m
	return _reticle


## Gives every surface of [param part] whose material is a reticle (`reticle*`) the lit reticle: the imported one was shaded,
## so in the hands' light a 2 mm dot read as a dull speck behind the glass. Returns how many surfaces it lit.
static func light_reticles(part: Node3D) -> int:
	var lit := 0
	# A merged part holds its meshes as direct children (AwModelCache.merge_by_material).
	for node in part.get_children():
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(s)
			if mat != null and mat.resource_name.to_lower().begins_with("reticle"):
				mesh.set_surface_override_material(s, reticle_material())
				lit += 1
	return lit


## The faint blue of a sight's window. Unshaded: as glossy glass it mirrored a bright sky into a solid cyan pane when aimed.
const LENS_TINT := Color(0.45, 0.7, 0.8, 0.16)

static var _lens: StandardMaterial3D


## The one window material a see-through sight's glass draws with (named `lens_clear`: "glass" would make the view finish gloss it).
# hot-script: built once and cached, only when an optic is fitted or its gun equipped (apply), never per frame
static func lens_material() -> StandardMaterial3D:
	if _lens == null:
		var m := StandardMaterial3D.new()
		m.resource_name = "lens_clear"
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = LENS_TINT
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.disable_receive_shadows = true
		_lens = m
	return _lens


## Gives every glass surface of [param part] the clear window, the same at the hip and aimed. Returns how many it set.
static func clear_lenses(part: Node3D) -> int:
	var done := 0
	for node in part.get_children():
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(s)
			if mat != null and mat.resource_name.to_lower().contains("glass"):
				mesh.set_surface_override_material(s, lens_material())
				done += 1
	return done


## How much of its albedo a fitted attachment keeps before the view finish lifts it: the lift (1.4) is tuned for the guns' dark
## paint, and on the attachments' own light greys it made every optic and suppressor a pale block against the receiver, a
## holo's side plates floating above its dark base.
const SEAT_TONE := 0.5
## The same for a textured metal housing (optics, suppressor, laser): its map is a light grey, which [constant SEAT_TONE] left
## a pale block, brighter than any gun's receiver.
const SEAT_TONE_METAL := 0.35

## The mean base colour (sRGB, 0 to 1) a gun is painted at. A material the finish does not know is not lifted, so it is only darkened
## down to this: a pack's part painted like its gun (blued steel at 0.25) was halved again and drew near-black.
const GUN_PAINT := 0.325
## The most metallic, least rough and most specular such a material is seated with when it has no metal map: a bare factor of 0.85 mirrors a
## surrounding the view model does not have and drew black. These are the finish's own limits for a mapped gun.
const PLAIN_METAL := 0.1
const PLAIN_ROUGH := AwWeaponFinish.MAPPED_ROUGH
const PLAIN_SPECULAR := 0.25

static var _toned: Dictionary[int, StandardMaterial3D] = {}


## A darker copy of [param mat]; the copy holds [param mat] so its instance id (the cache key) is never reused.
static func _toned_copy(mat: StandardMaterial3D) -> StandardMaterial3D:
	var copy := mat.duplicate() as StandardMaterial3D
	var kind := AwWeaponFinish.kind_of(copy.resource_name)
	if kind == &"":
		_seat_plain(copy)
		copy.set_meta(&"src", mat)
		return copy
	var metal := kind == AwWeaponFinish.METAL
	copy.albedo_color = copy.albedo_color.darkened(1.0 - (SEAT_TONE_METAL if metal and copy.albedo_texture != null else SEAT_TONE))
	# The view finish reads the name: bare "metal" gets a metallic factor that mirrors the sky, so a red dot housing or a scope tube
	# showed as a pale glossy ice block beside the gun's blued steel. A seated attachment is finished as satin polymer instead.
	if metal:
		copy.resource_name = "polymer"
	copy.set_meta(&"src", mat)
	return copy


## Seats [param copy], a material whose name the finish does not know: no lighter than the guns, never darkened below them, and no bare metal.
# hot-script: once per source material, then cached
static func _seat_plain(copy: StandardMaterial3D) -> void:
	var paint := AwWeaponFinish.mean_paint(copy)
	var kept := clampf(GUN_PAINT / maxf(paint, 0.001), SEAT_TONE, 1.0)
	copy.albedo_color = copy.albedo_color.darkened(1.0 - kept)
	copy.set_meta(&"kept", kept)
	if copy.metallic_texture == null:
		copy.metallic = minf(copy.metallic, PLAIN_METAL)
		copy.roughness = maxf(copy.roughness, PLAIN_ROUGH)
		copy.metallic_specular = minf(copy.metallic_specular, PLAIN_SPECULAR)


## The paint of [param toned] at the full [constant SEAT_TONE]: third person draws its guns darker than first person does, so a
## part that kept its own paint in [method _seat_plain] stood out pale beside them.
# hot-script: one multiply, once per surface when a third-person gun is dressed
static func full_tone(toned: BaseMaterial3D) -> Color:
	return toned.albedo_color.darkened(1.0 - SEAT_TONE / float(toned.get_meta(&"kept", SEAT_TONE)))


## Darkens the opaque surfaces of [param part] to sit with the gun (glass and reticles are left); one copy per source material.
static func tone_to_gun(part: Node3D) -> int:
	var done := 0
	for node in part.get_children():
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(s) as StandardMaterial3D
			if mat == null or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var n := mat.resource_name.to_lower()
			if n.contains("glass") or n.begins_with("lens") or n.begins_with("reticle") or n.begins_with("bore"):
				continue
			var key := mat.get_instance_id()
			if not _toned.has(key):
				_toned[key] = _toned_copy(mat)
			mesh.set_surface_override_material(s, _toned[key])
			done += 1
	return done


## How far along [param forward] a muzzle attachment's mesh ends, in [param weapon]'s space; the one measure client and server share.
static func muzzle_reach_in(weapon: Node3D, part: Node3D, forward: Vector3) -> float:
	return _far_end(_bounds(part, weapon), forward.normalized())


static var _reach_cache: Dictionary = {}


## The muzzle attachment's reach on [param art] for [param fitting], measured once per model and attachment (a server draws nothing).
static func muzzle_reach(art: AwWeaponVisual, fitting: GSWeaponFitting) -> float:
	if art == null or fitting == null or not fitting.mounts().has(GSWeaponAttachment.MOUNT_MUZZLE):
		return 0.0
	return reach_of_part(art, str(AwAttachmentArt.of(fitting.attachment_on(GSWeaponAttachment.MOUNT_MUZZLE)).get("path", "")))


## [method muzzle_reach] for the attachment model at [param path].
# hot-script: one lookup in a cache filled before the match
static func reach_of_part(art: AwWeaponVisual, path: String) -> float:
	if path == "":
		return 0.0
	var key := "%s|%s|%s" % [art.model_path, path, art.model_forward]  # perf-lint: allow string_build the cache's key, one a call as before the split
	if _reach_cache.has(key):
		return _reach_cache[key]
	return _measure_reach(art, path, key, shipped_socket(art.model_path))


## True when [param model_path] is one of this addon's own models. None ships its own `socket_muzzle` (examples/aw_selftest_attach.gd),
## so [constant AwAttachmentSockets.SOCKETS] alone says where the part sits, or that the gun takes none; other models are loaded and asked.
# hot-script: one prefix compare, once a pair
static func shipped_socket(model_path: String) -> bool:
	return model_path.begins_with(AwModelCache.ASSETS_BASE)


## Measures one pair and caches it. [param by_row] stands a bare node in for the gun: only the socket's place counts, and reading
## a gun's file inside a server tick was a hitch of up to a second.
# hot-script: loads and measures a model once a pair, before the match; engine nodes only
static func _measure_reach(art: AwWeaponVisual, path: String, key: String, by_row: bool) -> float:
	var weapon: Node3D
	if by_row:
		weapon = Node3D.new()
		weapon.scene_file_path = art.model_path
	else:
		weapon = AwModelCache.instantiate(art.model_path)
	if weapon == null:
		return 0.0  # not cached: the load may succeed later (asset root set after the first call)
	AwAttachmentSockets.ensure(weapon)
	var socket := weapon.find_child(String(AwAttachmentArt.socket_name(GSWeaponAttachment.MOUNT_MUZZLE)), true, false) as Node3D
	var reach := 0.0
	var settled := socket == null  # a gun with no muzzle mount stays without one; asked again, it loaded the gun every call
	var part := AwModelCache.instantiate(path) if socket != null else null
	if part != null:
		socket.add_child(part)
		reach = muzzle_reach_in(weapon, part, art.model_forward)
		settled = true
	weapon.free()
	if settled:
		_reach_cache[key] = reach
	return reach


## Measures every gun in the art table with every muzzle attachment in [param ids], so no pair is first met inside a tick.
## Returns how many pairs are cached. Guns placed by their own `muzzle_socket` never ask.
# hot-script: runs once, before the match
static func warm_muzzle_reach(ids: Array[StringName]) -> int:
	var cached := 0
	for id in ids:
		var entry := AwAttachmentArt.of(id)
		var held: Variant = entry.get("path", "")  # perf-lint: allow dynamic_call once a part, before the match
		var path := str(held)  # perf-lint: allow string_build once a part, before the match
		if path == "":
			continue
		for art: AwWeaponVisual in AwWeaponArtTable.table().values():
			if art.model_path == "" or art.muzzle_socket.is_finite():
				continue
			var _reach := reach_of_part(art, path)
			cached += int(_reach_cache.has("%s|%s|%s" % [art.model_path, path, art.model_forward]))  # perf-lint: allow string_build once a pair, before the match
	return cached


## Frees what [method apply] added and shows what it hid.
static func clear(state: Dictionary) -> void:
	for node: Node in state.get("parts", []):
		if is_instance_valid(node):
			node.queue_free()
	for node: Node3D in state.get("hidden", []):
		if is_instance_valid(node):
			node.visible = true


static func _glass_of(root: Node) -> MeshInstance3D:
	for child in root.find_children("*_glass", "MeshInstance3D", true, false):
		return child as MeshInstance3D
	return null


## The bounds of [param node]'s meshes in [param space]'s local space, walking the parents' own transforms (no tree needed).
static func _bounds(node: Node, space: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for mesh: MeshInstance3D in meshes:
		var to_space := Transform3D.IDENTITY
		var up: Node = mesh
		while up != null and up != space:
			if up is Node3D:
				to_space = (up as Node3D).transform * to_space
			up = up.get_parent()
		var local := mesh.get_aabb()
		for i in 8:
			var p := to_space * local.get_endpoint(i)
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box


static func _far_end(box: AABB, f: Vector3) -> float:
	var t := -INF
	for i in 8:
		t = maxf(t, box.get_endpoint(i).dot(f))
	return t


static func _near_end(box: AABB, f: Vector3) -> float:
	var t := INF
	for i in 8:
		t = minf(t, box.get_endpoint(i).dot(f))
	return t
