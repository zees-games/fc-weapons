extends RefCounted

## A grenade's pin pulled out of its fuze in the view model: pin, legs, eye and ring (the models' own parts, by name) slide
## along the pin's axis, ring first, twist off and vanish. Pulled when the cook starts, put back with the next grenade.
## Preloaded by path, like aw_hand_reach.gd: no global name for a helper.

const PARTS := [&"pin", &"pin_leg_a", &"pin_leg_b", &"pin_eye", &"pull_ring"]
## The pin's parts and their way out, in GameSpice Sim.
var _native: Object = GSNativeHooks.make(&"GSSimGrenadePin", "grenade pins stay in")


## Finds the pin's parts on [param model] (none on a grenade without a pin) and puts them back in.
func bind(model: Node3D) -> void:
	GSSimRigHooks.pin_parts(self, model)


## Starts the pull, once per grenade.
# hot-script: rules runs when a pin is pulled. Per-tick work here: WRITE IT IN RUST.
func pull() -> void:
	_native.pull()


# hot-script: hook the native view or weapon tick owns the frame; the script is for an override or a state change. Per-tick work here: WRITE IT IN RUST.
func pulled() -> bool:
	return _native.pulled()


## Whether [param node] is a pin part or under one. The view keeps the grenade's body off the eye, not its pin: the
## pulled pin swinging near the eye slid the grenade 10 cm forward until the pin was gone, then it snapped back.
static func is_part(node: Node) -> bool:
	return node != null and (node.has_meta(&"pin_rest") or (node.get_parent() != null and node.get_parent().has_meta(&"pin_rest")))


## The pin back in the fuze: a fresh grenade.
func reset() -> void:
	_native.reset()


## Shows [param model] (the grenade in hand) while [param in_hand], with a fresh pin each time it comes back, and
## moves the pin on by [param delta] seconds.
func follow(model: Node3D, in_hand: bool, delta: float) -> void:
	_native.follow(model, in_hand, delta)
