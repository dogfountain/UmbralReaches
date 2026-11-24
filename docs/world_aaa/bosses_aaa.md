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
