extends RefCounted

## Scope lens section: neither lens (the 3D glass, the HUD's) shows its picture before that picture has been rendered, nor
## reallocates it during a raise, and an optic looked through has nothing solid behind its glass, hip or aimed.
## Headless builds no lens, so the glass is put together here and the drawn-frame count is the test's own.

const Glass := preload("res://addons/fc_weapons/view/aw_scope_glass.gd")
## The share of the glass's half size the rays cover (the holo's rear posts frame its outer sixth, by design), and rays each way.
const WINDOW := 0.8
const RAYS := 9

var suite: Node
var _frame := 100


## The overlay with a lens headless too.
class LiveLens:
	extends AwScopeOverlay

	@warning_ignore("native_method_override")
	@warning_ignore("native_method_override")
	func lens_active() -> bool:
		return mode == 1 and fraction > 0.0 and is_instance_valid(_source)


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	Glass.test_frame = _frame
	_run_glass()
	_run_overlay()
	Glass.test_frame = -1
	_run_optics()


func _run_glass() -> void:
	suite._begin("scope glass: the picture shows only once it has been drawn, at one size a raise")
	var screen := SubViewport.new()
	screen.size = Vector2i(1920, 1080)
	suite.add_child(screen)
	var main := Camera3D.new()
	main.fov = 75.0
	screen.add_child(main)
	main.make_current()
	var root := Node3D.new()
	root.set_meta(&"radius", 0.018)
	var port := SubViewport.new()
	port.name = "Port"
	port.size = Vector2i.ONE * Glass.RESOLUTION
	root.add_child(port)
	var lens := Camera3D.new()
	lens.name = "Lens"
	port.add_child(lens)
	var disc := MeshInstance3D.new()
	disc.name = "Disc"
	root.add_child(disc)
	var baked := Node3D.new()
	root.add_child(baked)
	root.set_meta(&"baked", [baked])
	main.add_child(root)

	# The target keeps its picture from one raise to the next; only a new size or a release takes it away.
	var last := Vector2i.ZERO
	var drawn := false
	for raise in 3:
		if raise == 2:
			Glass.release(root)
			last = port.size
			drawn = false
		var early := 0
		var shown := 0
		var both := 0
		var opaque := 0
		var sizes := {}
		# Up from the hip and down again; the ocular comes to the eye, so the lens grows on screen.
		for step in 41:
			var aim := 1.0 - absf(step - 20.0) / 20.0
			root.position = Vector3(0.0, 0.0, lerpf(-0.5, -0.08, aim))
			Glass.update(root, main, 0.25, true, aim)
			if port.size != last:
				drawn = false
			last = port.size
			if disc.visible:
				shown += 1
				early += 0 if drawn else 1
			both += 1 if disc.visible == baked.visible else 0
			opaque += 1 if Glass.live_at(aim) and baked.visible else 0
			drawn = drawn or port.render_target_update_mode == SubViewport.UPDATE_ONCE
			if Glass.live_at(aim):
				sizes[port.size.x] = true
			_step()
		suite._check("raise %d: no frame shows an undrawn picture (%d of %d shown)" % [raise + 1, early, shown], early == 0 and shown >= 20)
		suite._check("raise %d: the picture keeps one size %s, and the baked lens stands in for it" % [raise + 1, sizes.keys()], sizes.size() == 1 and both == 0)
		suite._check("raise %d: no raised frame looks at the opaque baked lens (%d)" % [raise + 1, opaque], opaque == 0)
	# A slow frame takes the aim from the hip to full in one step, and a window grown since the last aim needs a larger picture.
	Glass.update(root, main, 0.25, true, 0.0)
	_step()
	root.position = Vector3(0.0, 0.0, -0.08)
	Glass.update(root, main, 0.25, true, 1.0)
	suite._check("hip to full aim in one frame: the glass is live, not the baked lens", disc.visible and not baked.visible)
	_step()
	root.position = Vector3(0.0, 0.0, -0.03)
	Glass.update(root, main, 0.25, true, 1.0)
	suite._check("a lens grown while aimed keeps its picture", disc.visible and not baked.visible)
	var held := 0
	Glass.shown_through(root, true, true, 0.9)
	for step in 6:
		_step()
		held += 1 if Glass.shown_through(root, true, true, 1.0) else 0
	suite._check("the glass stays under the HUD's lens until that is drawn, then leaves (%d frames)" % held, held == 2 and not Glass.shown_through(root, false, true, 0.9))
	screen.free()
	suite._end()


func _step() -> void:
	_frame += 1
	Glass.test_frame = _frame


func _run_overlay() -> void:
	suite._begin("scope overlay: the lens picture shows only once it has been drawn, at one size a raise")
	var screen := SubViewport.new()
	screen.size = Vector2i(1920, 1080)
	suite.add_child(screen)
	var main := Camera3D.new()
	screen.add_child(main)
	var overlay := LiveLens.new()
	screen.add_child(overlay)
	overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	overlay.size = Vector2(1920, 1080)
	overlay.bind_camera(main)
	var early := 0
	var shown := 0
	var sizes := {}
	var last := Vector2i.ZERO
	var drawn := false
	var blank := 0
	for step in 42:
		var up := maxf(0.0, 1.0 - absf(step % 21 - 10.0) / 10.0)
		overlay.fraction = up
		overlay._lens.call(&"sync", overlay)
		if up > 0.0:
			sizes[overlay._port.size.x] = true
			if overlay._port.size != last:
				drawn = false
			last = overlay._port.size
			if overlay.lens_picture() != null:
				shown += 1
				early += 0 if drawn else 1
			else:
				blank += 1
		drawn = drawn or up > 0.0
		_step()
	suite._check("no frame shows an undrawn picture (%d of %d shown)" % [early, shown], early == 0 and shown >= 30)
	suite._check("only the first raise ever waits for its picture, one frame (%d)" % blank, blank == 1)
	suite._check("the picture keeps one size through two raises %s" % [sizes.keys()], sizes.size() == 1 and sizes.has(int(1080 * overlay.lens_circle)))
	screen.free()
	suite._end()


func _run_optics() -> void:
	suite._begin("optics: nothing solid behind the glass an optic is looked through")
	var seen := 0
	for id: StringName in AwAttachmentPack.ROWS:
		if (AwAttachmentPack.ROWS[id] as Dictionary).get("aim", &"") != &"glass":
			continue
		var model := (load(AwAttachmentPack.art_path(id)) as PackedScene).instantiate() as Node3D
		suite.add_child(model)
		var blocked := blocked_rays(model)
		seen += 1
		suite._check("%s: every ray down its window is clear (%d of %d blocked) %s" % [id, blocked[0], blocked[1], blocked[2]], blocked[0] == 0 and blocked[1] > 40)
		model.free()
	suite._check("the optics with a glass were looked through (%d)" % seen, seen >= 3)
	suite._end()


## [blocked, cast, names of the parts in the way] for rays along Z through [param model]'s `*_glass`, past all but glass and reticle.
static func blocked_rays(model: Node3D) -> Array:
	var box := AABB()
	var solid: Array[MeshInstance3D] = []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var named := String(mesh.name)
		if named.ends_with("_glass"):
			box = mesh.global_transform * mesh.get_aabb()
		elif not named.begins_with("reticle"):
			solid.append(mesh)
	var rays := PackedVector2Array()
	for i in RAYS * RAYS:
		var at := Vector2(i % RAYS, floori(i / float(RAYS))) / (RAYS - 1.0) * 2.0 - Vector2.ONE
		if at.length() <= 1.0:
			rays.append(Vector2(box.get_center().x, box.get_center().y) + at * WINDOW * 0.5 * Vector2(box.size.x, box.size.y))
	var hit := {}
	var names := {}
	for mesh in solid:
		var faces := mesh.mesh.get_faces()
		for t in range(0, faces.size(), 3):
			var a := mesh.global_transform * faces[t]
			var b := mesh.global_transform * faces[t + 1]
			var c := mesh.global_transform * faces[t + 2]
			# A triangle with no area seen down the sight covers nothing, and Geometry2D calls every point inside one.
			if absf((Vector2(b.x, b.y) - Vector2(a.x, a.y)).cross(Vector2(c.x, c.y) - Vector2(a.x, a.y))) < 1e-12:
				continue
			for r in rays.size():
				if Geometry2D.point_is_inside_triangle(rays[r], Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(c.x, c.y)):
					hit[r] = true
					names[String(mesh.name)] = true
	return [hit.size(), rays.size(), " ".join(PackedStringArray(names.keys()))]
