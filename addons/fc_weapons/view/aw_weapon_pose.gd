class_name AwWeaponPose
extends "aw_weapon_pose_native.gd"

## Where a first-person weapon sits this frame: sway, bob, recoil, deploy, reload and charge, as one transform.
## Pure arithmetic with no Node, viewport or clock, so a headless suite can assert it settles, never makes a NaN and returns to where it started.
## Not part of the netcode contract: it runs on render frames and never writes to anything the simulation reads.

static func make(p_weight: float = 1.0) -> AwWeaponPose:
	var pose := AwWeaponPose.new()
	pose.weight = p_weight
	# Seeded, so a suite that fires twice sees the same two kicks. Nothing reads it but
	# the picture, so the seed being known costs nothing.
	pose._rng.seed = 0x2EE
	return pose


# --- Driving ----------------------------------------------------------------

## One render frame.
##
## [param look_delta] is degrees of yaw and pitch this frame, [param speed] is ground
## speed in metres a second, and the rest is posture. Everything is clamped and
## sanitised on the way in, because a single NaN reaching a [Transform3D] makes the
## weapon vanish with no error anywhere — which presents as "the view model broke" and
## takes an hour to trace back to one frame with a zero delta in it.
# native-twin: GSSimPoseFrame.advance
func advance(
	delta: float,
	look_delta: Vector2,
	speed: float,
	on_floor: bool,
	crouched: bool = false,
	strafe: float = 0.0
) -> void:
	if _frame != null:
		_frame.advance(self, delta, look_delta, speed, on_floor, crouched, strafe)  # perf-lint: allow dynamic_call one native call does the whole step


## Adds recoil. [param recoil] is the pitch and yaw in degrees a behaviour asked for.
##
## [b]An impulse into a spring, not a position.[/b] Setting the offset directly makes
## every shot look identical however fast they come; pushing a spring means a second
## shot arriving before the first has settled stacks on it, which is what makes holding
## the trigger down feel different from tapping it.
##
## [b]The impulse is sized from the peak it should reach.[/b] A critically damped spring
## kicked with velocity v peaks at v / (w e), so asking for a peak and deriving v keeps
## the climb the same whatever the stiffness — and a heavier weapon's slower spring then
## reads as heavier rather than as kicking further.
##
## [b]The sideways kick picks a side each shot.[/b] The behaviours hand over a magnitude
## and it was applied as given, so every shot of every weapon pushed the gun the same way
## and a held trigger walked it steadily off to one side.
## With [param signed_yaw] (the outcome's `recoil_signed`, from gs-weapon's recoil rules) the sign of [code]recoil.y[/code] is the side, so the view agrees with the server's bullet.
func punch(recoil: Vector2, signed_yaw: bool = false) -> void:
	GSSimAwPose.punch(self, recoil, signed_yaw)


## Plays a melee swing ([member Tunables.swing_keys]) from its start. A swing pressed during a
## swing starts again from the top, which is what a second press looks like.
func swing() -> void:
	GSSimRigHooks.swing_action(self)


## Plays a throw ([member Tunables.throw_keys]). From a windup it starts where the windup has the hand and
## plays [member Tunables.throw_release_keys], so the release never jumps back to rest first.
## Either one starts from the hand as drawn, an earlier throw still playing included: a tap mid-release does not snap it.
func throw() -> void:
	GSSimRigHooks.throw_action(self)


## Plays a catch ([member Tunables.catch_keys]): the hand snaps forward to meet a returning weapon and gives with it.
func catch() -> void:
	GSSimAwPose.catch(self)


## A throw's meter, 0 to 1 while it winds up and below 0 when not: the hand draws back past the ear, further
## the fuller the meter ([member Tunables.windup_keys]). A throw still playing plays out under it: the windup eases in on top,
## where cutting the throw snapped the hand to rest in a frame (smoke fire's tap, 0.18 m and 58 degrees).
func set_windup(fraction: float) -> void:
	_windup_target = clampf(fraction, 0.0, 1.0) if is_finite(fraction) and fraction >= 0.0 else -1.0


## Where in the running stride the hand is, 0 to 1 a stride (two steps), for an empty hand to pump against.
func run_phase() -> float:
	return fposmod(_bob_distance * 0.5, 1.0)


## How much of the running stride shows: the sprint blend times the bob's, none of it at the sight.
func run_amount() -> float:
	return _run_shown * (1.0 - _aim)


## How far through the swing or throw playing, 0 to 1; 1 when none is.
func action_fraction() -> float:
	return _action


## Whether a melee swing is playing now: the blade is up in front of the screen, where the HUD must not sit over it.
func swing_playing() -> bool:
	return _action < 1.0 and is_same(_action_keys, tunables.swing_keys)


## Whether a throw playing has the thrown weapon out of the hand: released and not yet the next one up.
func thrown_out() -> bool:
	return _action < 1.0 and _action >= _throw_out.x and _action < _throw_out.y


## Starts looking the weapon over ([member Tunables.inspect_keys]). Refused (false) while it is not
## resting in the hand: mid-switch, reloading, aiming, sprinting, swinging, or inspecting or easing out of one.
func inspect() -> bool:
	return GSSimAwPose.inspect(self)


## Stops an inspect: it eases back into the hand over [member Tunables.inspect_cancel_seconds].
## A shot, an aim, a reload, a sprint, a swing or a switch call it (see [method advance]).
func cancel_inspect() -> void:
	GSSimAwPose.cancel_inspect(self)


## Whether an inspect is playing (not cancelled and not finished).
func inspecting() -> bool:
	return _inspect < 1.0 and _inspect_weight >= 1.0


## How far through the inspect, 0 to 1; 1 when none is playing or easing out.
func inspect_fraction() -> float:
	return _inspect


## How far the camera should be turned this frame by recoil, in degrees: x pitch up, y yaw.
##
## [b]Presentation, and the caller must keep it that way.[/b] Add it to the camera after
## the controller has written the view; never to the command's angles. It is the same
## spring as the weapon's own kick, so the two can never disagree about when a shot went
## off.
func view_punch() -> Vector2:
	return GSSimAwPose.view_punch(self)


## A landing, with [param impact] the downward speed in metres a second.
func land(impact: float) -> void:
	if not is_finite(impact):
		return
	_landing = minf(
		_landing + absf(impact) / 16.0 * tunables.landing_dip, tunables.landing_dip * 3.0
	)


## Where the switch is: 1 fully in hand, 0 fully out of frame.
## Leaving 1 plays [member Tunables.holster_keys], leaving 0 plays the draw's.
func set_deploy(fraction: float) -> void:
	GSSimAwPose.set_deploy(self, fraction)


## How far into aiming, 0 to 1. The view model eases it; the pose only applies it.
## The sprint carry's blend, 0 (hip) to 1 (lowered, barrel to the side). Eased by the caller.
func set_sprint(fraction: float) -> void:
	GSSimAwPose.share(self, &"_sprint", fraction, 0.0)


func set_aim(fraction: float) -> void:
	GSSimAwPose.share(self, &"_aim", fraction, 0.0)


## How far through a reload, 0 to 1: the raw fraction, which the reload keys shape.
func set_reload(fraction: float) -> void:
	GSSimAwPose.share(self, &"_reload", fraction, _reload)


## A charged weapon's draw, 0 to 1. A draw shows at once; a release eases out in [method advance].
func set_charge(fraction: float) -> void:
	GSSimAwPose.set_charge(self, fraction)


## A held charge's nearness to letting go, 0 to 1; 0 stills the weapon at once.
func set_strain(fraction: float) -> void:
	GSSimAwPose.share(self, &"_strain", fraction, 0.0)


## The shake of a held charge now, in metres. Zero when nothing is held.
func strain_shake() -> Vector3:
	return GSSimAwPose.strain_shake(self)


## Drops every spring to rest. For a respawn, a teleport and a correction.
##
## [b]Called on a teleport, and it matters.[/b] Sway is driven by how far the view moved
## this frame; a teleport moves it a hundred and eighty degrees in one frame, and
## without this the weapon swings right across the screen on arrival.
func reset() -> void:
	GSSimAwPose.reset(self)


# --- The result -------------------------------------------------------------

## Everything above, as one transform to apply on top of the weapon's resting place; with [param kicked] off, the same without the recoil (its turn and its push back).
# native-twin: GSSimPoseFrame.offset
func offset(kicked: bool = true) -> Transform3D:
	return _frame.offset(self, kicked) if _frame != null else Transform3D.IDENTITY  # perf-lint: allow dynamic_call one native call does the whole step


## The recoil's share of [method offset], in the weapon's own space ([code]offset() == offset(false) * kick_carry()[/code]): arms carried by it keep their pose on the gun through a shot.
# native-twin: GSSimPoseFrame.kick_carry
func kick_carry() -> Transform3D:
	return _frame.kick_carry(self) if _frame != null else Transform3D.IDENTITY  # perf-lint: allow dynamic_call one native call does the whole step


## [param angle] (radians) turned so the muzzle swings as far on screen under a lens magnifying [code]1 / share[/code] as the angle did
## unmagnified: a pitch or yaw tips the barrel out of the screen's plane, and the lens magnified a sprint's tip off the screen.
static func lens_turn(angle: float, share: float) -> float:
	if share >= 1.0:
		return angle
	return asin(clampf(sin(angle) * share, -1.0, 1.0))


## Where a scope's lens and reticle sit off the screen's centre, in lens radii (x right, y down):
## a turn or a strafe drags them against the motion, the walk bob and each shot's climb shake them. Scaled by
## mp_vm_scope_sway and mp_vm_scope_shake; zero at rest.
# native-twin: GSSimPoseFrame.scope_offset
func scope_offset() -> Vector2:
	return _frame.scope_offset(self) if _frame != null else Vector2.ZERO  # perf-lint: allow dynamic_call one native call does the whole step


## The breath as a turn of the scoped view, in degrees (x yaw, y pitch), for the camera to add on top of the aim: presentation only, the server's aim never sees it.
## [param strength] scales it (the scope fraction); sway rules scale it like the rest of the hands' motion.
func view_breath(strength: float) -> Vector2:
	return GSSimAwPose.view_breath(self, strength)


## The deploy fraction, for a caller that wants to hide the model entirely at zero.
func deploy_fraction() -> float:
	return _deploy
