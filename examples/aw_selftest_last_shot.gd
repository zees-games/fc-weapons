extends RefCounted

## A gun whose row has a `last_shot`: the round that empties it throws the magazine node clear, locks the bolt back and plays
## the row's cue once; a reload brings a fresh magazine without taking an old one out and lets the bolt home; a gun drawn
## empty stands open without throwing anything, and one put away empty comes back whole for a full count. Reports through
## the suite's `_begin`, `_check` and `_end`.

const SECTION := "a gun's last round throws its clip and holds the bolt open"
const Role := &"carbine"

var suite: Node
var _thrown := 0
var _thrown_empty := false
var _heard: Array[StringName] = []


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin(SECTION)
	for native: bool in [false, true]:
		_run_gun(native)
	_throws_a_part()
	suite._end()


func _count_part(part: Node3D, _velocity: Vector3, _spin: Vector3) -> void:
	_thrown += 1
	var rounds := part.find_child("rounds", true, false) as Node3D
	_thrown_empty = rounds != null and not rounds.visible


func _hear(cue: StringName, _db: float) -> void:
	_heard.append(cue)


func _art(last_shot: Dictionary) -> AwWeaponVisual:
	var row: Dictionary = AwWeaponArt.weapon_rows("")[Role].duplicate(true)
	row["last_shot"] = last_shot
	var art := AwWeaponVisual.make(Role)
	AwArtDress.apply(art, row)
	return art


func _run_gun(native: bool) -> void:
	var how := "native" if native else "script"
	var was := AwViewModel.cycle_native_enabled
	AwViewModel.cycle_native_enabled = native
	_thrown = 0
	_heard.clear()
	var view := AwViewModel.new()
	view.show_arms = false
	suite.add_child(view)
	view.part_thrown.connect(_count_part)
	view.cycle_cue.connect(_hear)
	var art := _art({"eject": true, "hold_open": true, "cue": "last_shot", "rounds": "rounds"})
	view.equip(art)
	var mag := view.weapon_node().find_child(String(art.hide_during_reload), true, false) as Node3D
	var bolt := view.weapon_node().find_child(String(art.cycle_node), true, false) as Node3D
	suite._check("%s: the gun has its own magazine and bolt" % how, mag != null and bolt != null)
	if mag == null or bolt == null:
		view.free()
		AwViewModel.cycle_native_enabled = was
		return
	var rounds := Node3D.new()
	rounds.name = "rounds"
	mag.add_child(rounds)
	var home := bolt.position
	view.on_reload(0.0, 0.0, 2)
	view.on_reload(0.0, 0.0, 1)
	suite._check("%s: with a round left nothing leaves" % how, mag.visible and _thrown == 0 and bolt.position.is_equal_approx(home))
	view.on_reload(0.0, 0.0, 0)
	_step(view, 60)
	var open := bolt.position.distance_to(home)
	suite._check("%s: the last round throws the magazine once, with its cue" % how, _thrown == 1 and not mag.visible and _heard.count(&"last_shot") == 1)
	suite._check("%s: it is thrown without its rounds, which the next one has" % how, _thrown_empty and rounds.visible)
	suite._check("%s: the bolt stays open (%.3f of %.3f m)" % [how, open, art.bolt_travel], is_equal_approx(open, art.bolt_travel))
	view.on_reload_begin(0, 8, 0.0, 2.0)
	var shut_early := false
	var seated := view._seq.seated_at()
	suite._check("%s: the reload brings a clip and takes none out" % how, view._seq.mag_gone and not view._seq.dropped and not view._seq.charged)
	for i in 100:
		var f := float(i + 1) / 101.0
		view.on_reload(f, 0.0, 0)
		view.advance(1.0 / 60.0)
		shut_early = shut_early or ((f < seated - 0.02 or view._seq.own_magazine_out(f)) and bolt.position.distance_to(home) < open * 0.98)
	suite._check("%s: the bolt runs home only once the clip is seated" % how, not shut_early and bolt.position.distance_to(home) < 0.002)
	view.on_reload(0.0, 0.0, 8)
	_step(view, 5)
	suite._check("%s: reloaded, the gun is whole" % how, mag.visible and _thrown == 1 and bolt.position.distance_to(home) < 0.002)
	# Cancelled: still empty, still open.
	view.on_reload(0.0, 0.0, 0)
	view.on_reload_begin(0, 8, 0.0, 2.0)
	view.on_reload(0.3, 0.0, 0)
	view.on_reload(0.0, 0.0, 0)
	_step(view, 5)
	suite._check("%s: a cancelled reload leaves it open and empty" % how, not mag.visible and is_equal_approx(bolt.position.distance_to(home), open))
	# Put away empty, drawn empty: open, and nothing flies.
	_thrown = 0
	view.equip(_art({}))
	view.equip(art)
	mag = view.weapon_node().find_child(String(art.hide_during_reload), true, false) as Node3D
	bolt = view.weapon_node().find_child(String(art.cycle_node), true, false) as Node3D
	var whole := mag.visible and bolt.position.distance_to(home) < 0.002
	view.on_reload(0.0, 0.0, 0)
	suite._check("%s: drawn empty it stands open without throwing" % how, whole and _thrown == 0 and not mag.visible)
	view.free()
	AwViewModel.cycle_native_enabled = was


func _step(view: AwViewModel, frames: int) -> void:
	for _i in frames:
		view.advance(1.0 / 60.0)


## The thrown copy flies, spins and is freed, never pooled as a case.
func _throws_a_part() -> void:
	var fx := AwShotFx.new()
	suite.add_child(fx)
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	suite.add_child(part)
	fx.play_part(part, Transform3D.IDENTITY, Vector3(0.0, 2.0, 0.0), Vector3(9.0, 0.0, 0.0))
	var flying: Array[Node] = fx.get_children().filter(func(n: Node) -> bool: return n.has_meta(fx.PART))
	suite._check("a thrown part is drawn", flying.size() == 1)
	if flying.size() == 1:
		fx._process(0.1)
		suite._check("a thrown part flies up", (flying[0] as Node3D).global_position.y > 0.05)
		for _i in 200:
			fx._process(0.1)
		suite._check("a thrown part is freed when it is done", flying[0].is_queued_for_deletion())
	part.free()
	fx.free()
