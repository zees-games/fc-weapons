extends RefCounted

## The suite's sleeve cloth section: the rigged sleeve carries a drawn weave (a real range of tones, ripstop threads,
## no source-pack art), not a flat colour with a near-white noise on it, and the glove keeps its soft tone.
## Reports through the suite's `_begin`, `_check` and `_end`.

const Cloth := preload("res://addons/fc_weapons/view/aw_sleeve_cloth.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("sleeve cloth: the sleeve is woven, not a flat colour")
	var lo := 1.0
	var hi := 0.0
	var total := 0.0
	for y in Cloth.SIDE:
		for x in Cloth.SIDE:
			var t := Cloth.tone(x, y)
			lo = minf(lo, t)
			hi = maxf(hi, t)
			total += t
	var mean := total / float(Cloth.SIDE * Cloth.SIDE)
	suite._check("the weave spans a real range of tones (%.2f to %.2f; the old noise was 0.82 to 1)" % [lo, hi], hi - lo >= 0.4)
	suite._check("it stays dark enough to wear the sleeve colour (mean %.2f)" % mean, mean >= 0.6 and mean <= 0.9)
	var texture := Cloth.texture()
	suite._check("the texture is built once and is the weave's size", texture != null and texture.get_width() == Cloth.SIDE and Cloth.texture() == texture)
	var arm := AwRiggedArm.new()
	var sleeve := arm._material(Color.DIM_GRAY, 0.95, 0, 28.0, texture)
	var glove := arm._material(Color.BLACK, 0.8, 0, 28.0)
	suite._check("the sleeve wears the weave and the glove its soft tone", sleeve.albedo_texture == texture and glove.albedo_texture != texture and glove.albedo_texture != null)
	suite._check("the sleeve's cloth is laid triplanar (the mesh has no UVs)", sleeve.uv1_triplanar)
	arm.free()
	suite._end()
