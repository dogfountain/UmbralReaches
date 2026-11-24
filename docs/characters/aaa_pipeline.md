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

## The Spitter family on the kit (24 Nov)

spitter, quiller, cinder_caster, chanter, tollman: specs in tools/blender/aaa_chars/<kind>.py (the hooded kinds share
aaa_chars/robed.py: a robe draped from the waist, a fitted tunic with bell sleeves, a hood, a mantle simulated over the
shoulders, and `grip()`, the closed fist's centre). Kit additions (tools/blender/aaa/live_kit.py, end of file): `shell`
(garments cut from the body's surface), `reshape` (forms the targets cannot give), `strap` (bands laid on the skin),
`body_ring`, `hood`, `drape` (cloth simulated from a tent outside the body), `lathe`/`tube`/`blob` props, `detail`
(bake-only surface displacement), `bind_rigid`, `add_prop_bone` (skeleton.add_bone), and an emission bake.

Carried things ride Prop_ bones added after the body is weighted: Prop_sac (spitter, cinder caster: where spitter.gd hangs
its sac), Prop_staff (chanter: the light, its weak point and the origin of its sigil and thread), Prop_hand_r (tollman:
the bell's pivot; cinder caster: the ladle). A carried shaft runs along the thumb at rest (forward, hand open), so the
soldier clips' raised forearm and curled fist stand it up. The game finds them with Spitter.aaa_point / aaa_xform
(core/enemy/spitter.gd); the Tollman's bell is exported as the node "Bell" and hung from the fist as its own node so it
swings.

Torn cloth (24 Nov, lead review): garment_tube and drape tear along a smooth field (live_kit.cloth_field: a ragged hem
with tongues of tatter, a few worn holes, a slit) cut through the faces by live_kit.tear_field, then fray the torn
edges (jittered along the cloth, curled off it, loose threads from the lower edges): no square holes. garment_tube's
`organic=True` is the default (the Wretch's kilt gets it on its next build; `organic=False` is the old per-face tear).
Bandages are flat strips wound in steep diagonal passes that cross. A rig stage that closes a hand (live_kit.fist) marks
the .blend: the gear stage then refuses to run until the body stage is run again.

Lead review round 3 (24 Nov): bandages lie ON the skin (live_kit.bandages_fit: the gaunt's flat-strip bandages from the
other kit branch, ported as live_kit.bandages, with every point of both strip edges snapped to the body's surface);
garments are turned out from the body (live_kit.orient_out: drawn one-sided in game, an inward-wound cloth vanished on
its near side); hanging skirts, robes, kilts and aprons are rebound to the hips and both legs together
(live_kit.skirt_weights: no cloth torn between the thighs in a stride or a death sprawl); a hood can be mirrored after its
sim (hood(symmetric=True), the quiller's); a drape can be relaxed after it settles (drape(relax=n)); aaa_char's bake stage
leaves the meshes it is not baking out of Cycles' scene (half the memory); REVIEW_NO_SHADOW keeps a prop held level at rest
from shading the clothes in the turntable.
