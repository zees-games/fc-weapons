extends RefCounted
## The reloads of a gun with several bores: `rear_tube` (a cluster of tubes, one rocket pushed into the back of each) and `cylinder` (a drum
## that turns each chamber to one gate, where its case comes out and its grenade goes in). Composes an aw_reload_sequence.gd.
## Gun metres, turned into Aim space by the anchors' `to_aim`. `bores`: each tube's mouth [x, y, z]; `drum`: turning node and axis [x, y].

## A palm's place up the round (metres of the part) while it is carried, and at the end of the push, when only its tail is outside.
const ReloadNative := preload("aw_reload_native.gd")
const HOLD_ROCKET := Vector2(0.10, -0.01)
## A grenade is held by its base: a palm further up it covered all but a sliver of it.
const HOLD_GRENADE := Vector2.ZERO
const ROCKET_LONG := 0.433
const GRENADE_LONG := 0.10
## A round lines up with its bore this far behind it (metres): the cluster has a frame behind its tubes the nose must be clear of.
const CLEAR_ROCKET := 0.155
const CLEAR_GRENADE := 0.02
## Where a round is held up before it lines up, from there (metres): to the support side and under.
const PRESENT := Vector3(-0.09, -0.08, 0.03)
## A grenade is shown above the hand that brings it: below the line-up, the forearm stands between it and the eye.
const PRESENT_GRENADE := Vector3(-0.09, 0.07, 0.0)
## The parts of one round's share: fetched, shown, lined up, still, slid in, let go.
const SHARES: Array[float] = [0.34, 0.20, 0.10, 0.05, 0.21, 0.10]
## A carried grenade stands nose up out of the fingers, leaning in, and turns to the bore as it arrives: end on, the hand
## covered the whole of it.
const CARRIED := Vector3(-20.0, 0.0, -35.0)
const NOSE_FIRST := Vector3(-90.0, 0.0, 0.0)
const STEP := 60.0
## A cluster tube's bore radius, and how far past its mouth the dark disc of an empty one lies (metres; negative is inside).
const TUBE_BORE := 0.0305
const BORE_LIFT := -0.0015


static func rear_tube(seq: RefCounted, count: int, left: int) -> void:
	var row: Dictionary = seq._spec
	seq._add(&"turn", 0.08, &"rear", &"fore")
	for i in count:
		var mouth := _mouth(seq, row, left + i, &"rear")
		_round(seq, i, 0.76 / count, &"rear", mouth, TUBE_BORE, Vector2.ZERO)
	seq._add(&"seat", 0.03, &"rear", &"rear")
	# The hand stays on the last tail through the seat, so the round does not swing as the hand turns for home.
	seq.phases.back().left = seq.phases[-2].left
	seq._add(&"return", 0.09, &"settle", &"fore")
	seq._add(&"rest", 0.04, &"rest", &"fore")
	# A row with a `drum` hinges its breech: open as the gun comes round, shut on the way home.
	if row.has("drum"):
		var swing := float((row.drum as Dictionary).get("swing", 90.0))
		seq.drum_keys = [[seq._t0(&"turn"), 0.0], [seq._t1(&"turn"), swing], [seq._t0(&"return"), swing], [seq._t1(&"return"), 0.0]]


static func cylinder(seq: RefCounted, eject: int, count: int) -> void:
	var row: Dictionary = seq._spec
	var gate := _mouth(seq, row, 0, &"cylinder")
	seq._add(&"open", 0.09, &"swing", &"cylinder", _aim(seq).basis * Vector3(-0.07, -0.10, 0.06))
	seq._add(&"eject", 0.03 + 0.022 * eject, &"swing", &"cylinder", _aim(seq).basis * Vector3(-0.07, -0.12, 0.08))
	_cases(seq, eject, gate)
	for i in count:
		# The last chamber emptied stands at the gate: it is filled first and the drum turns back one step a round, to where it began.
		var chamber := count - 1 - i
		_round(seq, i, 0.72 / count, &"swing", gate, 0.0205, Vector2(chamber, eject))
		if i > 0:
			seq.drum_keys.append([seq._t0(StringName("fetch_%d" % i)), STEP * (chamber + 1)])  # perf-lint: allow all once per reload compose
		seq.drum_keys.append([seq._mid(StringName("fetch_%d" % i)), STEP * chamber])  # perf-lint: allow all once per reload compose
	seq._add(&"close", 0.06, &"cant", &"cylinder", _aim(seq).basis * Vector3(-0.07, -0.08, 0.04))
	seq._add(&"return", 0.07, &"settle", &"fore")
	seq._add(&"rest", 0.03, &"rest", &"fore")


## One round's phases and its part: carried nose first from out of the picture, lined up behind [param mouth], slid in along the
## bore by the palm at its tail, and let go there. [param chamber] is (its chamber, cases thrown out) on a drum.
static func _round(seq: RefCounted, i: int, share: float, pose: StringName, mouth: Vector3, bore: float, chamber: Vector2) -> void:
	var rocket: bool = seq.style == &"rear_tube"
	var aim := _aim(seq)
	var scale := aim.basis.get_scale().x
	var size: float = seq.prop_scale / scale
	var ahead := (aim.basis * Vector3.FORWARD).normalized()
	var hold := HOLD_ROCKET if rocket else HOLD_GRENADE
	# A rocket is carried in the fist, a grenade in the fingers over it.
	var lift: Vector3 = -seq.CARRY if rocket else Vector3.ZERO
	var held: Vector3 = lift - ahead * hold.x * seq.prop_scale
	var pushed: Vector3 = lift - ahead * hold.y * seq.prop_scale
	var clear := mouth + Vector3(0.0, 0.0, (float(seq._spec.get("round_length", ROCKET_LONG)) if rocket else GRENADE_LONG) * size + (CLEAR_ROCKET if rocket else CLEAR_GRENADE))
	var lined: Vector3 = aim * clear - seq.CARRY - held
	var home: Vector3 = aim * mouth - seq.CARRY - pushed
	seq._add(StringName("fetch_%d" % i), share * SHARES[0], pose, &"pouch" if rocket else &"pouch_low")  # perf-lint: allow all once per reload compose
	_at(seq, StringName("present_%d" % i), share * SHARES[1], pose, lined + aim.basis * (PRESENT if rocket else PRESENT_GRENADE))  # perf-lint: allow all once per reload compose
	_at(seq, StringName("align_%d" % i), share * SHARES[2], pose, lined)  # perf-lint: allow all once per reload compose
	_at(seq, StringName("bore_%d" % i), share * SHARES[3], pose, lined)  # perf-lint: allow all once per reload compose
	_at(seq, StringName("load_%d" % i), share * SHARES[4], pose, home)  # perf-lint: allow all once per reload compose
	_at(seq, StringName("push_%d" % i), share * SHARES[5], pose, home)  # perf-lint: allow all once per reload compose
	var fetched: float = seq._t1(StringName("fetch_%d" % i))  # perf-lint: allow all once per reload compose
	var still: float = seq._t1(StringName("bore_%d" % i))  # perf-lint: allow all once per reload compose
	var loaded: float = seq._t1(StringName("load_%d" % i))  # perf-lint: allow all once per reload compose
	var let_go: float = seq._t1(StringName("push_%d" % i))  # perf-lint: allow all once per reload compose
	var carried: Vector3 = NOSE_FIRST if rocket else CARRIED
	var presented: float = seq._t1(StringName("present_%d" % i))  # perf-lint: allow all once per reload compose
	# Nose first before it nears the gun: turned on the way in, a tilted round's tail goes through the metal.
	var turning := lerpf(fetched, presented, 0.5)
	seq.props.append({"part": StringName(str(seq._spec.get("round", "rocket" if rocket else "grenade"))), "segments": [
		[fetched, turning, "hand", held, 0, carried, carried],
		[turning, presented, "hand", held, 0, carried, NOSE_FIRST],
		[presented, still, "hand", held, 0, NOSE_FIRST, NOSE_FIRST],
		[still, loaded, "hand", held, 0, NOSE_FIRST, NOSE_FIRST, pushed],
		[loaded, let_go, "at", aim * mouth, 0, NOSE_FIRST, NOSE_FIRST]]})
	# The empty bore, dark, just inside its mouth: the model's own face there is a loaded one.
	var opened: float = 0.0 if rocket else _case_out(seq, int(chamber.x), int(chamber.y))
	seq.props.append({"part": &"open_bore", "size": bore / seq.ReloadParts.OPEN_BORE / size, "segments": [
		[opened, let_go, "drum", mouth + Vector3(0.0, 0.0, BORE_LIFT if rocket else -0.0045), int(chamber.x), NOSE_FIRST, NOSE_FIRST]]})


## The spent cases: the drum brings each to the gate, and it slides out along its chamber and falls.
static func _cases(seq: RefCounted, eject: int, gate: Vector3) -> void:
	var aim := _aim(seq)
	var part := StringName(str(seq._spec.get("case", "grenade_case")))
	var each: float = seq._phase(&"eject").w / maxf(eject, 1.0)
	for k in eject:
		var out: float = seq._t0(&"eject") + each * (k + 0.5)
		if k > 0:
			seq.drum_keys.append([out - each * 0.5, STEP * (k - 1)])
		seq.drum_keys.append([out, STEP * k])
		var clear := aim * (gate + Vector3(-0.02, 0.0, 0.06))
		seq.props.append({"part": part, "segments": [
			[out, out + each * 0.5, "line", aim * gate, 0, NOSE_FIRST, NOSE_FIRST, clear],
			[out + each * 0.5, out + each * 0.5 + 0.10, "fall", clear, 0, NOSE_FIRST, NOSE_FIRST]]})


## When chamber [param k]'s case leaves it, in the sequence's weights; the start for a chamber that had none to throw.
static func _case_out(seq: RefCounted, k: int, eject: int) -> float:
	return seq._t0(&"eject") + seq._phase(&"eject").w / maxf(eject, 1.0) * (k + 0.5) if k < eject else 0.0


static func _at(seq: RefCounted, name: StringName, weight: float, pose: StringName, left: Vector3) -> void:
	seq._add(name, weight, pose, &"fore")
	seq.phases.back().left = left


static func _aim(seq: RefCounted) -> Transform3D:
	return seq._anchors.get(&"to_aim", Transform3D.IDENTITY)


## Bore [param i]'s mouth in the gun's own metres: the row's `bores`, else the one anchor [param anchor].
static func _mouth(seq: RefCounted, row: Dictionary, i: int, anchor: StringName) -> Vector3:
	var bores: Array = row.get("bores", [])  # perf-lint: allow untyped_array a row of the art table
	if bores.is_empty():
		return _aim(seq).affine_inverse() * (seq._anchors[anchor] as Vector3)
	var at: Array = bores[i % bores.size()]  # perf-lint: allow untyped_array a row of the art table
	return Vector3(float(at[0]), float(at[1]), float(at[2]))


## How far the drum has turned at [param f], in degrees.
static func drum_angle(seq: RefCounted, f: float) -> float:
	var reload := seq as ReloadNative
	var known := reload.answer(f) if reload != null else PackedFloat64Array()
	if not known.is_empty():
		return known[ReloadNative.DRUM]
	var keys: Array = seq.drum_keys  # perf-lint: allow untyped_array key rows mix time and angle
	var at := 0.0
	var from := 0.0
	for k: Array in keys:
		if f < float(k[0]):
			return lerpf(at, float(k[1]), smoothstep(from, float(k[0]), f))
		from = float(k[0])
		at = float(k[1])
	return 0.0 if f >= 1.0 else at


## A point [param at] of the gun, on chamber [param k] as the drum stands at [param f], in Aim space (the point itself without a drum).
static func on_drum(seq: RefCounted, at: Vector3, k: int, f: float) -> Vector3:
	var drum: Dictionary = seq._spec.get("drum", {})
	if drum.has("axis"):
		var pivot := Vector3(float(drum.axis[0]), float(drum.axis[1]), at.z)
		at = pivot + Basis(Vector3.BACK, deg_to_rad(drum_angle(seq, f) - STEP * k)) * (at - pivot)
	return _aim(seq) * at


## Turns [param node], at rest [param rest] in the gun, [param degrees] as the row's [param drum] says: about `axis` [x, y] along the
## bore, or for barrels that break open about `hinge` [y, z] across the gun, muzzle up.
static func turn(node: Node3D, rest: Transform3D, drum: Dictionary, degrees: float) -> void:
	var breaks := drum.has("hinge")
	var line: Array = drum.hinge if breaks else drum.axis
	var pivot := Vector3(0.0, float(line[0]), float(line[1])) if breaks else Vector3(float(line[0]), float(line[1]), 0.0)
	var spin := Basis(Vector3.RIGHT if breaks else Vector3.BACK, deg_to_rad(degrees))
	node.transform = Transform3D(spin, pivot - spin * pivot) * rest
