extends RefCounted

## fc-weapons' API level. The rule for bumping it is on [GSAddonApi].
##
## LEVEL rises by one for anything a game could call that did not exist before. OLDEST is
## raised to LEVEL when something a game could have called is removed or changes meaning.

# 1: role skins (role_art, art_rows, spawn_entries, credits) and the aw_* weapon clones.
# 2: AwWeaponPack owns 24 weapon definitions with plain ids (set_id_prefix, weapon_defs), 14 new
#    models, cfg/addons/fc_weapons/weapon/<id>.yml tuning, aims that keep the stock clear of the eye.
# 3: flash, smoke and incendiary weapons; AwGrenade (flight, bounce, stick, fuse), AwGrenadeBlast (falloff, blind, smoke,
#    fire events) and AwGrenadeRules (sv_grenade_* cvars).
# 4: AwUtilityZones (victims/line-of-sight adapter, fire-zone ticker, blast events to effects), AwBlindLedger (per-victim
#    capped blind clock) and AwGrenadeFx (gs-fx smoke, fire and blind defs and visuals). Nothing removed, OLDEST stays.
# 5: the smoke and fire cloud scenes ship in fx/ and AwGrenadeFx finds them itself (fx_dir optional); AwBlindLedger.strength
#    and the effect/blind-event "strength" (0..1, distance and facing scaled) so a screen can be as white as the flash was.
# 6: sound_classes(prefix) (id -> weapon-sound class) so a host's sound table classes lmg, the launchers and prefixed ids.
# 7: sound_classes() names nine new classes (lmg, battle, marksman, carbine, derringer, mpistol, autoshot, grenade, rail),
#    each a recording of its own in gs-audio's stock; a host that fed the old classes to set_class need change nothing.
# 8: the view runtime is the pack's own: AwWeaponCatalogue, AwWeaponArtTable, AwWeaponVisual, AwViewModel, AwWorldModel,
#    AwWeaponRig, AwWeaponNet, AwShotFx, AwWeaponSound, AwAdsRules (hip_zero 20 m) and the rest, a host needs no other weapon pack.
# 9: AwFxPool (fill, fill_flashes, take_shot_fx, take_charge_fx, shared_flash): a world model's shot effects, charge ball
#    and muzzle flashes built under a loading cover and taken on first use instead of being built in the tick.
# 10: AwWeaponRig.phase_timers, phase_us, phase_calls, PHASES: opt-in sub-phase timings of simulate_tick for a profiler.
# 11: AwShotFx.NO_IMPACT_GROUP and draws_impact: a shot on the sky (that group, or meta hull_kind "sky") draws no impact.
# 12: AwShotFx.round_profile, ROUNDS (tracer width, length and impact size per sound class), impact_stream and surface_of
#     (impact sound per surface and flesh), play_impact(at, normal, collider, weapon_class, shape).
# 13: AwModelCache.add_fallback_root / remove_fallback_root / fallback_roots / exists: a build without the addon's models (the web shell) draws them
#     from a mounted pack laid out like addons/fc_weapons/assets/.
# 14: AwWeaponGroups (group_of, groups_for, all_groups): the download group "weapon-<id>" of each weapon, as groups.json at the pack root defines them.
# 15: AwShotFx.prewarm_layers(): build a weapon's layered shot sound (gs-audio layers, enclosure, player) under a
#     loading cover; the first knife shot built them in the tick, 61 ms on a GPU box.
# 16: AwFxPool.layers_bus and shared_layers(fx, bus): fill() builds one layered shot every remote shooter shares, so
#     no shooter's first shot builds its own.
# 17: AwWeaponRig.would_idle(command): whether simulate_tick(command, tick, null) takes the idle path, so a host can skip its context.
# 18: AwShotLayers.fire(class, at, listener, weapon_id) plays the gun's own layered report (has_gun_sound, gun_of,
#     plays_gun); AwWorldModel.eject_transform() is where a held gun throws its case; gun_shot(gun) and gun_shot_id(id)
#     let a host's own shot player register and fire those reports.
# 19: attachments. AwAttachmentPack (catalogue, art_of, register_art, sound_class_for), AwAttachmentSockets (mounts_of, ensure);
#     each gun's def.mounts lists its mounts; AwSpawnProvider.attachment_defs and sound_class_for.
# 20: aimed motion. AwViewFeel mp_vm_ads_kick/_strafe/_bob (shares kept down the sights), mp_vm_scope_sway/_shake;
#     AwViewModel.scope_offset() and AwScopeOverlay.motion shift a scope's lens with a strafe, a walk and a shot.
# 21: inspect. AwViewModel.inspect() / cancel_inspect() / inspect_fraction() (AwWeaponPose.inspect and the inspect keys);
#     the holster has its own keys (AwWeaponPose.HOLSTER_KEYS, Tunables.holster_keys).
# 22: AwWorldModel.equip_budget_usec: past it, a frame's world-model equips build their models on later frames.
# 23: AwModelCache.shrink_textures_headless (default on): headless, a loaded model's textures become 4x4 downsamples.
# 24: AwWeaponRig.simulate_idle(command, tick): the idle tick for a host whose would_idle just answered true, without asking again.
# 25: scope body view. AwViewModel.scope_body / scope_body_relief / scope_body_active() / scope_ocular_points(), a scope style's
#     `ocular`: the gun stays up through a lens scope and AwScopeOverlay draws the zoomed picture into its ocular.
# 26: AwGrenadeSound (count, stream): the detonation recordings of the five thrown grenades, for a host to play where one goes off.
# 27: rockets and bounce. AwRocketRules (sv_rocket_*: single launcher's tube and blast, Rocketjump launch), AwRocketJump
#     (launch_velocity), the `warhead` mount and its Rocketjump, AwMissileArt.build(weapon_id);
#     AwGrenade.bounce_velocity / settles / damp_factor and sv_grenade_damping / _rest_speed / _max_bounces.
# 28: AwViewModel.on_windup(charge): a throw's hand draws back by the meter and releases from there; a blade pumps on a
#     sprint, and AwViewModel.run_amount() / run_phase() hand the stride to arms that pump the free hand.
# 29: a narrow hands lens at hands_depth_comp 0 keeps the authored place: AwViewModel.lens_move_share(), AwWeaponPose.lens_share /
#     lens_turn(angle, share), and AwWallSlam.offset's lens_share; the wall's closing is eased (CLOSING_RATE).
# 30: AwShotFxRules.crowd_frame (cl_shotfx_crowd_frame): most other shooters' shots drawn in one frame across the crowd.
# 31: AwWeaponRig.native_spread (and native_spread_active()): the hitscan spread tick in gs-sim's native class or in
#     GDScript, bit-exact either way; GS_WEAPON_MIN, which AwWeaponRig.setup() checks and fails on.
# 32: the addon directory is addons/fc_weapons (was addons/fc_weapons) and its cfg cfg/addons/fc_weapons;
#     this file is fc_weapons_api.gd. Nothing a game calls changed meaning, so OLDEST stays.
# 33: AwWeaponRig.simulate_idle_row(command, tick, row, still): simulate_idle with the idle posture as a packed row and the
#     carrier's stillness as a bool, one native call per idle weapon on gs-weapon API 44 (else simulate_idle). Additive.
# 34: a boomerang's empty hand and its catch. AwWeaponRig.empty_hand_view (bare hands while a thrown weapon is out, and the
#     draw back from the empty hand plays as a catch), AwViewModel.on_throw() / on_catch(), AwWeaponPose.catch() and
#     its tunables catch_keys / catch_seconds. Additive.
# 35: AwViewModel keeps the weapons it puts away and puts them back on a switch (cache_equips, equip_cache_limit,
#     equip_cache_size(), clear_equip_cache()). Looks the same; on by default. Additive.
# 36: scope zoom levels: art `zoom_levels` (field-of-view degrees, widest first; sniper 40/10, marksman 40/15), AwViewModel.zoom_scales(),
#     zoom_level() and cycle_zoom(), ADS rules `zoom_level_1` and `zoom_level_2` (AwAdsRules.zoom_levels_for). Needs gs-weapon API 49. Additive.
# 37: the scope is real glass: a lens camera shows the scene through the ocular at all times (AwScopeGlass; not built headless), and
#     tools/add_scope_lens.py bakes a lens, reticle and eyecup into a scoped GLB for the model viewer. AwViewModel.scope_zoom_scale(). Additive.
# 38: A bolt or pump gun works its part after a shot, timed to the fire interval, the support hand on it, with a sound: AwWeaponVisual
#     cycle_style / cycle_time / bolt_axis / cycle_at (replacing bolt_cycle), AwViewModel.cycle_cue. Additive.
# 41: AwViewModel.scope_breath_angles(): the idle breath as a presentation-only turn of the scoped view (degrees); the hip pose breathes at idle. Additive.
# 42: AwWorldModel.on_inspect(fraction) / inspect_fraction(): the held gun in the world turns through the first-person inspect
#     (INSPECT_KEYS, about the grip), told by the body this client drives; not replicated, like aiming. Additive.
# 43: AwWorldModel.central_tick (one ticker node runs every held gun's frame, own `_process` off), set_ticking(on) and
#     is_ticking(), which work either way, and world_ticks(). Off by default; same transforms per frame. Additive.
# 44: the scope's lens renders the scene only while live: shown, raised past AwScopeGlass.live_from (0.3; 0 brings back the hip lens),
#     in the tree and under a current camera, one frame at a time; otherwise the baked lens shows. AwScopeGlass.update() takes the aim
#     fraction, live_at(aim), side_for(pixels): the picture is sized to the lens on screen (128 to 384). Additive.
# 45, 46: gone (idle_batch, idle_batch_lean): gs-sim's GSSimRigIdle.run steps a server's idle and cooling rigs in one call.
# 47: AwViewModel.SightFit.Cut (aw_sight_cut.gd) cache_limit (cuts kept, least recently used dropped first, 0 keeps every one) and source_of(mesh): a refit cuts
#     the whole part again instead of the last cut copy. Additive.
# 48: AwWeaponRig.would_cool(command, tick, sprinting, blocks_fire), simulate_cooling_row(command, tick, row): a server takes a
#     trigger held inside its cadence from the posture row in one native call instead of a context and the full tick (needs
#     gs-weapon API 59; would_cool is false on older ones). Same bits. Additive.
# 49: AwWeaponVisual.bolt_lift / bolt_pivot (row keys `bolt_lift`, `bolt_pivot`), AwViewModel.lifted_stroke(f): a bolt-action's
#     handle turns up, slides back and home, and turns down. Additive.
# 50: AwViewModel.hands_kick(), AwWeaponPose.kick_carry() and offset(kicked): a game's own arms ride the recoil with the gun
#     (the built arms do already) instead of the forearm swinging into it on every shot. Additive.
# 51: AwWeaponPose.sample_field(keys, t, field) samples one field of a key list without building an Array;
#     AwAdsRules.revision, touch() and static cache_values (values resolved once per revision and weapon);
#     AwWorldModel.person_cache (static; off resolves the person and carry every frame, for parity). Additive.
# 52: AwWorldModel.native_hold (static, default on; with gs-sim's world_hold module the holder pose is composed by
#     GSSimWorldHold, same bits; off, or without the library, the script composes it). Additive.
# 53: with native_hold on and gs-sim's GSSimWorldHoldBatch loaded, every held gun joins the central ticker (as with
#     central_tick) and the ticker poses all holders and support hands in one native call a frame, same bits.
#     set_ticking still starts and stops a gun. Additive.
# 54: AwGrenadeFx.pool_clouds (`cl_fx_pool`, default on; --cl_fx_pool=0) and configure_pool(fx, on): smoke and fire
#     clouds come from gs-fx's scene pool (level 13) and go back when they end; 0 frees each on a timer as before. Additive.
# 55: the pack's own faces_of copy is gone: the sight and hand-reach walks read gs-weapon's IronSight.faces_of. (Its sliced sight
#     jobs, sight_job, iron_job() and iron_store(), are gone too: gs-sim fits and cuts a sight in one native call each.)
# 56: the grenade stack left the pack: AwGrenade, AwGrenadeBlast, AwGrenadeRules, AwUtilityZones and AwBlindLedger are gone, use
#     gs-weapon API 71 GSGrenade, GSGrenadeBlast, GSGrenadeRules, GSUtilityZones and GSBlindLedger (same code). OLDEST rises to 56.
# 57: AwWallSlam.bound_first (static, default on; FC's `fc_wall_bound`): barrel_turn asks one sphere round the eye first and
#     skips its rays and sweep in open air, the same barrel. Additive.
# 58: AwViewModel.body_min_distance (0.28 m) and aimed_body_min_distance (0.1 m): the weapon body is slid along the
#     line of sight to stay that far from the eye, and the hands frame now holds the nearer of both hands off it. Additive.
# 59: AwShotFx.trace_ray(eye, dir, reach), the presentation ray, and AwShotFx.body_trace: a game's
#     func(eye, dir, reach) -> {position, normal, collider} that decides where a shot meets its characters (the ray
#     then ignores CharacterBody3Ds), so a flesh spark lands on the zones the game hurts, not the wider movement capsule
#     or nothing when a client holds no capsule. Additive.
# 60: AwWeaponRig.simulate_empty(command, tick) (static empty_hands, FC's `fc_weapon_empty_hands`): a carrier with nothing in
#     hand ticks without a context, whatever it presses; null when it holds something. Same rig state. Additive.
# 61: AwWeaponPack.BOLT_ACTION, a def param true on a bolt-action gun (sniper, marksman): one shot, then the bolt is worked
#     with the scope dropped; its use interval covers the art's cycle_time. The marksman is now a bolt (60 rpm, was 180)
#     with a bolt node, a stronger climb (3.0) and its own drawn kick. Additive.
# 62: AwViewModel.bolt_hand_forward() / bolt_hand_up(), the firing hand's axes while it works a turn-bolt's handle (turned with
#     the handle's lift and the art's bolt_hand_turn, Vector3.INF on the grip), for a game's own arms; art key bolt_hand_turn. Additive.
# 63: AwViewModelHands.bolt_grip_amount() / cycle_grip_amount(), how closed the firing and support hands are on a cycling bolt
#     (0 outside a cycle), for a game's own arms. Additive.
# 64: AwViewModel.hands_min_depth, the shallowest the hands frame brings either hand along the view (0 = off), for a game
#     whose arms keep each wrist that deep. Additive.
# 65: AwWorldModel.on_fired_at(recoil, kind, eye, aim) and shot_transform(): a watcher's flash and tracer fly along the carrier's
#     aim, from the drawn muzzle when it is within aim_muzzle_reach of the aim line, else aim_muzzle_ahead out from the eye. Additive.
# 66: shot_transform() starts at the drawn muzzle whenever it is within aim_muzzle_reach (now 1.6 m) of the eye, flying to
#     AwWorldModel.aim_converge (25 m) out along the aim; a Marker3D `fore_end` on every
#     third-person model (a GLB's own `fore_end` node wins over the row's support point) and AwWorldModel.fore_end_transform(),
#     the support hand's hold on the handguard for a game's third-person arms. Additive.
# 67: AwViewModel.finish_grain / finish_grain_scale and AwWeaponFinish.grain(): flat-coloured bare metal and wood carry a fine
#     run-time noise in roughness and normal (0 = flat, as before). Additive.
# 68: AwFxPool.shared_shells (default 16, 0 = none prewarmed): the pool's shared quads are prewarmed with that many ejected cases, and a
#     remote shooter's case goes back to them when it lands instead of being kept in a per-shooter pool of ten (63 shooters built
#     about 630 nodes inside the first seconds' hitches). Additive.
# 69: AwFxPool.shared_trim_secs (default 30, 0 = never) frees the shared quads a quiet window left idle down to the prewarmed
#     floor, and cl_shotfx_remote_marks (default 8, 0 = the old 32) caps the wall marks another shooter keeps: 63 shooters held
#     about 2000 quads that never went back (client memory +11 MB/min in a long match). Additive.
# 70: AwViewOverlay.strip_post_fx (default true) draws the gun pass with a glow-, SSAO- and SSR-free copy of the camera's environment,
#     max_full_ports (default 0 = no cap) limits the ports holding a full-size target (an idle one gives its target up first),
#     size_to_picture (default true) sizes a port to the viewport's 3D picture, size_scale shrinks one further, and full_port_count()
#     reports the ports now full-size (a 1080p port cost 42 MB plain, 161 MB with MSAA 4x, 244 MB with those effects). Additive.
# 71: AwWorldModel.carry_class() names a rocket launcher (sound class "launcher") &"launcher", gs-player-char 112's own class,
#     so a game can shoulder it apart from the minigun's hip carry (an older gs-player-char reads it as &"heavy"). Additive.
# 72: AwViewModel.finish_detail / finish_detail_scale / finish_wood_grain and AwWeaponFinish.detail() / wood() / is_wood_colour():
#     every finished view surface carries a model-space detail normal and grime (its own texture kept), a mapped material keeps
#     its own roughness map stretched into [0.5, 0.92] instead of one constant, polymer takes grain, and a wood-brown moving part
#     is drawn as grained wood (FC judge rm14, "flat-shaded prototype slabs"). Additive.
# 73: AwViewModel.support_holds_magazine() says the support hand has a magazine closed in it this frame (a sequenced or generic
#     magazine reload), for a game's hand pose (GSViewHandPoses.MAGAZINE). Additive.
# 74: AwWeaponRig.lane_for(command, tick, sprinting, blocks_fire, cool_ok): would_idle and would_cool in one ask, answered
#     from gs-weapon 79's packed lane row (natively when gs-sim has weapon_lanes), else by the two asks. Additive.
# 75: An idle tick keeps the command it was given as the previous one even with a button down, so a game may turn on
#     gs-weapon 87's wide lanes (GSWeaponArsenal.set_wide_lanes). Additive.
# 76: AwWorldModel.native_settle: a held gun at rest leaves the script's loop for gs-sim's GSSimWorldSettled (on by default;
#     needs gs-player-char 119's sprint_shown_changed on the person, else as before). Additive.
# 77: AwShotFx.native_effects: live effects and wall marks are stepped by gs-sim's GSSimShotEffects when it is installed (on
#     by default, else as before). Additive.
# 78: AwWorldModel.native_awake: a held gun that animates (a swing, a throw, a reload, an inspect, a sprint, a wall) keeps its
#     state in gs-sim's GSSimWorldAwake when it is installed and is told of each change (on by default, else as before). Additive.
# 79: AwViewModel.art_hand_grip() also gives `radius`, half the handle's width under the palm as measured off the mesh, for a game that
#     closes its fingers on the handle's own width instead of one grip for every gun. Additive.
# 80: A held Rail Rifle shakes harder the longer it is held and whines as it charges; its `charge_max_hold_sec` weapon
#     profile param fires it by itself after that long (0, the default, never). Needs gs-weapon 93. Additive.
# 81: AwScopeOverlay.shade: the world outside a lens-view scope is darkened at aim (0.7; 0 leaves it clear). Additive.
# 83: A gun in nobody's hand with `wall_response` off (a dropped weapon) and one outside the tree run no frame until something
#     about them changes (AwWorldModel.native_settle; world_ticks().idle() counts them). Additive.
# 84: AwScopeOverlay.reticle_halo / reticle_halo_width: a pale edge round the dark reticle (the glass disc draws it too).
#     scope_body_relief is 0.13, so no scoped gun is drawn within 0.08 m of the eye. Additive.
# 85: AwShotFx.play_eject takes `follow` (the port as it is when the case leaves), and AwViewModel / AwWorldModel.eject_follow()
#     give it: a case leaves the gun where it is now, after a bolt or pump's wait too. Additive.
# 86: Aim sway and the sniper's held breath: AwSwayRules (fc_sway* / fc_breath* cvars), AwAimSway, `sway` on attachment
#     rows and assets/sounds/breath/. Additive.
# 90: AwWorldModel.reload_heard: a gun somebody else holds voices its reload from the gun (AwWeaponNet.apply turns it on). Additive.
# 91: AwWallSlam.probe_row, prober and native_probe: the wall probes run in gs-sim's GSSimGunWall where it is there. Additive.
# 92: AwWeaponPose.native_enabled, HOOKS and AwWeaponPoseTunables.row and revision: the pose's springs run in gs-sim's
#     GSSimWeaponPose where it is there; a subclass that overrides a hook keeps its script. Additive.
#     The same for a composed reload: aw_reload_native.gd (native_enabled, HOOKS) over GSSimReloadSequence.
# 93: AwViewModel.hands_native and HANDS_HOOKS, and native_enabled in aw_view_stow.gd: the hands are placed, and the gun
#     stowed, in gs-sim's GSSimViewHands where it is there; a subclass that overrides a hook keeps its script. Additive.
# 94: AwViewModel.cycle_native, wall_native and their HOOKS, AwWallSlam.spring and packed: the weapon cycle, the wall push and
#     a fed round's hand run in gs-sim where it is there; a subclass that overrides a hook keeps its script. Additive.
# 95: AwWorldModel guns stopped with set_ticking(false) still build a deferred or late model (their hands stayed empty).
#     Behaviour only.
# 96: a pack's own sounds per weapon: AwWeaponSound.override_for and its stages (reload cues, "pin_pull", "shell_load",
#     "suppressed", "hit" for a landed swing), AwGrenadeSound.set_takes and set_fire_loop. Nothing changes without one.
# 97: AwWeaponVisual.last_shot (row key), AwViewModel.part_thrown, AwShotFx.play_part: a clip thrown and
#     the bolt held open on the last round. Additive.
# 98: AwWorldModel.native_wall_probe: a held gun in gs-sim's loops probes for walls there too (`set_wall_probe`) where it can;
#     a model with a script of its own keeps `_probe_wall`. Additive.
# 99: a presentation tick that would tell the models the same resting numbers is skipped (the native_show switch this
#     level added is gone: gs-sim's rig_picture always tells them); AwViewModel.rig_told says whether it has them. The view
#     model's light watch runs in gs-sim's view_lights (aw_view_lights.gd, native_watch). Additive.
# 100: model textures follow the `texture_quality` setting live (gs-fx GSFxTextureTiers; `tiers/low/` files).
#     Nothing to call.
# 101: barrel smoke (AwBarrelHeat's figures, AwBarrelSmoke, AwShotFx.barrel_node, smoke_wind and smoke_quality,
#     cl_shotfx_barrel_smoke) and each gun's shove on its holder. Needs gs-sim's level 144 to draw. Additive.
# 102: your own gun's shot is louder than everybody else's (AwShotLayers.own, OWN_LIFT_DB). Behaviour only.
# 103: `assets/` textures are Medium; High is the `fc-weapon-textures-high` pack. Needs gs-fx level 26 to fetch it.
# 105: attachment mounts canted, barrel, stock, grip and ammo (AwAttachmentSockets "bare" rows), a part for each, ammunition
#     types as mount "ammo", AwAttachmentPack.class_tags and art_path, ROWS "zooms". Needs gs-weapon level 101.
# 106: a watched shot is drawn whole in gs-sim (GSSimShotCrowd, AwFxPool.make_shot_crowd) where it can be: such effects
#     are in AwShotFx's counts, not in its lists; AwShotFx.tracer_ends() and `carrier`. Additive.
# 107: the modern roster, 47 guns as rows under modern/ (AwWeaponPack.Modern, AwWeaponPack.build); each borrows a model and sound.
# 108: each modern gun has its own fire, suppressed and handling sounds (AwShotLayers.registers_late,
#     has_suppressed_sound; view/aw_modern_cues.gd). Additive.
# 109: AwAttachmentPack.hides_flash and the flash node's `flash_hidden`: a flash hider now hides the muzzle flash. Additive.
#     The star of petals is placed by gs-sim 170 (GSSimShotCrowd.petals; core and light only without it); 40 mm
#     smoke and illumination rounds name their projectile_id; a claymore lies where it is set until tripped.
# 110: a muzzle brake is louder and subsonic rounds quieter: AwAttachmentPack.report_scale_for, the shot effects'
#     `report_scale` and AwShotLayers.fire's volume_scale. Additive.
# 111: AwWeaponVisual.cycle_node: the bolt a shot throws where the charging handle stays put. Additive.
# 112: AwViewModel.reticle_ray (set by gs-sim's GSSimReticle), the ray through the reticle of an aimed scope or optic, for the game to fire along.
#     Additive.
# 113: built weapons and their models are let go: AwViewModel.prewarm_keep_limit defaults to 18 (was 0, keep every one),
#     AwModelCache.keep_scenes (default 24, 0 = keep all) and trim() drop the models held longest ago with their view
#     materials, only while the built views are capped no higher than that. A game that sets its own cap keeps what it had.
# 114: AwViewModel.register_loadout(ids) keeps those weapons built past every limit. A sight cut is also kept as arrays by file
#     path (AwSightCut.geometry, geometry_limit 512), so a weapon whose model was trimmed is not cut again. Additive.
# 115: every shot of the player's own and of a script that extends AwShotFx is drawn by gs-sim too (GSSimShotCrowd.fire;
#     nothing is drawn without it). AwShotFx.trace_ray and play_impact are still asked when overridden; shown_nodes() and
#     shot_hooks are new, lights_built() (count_of(&"flashlight")) and is_idle() (shown_nodes().is_empty()) are gone.
# 116: a held gun's whole frame is gs-sim's (GSSimWorldAwake.frame, gs-sim level 323); AwModelSpares.wanted and
#     built_frame are new. Additive.
# 117: the first-person view model's whole frame, its pose, belt and scope lens are gs-sim's (GSSimViewModelFrame,
#     GSSimPoseFrame, GSSimScopeGlass, gs-sim level 332; the gun stands still without them). The view's hooks are still
#     asked when overridden. Additive.
# 118: shot effects, the room behind a shot, other people's reloads and a sequence's own parts run in gs-sim
#     (GSSimShotFrame, level 335; they stand still without it). Additive.
# 119: a use of a gun is heard, smoked and handed to the shot crowd by gs-sim (GSSimShotFrame.use_shot and .use_seen,
#     level 384; without it a gun is silent and unseen). AwShotLayers.fire and plays_gun, and the barrel smoke node's
#     fired, are gone: GSSimShotFrame.report and .smoke_on.
# 120: a shot picks its flash, its rows and its pack flash in gs-sim (GSSimShotCrowd.used, level 386; without it nothing is
#     drawn). AwFxPool.shared_flash and AwShotCrowd.round_of are gone.
# 121: a use of a gun is counted, kicked, cycled and drawn by gs-sim (GSSimRigHooks.record_use and .view_used, level 393;
#     without it nothing is drawn). AwWeaponRig._record_use, _context_for, _keep_previous, _advance_charge, _notice_holster
#     and _notice_switch_end are gone from the script; a game's own _record_use or _context_for still runs, and calls
#     GSSimRigHooks.record_use where it called super.
# 122: AwWorldModel.on_fired, on_fired_at, shot_transform and muzzle_transform run in gs-sim, and AwShotFx's spent cases fly
#     there (GSSimShotFrame.fly_shells); AwShotFx._advance_shells and AwWorldModel.RECOIL_SHARE are gone.
# 123: Gone with the move into GameSpice Sim (needs 1129): aw_carry_class, aw_face_extent, aw_pose_breath, aw_rigged_hold,
#      aw_sight_cut_job and aw_sight_front_job; the per-gun lookups of AwAdsRules (zoom, sway, hip, sight dot, view shift);
#      AwRocketJump.is_rocketjump and self_damage_scale, AwRiggedArm.reach_length, AwShotLayers.probe,
#      AwWeaponPose.kick_degrees and breath, AwModelCache.merge_by_material, AwModelSpares.pump,
#      AwGrenadeFx.flash_decay_ms, AwWeaponPoseTunables.row, and the script steps of the hip hold, sight cut and sight fit.
const LEVEL := 123
const OLDEST := 123

## Oldest addons this pack runs on: gs-weapon is checked by AwWeaponRig.setup(); gs-sim is optional (older than GS_SIM_MIN keeps the spread tick in GDScript).
## 91 is what the games ship (gs-weapon v0.1.86); keep it at or below, and ask newer levels by has_method (the Rail Rifle's max hold, 93) or setup() refuses and no weapon draws.
const GS_WEAPON_MIN := 91
const GS_SIM_MIN := "8809236e"
