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
