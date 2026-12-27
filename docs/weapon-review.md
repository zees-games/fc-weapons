# Weapon review, gun by gun

A review by eye of the frames `tools/anim_review.sh` of the game writes, first person (FP) and third person (TP),
for every weapon with its own art. It sits beside [anim-review-results.md](anim-review-results.md), which holds the
measured clips. A weapon is **ready** only when its frames are from the present art, no defect is left in its row and
three fresh judge passes find nothing.

`frames`: **first** = first run of 2026-12-27 (weapons 85ed4a57); **old art** = the first run showed a stand-in that
has been replaced since, so nothing is judged. TP is the player's own shown body, not a remote player.

No weapon is ready yet.

## Shared defects

| defect | seen on | state |
|---|---|---|
| hands leave the grip and jump on draw and holster | nearly every two-handed gun, knife, grenades | fixed in the arms library (gs-sim 7d1f257), ships with its next tag |
| laser clips: pale bare arms, green net sleeves, "mesh Arm" | every `fit_*` and laser clip of the first run | not art: the capture ran an arms library too old for the game; frames invalid |
| fingertips through the pistol grip, hands too high or low | five_seven, mk23, desert_eagle, rhino60 | grip sockets measured again; to be seen in a new capture |
| TP inspect lifts a long gun across the face | nearly every long gun | keys lowered to the chest; to be seen in a new capture |
| TP aim leaves a scoped rifle at the hip | sniper, marksman, mrad, charge_rifle | fixed in the game's figure; to be seen in a new capture |
| TP draw: the free arm is held straight out, empty | most long guns, all pistols | open |
| metal, sights and dark polymer washed pale blue-white | see rows | open; the torch's whitening was fixed since, to be judged again |
| a puff of the own shot floats in the view | smg, carbine, m249, apc9k, vss, vector45, vityaz, mp5a5, minigun | fixed in the capture tool; to be seen in a new capture |
| no bolt or slide motion on a shot | scar_h, mpx, sr25, mk14_ebr, mcx_rattler, m7, m1014, saiga12k, m107a1 | cycle added, checked by the self-test |
| no bolt or slide motion: the model has no moving bolt | aug_a3, rfb, famas_g2, bren2, machine_pistol, bullpup, battle_rifle, drum_shotgun, lmg, vss | open: model work |
| other players never see aiming down sights | all | open: aiming is not sent to other players |

## Rifles

| weapon | frames | good | defects |
|---|---|---|---|
| rifle | first | wood, magazine change | receiver light grey, should be near black; support thumb beside the rear sight in ADS |
| battle_rifle | first | reload, hands | metal slightly washed out; no bolt |
| ak12 | first | finish, ADS picture, TP hold | glove large at the bottom centre in ADS; gun jumps in sprint |
| hk416a5 | first | finish, magazine change | bright blue-white patches on the stock tube and lower |
| m4a1 | first | | metal washed grey-blue; only an invalid laser clip looked at |
| aug_a3 | first | tan stock and polymer | sights and rail pale blue; trigger hand open and off the grip in the reload; ADS shows the back of the stock; charging handle cream |
| carbine | first | receiver, TP hold | buffer tube and castle nut blue-white; rear ring not readable in ADS; magazine pale |
| bullpup | first | detail, finish | blue rail patches; fingertips through the grip loop; small sight picture |
| burst_rifle | first | ADS, magazine change | receiver plain mid-grey; white mark on the stock; front sight pale |
| rfb | first | finish, TP hold | sights pale blue; stock back fills ADS; support hand out of view through the reload; no bolt |
| charge_rifle | first | panel detail, scope picture | receiver pale lavender |
| scar_h, bren2, famas_g2, mk14_ebr, mcx_rattler, m7 | old art | | |

## Marksman and sniper rifles

| weapon | frames | good | defects |
|---|---|---|---|
| sniper | first | scope picture, bolt worked by hand | TP hold low |
| marksman | first | stock, scope picture | in the bolt cycle the hand holds the bolt handle away from the receiver |
| vss | first | thumbhole hold | wood too yellow; receiver blue-grey; trigger glove covers the lower centre in ADS, rear sight not readable; no bolt |
| g28 | first | ADS, magazine change | receiver yellow-gold against a cream stock, should be one green-brown; rear sight pale blue |
| sr25, mrad, m107a1 | old art | | |

## Submachine guns

| weapon | frames | good | defects |
|---|---|---|---|
| smg | old finish | ADS ring and post | too far out; mottled light grey |
| mp5a5 | first | ADS ring and post | fixed stock where the A5 has a sliding one; pale receiver |
| mp7a2 | first | body, ADS, flash and cases | rails, pins and magazine bright silver; sights pale blue |
| apc9k | first | receiver, ADS ring | sights pale blue; stock to be compared with a photo |
| vityaz | first | receiver, hands | too much white edge wear on the stock; small cluttered sight picture |
| vector45 | first | finish, hands, ADS | sights pale blue; bright muzzle device |
| p90 | first | support hold, flash | whole body pale grey-blue, should be black |
| machine_pistol | first | foregrip hold | receiver grey-blue; receiver back hides the hands in ADS; gun jumps on holster; no bolt |
| mpx | old art | | |

## Pistols

| weapon | frames | good | defects |
|---|---|---|---|
| pistol | first | TP hold | only an invalid laser clip looked at |
| five_seven | first | TP hold | slide teal, frame navy, should be black; white speckles; hands |
| mk23 | first | finish, dot sights, reload | hands; slide back huge in ADS |
| desert_eagle | first | TP aim | whole gun pale blue-white and glassy; hands |
| revolver | first | | metal pale; open knuckles; support hand floats beside the grip in ADS; cylinder stayed shut (swings out now, not seen yet) |
| rhino60 | first | metal, wood, loading | hands hold the bottom of the grip; no hands in ADS |
| derringer | first | steel, grip, two-hand hold | sights hard to read; barrels stayed shut (tip open now, not seen yet) |

## Shotguns

| weapon | frames | good | defects |
|---|---|---|---|
| shotgun | first | ADS, shells by hand | receiver and barrel very pale; trigger hand behind the grip; pump held by the fingertips |
| drum_shotgun | first | foregrip hold, drum change, cases | mottled green-grey receiver; trigger hand open, not on the grip; no bolt |
| m1014, saiga12k | old art | | |

## Machine guns and heavy weapons

| weapon | frames | good | defects |
|---|---|---|---|
| m249 | first | cover, belt and box change, TP | blue-white mottled receiver; cluttered sight picture |
| pkp | first | cover, box and belt change | saturated green box; bright rear sight; index finger straight out, hand off the grip; arm smeared in reload and inspect; close parts fill ADS |
| minigun | first | finish, TP hip hold | both hands meet at one point under the gun; pale box; a handle blocks the centre in ADS; TP draw hangs the gun at the feet |
| launcher | first | wood, tube, rocket loaded by hand, TP | ADS looks up the open tube with no sight picture; TP front hand beside the tube |
| beamer | first | shell detail | rear housing fills ADS; stray blue glow at the lower left; TP draw hangs the gun at the leg |
| lmg, quad_launcher, grenade_launcher | none | | |

## Hand weapons

| weapon | frames | good | defects |
|---|---|---|---|
| knife | first | blade, hold | both arms spread wide in the TP swing |
| frag | first | body, hold | |
| sticky | first | hold | no wind-up before the throw; TP arm hardly moves in the throw |
| flash, smoke, incendiary | none | | |

fists, shiv, hatchet, mallet, pickaxe and spade are retired in the game (each gives the knife), so they have no clips.
