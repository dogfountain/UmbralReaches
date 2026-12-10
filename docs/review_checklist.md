# Review checklist (9 Dec; Luke: "do you check any of your work?")

A change to a model, rig, clip or material is not done when the numbers pass. It is done when every line below was looked at
in ENGINE stills (windowed `tools/run_capture.sh`, zoomed in with `sips -c H W --cropOffset Y X in --out out`, then `-Z 1400`),
and the report names the still for each. "Not checked" is a valid answer; "fine" without a still is not.

## Contact (the thing that keeps being missed)
- Every held item is IN the hand: the handle or shaft passes through curled fingers, fingertips and palm touch it, no daylight
  between hand and item, no item through the knuckles. Two-handed holds: the second hand touches too. Checked per state:
  idle, walk, run/sprint, attack, hit, death, sit, sip/serve, talk, and the dialogue portrait.
- Every worn item is attached and follows its bone in motion: hats, hoods, beards, hair, belts, straps, bags, quivers, rags,
  capes, armour plates. Pose the body (bow, turn the head, raise the arm, sit) and look again.
- Feet on the floor (or seat), no hovering, no sinking; hands on what they lean on.
- Cloth vs body: no leg, arm, boot, belt or hand through a garment; no garment through the body; hems, trims and cuffs sit
  flush; nothing floats off a surface (belt rope, straps, buckles, rings).

## Closure (no open spots)
- Each model from all six sides plus above and below, at rest and at the extremes of its clips. No hole, no see-through,
  no black or blue patch, no sliver, no stretched or flipped triangle, no missing back face, no visible seam or UV smear.
- LOD0, LOD1 and LOD2 (forced with the tool's `--lod=N`, and `--dist=M`): no red/black showing through, no pops at the switch.

## Look
- Lighting colour sane under the scene's own lights and the portrait's: no stray blue/magenta rim or speckle, no shimmer.
- Textures: no stretching, no tiling seams, no flat 1-pixel-mapped bars, no alpha edge fringe.
- The cinematic limits in `umbral-donts` are untouched.

## Motion
- Each clip played through (not one frame): popping, foot slide, limbs through the body, props leaving hands.
- Stills must be real frames: a covered window stops drawing; the studios wait for new frames and print STALE.

## Evidence
- Numbers prove contact (bone/handle distances), pictures prove looks. Give both when a measure exists.
- After a fix, re-look at everything the fix could reach (a fix to the hand also moves the mug, the portrait, the bartender).
