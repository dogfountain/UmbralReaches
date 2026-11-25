# The Wanderer, AAA (Luke, 24 Nov: "a model of wanderer, so it actually looks good and clothes work properly and react correctly, theres a lot wrong")

Source: `art/blender/wanderer.blend` (improved, never rebuilt). Runtime that must fit: `core/player/wanderer_clips.gd`,
`core/anim/cloth_springs.gd`, `docs/world_aaa/animation_plan.md`. Kit: `tools/blender/aaa/live_kit.py`.

## Step 1: the audit (renders by zz/move_char_shot.tscn, night, current in-game wanderer)

Images (docs/world_aaa/wanderer/): `audit_poses_sheet.png` (idle / walk / sprint x front, 3/4, side, back, face close),
`audit_casts_sheet.png` (13 skill poses x 3 views), `audit_staff_sheet.png` (orb, rune shaft, grip, lantern),
`audit_idle_q34.png`, `audit_sprint_side.png`.

### Structure (the root of most problems)
1. **One rigid bone per part** (flat skeleton b0..b20, `wanderer_body.gd`). The coat is a single 13.9k-vert hull riding the chest
   bone: it cannot bend with the spine, the hips or the legs. In the sprint the skirt is a stiff bell that the legs and boots
   pass through (sprint_side: boot and shin poke out of the front of the hem, the hem never lifts with the stride).
2. **No deformation anywhere**: sleeve, bell cuff, mantle, hood are separate rigid pieces. In every raised-arm pose (casts rows 4, 6, 10)
   the arm is a straight tube with a visible gap/step at the shoulder and elbow; the bell cuffs do not follow the wrist.
3. **Clothes do not react**: no cloth motion at all except the hem noise formula. Hood tip, cloak edge, sleeve cuffs, belt ends are frozen.
   Turning in place (cast row 9) swings the whole robe as one solid.
4. The skeleton is not UmbralHumanoid: the AAA clip library, leg IK and `ClipMixer` cannot drive him; no finger, jaw, eye bones.

### Silhouette and proportions
5. Blob silhouette: hood + mantle + sleeves merge into one bell shape at 30 m; the shoulders read as a hunched cape, no neck, no waist read through the robe.
6. Arms are too short and thin against the huge bell cuffs; hands vanish (idle_q34: glove is a lump inside the cuff).
7. The robe is one tall hull with no leg shape: no thigh/knee readable on a lunge or a walk.

### Face and hood
8. The hood interior is a void: no face, no eyes, no jaw (`audit_poses_sheet` face close-up is a black cavity with a beak-like under-hood point).
   Under-hood layer reads as a floating wedge.
9. Hood brim is a thin hard shell with hard seam to the mantle; clasp toggles float.

### Hands
10. Gloves are fists round a fixed bar (`BAR`), no fingers. The right fist is centred on the staff only for the rest grip; in every cast the staff is
    carried by an arm that cannot open or close the hand. The left hand does not hold the lantern bail (lantern hangs beside the glove in `audit_staff_sheet` image 4).
11. Hand and sleeve clip: the glove cuff intersects the bell cuff in raised poses.

### Clothing design and materials
12. The whole robe is one orange-brown hue with a marbled lighter-orange stain pattern that reads as noise, not as worn wool; no value or hue break between
    robe, hood, mantle, lining, tunic (all `cloth`). The embroidered trim is the only structure.
13. Moire/banding stripes on the robe from the procedural wave shader (`audit_idle_q34`, `audit_sprint_side` skirt): stripes shimmer in motion.
14. Fabric has no thickness at hems/cuffs (flat edges), dagging is cut geometry but hems have no rolled edge or fold detail; folds are frozen
    into the rigid hull (they do not move).
15. Textures are procedural at runtime (`wanderer_tex.gd`): no baked normal/AO/ORM, so no curvature wear, no seam grime, no contact darkening at the belt, collar, armpits.
16. Boots and shins barely read under the hem; belt, satchel, baldric are rigid and clip the robe (satchel floats off the hip in a run).

### Staff and lantern
17. Staff is good in its parts (orb cage, rune shaft) but is a separate rigid object at a fixed grip; in strikes and casts it passes through the robe and hip (casts rows 3, 8, 10).
18. The lantern swings on a rigid mount: no chain, no pendulum; the glass glow is good but the cage ring does not meet the hand.
19. Orb/rune/lantern glow rely on instance uniforms (`rune_boost`, `lantern_glow`, `orb_boost`) on the merged gear; they must carry over.

### What is good and must survive
The hooded wayfarer silhouette idea, embroidered rune trim, the orb cage, the rune staff, the warm lantern glow against the cold night. These are kept.

## Step 2: the redesign plan (on top of wanderer.blend, same designs)
Needs no call from Luke: the look stays a hooded lantern-bearer in an embroidered travelling coat; the face is revealed only as a lit hint under the brim (the hood stays deep), the hands become gloved fingers.
1. **Body**: MakeHuman male (MPFB) shaped lean, fitted to the wanderer's proportions (hip 0.765, 1.88 m with hood), UmbralHumanoid fitted to its joints
   (kit `rig`), plus `Prop_Staff`, `Prop_Orb`, `Prop_Lantern`, `Cloth_*` bones. Face: eyes, jaw, lids from the skeleton profile.
2. **Garments** from wanderer.blend (the same meshes: coat, mantle, hood, tail, sleeve, bell, gear, boots, thighs, shins, satchel), rigid-rotated to the A-pose rest, thickened, then
   weighted: coat/mantle/sleeves/hood by transfer from the body; the skirt by a custom rule (hem follows thighs less, Cloth_robe chains take the hem);
   rigid gear (belt, satchel, boots, plates) on one bone.
3. **Hands**: gloved hand shells offset from the body's hands, weighted to the finger bones, cuff and knuckle plate from the old glove.
4. **Materials**: baked normal / AO / ORM / albedo (2K body+gloves, 2K garments), fabric weave and wear from the bake, the rune trim kept, value breaks between robe, lining, hood and leather.
5. **Export** `art/models/aaa/wanderer.glb` (old `wanderer_parts.glb` stays the fallback); review in a Godot scene with the shared clip library and a range-of-motion pose set.

## Step 2 and 3: what was built (24 Nov, first pass; tools/blender/wanderer_aaa.py, art/models/aaa/wanderer.glb)

Pipeline (one stage per Blender process under tools/blender/run_guarded.sh, CPU bakes only):
`fit,mats,rig,game,fixlantern,export` (+ `bake [--only skin|cloth|gear]`, `pose`, `gamereview`). Source blend art/blender/aaa_wanderer.blend
(wanderer.blend is only read: its garments are appended, rotated to the kit's -Y facing, arms re-posed to the A-pose about the new joints).
- Body: MakeHuman male (kit) with a piecewise z warp to the wanderer's long coat torso / short legs / hooded head; UmbralHumanoid fitted to its
  joints (111 bones: the profile + Prop_Staff, Prop_Orb, Prop_Lantern + Cloth_ chains: robe 8x3, cloak 5x3, hood 1x3, sleeveL/R 1x2, belt 2x2, lantern 1x2).
  Only head and neck are kept in the game mesh; eyes, jaw and finger bones exist.
- Garments: the same designs (coat, mantle, hood, tail, sleeves, bell cuffs, belt/gear, satchel, boots, shins, thighs), plus a new tunic shell (the body
  no longer shows in the coat's front split) and leather glove shells cut from the real hands (fingers, weighted to the finger bones).
  Weights: transfer from the body; skirt by rule (hem on the Cloth_robe chains, the front follows the thighs and knees more than the train);
  cloak with the arms' share capped; sleeve cuffs, hood tail, belt tails and lantern on their chains; boots foot/lower-leg blend; props on Prop_ bones.
- Materials baked at 2K (CPU Cycles): skin (displaced head), cloth atlas, gear atlas; albedo, normal, ORM, emission (trim runes, staff runes). Orb core
  (WA_Orb), lantern glass (WA_Glass) and eyes are their own materials so the game can keep driving orb_boost / lantern_glow on them.
- Stats: 64.5k game tris (character 55k, staff + orb + lantern 9k), 26 meshes, 3 texture sets (2K x 3), glb 24 MB.
Fixed on the way: the old garments carried glTF custom normals that do not rotate with the mesh (they shaded black in Blender); the old tangent-space
normal maps are dropped from bake sources (degenerate UV tangents); cloak chain ends below the hem had NaN positions (zero-scale bones).

Verification (zz/wanderer_aaa_shot.tscn: the shared "soldier" clips on the model, ClothSprings attached, simulation stepped by hand at 60 / 144 Hz):
`new_turntable.png` (rest, 4 views), `new_range_of_motion.png` (stride, lunge, crouch, cast, reach, twist; front, side, back),
`new_clips_q34_sheet.png` (idle, walk, run, sprint, turn, windup, strike, run, air, land, stagger), `new_run_back_sheet.png`, `new_walk_front_sheet.png`,
`new_close_idle.png`. Acceleration stats ("WASTATS", frames within 0.3 s of a clip blend excluded): at 60 Hz in the run the robe peaks at 30 m/s^2 (p95 19),
cloak 33, hood 32, the hips of the clip itself 26: the cloth is no noisier than the body it rides. At 144 Hz the cloth tracks the hips' step noise
(robe 72 vs hips 63). No NaN or zero-scale bones. The lantern chain is the outlier (p95 69-90, peak 90-190): see What is left.

## What is left
- Grip: the rest pose has flat hands, so the staff and lantern sit at the hands but are not gripped; the wanderer's own clips (Phase 2b) must key the
  finger curls and the Prop_ bones (the soldier clips only wave the hands). A fist rest pose for the right hand is an option.
- Face: skin is plain (no lids or brows modelled, eyes are dark spheres); it only reads as a lit hint under the hood.
- The skirt in the air / stagger poses lifts with the legs (leg weights) and can show the shins; chain stiffness and the leg weight share want a tune with real clips.
- Lantern chain (cloth_springs.gd "lantern" family: stiffness 0.15, colliders hips and left leg) swings hard against the hip colliders; soften or drop those colliders.
- Atlas packing is poor (cloth atlas ~32% covered): the garments are single shells with torn edges, smart UV splits them; a hand-seamed UV pass would double the density.
- The old rig is untouched: nothing activates until the "wanderer" clip archetype exists (WandererClips.available()).

## Second pass (lead review, 24 Nov): face, grip, tunic, skirt, smoothness

Images (docs/world_aaa/wanderer/): `new_close_face.png`, `new_hand_right_staff.png`, `new_hand_left_lantern.png`, `new_walk_front_sheet.png`,
`new_clips_q34_sheet.png` (all in-game, night rig, captures through tools/run_capture.sh), `new_turntable.png`, `new_range_of_motion.png` (Blender).
- Face and hood: the hood is scaled 1.13 x 1.36 x 1.10 about the head (deeper brim, the face sits in its shadow). The body is older and lined (MakeHuman
  age, eye bag, cheek and nose targets) and the high-poly head carries relief for brow ridges, lid folds, eye bags, forehead lines, crow's feet,
  nasolabial folds and two scars; the skin bake adds ruddy cheeks and nose, lips, brows, a short grey-flecked beard, moustache and sideburns, the scars,
  all as object-space masks on the face landmarks (skin_material). Short cropped hair (own part, 2.2k tris). Eyes are sclera spheres with dark irises
  and a small emissive glint each (WA_Glint): under the hood at night they read as two points of light.
- Grip: the pose is baked into the rest. Right hand: wrist turned palm toward the body, loose fist round the staff, the staff on the fist's hinge axis
  (leaning forward-up at rest); left hand: palm down, fingers hooked over the lantern's bail, the lantern hanging from it. Prop_Staff, Prop_Orb,
  Prop_Lantern and Cloth_lantern chain are refitted to the props; the fingers keep their bones, so the clips key finger curls from this closed pose.
- Tunic: a quilted diamond relief (3.2 cm cells, stitched grooves, geometry in the bake source), deep teal (the complement of the crimson robe), darker at
  the hem; the robe and hood palette is deeper (crimson coat, plum mantle and hood).
- Skirt in air / stagger: the lower-leg share of the hem weights is cut to 35% and the front follows the thighs less, so the shins stay covered
  (checked in the q34 sheet: only the lunges show a shin).
- Photoscan: the micro weave of the woollens is ambientCG Fabric030 (CC0 linen, 1K), kept outside the repo; only the baked atlases are committed. Set
  WANDERER_EXT_TEX to the folder holding f030/Fabric030_1K-JPG_Color.jpg to rebuild; without it the old procedural wool.png is used.
- Review scene: the sheet is now a plain grid; views handr / handl / close; `--lv=` experiments on the cloth springs (nocol, dropcol=A+B, colr=x, stiff,
  drag, grav, rad, world), `--fam=`, `--nocap` (stats only, runs headless), `--hz=`.

### Smoothness: what the springs really do (an earlier measurement was wrong)
The first stats read the bones right after `Skeleton3D.advance()`, before the springs ran (they run deferred), so the cloth numbers were the unsimulated
pose and the "lantern 3x the hand" was an artefact. The harness now records on `skeleton_updated`. Run clip, m/s^2 of the bone positions, peak / p95
(hips of the clip itself: 60 Hz 26 / 18, 120 Hz 53 / 36, 144 Hz 63 / 33; its foot-plant steps are the clip's own):

| Hz | family | stock ClothSprings | all colliders off |
|---|---|---|---|
| 60 | robe | 564 / 74 | 34 / 19 |
| 60 | cloak | 1215 / 41 | 48 / 21 |
| 60 | hood | 302 / 97 | 48 / 22 |
| 60 | belt | 67 / 19 | 32 / 19 |
| 120 | robe | 1516 / 108 | 69 / 37 |
| 120 | cloak | 3720 / 65 | 97 / 39 |
| 120 | hood | 655 / 150 | 95 / 37 |
| 144 | robe | 2130 / 116 | 82 / 34 |
| 144 | cloak | 5385 / 59 | 116 / 37 |
| 144 | hood | 695 / 152 | 114 / 35 |

The pops come from the colliders (leg capsules pop the robe and belt: dropping only those takes the robe from 818 to 33; the torso capsules pop the cloak:
422 to 47; the head capsule pops the hood) and they grow with the frame rate (an impulse over 1/dt^2). With the colliders off the cloth follows the hips
within 1.1x at every rate: that is butter-smooth. The lantern chain needs no change: its p95 is 1.0-1.2x its hand bone (60 Hz 50 vs 48, 120 Hz 81 vs 70,
144 Hz 64 vs 67), with colliders on or off. The generic capsules (core/anim/cloth_springs.gd COLLIDERS: thigh 0.12 m, torso 0.14 m) are larger than this model's
thighs and sit inside the robe at rest, so the chains are pushed out every tick. Not changed here (the brief allows the lantern family only): the proposed
patch is to drop the "Hips", "Spine", "Chest", legs and "Head" colliders from the robe, cloak, hood and belt rows of FAMILIES (the skin weights already
make the skirt follow the legs and the cloak the chest), or to size the capsules to this body. Moving the robe/cloak chain bones outward by 1.28x / 1.22x
(done in this build) did not remove the pops.

## Third pass (lead review, 25 Nov): a real man's frame, dark palette, planted staff, soft cloth collision

- **Proportions.** The body is no longer warped: MakeHuman at 1.80 m (head 0.24 m = 1/7.5, pelvis 0.96 m, shoulders 1.50 m). The old garments are
  warped onto it instead (`gzv`: boots stay, the old hip / shoulder / head joint land on the body's own, the hood and what is above ride with the head);
  the hood is scaled 1.08 x 1.30 x 1.06 (was 1.13 x 1.36 x 1.10). Chains, weight thresholds, tunic and hair shells, head cut and shots are placed by the
  body's landmarks (`_lm`), not by absolute heights.
- **Palette.** Coat deep oxblood (0.17, 0.026, 0.03) with sun-faded patches (low-frequency noise lightens), harder hem grime and fold darkening; hood the same
  crimson, mantle plum-crimson, lining almost black (0.035, 0.009, 0.012); tunic a dark teal-green (0.014, 0.05, 0.044) with finer, shallower quilting (2.2 cm cells,
  2 mm relief, softer stitch contrast); trims aged darker brass (albedo x0.4) with the rune glow at 55%.
- **Staff.** The right wrist is cocked so the fingers point level and the fist's hinge across the palm is vertical; the staff stands upright through the fist
  with its foot on the ground (Prop_Staff vertical, head at the fist). The left hand still hooks the lantern's bail.
- **Face in the dark.** Deeper hood plus the near-black lining; the review scene has a `--view=lantern` night shot: moon almost off, the lantern's warm light as
  the only key, the face lit from the lantern side with two eye glints.
- **Cloth collision (core/anim/cloth_springs.gd, new core/anim/cloth_collide.gd).** The engine's spring colliders resolve a penetration in one tick, which is
  the source of the pops (they scale with 1/dt^2). Now the SpringBoneSimulator3D runs free and `ClothCollide` (a SkeletonModifier3D after it) keeps the cloth
  outside the body: capsules sized from the skeleton itself (limb lengths, hip and shoulder widths), the floor included; for each cloth bone's tail and middle the
  penetration becomes a target push, followed by a critically damped spring (acceleration bounded by omega^2 x push, omega 20 rad/s; 32 was tried and the robe
  popped again), and the bone is turned so its tail sits on the pushed point. No colliders are dropped. No allocations after setup; 0.2 ms per update.
  Stats, run clip, m/s^2, peak / p95, colliders ON (soft): hips of the clip 32/22 (60 Hz), 64/43 (120), 76/40 (144).

  | family | 60 Hz | 120 Hz | 144 Hz |
  |---|---|---|---|
  | robe | 52 / 24 | 87 / 44 | 104 / 42 |
  | cloak | 59 / 25 | 120 / 46 | 144 / 43 |
  | hood | 54 / 26 | 107 / 44 | 128 / 42 |
  | belt | 37 / 22 | 78 / 43 | 95 / 40 |

  Stock engine colliders on the earlier model: robe 564/74, 1516/108, 2130/116; cloak 1215/41, 3720/65, 5385/59. ClothSprings has no other user on this branch
  (wanderer_clips.gd only); its API is unchanged (`attach(skeleton)`), so any other model's chains get the same smoother response.

Images of the third pass (docs/world_aaa/wanderer/, in-game, captured through tools/run_capture.sh): `new_rest_front.png`, `new_rest_q34.png`, `new_rest_side.png`,
`new_rest_back.png` (night rig, no clip: the model's own rest, staff upright in the right fist), `new_face_lantern_night.png` (moon almost off, the lantern's
warm light the only key), `new_close_face.png`, `new_hand_right_staff.png`, `new_hand_left_lantern.png`, `new_walk_front_sheet.png`,
`new_run_side_sheet.png`, `new_clips_q34_sheet.png` (the shared "soldier" clips carry the staff on the shoulder: they key the hands, not this rest).
The Blender range-of-motion sheet of pass 2 was removed (it showed the old frame); not re-rendered in this pass.
Soft collision stats on the final model (`--nocap --only=run`): deepest penetration 0.10 m, push applied up to 0.05 m; 0.2 ms per update.

## Fourth pass (lead review, 25 Nov): fabric, hood, LODs, glow drivers, the real clips

- **Fabric.** The baked albedo no longer carries a weave (at the atlas' texel size it aliased into a coarse sponge); the woollens keep only macro variation
  (fading, grime, fold darkening, a quiet mottle). The thread-level detail is a tiled linen derived from the CC0 scan (ambientCG Fabric030 at 512 px,
  contrast reduced to 0.80-1.0, a gentle detail normal, mipmapped): every cloth mesh has a UV2 in metres (cheap box projection / 0.30), and `WandererLook`
  tiles it x2.2 (a 0.136 m tile, threads of about 1 mm) as a multiply detail on WA_Cloth. Checked at 1 m and 5 m.
- **Hood and trims.** Hood and tail albedo (0.105, 0.017, 0.022), mantle (0.085, 0.019, 0.03), roughness 0.97; the trim bands bake roughness from the thread image,
  so only the raised threads are glossy and the ground cloth is matte; the brass is darker, the rune glow at 55%.
- **Glow drivers** (`core/player/wanderer_look.gd`, new): the old shader uniforms as emission multipliers on per-model duplicates of the glb's materials:
  rune_boost on the trims (WA_Cloth) and the staff's runes (WA_Gear), lantern_glow on WA_Glass, orb_boost on WA_Orb. `tick(lantern_glow, rune_boost, orb_boost)`
  writes four floats. To wire it: `look = WLook.new(); look.setup(model)` after `rig.add_child(model)` in `WandererClips.setup`, and
  `look.tick(lantern_light.light_energy / 1.85, rig._rune, (rig._gesture + rig._cast_glow) * 0.35 + rig.charge * 0.2)` in `_gear` (the values CharacterRig
  computes at character_rig.gd:668-671); not wired here because wanderer_clips.gd belongs to the clip branch.
- **LODs.** The glb carries `G_<part>_LOD1` (50% of the triangles) and `_LOD2` (25%) for the 18 big parts; `WandererLook.setup` gives them visibility ranges
  (LOD0 under 12 m, LOD1 12-26 m, LOD2 beyond, no fade, 1.5 m margin). Triangles drawn: 67k (under 12 m), 36k (12-26 m), 21k (beyond). The cloth chains follow:
  `ClothSprings.attach(sk, lod)` / `set_lod(sk, lod)` keep 21, 17 and 9 chains (LOD_STEP), `WandererLook.update_lod(skeleton, camera_distance)` switches by the same distances
  with hysteresis; the soft-collision cost goes 270 -> 163 -> 113 microseconds per update.
- **The real clips.** The branch worktree-agent-ac0a170014c2372a5 (archetype "wanderer", 102 clips) is merged. Mismatch found and fixed on the model side: the clips key
  ABSOLUTE local rotations of Prop_Staff / Prop_Orb, and this model's staff bone was rolled 55.1 deg about its own axis relative to the library's (the grip stage re-aimed the
  bone and kept its old roll): the staff would have swung in a rotated plane. All Prop_ bones now have roll 0 and the global rests of Prop_Staff, Prop_Orb, Prop_Lantern, both
  hands and the arms match the library's exactly (checked, 0.0 deg). Pelvis 0.967 m against the library's 0.95 (ratio 1.018: the runtime's scaling covers it).
  Stats with the real clips, soft colliders on, peak / p95: run 60 Hz robe 36/27, cloak 48/28, hood 47/30 (hips 27/26); 120 Hz robe 65/51, cloak 97/53, hood 93/56 (hips 54/49);
  144 Hz robe 72/40, cloak 94/42, hood 90/47 (hips 63/38); sprint 60 Hz robe 91/71, cloak 106/73, hood 94/75 (hips 85/71).
  The staff bone itself: run 38/30, sprint 92/90, strike_c 200/69 (the blow).
- **Penetration.** Close views of the run, sprint and the lunge (strike_c): the thighs stay in the front slit or behind the panels; no leg passes through the fabric.
  The deepest bone inside a collider after the soft push is 0.06 m in the run and sprint, 0.2 m in the strike_c lunge (a whole-body blow).

Images of the fourth pass (docs/world_aaa/wanderer/, in game, captured through tools/run_capture.sh): `new_fabric_1m.png`, `new_fabric_5m.png`, `new_face_lantern_night.png`
(the `idle_lantern` clip raises the lantern: moon almost off, the lantern the only key; frames 3 and 4 have the lantern in front of the lens), `new_legs_run.png`, `new_legs_sprint.png`,
`new_legs_lunge.png`, `new_glow_rest.png` / `new_glow_boosted.png` (WandererLook: lantern_glow 1 / 1.5, rune_boost 0 / 1, orb_boost 0 / 1: the trims and the staff's runes wake),
`new_lod_14m.png`, `new_lod_30m.png`, `new_clips_q34_sheet.png` (the real wanderer clips: staff upright at his side, the roll tumbles), `new_walk_front_sheet.png`, `new_run_side_sheet.png`.
The rest-pose turntable sheets of pass 3 (`new_rest_*`) predate the quieter weave and the toned hood. Toes: the rest toe height is now 2.0 cm, as the library's (was 0.9 cm).

## Last polish (25 Nov)
- **Oxblood.** Coat (0.115, 0.017, 0.027), sleeves the same, cuffs (0.095, 0.014, 0.024), mantle (0.065, 0.016, 0.030), hood and tail (0.070, 0.012, 0.020): about a third less value than pass 4 and a touch of blue in the shadow; roughness stays 0.9-0.97. In `new_face_lantern_night.png` (the lantern sits a few centimetres from the hood) the hood still reads warm red under the lamp: the lamp is orange (1.0, 0.62, 0.3) and the exposure follows the face. The review scene lamp is now 1.3 (was 2.2) and 0.35 m in front of the lantern; that retake was queued behind a long capture queue and not taken, so the committed night close-up is the earlier lamp setting with the final materials.
- **Atlas.** The island margin was 0.003 of the sheet (about 6 px) around every island: 35% coverage. 0.0008 (about 1.6 px; the 8 px bake dilation fills the gaps) packs the cloth atlas at 63%, island scale averaged so the density stays even. Same 2K sheet, almost twice the texels on the cloth (art/blender/textures/aaa_wanderer/cloth_albedo.png).
- **Turntable.** new_rest_front.png, new_rest_q34.png, new_rest_side.png, new_rest_back.png (in game, night rig, no clip) and new_turntable_final.png (Blender, baked sets, night rig, 4 views).
