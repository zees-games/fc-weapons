extends RefCounted

## Scoped aim shades the world outside the lens (else a small disc on an open screen). Reports through the
## suite's `_begin`, `_check` and `_end`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("scope shade: the world outside the lens is darkened to the screen's corners")
	var screen := Vector2(1600, 900)
	var centre := screen * 0.5
	var overlay := AwScopeOverlay.new()
	var shade := overlay.shade
	overlay.free()
	var flat := AwScopeOverlay.shade_mesh(centre, 200.0, 1.0, screen, shade)
	var body := AwScopeOverlay.shade_mesh(centre, 200.0, AwScopeOverlay.BODY_SHADE_REACH, screen, shade)
	suite._check("the shade is on by default and dark enough to read (%.2f)" % shade, shade >= 0.5)
	suite._check("flat lens: full shade from the rim out", _alpha_at(flat, centre + Vector2(203, 1)) > shade - 0.01 and _alpha_at(flat, centre + Vector2(150, 0)) == 0.0)
	suite._check("flat and body: the screen's corner is shaded", _alpha_at(flat, Vector2(1, 1)) > shade - 0.01 and _alpha_at(body, Vector2(1599, 899)) > shade - 0.01)
	suite._check("body: the shade ramps in past the lens, leaving the housing readable", _alpha_at(body, centre + Vector2(210, 1)) < shade * 0.2)
	suite._end()
	preload("aw_selftest_scope_reticle.gd").new(suite).run()
	preload("aw_selftest_scope_lens.gd").new(suite).run()


## The shade's alpha at [param at]: the mesh's colours interpolated in the triangle that holds it, 0 outside.
func _alpha_at(mesh: Dictionary, at: Vector2) -> float:
	var points: PackedVector2Array = mesh["points"]
	var colors: PackedColorArray = mesh["colors"]
	var indices: PackedInt32Array = mesh["indices"]
	for t in range(0, indices.size(), 3):
		var a := points[indices[t]]
		var b := points[indices[t + 1]]
		var c := points[indices[t + 2]]
		var area := (b - a).cross(c - a)
		if is_zero_approx(area):
			continue
		var v := (at - a).cross(c - a) / area
		var w := (b - a).cross(at - a) / area
		if v >= 0.0 and w >= 0.0 and v + w <= 1.0:
			return colors[indices[t]].a * (1.0 - v - w) + colors[indices[t + 1]].a * v + colors[indices[t + 2]].a * w
	return 0.0
