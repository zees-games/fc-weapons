<p align="right"><a href="../README.md">← Back to README</a></p>

Candidate models for the modern machine guns, sniper rifles, shotguns, pistols and launchers, searched 2026-12-27. Nothing here is integrated yet. Downloads are in `/home/gamedev/scratch/fcw-modern-src/<id>/<dir>/` on the build VM, each with `source.json`; `<id>/source.json` indexes them.

**How far this was checked:** licence and author from the model page; tris, mesh parts and textures read from the downloaded file; game rips judged from uploader, description, tags, node and texture names. Accuracy was not measured against the real item (judged from names, descriptions and part lists only), and no moving part was tested in an animation. "PBR" means base colour, normal and metal-rough maps.

## Summary

| items (26) | count | ids |
|---|---|---|
| Textured model, usable (gaps listed below) | 17 | m249, pkp, mrad, m107a1, dvl10, m1014, m590a1, saiga12k, m17, five_seven, mk23, desert_eagle, rhino60, javelin, stinger, mgl_m32, claymore |
| Textured close relative, needs remodelling | 2 | m27, ksg |
| Must model | 7 | m250, negev_ng7, axmc, m2010, glock18c, m26_mass, carl_gustaf |

Only desert_eagle, rhino60, mk23 and m17 arrive with named moving parts that look close to the model contract; everything needs origin, scale, sockets and node names checked.

## Items

All downloads are CC-BY 4.0, so each author must be credited. None is CC BY-SA.

| id | verdict | source (dir) | tris | parts | textures | quality gaps |
|---|---|---|---|---|---|---|
| `m249` | Use | [ArtDmitriyK](https://sketchfab.com/3d-models/m249-b1e60faa37de4461822103fe38e5c9ce) (`b1e60faa`) | 18.7k | 1 | 4096 PBR | Single mesh: cut mag box, feed cover, bolt, trigger, bipod. |
| `m249` | Backup | [leondp](https://sketchfab.com/3d-models/m249-diy-builds-2-c489c3bf18ee487186469cca48b56c82) (`c489c3bf`) | 130k | 5 | 4096 PBR | Two custom builds, non-standard furniture. |
| `m250` | Must model | [GoldbergR](https://sketchfab.com/3d-models/sig-sauer-xm250-low-poly-3742ed3c96894da69a9f6cb236f93977) (`3742ed3c`) | 26.8k | 1 | none | Blockout base only. |
| `pkp` | Use | [chipmunkman](https://sketchfab.com/3d-models/pkp-pecheneg-ee7b308b1a7d45479776aa1ca57faf0f) (`ee7b308b`) | 8.9k | 6 | 4096 PBR | Low-poly detail; no description on the page; verify parts. |
| `negev_ng7` | Must model | [GoldbergR](https://sketchfab.com/3d-models/iwi-negev-ng-5-low-poly-3d4b81d541ce44c4b44fc5f7739361ea) (`3d4b81d5`) | 30k | many, incl. belt | none | It is the 5.56 NG5, not the 7.62 NG7. Base only. |
| `m27` | Adapt | [r4m](https://sketchfab.com/3d-models/hk-416-a7-free-download-a16768f0ffa24737a4fe324a411cfbd9) (`a16768f0`) | 30k | upper, sights | 4096 PBR | 416 A7; needs the 16.5 in heavy barrel and M27 furniture. Same mesh as the `hk416a5` candidate in the rifles list, so make them visibly differ. |
| `axmc` | Must model | [Mortavex](https://sketchfab.com/3d-models/l115a3-3b732b97c72440229c17b78e565f965e) (`3b732b97`) | 196k | rifle, scope | 4096 PBR | Older L115A3 pattern: no folding chassis, no moving parts. Partial reference mesh. |
| `mrad` | Use | [OBurgosH](https://sketchfab.com/3d-models/barret-mk22-sniper-rifle-5c294d84a88049f2a7bb0ff5dfcc71fb) (`5c294d84`) | 75.7k | 3 (by material) | 2048, partial | Cut all moving parts; retexture (normal map on 1 of 3 materials). |
| `m107a1` | Use | [Gintoki1234](https://sketchfab.com/3d-models/barrett-m82-optimized-af16e974a47e463989311bcda6f51f87) (`af16e974`) | 51.5k | mag, scope, rounds; skinned | 4096 PBR | Is an M82A1: needs the M107A1 muzzle brake and details. |
| `dvl10` | Use | [Narni_Tchereskov](https://sketchfab.com/3d-models/dvl-10m1-saboteur-40lw-7373120bdf684c7c96a6fef7c9fe05a3) (`7373120b`) | 126k | 17, incl. mags | 4096 PBR | Decimate; nodes are numbered. Suppressed M1 variant. |
| `m2010` | Must model | [swagmasterkaan](https://sketchfab.com/3d-models/low-poly-remington-msr-50c2934038004ebf8d7508f3f78f49fd) (`50c29340`) | 12k | - | none | It is the MSR, not the M2010. Proportion reference only. |
| `m1014` | Use | [Se_Oscar_Ya](https://sketchfab.com/3d-models/benelli-m4-7f88ac8b30084142b74443bfd173b33d) (`7f88ac8b`) | 29.5k | 3 | 4096 PBR | Cut bolt, trigger, loading gate. |
| `m1014` | Backup | [drcrazzie](https://sketchfab.com/3d-models/shotgun-benelli-m4-super-90-14-a4cb85ebf36c40f9af47dd3e38d340a2) (`a4cb85eb`) | 31k | 2 | 4096 PBR | Same. |
| `m590a1` | Use | [haoliu95](https://sketchfab.com/3d-models/mossberg-590-mariner-dc5b2d69587344229b60b1a7dbe07a81) (`dc5b2d69`) | 19k | receiver, furniture | 4096 PBR | Silver Mariner finish must become parkerised black; cut the pump. |
| `saiga12k` | Use | [dsamuta](https://sketchfab.com/3d-models/komrad-12-saiga-12-2bd3f94f5ba34188a7dfb02fe45445c1) (`2bd3f94f`) | 22k | 11 named | 2048 PBR | Komrad variant; below the 4096 target. |
| `saiga12k` | Backup | [Badboy17Aiden](https://sketchfab.com/3d-models/saiga-12-3041f2a1a2c842e9a781cfdafbb82627) (`3041f2a1`) | 390k | one material | 2048 | Far too heavy. |
| `ksg` | Adapt | [3D-Models-Geek](https://sketchfab.com/3d-models/kel-tec-ks7-3c5981de236446f09c40e717236d9b87) (`3c5981de`) | 14.6k | skinned, animated | 2048 PBR | KS7: one tube and a carry handle; KSG has twin tubes and no handle. |
| `ksg` | Shape reference | [TastyTony](https://sketchfab.com/3d-models/low-poly-keltec-ksg-6a49a720a5c44ce2acee91d094d6e03d) (`6a49a720`) | 4.5k | armature | none | Very low poly. |
| `m26_mass` | Must model | [TastyTony](https://sketchfab.com/3d-models/low-poly-m26-mass-eaa3309039cb496ca4f076c131bd315b) (`eaa33090`) | 5.6k | 11 nodes | none | Blockout base. |
| `m26_mass` | Different item | [linx_567](https://sketchfab.com/3d-models/kac-masterkey-efed8b5fa8714f9a88868c1348766a53) (`efed8b5f`) | 9k | - | 4096 PBR | Masterkey, not the M26; only useful as a separate mount. |
| `m17` | Use | [haoliu95](https://sketchfab.com/3d-models/p320-xcarry-pro-8232818a45964df5a2bad1c8f145beff) (`8232818a`) | 47.8k | trigger, slide release, slide, safety, mag, frame, barrel | 4096 PBR | P320 XCarry: recolour to coyote and match the M17 slide and sights. |
| `m17` | Backup | [paxantriu](https://sketchfab.com/3d-models/sig-sauer-m17-standart-upgrade-ee895b5045914472bf31d4fc7043e390) (`ee895b50`) | 26k | 43 numbered | 4096 PBR | Nodes need identifying. |
| `glock18c` | Must model | [Hollow_Soul_09](https://sketchfab.com/3d-models/glock-3-8dda23daef7b45bf809da5e95d5f182b) (`8dda23da`) | 10k | - | 1024, base only | Below target; reference only. |
| `five_seven` | Use | [simon_fischer](https://sketchfab.com/3d-models/fn-five-seven-4583bf36ff2644e2800b6719fac274dc) (`4583bf36`) | 6.8k | 1 | 4096 PBR | Low detail; blue-grey finish; cut slide, mag, trigger. |
| `mk23` | Use | [Firewarden](https://sketchfab.com/3d-models/socom-mark-23-phase-ii-369ef7a30b54460eb5a9f6cef5ba4928) (`369ef7a3`) | 41.8k | frame, slide, trigger, barrel, mag, mag release, slide stop, hammer, cocking lever, safety | 4096 PBR | None seen beyond contract checks. |
| `desert_eagle` | Use | [ELIZION](https://sketchfab.com/3d-models/desert-eagle-cabde59f5cf24effaf80536e35d04e95) (`cabde59f`) | 13k | 28 named | 4096 PBR | Modest tri count. |
| `rhino60` | Use | [Sasima](https://sketchfab.com/3d-models/chiappa-rhino-60ds-c652d5885a7042b28cb6dc8d763d7db8) (`c652d588`) | 34.6k | 42 named, incl. cylinder | 8192 PBR | Downscale textures to tiers. |
| `carl_gustaf` | Must model | none | - | - | - | Only a rip and untextured meshes of unknown origin found. |
| `javelin` | Use | [rociomichiojeda](https://sketchfab.com/3d-models/javelin-148-fgm-59d3279712c1474287e551fdb0f103eb) (`59d32797`) | 7k | 5 | 2048 PBR | Low detail; CLU needs work. |
| `stinger` | Use | [xFORTUNAx](https://sketchfab.com/3d-models/fim-92-stinger-manpads-launcher-and-missile-f03b574e2907406399925efb401b0073) (`f03b574e`) | 10.9k | caps, grip, IFF, sight, strap, tube, missile | 4096 PBR | Modest tri count. |
| `mgl_m32` | Use | [jesamabin](https://sketchfab.com/3d-models/milkor-mgl-6e5c9821d77c46f1bbcdfcdea0ff742e) (`6e5c9821`) | 47.8k | 4 (front, back) | 4096 PBR | Cut cylinder and trigger; no description on the page. |
| `claymore` | Use | [Tnkii](https://sketchfab.com/3d-models/claymore-mine-0ab9698d824b4c56a2728e5edea90aa4) (`0ab9698d`) | 44k | 1 | 4096 PBR | Heavy for a mine: decimate; split legs if they animate. |

## Rejected

Do not reuse these Sketchfab uids, whatever licence tag they carry.

| reason | uid prefix (item) |
|---|---|
| Game rip (description, tags, node, material or texture names) | 2f2cce62 (saiga12k), 5b9a0718 18dac014 49785b25 (negev_ng7), 80f27249 (m249), e5d271cf (pkp), c12b3eb7 (axmc), 5256b50f (dvl10), f974aabc (mgl_m32), d8fe79b6 (javelin), e1ba2be4 (carl_gustaf), 6ad968a9 (m107a1), 4bdb0ab5 (m27) |
| Tagged "noai" by the author | d61db68a (stinger) |
| Wrong gun (it is an AW50) | b7d18756 (axmc) |
| Untextured, 10.9M faces, unknown origin | 23f1a8f6 (carl_gustaf) |

Also searched with nothing matching: Poly Haven (generic pistol and rifle only), OpenGameArt (generic packs only), BlendSwap and Smithsonian 3D (via web search).

## Reference photos for modelling

Wikimedia Commons; open as `https://commons.wikimedia.org/wiki/File:<name>` with spaces as underscores. Reference only unless marked PD or CC0; recheck the licence on the file page before using any pixel.

| id | files (licence) |
|---|---|
| `m250` | `SIG Sauer XM250.png`, `XM250 automatic rifle.jpg`, `XM250.jpg`, `XM250 with XM157.jpg`, `XM250 Cold Regions Test Center.jpg` (all PD) |
| `negev_ng7` | `Able Company Paratroopers Conduct Machine Gun Range with Cypriot Troops (7643241).jpg`, also 7643242 and 7643248 (PD); `Iron-Swords--Negev-NG7-machinegun-0001c.jpg`, `SoI--IDF-Negev-NG7.jpg` on Wikipedia (licence unchecked) |
| `axmc` | `Accuracy International AXMC.jpg` (CC0); `Accuracy International AX338 - Dutch Army.jpg` and its numbered set (CC BY-SA 4.0) |
| `m2010` | `XM2010 November 2010.jpg`; `170608-A-IY962-005 - Battle Group Poland M2010 Enhanced Sniper Rifle Training (Image 5 of 8).jpg`, series 001-007 (all PD) |
| `glock18c` | `MarineCorpsGlock18.jpg`, `Taking aim in preparation for Fuerzas Comando 2014 140721-A-UO630-001.jpg` (PD); Category:Glock 18 |
| `m26_mass` | `18th Military Police Brigade M26 Mass Shotgun Range (9871974).jpg` to 9871978 (PD); Category:M26 Modular Accessory Shotgun System |
| `carl_gustaf` | `Spartan paratroopers fire the Carl Gustaf 84mm recoilless rifle system 161101-F-YH552-002.jpg` and -013 (PD); `Carl Gustaf 84 mm recoilless rifle M1 blueprint (1948-02-07).png`, `Hungary-2019.09.12 Carl-Gustaf-M4.jpg` (CC BY-SA 4.0) |
| `ksg` | `Kel-tec KSG1.jpg`, `Kel-tec KSG2.jpg` (CC BY 2.0); `Ksg.jpg` (CC BY-SA 3.0) |
| `m27` | `M27 SCO.jpg`, `M27 SDO.jpg`, `M27 IAR side profile.jpg` (PD) |
| `javelin`, `stinger` | Category:FGM-148 Javelin, Category:FIM-92 Stinger (PD photos in both) |

## Real dimensions

| id | dimensions | confidence |
|---|---|---|
| `m250` | 1063 mm with suppressor, barrel 445 mm, 6.8x51 | Wikipedia |
| `negev_ng7` | 1020 mm stock extended, barrel 508 mm | Wikipedia |
| `axmc` | .338, 27 in: 1250 mm, 1040 mm folded, barrel 686 mm, about 6.8 kg bare | maker datasheet 2017, via web search |
| `m2010` | 1181 mm, barrel 610 mm, 5.5 kg, .300 Win Mag | Wikipedia |
| `glock18c` | about 186 mm long, barrel 114 mm, height 138 mm, width 32 mm | from memory, verify |
| `m26_mass` | under-barrel 419 mm long, barrel 197 mm, about 1.4 kg | Wikipedia |
| `carl_gustaf` | 84 mm; M3 about 10 kg; M4 6.6 kg, about 950-1000 mm | Wikipedia; M4 length from memory |
| `ksg` | 663 mm, barrel 470 mm | from memory, verify |
| `m27` | barrel 419 mm (16.5 in) | from memory, verify |
| `javelin` | missile 1.1 m, launch tube 1.2 m, 127 mm diameter | Wikipedia |
| `claymore` | 216 x 124 x 38 mm curved body, 1.6 kg | Wikipedia |

**Plan stat to fix:** `dvl10` is not chambered in .408 CheyTac. The DVL-10M2 is listed in .308 Win and 6.5 mm cartridges, the suppressed M1 in .40 Lobaev Whisper, .308 Win and .338 Federal (third-party listings, no official sheet checked).

## Recommended modelling order

1. `glock18c`: small, common sidearm.
2. `m250`: has a blockout base and clear PD photos.
3. `carl_gustaf`: nothing to start from, simple shapes.
4. `axmc`: new chassis, barrel and receiver partly referenceable.
5. `m2010`.
6. `m26_mass`: base exists.
7. `negev_ng7`: base exists, most moving parts.

Then the two remodels, `ksg` and `m27`. Part cutting on the 17 usable models can run in parallel.
