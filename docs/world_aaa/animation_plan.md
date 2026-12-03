# Wanderer and horse animation, AAA (Luke, 24 Nov: "the animations of the player, and horse ... heavily triple A'd")

Bar: Ghost of Tsushima / Elden Ring third-person locomotion for the wanderer, RDR2 for the horse. Authored keyframed clips,
feet planted by IK, stride matched to the ground covered, every transition inertialized (memory: animation smoothing is
critical), secondary motion on cloth and gear. Today both are posed by formula (CharacterRig, HorseRig); the formulas stay as
the fallback until each clip exists.

## Status

Phase 1 (code and design, no Blender, no game runs) is done: the runtime is in and dormant. Nothing changes in play until
the model and clips land; then the runtime takes over by itself.

| piece | file | state |
|---|---|---|
| clip mixer, inertialization, tick interpolation | core/anim/clip_mixer.gd | in |
| two-bone limb IK, hips shift, slope (SkeletonModifier3D) | core/anim/leg_ik.gd | in |
| cloth/gear springs on `Cloth_*` bones | core/anim/cloth_springs.gd | in |
| wanderer runtime | core/player/wanderer_clips.gd (+ wanderer_clip_spec.gd) | in, waits for `art/models/aaa/wanderer.glb` and the "wanderer" archetype |
| horse runtime | core/world/mount/horse_clips.gd | in, waits for `art/models/horse_clips.glb` |
| hooks | character_rig.gd (forwards, `wclips`), horse_rig.gd (`clip`, `ik_on`, `gait_index`), horse.gd (seat clock) | in |

## Skeleton choice

**Wanderer: UmbralHumanoid** (docs/characters/aaa_pipeline.md; tools/blender/aaa/skeleton.py): the existing mesh in
art/blender/wanderer.blend is improved and bound to it, never rebuilt. The flat one-bone-per-rigid-part rig (wanderer_body.gd)
cannot play a keyframed library or deform: the robe, mantle, hood, sleeves and coat become one skinned body with deforming
weights; boots, gloves, belt, satchel, bands ride the leg, hand and hip bones rigidly.
Extra bones after the profile's (the library ignores them; the game's layers drive them):
- `Prop_Staff` (child of RightHand, the staff skinned to it; the orb is a child node of the staff, as now), `Prop_Orb`,
  `Prop_Lantern` (child of LeftHand): clips animate the props (a staff swing is the staff's own motion, not a fixed grip).
  The rig's `_staff` and `_lantern` nodes follow these bones; the cast burst, orb light and trail stay nodes.
- `Cloth_<family>_<k>_<seg>` chains for SpringBoneSimulator3D (core/anim/cloth_springs.gd): families `robe` (hem panels,
  8 chains x 3), `cloak` (mantle, 5 x 3), `hood` (tail, 1 x 3), `sleeveL`/`sleeveR` (bell cuffs, 1 x 2), `belt` (2 x 2),
  `lantern` (chain, 1 x 2). Clips leave them at rest.
- Deforming weights: the robe skirt is split into hem panels weighted to the thigh bones and the hem chains (so a stride lifts
  and a roll folds it), no rigid cloth; checked in the library's extreme poses (roll, vault, climb, glide).
The wanderer's proportions (hip 0.765, legs 0.40+0.40) are carried by the model's own rest; the library's keys retarget by the
import BoneMap (AaaClips), so one library plays on him. Scale-sensitive: Hips position only (AaaClips drops other position tracks).

**Horse: its own skeleton** (tools/blender/horse_build.py: root, hips, barrel, chest, neck1-3, head, ear_r/l, tail0-3, mane1-3,
lantern, fl/fr/hl/hr _up/_low/_fet). One animation-only library on that skeleton (art/models/horse_clips.glb, authored by a new
tools/blender/horse_anim.py), played on every breed (rotations are proportion-free; the root's travel scales by breed size;
other position tracks are dropped).

## Runtime: how clips drop in

The runtimes mix clips themselves (ClipMixer) instead of an AnimationTree, because the clocks are the game's: the wanderer's
stride phase advances by ground covered / stride (feet never skate); the horse's clips sample at horse.gd's own `_phase`, which
also times the hoofbeats and the rider's seat. An AnimationTree plays by time and cannot be sampled "at 0.37 of the cycle".
Cost: per tick ~56 bones x (2-4 clips) track samples in GDScript, no allocations after setup (value types in preallocated
arrays); the procedural rig's ~1000 lines of per-tick pose formulas do not run when clips are active. Bones are drawn between
the last two ticks every rendered frame (physics-interpolation fraction), so a 120/144 Hz screen is smooth.

### Wanderer state graph (wanderer_clips.gd)

```
base (one at a time; every switch calls mixer.inertialize(halflife))
  LOCO  idle <-> walk <-> jog <-> run <-> sprint   speed ladder from each cycle's measured speed, weights damped (12/s)
        x 4 directions (fwd, back, left, right: squared-cosine weights) for the lock-on strafe
        phase += speed / blended stride * dt   (cycle phase 0 = left foot down for ALL cycles, so they blend by one phase)
        turn_l / turn_r loop by yaw covered, over the base, when standing and turning
  ONE   start_f/l/r/b   from rest, by travel direction vs facing; ends in the cycle at its `phase_out`
        stop_walk/jog/run (_l/_r: the foot in the air plants next)   when a run drops to a halt; cut after `exit` if he moves
        pivot_l/r         a reversal at speed (not locked on)
        land_light/soft/hard (+_run)   by impact speed; cut after `exit` if he moves; plus a damped hips dip (spring)
  AIR   jump_up (take-off, fades over 0.7..1.0 of its length) over air_rise / air_apex / air_fall / air_fall_far,
        weights from vertical speed (damped 14/s); double_jump (the tuck) over it; walking off an edge enters AIR with a 0.15 s inertialization
  MOVE  roll, hop, vault(_l/_r), climb, mantle, wallkick, land_hard: the clip stretched over the move's gameplay length
layers over the base, in order
  overlays   hang (+ shimmy_l/r), steep, slide, beam, glide        weights = the rig's own 0..1, damped 14/s
  seat       mount_l by `mount` (reversed to dismount) | ride_idle..ride_gallop by the horse's `ride_gait` (0..4) at its `ride_phase`
  idle act   the ten acts (wanderer_idles order) by the night round him (idle_ctx), cut by any movement; idle_tired when tired
  upper      cast/strike/greet/reach/... one-shots stretched over CAST_LEN, repeats pick up at CAST_PEAK, a fading previous slot for chains;
             the legs join only for planted blows (lunge, stamp) and fade out with speed; hit reactions (front/back/left/right,
             heavy = whole body); held: guard, heavy_wind, charge_hold weighted by the staff arts' own 0..1
procedural on top (value-only, spring-damped)
  lean into turn (yaw rate x speed) and acceleration, the twist toward the aim (hips hold the run), look-at (head leads, neck allows),
  breath, the hit kick on a spring, the landing dip
IK and secondary (SkeletonModifier3D, after the clips every frame)
  FootIK    2 rays per tick, smoothed offsets, hips sink to the lowest foot, soles turn to the slope; faded out as a foot lifts
  Cloth     SpringBoneSimulator3D on Cloth_* chains, centred on the hips, capsule colliders on trunk, legs, arms, ground plane
```
Gameplay hooks kept (checked against player.gd, player_locomotion.gd, player_evasion.gd, player_casting.gd, staff_arts.gd,
player_traversal.gd, player_vitals.gd, player_targeting.gd, player_mount.gd, grapple.gd, skill_book.gd, tether_chain.gd, aim.gd, horse.gd):
`animate`, `cast`, `cast_pose(kind)`, `play_move(kind, len, side)`, `move_playing`, `cancel_move`, `hurt_react`, `jump_start`, `air_tuck`,
`step_bump`, `muzzle()`, `muzzle_drawn()`, `staff_arc()`, `socket(name)` (pelvis, chest, head, hand_l/r, foot_l/r follow their bones), `equip`,
and the variables the player writes: `driven, walk_speed, sprint_speed, ride, mount, mount_off, saddle, ride_roll/lean/bob, hang, hang_shimmy,
steep, beam, slide, glide, guard, wind, charge, twist, lock, look_at_point, idle_ctx, render_placed, visible, rotation.y`.
The orb light, trail, cast burst and lantern flame keep running in `WandererClips._gear` (the pose-free copy of those lines).
New: `ride_gait`, `ride_phase` (horse.gd writes them each frame while he rides).

### Horse (horse_clips.gd)
Weights over idle, walk, trot, canter, gallop as a function of speed alone (so `freq(speed)` and the pose agree); the cycle is
sampled at `phase / TAU`; the library's cycles all start at LEFT-HIND plant. Hoofbeats come from each clip's measured plant offsets
(`footfalls`). Halts (`halt_*`) when a run drops to 0, `start_walk`, `turn_l/r` loops by yaw rate, leap poses by `air/vy/gather/land`,
graze loop by the head's graze, five idle acts on a timer, ear flicks, bank into turns and haunch coil/sit on acceleration (procedural),
hoof IK (4 rays a tick, only while ridden: `ik_on`), tail/mane/lantern on springs. The rider is bound to the saddle (2 Dec, W99:
`saddle()`, the barrel bone's move from its rest, read after the pose), so a clip-posed horse seats him with no other change.

## Clip lists Phase 2 authors (archetype "wanderer", on UmbralHumanoid; a one-shot ends on a pose idle or locomotion can take over from)

Priority 0 (the runtime activates with these; REQUIRED = idle, walk, run, air_fall): `idle, walk, jog, run, sprint, air_rise,
air_apex, air_fall, air_fall_far, jump_up, land_soft, land_hard, cast_bolt, strike_a, strike_b, strike_c, heavy, parry, guard, hit_f`.
Locomotion cycles must hit the game's speeds. walk_speed is 4.5 m/s (his everyday pace) and sprint_speed 7.5: `walk` ~1.5 (creep),
`jog` ~3.0, `run` 4.5, `sprint` 7.5 (a hasted 11 plays the sprint faster). Today's step lengths (STEP_KEYS) give strides of
about 1.2 / 2.0 / 2.6 / 3.7 m per cycle (left+right) at those speeds: the clips' rows (`speed`, `stride`) are measured from the feet in Blender.

| group | clips |
|---|---|
| idle | `idle` (breath, weight shift, staff and lantern settle), `idle_tired` (hands to the knees, chest working), `idle_look, idle_lantern, idle_staff, idle_glance, idle_warm, idle_shiver, idle_shake, idle_breath, idle_landmark, idle_stretch` (the ten acts of wanderer_idles.gd) |
| locomotion | `walk, jog, run, sprint` x `_b, _l, _r` (lock-on strafes; 16 loops, phase-aligned), `turn_l, turn_r` (90 deg per cycle), `start_f, start_l, start_r, start_b`, `stop_walk, stop_jog, stop_run` x `_l, _r`, `pivot_l, pivot_r` |
| air | `jump_up` (also `jump_run`), `air_rise, air_apex, air_fall, air_fall_far`, `double_jump`, `land_light, land_soft, land_hard` + `_run` variants |
| moves | `move_roll, move_hop, move_vault_l, move_vault_r, move_climb, move_mantle, move_wallkick`, `mount_l` (dismount = reversed) |
| overlays | `hang_idle, hang_shimmy_l, hang_shimmy_r, steep_slide, slide_crouch, beam_idle, glide` (beam_walk, hang climb-up later) |
| seat | `ride_idle, ride_walk, ride_trot, ride_canter, ride_gallop` (phase-aligned to the horse's left-hind plant) |
| staff and skills | `cast_bolt, cast_lance, cast_nova, cast_ward, cast_step, cast_tether, cast_well, cast_familiar, greet, reach, strike_a, strike_b, strike_c, heavy, heavy_wind, parry, guard, charge_hold` |
| reactions | `hit_f, hit_b, hit_l, hit_r, hit_heavy_f/b/l/r` (the heavy ones whole-body), later `dodge` variants, `death` |

Table row fields (aaa_anim.py writes aaa_clip_data.gd): `length, loop, speed, stride, cycle` for loops; `exit` (s the clip may be cut for movement),
`contact` (blow lands), `phase_out` (a start's cycle phase at its end), `degrees` (turn loop).
The wanderer's casts are timed to the gameplay lengths (CAST_LEN: bolt 0.42, lance 0.62, nova 0.9, strike_a/b 0.38, strike_c 0.56, heavy 0.66,
parry 0.42): the runtime stretches the whole clip over that, so author the contact where staff_arts needs it (strike 0.13 s, finisher 0.21,
heavy 0.28; nova slam 0.35) as a fraction of the clip.

### Horse clips (art/models/horse_clips.glb, on the horse skeleton; every cycle starts at LEFT-HIND plant)
`idle, idle_shift, idle_stamp, idle_look, idle_snort, idle_shake, graze, walk, trot, canter (left lead; canter_r later), gallop,
start_walk, halt_walk, halt_trot, halt_canter, halt_gallop, turn_l, turn_r, leap_gather, leap_rise, leap_air, leap_fall, leap_land,
rear, shake`; later `back`, `buck`, `walk_slope_up/down`. Rows: `stride` (m per cycle at size 1), `plant` [fl, fr, hl, hr] cycle fractions
(horse_clip_data.gd; HClips.TABLE holds stand-ins: walk 1.3, trot 2.9, canter 3.3, gallop 3.8 m).

## Order of work
1. Phase 1 (done): runtime, hooks, this plan.
2. Phase 2a, wanderer rig: bind wanderer.blend's mesh to UmbralHumanoid (tools/blender/aaa/live_kit.py rig()/bind()), add Prop_ and Cloth_ bones,
   deforming cloth weights, export `art/models/aaa/wanderer.glb` with the BoneMap import (tools/aaa_import.gd); turntable + extreme-pose renders.
3. Phase 2b, wanderer clips: add archetype "wanderer" to tools/blender/aaa/anim_lib.py + aaa_anim.py, in the P0 order above, then locomotion
   directions and starts/stops, then moves, seat, reactions, idle acts; regenerate anim_humanoid.glb and aaa_clip_data.gd. The first time P0 lands
   the runtime goes live.
4. Phase 2c, horse: tools/blender/horse_anim.py on the horse skeleton (cycles first, measured strides and plants; then halts/starts/turns/leap/idles),
   export horse_clips.glb + horse_clip_data.gd (replace HClips.TABLE).
5. Tune in game: sign conventions of the procedural lean/look (written in rig axes, `_rq`), IK weights, inertialization halflives, seat offsets.

## What Phase 2 renders and judges (each clip, frame by frame at 2x, before integrating; the lead reviews the same strips)
- strips from the side, front and 3/4 (anim_lib.render_strip, 8-12 frames per cycle), bones and weights shown; one contact sheet per group;
- foot contact: planted foot's world speed over its stance (< 2 cm/s of slip at the clip's stated speed); stride = distance per cycle measured from the feet;
- loops seam (first = last frame), phase alignment of every locomotion loop and ride loop (left touchdown at 0), mirrored pairs (_l/_r) really mirrored;
- no interpenetration of robe through legs/staff, hood and mantle through shoulders in the extremes (roll, vault, climb, glide, heavy);
- transitions in game footage strips: idle->run, run->stop, pivot, jump->land, hit during a cast; zero pops (inertialization halflives tuned);
- horse: hoof plants vs hoofbeat events, the saddle's own motion (the rider is bound to it: `zz/ride_sync_test`) for smoothness, gait transitions walk->trot->canter->gallop;
- perf: the rig's per-frame cost at or under the procedural one (zz/perf_tour with --loading, vsync off), no allocations after setup.

## Risks
- **Materials**: the old body's wave/rune/lantern-glow shaders (robe_skin, wanderer_gear) live on the merged mesh and its instance uniforms; the new model needs
  them re-applied (or equivalents) or the wanderer loses the night look; rune_boost / lantern_glow / orb_boost uniforms are not driven in clip mode.
- **Axis and sign conventions** of the procedural layers (lean, twist, look, ear flicks) are written in rig axes and converted for the model; unverified until a strip.
- **Skeleton order**: ClipMixer.make_mask assumes parents come before children in the imported skeleton.
- **Sockets**: staff, lantern, orb and hands follow bones now; every staff offset in the old gear (grip, orb at the head) must match the Prop_ bones' rest.
- **Seat vs stirrups**: ride clips are authored for the saddle's fixed geometry; horses of other sizes need a stirrup IK pass (feet currently untouched under the seat).
- **IK**: ground probes are 2 rays/tick (wanderer) and 4 (a ridden horse); the foot pin (planted horizontal lock) is not implemented, the stride match is relied on.
- **Unrun code**: Phase 1 was parse-checked and linted only (rules: no tests or runs); the first run of the clips is Phase 2. Expect first-run fixes in wanderer_clips.gd and horse_clips.gd.
- **.uid files** for the new scripts are not in the commits (Godot writes them on the next editor import).

## The bar (Luke, 24 Nov)

"If animations are not as smooth as butter, you must send back" and "essentially animations need to be destiny 2 tier". Every
clip and blend is judged against Destiny 2's third-person and ability animation: weight and momentum (anticipation,
follow-through, overlapping action on cloth and gear), instant response to input (short, cancelable windups; a blend never
delays control), fluid locomotion (starts, stops, pivots, leans into turns and acceleration, planted feet), ability casts that
hit with their VFX on the same frame, and seamless blends. Vetted in motion, frame by frame, at 60 and 120/144 Hz: anything that
pops, snaps, slides, steps or lags goes back.
