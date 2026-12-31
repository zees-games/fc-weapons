extends RefCounted

## Scope reticle section: the cross reads on a dark target and on a bright one, in the flat overlay and in the lens glass;
## and no scope or optic puts its gun against the eye at full aim, or shows its own tube through the picture on the move.
## Reports through the suite's `_check`.

const Glass := preload("res://addons/fc_weapons/view/aw_scope_glass.gd")
## The real-match arms gate's limit, metres, and the grid of view rays it casts.
const NEAR_M := 0.08
const GRID := Vector2i(32, 18)

var suite: Node


## The overlay with its reticle passes noted instead of drawn.
class PassLog:
	extends AwScopeOverlay

	var passes: Array[Array] = []

	func _draw_reticle_pass(centre: Vector2, _radius: float, _unit: float, colour: Color) -> void:
		passes.append([centre, colour])


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("scope reticle: a pale edge round the dark cross, overlay and glass")
	var overlay := PassLog.new()
	GSSimScopeLens.draw_reticle(overlay, Vector2.ZERO, 100.0, 1.0)
	var last: Array = overlay.passes[-1]
	suite._check("overlay: the dark reticle is drawn last, in place", (last[0] as Vector2) == Vector2.ZERO and (last[1] as Color).get_luminance() < 0.2)
	var pale := 0
	for step: Array in overlay.passes:
		if (step[0] as Vector2).length() >= 1.0 and (step[1] as Color).get_luminance() > 0.7 and (step[1] as Color).a >= 0.3:
			pale += 1
	suite._check("overlay: a pale edge on all four sides of every line (%d)" % pale, pale == 4)
	overlay.free()
	suite._check("glass: the shader draws the pale edge under the dark cross", Glass.SHADER.find("reticle_halo.rgb") >= 0 and Glass.SHADER.find("reticle_halo.rgb") < Glass.SHADER.find("col, reticle_colour.rgb"))
	suite._end()
	_run_eye()


func _run_eye() -> void:
	suite._begin("scope eye distance: no scope or optic draws its gun against the eye at full aim")
	var port := SubViewport.new()
	port.size = Vector2i(1280, 720)
	suite.add_child(port)
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.05
	port.add_child(camera)
	var cat := AwSpawnProvider.attachment_defs()
	var rows := AwSpawnProvider.art_rows()
	var close := PackedStringArray()
	var scoped := 0
	var pairs := 0
	var solid := PackedStringArray()
	var ghosted := PackedStringArray()
	var overlay := AwScopeOverlay.new()
	port.add_child(overlay)
	overlay.bind_camera(camera)
	for def in AwSpawnProvider.weapon_defs():
		if not rows.has(def.id):
			continue
		# The bare gun first (the built-in scopes), then every optic it takes.
		var optics: Array = [&""]
		optics.append_array(cat.choices_for(def).get(GSWeaponAttachment.MOUNT_OPTIC, []))
		for optic: StringName in optics:
			var view := AwViewModel.new()
			view.show_arms = false
			view.scope_body = true
			view.scope_mode = AwViewModel.SCOPE_LENS
			camera.add_child(view)
			var art := AwWeaponVisual.make(def.id)
			AwArtDress.apply(art, rows[def.id])
			view.equip(art)
			if optic != &"":
				var fit := GSWeaponFitting.make(def.id)
				fit.fit(GSWeaponAttachment.MOUNT_OPTIC, optic)
				view.set_fitting(fit)
			if optic != &"" or view.has_scope():
				view.aim(true)
				for _i in 60:
					view.advance(0.02)
				pairs += 1
				scoped += 1 if view.has_scope() else 0
				var rays := near_rays(view, camera)
				if rays > 0:
					close.append("%s/%s: %d rays" % [def.id, optic, rays])
				view.drive(Vector2.ZERO, 6.0, true)
				view.advance(0.02)
				if view.scope_body_active():
					overlay.follow(view)
					var seen := overlay._shown()
					if view.scope_clear() > 0.4 and seen > 0.99:
						solid.append("%s/%s" % [def.id, optic])
					else:
						ghosted.append("%s/%s: %.2f" % [def.id, optic, seen])
			view.free()
	port.free()
	suite._check("scoped and optic guns were aimed (%d, %d scoped)" % [pairs, scoped], pairs >= 30 and scoped >= 3)
	suite._check("nothing drawn within %.2f m of the eye (%d bad) %s" % [NEAR_M, close.size(), " ".join(close)], close.is_empty())
	suite._check("on the run the picture stays solid over the scope's own tube (%d solid, %d not) %s" % [solid.size(), ghosted.size(), " ".join(ghosted)], ghosted.is_empty() and solid.size() >= 3)
	suite._end()


## How many of the GRID view rays hit a triangle of [param view]'s rigid meshes closer than NEAR_M to the eye.
static func near_rays(view: Node, camera: Camera3D) -> int:
	var to_eye := camera.global_transform.affine_inverse()
	var cell := Vector2(camera.get_viewport().get_visible_rect().size) / Vector2(GRID)
	var rays := PackedVector3Array()
	for i in GRID.x * GRID.y:
		rays.append(to_eye.basis * camera.project_ray_normal((Vector2(i % GRID.x, floori(i / float(GRID.x))) + Vector2(0.5, 0.5)) * cell))
	var hit := {}
	for node in view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.skin != null or not mi.is_visible_in_tree():
			continue
		var faces := mi.mesh.get_faces()
		var at := to_eye * mi.global_transform
		for t in range(0, faces.size() - 2, 3):
			var a := at * faces[t]
			var b := at * faces[t + 1]
			var c := at * faces[t + 2]
			# The camera looks down -Z: skip what is all beyond the limit or all behind the eye.
			if -maxf(a.z, maxf(b.z, c.z)) >= NEAR_M or minf(a.z, minf(b.z, c.z)) >= 0.0:
				continue
			for i in rays.size():
				if not hit.has(i):
					var at_ray: Variant = Geometry3D.ray_intersects_triangle(Vector3.ZERO, rays[i], a, b, c)
					if at_ray != null and -(at_ray as Vector3).z < NEAR_M:
						hit[i] = true
	return hit.size()
