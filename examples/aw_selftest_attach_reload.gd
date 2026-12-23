extends Node

## Every weapon x attachment through every phase of its reload: the part's foot stays on the gun as drawn at that moment, an
## opened feed cover and a taken-out magazine included. The foot is read in slices along the part; a slice is held when gun is
## right under it and no nearer or farther than at rest, so a part that floats, overhangs, is left behind by the piece it was
## bolted to or has that piece swing through it shows as unheld length.
## Run: godot --headless --path . res://examples/aw_selftest_attach_reload.tscn

const FeedCover := preload("res://addons/fc_weapons/view/aw_feed_cover.gd")
const Seat := preload("res://examples/aw_selftest_attach_seat.gd")
const STEP := 1.0 / 60.0
const SECONDS := 3.0
## Which way out of the gun a mount's part stands; the muzzle's and the magazine's parts are held by their bounds (Seat.off_gun).
const OUT := {&"optic": Vector3.UP, &"underbarrel": Vector3.DOWN, &"side": Vector3.RIGHT}
## The grid the foot and the gun are read on (metres); a cell's edge is also a slice's length.
const CELL := 0.004
## Cells of the part this near its innermost point are its foot.
const FOOT_DEEP := 0.004
## Most air between a held slice and the gun, and the deepest gun surface looked at under or in the part.
const GAP_MOST := 0.004
const LOOK := 0.03
## Most a slice's gap may change from the rest pose, either way (a part may be sunk into its gun, but stays as deep).
const DRIFT_MOST := 0.004
## Least share of the foot's length that is held.
const HELD_LEAST := 0.6

var _checks := 0
var _failures := 0
var _phases := 0
var _faces: Dictionary[Mesh, PackedVector3Array] = {}
## This run's part: its foot (cell -> how far it reaches), the box round it the gun is read in, and each gun piece already
## read, by mesh and place, so a phase only reads again what moved.
var _foot: Dictionary[Vector2i, float] = {}
var _area := AABB()
## Each slice's gap to the gun in the rest pose (negative: sunk in); empty until the rest pose is read.
var _rest_gap: Dictionary[int, float] = {}
var _read: Dictionary[String, Dictionary] = {}


func _ready() -> void:
	print("fc-weapons attachments through a reload self-test")
	AwWeaponPose.breathing = false
	AwAttachmentPack.register_art()
	var cat := AwSpawnProvider.attachment_defs()
	var rows := AwSpawnProvider.art_rows()
	var bad := PackedStringArray()
	var moved := PackedStringArray()
	var pairs := 0
	var lids := 0
	for def in AwSpawnProvider.weapon_defs():
		if not rows.has(def.id):
			continue
		var choices := cat.choices_for(def)
		for mount: StringName in choices:
			for id: StringName in choices[mount]:
				pairs += 1
				var fit := GSWeaponFitting.make(def.id)
				fit.fit(mount, id)
				var ran := _run(def.id, rows[def.id], fit, mount)
				lids += int(ran.lid > 30.0)
				if ran.bad != "":
					bad.append("%s/%s %s" % [def.id, id, ran.bad])
				if ran.moved:
					moved.append("%s/%s" % [def.id, id])
	_check("a good many weapon x attachment pairs were reloaded (%d, %d phases)" % [pairs, _phases], pairs > 100 and _phases > pairs * 3)
	_check("a feed cover opened under a fitted part (%d pairs)" % lids, lids > 0)
	_check("every fitted part stays on its gun in every reload phase (%d bad: %s)" % [bad.size(), "; ".join(bad)], bad.is_empty())
	_check("every fitted part is back in its place after the reload (%d bad: %s)" % [moved.size(), "; ".join(moved)], moved.is_empty())
	print("")
	print("%d checks, %d failed" % [_checks, _failures])
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL"))
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", label])


## One reload of [param id] with [param fit] on [param mount]: `bad` names the worst phase (empty when all hold), `lid` is the
## widest the feed cover stood open (degrees), `moved` whether the part ended off its place.
func _run(id: StringName, row: Dictionary, fit: GSWeaponFitting, mount: StringName) -> Dictionary:
	var art := AwWeaponVisual.make(id)
	AwArtDress.apply(art, row)
	var view := AwViewModel.new()
	view.show_arms = false
	add_child(view)
	view.equip(art)
	view.set_fitting(fit)
	for i in 3:
		view.advance(STEP)
	var out := {"bad": "", "lid": 0.0, "moved": false}
	var parts: Array = view._dressed.get("parts", [])
	if parts.is_empty():
		out.bad = "not fitted"
		view.free()
		return out
	var part := parts[0] as Node3D
	var rest := Seat._to(part, view._weapon)
	_read.clear()
	_rest_gap.clear()
	if OUT.has(mount):
		_measure_foot(part, OUT[mount])
	var seen := {"rest": _held(view._weapon, part, mount)}
	view.on_reload_begin(0, 30, 0.0, SECONDS)
	for i in ceili(SECONDS / STEP):
		view.on_reload(i * STEP / SECONDS)
		view.advance(STEP)
		out.lid = maxf(out.lid, FeedCover.opened(view._weapon))
		var seq: RefCounted = view.reload_sequence()
		# A gun without a sequence is read ten times over its reload.
		var phase := String(seq.phase_at(i * STEP / SECONDS)) if seq != null else "part %d" % floori(10.0 * i * STEP / SECONDS)
		if not is_instance_valid(part) or not part.is_visible_in_tree() or i % 4 != 0:
			continue
		seen[phase] = minf(seen.get(phase, INF), _held(view._weapon, part, mount))
	view.on_reload(0.0)
	view.advance(STEP)
	out.moved = not Seat._to(part, view._weapon).is_equal_approx(rest)
	_phases += seen.size() - 1
	var worst := INF
	for phase: String in seen:
		if seen[phase] < HELD_LEAST and seen[phase] < worst:
			worst = seen[phase]
			out.bad = "%s: %d%% of its foot is on the gun" % [phase, roundi(100.0 * worst)]
	view.free()
	return out


## Reads the foot of [param part], standing [param up] out of its socket, into _foot and _area.
func _measure_foot(part: Node3D, up: Vector3) -> void:
	_foot.clear()
	var socket := part.get_parent() as Node3D
	for mesh: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.is_visible_in_tree():
			_lay(_foot, mesh, Seat._to(mesh, socket), -up, AABB())
	var base := -INF
	for cell in _foot:
		base = maxf(base, _foot[cell])
	var first := true
	for cell: Vector2i in _foot.keys():
		if _foot[cell] < base - FOOT_DEEP:
			_foot.erase(cell)
			continue
		var at := _across(up) * (cell.x * CELL) + Vector3(0, 0, cell.y * CELL) - up * base
		_area = AABB(at, Vector3.ZERO) if first else _area.expand(at)
		first = false
	_area = _area.grow(LOOK)


## The share of [param part]'s foot that has gun right under it (1 or 0 by bounds for a mount not in OUT).
func _held(weapon: Node3D, part: Node3D, mount: StringName) -> float:
	if not OUT.has(mount):
		return 1.0 if Seat.off_gun(weapon, part) == "" else 0.0
	var into := Seat._to(part.get_parent() as Node3D, weapon).affine_inverse()
	var pieces: Array[Dictionary] = []
	for mesh: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree() or Seat._fitted(mesh):
			continue
		var xf := into * Seat._to(mesh, weapon)
		if not (xf * mesh.get_aabb()).intersects(_area):
			continue
		var key := "%d %.4v %.3v %.3v" % [mesh.mesh.get_instance_id(), xf.origin, xf.basis.x, xf.basis.y]
		if not _read.has(key):
			var cells: Dictionary[Vector2i, float] = {}
			_lay(cells, mesh, xf, OUT[mount], _area)
			_read[key] = cells
		pieces.append(_read[key])
	var gaps: Dictionary[int, float] = {}
	for cell in _foot:
		var gun := -INF
		for cells in pieces:
			gun = maxf(gun, cells.get(cell, -INF))
		gaps[cell.y] = minf(gaps.get(cell.y, INF), -_foot[cell] - gun)
	if _rest_gap.is_empty():
		_rest_gap = gaps
	var held := 0
	for slice in gaps:
		held += int(gaps[slice] <= GAP_MOST and absf(gaps[slice] - _rest_gap[slice]) <= DRIFT_MOST)
	return float(held) / maxi(gaps.size(), 1)


func _across(up: Vector3) -> Vector3:
	return Vector3.RIGHT if up.x == 0.0 else Vector3.UP


## Writes into [param cells] how far along [param up] the faces of [param mesh] reach over each cell, in the frame [param xf]
## takes them to; faces off [param area] are left out (all are taken when it is empty).
func _lay(cells: Dictionary[Vector2i, float], mesh: MeshInstance3D, xf: Transform3D, up: Vector3, area: AABB) -> void:
	var all := area.size == Vector3.ZERO
	if not all and not (xf * mesh.get_aabb()).intersects(area):
		return
	if not _faces.has(mesh.mesh):
		_faces[mesh.mesh] = mesh.mesh.get_faces()
	var faces := xf * _faces[mesh.mesh]
	var side := _across(up)
	for t in range(0, faces.size() - 2, 3):
		var a := faces[t]
		var b := faces[t + 1]
		var c := faces[t + 2]
		if not all and not AABB(a, Vector3.ZERO).expand(b).expand(c).intersects(area):
			continue
		var steps := clampi(ceili(maxf(maxf(a.distance_to(b), a.distance_to(c)), b.distance_to(c)) / (CELL * 0.75)), 1, 96)
		for i in steps + 1:
			for j in steps + 1 - i:
				var p := a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps)
				if not all and not area.has_point(p):
					continue
				var cell := Vector2i(roundi(p.dot(side) / CELL), roundi(p.z / CELL))
				cells[cell] = maxf(cells.get(cell, -INF), p.dot(up))
