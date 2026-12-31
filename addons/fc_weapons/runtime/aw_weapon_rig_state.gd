@tool
extends Node

var _rig_events := GSSimRigHooks.new()

## Exports and state of AwWeaponRig, split out for file size; no behaviour lives here.

## Which role this rig is playing.
enum Role {
	## The player at this keyboard. Predicts, draws a view model and a world model.
	LOCAL,
	## Somebody else, drawn from replicated state. No prediction, no view model.
	REMOTE,
	## A dedicated server or a headless simulation. Draws nothing at all.
	SERVER,
}

@export_group("Role")

@export var role: Role = Role.LOCAL

## True on the machine that decides. Handed to every context and to the arsenal.
## Not the same as [member role]: a listen server's own player is LOCAL and authoritative, a predicting client LOCAL and not;
## folding the two is how a client resolves its own damage.
@export var authority: bool = false

## The rate the carrier's world runs at, handed to the arsenal, which scales every row
## written at another rate to it. Forwarded on every assignment, not only at [method setup],
## because a client learns its server's rate after its rig may already exist.
@export_range(1, 240, 1) var tick_rate: int = 64:
	set(value):
		tick_rate = value
		if arsenal != null:
			arsenal.tick_rate = value

@export_group("Content")

## Every weapon this carrier could hold. Left null, the pack's own catalogue is built.
@export var catalogue: GSWeaponCatalogue = null

@export_group("Wiring")

## The arsenal. Left null, the rig creates one as its own child.
@export var arsenal_ref: GSNodeRef = null

## The first-person rig, usually a child of the camera. Ignored unless
## [member role] is [constant Role.LOCAL].
@export var view_model_ref: GSNodeRef = null

## The third-person weapon. Drawn in every role but [constant Role.SERVER].
@export var world_model_ref: GSNodeRef = null

## The player this carrier is, for the origin and the aim direction.
## Duck-typed through [GSWeaponPlayerBridge], so this addon names no player class.
@export var player_ref: GSNodeRef = null

@export_group("Rules")

## Whether the alt-fire bash is available at all.
@export var allow_bash: bool = true

@export_group("Presentation")

## Whether a use draws a tracer, a flash and an impact, and plays a report.
## On by default: a game with its own effects turns it off and listens to [signal used].
@export var effects: bool = true

## Whether a hand left empty while the carrier still carries weapons (a boomerang knife out, waiting for the catch)
## shows bare hands in first person rather than nothing. The catch then plays [method AwViewModel.on_catch] instead of a draw.
@export var empty_hand_view: bool = true

@export_group("Aiming")

## The aim button in the command (a `GSWeaponCommand.BUTTON_USER_*` bit set while the aim key is held), so the server sees aiming
## and scales spread and walk speed. 0 leaves both alone. Pick a bit nothing else in the game's command uses.
@export var ads_button: int = GSWeaponCommand.BUTTON_USER_0

## Aiming rules: assign a [AwAdsRules] (usually `AwAdsRules.load_config()`); null keeps the art's own.
var ads_rules: AwAdsRules = null:
	set(value):
		ads_rules = value
		if _view != null:
			_view.ads_rules = value


## The arsenal, once [method setup] has run.
## Public because [AwWeaponNet] reads it by name and a HUD asks it about ammunition.
var arsenal: GSWeaponArsenal = null

## Uses so far, for the replication counter. Wraps in [AwWeaponNet], not here.
var fire_seq: int = 0

## The charged weapon's draw as last shown, 0 to 1. Replicated as net_charge.
var charge_shown: float = 0.0

## What the last use was, as a [AwWeaponNet] kind number.
var fire_kind: int = AwWeaponNet.KIND_NONE

## The three below are AwViewModel, AwWorldModel and AwShotFx. Typed as Node3D so a dedicated
## server never compiles the 670 KB of view code; [method _resolve_presentation] loads them.
var _view: Node3D = null
var _standalone_feel: AwViewFeel = null
var _world: Node3D = null
var _fx: Node3D = null

## Bumped whenever a rig enters or leaves the tree or builds its shot effects; see AwWorldModel.rig_epoch.
static var rig_epoch := 0
var _player: Node = null

var _bash: AwWeaponBash = null
var _ads_move: float = 1.0
var _ads_progress: float = 0.0
var _aim_ticks: int = 0

## The tick the carrier may next bash on.
var _bash_ready_tick: int = 0

## Tick the current reload started on, and how long one round of it takes. -1 when not
## reloading.
var _reload_started: int = -1

## The running reload plays its sounds from AwReloadCues, not the two fixed ones; and the weapon it is for.
var _cued_reload := false
var _cue_weapon: StringName = &""
var _reload_ticks: int = 0

## What this rig last told its models, and the minigun's spin; one per rig.
var _picture: RefCounted = GSNativeHooks.make(&"GSSimRigPicture", "weapon models do not follow the rig")
var _trigger_down := false

## False until the first presentation tick, so the weapon a carrier spawns with is not an "equip".
var _fx_origin_known: bool = false

## Tick the current switch started on, how long it lasts, and whether it is the holster
## half or the deploy half.
var _switch_started: int = -1
var _switch_ticks: int = 0
var _switch_deploying: bool = false

## True after a switch to the empty slot (0) while weapons are still carried: the next draw of a thrown weapon is a catch.
var _bare_after_throw: bool = false

## Tick a charged weapon's draw started on. -1 when the button is up.
var _charge_started: int = -1

## The weapon the presentation is currently showing, so it is only rebuilt on a change.
var _shown: StringName = &""
var _shown_fit: String = ""

## The tick most recently simulated, so a signal handler knows when it fired.
## Arsenal signals carry no tick; a handler reading a clock would be wrong during a replay.
var _last_tick: int = 0

## Whether the arsenal was mid-switch last tick, so the holster half can be noticed.
var _was_switching: bool = false

var _previous_command: GSWeaponCommand = null
var _replaying: bool = false
var _ready_for_use: bool = false
