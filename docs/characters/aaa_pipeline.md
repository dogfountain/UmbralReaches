# AAA characters, in-house (24 Nov)

Luke: "Our biggest issue is models of enemies, the wanderer, and bosses ... fully in house but implement the shared body
for animations and everything else". Every character model is authored in Blender by us (no generated or bought meshes),
reviewed from renders, and the humanoids share ONE skeleton and ONE animation library. Supersedes "regular enemies keep
their models" (18 Nov): the enemies are rebuilt too.

## Base meshes are generated (24 Nov)

The all-scripted pilot (tools/blender/aaa_wretch.py, branch worktree-agent-a06f434ef6d6e7cf9) proved the production
stages (game mesh, LODs, bakes, smart materials, weights on UmbralHumanoid, Godot import, under the memory guard) but not
the forms: hands, face, anatomy built by code read as a mannequin, worse than the current Wretch. Luke chose generated base
meshes: each character's sculpt-level high-poly comes from the Blender plugin's 3D generator (mcp__blender__generate_3d,
A-pose, from our own design brief or concept image), then everything after it is ours: cleanup, retopology to budget, UVs,
bakes high to low, our smart materials over the generated colour, rig on UmbralHumanoid, the shared animation library,
LODs, export, review. Stages 2-5 below (base body, sculpt, cloth, hair) become fixes and additions on the generated mesh.

## Why the current models fall short

Today's bodies (tools/blender/grunt_*.py, biped_*.py, boss_*.py, wanderer.blend) are assembled from primitives,
metaballs and displacement, each on its own ad-hoc skeleton (a bone per rig socket), most posed by formula
(CharacterRig, HunchRig, QuadRig). Shapes read as parts, surfaces carry no sculpted detail, cloth is shaped tubes, the
materials are generic, and every character's motion is its own. AAA characters are a sculpted high-poly baked onto a
clean game mesh, real cloth, directed materials, and motion that somebody animated, shared across a cast.

## The bar (every character, checked from renders and in game)

| tier | triangles (LOD0) | textures | LODs |
|---|---|---|---|
| the wanderer | 40-60k | 4K set (albedo, normal, ORM, emission where it glows) | 3 (50%, 20%, 8%) |
| bosses | 30-80k | 4K set | 3 |
| regular enemies | 10-20k | 2K set | 3 |

Review checklist (a turntable at 6 angles + 3 in-game shots, side by side with the current model):
- silhouette reads at 30 m against the night (the Realm is dark: rim and emission do the work there);
- material breakup up close: no surface is one flat colour; edges worn, crevices grimed, from the bakes;
- sculpted detail in the normal map (folds, seams, sinew, chips), not painted noise;
- cloth hangs and folds as cloth (simulated), armour reads as forged, bone as bone;
- no stretched UVs, no seams across the face or chest, texel density even within a character;
- deforms cleanly in the extreme poses of the library (deep crouch, overhead swing, death sprawl).

Style: Enshrouded's build style (stylized realism, readable shapes, rich worn materials), our own designs
(docs/PILLARS.md, docs/LORE.md); bosses keep their own creative designs.

## The shared humanoid skeleton ("UmbralHumanoid")

Bone names are Godot's SkeletonProfileHumanoid names, so Godot's retargeting (import BoneMap to that profile) plays one
library on every humanoid whatever its proportions:

Root, Hips, Spine, Chest, UpperChest, Neck, Head, Jaw, LeftEye, RightEye,
LeftShoulder, LeftUpperArm, LeftLowerArm, LeftHand, (fingers: LeftThumbMetacarpal/Proximal/Distal,
LeftIndexProximal/Intermediate/Distal, Middle, Ring, Little likewise), the Right side mirrored,
LeftUpperLeg, LeftLowerLeg, LeftFoot, LeftToes, the Right side mirrored.

Rules:
- metres, +Z up in Blender (exported +Y up), the character faces -Y in Blender (+Z forward in Godot: the game's foes
  face -Z after the import's turn: check with a turntable in game), feet on the origin, Root at the origin;
- rest pose: A-pose (arms 45 deg down), legs straight, palms down; every model of the cast rests on the same pose;
- extra bones are allowed AFTER the profile's (cloth chains "Cloth_<name>_<n>", props "Prop_<socket>", tails, horns),
  named so the library ignores them and the game's procedural layers (springs) drive them;
- the game's sockets (ClipRig.socket_bones: staff_tip, muzzle, head, hand_l/r, chest ...) map to bones or Prop_ bones.

Non-humanoids (crawler, leaper, burrower, mite, spitter, the quadrupeds) get their own skeletons per body plan
(quadruped, insectoid), one library per plan, the same production pipeline.

## The pipeline (tools/blender/aaa/, one library; every character is a script that uses it)

1. Concept: a front/side/back sheet (rendered blockout + paint-over notes in the doc), approved by Luke first.
2. Base body: the shared base mesh on UmbralHumanoid, shaped by proportion parameters (height, mass, hunch, limb
   length, head size) and anatomical forms; never a fresh body from primitives.
3. High-poly: multires sculpt passes driven by guide curves and masks (muscle groups, sinew, ribs, wrinkles, scars),
   layered detail maps (pores, cloth weave, bone grain); hard-surface pieces (armour, bone plates, iron, wood) with
   bevels, panels, booleans and damage passes.
4. Cloth: Blender cloth simulation on the posed base body (robes, tabards, hoods, capes, wraps, rope), settled and
   applied; thickness by solidify; tears and frayed hems as geometry.
5. Hair and fur: hair curves converted to cards (alpha textures baked in-house).
6. Game mesh: retopology to the tier's budget (quads where it deforms, loops at joints), UVs (even texel density,
   seams hidden), weights from the skeleton (auto + corrective passes, checked in the library's extreme poses).
7. Bakes high to low: normal, AO, curvature, thickness, ID.
8. Smart materials (node groups in the library): skin, cloth, leather, iron, bone, wood, chitin, ember; wear from
   curvature, grime from AO, colour variation from noise, per-character tint; exported as albedo/normal/ORM/emission.
9. LODs (decimated from the game mesh, same skeleton), export GLB, Godot import with the BoneMap.
10. Review: turntable renders + in-game shots against the bar; perf check with zz/perf_tour.tscn at a camp of them.

## The shared animation library

Authored in Blender on UmbralHumanoid (keyframed by us, no bought mocap), exported once as an animation-only GLB and
imported as an AnimationLibrary; every humanoid plays it through ClipRig (core/enemy/clip_rig.gd), which already
answers Enemy's calls (animate / telegraph / strike / flinch / stagger / howl / collapse / socket / muzzle).
Clips (ClipRig's names first): idle, walk, run, windup, windup_hold, strike, stagger, howl, air, land, death; then
hit_front/hit_back, turn_l/turn_r, sprint, block, cast, strike_b (a second blow), and per-archetype sets (shambler,
soldier, caster, brute) that share the skeleton. The game's procedural layers stay on top (foot IK on the ground, the
follow-through springs on cloth and Prop_ bones, the head's look).

## Order

1. Foundation (two agents in parallel, both Blender): (a) UmbralHumanoid + base body + the aaa/ pipeline library,
   proven on the Wretch; (b) the animation library + Godot import/retarget + ClipRig on it, proven on the Wretch.
2. Luke judges the Wretch (renders + in game) against the current one.
3. Bosses (the Bone Abbot first), then the other humanoid enemies, then the creature plans, then the wanderer moved onto
   UmbralHumanoid (art/blender/wanderer.blend is improved, never rebuilt; CharacterRig keeps its procedural layers over
   the clips).

## The hollowed and the Ossuary dead on the kit (24 Nov)

Gaunt, Pilgrim, Husk, Ossuant and Bulwark are specs in tools/blender/aaa_chars/ built by tools/blender/aaa_char.py like the
Wretch. Kit helpers added for them (tools/blender/aaa/live_kit.py, additive): `ground` (stand a tall or short macro on
z = 0; a spec sets GROUND), `hood` (a cowl and mantle shelled from the body, optionally pushed to a loose cowl, cloth-simmed
and torn; with no face opening it is the Bulwark's great helm), `torso_band` on `trunk_profile` (linen, belts, straps that
follow the trunk's real outline), `planks` (door-shield, two material slots), `staff`, `skull` and `skull_disp` (a skull
drawn from the body's own MakeHuman head; the move is straight back, not along normals), `spikes`, `join`,
`relax_edges` (rounds a tear's staircase), `smooth_weights` (long robes), `hard_plate(keep=, smooth=)`; a spec's `extra`
may return a move (n, 3) or a (D, V) pair. aaa_char.py hooks: GROUND, gear_binders (may add Prop_ bones with
skeleton.add_extra), after_bind, NODE_NAMES (the Bulwark's shield exports as the node Kin_shield_hand_l on bone
Prop_shield, its socket "shield"). Strips: `tools/foe_reel.tscn -- --kind=<kind>`.

Night and finish pass (24 Nov):
- Metal: aaa_mats' forged and iron materials carry an AAA_METAL mask node (steel ~0.9, rust in the recesses lower,
  worn edges up to 1). The kit's bake (live_kit._bake_metal) wires it to emission for one EMIT bake and packs it into
  the ORM's blue, which the grunt shader reads as METALLIC. Forged plate is fine peening (voronoi ~230), shallow dents,
  bright worn edges (pointiness) and rust in the recesses, not coarse hammering.
- Skin: live_kit.high writes the point attribute "aaa_region" on the high (knuckles, brow, neck, elbows, knees, hands).
  The skin materials scale a pore and fine-wrinkle bump by it, break up the roughness, and add faint veins and mottling,
  all baked into the body maps.
- Plate structure: live_kit.rolled_edge puts a rolled rim along every open edge of a plate, with rivets set in from it.
  The Bulwark's rims are a part of their own (no subdivision), its mace a forged flanged head with a leather grip and a
  pommel, its boots modelled (sliced along the foot) with forged toe caps.
- Cloth: grunt_pbr_2s draws both faces; a back face is lifted (AO eased) and thin cloth takes BACKLIGHT, so a robe's
  inside reads as cloth.
- Review in game light: tools/foe_reel.tscn -- --kind=<kind> --night (the Realm's Environment and Moon), run through
  tools/run_capture.sh; --close=<bone> for a fist or a face.
- Photoscanned detail (25 Nov): aaa_mats.PHOTO puts a CC0 ambientCG set under each kind (Fabric083 cloth, Fabric030 linen,
  Rope001, Leather037, Metal041A/055A iron, Planks037A wood, Leather008 skin pores, Plaster001 bone). Each set is
  box-projected in object space: its height is a bump, its colour's luminance breaks up our palette, and its roughness
  is mixed in. The images are read from a local folder (env AAA_CC0) and never committed; only the bakes are. Without
  the folder the procedural materials stand alone.
- hood(vdrop=, arm_cut=) hangs a mantle longer at the front and back centre than over the arms, giving a curved hem
  instead of a flat slab over the shoulders.

## Kit reconcile owed (25 Nov)

The Husk and Spitter family agents grew the shared kit in parallel. The merge kept the Husk agent's kit
(`live_kit.py`, `skeleton.py`, `aaa_char.py`, `aaa_chars/aaa_mats.py`) whole. The Spitter family's specs
(`aaa_chars/spitter.py`, `quiller.py`, `cinder_caster.py`, `chanter.py`, `tollman.py`) were written against its own kit,
which named things differently: `skeleton.add_bone` (here `add_extra`), `live_kit.export(path, parts, extra=...)` (here
`names=`), `live_kit.bake(..., emit=True)` with `EMIT_PASS` (here `ao_samples=`), plus its own material helpers. Their
GLBs in `art/models/aaa/` are built and shipped; before any of the five is rebuilt, port its spec to this kit (or add
those calls here). The Spitter branch's own kit is the second parent of the commit "Merge the Spitter family enemies":
`git show <that merge>^2:tools/blender/aaa/live_kit.py` (likewise for the other three files).
