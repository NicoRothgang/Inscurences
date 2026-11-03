# Zombie-Café – alle 50 Herde

Jedes Level schaltet einen neuen Herd frei. Je höher das Level, desto besser der Herd:
- ⚡ **schneller**: 1 % kürzere Kochzeit pro Level (Level 50: 49 % schneller)
- 🍽 **Portionen**: +2 % pro Level (Level 50: fast doppelt so viele)
- 🕒 **länger frisch**: +2 % pro Level, bis das Gericht verbrennt

Die **Art** entscheidet, welche Rezepte der Herd kochen kann (eigenes Kochbuch).
Dazu kommt ein Frische-Faktor je Art: Grill 0,6 · Fritteuse 0,7 · Wok 0,8 · Herd 1 · Labor 1,2 ·
Ofen 1,4 · Räucherkammer 1,6 · Kessel 1,8 · Eis-Sarg 2 (kleiner = verbrennt schneller).

**Eigenes Modell:** in `ReplicatedStorage → Assets → Furniture` mit dem Namen aus Spalte 2 ablegen.
Ein Modell für **alle Herde einer Art** heißt: `Stove_Basic`, `Stove_Grill`, `Stove_Fryer`, `Stove_Oven`,
`Stove_Cauldron`, `Stove_Wok`, `Stove_Smoker`, `Stove_Ice`, `Stove_Lab`.
Herde mit eigenem Modell (Spalte 2) haben Vorrang vor dem Modell ihrer Art.

| Lv | Modell-Name (genau so benennen) | Herd | Art | Felder | ⚡ schneller | 🍽 Portionen | 🕒 länger frisch | Preis |
|---|---|---|---|---|---|---|---|---|
| 1 | `stove_basic` | Rostiger Herd | Herd | 1×1 | 0 % | +0 % | +0 % | 500 |
| 2 | `stove_iron` | Gusseisen-Herd | Herd | 1×1 | 1 % | +2 % | +2 % | 1.100 |
| 3 | `stove_grill` | Knochengrill | Grill | 2×1 | 2 % | +4 % | +4 % | 2.500 |
| 4 | `stove_twinflame` | Doppelflammen-Herd | Herd | 1×1 | 3 % | +6 % | +6 % | 3.300 |
| 5 | `stove_fryer` | Blubber-Fritteuse | Fritteuse | 1×1 | 4 % | +8 % | +8 % | 4.000 |
| 6 | `stove_lava_grill` | Lava-Grill | Grill | 2×1 | 5 % | +10 % | +10 % | 6.550 |
| 7 | `stove_gas` | Profi-Gasherd | Herd | 1×1 | 6 % | +12 % | +12 % | 8.550 |
| 8 | `stove_oven` | Moder-Ofen | Ofen | 1×1 | 7 % | +14 % | +14 % | 8.000 |
| 9 | `stove_double_fryer` | Doppel-Fritteuse | Fritteuse | 1×1 | 8 % | +16 % | +16 % | 13.300 |
| 10 | `stove_crypt_grill` | Gruft-Grill | Grill | 2×1 | 9 % | +18 % | +18 % | 16.000 |
| 11 | `stove_stone_oven` | Steinofen | Ofen | 1×1 | 10 % | +20 % | +20 % | 19.000 |
| 12 | `stove_cauldron` | Hexenkessel | Kessel | 1×1 | 11 % | +22 % | +22 % | 15.000 |
| 13 | `stove_chrome` | Chrom-Herd | Herd | 1×1 | 12 % | +24 % | +24 % | 25.550 |
| 14 | `stove_turbo_fryer` | Turbo-Fritteuse | Fritteuse | 1×1 | 13 % | +26 % | +26 % | 29.150 |
| 15 | `stove_volcano_grill` | Vulkan-Grill | Grill | 2×1 | 14 % | +28 % | +28 % | 33.000 |
| 16 | `stove_fire_wok` | Feuer-Wok | Wok | 1×1 | 15 % | +30 % | +30 % | 37.000 |
| 17 | `stove_copper_cauldron` | Kupferkessel | Kessel | 1×1 | 16 % | +32 % | +32 % | 41.250 |
| 18 | `stove_bakery_oven` | Backstuben-Ofen | Ofen | 1×1 | 17 % | +34 % | +34 % | 45.700 |
| 19 | `stove_neon` | Neon-Herd | Herd | 1×1 | 18 % | +36 % | +36 % | 50.350 |
| 20 | `stove_dragon_wok` | Drachen-Wok | Wok | 1×1 | 19 % | +38 % | +38 % | 55.200 |
| 21 | `stove_poison_fryer` | Gift-Fritteuse | Fritteuse | 1×1 | 20 % | +40 % | +40 % | 60.200 |
| 22 | `stove_smoker` | Räucherkammer | Räucherkammer | 1×1 | 21 % | +42 % | +42 % | 65.450 |
| 23 | `stove_hell_grill` | Höllen-Grill | Grill | 2×1 | 22 % | +44 % | +44 % | 70.900 |
| 24 | `stove_crypt_oven` | Krypta-Ofen | Ofen | 1×1 | 23 % | +46 % | +46 % | 76.500 |
| 25 | `stove_bubble_cauldron` | Brodelkessel | Kessel | 1×1 | 24 % | +48 % | +48 % | 82.350 |
| 26 | `stove_lightning_wok` | Blitz-Wok | Wok | 1×1 | 25 % | +50 % | +50 % | 88.350 |
| 27 | `stove_bog_smoker` | Moor-Räucherei | Räucherkammer | 1×1 | 26 % | +52 % | +52 % | 94.500 |
| 28 | `stove_ice_coffin` | Eis-Sarg | Eis-Sarg | 2×1 | 27 % | +54 % | +54 % | 100.900 |
| 29 | `stove_atom` | Atom-Herd | Herd | 1×1 | 28 % | +56 % | +56 % | 107.450 |
| 30 | `stove_plasma_fryer` | Plasma-Fritteuse | Fritteuse | 1×1 | 29 % | +58 % | +58 % | 114.200 |
| 31 | `stove_dark_oven` | Dunkelofen | Ofen | 1×1 | 30 % | +60 % | +60 % | 121.150 |
| 32 | `stove_ghost_cauldron` | Geisterkessel | Kessel | 1×1 | 31 % | +62 % | +62 % | 128.250 |
| 33 | `stove_frost_coffin` | Frost-Sarg | Eis-Sarg | 2×1 | 32 % | +64 % | +64 % | 135.550 |
| 34 | `stove_storm_wok` | Sturm-Wok | Wok | 1×1 | 33 % | +66 % | +66 % | 143.000 |
| 35 | `stove_bone_smoker` | Knochen-Räucherei | Räucherkammer | 1×1 | 34 % | +68 % | +68 % | 150.650 |
| 36 | `stove_lab` | Mad-Science-Labor | Labor | 2×1 | 35 % | +70 % | +70 % | 158.500 |
| 37 | `stove_meteor_grill` | Meteor-Grill | Grill | 2×1 | 36 % | +72 % | +72 % | 166.500 |
| 38 | `stove_shadow_fryer` | Schatten-Fritteuse | Fritteuse | 1×1 | 37 % | +74 % | +74 % | 174.650 |
| 39 | `stove_glacier_coffin` | Gletscher-Sarg | Eis-Sarg | 2×1 | 38 % | +76 % | +76 % | 183.000 |
| 40 | `stove_quantum` | Quanten-Herd | Herd | 1×1 | 39 % | +78 % | +78 % | 191.500 |
| 41 | `stove_moon_oven` | Mondofen | Ofen | 1×1 | 40 % | +80 % | +80 % | 200.200 |
| 42 | `stove_gene_lab` | Gen-Labor | Labor | 2×1 | 41 % | +82 % | +82 % | 209.100 |
| 43 | `stove_soul_cauldron` | Seelenkessel | Kessel | 1×1 | 42 % | +84 % | +84 % | 218.100 |
| 44 | `stove_phantom_wok` | Phantom-Wok | Wok | 1×1 | 43 % | +86 % | +86 % | 227.300 |
| 45 | `stove_thunder_smoker` | Gewitter-Räucherei | Räucherkammer | 1×1 | 44 % | +88 % | +88 % | 236.700 |
| 46 | `stove_polar_coffin` | Polarnacht-Sarg | Eis-Sarg | 2×1 | 45 % | +90 % | +90 % | 246.250 |
| 47 | `stove_time_lab` | Zeitmaschinen-Labor | Labor | 2×1 | 46 % | +92 % | +92 % | 255.950 |
| 48 | `stove_star_grill` | Sternen-Grill | Grill | 2×1 | 47 % | +94 % | +94 % | 265.800 |
| 49 | `stove_eternal_oven` | Ewiger Ofen | Ofen | 1×1 | 48 % | +96 % | +96 % | 275.850 |
| 50 | `stove_royal` | Königsküche | ALLE Rezepte | 1×1 | 49 % | +98 % | +98 % | 572.150 |
