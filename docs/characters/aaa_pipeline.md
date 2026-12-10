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

## The life-model pass (9 Dec): photographed skin, fitted garments, mocap

Luke, 9 Dec, on the kit's foes with their full meshes restored: "even with increasing triangle count those models are -a
quality", "extremely unpolished", "i dont want more triangles with no added depth", "we must convert everything to models
instead of code", "implement triple a models for everything with proper animations". He allowed safe free downloads the same
day, so "no generated or bought meshes" above no longer holds for living things: nothing is bought, but the bodies, skins,
clothes and motion below are CC0 work by other people, listed in `assets/provenance.csv`.

**What changed in kind.** The kit's bodies were MakeHuman shapes with a procedural skin and cloth built from tubes with
triangle-toothed hems. The pass keeps each character's shape and design and replaces what read as cheap: the skin is a
photograph (MakeHuman's skins), repainted per kind; the clothes are real garments fitted by MPFB, with their own normal maps
where the asset has one; a torn edge is alpha in the picture, not cut triangles; every material is albedo + normal + ORM
(+ emission); motion is captured, not keyed by formula.

**Needs:** Blender 5.3 with the MPFB extension 2.0.18 (MakeHuman's asset packs in its user data), run headless:
`blender -b --factory-startup -P <script> -- <args>`. The exports go through `tools/aaa_import.gd` for the bone map
(`godot --headless --path . --import --quit`, then `--script res://tools/aaa_import.gd`, then the import again).

### Villagers: `tools/blender/aaa_folk.py`

`-- --body man|woman|oldman|oldwoman|child|man_b|woman_b|oldman_b|oldwoman_b` writes `art/models/aaa/folk_<body>.gltf`
(pictures shared in `art/models/aaa/folk_tex/`) and that body's entry in `core/life/village/folk_data.gd` (generated: the
joints and the pieces it can wear). One body holds every piece a villager of that kind can wear (hoods, hair, beards, tops,
legs, footwear) and its skin cut into regions; `core/life/village/folk_model.gd` shows the pieces an outfit names and the
skin regions it leaves bare, so nothing pokes through cloth. The `_b` bodies are a second face and build (other proportions,
MakeHuman's detail targets, another photographed skin): `body_of()` gives them to every other villager by seed.

In the game the villager's old rig (`villager_rig.gd` on `dwarf_rig.gd`, 15 bones posed by formula) stays as the driver: it
builds no body of its own, only the tools, and `folk_model.gd` carries its pose onto the model's skeleton each time the rig
updates. Every act, gesture and carry written for the old rig therefore still plays. Walking legs, hips and free arms come
from a captured walk (`anim_folk.glb`, retargeted from Quaternius' Universal Animation Library by
`tools/blender/aaa_folk_clips.py`). Review: `zz/village_studio.tscn` (`--pose=hold` shows a tool as the game carries it),
`zz/npc_studio.tscn`, `zz/villager_studio.tscn` (the real `Villager`, one act at a time).

**The tavern's dwarves** (9 Dec) are two more bodies, `--body dwarf|dwarf_b`: short thick legs (the base mesh remapped in
height before skin, rig and clothes: the spec's `legs`), a broad chest, a large head and hands, heavy brows, three beards
grown from one CC0 tuft beard (`GROW`), and a hem bone on each thigh (a piece flagged `seat`: `hem_bones()`), which
`folk_model.gd` lays flat for a seated rig so a tunic's hem rests on the bench. `dwarf_rig.gd` builds no body any more
(its mesh builders and the Keg's mesh warm-up are gone); it keeps its own rest (`dirs`: forearms forward for the tankard,
a seated one's thighs forward) and draws the dress and colours by seed (`_look`). The tankard and the keep's cloth are
still its own props, on the model's hands. Review: `zz/story_studio.tscn`, `zz/npc_studio.tscn`.

Left out: faces that speak (the jaw and lids move; no visemes), cloth that swings on springs (skirts follow the legs by
weights), a helm, cap or apron for the dwarves (a helmed one wears mail, the keep a linen smock), posed thumbs.

### Foes: `tools/blender/aaa_foe.py` and one spec a kind in `tools/blender/aaa_foes/`

`-- --kind <kind> --props [--from OLD.glb]` once, from the old model: saves the kind's hard gear (the meshes its spec
names) and the old rig's extra bones (`Prop_*`, `Cloth_*`) to `art/blender/foe_props/<kind>.blend`. Then
`-- --kind <kind> [--blend FILE] [--out FILE]` builds `art/models/aaa/<kind>.glb`: the body shaped by the kind's old recipe
(`aaa_chars/<kind>.py` MACRO and TARGETS, so each keeps its build), MakeHuman's skin repainted dead in the body's own space
(tone, mottling, bruises, veins, crackle, soil, and the spec's own `skin(c)` marks: the Husk's stitched gut, the Ossuant's
skull), garments torn by alpha, glowing irises, claws, and the carried gear set on the new body's bones. The skeleton is
the same "UmbralHumanoid" (plus Jaw and the lids), so the archetype clips play on it unchanged.

A spec is a dict and optional hooks (see `aaa_foes/husk.py`, the worked example; the builder's header lists every key):
`skin(c)` paints the kind's own marks, `fit(name, o, P)` takes a garment apart before it is weighted (a robe cut to a kilt),
`cut(h, P)` removes skin the kind never shows (under a whole robe, behind a hood) before the body is decimated,
`gear(arm, objs)` seats the carried gear last. `"soles"` is how far the feet may sink to stand on the ground (the Gaunt's
long legs), `"hood": (lift, back)` opens a hood off the face, and `"prop_ref"` names one bone both rigs share (Hips, Neck):
every carried part then moves as far as that bone did (the old rig's Chest and UpperChest stood 0.10 and 0.15 m above the new
ones, so a cradle on the breast dropped and a strap across two bones sheared). Three families share a helper each:
`_hollowed.py` (wretch, gaunt, pilgrim), `_robed.py` (chanter, tollman, quiller: hidden skin off, decimation by part) and
`_carried.py` (spitter, cinder_caster, ossuant, bulwark: gear repainted and reseated). The game's contract is unchanged:
`core/enemy/grunt_model.gd` loads `<kind>.glb`, `ClipRig` wraps each material in the foe shader (a material needs its
albedo, normal and ORM pictures; a two-sided one may cut by its alpha since 9 Dec, `grunt_pbr_body.gdshaderinc`).
Review in the engine: `tools/foe_reel.tscn -- --kind=<kind> [--close=<Bone>] [--only=idle,walk,strike]`.

**The rest pose is the library's, not MakeHuman's** (`rest_pose`, the builder's last step). The game's retarget takes a
model's rest for the pose the shared clips are keyed from (`aaa/skeleton.py`: arms straight and 45 degrees down, hands
flat, palms down). MakeHuman rests with the forearms 46 degrees forward and the fingers half closed, so every clip bent the
elbows that much further: a guard stood with its fists by its ears (the old kit foes did too; only the mannequin was
right). The builder straightens the forearms and hands into the library's rest and applies it. A hand that holds a
`Prop_` bone rests as a fist round it, the thumb closed over the shaft (MakeHuman's stood straight out past the fist),
because `ClipRig` keeps those fingers at rest; what rides that bone keeps the way it was built (shaft forward or upright through a palm-down fist) and moves to the new fist without turning. A kind's
script must not curl that hand again (`AaaGrip` with `curl` 0: the Pilgrim, whose staff it only keeps upright).

**A carried arm leans in** (`tools/blender/aaa_anim.py`, the archetypes' base poses). The pose language's lean on an
upper arm is out from the rest, and the rest is the A-pose (45 degrees out): a base pose with a positive lean holds the
arms wider than the rest in every clip built on it (9 Dec: every foe stood with its arms out). Preview a change on the
mannequin before the full build: `-- --arch soldier --only idle,walk,strike --preview DIR` writes strips and exports
nothing.

## The wanderer's hood and mantle: the glb is the source of truth (10 Dec)

**`art/models/aaa/wanderer.glb` is the source of truth for the wanderer's hood (`G_Hood`), mantle (`G_Mantle`) and the coat's
collar, not `art/blender/aaa_wanderer.blend`.** The blend still holds the OLD hood and mantle (before hoodfix); do not rebuild
the glb from it: a rebuild would bring back the old hood and mantle and every defect the tools below removed. The cloth was
reworked in the glb's binary, in place, by
`tools/blender/glb_splice.py`-based tools, each marking the meshes it did (mesh extras `hoodfix`, `shoulderfix`, `seamfix`,
`foldfix`, `lodfix`, `chinfix`, `wallfix`) and refusing a second run without `--force` (never run `wanderer_hoodfix.py` again on a processed
file; `--force` only on a tool that changed):

| order | tool (`tools/blender/aaa/`) | what it did to the cloth | wanderer.glb md5 after |
|---|---|---|---|
| 1 | `wanderer_hoodfix.py` | the hood's wall and trim band cut again, fitted round his head | (not recorded) |
| 2 | `wanderer_shoulderfix.py` | the mantle's outer wall, shoulders, the coat under it | (not recorded) |
| 3 | `wanderer_seamfix.py` | welds within 2 mm, the hood's hem seated on the mantle, the coat's collar set in, the front slit's weights | `b4bdeaabb68691c7f6d9ec034c9bb59b` |
| 4 | `wanderer_foldfix.py` | normals against faces, flipped triangles eased (weights), UV strays on the atlas's black | (with 5) |
| 5 | `wanderer_lodfix.py` | the far hoods cut again from the near hood | `6041420994ade52cad38be24b9fca884` (the composite "m2") |
| 6 | `wanderer_chinfix.py` | the cut rims sewn (hood opening, mantle yoke and shoulders), T-junctions, normals, strays, the far mantles, the coat tucked in | `25ed49a225881aab92c7218b84aa7c7b` |
| 7 | `wanderer_wallfix.py` | the mantle's inner wall opened 12 mm from the outer (positions only, 108 places on each of the three mantles): no dark flaps over the hem band, no crease under the collar | `788a38ccdce6b5dc814b354a3a7a4772` ("m6") |

`wanderer_chinfix.py` (10 Dec; stills of the bows poses: purple and blue shards at the hood opening's bottom tip, a red sliver and
dark creases at the q34r shoulder, the coat through the far mantles): the hood's trim band and wool wall, and the mantle's tiers,
were cut open along their rims 0.3-8 mm apart with different skin weights on each side, so a head turn or bow parted them by up
to 12 cm. It sews every such rim (places set onto the other rim's edge with the two sides' mean weights, T-junction fans so both
sides share vertices), sets the normals that faced against their triangles (the far mantles had 50), lays the stray UV
islands on a neighbouring island with clean AO where its colour is the one they had (2 of the 7 on `G_Hood`/`G_Mantle`; the other
5 are the hood band's own dark tail, or have only a black or other-coloured neighbour, and laying them there turned the band's
tail purple or the wool black in the stills, so they stay: `ALB_RATIO`), replaces `G_Mantle_LOD1/_LOD2` with the near mantle's arrays (the far mantles were cut from the mantle
before shoulderfix and had slits of their own at the shoulders: 588 and 844 triangles more, one draw each, ranges unchanged:
LOD0 to 12 m, LOD1 12-26 m, LOD2 from 26 m) and sets the coat's places that stand out of the cloth over them in any pose in under it
(`G_Coat` and its two levels, by at most 2 cm). Idempotent; check printed per mesh and against `seamfix.Check` (the gate).

```sh
tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup -P tools/blender/aaa/wanderer_chinfix.py -- --glb copy.glb --out candidate.glb
python3 tools/blender/reduce_check.py art/models/aaa/wanderer.glb candidate.glb     # 0 PROBLEM lines, then install, import, stills
```

`wanderer_lipfix.py` (10 Dec; NOT applied, kept as the record): a second skin under the hood's lip / the mantle's hem underside, built for the
bows poses' navy spikes beside the hood opening's tip and the dark flaps over the mantle's hem band (`hitb`). An engine id map (a studio
copy drawing each triangle in its own colour; the engine's triangle ids are NOT the glb's: Godot reorders them at import, match by centroid)
showed (1) the hood spikes are the hood's lip band's back faces, but a hood shell moves `_face_plane`'s rim (`wanderer_layers.gd`: the hood
vertex nearest the opening's centre per sector) at the tip by 28 mm, so it is not applied; (2) the `hitb` flaps are mantle triangles 770, 768,
683, 769 seen from their back: the mantle is two walls 3-11 mm apart (298 inner-wall triangles of 1202), and in the bowed pose the inner wall
comes through the outer one; the hem shell did not touch them (m5 = m4 in every still).

`wanderer_wallfix.py` (10 Dec, m6): the inner wall's places that touch only inner-wall triangles (108 of 248; the rest are seams shared with
the outer wall and stay, so the shell stays closed) move 12 mm further in along their normals; positions only (one POSITION accessor per
mantle, three meshes). The inner wall: facing the body with an outward-facing triangle within 12 mm behind it. Engine stills m4 vs m6
(shots/char_m4_*, char_m6_*): the hitb flaps over the hem band are gone (also on LOD1), the dark crease under the right shoulder's collar in
idle hood_q34r is gone, land_a and the walk are clean, the hood and LOD sheets are unchanged. NOT fixed: the small red patch on that shoulder
(inside outer triangle 44, unchanged: not the inner wall, probably the push or the shadow) and the hood's lip spikes (the `_face_plane`
code, not the glb). `--single` (delete the inner wall) was tried offline and rejected: 9.8 k px see-through, 3x the back-face pixels.
