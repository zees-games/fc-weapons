<p align="right"><a href="../README.md">← Back to README</a></p>

# Weapon review, gun by gun

A review by eye of the frames `tools/anim_review.sh` of the game writes, first person (FP) and third person (TP),
for every weapon with its own art. It sits beside [anim-review-results.md](anim-review-results.md), which holds the
measured clips. A weapon is **ready** only when its frames are from the present art, no defect is left in its row and
three fresh judge passes find nothing.

`frames`: **first** = first run of 2026-12-27 (weapons 85ed4a57); **second** = run of the afternoon of 2026-12-27;
a last run (14 guns, five clips each) took 60 of 70 clips through the measured checks. Its ten failures were mk23 and
desert_eagle held over 1 m out by a limit since removed; those two need a new capture.
The view rules changed after these runs (one hip size for all, arms hidden when aimed), so every ADS verdict below must be seen again. TP is the player's own shown body, not a remote player.

No weapon is ready yet.

## Shared defects

| defect | seen on | state |
|---|---|---|
| hands leave the grip and jump on draw and holster | nearly every two-handed gun, knife, grenades | fixed in the arms library, which ships with its next tag: the draw, and a deeper stow for the end of the holster (on ten guns the hand left the grip by 0.10-0.17 m; in a run with the stow none does) |
| both elbows jump 0.08 m late in the draw | bren2 | fixed: the lean of the arms turned at once, now it turns as gently as it grows; passes in the last run |
| laser clips: pale bare arms, green net sleeves, "mesh Arm" | every `fit_*` and laser clip of the first run | not art: the capture ran an arms library too old for the game; frames invalid |
| fingertips through the pistol grip, hands too high or low | five_seven, mk23, desert_eagle, rhino60 | grip sockets measured again; seen good |
| firing hand beside the grip: the art row gave no grip point, so it was guessed from the outline | m17, m590a1, mrad, m107a1, saiga12k | fixed: grip points measured from the model; seen held right in idle, ADS and reload |
| TP inspect lifts a long gun across the face | nearly every long gun | fixed: at the chest on all six guns of the second run |
| TP aim leaves a scoped rifle at the hip | sniper, marksman, mrad, charge_rifle | fixed in the game's figure; seen shouldered on sniper |
| TP draw and holster: the free arm is held straight out, empty | most long guns, all pistols | fixed in the figure's support hand; to be seen in a new capture |
| metal, sights and dark polymer washed pale blue-white | see rows | the view's own light is white under a blue sky; a warmer light is in test |
| a puff of the own shot floats in the view | smg, carbine, m249, apc9k, vss, vector45, vityaz, mp5a5, minigun | fixed in the capture tool; to be seen in a new capture |
| no bolt or slide motion on a shot | scar_h, mpx, sr25, mk14_ebr, mcx_rattler, m7, m1014, saiga12k, m107a1 | cycle added, checked by the self-test |
| no bolt or slide motion: the model has no moving bolt | aug_a3, rfb, famas_g2, bren2, machine_pistol, bullpup, battle_rifle, drum_shotgun, lmg, vss, m27, m250 | bolt cut out of the body and worked by every shot, all but rfb (sealed, ejects forward: nothing outside to move); seen in side renders on all but lmg and vss, a new capture is due |
| other players never see aiming down sights | all | open: aiming is not sent to other players |

## Rifles

| weapon | frames | good | defects |
|---|---|---|---|
| rifle | second | hands in idle, draw, inspect and reload; TP hold and shouldered ADS | receiver light grey, should be near black; support thumb beside the sight in ADS; support hand jumps 0.03 m as it takes and leaves the magazine |
| battle_rifle | first | reload, hands | metal slightly washed out; no bolt |
| ak12 | first | finish, ADS picture, TP hold | glove large at the bottom centre in ADS; gun jumps in sprint |
| hk416a5 | first | finish, magazine change | bright blue-white patches on the stock tube and lower |
| m4a1 | first | | metal washed grey-blue; only an invalid laser clip looked at |
| aug_a3 | first | tan stock and polymer | sights and rail pale blue; trigger hand open and off the grip in the reload; ADS shows the back of the stock; charging handle cream |
| carbine | first | receiver, TP hold | buffer tube and castle nut blue-white; rear ring not readable in ADS; magazine pale |
| bullpup | first | detail, finish | blue rail patches; fingertips through the grip loop; small sight picture |
| burst_rifle | first | ADS, magazine change | receiver plain mid-grey; white mark on the stock; front sight pale |
| m27 | none | | own model landed after the runs; bolt seen moving in a side render |
| rfb | first | finish, TP hold | sights pale blue; stock back fills ADS; support hand out of view through the reload; no bolt |
| charge_rifle | first | panel detail, scope picture | receiver pale lavender |
| scar_h | second | tan and black finish, both hands, ADS, TP hold | hand leaves the grip late in the holster (0.165 m); support arm steps as it takes the magazine |
| bren2 | second | dark finish, silhouette, TP | firing hand loose on the grip; ADS metal blue-grey; hand off the grip late in the holster; support hand steps in the reload |
| famas_g2 | second | silhouette, ADS, TP | firing fingers stand open; hand off the grip late in the holster |
| mk14_ebr | second | chassis, TP hold and ADS | support grip moved back, to be seen in a render; firing hand open below the grip; hand off the grip late in the holster; cases large |
| mcx_rattler | second | tan and black finish, short outline, TP ADS | support hand low by the magazine well; finger jumps in holster and reload |
| m7 | second | tan finish, TP hold and ADS | support grip moved back, to be seen in a render; sights and buffer tube pale blue; cases large; hand off the grip late in the holster |

## Marksman and sniper rifles

| weapon | frames | good | defects |
|---|---|---|---|
| sniper | second | hands, scope picture, bolt worked by hand, loading by cartridge, TP ADS |  |
| marksman | first | stock, scope picture | in the bolt cycle the hand holds the bolt handle away from the receiver |
| vss | first | thumbhole hold; yellow laminated wood matches the photo | receiver blue-grey, black in the photo; trigger glove covers the lower centre in ADS, rear sight not readable; no bolt |
| g28 | first | ADS, magazine change | stock cream, tan-brown in the photo (the golden receiver matches it); rear sight pale blue |
| sr25 | second | hands wrap the grip, TP ADS shouldered | body crushed to near black with pale edge lines; no suppressor, the reference has one; TP idle holds it across the hips, not at the chest; finger jumps in holster, ADS and reload |
| mrad | second | tan chassis, long outline, TP ADS shouldered | firing hand crosses over the stock in ADS; sights blue; TP idle low at the hips; support hand steps in the reload |
| m107a1 | second | size and brake read right, TP | ADS clear above the sight since 2026-12-27; one bipod leg blue and mesh-like; TP idle low at the hips; support hand steps in the reload |

## Submachine guns

| weapon | frames | good | defects |
|---|---|---|---|
| smg | second | ADS ring and post, TP ADS | pale grey, should be dark; support hand off to the side at the front in ADS; hand off the grip late in the holster |
| mp5a5 | first | ADS ring and post | fixed stock where the A5 has a sliding one; pale receiver |
| mp7a2 | first | body, ADS, flash and cases | rails, pins and magazine bright silver; sights pale blue |
| apc9k | second | hands, black receiver, ADS ring, TP hold, ADS and inspect | sights pale blue; TP support arm stretched past the gun in the reload; inspect holds the gun 1.01 m out; stock to be compared with a photo |
| vityaz | first | receiver, hands | too much white edge wear on the stock; small cluttered sight picture |
| vector45 | first | finish, hands, ADS | sights pale blue; bright muzzle device |
| p90 | first | support hold, flash | whole body pale grey-blue, should be black |
| machine_pistol | second | foregrip hold, TP ADS | receiver pale blue-grey |
| mpx | second | outline, TP ADS | very dark with pale edges; support hand low by the magazine; hand off the grip late in the holster |

## Pistols

| weapon | frames | good | defects |
|---|---|---|---|
| pistol | second | two-hand hold, TP hold and ADS | pale silver; support hand steps in the reload |
| five_seven | second | dark finish, hands on the grip, TP hold, ADS and reload | support hand jumps in the reload and holster; stands large in the view (hip size lowered, to be seen) |
| mk23 | second | finish, dot sights, reload, TP | black grip merges with the glove; support hand steps in the reload |
| desert_eagle | second | TP hold and ADS, reload | whole gun blue-white and glassy; support hand steps in the reload |
| m17 | second | hands on the grip in idle, ADS and reload | frame glossy pink-tan, should be matt coyote |
| revolver | second | grip, ADS picture, cylinder opens and rounds ride it | support hand a little left of the grip in ADS |
| rhino60 | second | metal, wood, cylinder reload, all clips pass | wood grip fills the bottom centre of ADS; forearm crosses the view in the reload |
| derringer | second | breaks open and is loaded, two-hand hold, TP | pale silver; sights hard to read; fingers jump in the holster (0.095 m) |

## Shotguns

| weapon | frames | good | defects |
|---|---|---|---|
| shotgun | first | ADS, shells by hand | receiver and barrel very pale; trigger hand behind the grip; pump held by the fingertips |
| drum_shotgun | first | foregrip hold, drum change, cases | mottled green-grey receiver; trigger hand open, not on the grip; no bolt |
| m1014 | second | both hands, TP hold and ADS | ADS clear above the sight since 2026-12-27; hand off the grip late in the holster |
| m590a1 | second | pump hold, TP ADS | sights pale translucent blue; receiver fills ADS |
| saiga12k | second | hands, reload, TP, all clips pass | ADS clear above the sight since 2026-12-27 |

## Machine guns and heavy weapons

| weapon | frames | good | defects |
|---|---|---|---|
| m249 | second | hands, cover, belt, cases and links, TP | blue-white mottled receiver; carry handle and rear sight clutter ADS; gun low with the support hand barely on it late in the draw |
| pkp | first | cover, box and belt change | saturated green box; bright rear sight; index finger straight out, hand off the grip; arm smeared in reload and inspect; close parts fill ADS |
| minigun | first | finish, TP hip hold | both hands meet at one point under the gun; pale box; ADS centre clear since 2026-12-27; TP draw hangs the gun at the feet |
| launcher | first | wood, tube, rocket loaded by hand, TP | ADS clear since 2026-12-27; TP front hand beside the tube |
| beamer | first | shell detail | ADS clear above the sight since 2026-12-27; stray blue glow at the lower left; TP draw hangs the gun at the leg |
| lmg | second | cover opens and the belt is handled, hands wrap the grip, TP | receiver sides pale grey; belt rounds move on the left while firing but are gone at rest; lower sleeve greenish; bolt cut out and worked, but no travel seen from the right side |
| m250, negev_ng7 | none | | own models landed after the runs |
| quad_launcher, grenade_launcher | none | | |

## Hand weapons

| weapon | frames | good | defects |
|---|---|---|---|
| knife | first | blade, hold | both arms spread wide in the TP swing |
| frag | first | body, hold | |
| sticky | first | hold | wind-up added, to be seen in a capture; TP arm hardly moves in the throw |
| flash, smoke, incendiary | none | | |

axmc, ksg, m26_mass, dvl10, javelin, stinger, mgl_m32 and claymore: no frames, not reviewed.

fists, shiv, hatchet, mallet, pickaxe and spade are retired in the game (each gives the knife), so they have no clips.
