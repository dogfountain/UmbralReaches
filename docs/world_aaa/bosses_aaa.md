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
- **Game mesh**: decimated per part, skin under clothing culled (never seen, and it would poke through in motion), cloth given
  thickness after the bake, UVs in one atlas, the parts joined into one mesh a texture set (two draw calls + shadows).
  Godot's importer generates the LODs (`meshes/generate_lods`), the textures import VRAM-compressed with mipmaps (their
  `.import` files are written with the maps).
- **Rig**: UmbralHumanoid fitted to the MakeHuman joints (live_kit.rig), plus `Cloth_<family>_<k>_<seg>` chains (robe, cloak,
  sleeves, belt, lantern: core/anim/cloth_springs.gd springs them in game) and `Prop_` bones (the crozier, the anchor and its
  chain, the petals of the horn, the halo). The Thornwarden is on its own quadruped plan (tools/blender/aaa/quad_rig.py).
- **Clips**: keyed in the pose language of tools/blender/aaa/anim_lib.py (splines, follow-through springs, leg IK so a planted
  foot stays planted), with `boss_anim.Clip`'s automatic steps (a foot whose keyed place moves is lifted while it moves: no
  slide between keys) and `boss_anim.XRig`'s props (world-steered: the anchor's chain hangs plumb from a moving fist unless a
  clip swings it; or local: petals on a horn). Names and contact times are the old models' (the fights are timed to them),
  exported at 30 fps with the mesh (clip_rate 1).
- **Game** (core/enemy/clip_rig.gd, core/enemy/boss_kit.gd): `BossKit.is_aaa(id)` (the baked set is in) switches a boss to
  its AAA model; `ClipRig` dresses each surface with its set in grunt_pbr (one material per set shared by every copy, so the
  loading screen's warm copy compiles the very pipeline the fight draws with and holds the textures), springs the Cloth_
  chains, and the sockets map to UmbralHumanoid joints (`BossKit.AAA_SOCKETS`) and the Prop_ bones.

## The five

(designs in each spec's header; numbers below are measured)

### The Bone Abbot
### The Anchoress
### The Speaking Crown
### The Ascended Warden
### The Thornwarden
