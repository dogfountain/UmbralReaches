# Combat feel (r38, Luke 24 Nov: "triple A")

Feel only. Damage, poise and timings in THE_NIGHT.md's sheets are untouched; proposals are at the end.

## Research (what we took)

- Hit-stop freezes attacker and target together; medium weapons 4-6 frames, heavy 6-10; short (60-120 ms) is
  plenty; hit stop, sound coherence and camera control are what players credit for "impact"
  ([Godot forum: game feel checklist](https://forum.godotengine.org/t/game-feel-checklist-for-godot-4-hit-stop-trauma-shake-coyote-time-and-more/145340),
  [DEV: Godot 4 screen shake and hit-stop](https://dev.to/saltmire/godot-4-screen-shake-and-hit-stop-in-one-script-11eh),
  [Lin et al., impact features study](https://faculty.washington.edu/zkwen/articles/lin22features.pdf)).
- Shake scales with the square of a trauma value (light hits barely nudge, big ones kick), is applied as a
  difference so it never wipes the player's own offsets, and a hit's kick is short and directional
  ([Godot forum: trauma shake, real-time hit-stop, "apply the difference"](https://forum.godotengine.org/t/game-feel-effects-that-stack-without-fighting-your-code-trauma-shake-real-time-hit-stop-and-apply-the-difference/146379)).
- Reactions match the blow's direction, strength, size and weight; particles leave in a cone opposite the hit
  ([Game Developer: the role of animations in hit effects](https://gamedeveloper.com/programming/the-role-of-animations-in-hit-effects)).
  (God of War 2018, Elden Ring and Ghost of Tsushima were not read from a primary source here: what we take from
  them is the common knowledge that a stagger is a clip chosen by direction and poise, and a tell is learnable by timing.)
- Attack tokens: a pool on the target; all-or-nothing, released when the attack ends or its holder dies; tokens
  govern timing, slots govern positioning; start small (one melee, two ranged, one heavy)
  ([Kung-Fu Circle, Kingdoms of Amalur](https://subscription.packtpub.com/book/game-development/9781788626170/5/ch05lvl1sec60/building-a-fighting-circle),
  [token pools devlog](https://lghts.itch.io/iron-reclamation/devlog/1092177/making-combat-feel-good-fair-readable-and-responsive-ai),
  [tokens vs slots](https://www.strayspark.studio/blog/attack-token-system-ue5-group-combat-that-feels-fair)).

## What was already here

Tokens (`Enemy.MAX_ATTACKERS` 2, `WAIT_RING`, role `flanker`), flee at under a third health with allies, danger
zones and a windup pose / growl / eye glint, weak points, poise, per-tier hit-stop frames, a global `TimeSlow` step.
The complaint is stutter, and the old hit-stop was a step (`Engine.time_scale` straight to 0.05 for 45-110 ms) plus a
frozen enemy frame.

## The design

1. **Eased hit-stop.** `TimeSlow.request_eased(depth, sec)`: the world follows a sine bell down to `depth` and
   back (no step at either end). `ImpactFeel.blow(player, strength, dir, foes, finisher)` makes ONE request per
   swing: light (0.25) about 0.05 s to 0.5, finisher (0.6) about 0.1 s x1.3, heavy (0.85) about 0.14 s to 0.1. A swing
   through several foes is shallower (a drag, not N freezes). Parry and perfect dodge use deeper, longer bells.
   Foes: a hit no longer freezes the frame. `_hitstop` frames (2/4/6, boss 6-8, kill 6) play a bell over those frames:
   the rig keeps animating at 12 % to 100 % pace and the body recoils along the blow (`_shudder`).
2. **Camera.** `PlayerCamera.kick_dir(amount, dir)`: a damped spring on pitch and roll (4 Hz, one soft overshoot,
   settles in 0.3 s): forward blows dip the view, side blows roll it away, on top of the old shake. Wounds kick along
   the blow (`ImpactFeel.wound`). `Settings.impact_scale` (0-1.5) scales depth and kick; `Access.shake` (reduce shake)
   still zeroes it. Rumble: `Settings.rumble`, pads only (`ImpactFeel.rumble`).
3. **Reactions.** `ClipRig.react(amount, side, front)`: additive rock by direction (chest back from the front,
   pitched forward from behind, rolled and twisted from a side) and `hit_back` vs `hit_front` clips where the library
   has them. Rigs without `react` keep `flinch`. Grit by material (`Enemy._grit`): stone sparks and dust, bone chips,
   chitin flecks; flesh keeps its ichor. Fixed colours, directions snapped to 8, two sizes: bounded Vfx presets.
4. **Coordination.** Tokens stay. Waiters (not swarms) take one of five bearing slots on a 250 degree fan round the
   wanderer's front and flanks and drift slowly, so a pack fans out. A foe that starts to flee gives up its token and
   wakes and alerts idle kin within 70 % of the alarm radius. Ranged foes already kite and strafe (`spitter._kite`);
   bosses are untouched.
5. **Telegraphs.** A point-light glint as the foe rears and a second eye flare at 78 % of the windup (the beat to roll
   on). Danger zones unchanged.
6. **Wanderer.** Blows kick along the swing, the guard flashes the parry's spark, the parry is a clash (deep short
   bell, sharp kick), the dodge's i-frames open with a cool ring and a breath of air.

## Smoothness rules (Luke, 24 Nov: butter-smooth, Destiny 2 tier)

- No frozen frame anywhere: the world bell (`TimeSlow.request_eased`) and a foe's local bell (`Enemy._hit_ease`, at
  least four frames, depth by blow weight, 0.45 down to 0.12) both start and end at full pace.
- The recoil offset has no random sway and, when the bell ends, eases home at `exp(-16 dt)` (`_hs_settle`), so there
  is no pop on the last frame. The death keeps easing too.
- The directional rock runs on the rig's existing critically damped flinch spring (`ClipRig.react`); the directional
  clip crossfades at 0.05 s like the flat one; `model_yaw` is preserved under the twist.
- The camera kick is a damped spring integrated per rendered frame with a clamped step, never a one-frame snap.
- Flank slots: the orbit sign turns toward its slot at 0.3 per think (about 0.7 s) instead of flipping, and the drift
  eases with `smoothstep`; the token pass is the existing release/claim and moves no body.

## Cancel windows and input buffering (what holds, and the rule)

- Every strike has a `BUFFER` window at its tail (`request_strike`): a press inside it queues the next link, which
  starts on the frame the swing ends. Control is never delayed by a blend: the swing pose is requested on frame one.
- A dodge (`_try_dodge`) cancels a strike, a guard and the cast lock at any time, spending Breath only; the i-frame
  window opens at `ROLL_EVADE.x` with a cue. The guard cancels nothing mid-swing (parry window rules, sheet 54).
- Landing frame equals effect frame: the blow's hit-stop, camera kick, rumble, sparks and sound all fire from
  `_land_blow` on the contact time in `CHAIN`; a foe's cues fire from `take_hit` the same tick.
- Proposed, needs a sheet: a guard cancel out of the last 40 % of a light strike, and a roll buffer of 0.12 s on
  the swing's contact frame.

## Proposals (numbers, not applied)

- Knockdown: a blow of 5+ on a mass under 1.6 non-boss foe adds `stagger(0.3)` and 1.5x knock.
- Anticipation: a 0.04 s lean back before each light blow's hit time (0.13 s -> 0.15 s); needs a sheet.
- Heavy foes (Bulwark) take 2 tokens of the pool so a heavy never pairs with two more.

## Capture list

A light/finisher/heavy blow on a wretch (slow-motion strip: the bell, the recoil); a camera strip of a blow from the
left, right and front; a husk hit from behind (hit_back); stone-bodied foe sparks; a five-foe camp (slot spread from
above); a wretch's windup (glint and the second flare); a perfect dodge and a parry; a pad shot is not capturable.
