## Authored motion keys of AwWeaponPose and the sampler that plays them, split out for file size.
## Keys, not springs, for what a hand does on purpose: a draw and a reload have a shape somebody chose, which a spring cannot make.
## Each key is [t, position in metres, rotation in degrees (pitch up, yaw muzzle-left, roll counter-clockwise)], applied about the grip on top of the hip hold.
extends RefCounted


## Samples [param keys] at [param t]: returns [position, rotation in degrees]; never non-finite, empty or malformed keys sample as rest.
## [b]Catmull-Rom with the tangents scaled to each span[/b] (keys are not evenly spaced) and zero at the two ends, so a motion starts and
## finishes at rest and runs through the keys instead of stopping at each, which made eased-per-segment curves read as a robot.
static func sample_keys(keys: Array, t: float) -> Array:
	return [sample_field(keys, t, 1), sample_field(keys, t, 2)]


## One field of [method sample_keys] (1 position, 2 rotation) with nothing allocated, for a caller sampling every frame.
static func sample_field(keys: Array, t: float, field: int) -> Vector3:  # perf-lint: allow untyped_array key rows mix a float and Vectors
	if keys.size() < 2 or not is_finite(t):
		return Vector3.ZERO

	var f := clampf(t, 0.0, 1.0)
	var i := 0
	while i < keys.size() - 2 and f > float(keys[i + 1][0]):
		i += 1

	var k0: Array = keys[maxi(i - 1, 0)]  # perf-lint: allow untyped_array a key row mixes a float and Vectors
	var k1: Array = keys[i]  # perf-lint: allow untyped_array a key row mixes a float and Vectors
	var k2: Array = keys[i + 1]  # perf-lint: allow untyped_array a key row mixes a float and Vectors
	var k3: Array = keys[mini(i + 2, keys.size() - 1)]  # perf-lint: allow untyped_array a key row mixes a float and Vectors
	var t1 := float(k1[0])
	var t2 := float(k2[0])
	var span := t2 - t1
	if span <= 0.0001:
		return k2[field]
	var u := clampf((f - t1) / span, 0.0, 1.0)

	var p1: Vector3 = k1[field]
	var p2: Vector3 = k2[field]
	var m1 := Vector3.ZERO
	var m2 := Vector3.ZERO
	if i > 0:
		m1 = (p2 - (k0[field] as Vector3)) / maxf(t2 - float(k0[0]), 0.0001) * span
	if i + 2 < keys.size():
		m2 = ((k3[field] as Vector3) - p1) / maxf(float(k3[0]) - t1, 0.0001) * span
	var u2 := u * u
	var u3 := u2 * u
	var v := p1 * (2.0 * u3 - 3.0 * u2 + 1.0) + m1 * (u3 - 2.0 * u2 + u) \
		+ p2 * (-2.0 * u3 + 3.0 * u2) + m2 * (u3 - u2)
	return v if v.is_finite() else Vector3.ZERO

## Out of the holster: up from below, rolled away, settling just past the mark.
const DRAW_KEYS := [
	[0.0, Vector3(0.03, -0.30, 0.06), Vector3(-35.0, -12.0, 50.0)],
	[0.35, Vector3(0.015, -0.10, 0.03), Vector3(-12.0, -6.0, 18.0)],
	[0.70, Vector3(0.0, 0.006, 0.0), Vector3(3.0, 0.0, -4.0)],
	[0.86, Vector3(0.0, -0.002, 0.0), Vector3(-0.8, 0.0, 1.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## Into the holster, on the same scale as [constant DRAW_KEYS] (0 holstered, 1 in hand), played from 1 down to 0. Its own keys: the draw played backwards
## starts with the draw's settle, so a holster would barely move for a third and then jump. These leave the hand at once and front-load the drop a little
## (no frame over 1.8 even shares from 3 to 24 frames), so a 3-frame holster whose frames catch one tick, then three, still moves in steps within about 2x.
const HOLSTER_KEYS := [
	[0.0, Vector3(0.03, -0.30, 0.06), Vector3(-35.0, -12.0, 50.0)],
	[0.3, Vector3(0.024, -0.24, 0.048), Vector3(-28.0, -9.6, 40.0)],
	[0.6, Vector3(0.018, -0.18, 0.036), Vector3(-21.0, -7.2, 30.0)],
	[0.85, Vector3(0.0075, -0.075, 0.015), Vector3(-8.75, -3.0, 12.5)],
	[0.95, Vector3(0.0024, -0.024, 0.0048), Vector3(-2.8, -0.96, 4.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## Looking the gun over: lifted and turned so its left side and the top come to the eye (0.16-0.42), across to
## show the right side (0.56-0.86), back into the hand. Never toward the eye (z stays at or ahead of the hold),
## so a long gun's stock keeps its distance from the near plane. Over [member AwWeaponPose.Tunables.inspect_seconds].
const INSPECT_KEYS := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.16, Vector3(-0.03, 0.03, -0.02), Vector3(6.0, 14.0, -30.0)],
	[0.42, Vector3(-0.04, 0.036, -0.03), Vector3(8.0, 18.0, -44.0)],
	[0.56, Vector3(-0.015, 0.02, -0.03), Vector3(3.0, 4.0, -8.0)],
	[0.72, Vector3(0.015, 0.012, -0.02), Vector3(-3.0, -9.0, 28.0)],
	[0.86, Vector3(0.016, 0.006, -0.012), Vector3(-2.0, -8.0, 25.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A melee swing, in four beats: a wind-up (the hand drawn high, barely right and back, the blade cocked over to the
## right), a fast strike (forward, left and down on one diagonal from the upper right through the crosshair to the lower
## left, the blade rolling over to the left), a short follow-through past the contact and a slower, eased recovery
## back to the hold. Measured in the real FC client (60 fps, its lens share):
## - The wind-up runs 0.13 s and eases in and out: at most about 0.1 of the screen a frame. A fast wind-up that stops
##   and starts again before the strike read as a 45-60 degree snap at +150 ms (judge 2026-12-18 run 8).
## - The strike's on-screen grip speed is about 1.3 times the wind-up's peak and the blade turns at most about 18
##   degrees a frame. Its roll spans 80 degrees, not 88: the hand travel carries the strike, so it never reads as a
##   wrist pivot (judge run 8: "wrist pivot").
## - The wind-up lifts the grip to about a third of the screen's height and the strike passes within about 0.1 of the
##   crosshair. With a 0.16 m lift the lens share kept the whole arc in the lower third (judge run 6) and barely
##   crossing the crosshair (run 8).
## - No key holds at the cut's end: two keys there (0.5 and 0.56) left the knife nearly still for 100 ms (judge run 8).
## - The grip and the blade turn back from the cut on different frames (follow-through): the hand starts back at 0.48
##   while the blade keeps rolling over to 0.68. Turned on the same frame, the 60 fps judge read a 216-300 ms hold at the
##   cut's end, then a snap at 316 ms, in all 8 real-match configs (2026-12-18).
## - The wind-up stays within 0.05 m of the hold across, or the forearm runs into the HUD column on the right.
## Keys, because a melee weapon has no recoil spring to show a strike. aw_selftest_knife_swing.gd pins its shape:
## per-frame steps, strike against recovery speed, reach, and the hand on the screen in every frame.
const SWING_KEYS := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.29, Vector3(0.05, 0.44, 0.08), Vector3(25.0, -15.0, -30.0)],
	[0.395, Vector3(-0.23, 0.265, -0.14), Vector3(6.0, -1.0, 6.0)],
	[0.48, Vector3(-0.56, 0.04, -0.25), Vector3(-14.0, 12.0, 40.0)],
	[0.68, Vector3(-0.36, -0.05, -0.14), Vector3(-12.0, 10.0, 50.0)],
	[0.88, Vector3(-0.1, -0.02, -0.03), Vector3(-3.0, 2.0, 12.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A throw: drawn back over the shoulder, then forward and down past the middle of the screen,
## and back up into the hand.
const THROW_KEYS := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.25, Vector3(0.03, 0.08, 0.10), Vector3(35.0, -8.0, -10.0)],
	[0.50, Vector3(-0.06, -0.04, -0.16), Vector3(-30.0, 14.0, 8.0)],
	[0.62, Vector3(-0.07, -0.16, -0.10), Vector3(-45.0, 16.0, 10.0)],
	[0.85, Vector3(0.0, -0.10, 0.0), Vector3(-12.0, 4.0, 0.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A throw's windup at a full meter: the hand drawn back past the right ear, the point tipped back over the
## shoulder. Sampled from [member AwWeaponPoseTunables.windup_start] at an empty meter to 1 at a full one.
const WINDUP_KEYS := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[1.0, Vector3(0.14, 0.12, 0.16), Vector3(55.0, -20.0, -35.0)],
]

## A throw released from a windup: these keys follow the cocked pose (key 0, filled in from where the windup
## was), whipping forward and down past the middle of the screen and back into the hand.
const THROW_RELEASE_KEYS := [
	[0.3, Vector3(-0.04, -0.02, -0.20), Vector3(-35.0, 10.0, 6.0)],
	[0.55, Vector3(-0.08, -0.15, -0.08), Vector3(-50.0, 16.0, 10.0)],
	[0.8, Vector3(0.0, -0.08, 0.0), Vector3(-10.0, 4.0, 0.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## The fractions of [constant THROW_KEYS] and of [constant THROW_RELEASE_KEYS] (after the cocked key) between which a
## thrown weapon is out of the hand: from the forward key, where it leaves, to the lowest one, where the next is
## taken up from below the screen's edge. A grenade still drawn after the projectile left is two grenades.
const THROW_OUT := Vector2(0.45, 0.62)
const THROW_RELEASE_OUT := Vector2(0.2, 0.55)

## While a throw plays: the fractions of it between which the thrown weapon is out of the hand (x to y). Zero when
## no throw is playing.
var _throw_out: Vector2 = Vector2.ZERO

## Lens radii a full strafe shifts a scope by, the walk bob's full swing shakes it by, and a degree of climb lifts it by (see [method scope_offset]).
const SCOPE_STRAFE_REACH := 0.06
const SCOPE_BOB_REACH := 0.05
const SCOPE_KICK_PER_DEGREE := 0.025
## How far a full-rate turn drags the lens behind it, in lens radii: the glass drifts against the aim as the tube lags the hands.
const SCOPE_LOOK_REACH := 0.08

## A catch: the hand reaches forward and opens to meet a returning blade, gives back with its weight, then settles.
const CATCH_KEYS := [
	[0.0, Vector3(-0.02, 0.05, -0.14), Vector3(18.0, 6.0, -8.0)],
	[0.18, Vector3(0.0, -0.04, 0.03), Vector3(-14.0, -4.0, 6.0)],
	[0.45, Vector3(0.0, 0.01, -0.01), Vector3(4.0, 0.0, -2.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A long gun is lifted and rolled so the well is in sight as the magazine drops, then jolts as it seats and racks.
## Lifted, because at the hip the well is below the bottom of the screen and the reload plays out of frame.
const RELOAD_KEYS_RIFLE := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.05, Vector3(-0.012, -0.022, 0.012), Vector3(-6.0, 4.0, -14.0)],
	[0.10, Vector3(-0.045, 0.035, 0.01), Vector3(8.0, 10.0, -30.0)],
	[0.20, Vector3(-0.07, 0.055, 0.015), Vector3(12.0, 14.0, -42.0)],
	[0.42, Vector3(-0.075, 0.06, 0.015), Vector3(10.0, 15.0, -44.0)],
	[0.55, Vector3(-0.07, 0.05, 0.01), Vector3(14.0, 14.0, -40.0)],
	[0.60, Vector3(-0.07, 0.066, 0.01), Vector3(8.0, 14.0, -38.0)],
	[0.74, Vector3(-0.035, 0.03, 0.0), Vector3(4.0, 6.0, -16.0)],
	[0.84, Vector3(0.0, -0.004, 0.025), Vector3(-3.0, 2.0, -4.0)],
	[0.90, Vector3(0.0, -0.004, -0.006), Vector3(2.0, 0.0, 0.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A pistol: brought up and in, tipped muzzle-up and turned in, so the grip's foot (the magazine
## well) is in sight for the other hand; a smaller roll; the slide racked at the end.
const RELOAD_KEYS_PISTOL := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.05, Vector3(-0.02, -0.018, 0.01), Vector3(-5.0, 6.0, -8.0)],
	[0.12, Vector3(-0.065, 0.075, 0.0), Vector3(30.0, 18.0, -20.0)],
	[0.45, Vector3(-0.075, 0.085, 0.0), Vector3(34.0, 20.0, -24.0)],
	[0.56, Vector3(-0.07, 0.075, 0.0), Vector3(36.0, 18.0, -22.0)],
	[0.62, Vector3(-0.07, 0.09, 0.0), Vector3(28.0, 18.0, -20.0)],
	[0.78, Vector3(-0.02, 0.02, 0.0), Vector3(7.0, 6.0, -6.0)],
	[0.87, Vector3(0.0, -0.004, 0.02), Vector3(-2.0, 2.0, 0.0)],
	[0.93, Vector3(0.0, -0.003, -0.004), Vector3(1.5, 0.0, 0.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A heavy weapon with a box or a cell: lifted and rolled like a rifle, a little less (it is longer), the new box or
## cell carried up from 0.36 and seated at 0.58, heaved back to the hip and racked.
## Lifted as far as a rifle, or the box and cell stay below the bottom of the screen.
const RELOAD_KEYS_HEAVY := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.05, Vector3(-0.02, -0.026, 0.015), Vector3(-5.0, 4.0, -10.0)],
	[0.10, Vector3(-0.06, 0.05, 0.015), Vector3(7.0, 10.0, -22.0)],
	[0.20, Vector3(-0.10, 0.09, 0.03), Vector3(11.0, 16.0, -32.0)],
	[0.42, Vector3(-0.105, 0.095, 0.03), Vector3(10.0, 17.0, -34.0)],
	[0.55, Vector3(-0.10, 0.085, 0.025), Vector3(13.0, 16.0, -31.0)],
	[0.60, Vector3(-0.10, 0.10, 0.025), Vector3(8.0, 16.0, -29.0)],
	[0.74, Vector3(-0.05, 0.045, 0.01), Vector3(4.0, 7.0, -13.0)],
	[0.84, Vector3(0.0, -0.004, 0.028), Vector3(-3.0, 2.0, -4.0)],
	[0.91, Vector3(0.0, -0.004, -0.006), Vector3(2.0, 0.0, 0.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A bolt gun fed a round at a time: brought up and in, bolt yanked back (0.12-0.20), held still while the rounds
## are pressed in (AwViewModel `FEED_START`-`FEED_END`), bolt shoved home (0.75-0.82), down to the hip.
const RELOAD_KEYS_BOLT := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.08, Vector3(-0.06, 0.06, 0.02), Vector3(8.0, 14.0, -4.0)],
	[0.14, Vector3(-0.10, 0.095, 0.04), Vector3(10.0, 20.0, -6.0)],
	[0.20, Vector3(-0.10, 0.09, 0.06), Vector3(8.0, 20.0, -8.0)],
	[0.26, Vector3(-0.105, 0.10, 0.05), Vector3(10.0, 21.0, -6.0)],
	[0.48, Vector3(-0.107, 0.102, 0.05), Vector3(10.0, 21.0, -6.0)],
	[0.70, Vector3(-0.105, 0.10, 0.05), Vector3(10.0, 21.0, -6.0)],
	[0.75, Vector3(-0.102, 0.098, 0.06), Vector3(9.0, 20.0, -7.0)],
	[0.82, Vector3(-0.10, 0.094, 0.025), Vector3(8.0, 20.0, -4.0)],
	[0.90, Vector3(-0.035, 0.03, 0.005), Vector3(3.0, 7.0, -2.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A pump gun fed shells through the port underneath: rolled well over so the underside is to the eye (0.10-0.22),
## held still like the bolt gun while the shells go in (`FEED_START`-`FEED_END`), then the pump worked (0.80-0.90).
const RELOAD_KEYS_TUBE := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.05, Vector3(-0.012, -0.02, 0.01), Vector3(-5.0, 4.0, -14.0)],
	[0.10, Vector3(-0.05, 0.045, 0.01), Vector3(9.0, 11.0, -30.0)],
	[0.22, Vector3(-0.08, 0.07, 0.015), Vector3(13.0, 15.0, -48.0)],
	[0.46, Vector3(-0.082, 0.072, 0.015), Vector3(13.0, 15.0, -49.0)],
	[0.68, Vector3(-0.08, 0.07, 0.015), Vector3(13.0, 15.0, -48.0)],
	[0.76, Vector3(-0.035, 0.03, 0.005), Vector3(5.0, 6.0, -18.0)],
	[0.83, Vector3(0.0, -0.004, 0.03), Vector3(-2.0, 2.0, -3.0)],
	[0.90, Vector3(0.0, -0.004, -0.008), Vector3(2.0, 0.0, 0.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A break-open launcher: the muzzle drops (0.08-0.18) so the breech comes up toward the eye,
## held open while the grenade is pushed in, snapped shut with the muzzle flicking up (0.72-0.78),
## down to the hip.
const RELOAD_KEYS_BREAK := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.10, Vector3(-0.05, 0.05, 0.0), Vector3(-6.0, 12.0, -6.0)],
	[0.18, Vector3(-0.08, 0.07, 0.0), Vector3(-14.0, 18.0, -8.0)],
	[0.26, Vector3(-0.08, 0.068, 0.0), Vector3(-13.0, 18.0, -8.0)],
	[0.48, Vector3(-0.082, 0.07, 0.0), Vector3(-13.0, 18.0, -8.0)],
	[0.70, Vector3(-0.08, 0.068, 0.0), Vector3(-13.0, 18.0, -8.0)],
	[0.76, Vector3(-0.075, 0.078, 0.0), Vector3(5.0, 15.0, -6.0)],
	[0.82, Vector3(-0.05, 0.05, 0.0), Vector3(2.0, 9.0, -4.0)],
	[0.92, Vector3(0.0, 0.004, 0.0), Vector3(-1.0, 1.0, 0.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A launcher loaded down the muzzle: tipped muzzle-up and turned in so the mouth of the tube is
## in front of the eye, held while the rocket is pushed in, a jolt down as it seats (0.72-0.76),
## brought back down to the shoulder.
const RELOAD_KEYS_MUZZLE := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.12, Vector3(-0.06, 0.03, 0.03), Vector3(20.0, 16.0, -6.0)],
	[0.24, Vector3(-0.09, 0.05, 0.05), Vector3(32.0, 22.0, -8.0)],
	[0.48, Vector3(-0.092, 0.052, 0.05), Vector3(32.0, 22.0, -8.0)],
	[0.70, Vector3(-0.09, 0.05, 0.05), Vector3(32.0, 22.0, -8.0)],
	[0.76, Vector3(-0.09, 0.04, 0.05), Vector3(28.0, 22.0, -8.0)],
	[0.86, Vector3(-0.03, 0.01, 0.015), Vector3(8.0, 7.0, -2.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]


## A revolver: brought up and in, tipped muzzle-up and turned in like the pistol, then a sharp roll to the right as the
## cylinder swings out (0.14-0.22), held while the rounds go in, a flick back as it snaps shut (0.70-0.76).
const RELOAD_KEYS_REVOLVER := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.06, Vector3(-0.02, -0.018, 0.005), Vector3(-4.0, 6.0, -8.0)],
	[0.12, Vector3(-0.06, 0.07, 0.0), Vector3(24.0, 16.0, -16.0)],
	[0.22, Vector3(-0.075, 0.085, 0.0), Vector3(30.0, 20.0, -48.0)],
	[0.62, Vector3(-0.077, 0.087, 0.0), Vector3(32.0, 20.0, -50.0)],
	[0.70, Vector3(-0.07, 0.08, 0.0), Vector3(30.0, 18.0, -36.0)],
	[0.76, Vector3(-0.06, 0.07, 0.0), Vector3(22.0, 16.0, -10.0)],
	[0.88, Vector3(-0.015, 0.015, 0.0), Vector3(5.0, 5.0, -3.0)],
	[0.94, Vector3(0.0, -0.003, 0.01), Vector3(-1.0, 1.0, 0.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## A submachine gun or machine pistol: the rifle's swap, quicker and tighter. Dipped and rolled for the drop (0.08-0.16),
## the fresh magazine slapped home (0.46-0.52), a short rack and back to the hip (0.72-0.80).
const RELOAD_KEYS_SMG := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.04, Vector3(-0.01, -0.018, 0.008), Vector3(-5.0, 3.0, -12.0)],
	[0.08, Vector3(-0.035, 0.03, 0.005), Vector3(6.0, 8.0, -24.0)],
	[0.16, Vector3(-0.06, 0.05, 0.01), Vector3(10.0, 12.0, -38.0)],
	[0.38, Vector3(-0.064, 0.053, 0.01), Vector3(9.0, 13.0, -40.0)],
	[0.46, Vector3(-0.06, 0.045, 0.008), Vector3(12.0, 12.0, -36.0)],
	[0.52, Vector3(-0.06, 0.058, 0.008), Vector3(7.0, 12.0, -34.0)],
	[0.66, Vector3(-0.03, 0.025, 0.0), Vector3(3.0, 5.0, -12.0)],
	[0.76, Vector3(0.0, -0.003, 0.022), Vector3(-3.0, 2.0, -3.0)],
	[0.82, Vector3(0.0, -0.003, -0.005), Vector3(1.5, 0.0, 0.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## An energy weapon with a cell: the gun cants over so the cell's slot faces the eye, the cell is pulled (0.14-0.30),
## a fresh one pushed in with a settle (0.52-0.62), then a charge-up lift before it drops to the hip (0.80-0.88).
const RELOAD_KEYS_CELL := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.07, Vector3(-0.012, -0.02, 0.01), Vector3(-5.0, 4.0, -16.0)],
	[0.14, Vector3(-0.05, 0.05, 0.01), Vector3(6.0, 10.0, -34.0)],
	[0.30, Vector3(-0.08, 0.075, 0.015), Vector3(10.0, 14.0, -52.0)],
	[0.48, Vector3(-0.082, 0.077, 0.015), Vector3(10.0, 14.0, -52.0)],
	[0.56, Vector3(-0.078, 0.066, 0.012), Vector3(13.0, 14.0, -48.0)],
	[0.62, Vector3(-0.078, 0.08, 0.012), Vector3(8.0, 14.0, -46.0)],
	[0.80, Vector3(-0.03, 0.035, 0.0), Vector3(2.0, 5.0, -12.0)],
	[0.88, Vector3(0.0, 0.01, 0.015), Vector3(-2.0, 1.0, -2.0)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]
