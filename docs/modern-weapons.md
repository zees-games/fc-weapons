## Modern weapons

The 47 guns in `addons/fc_weapons/modern/`, one data file per class. Figures below are the real weapon's; the game's figures are in the data files. "About" marks a figure the source does not state exactly.

Placeholders: each row's `stand` is the gun whose model, art, sounds and download group it borrows. When a gun gets its own model, add a row under its id to `AwWeaponArt._OWN`: that row wins over the stand's art. Change `stand` to borrow another gun's sounds and download group.

`mp5a5` keeps `stand: smg` on purpose: it draws the `smg` files by reference, so it takes the MP5 A2 model when that swap lands, with no copy and no second download.

Not built: launcher lock-on and top attack (Javelin, Stinger), the Claymore's directional arc and triggers (it is a short-placed fused charge). Launcher and grenade speeds are scaled for play.

### Assault rifles and carbines

| Gun | Id | Calibre | Fire | Muzzle m/s | Magazine | kg | Stands in | Source |
|---|---|---|---|---|---|---|---|---|
| M4A1 | `m4a1` | 5.56x45 | 700-970 rpm | about 880 | 30 | 2.9 | carbine | [wikipedia](https://en.wikipedia.org/wiki/M4_carbine) |
| AK-12 | `ak12` | 5.45x39 | 700 rpm | 880-900 | 30 | 3.7 | rifle | [wikipedia](https://en.wikipedia.org/wiki/AK-12) |
| HK416 A5 | `hk416a5` | 5.56x45 | 850 rpm | 790-917 | 30 | 3.1-3.85 | carbine | [wikipedia](https://en.wikipedia.org/wiki/Heckler_%26_Koch_HK416) |
| M7 | `m7` | .277 Fury (6.8x51) | auto | about 915 | 20 | 3.8 | rifle | [wikipedia](https://en.wikipedia.org/wiki/SIG_MCX_Spear) |
| AUG A3 | `aug_a3` | 5.56x45 | 680-750 rpm | 970 | 30 | about 3.6 | bullpup | [wikipedia](https://en.wikipedia.org/wiki/Steyr_AUG) |
| FAMAS G2 | `famas_g2` | 5.56x45 | 900-1100 rpm | 925 | 30 | 3.8 | bullpup | [wikipedia](https://en.wikipedia.org/wiki/FAMAS) |
| MCX Rattler | `mcx_rattler` | .300 Blackout | 800-900 rpm | about 600 | 30 | 2.6 | carbine | [wikipedia](https://en.wikipedia.org/wiki/SIG_MCX) |
| BREN 2 | `bren2` | 5.56x45 | about 850 rpm | about 850 | 30 | about 2.9 | rifle | [wikipedia](https://en.wikipedia.org/wiki/CZ_805_BREN) |
| RFB | `rfb` | 7.62x51 | semi | 884 | 10/20 | 3.7 | bullpup | [wikipedia](https://en.wikipedia.org/wiki/KelTec_RFB) |
| M27 IAR | `m27` | 5.56x45 | 700-900 rpm | 884 | 30 | 3.6 | rifle | [wikipedia](https://en.wikipedia.org/wiki/M27_Infantry_Automatic_Rifle) |

### Battle and designated marksman rifles

| Gun | Id | Calibre | Fire | Muzzle m/s | Magazine | kg | Stands in | Source |
|---|---|---|---|---|---|---|---|---|
| SCAR-H | `scar_h` | 7.62x51 | 550-600 rpm | 710 | 20 | 3.58 | battle_rifle | [wikipedia](https://en.wikipedia.org/wiki/FN_SCAR) |
| G28 | `g28` | 7.62x51 | semi | 775-800 | 10/20 | about 5.8 | marksman | [wikipedia](https://en.wikipedia.org/wiki/Heckler_%26_Koch_HK417) |
| Mk 14 EBR | `mk14_ebr` | 7.62x51 | 700-750 rpm | 853 | 20 | 5.1 | battle_rifle | [wikipedia](https://en.wikipedia.org/wiki/Mk_14_Enhanced_Battle_Rifle) |
| VSS Vintorez | `vss` | 9x39 | 800-900 rpm | 280-310 | 10/20 | 2.6 | marksman | [wikipedia](https://en.wikipedia.org/wiki/AS_Val_and_VSS_Vintorez) |
| SR-25 | `sr25` | 7.62x51 | semi | about 840 | 10/20 | 4.9 | marksman | [wikipedia](https://en.wikipedia.org/wiki/SR-25) |

### Submachine guns and PDWs

| Gun | Id | Calibre | Fire | Muzzle m/s | Magazine | kg | Stands in | Source |
|---|---|---|---|---|---|---|---|---|
| MP5A5 | `mp5a5` | 9x19 | 800 rpm | 400 | 30 | 3.1 | smg | [wikipedia](https://en.wikipedia.org/wiki/Heckler_%26_Koch_MP5) |
| Vector .45 | `vector45` | .45 ACP | 1200 rpm | about 290 | 13/25/30 | 2.7 | smg | [wikipedia](https://en.wikipedia.org/wiki/KRISS_Vector) |
| P90 | `p90` | 5.7x28 | about 900 rpm | 715 | 50 | 2.6 | smg | [wikipedia](https://en.wikipedia.org/wiki/FN_P90) |
| MP7A2 | `mp7a2` | 4.6x30 | 950 rpm | 735 | 20/30/40 | 1.9 | machine_pistol | [wikipedia](https://en.wikipedia.org/wiki/Heckler_%26_Koch_MP7) |
| PP-19-01 Vityaz | `vityaz` | 9x19 | 800 rpm | 380 | 30 | 2.9 | smg | [wikipedia](https://en.wikipedia.org/wiki/PP-19-01_Vityaz) |
| APC9K | `apc9k` | 9x19 | 1080 rpm | about 370 | 15-30 | 2.5 | machine_pistol | [wikipedia](https://en.wikipedia.org/wiki/B%26T_APC) |
| MPX | `mpx` | 9x19 | 850 rpm | about 390 | 30/35 | 2.7 | smg | [wikipedia](https://en.wikipedia.org/wiki/SIG_MPX) |

### Machine guns

| Gun | Id | Calibre | Fire | Muzzle m/s | Magazine | kg | Stands in | Source |
|---|---|---|---|---|---|---|---|---|
| M249 | `m249` | 5.56x45 | 850 rpm | 915 | 100/200 | 7.5 | lmg | [wikipedia](https://en.wikipedia.org/wiki/M249_Squad_Automatic_Weapon) |
| M250 | `m250` | 6.8x51 | 700-950 rpm | about 890 | 50/100 | 5.9 | lmg | [wikipedia](https://en.wikipedia.org/wiki/M250_light_machine_gun) |
| PKP Pecheneg | `pkp` | 7.62x54R | 600-800 rpm | about 825 | 100/200 | 8.2 | lmg | [wikipedia](https://en.wikipedia.org/wiki/PKP_Pecheneg) |
| Negev NG-7 | `negev_ng7` | 7.62x51 | about 700 rpm | 860 | 100/125 | 7.6 | lmg | [wikipedia](https://en.wikipedia.org/wiki/IWI_Negev) |

### Sniper rifles

| Gun | Id | Calibre | Fire | Muzzle m/s | Magazine | kg | Stands in | Source |
|---|---|---|---|---|---|---|---|---|
| AXMC .338 | `axmc` | .338 Lapua Magnum | bolt | about 900 | 10 | 6.8 | sniper | [wikipedia](https://en.wikipedia.org/wiki/Accuracy_International_Arctic_Warfare) |
| Mk22 MRAD | `mrad` | .300 Norma Magnum | bolt | about 870 | 10 | 6.3-6.9 | sniper | [wikipedia](https://en.wikipedia.org/wiki/Barrett_MRAD) |
| M107A1 | `m107a1` | .50 BMG | semi | 853 | 10 | 12.9 | sniper | [wikipedia](https://en.wikipedia.org/wiki/Barrett_M82) |
| DVL-10 M2 | `dvl10` | .308 Winchester | bolt, suppressed | about 780 | 5/10 | 4.1-4.8 | sniper | [imfdb](https://www.imfdb.org/wiki/Lobaev_Arms_DVL-10) |
| M2010 ESR | `m2010` | .300 Winchester Magnum | bolt | about 890 | 5 | 5.5 | sniper | [wikipedia](https://en.wikipedia.org/wiki/M2010_Enhanced_Sniper_Rifle) |

### Shotguns

| Gun | Id | Calibre | Fire | Muzzle m/s | Magazine | kg | Stands in | Source |
|---|---|---|---|---|---|---|---|---|
| M1014 | `m1014` | 12 gauge | semi | 408 | 7+1 | 3.82 | shotgun | [wikipedia](https://en.wikipedia.org/wiki/Benelli_M4) |
| M590A1 | `m590a1` | 12 gauge | pump | about 400 | 8+1 | 3.4 | shotgun | [wikipedia](https://en.wikipedia.org/wiki/Mossberg_500) |
| Saiga-12K | `saiga12k` | 12 gauge | semi | about 390 | 5/8 | 3.5 | drum_shotgun | [wikipedia](https://en.wikipedia.org/wiki/Saiga-12) |
| KSG | `ksg` | 12 gauge | pump | about 400 | 14+1 | 3.1 | shotgun | [wikipedia](https://en.wikipedia.org/wiki/KelTec_KSG) |
| M26 MASS | `m26_mass` | 12 gauge | straight-pull bolt | about 390 | 3/5 | 2.3 standalone | shotgun | [wikipedia](https://en.wikipedia.org/wiki/M26_Modular_Accessory_Shotgun_System) |

### Sidearms

| Gun | Id | Calibre | Fire | Muzzle m/s | Magazine | kg | Stands in | Source |
|---|---|---|---|---|---|---|---|---|
| M17 | `m17` | 9x19 | semi | about 375 | 17/21 | 0.83 | pistol | [wikipedia](https://en.wikipedia.org/wiki/SIG_Sauer_M17) |
| Glock 18C | `glock18c` | 9x19 | 1100-1200 rpm | about 375 | 17/19/33 | 0.62 | pistol | [wikipedia](https://en.wikipedia.org/wiki/Glock) |
| Five-seveN | `five_seven` | 5.7x28 | semi | 625-762 | 20 | 0.61 | pistol | [wikipedia](https://en.wikipedia.org/wiki/FN_Five-seven) |
| Mk 23 | `mk23` | .45 ACP | semi | 260-370 | 12 | 1.2 | pistol | [wikipedia](https://en.wikipedia.org/wiki/Heckler_%26_Koch_Mark_23) |
| Desert Eagle .50 | `desert_eagle` | .50 AE | semi | 470 | 7 | 2.0 | pistol | [wikipedia](https://en.wikipedia.org/wiki/Desert_Eagle) |
| Rhino 60DS | `rhino60` | .357 Magnum | revolver | about 430 | 6 | 0.94 | revolver | [wikipedia](https://en.wikipedia.org/wiki/Chiappa_Rhino) |

### Launchers and mine

| Gun | Id | Calibre | Fire | Muzzle m/s | Magazine | kg | Stands in | Source |
|---|---|---|---|---|---|---|---|---|
| Carl Gustaf M4 | `carl_gustaf` | 84 mm | single shot, about 6 a minute | 230-255 | 1 | 6.6 (M4) | launcher | [wikipedia](https://en.wikipedia.org/wiki/Carl_Gustaf_8.4_cm_recoilless_rifle) |
| FGM-148 Javelin | `javelin` | 127 mm | lock-on, top attack | guided | 1 | about 22 | launcher | [wikipedia](https://en.wikipedia.org/wiki/FGM-148_Javelin) |
| FIM-92 Stinger | `stinger` | 70 mm | infrared homing | guided | 1 | about 15 | launcher | [wikipedia](https://en.wikipedia.org/wiki/FIM-92_Stinger) |
| M32 MGL | `mgl_m32` | 40x46 mm | semi, 6-round drum | 75 | 6 | 5.3 | grenade_launcher | [wikipedia](https://en.wikipedia.org/wiki/Milkor_MGL) |
| M18A1 Claymore | `claymore` | M18A1, about 700 steel balls, C-4 | command or tripwire | 1218 (fragments), 60 degree arc | 1 | 1.6 | frag | [wikipedia](https://en.wikipedia.org/wiki/Claymore_mine) |

### Corrections to the draft list

- DVL-10: chambered in .308 Winchester with an integral suppressor, not .408 CheyTac (source is IMFDB, not the maker).
