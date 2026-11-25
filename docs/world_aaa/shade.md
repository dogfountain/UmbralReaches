# The Hollow One (the Shade), AAA rebuild

Luke, 24 Nov: "improve shade model to something way better". The Shade (core/enemy/shade.gd) was a sphere void, a code-built
bone mask (CreatureMesh), two code-built arms, a ring of code-built shards and a lathe shroud with a shader. It is now a
Blender-authored creature (tools/blender/shade_aaa.py and its modules), baked, rigged, animated in-house and driven by its
state in game. The gameplay contract is unchanged: born when Gloom caps, hovers HOVER (3.4 m) above the wanderer's feet,
closes at SPEED 6 m/s (between walk and sprint), takes within REACH 1.8 m, cannot be hurt, unmade only by light; the class
Shade, its group, its hurtbox ("Hurt") and its API (target, speed, take_hit, unmake_by_light, dissipate, _dying) stay.

## Design

A six-metre shroud, read at night by its silhouette and a few glowing accents (dark-night-bright-landmarks):

- **The mantle**: a great aubergine-black cloak of rotting ceremonial cloth thrown back over the shoulders (the arms hang
  free in front of it), long behind, torn into nine tails that fray into smoke at the hem. A tarnished gold-thread lattice
  band above the fray and down both front edges; mould and grime toward the hem; moth holes.
- **The robe**: oxblood crimson under the mantle, pleated, flared on the smoke the body is, its own gold band, ragged hem.
- **The stole**: a sapphire capelet over the shoulders (it hides where the arms come out), a wide embroidered band, cut
  into fourteen scallops; six pale linen prayer strips with dark glyphs hang from its front (pale accents that swing).
- **The hood**: a cowl with a pointed (gothic) opening and a tall peak swept back; its inside is a void (an unshaded black
  shell) that swallows light. A long tail (liripipe) falls from the peak down the back over the mantle.
- **The mask**: a cracked ceremonial bone mask, not a face: a keel down the middle, planes falling to square temples and
  angled cheekbone ridges, a heavy frowning brow shelf over deep almond sockets, a narrow nasal pit, ritual engraving
  (tear-lines filled with oxblood pigment, arcs on the brow, dots round the sockets), a great crack from the brow through
  the left socket with branches, violet light in the cracks. A separate jaw with uneven long teeth and fangs drops when it
  seizes. Two cold cyan eyes deep in the sockets, with wisps.
- **The crown**: a diadem of blackened, hammered iron round the hood's opening (temple to temple, riveted), nine bone
  tines fused to it by knuckled bosses, fanned like a radiant crown and swept back over the cowl; some forked, three
  snapped; growth rings, fluting, violet cracks near the tips.
- **The arms**: long, wasted skin over bone, grey-violet and bruised, an elbow knob, the ulna's ridge, tendons; hands
  with four-jointed fingers (a claw bone past the distal) and an opposed hooked thumb, blackening down to glossy claws.
  At rest the fingers fold like a spider's legs; reaching, they unfold and spread.
- **The halo**: thirteen shards behind the head (dark obsidian glass with violet light inside, and bone splinters with
  glowing veins), turning slowly, a violet light at its centre that glows in the Shade's own fog.
- **Presence**: fog shed from the hem (a FogVolume round the lower body and smoke rising off a ring at the hem, drifting
  with the wind), violet motes, the pool of shadow under it, the halo's violet light, the eyes' cold light; the camera
  trembles as it nears; the mask's cracks, the crown and the eyes brighten as it reaches.

Palette (basis.md, "vibrant but dark"): jewel tones at dark values: aubergine, oxblood, sapphire, tarnished gold, bone
ivory; the light accents are violet (cracks, halo, shards) and cold cyan (eyes).

## Build (tools/blender)

| file | what |
|---|---|
| shade_aaa.py | the stage runner, the rig (UmbralHumanoid names), forms stage, preview renders |
| shade_forms.py | joints, tubes, arms + hands, mask + relief + cracks, jaw, teeth, crown (band, tines, rivets), eyes, hood, hood tail, shards; their carve passes for the highs |
| shade_stages.py | cloth: the proxy body, robe / mantle / stole draped by Blender's cloth sim, prayer strips, Cloth_ chains and the cloth weights, the cloth highs |
| shade_bake.py | game (UV packing per set, UV2, the void, LOD1/LOD2), bakes and the numpy smart materials |
| shade_clips.py | the pose solver, the clips, keying, the speed/acceleration readout |
| shade_ship.py | anim, export, review |

Every stage is its own process under tools/blender/run_guarded.sh:

    tools/blender/run_guarded.sh blender -b --python tools/blender/shade_aaa.py -- --stage forms
    ... --stage cloth | game | bake --set head | bake --set limb | bake --set cloth | anim | export | review [--which ...]

Source: art/blender/aaa_shade.blend. Output: art/models/aaa/shade.glb and art/models/aaa/shade/shade_<set>_<map>.png.

## The rig

UmbralHumanoid's profile names without the legs (Root, Hips .. Head, Jaw, Eyes, Shoulders, arms, hands, fingers), plus
after the profile: a claw bone per finger and thumb (`<Side><Finger>Tip`) and the spring chains
`Cloth_<family>_<k>_<seg>` that core/anim/cloth_springs.gd simulates: mantle 10 chains x 4, shroud (robe) 6 x 3, liripipe
1 x 4, strip 6 x 2. The clips never key a Cloth_ bone. Blender origin = the ground under it; the core (the Shade node's
origin) is at z 3.4; the model is placed at y -HOVER and turned 180 degrees in game (authored facing -Y).

## Budgets

(see "Numbers" below for the measured values)

- LOD0 target 25-40k triangles; LOD1 50 %, LOD2 20 % (decimated, the same rig), switched by visibility ranges with a
  dithered fade (LOD_END 26 / 60 m, 4 m fade).
- Three 2K texture sets: head (mask, jaw, teeth, crown), limb (arms, halo shards), cloth (robe, mantle, stole, hood, tail,
  strips). Each: albedo (the cloth's alpha carries its tears), tangent normal, ORM (AO, roughness, metal), emission
  (head, limb).

## Clips (30 fps, keyed every frame, in the GLB)

| clip | length | loop | what |
|---|---|---|---|
| idle | 4.0 s | yes | the hover: a slow bob, the breath, the head's drift, the fingers rippling one after another |
| chase | 2.0 s | yes | the glide: leaned in, head kept level, arms trailing and stroking in opposition |
| reach | 2.0 s | yes | arms raised to the wanderer, fingers unfolded and grasping at air, jaw parting |
| take | 1.2 s | no | the seize: arms open wide, snap shut, jaw drops, it lunges and pulls in |
| recoil | 1.8 s | no | flinching from light: rears back over 0.7 s, forearms over the mask, held, eased back to the idle's first pose |
| unmake | 1.4 s | no | torn apart in light: arms flung wide, head thrown back, rising, no shudder (it read as popping at 60 and 144 Hz) |
| emerge | 1.3 s | no | born: unfolds from a curled knot of limbs into the hover |

Every number of a pose moves on a C1 Catmull-Rom spline through key poses (periodic for the loops) plus sines whose
periods divide the loop, so the loop seam is as smooth as any frame. The anim stage prints, per clip, the peak speed and
acceleration of the claws, hands, head and jaw and any frame whose acceleration jumps over 3.5x its neighbours (a pop).

In game (core/enemy/shade.gd): an AnimationTree: Blend2 idle/chase by speed, Blend2 with reach by closeness (eased),
a OneShot for emerge (at birth), recoil (a bolt passes through it; light ahead on its line), take and unmake, faded on
eased curves. A SkeletonModifier (Shade.Look) turns the neck and head to the wanderer (damped, limited to 55 degrees).
ClothSprings.attach(skel, 3.3) runs the chains; ClothSprings.blow pushes them with WxState's wind and against the Shade's
own motion every frame; the cloth shader adds the wind's ripple (core/weather/wind.gdshaderinc) and the trailing drift.

## Warm-up and pooling (no hitch at a birth, no growth over a night)

ui/loading_screen.gd already shows one of each foe behind the cover, Shade included: the warm Shade builds the model, its
materials (world/vfx/shade_cloth / shade_bone / shade_glow), the fog, the emitters, and draws them once. It also calls
Shade.prepare(), which builds the pool's model (with everything that rides it: the Look modifier, the spring simulator and
its colliders, the halo mount and its light, the eye light and wisps, the fog volume, the hem smoke and motes with their own
process material, the shadow pool) hidden and still under the zone. A birth takes that model and resets it (the shards to
their rest, the lights, the look, the emitters restarted); only the Shade node, its whisper, its hurtbox and the clips'
AnimationTree are new. An unmade Shade parks its model back in the pool (emitters stopped, the clips' tree freed); a Shade
freed some other way (a hollowing's reset) lets the pool rebuild a frame later. Shared resources (the three materials,
their textures, the fog material, the pool's gradient, the whisper loop) are static and built once. Timers: the take's
delay is a tween on the Shade (freed with it); no signal is left connected.

## Numbers

- Triangles: LOD0 40,268 (the mantle, robe, mask and arms the largest; the robe trimmed to 72 segments, the rivets
  1.2k; 268 over the 40k aim: the hands' knuckle and metacarpal geometry, kept for the silhouette);
  LOD1 21,732; LOD2 10,604. 132 bones (48 UmbralHumanoid profile bones, legs left out, + 10 claw Tips + 74 Cloth_), 23
  spring chains. Height 6.3 m from the crown's tip to the frayed hem tails; arm span (rest) 4.5 m.
- Textures: 3 sets x 2048^2 (11 PNGs, art/models/aaa/shade/), VRAM-compressed on import (normal maps as normal maps).
- GLB: about 6 MB (meshes x3 LODs, rig, 7 clips sampled at 30 fps; no textures inside).
- Clip readout (peak speed m/s / peak acceleration m/s^2 of the claws, the hands, the head; spikes = frames whose
  acceleration jumps over 3.5x their neighbours):

| clip | claws | hands | head | spikes | loop seam |
|---|---|---|---|---|---|
| idle | 0.6 / 2 | 0.5 / 1 | 0.2 / 1 | none | 0.0000 |
| chase | 2.5 / 9 | 2.0 / 7 | 0.6 / 3 | none | 0.0000 |
| reach | 1.8 / 8 | 1.4 / 4 | 0.2 / 1 | none | 0.0000 |
| take | 13.1 / 254 | 5.5 / 97 | 8.1 / 87 | none | - |
| recoil | 12.7 / 112 | 11.0 / 62 | 4.3 / 19 | none | - |
| unmake | 15.7 / 88 | 10.7 / 37 | 4.0 / 12 | none | - |
| emerge | 1.6 / 9 | 1.6 / 8 | 3.4 / 17 | frame 16 (a key, 17 m/s^2) | - |

  The take is fast on purpose (a seize) on a body whose claws are 3 m from the shoulder; the recoil and the unmake were
  slowed and made C2-smooth after the first readouts (recoil 37 m/s and 742 m/s^2, unmake 46 m/s and 791 m/s^2 at first).
- Pooling (zz/shade_review.tscn -- --soak, headless, 8 births and unmakings in a row): nodes 284 every time, objects and
  resources flat (3096..3102, 727..733), static memory 262.8..263.0 MB, the spare model present after every unmaking.

## Scans (CC0)

ambientCG CC0 sets (downloaded by the lead under Luke's own approval; read from outside the repo, SHADE_CC0, never committed)
are baked into the sets: Fabric085 wool on the robe, hood and its tail, Fabric083 coarse cloth on the mantle, Fabric019 on the
stole, Fabric030 linen on the prayer strips (tiled in metres in the cloth's pattern space); Leather008 (skin-like pores) on
the arms; bone from Plaster001's pits and patina with Leather008's micro pores under the carved cracks (no bone set exists);
Metal055A forged iron on the crown's band and rivets (tiled in UV). Their luminance breaks up the smart materials' colour and
their normals are blended (UDN) into the baked normals. Without the folder the bake falls back to the repo's Poly Haven scans
(caban, rough_linen, brown_leather, beige_wall_001; art/blender/textures/SOURCES.txt).

## Second round (25 Nov)

- Hands: knuckles, tendons, veins, joint creases, horn nail plates (a mask baked from the high), paler skin; only the
  finger ends darken. The strips: a column of runes (a seeded 18-glyph alphabet) in oxblood ink with a sheen, 2.6x texels.
- The jaw and teeth: a faint cold rim (instance `cold_rim` in shade_bone) and the eye light moved to the mouth.
- Pool: the model parks under the SceneTree root, so it survives zone and scene changes.
- Motion (windowed 60 Hz readout, zz/shade_review --motion=60): the chase is clean (no spikes, no repeated frames);
  the unmake had a dead stop of the body (now it drifts on, slowing and rising) and a kink at its middle key (now one
  smootherstep with the torn pose swelled in). One-shots ease in (recoil 0.25 s, take 0.22 s, unmake 0.3 s; the unmake's 0.08 s fade was a pop), the unmake's
  shudder is gone, the head's look reads the wanderer's drawn place and the cloth push a per-frame eased velocity (both
  stepped at 60 Hz under a 144 Hz render).

## Pitfalls met (kept in the scripts)

- The lows are skinned: once the clips exist, a bake must set the armature to its REST position (else the lows sit in
  an animated pose away from the static highs and every selected-to-active ray misses: a flat normal map, AO 0).
- Do not turn a bake target's ray visibility off (same symptom).
- Bake each set on its own (the hood's AO buries the mask otherwise).
- The cloth sheets are built facing in; the game stage turns them out (the cloth shader darkens back faces as the void
  inside), and recalculates the closed shells (mask, band, tubes) so back-face culling never hides a front.
- The Eye bones do not deform: the eyes ride the Head bone.
- Readouts must run before any NLA track exists (a track drives the pose and the numbers are garbage).

## Review captures (25 Nov, second round)

Renders and frames for review (outside the repo, not committed):
/private/tmp/claude-501/-Users-luke-UmbralReaches/62c6c176-8ed0-4189-bf20-cc282a66d105/scratchpad/shade_review/
- turntable_night.png, close_mask.png, close_hand.png, close_crown.png, close_back.png, poses.png (Blender, Cycles CPU, the
  baked sets with the ambientCG scans; the mouth lit as the eye light lights it in game)
- motion/motion_144n.txt, motion_144.txt (+ _strip.png), motion_60.txt (+ _strip.png): zz/shade_review --motion=144n,144,60,
  the studio night: born 14 m behind a walking wanderer, chase in the wind (0.7), a fire flares ahead of her: the Shade flinches
  at the edge of its light, drifts in and is burnt away
- ingame/: the real night (world/main.tscn, a road far from fires): born, chase, reach, unmade in a brazier's light, a second
  Shade from the pool takes her

## Motion, judged per drawn frame (zz/shade_review --motion)

Every rendered frame, the drawn place of the claws, the head and three cloth chain tips (in the world, and in the skeleton's
own space: the clips, the look and the springs without the flight); speed and acceleration per frame; a spike is a frame
over 4x the acceleration of its neighbours and over 25 m/s^2; a repeated frame stops while its neighbours move.

| pass | body | claws (own) | head (own) | cloth tips (own) |
|---|---|---|---|---|
| 60 Hz | 6.0 m/s, 13 m/s^2, no spike | 24 m/s, 400 m/s^2, no spike | 4.9 m/s, 96 m/s^2, 2 spikes | 5-8 m/s, 81-168 m/s^2, no spike |
| 144 Hz (117 drawn), no frame grabs | 6.0 m/s, 23 m/s^2, no spike | 25 m/s, 1070 m/s^2, no spike | 5.5 m/s, 248 m/s^2, 4 spikes in the unmake | 5-9 m/s, 204-412 m/s^2, 2-5 spikes in the unmake |

The fastest motion is the unmake (arms flung up on a body whose claws are 3 m from the shoulder). Found and fixed on the way:
a dead stop of the body when it starts dying (it drifts on, slowing and rising), the unmake's middle key (one smootherstep with
the torn pose swelled in), the flinch cut off by the unmake (two one-shot layers), the recoil's speed (a 0.7 s rearing-back),
linear interpolation between the 30 fps keys (a step in speed every key: cubic now), the look and the cloth push reading
physics-rate values under a faster render. The 144 Hz pass with a strip shows huge spikes exactly every 12 frames: the frame
grab's GPU stall, not the Shade (the pass without grabs is the readout). One repeated frame remains where the unmake fires
(the skeleton holds for one drawn frame; 7 ms at 144 Hz).

