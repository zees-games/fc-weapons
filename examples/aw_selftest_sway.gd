extends RefCounted

## Aim sway section: how much each kind of gun sways, the sniper's held breath (hold, run out, recover), when the
## breath key stays taken, and the cvars' clamping. Plain arithmetic. Reports through the suite's `_begin`,
## `_check` and `_end`.

class Gun extends RefCounted:
	var behaviour_path := ""
	var weight := 3.0
	var tags: Array[StringName] = []

	func has_tag(tag: StringName) -> bool:
		return tags.has(tag)

const TICK := 0.1

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._begin("aim sway: kinds, held breath, the key, the cvars")
	var rifle := Gun.new()
	var heavy := Gun.new()
	heavy.weight = AwSwayRules.HEAVY_WEIGHT
	var sniper := Gun.new()
	sniper.tags = [&"scoped"]
	var rules := AwSwayRules.new()
	var normal := rules.degrees_for(AwSwayRules.kind_of(rifle), true)
	var big := rules.degrees_for(AwSwayRules.kind_of(heavy), true)
	var scoped := rules.degrees_for(AwSwayRules.kind_of(sniper), true)
	suite._check("an ordinary gun sways least, a heavy one more, a scoped sniper the most",
			normal > 0.0 and big > normal and scoped > big and rules.degrees_for(AwSwayRules.kind_of(null), true) == 0.0)
	suite._check("a grip steadies and an extended magazine does not",
			AwSwayRules.attachment_scale([&"vertical_grip"]) < 1.0 and AwSwayRules.attachment_scale([&"extended_mag"]) > 1.0)

	var aim := AwAimSway.new()
	aim.step(TICK, sniper, [], true, true)
	suite._check("the key holds the breath behind a scope, once",
			aim.holding and aim.take_events() == [AwAimSway.BREATH_IN] and aim.take_events().is_empty())
	for i in int(aim.rules.hold_sec / TICK) + 1:
		aim.step(TICK, sniper, [], true, true)
	suite._check("the breath runs out with a gasp and stays out while the key is down",
			not aim.holding and aim.exhausted and aim.take_events() == [AwAimSway.BREATH_GASP])
	for i in int(aim.rules.recover_sec / TICK) + 1:
		aim.step(TICK, sniper, [], true, false)
	suite._check("it fills again once the key is up", not aim.exhausted and is_equal_approx(aim.breath_left(), 1.0))
	aim.step(TICK, sniper, [], true, true)
	aim.take_events()
	var moved := aim.step(TICK, sniper, [], true, true, false)
	suite._check("a death ends a held breath silently and moves nothing",
			not aim.holding and moved == Vector2.ZERO and aim.take_events().is_empty())
	aim.step(TICK, rifle, [], true, true)
	suite._check("no other gun holds a breath", not aim.holding)

	suite._check("the key stays taken after unscoping when latched, until it comes up",
			aim.takes_key(sniper, true, true) and aim.takes_key(sniper, false, true) and not aim.takes_key(sniper, false, false))
	suite._check("unlatched, the key is free as soon as the scope is down",
			aim.takes_key(sniper, true, true, false) and not aim.takes_key(sniper, false, true, false))

	suite._check("the cvars clamp to their range and refuse what is not a number",
			rules.set_cvar("fc_breath_sway", "4") and rules.breath_share == 1.0
			and rules.set_cvar("fc_sway", "-2") and rules.scale == 0.0
			and not rules.set_cvar("fc_sway", "much") and not rules.set_cvar("sv_other", "1"))
	suite._end()
