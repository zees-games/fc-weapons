<p align="right"><a href="../README.md">← Back to README</a></p>

Candidate models for the modern rifles, SMGs and attachments, searched 2026-12-27. Nothing here is integrated yet. Downloads are in `/home/gamedev/scratch/fcw-modern-src/<dir>/` on the build VM, each with `source.json`.

**How far this was checked:** licence and author from the model page; tris, mesh parts and textures read from the downloaded file; rips judged from uploader, description and mesh names. Accuracy was not measured against the real gun, moving parts were not tested in an animation, and attachment meshes were not judged visually.

## Summary

| guns (21) | count | ids |
|---|---|---|
| Textured model, usable after part split and rename | 13 | m4a1, ak12, hk416a5, aug_a3, g28, vss, rfb, mp5a5, vector45, p90, mp7a2, vityaz, apc9k |
| Geometry only, needs UVs and textures | 7 | m7, mcx_rattler, bren2, scar_h, mk14_ebr, sr25, mpx |
| Must model | 1 | famas_g2 |

Few meet the contract as downloaded: most need node renaming, sockets, origin and scale.

## Guns

CC-BY models need the author credited.

| id | verdict | source (download dir) | licence | tris | mesh parts | textures | quality gaps |
|---|---|---|---|---|---|---|---|
| `m4a1` | Use | [Firewarden](https://sketchfab.com/3d-models/m4a1-40d8ef818c7549a896371cbb1f64fec6) (`m4a1--alt`) | CC-BY | 82.9k | 76 | 4096 PBR | Decimate; rename nodes to the contract. |
| `m4a1` | Backup | [haoliu95](https://sketchfab.com/3d-models/colt-m4a1-carbine-fa4a73faf4234e5db4066335074a7655) (`m4a1`) | CC-BY | 83.9k | 6 | 4096 PBR | Bolt, trigger, charging handle not separate. |
| `ak12` | Use | [ICEDICE](https://sketchfab.com/3d-models/ak-12-low-poly-game-ready-4k-hd-pbr-2773c2d8528241488e8e384cd151c41e) (`ak12`) | CC-BY | 37.6k | 10 | 4096 PBR | Check charging handle is separate from bolt. |
| `ak12` | Reject | [DU1701](https://sketchfab.com/3d-models/low-poly-ak-12-sk-2437e2f3c2f641cbbff0816a78da5416) (`ak12--alt`) | CC-BY | 26.3k | - | none | Compact SK variant. |
| `ak12` | Backup geometry | [GoldbergR](https://sketchfab.com/3d-models/ak-12-2017-low-poly-9143f5f5692d480dbcc0e6d2d216022d) (`ak12--alt2`) | CC-BY | 25.5k | 53 | none | 2017 pattern. |
| `hk416a5` | Use | [r4m](https://sketchfab.com/3d-models/hk-416-a7-free-download-a16768f0ffa24737a4fe324a411cfbd9) (`hk416a5--alt`) | CC-BY | 30.1k | 2 (107+7 shells) | 4096 PBR | It is an A7: rework handguard and controls to A5. Split parts. |
| `hk416a5` | Shape reference | [krsn.emirhan](https://sketchfab.com/3d-models/low-poly-heckler-koch-hk416-a5-d0f4425fc387460abd0d12f37dfaf716) (`hk416a5`) | CC-BY | 11.0k | 1 | 256 | A5 shape, far too low-res. |
| `m7` | Geometry base | [DU1701](https://sketchfab.com/3d-models/low-poly-sig-mcx-spear-36ac159795ae465e8a4d44068bbaf434) (`m7`) | CC-BY | 25.5k | 44 | normal only | Needs colour, roughness, metal maps. Ships with suppressor and optic nodes to strip. |
| `aug_a3` | Use | [mobzver3d](https://sketchfab.com/3d-models/steyr-aug-a3-62ca412c88a64c0287774496b7f351fc) (`aug_a3--alt`) | CC-BY | 14.2k | 2 (67+2 shells) | 2048 PBR | Low poly; split parts; below the 4096 target. |
| `aug_a3` | Part donor | [DU1701](https://sketchfab.com/3d-models/low-poly-aug-a4-726426287fa941b785606fd4bf828f60) (`aug_a3`) | CC-BY | 18.6k | 29 | none | Labelled A4; separate parts. |
| `famas_g2` | Must model (F1 base) | [Frostoise](https://sketchfab.com/3d-models/famas-7d35e14ad8874d148ce9cc46e5765a6b) (`famas_g2--alt`) | CC-BY | 24.0k | 3 (21 shells) | 2048 PBR | F1, not G2: new full-hand trigger guard, STANAG magwell and 30-round magazine. |
| `famas_g2` | Must model (F1 parts) | [DU1701](https://sketchfab.com/3d-models/low-poly-famas-f1-9626ed9713654d7296daf1861f5542bf) (`famas_g2`) | CC-BY | 13.8k | 27 | none | F1; separate parts help the rebuild. |
| `mcx_rattler` | Geometry base | [dudeperson](https://sketchfab.com/3d-models/low-poly-sig-mcx-rattler-b46f0136a34c4a86a08e69b429bddc4b) (`mcx_rattler--alt`) | CC-BY | 17.7k | 49 | none | Needs UVs and full PBR. |
| `mcx_rattler` | Reject | [C9Z9](https://sketchfab.com/3d-models/mcx-rattler-lt-aee11b4376774da096aa6ef251ab5db3) (`mcx_rattler`) | CC-BY | 19.4k | 55 | - | Kitbash of other people's models; provenance unknown. |
| `bren2` | Geometry base | [Dimitryoperator](https://sketchfab.com/3d-models/cz-bren-2-bc62108750e5412b962e3bce3b5e9259) (`bren2--alt`) | CC-BY | 27.6k | 16 | none | 5.56 version: new 7.62x39 magwell and curved magazine; full PBR. |
| `bren2` | Part donor | [DU1701](https://sketchfab.com/3d-models/low-poly-cz-bren-2-90b2de2d55e9458f9c7d8ffeac9003af) (`bren2`) | CC-BY | 20.3k | 30 | none | Also 5.56. |
| `scar_h` | Geometry base | [Socksthecat](https://sketchfab.com/3d-models/fn-scar-mk-17-rifle-8b6d05a9f7ca464fac840b37e8e9e144) (`scar_h--alt`) | CC-BY | 35.3k | 31 | none | Needs UVs and full PBR. |
| `scar_h` | Part donor | [DU1701](https://sketchfab.com/3d-models/low-poly-fn-scar-h-std-9b282cdeded349b5b0111ee1e7aba223) (`scar_h`) | CC-BY | 20.2k | 38 | none | Standard model, check calibre and magazine. |
| `g28` | Use | [trolosqlfod](https://sketchfab.com/3d-models/hk-g28-sniper-rifle-997840668e1e4c1384c7220563323085) (`g28`) | CC-BY | 27.3k | 7 (170 shells) | 2048 colour only | Needs normal/roughness/metal; bolt, trigger, charging handle must be split out. |
| `mk14_ebr` | Geometry base | [notcplkerry](https://sketchfab.com/3d-models/low-poly-mk14-ebr-3a20a47cf8594777b406370689fb84f4) (`mk14_ebr`) | CC-BY | 24.4k | 55 | none | Needs UVs and full PBR. |
| `vss` | Use | [ArmsMuseum](https://sketchfab.com/3d-models/special-sniper-rifle-vss-vintorez-4d5d8c1b7b79429abfa4816f18330089) (`vss--alt`) | CC0 | 35.9k | 37 | 2048 PBR | Below 4096; preview render showed a watermark, check the maps. Includes PSO-1. |
| `vss` | Part donor | [DU1701](https://sketchfab.com/3d-models/low-poly-vss-vintorez-d4a6495a9b5649668dc9e6e3c8d47eac) (`vss`) | CC-BY | 11.9k | 33 | none |  |
| `rfb` | Use | [Bearworx3D](https://sketchfab.com/3d-models/keltec-rfb-nightforce-atarc-1-8x24-3e52b5d704e34a739b8f092a75cf7d9d) (`rfb--alt`) | CC-BY | 219k | 24 | 4096 PBR | Heavy decimation; keep one barrel length; scope is a separate optic. |
| `rfb` | Part donor | [GoldbergR](https://sketchfab.com/3d-models/keltec-rfb-low-poly-ca40d0be52644e9592affc5a397d7039) (`rfb`) | CC-BY | 19.2k | 36 | none |  |
| `sr25` | Geometry base | [notcplkerry](https://sketchfab.com/3d-models/low-poly-kac-sr-25-delta-force-carbine-7c163b2e0030403b81d5933380cf6c49) (`sr25--alt`) | CC-BY | 12.6k | 19 | none | Receiver node is named for a different rifle: verify shape against photos. Low poly. |
| `sr25` | Part donor | [TastyTony](https://sketchfab.com/3d-models/low-poly-sr-25-81976c51d61543a288cf135fd7485951) (`sr25`) | CC-BY | 13.7k | 13 (171 shells) | none | Check calibre variant. |
| `mp5a5` | Use | [windak](https://sketchfab.com/3d-models/mp5-gun-dfed0a5311664ee5b24524558c464fd6) (`mp5a5--alt`) | CC-BY | 11.8k | 43 | 2048 PBR | Low poly; author notes messy UVs. |
| `mp5a5` | Reject | [FoFLaFe](https://sketchfab.com/3d-models/mp5a5-weapon-free-3d-model-ad60556970a84f6f8dd92549e077e903) (`mp5a5`) | CC-BY | 41.4k | - | - | Likely game rip (mesh naming and maps). |
| `vector45` | Use | [RobinVandenberghe](https://sketchfab.com/3d-models/kriss-vector-47e55aeceb8d441493f77330a33d28b8) (`vector45`) | CC-BY | 36.1k | 28 | 4096 PBR | Confirm Gen II features. |
| `vector45` | Backup | [javadbayat](https://sketchfab.com/3d-models/kriss-vector-free-model-1b7df7e6c61544ac8d55201f953c32af) (`vector45--alt`) | CC-BY | 56.9k | 29 | 2048 PBR |  |
| `p90` | Use | [selfishly_gray](https://sketchfab.com/3d-models/fn-p90-lowpoly-model-af2274dbed31422eb7142d354424bcba) (`p90--alt`) | CC-BY | 19.2k | 1 (43 shells) | 4096 PBR | Split magazine, trigger, safety, charging handles. |
| `p90` | Part donor | [DU1701](https://sketchfab.com/3d-models/low-poly-fn-p90-150101751e824b7fb83139caf1266f09) (`p90`) | CC-BY | 8.3k | 13 | none | Parts already separate. |
| `mp7a2` | Use | [Trinitite_Studio](https://sketchfab.com/3d-models/hk-mp7-a1-27cd4b48fb14451c86adad4c559082d6) (`mp7a2--alt`) | CC-BY | 32.5k | 90 | 4096 PBR | A1, not A2; author says not fully accurate. |
| `mp7a2` | Part donor | [DU1701](https://sketchfab.com/3d-models/low-poly-hk-mp7-a1-4715a09c0d054bdba7c0fbf0929a9878) (`mp7a2`) | CC-BY | 18.0k | 27 | none | A1. |
| `vityaz` | Use | [suspensy](https://sketchfab.com/3d-models/pp-19-01-vityaz-287f3860179e4c5ca8e7d9590b3a631b) (`vityaz--alt`) | CC-BY | 47.9k | 104 | 2048 PBR | Below 4096; merge small parts. |
| `vityaz` | Part donor | [DU1701](https://sketchfab.com/3d-models/low-poly-pp-19-01-vityaz-07a5b27f3e5449f79bd1b4ad9e69e615) (`vityaz`) | CC-BY | 15.7k | 23 | none |  |
| `apc9k` | Use | [Falxxx](https://sketchfab.com/3d-models/apc9k-3249d52f8a6a445b9d434615bf700805) (`apc9k`) | CC-BY | 12.2k | 18 | 2048 PBR, 1 material | Student piece; not the Pro variant; low poly. |
| `mpx` | Geometry base | [DU1701](https://sketchfab.com/3d-models/low-poly-sig-sauer-mpx-f463e09df70f4aa39bb896ede6af3cda) (`mpx`) | CC-BY | 12.2k | 21 | none | Low poly; needs UVs and full PBR. |
| `mpx` | Shape reference | [energus](https://sketchfab.com/3d-models/sig-sauer-mpx-9458e98bb37b4055ba5e32d296bf36bd) (`mpx--alt`) | CC-BY | 29.2k | merged | none |  |

## Attachments

New ids:

| id | verdict | source (download dir) | licence | tris | mesh parts | textures | quality gaps |
|---|---|---|---|---|---|---|---|
| `holo_mag` | Use | [raimeiyonke](https://sketchfab.com/3d-models/eotech-g33sts-7dc1bbbd757a495f960e697752841da9) (`holo_mag`) | CC-BY | 4.2k | 3 | 2048 PBR | G33 magnifier only; pair with the pack holo. |
| `prism_4x` | Extra (in pack) | [GC_3D_ART](https://sketchfab.com/3d-models/acog-scope-286f48a9123c4f05be81147c85f8d0d7) (`prism_4x`) | CC-BY | 71.2k | 1 | 4096 PBR | Heavy. |
| `lpvo_1_10` | Use | [max.zolot](https://sketchfab.com/3d-models/lpvo-orion-scope-13ce4a2d4cc0463eb660f82d771f219e) (`lpvo_1_10`) | CC-BY | 60.7k | 24 | 2048 PBR | Decimate; add lens and reticle material. |
| `scope_7_35` | Use | [Ebethrone](https://sketchfab.com/3d-models/night-force-scope-8348839d996f4cf9a7443f92b92d10c8) (`scope_7_35`) | CC-BY | 7.4k | 1 | 4096 PBR | Generic long-range shape; accuracy unchecked. |
| `thermal` | Use | [Christoper_Null](https://sketchfab.com/3d-models/sector-optics-riflescope-g1t3-thermal-imager-0669520d3be74a88a82176cdc00f8172) (`thermal`) | CC-BY | 32.6k | 27 | 4096 PBR | Screen material needed. |
| `canted_dot` | Use | [417000](https://sketchfab.com/3d-models/trijicon-rmr-6aaefa669d9d4e65890f6d9f18abf0f3) (`canted_dot`) | CC-BY | 3.6k | 2 | 4096 colour only | Needs roughness/metal; check the 45 degree mount. |
| `muzzle_brake, flash_hider, compensator` | Geometry base | [DU1701](https://sketchfab.com/3d-models/low-poly-muzzle-device-set-07f62ec5ca604446848d1a0238b11f1d) (`muzzle_brake`) | CC-BY | 2.6k | 13 | normal only | Set of brakes, flash hiders and cans in three calibres; needs PBR. |
| `stubby_grip` | Flagged, do not use | [artist_dudu](https://sketchfab.com/3d-models/tango-down-stubby-grip-8b676e29ee0e46f1a4948aa5ad3a45c8) (`stubby_grip`) | CC-BY | 2.8k | 1 | 2048 | Made for a game add-on; model our own. |
| `bipod` | Geometry base | [GoldbergR](https://sketchfab.com/3d-models/harris-bipod-low-poly-daa7dd1e247e453496974a5d252396f4) (`bipod`) | CC-BY | 4.8k | 23 | none | Legs separate; needs PBR. |
| `gl_m320` | Geometry base | [GoldbergR](https://sketchfab.com/3d-models/m320-grenade-launcher-low-poly-7516454a891944b3bae3a5be293457b1) (`gl_m320`) | CC-BY | 6.4k | 11 | none | Needs PBR; verify trigger and breech nodes. |
| `masterkey` | Use | [linx_567](https://sketchfab.com/3d-models/kac-masterkey-efed8b5fa8714f9a88868c1348766a53) (`masterkey`) | CC-BY | 9.0k | 2 | 4096 PBR | Pump and trigger not separate. |
| `laser_ir` | Use | [martintruong](https://sketchfab.com/3d-models/peq-15-10297c09417949e8ac10ea6ededee68b) (`laser_ir`) | CC-BY | 6.6k | 1 | 1024 | Below the texture target. |
| `flashlight` | Use | [mbvisuals1](https://sketchfab.com/3d-models/surefire-m600df-game-ready-flashlight-c04c7a9b2f8346bd90c3938b0af8024a) (`flashlight`) | CC-BY | 12.1k | 6 | 2048 PBR |  |
| `drum_mag` | Geometry base | [notcplkerry](https://sketchfab.com/3d-models/low-poly-308-drum-magazine-4acf799d7ec04383ae664937224d3537) (`drum_mag`) | CC-BY | 1.0k | 2 | none | .308 drum, very low poly. |
| `stock_skeleton` | Use | [Socksthecat](https://sketchfab.com/3d-models/ar15-m4-m16-sniper-rifle-stock-98cda92940374da49c55d62f3b2f5a2a) (`stock_skeleton`) | CC-BY | 2.7k | 6 | 2048 PBR |  |
| `grip_stippled` | Geometry base | [BCRE](https://sketchfab.com/3d-models/magpul-moe-k2-grip-7b074f2ce4c7499b84d0c7bd6f1cdbf0) (`grip_stippled`) | CC-BY | 344 | 1 | none | Very low; likely remodel. |

| id | verdict | note |
|---|---|---|
| `red_dot`, `holo`, `prism_3x`, `scope_6x`, `suppressor`, `vertical_grip`, `angled_grip`, `laser`, `extended_mag` | Keep | Already in the pack. |
| `barrel_short`, `barrel_heavy`, `barrel_suppressed`, `barrel_fluted` | Must model | Derive per gun from its barrel. |
| `breacher` | Must model | No model found. |
| `fast_mag` | Must model | Magazine coupler. |
| `stock_precision` | Must model | No model found. |
| `stock_none` | Must model | End cap or bare buffer tube. |

## Reference for modelling

FAMAS G2 ([Wikipedia](https://en.wikipedia.org/wiki/FAMAS)): overall length 757 mm, barrel 488 mm, 5.56x45, weight 3.8 kg, 30-round STANAG magazine, trigger guard covering the whole grip. Width and height: no source found.

Photos are for reference only, not for textures.

| subject | photo | licence |
|---|---|---|
| FAMAS F1 against G2 drawing | [FAMAS-F1 vs G2](https://commons.wikimedia.org/wiki/File:FAMAS-F1_vs_G2.svg) | CC BY-SA 2.0 fr |
| FAMAS G2 parts drawing | [FAMAS-G2 parts assembled](https://commons.wikimedia.org/wiki/File:FAMAS-G2_parts_assembled.svg) | CC BY-SA 2.0 fr |
| FAMAS G2 in use | [5th Marines train with French marines 130522-M-PD728-572](https://commons.wikimedia.org/wiki/File:5th_Marines_train_with_French_marines_130522-M-PD728-572.jpg) | Public domain |
| FAMAS G2 in use | [Operation Enduring Freedom - djibouti2](https://commons.wikimedia.org/wiki/File:Operation_Enduring_Freedom_-_djibouti2.jpg) | Public domain |
| Bren 2 in 7.62x39 | [GIGN CZ BREN 2 in 7](https://commons.wikimedia.org/wiki/File:GIGN_CZ_BREN_2_in_7.62%C3%9739mm.jpg) | CC BY-SA 4.0 |
| Bren 2 receiver (5.56), left | [CZ BREN 2 5,56x45 left](https://commons.wikimedia.org/wiki/File:CZ_BREN_2_5,56x45_left.jpg) | CC0 |
| Bren 2 receiver (5.56), right | [CZ BREN 2 5,56x45 right](https://commons.wikimedia.org/wiki/File:CZ_BREN_2_5,56x45_right.jpg) | CC0 |
| HK416A5, short barrel | [HK416A5 SB in Dutch service special forces](https://commons.wikimedia.org/wiki/File:HK416A5_SB_in_Dutch_service_special_forces.png) | CC BY-SA 4.0 |
| HK416A5, long barrel | [HK416A5 LB in Dutch service](https://commons.wikimedia.org/wiki/File:HK416A5_LB_in_Dutch_service.png) | CC BY-SA 4.0 |

No reference photos were collected for the variant gaps of `mp7a2` (A2) and `apc9k` (Pro).

## Recommended order

1. Integrate the textured models, cleanest first: `m4a1`, `ak12`, `vector45`, `vityaz`, `mp7a2`, `p90`, `rfb`, `vss`, `mp5a5`, `aug_a3`, `hk416a5`, `apc9k`, `g28`.
2. Model `famas_g2` from the F1 base.
3. Build `bren2`'s 7.62x39 magwell and magazine and texture it.
4. Texture the other geometry bases: `m7`, `scar_h`, `mpx`, `mk14_ebr`, `sr25`, `mcx_rattler`.
5. Variant fixes: `hk416a5` A5, `mp7a2` A2, `apc9k` Pro.
6. Missing attachments: barrels, `breacher`, `stock_precision`, `fast_mag`, `stock_none`, `stubby_grip`.

## Other sources

| source | result |
|---|---|
| Poly Haven | No modern firearms or attachments. |
| OpenGameArt | Only low-poly or voxel guns; none usable. |
| Wikimedia Commons | Reference photos only. |
| Smithsonian 3D | Queries for "rifle" and "submachine" returned nothing. |
| BlendSwap | Not searched: the search page returned no results without a browser. |

