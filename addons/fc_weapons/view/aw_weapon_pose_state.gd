extends "aw_weapon_pose_keys.gd"

## [AwWeaponPose]'s tunables, configuration and spring state, split out to keep each file small.

## How the springs behave: [AwWeaponPoseTunables], kept under this name for the scripts that read it here.
const Tunables := preload("aw_weapon_pose_tunables.gd")
## The idle breath's arithmetic (aw_pose_breath.gd).
const Breath := preload("aw_pose_breath.gd")


# Configuration

var tunables := Tunables.new()

## Multiplies sway and bob, and slows the recoil spring: a heavy weapon moves more and settles more slowly.
## [b]It does not multiply the kick[/b]: a weapon's recoil already says that, and weight would count its size twice.
var weight: float = 1.0

## Seconds between the weapon's shots, or 0 when unknown. A faster weapon gets a stiffer kick spring (up to 1.8x) so the kick settles between shots; a slow one keeps the base spring.
var fire_interval: float = 0.0

## Scales sway, bob and kick together: what a "weapon motion" setting turns down.
var feel: float = 1.0

## The server's amounts for each motion (the `mp_vm_*` cvars), read every frame so a change
## applies at once. [AwViewModel] hands it in; a pose made alone gets the defaults.
var rules := AwViewFeel.new()

## Where the weapon pivots when it kicks, in the space the pose is applied in; [AwViewModel] sets it to the grip. About
## the origin (the camera) a kick carries the whole gun up the screen without tipping the muzzle.
var pivot := Vector3.ZERO

## The share of each move that is kept, so a move keeps its authored place on screen under a hands lens that draws the
## gun bigger ([method AwViewModel.lens_move_share]); depth too, or a sprint carry pulled the grip onto the shoulder. Pitch and yaw: [method lens_turn].
var lens_share: float = 1.0

## Where the eye is along the view's z, in the pose's space; [AwViewModel] sets it, gs-sim shrinks aimed motion with it.
var sight_eye: float = 0.0


## Records where the aimed eye is (z in the rig's space, ahead of the pose origin) and returns that point.
func eye_at(z: float) -> Vector3:
	sight_eye = z
	return Vector3(0.0, 0.0, z)

# State

## Sway, in metres, x right and y up. Lags the look direction.
var _sway := Vector2.ZERO

## Roll from turning, in degrees.
var _roll: float = 0.0

## Distance travelled, in metres. Drives the bob phase.
var _bob_distance: float = 0.0
## Seconds of idle breath, wrapped; drives [method breath].
var _breath_time: float = 0.0
## Whether poses breathe at all. A suite that measures exact motion turns it off for determinism; the game leaves it on.
static var breathing := true

## Smoothed sideways speed over [member Tunables.strafe_reference], -1 (left) to 1 (right).
var _strafe: float = 0.0

## Smoothed bob amplitude, 0 to 1.
var _bob_amount: float = 0.0

## How far the ready hold ([member Tunables.ready_rotation]) is taken up, 0 to 1: it follows the draw, so a drawn blade settles into its hold rather than snapping to it.
var _ready_w: float = 0.0

## The running hand's stride as shown: follows the sprint and bob at once going up, but lets go at most
## [constant RUN_FALL_PER_SECOND] a second, so the free fist settles rather than snapping out of view.
var _run_shown: float = 0.0
const RUN_FALL_PER_SECOND := 3.5

## Recoil offset in metres (z back) and its velocity.
var _kick: float = 0.0
var _kick_velocity: float = 0.0

## Recoil rotation in degrees (x pitch, y yaw, z roll) and its velocity.
var _kick_rotation := Vector3.ZERO
var _kick_rotation_velocity := Vector3.ZERO
## The drawn-only top-up to a small shot (see [member Tunables.kick_min]): pitch and push back.
var _extra_pitch: float = 0.0
var _extra_pitch_velocity: float = 0.0
var _extra_back: float = 0.0
var _extra_back_velocity: float = 0.0

## Which way the next sideways kick goes. Presentation only, so a plain generator.
var _rng := RandomNumberGenerator.new()

## 0 fully holstered, 1 fully deployed.
var _deploy: float = 1.0

## Whether the deploy is going down along [member Tunables.holster_keys] rather than up along the draw's.
## Chosen only at the two ends (leaving 1 holsters, leaving 0 draws), so a switch turned back half-way
## carries on along the curve it was on instead of jumping to the other.
var _holstering: bool = false

## How far through an inspect, 0 to 1 (1 is none playing), and how much of it is still shown: 1 while it
## plays, easing to 0 after [method cancel_inspect].
var _inspect: float = 1.0
var _inspect_weight: float = 0.0

## How far through a reload, 0 to 1. 0 and 1 are both at rest.
var _reload: float = 0.0

## 0 to 1, a charged weapon's draw as drawn: it follows a draw at once and eases out of a release.
var _charge: float = 0.0
## 0 to 1, the draw the weapon reported last.
var _charge_target: float = 0.0
var _strain := 0.0
var _strain_time := 0.0

## Metres of landing dip left to recover.
var _landing: float = 0.0

## The swing or throw playing: its keys, and how far through it is (1 or more is finished).
var _action_keys: Array = []
var _action: float = 1.0
var _action_seconds: float = 0.36

## How far into aiming down the weapon, 0 at the hip to 1 at full aim. See [method set_aim].
var _aim: float = 0.0

## How far the sprint carry is blended in, 0 to 1 (see [method set_sprint]).
var _sprint: float = 0.0

## A throw's windup: the meter as handed in (below 0 when not winding), the meter drawn, its blend, and the
## seconds it holds after the meter stops (see [method set_windup]).
var _windup_target: float = -1.0
var _windup_f: float = 0.0
var _windup_w: float = 0.0
var _windup_hold: float = 0.0
var _windup_out: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # [method _windup_sample]'s [offset, degrees], reused: read it before the next call

## Where full aim moves the weapon to, relative to where it rests. Set by the view model
## from the art, because the resting place is the art's and so is the sight line.
var aim_shift := Vector3.ZERO

## What is left of the sway and bob at full aim, on top of the feel rules' steadiness (1 leaves them).
var aim_sway_scale: float = 1.0

## This gun's own strafe sway (keys tilt, yaw, aimed, response; from its ads profile). An absent key uses the server's rules.
var gun_strafe: Dictionary = {}

## The authored keys summed this frame by [method _sum_keys].
var _keyed_pos := Vector3.ZERO
var _keyed_rot := Vector3.ZERO
