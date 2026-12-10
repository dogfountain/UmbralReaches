# The five bosses, AAA (25 Nov)

Luke, 24 Nov: "make sure all models are completely overhauled and triple a'd"; "every single model in this game needs to be
triple a". The five great ones keep their identity, lore and fight; their forms are rebuilt in Enshrouded's build style
(stylized realism, readable silhouettes, rich worn materials), each to its own design, vibrant but dark (jewel tones at dark
values, glowing accents). Motion: Destiny 2 tier, judged frame by frame.

## Pipeline (tools/blender/aaa_boss.py, tools/blender/aaa/boss_lib.py, boss_anim.py, quad_rig.py)

One spec a boss (tools/blender/aaa_bosses/<boss>.py), run one stage a process under tools/blender/run_guarded.sh, Cycles on the
CPU, the work file and bakes in a scratch folder (`AAA_SCRATCH`), the CC0 photoscans in another (`AAA_CC0`, ambientCG 1K sets:
Fabric019/031/032, Leather026, Metal013/041B/048B, Travertine009, Plaster007, Rock030, Bark012, Moss002, Marble012; deleted
after the bakes, never committed).

    AAA_CC0=<sets> AAA_SCRATCH=<scratch> tools/blender/run_guarded.sh blender -b --python-exit-code 3 \
        --python tools/blender/aaa_boss.py -- --boss bone_abbot --stage body
    humanoids: body, cloth_a, cloth_b, hood (the Abbot), hard, rig, game, anim, bake_body, bake_gear, export, review
    the Thornwarden: body, high, parts, rig, game, anim, bake_gear, export, review
    a humanoid's skin baked again onto the shipped glb's own UVs (9 Dec; no cloth, no export, the glb untouched): body,reskin

- **Body**: MakeHuman through MPFB (CC0), shaped by macros and targets, scaled to the old model's height (`boss_lib.body`),
  the high subdivided twice with the cast's anatomy and skin passes plus the boss's own (the Abbot's skull). The
  Thornwarden's frame is lofted from anatomical sections (barrel, withers, haunch, maned neck, long skull, each leg's
  segments), unioned by a voxel remesh, smoothed, given its muscle masses, then a bark hide (Voronoi plates with real
  grooves, so the baked ember cracks sit in them) and moss.
- **Cloth** is Blender's cloth sim: skirts and robes on the body, capes, shawls and hoods on a POSED collider (the body with
  its arms let down from the A-pose: a sheet started over an A-pose arm begins inside it and the drape is wrong for every pose
  the fight shows), each sim checked for stretch (an exploded edge stops the stage; a few pinched vertices are relaxed),
  then torn (ragged hems, tatters, worn holes), folded, thickened. Fitted garments are the body's surface lifted.
- **Hard surface**: swept and bevelled parts, chipped by convexity (`boss_lib.chip`), subdivided for the bake.
- **Materials** (bake sources, `boss_lib.src_mat`): our palette by noise, the CC0 photoscan as luminance detail and height
  (adapted to the palette, never its own colour), cavity grime from AO, edge wear from pointiness, dirt rising from the
  ground on hems, streaks, couched gold-work bands from a mesh attribute, emission masks (cracks, an attribute).
- **Bakes** (`boss_lib.bake`): selected-to-active per part, normal (sculpt + photoscan height + fine bump), AO (only the high
  sources occlude), and albedo, roughness, metallic and emission each routed through an emission shader (exact, one sample);
  ORM packed with REAL metallic. Two atlases a humanoid boss: body 2048, gear 4096 (the Thornwarden one 4096).
  Before any bake every gear island, source and game copy alike, is wound outward (`boss_lib.orient_outward`, stage
  `orient`, part of `game`): the bmesh builders wound most hard parts and the skirts inward (161 of the Anchoress's 223
  gear islands), so Godot culled their outsides and showed their insides, and the AO, its rays sent along the inward
  normal, baked near black over the whole gear atlas (median 0.03-0.12). Stage `mats` rebuilds a spec's bake materials in
  place (a palette change without rebuilding the cloth).
- **Game mesh**: decimated per part, skin under clothing culled (never seen, and it would poke through in motion), cloth given
  thickness after the bake, UVs in one atlas, the parts joined into one mesh a texture set (two draw calls + shadows).
  The legs under a long robe go at export (`aaa_boss.cull_legs`, the spec's `LEG_COVERS`: between ankle and pelvis every
  body face whose outward ray meets the robe within 45 cm): the robe hangs from its cloth chains and does not follow a
  thigh, so a stepping leg came through its front in Godot, springs on or off (measured from the glb, posed by its own
  clips: `tools/blender/aaa/glb_gap.py` under Blender's own python, the Abbot's idle 308 leg vertices out, the Anchoress's 147, the Crown's strike 104).
  Godot's importer generates the LODs (`meshes/generate_lods`), the textures import VRAM-compressed with mipmaps (their
  `.import` files are written with the maps).
- **Rig**: UmbralHumanoid fitted to the MakeHuman joints (live_kit.rig), plus `Cloth_<family>_<k>_<seg>` chains (robe, cloak,
  sleeves, belt, lantern: core/anim/cloth_springs.gd springs them in game) and `Prop_` bones (the crozier, the anchor and its
  chain, the petals of the horn, the halo). The Thornwarden is on its own quadruped plan (tools/blender/aaa/quad_rig.py).
- **Clips**: keyed in the pose language of tools/blender/aaa/anim_lib.py (splines, follow-through springs, leg IK so a planted
  foot stays planted), with `boss_anim.Clip`'s automatic steps (a foot whose keyed place moves is lifted while it moves: no
  slide between keys) and `boss_anim.XRig`'s props (world-steered: the anchor's chain hangs plumb from a moving fist unless a
  clip swings it; or local: petals on a horn). Names and contact times are the old models' (the fights are timed to them),
  exported at 30 fps with the mesh (clip_rate 1), slid to zero (keyed from Blender's frame 1, a clip began 1/30 s late in
  Godot and a loop held its first pose a frame at each seam; ClipRig slides an older export back once). The exported
  file is checked as Godot gets it, with Blender's own python (numpy): `tools/blender/aaa/glb_track.py` (bone paths,
  speed, acceleration, seam), `glb_gap.py` (flesh out of the clothes in pose), `glb_wind.py` (island winding).
- **Game** (core/enemy/clip_rig.gd, core/enemy/boss_kit.gd): `BossKit.is_aaa(id)` (the baked set is in) switches a boss to
  its AAA model; `ClipRig` dresses each surface with its set in grunt_pbr (one material per set shared by every copy, so the
  loading screen's warm copy compiles the very pipeline the fight draws with and holds the textures), springs the Cloth_
  chains, and the sockets map to UmbralHumanoid joints (`BossKit.AAA_SOCKETS`) and the Prop_ bones.

## The five

(designs in each spec's header; numbers below are measured)

### The Bone Abbot (tools/blender/aaa_bosses/bone_abbot.py)

Abbot Osric, gone to bone and still counting. A tall, starved old priest (MakeHuman, starved to the ribs, a skull's face:
orbits sunk with embers deep in them, the nose fallen in, the lips thinned to a row of teeth) hunched under a garnet cope
(a 1.2 m half-circle draped by the sim, its orphrey of couched gold-work frayed and ash-dark at the hem), a hood drawn
deep with its peak falling back, the Abbot's Crown on it (a gilt circlet set with thirteen bone tines, the two at the back
swept up like horns). A yoke of iron sconces on his shoulders where nine candles burn down, their wax run (each with
drips, a pooled tray, a wick and a flame). An ash-plum wool tunic torn open on the breast over the ribs, broken outward
round a gilt reliquary with burning arched windows (the weak point). Bell sleeves, skeletal claws. In his right fist a
crozier of 24 vertebrae (centra, spinous and transverse processes) on an iron ferrule with a spiral crook, an iron lantern
swinging from it on a spring chain. A rope belt with a rosary of bone beads and a small skull, and five notched tally bones.

### The Anchoress (tools/blender/aaa_bosses/anchoress.py)

The hermit who brought her cell with her, now wearing it as a cage: the back wall of coursed, chipped, moss-capped stones
in pale salt mortar strapped to her with iron over the shoulders, its squint window barred with a candle behind it, and two
ribs of stones on iron straps arching forward over her shoulders. Grey-blue wool to the floor, a garnet-violet shawl, a
deep hood, a linen band bound over her shut eyes. The chain she bound herself with wound round her from the breast to the
knees (150 alternating oval links following her own shape), three padlocks and faded prayer ribbons hung from it. The
anchor (a cairn of three stones bound in iron bands) on its chain from her right fist, on keyed props that hang plumb from
the fist and swing where her rites swing it (Chain Ring whirls it round her); a caged lantern in her left hand on a spring
(the Toll of the Cell, the weak point).

### The Speaking Crown (tools/blender/aaa_bosses/speaking_crown.py)

The fallen Hierarch's cantor: a broad husk in deep indigo wool under a cope of carved grey-violet stone (a yoke over chest
and back, great domed pauldrons, and a bell of 28 stone plates on bronze rings from the girdle to the shins that swing and
knock on springs), embers in the stone's cracks, stone bracers and greaves, fists bound in bronze, a girdle of small
bronze bells and prayer flags at the collar. Where a head should be, a bronze speaking-horn (teal verdigris in its chasing)
rising from the shoulders and tipped forward, six bronze petals hinged on its mouth that close to a bud at rest and flower
open on the edicts (keyed props), the throat burning inside (the weak point), a crown of stone tines round its root.

### The Ascended Warden (tools/blender/aaa_bosses/ascended_warden.py)

The final boss, floating: an ivory bell robe banded in chased gold (from the waist, wider than it is tall at the hem, the
door's light pouring out under it), a hem of small gold bells, long hanging sleeves, an ivory hood over a calm gold mask
(the face's own surface smoothed and lifted) with light in its eye slits, a stiff gold collar fanned behind the head, long
gilded hands, the key of the door on a spring chain at its hip; behind it the halo of blades, an almond of 22 gold blades
raying out (the longest swept from the shoulders like wings) round a sun-disc (the weak point), turning slowly on its own
bone.

### The Thornwarden (tools/blender/aaa_bosses/thornwarden.py)

The great stag-beast the Rooted asked to stand: a deep-chested, tuck-waisted stag frame lofted from anatomical sections and
remeshed, muscle masses at shoulder, triceps, haunch and hamstring, a bark hide of Voronoi plates with ember-lit grooves,
moss on the sheltered tops; legs wound with corded roots down to cloven hooves of black root-wood; thorn hackles down the
spine (longest at the withers) and fanned over the shoulders; briar antlers branching three times, thorned and hung with
crimson thorn-berries; a tail of four braided roots on a spring chain; the heart-knot of woven roots with an ember inside at
its brisket (the weak point). Its own quadruped plan: four-leg IK (a planted hoof stays planted), a lateral walk and a
transverse gallop, the rear and crash, the rake, the curl and drink, the rooting, the bloom.

## Numbers (25 Nov, read from the exported glbs)

Triangles of the game mesh as Godot gets it (LOD0, cloth with its thickness, legs culled under the robes; Godot's importer
makes the lower LODs, and a boss's meshes hold LOD0 longer: lod_bias 4). The brief's LOD0 budget was 40-80k: the Abbot (25%, his candles),
the Anchoress and the Crown (9-16%, their cloth's two shells) are over it, the Warden and the stag inside.

| boss | total | body (culled under cloth) | gear | largest gear parts (single shell, build log) | atlases |
|---|---|---|---|---|---|
| the Bone Abbot | 100 008 | 18 414 | 81 594 | candles 13 464, tunic 6 898, cope 6 236, robe 6 076, crozier 4 326 | body 2048, gear 4096 |
| the Anchoress | 92 278 | 18 056 | 74 222 | cell stones 19 660, tunic 11 960, shawl 6 210, robe 6 074, chain 4 022, anchor 2 086 | body 2048, gear 4096 |
| the Speaking Crown | 87 160 | 9 520 | 77 640 | stone yoke 21 712, sleeves 11 311, plates 9 676, robe 6 128, horn 3 294 | body 2048, gear 4096 |
| the Ascended Warden | 71 748 | 18 740 | 53 008 | mask 10 122, tunic 9 888, robe 8 256, hood 3 384 | body 2048, gear 4096 |
| the Thornwarden | 58 352 | (one mesh) | 58 352 | hide 31 518, antlers 7 578, berries 6 240, thorns 5 106, roots 3 510 | gear 4096 |

Heights (body units, the old models' kept): the Abbot 1.99 (old 1.95), the Anchoress 1.79 (1.81), the Crown 2.52 (2.25: its rig
scale went 1.1 -> 0.98 so it stands as tall in game as before), the Warden off the ground, the Thornwarden 2.17 to the antler
tips (old 2.04). Weak points as measured from the exports: the Abbot's reliquary (0, -0.02, -0.18) from UpperChest; the
Anchoress's lantern (-0.046, -0.073, 0.010) from Cloth_lantern_0; the Crown's throat (0, 0.19, -0.09) from Head; the Warden's
sun-disc on Prop_halo; the Thornwarden's heart-knot (0.001, -0.219, -0.438) from Chest (wired as (0, -0.22, -0.44)).

Checked on the exports (glb_wind, glb_gap, glb_track): every gear atlas wound outward but a handful of flat islands (19 of
275 on the Abbot, 14 of 223 on the Anchoress, 4 of 113 on the Crown, 2 of 49 on the Warden, 19 of 361 on the stag); legs
out of the robe in pose after the cull: the Anchoress 18-42 vertices (feet at the hem), the Abbot 27-48 (feet), the
Crown 0, the Warden 0-26; every clip starts at 0 s and closes its loop with no held frame.

### Clips, frame by frame (boss_anim.analyse; body units, 30 fps; jerk is the peak outside a blow's contact frames)

A pop shows as a jerk spike with no contact to explain it; the loop seams are the position mismatch last to first frame;
slide is a planted foot's speed against the gear. Multiply by the rig scale x SCALE (about 3.5) for metres in game.

#### bone_abbot

| clip | s | vmax m/s | amax m/s² | jerk m/s³ (where) | seam m | slide m/s |
|---|---|---|---|---|---|---|
| idle | 6.00 | 0.2 | 1 | 17 (Prop_crozier+tip 3.00s) | 0.000 | 0.00 |
| walk | 1.50 | 2.4 | 37 | 1207 (LeftToes 0.93s) | 0.000 | 0.13 |
| windup | 1.00 | 4.8 | 78 | 2470 (Prop_crozier+tip 0.17s) | 0.000 | 0.15 |
| windup_hold | 1.00 | 0.5 | 5 | 64 (Prop_crozier+tip 0.23s) | 0.000 | 0.00 |
| strike | 1.27 | 13.5 | 620 | 2987 (LeftToes 0.27s) | 0.000 | 0.16 |
| stagger | 1.80 | 14.0 | 542 | 3317 (Prop_crozier+tip 0.07s) | 0.000 | 0.09 |
| howl | 2.00 | 8.5 | 107 | 2629 (Prop_crozier+tip 0.50s) | 0.000 | 0.00 |
| death | 2.60 | 1.8 | 23 | 716 (Head 1.20s) | 0.000 | 0.10 |
| toll | 4.80 | 7.6 | 208 | 1609 (Prop_crozier+tip 3.30s; the shaking arm 5 Hz, was 7) | 0.000 | 0.04 |
| bone_rain | 2.00 | 1.6 | 14 | 171 (LeftHand 0.17s) | 0.000 | 0.00 |
| grave_spikes | 2.00 | 8.3 | 129 | 1217 (Prop_crozier+tip 0.93s) | 0.000 | 0.06 |
| sweep | 2.00 | 8.9 | 144 | 2892 (LeftHand 0.90s) | 0.000 | 0.10 |
| requiem | 3.00 | 3.5 | 16 | 189 (Prop_crozier+tip 2.17s) | 0.000 | 0.00 |
| tithe | 1.60 | 1.6 | 22 | 412 (LeftHand 1.40s) | 0.000 | 0.00 |

#### anchoress

| clip | s | vmax m/s | amax m/s² | jerk m/s³ (where) | seam m | slide m/s |
|---|---|---|---|---|---|---|
| idle | 5.40 | 0.3 | 41 | 10 (LeftHand 1.80s) | 0.022 | 0.00 |
| walk | 1.70 | 2.2 | 28 | 805 (RightToes 0.23s) | 0.000 | 0.11 |
| windup | 1.00 | 8.4 | 55 | 783 (Prop_anchor+tip 0.53s) | 0.000 | 0.07 |
| windup_hold | 1.00 | 0.2 | 2 | 10 (Prop_anchor+tip 0.53s) | 0.000 | 0.00 |
| strike | 1.27 | 20.8 | 385 | 6245 (Prop_anchor+tip 0.13s; was 26 647: two eased-in keys restarted the swing, now one arc) | 0.000 | 0.11 |
| stagger | 1.80 | 4.0 | 140 | 799 (Head 0.10s) | 0.000 | 0.00 |
| howl | 2.00 | 2.1 | 47 | 1435 (LeftHand 0.87s) | 0.000 | 0.00 |
| death | 2.80 | 1.2 | 20 | 666 (Head 0.50s) | 0.000 | 0.12 |
| chain_ring | 2.60 | 14.5 | 216 | 3637 (Prop_anchor+tip 1.43s) | 0.000 | 0.00 |
| toll | 3.10 | 2.3 | 15 | 156 (LeftHand 0.30s) | 0.000 | 0.00 |
| rockfall | 1.90 | 6.5 | 180 | 1011 (Head 0.97s) | 0.000 | 0.00 |
| undertow | 4.10 | 2.1 | 12 | 163 (Prop_anchor+tip 0.50s) | 0.000 | 0.05 |

#### speaking_crown

| clip | s | vmax m/s | amax m/s² | jerk m/s³ (where) | seam m | slide m/s |
|---|---|---|---|---|---|---|
| idle | 6.40 | 0.1 | 0 | 1 (Head+tip 3.20s) | 0.000 | 0.00 |
| walk | 1.80 | 2.5 | 30 | 852 (LeftToes 1.17s) | 0.000 | 0.00 |
| windup | 1.00 | 2.3 | 59 | 428 (LeftHand 0.37s) | 0.000 | 0.00 |
| windup_hold | 1.00 | 0.2 | 2 | 20 (LeftHand 0.90s) | 0.000 | 0.00 |
| strike | 1.33 | 9.2 | 201 | 558 (LeftFoot 0.33s) | 0.000 | 0.18 |
| stagger | 1.80 | 7.1 | 240 | 1151 (Head+tip 0.10s) | 0.000 | 0.00 |
| howl | 2.00 | 2.2 | 45 | 1408 (RightHand 0.87s) | 0.000 | 0.00 |
| death | 3.00 | 2.1 | 36 | 1024 (Head+tip 2.17s) | 0.000 | 0.12 |
| edict | 3.23 | 4.3 | 61 | 1064 (Head+tip 2.10s) | 0.000 | 0.04 |
| echo | 1.63 | 2.2 | 48 | 1634 (Head+tip 0.93s) | 0.000 | 0.00 |
| falling_crown | 2.13 | 1.5 | 25 | 575 (Head+tip 1.17s) | 0.000 | 0.00 |
| toll | 5.00 | 0.9 | 3 | 26 (Head+tip 2.37s) | 0.000 | 0.00 |
| verdict | 3.90 | 2.1 | 57 | 255 (Head+tip 1.00s) | 0.000 | 0.00 |
| choir | 2.30 | 1.5 | 7 | 90 (LeftHand 1.57s) | 0.000 | 0.00 |

#### ascended_warden

| clip | s | vmax m/s | amax m/s² | jerk m/s³ (where) | seam m | slide m/s |
|---|---|---|---|---|---|---|
| idle | 6.00 | 0.2 | 3 | 2 (LeftHand 3.03s) | 0.001 | 0.00 |
| walk | 1.60 | 0.2 | 1 | 3 (RightHand 0.77s) | 0.000 | 0.00 |
| windup | 0.87 | 2.7 | 40 | 782 (RightHand 0.30s) | 0.000 | 0.00 |
| windup_hold | 1.00 | 0.3 | 6 | 68 (RightFoot 0.60s) | 0.000 | 0.01 |
| strike | 1.23 | 16.3 | 507 | 248 (RightHand 0.43s) | 0.000 | 0.01 |
| stagger | 1.80 | 5.5 | 192 | 1197 (LeftHand 0.10s) | 0.000 | 0.01 |
| howl | 2.00 | 3.5 | 82 | 2562 (RightHand 0.87s) | 0.000 | 0.00 |
| death | 3.00 | 1.9 | 22 | 704 (Prop_halo+tip 1.20s) | 0.000 | 0.00 |
| flare | 3.00 | 5.2 | 89 | 1282 (LeftHand 1.73s) | 0.000 | 0.01 |
| eclipse | 3.50 | 2.2 | 15 | 137 (LeftHand 3.13s) | 0.000 | 0.00 |
| gale | 7.33 | 2.5 | 54 | 1643 (Prop_halo+tip 1.57s) | 0.000 | 0.00 |
| call | 2.60 | 1.8 | 9 | 100 (LeftHand 1.97s) | 0.000 | 0.00 |
| judgement | 2.23 | 13.1 | 371 | 3359 (RightHand 1.07s) | 0.000 | 0.00 |
| ascend | 2.60 | 2.9 | 39 | 1193 (LeftHand 1.37s) | 0.000 | 0.00 |

#### thornwarden (quad_rig.analyse: the hooves' slide is against the gait's ground speed)

| clip | s | vmax m/s | amax m/s² | jerk m/s³ (where) | seam m | slide m/s |
|---|---|---|---|---|---|---|
| idle | 6.40 | 0.2 | 4 | 5 (Head 3.80s) | 0.002 | 0.00 |
| walk | 1.10 | 2.4 | 82 | 4083 (LFHoof 0.43s) | 0.000 | 0.30 |
| run | 0.67 | 2.5 | 81 | 3775 (LFHoof 0.57s) | 0.000 | 0.07 |
| windup | 0.70 | 1.3 | 15 | 249 (Head 0.37s) | 0.000 | 0.25 |
| windup_hold | 1.00 | 0.1 | 1 | 12 (Head 0.73s) | 0.000 | 0.00 |
| strike | 1.10 | 5.1 | 128 | 4636 (Head 0.10s) | 0.000 | 0.32 |
| air | 1.00 | 0.1 | 4 | 15 (Jaw 0.07s) | 0.000 | 0.00 |
| land | 0.70 | 8.9 | 299 | 2487 (LHHoof 0.23s) | 0.000 | 0.17 |
| stagger | 1.60 | 5.9 | 216 | 1183 (Jaw 0.10s) | 0.000 | 0.10 |
| howl | 2.00 | 1.4 | 28 | 878 (Jaw 0.87s) | 0.000 | 0.00 |
| death | 2.60 | 1.9 | 48 | 1466 (LFHoof 1.60s) | 0.000 | 0.25 |
| thornstorm | 4.33 | 11.4 | 272 | 2998 (LHHoof 3.03s) | 0.000 | 0.24 |
| snare | 1.80 | 2.1 | 24 | 261 (Head 0.60s) | 0.000 | 0.28 |
| mend | 3.70 | 2.1 | 10 | 78 (Head 0.70s) | 0.000 | 0.20 |
| rooting | 2.60 | 1.6 | 33 | 978 (Head 1.37s) | 0.000 | 0.00 |
| rooted_hold | 4.00 | 0.2 | 11 | 2 (Jaw 0.07s) | 0.000 | 0.00 |
| bloom | 2.60 | 1.5 | 62 | 2230 (Head 0.90s) | 0.000 | 0.08 |

## Review (25 Nov)

Blender night turntables, close-ups and key poses of the baked game meshes (CPU Cycles) were inspected for all five; Godot
night-studio captures (zz/boss_aaa_shots through tools/run_capture.sh, one window) of all five on the final exports
(idle, a strike, a rite, the walk), and of the Abbot and the Anchoress before the fixes. What the captures showed and what
came of it:

- Pale, speckled robes in Godot (dark in Blender): hem dirt baked at 0.15-0.2 linear over 0.03-0.1 wool, and the gear AO
  near black (the inward winding). Fixed: earth-dark hems, darker wool, gear wound outward and rebaked.
- A leg through the robe's front in every idle (springs on or off): legs culled under the robes at export; the scraps the
  cull left floated beside the hem and were dropped.
- Bell sleeves sliding off the forearms and a flared hem closing round the feet once the springs ran (springs_off against
  springs_on in the Abbot's stills): a boss's robe and sleeve chains stiffer and lighter (ClipRig.BOSS_DRAPE).
- The anchor a coiled spring of empty bands: its stones were built at half size; rebuilt, banded round their girths.
- Stalls at every loop seam and blows a frame late: clips slid to zero.
- The Thornwarden's hackles floating over its back and roots strung between its legs: placement rays that missed or
  crossed to the next leg; fixed before its bakes.

Grades on the final captures (honest, against the brief's AAA bar): the Abbot C+ (strongest silhouette: candle crown,
crozier, cope; faces and hands mannequin-smooth, cope moth-eaten), the Speaking Crown C+ (the horn and its burning throat
read; the plates read as a slatted kilt, the stone's ember cracks are uniform), the Ascended Warden C+ (halo, mask and the
light under the hem read; the ivory robe goes grey-blue and speckled in shadow), the Anchoress C (the cell, chain and
anchor read now; the fitted tunic reads as a bare body, the cell stones are plain boxes), the Thornwarden C- (it reads as a
lava-cracked horse-stag: regular bright plate cracks, thin antlers, roots as ribbed bands, sparse moss).

## Owed (honest)

- The Anchoress's fitted tunic reads as a bare body (the body's surface lifted: breasts, no folds); it wants a loose
  draped tunic from the cloth sim. Her cell stones are plain bevelled boxes, and her blindfold reads as a lit visor.
- The Abbot was rebuilt from his draped robe (cope holes 0.1, panes, candles 0.4); the cope is still moth-eaten at
  0.1 (the noise's patches are large) and his total is now 100k triangles (candles 13k).
- Faces and hands read mannequin-smooth at close range on the humanoids; the body bake carries the high's broad shapes,
  not pores and tendons.
- **The humanoids' skin drew black in the game until 9 Dec** (faces, hands). The game body is reshaped and its islands
  repacked after the body bake (`body_shape`, `body_uv`) and the bake was not run again: 78-94% of each body's UV corners
  lay on unpainted texels. `--stage body,reskin` bakes the body set again onto the shipped glb's own UVs (it refuses when
  the shipped body lies more than 20 mm off the rebuilt high at 95%; the four measured 1.3-1.7 mm). A full rebuild still
  has the fault: `bake_body` must run after `game`, or `reskin` after `export`. Only the body sets were baked again; the
  gear sets are as they were (their CC0 sets were not fetched). Seen in `zz/boss_aaa_shots`: hands and faces take light;
  the Abbot's orbits are baked black right across the eyes (the high's sunk sockets), and under a hood at night every face
  stays dark. The Ascended Warden's robe shimmers in a fine stipple at studio distance (the gear set's weave).
- The Thornwarden reads as an ember-cracked lava stag more than a bark one: the plate cracks are regular and bright (1.5
  in game now), moss is sparse, the roots are ribbed bands. Its walk still slides 0.3 m/s (a hoof 7 cm out of reach at
  full stride) and its rear lifts the hind hooves 0.43 m (out of reach while rearing).
- No arena captures (zz/boss_intro_shots loads the whole Realm; the shared one-window queue ran 1-2 hours behind): the
  bosses were judged in the night studio only. Clips were judged by the numbers above and studio stills, not by motion
  capture at full rate.
- The shared humanoid clip library (art/models/aaa/anim_humanoid.glb) is keyed from Blender's frame 1 too: its clips
  start 1/30 s late and hold a frame at each loop seam (not in this round's area; the fix is the exporter's
  export_anim_slide_to_zero or the slide ClipRig now does for the bosses).
