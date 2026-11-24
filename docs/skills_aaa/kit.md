# The real-FX kit (core/vfx/real): how a skill is built

Luke, 24 Nov: "skills need to look like destiny ... 5x more realistic". `basis.md` is the research and the rules; this is the
kit that carries them and the recipes. **Phase 1 (this commit series):** the kit, and Rift Bolt, Ember Lance and Umbral Nova as
the reference builds. Every other skill is rebuilt on the same kit (sheets at the end).

Nothing here was run or captured (develop-only rule). Shaders were checked by reading only: the lead's first captures are also the
first compile. See "What to capture" and "Risks".

## Files

| file | what |
|---|---|
| `real_fx.gd` (`RealFx`) | the API: static calls, one per layer. Skills only ever call this. |
| `real_host.gd` (`RealHost`) | the pools and the one frame loop (a node under the scene, made on first use) |
| `real_palette.gd` (`RealPalette`) | the five element palettes as data (`umbral`, `ember`, `lantern`, `storm`, `grave`) + `custom(colour)` |
| `real_curves.gd` (`RealCurves`) | timing: envelope shapes (FLASH PULSE SWELL TAIL HOLD EMBER), eases, anticipation, flicker |
| `real_decals.gd` (`RealDecals`) | procedural textures made in code: the shared noise, scorch / crack / frost decal images |
| `real_motion.gdshader` | the ONE particle motion shader (all six emitter kinds) |
| `real_smoke.gdshader` | lit smoke / dust / fireball body (not additive) |
| `real_spark.gdshader` | velocity-stretched sparks and embers |
| `real_debris.gdshader` | tumbling lit chips |
| `real_core.gdshader` | the HDR core (bloom point + optional anamorphic streak) |
| `real_haze.gdshader`, `real_shock.gdshader` | heat haze, shock refraction ring (screen texture) |
| `skills/bolt_fx.gd`, `lance_fx.gd`, `nova_fx.gd` | the three reference skills' effect recipes |

## The API (everything static, position first, element second)

`element` is an id (`&"umbral"`), a palette Dictionary, or an HDR `Color` (a custom tint: staff cores). `o` keys are all optional.

```
RealFx.flash(at, el, size, frames=3, star=0.5)         the 1-3 frame white-hot flash of an impact
RealFx.core(at, el, size, life, shape=PULSE, peak, star) an HDR core that blooms (the held orb, a pulse)
RealFx.smoke(at, el, o)    o: size Vector2, count 0..1, life, up, cone, speed Vector2, radius, lift, grow, hot 0..1, decay, tint, ground, ring, ring_out, flat_k
RealFx.dust(at, normal, el, radius, k, o)              skirt kicked outward along the ground (ring_out = radius*1.9)
RealFx.sparks(at, dir, el, o)   o: count, speed, cone, life, size, gravity, streak, energy, ground, bounce, pull, ring, ring_out, radius
RealFx.embers(at, el, o)        o: count, life, speed, cone, lift, ring, radius, energy, up
RealFx.debris(at, normal, el, o) o: count, speed, life, size, ground
RealFx.haze(at, el, radius, life, strength)            heat haze billboard (refracts the screen, drifts up)
RealFx.shock(at, normal, el, radius, life, strength)   refraction ring over a plane; Vector3.ZERO normal faces the camera
RealFx.light(at, el, energy, range, life, shape, o)    o: flicker, pri (0..3), negative (eats light), hue
RealFx.decal(at, normal, kind, radius, life, el, glow) kind &"scorch" | &"crack" | &"frost"
RealFx.charge(at, el, c, over, delta) / charge_end()   the held-charge rig, every rendered frame
RealFx.stream(follower, el, o) / stream_stop(slot)     a continuous trail riding a node (embers off a bolt)
RealFx.later(delay, callable)                          a delayed call on the host clock
RealFx.ground(at)  RealFx.kick(at, amount, range)      floor height under a point; camera weight with distance falloff
RealFx.warm(at, right) / release()                     the loading screen builds and draws everything; night teardown
```

`count` is the share (0..1) of an emitter's particles to emit: vary an effect's size with it, never by making new emitters.
`ground` is the world y of the floor: sparks and chips bounce on it (a flat plane, computed in the shader). Pass `at.y - 0.03`
for a floor hit, nothing (default: no floor) for a wall or air.

### Building an effect: the rule of layers

An effect is a timeline of layers (basis rule 2/4). Always, in this order of thought:

1. **t0, the first frame**: `flash` (HDR, 3 frames) + `light` PULSE + `shock` (refraction). The impact reads from these.
2. **0..0.6 s, the body**: `smoke` (hot: it glows from inside and burns out; that is how fire looks), `sparks` (streaks, gravity,
   bounce), `dust`, `debris`.
3. **tail, seconds**: soot `smoke` (hot 0.1-0.2, long life), `embers`, `haze`, a `light` TAIL / EMBER with flicker, `decal`
   (glows, then cools, then fades). Delay layers with `RealFx.later`, never a SceneTreeTimer.
4. **anticipation** (where the cast is not instant): `charge` rig, gathering `sparks` with `pull`, a SWELL light, a `negative` light.
5. Camera weight is the caller's `p.kick` / `RealFx.kick`; sound is the caller's existing `StaffSfx` / `Sfx` cues.

Colour restraint: only a core, a spark head or the inside of a fire goes HDR; smoke, dust, decals stay dark (palette data keeps this).
Light: a `light` call is `pri` 3 for the player's own cast, 2 heavy hit, 1 default, 0 spark. At most 4 kit lights are alive (the
oldest, lowest priority is stolen); the kit's lights are class `player_orb` (no distance fade, no shadow, no fog streak), beside
`Vfx.light`'s own cap of 12.

## The three reference skills (what each layer is, and why)

**Rift Bolt (`bolt_fx.gd`, UMBRAL).** A held trigger fires every 0.28 s, so a plain bolt is restraint. Muzzle: a 2-frame core + 3
streaks + a small light. Flight: a pooled ember *stream* riding the bolt (the ribbon and the HDR core stay the bolt's own; the
additive aura is halved, it was the cartoon). Impact: 2-frame flash 0.6 m, 22 bouncing streaks, one lit violet wisp, a 0.2 s light,
a 0.7 m refraction ring only when the camera is not at the lens, on stone a pinch of dust and a 0.4 m soot mark. Rift Lash (every
third): 3-frame flash with a star, an HDR pulse, a light pulse *and* a 1.4 s tail, a refraction ring to the blast radius, 44
streaks, a lit void cloud that glows from inside, rising void embers, a haze, a dust skirt, 7 chips, a 6 s crack and a 5 s soot mark.

**Ember Lance (`lance_fx.gd`, EMBER).** Charge (anticipation): a core that swells with an ease-in and goes white-hot, an ember-orange
halo, a growing heat haze, sparks drawn in from the air (cadence 0.16 s -> 0.05 s as it fills), the player's own charge light
flickering; the full-charge snap and the overcharge peak are a flash + a ring + a burst. Release: 3-frame flash with a long star, a cone
of white-gold streaks, a lit puff, a haze, a light. Flight: an ember stream. Impact: t0 a white flash the size of the blast, a light
of 13 (0.5 s) *and* a lingering fire glow (2.6 s, flicker), two refraction fronts; the fireball is 22 puffs of smoke that start hot and burn
out (1.5 s) with a second, cooler soot cloud (3.6 s) behind; 44 streaks to 3.4x the radius bouncing off the floor; a skirt of dust;
12 chips; embers rising inside the blast and a **ring of embers on the blast radius** (the danger area told by the matter); a 10 s
scorch and a 13 s crack decal that glow then cool; 2.6 s of heat shimmer over it.

**Umbral Nova (`nova_fx.gd`, UMBRAL).** t0: a white-violet flash 3 frames (a star), a light of 10 and a **negative light** (the void
eats the ground's light for 0.9 s), two refraction fronts (ground ring to 1.15 x radius, air ring), the void body (dark lit smoke
rolling out flat along the ground, glowing from inside for a moment, plus a column rising); a ring of 44 violet streaks bouncing on the
floor, dust, chips. Tail: void motes on a ring at 0.7 radius for 3 s, a haze ripple, a 11 s violet-glowing crack and an 8 s soot mark
at the damage radius. 0.22 s later the **backdraft**: motes pulled back in toward the wanderer. Implosion (Bone Reliquary): inward
streaks, smoke sucked in (negative ring_out), a negative light, no flash. Each detonated foe: a flash and a spray where it stood.

## Perf notes

- Everything is pooled and fixed: 8 smoke, 4 dust, 8 spark, 5 ember, 4 debris, 4 stream emitters (22-44 particles each), 8 cores,
  4 hazes, 5 shocks, 4 lights, 6 decals, plus the charge rig (one core, one haze). A play takes a free slot or steals the oldest.
  The per-frame cost is flat: one `_process` over the *live* items (about 10-30), no allocation, no node creation after `warm`.
- Per play: each slot's own two `ShaderMaterial`s have their uniforms rewritten (~20 `set_shader_parameter` calls for a particle
  play; no compile, no new material). The heaviest cast (the Lance's impact) is ~20 plays (about 400 uniform writes): once per
  1.0 s cooldown. If the lead's frame graph shows a spike there, reduce `count`s first, never the pools.
- The six emitter kinds share ONE particle shader and three draw shaders; pipelines are keyed by shader, not slot, so the warm
  compiles exactly: 1 particle process, 3 particle draws (smoke, spark, debris), core, haze, shock = 7 shaders (+ Decal).
- Particles are simulated every frame (`fixed_fps = 0`), `local_coords` off, `visibility_aabb` 24 m; hidden slots are hidden through
  their render instance (the `Vfx._shown` pattern, no render-thread wait), and not simulating.
- Depth fade and refraction read the depth and screen copies the engine already makes for the existing distort shaders; haze and
  shock draw nothing where the scene is nearer than the quad.
- Caps: kit lights 4; decals 6; streams 4 (a bolt gets none when all are busy: the look degrades, never the shot).
- Overdraw: lit smoke is the expensive layer (3 noise reads + 3 for the normal). It fades out inside 1.8 m of the lens, and the
  puff count is bounded by the pool (8 x 22). If a close-up fills the screen, lower `size`/`count` on the effect.

## Warm-up registration (so nothing compiles mid-fight)

`ui/loading_screen.gd _show_combat` now calls `RealFx.warm(c, right)` (after the `Vfx.*` presets, before `_show_r28`). It builds
the host and every pooled node and plays one of every kind for each element (smoke hot, dust, sparks, embers, debris, core, haze), a
shock ring, both light states (normal, negative), the three decal kinds (umbral and ember sets), a stream slot and the charge rig, with
short lives. These nodes are GeometryInstance3D/GPUParticles3D added in the tree during the tour, so `core/world/pipeline_warm.gd`'s
`_on_added` listener collects them (MeshInstance3D by `material_override`; GPUParticles3D by `draw_pass_1` + `material_override`) and
its stand-in sweep draws them on every vertex format / light state. `_cast_every_spell` then casts every hotbar skill once, which
runs the real code path. The generated textures (noise 128 px, decal sets) are built here too (~10-20 ms). `SpellFx.release()` calls
`RealFx.release()` at night teardown. Not changed: `core/world/night_life/*` (no kit node lives there).

## What to capture to judge the three

For each: a still at full size, in the dark, then in motion. Compare against Destiny 2 (Solar fireball, Void grenade, Arc blast).

- **Bolt**: (1) the muzzle frame 0-3; (2) flight, side-on, 0.5 s window (stream + ribbon); (3) a plain impact on stone, frames 0, 3, 12,
  40; (4) the Lash impact on stone and on a foe (frames 0, 3, 10, 30, 90) with the crack and the tail light at 1 s and 4 s.
- **Lance**: (1) charge at c = 0.25, 0.6, 1.0, overcharge peak (the core, the haze, the gathering sparks, the light on the robe);
  (2) the release frame 0-6; (3) flight 0.4 s; (4) impact frames 0, 2, 6, 15, 40, 120 and 5 s (the fireball birth, the burn-out,
  the soot, the ring of embers on the radius, the scorch/crack cooling); also a wall hit and a pierce (full charge) hit.
- **Nova**: (1) frames 0, 2, 6, 15, 30 from the third-person view and from 8 m; (2) the light-eating dip: the ground a metre outside
  the ring should darken for ~0.5 s; (3) the backdraft at 0.25 s; (4) the tail at 1 s, 3 s, 8 s (cracks glowing, then dead);
  (5) Implosion + detonation 0.35 s later.
- A held-trigger bolt burst of 3 s (the restraint), and the frame time of all of the above (perf rule: vsync off, `--loading`).

## Risks (read before the first capture)

The headless import parses every script (clean) but a headless renderer does not compile shaders, and none of this was run. First
captures may show: a shader parse error in the log (the six shaders are short; fix in place), a refraction quad sampling the wrong
side if the depth texture is reversed in this build (the soft fade then reads 0 or 1: flip `scene_z - (-VERTEX.z)` in
`real_smoke/core/haze`), a particle slot whose `lifetime` change needs a `restart` ordering fix, or smoke too bright/dark (tune
`RealPalette.smoke` and the `0.8 + 0.4 * v_var` albedo term). Gameplay code paths touched: `MagicBolt._impact_fx` (visual only),
`MagicBolt` stream start/stop, `PlayerCasting` muzzle / charge / nova visuals. The charge orb sphere and halo of the old Lance are
kept in the scene but hidden (the player's `_charge_light` is still theirs).

---

# Redesign sheet: the remaining skills

Each row: **anticipation** (the build or telegraph), **impact** (t0 plus the first 0.6 s), **tail** (seconds). Palette per
element: Umbral (violet-black void, absorbs light), Ember (heat, rising, soot), Lantern (warm radiance, steady), Storm (cold arcs,
flicker, ozone), Grave (pale ash, dust, shards). All use only `RealFx` calls above; sound through the skill's existing `StaffSfx`/`Sfx`
cue; camera weight through `p.kick`. Keep the gameplay numbers (radius, timings) and stand effects on the exact damage areas.

**Rift Storm (`skill_storm.gd`, STORM).** Anticipation: the staff head's `core` goes cold blue-white, `sparks` with `pull` gather,
the air `haze` (cold: small strength), ozone `dust` lifting off the ground under the caster, light flicker 0.5. Impact (each strike,
t0): a 2-frame `flash` at the foe with `star` 1.0, the existing `Vfx.arc`/`CastFx.lightning` bolts stay as the arcs (jagged, branched)
but thicken their core HDR; a `shock` ring of 1.2 m; `sparks` radial with bounce; a ground `decal` `scorch` 0.8 m (ash-blue glow) and
fused-glass `debris` on stone; a Storm `light` PULSE of 8 with flicker. The Thunderhead (the last beat): a big flash, the shock ring
to its radius, `smoke` (cold, hot 0.2, storm-grey) rising, `embers` (blue motes) 2 s. Tail: crackling `sparks` (small count) re-firing
via `later` 0.3/0.6/0.9 s on the scorches, ozone `haze`, a `frost`-kind decal replaced by `scorch` with `decal_glow` blue.

**Umbral Well / Well (`skill_well.gd`, `umbral_well.gd`, UMBRAL).** Anticipation (the cast, 0.4 s): a `core` SWELL at the aim point,
a `negative` light dip, `sparks` with `pull` toward the point, `smoke` ring with negative `ring_out`. Impact (the opening): flash,
`shock` ring, a column of dark lit `smoke` rising on the well's radius. Hold (the well's life): a standing `light` (negative, low
flicker 0.1) so the ground inside is dark; slow `embers` (violet motes) orbiting up (ring = radius, lift) every 0.6 s through `later`;
a `crack` decal that stays the whole life with its glow breathing (re-call `decal` is not needed: its life = the well's life); `haze`
over the heart. Collapse: the Implosion recipe (`NovaFx.implode`), then a flash and a `shock` inward-biased (a second, small ring),
`dust` thrown up, chips, and the decal's glow dies.

**Lantern Ward (`skill_ward.gd`, `lantern_ward.gd`, LANTERN).** Anticipation: a `core` of warm-white `RealFx.core` HOLD at the staff
that moves to the plant point as a `stream` (motes), `light` SWELL. Impact (plant): a soft `flash` (0.5), a `shock` ring to the ward
radius (strength low: radiance, not a blast), `dust` ring (pale), `embers` in a ring at the radius (the ward's edge told by matter).
Hold (7 s): a steady `light` HOLD (flicker 0.05, lantern hue) so the ground is lit; slow rising motes (`embers`, count 0.3 every
0.8 s via `later`, up, long life); a gold-white `decal` of kind `scorch` with Lantern palette made into a warm ring (cooling glow held
by re-issuing `decal` at 3 s). Fade: the light eases out over 1.2 s (TAIL shape), motes thin. Unmaking a shade: `sparks` ring + a
white `flash` at the shade, `smoke` (pale) dissolving.

**Rift Step (`skill_step.gd`, UMBRAL).** Anticipation (the 0.1 s before): the start point gets a `negative` light dip and a `shock`
ring pointing in the step direction; the body fades in the existing way. Impact (departure): a `flash` and `dust` skirt at the start,
`smoke` (void) left behind as a ghost; arrival: `flash` + `shock` + `sparks` fanning forward (cone 0.8), a `light` PULSE at the end
point. Line: a `stream` of motes along the line over 0.3 s (play a few `embers` along it via `later`) and each foe it marks gets
`NovaFx.mark_pop`. Tail: 1.2 s of void `smoke` drifting at the start point, a faint `haze` there.

**Rift Tether (`skill_tether.gd`, `tether_chain.gd`, `tether_drag.gd`, UMBRAL/teal).** Anticipation: the chain links `core` points
travelling out (use `RealFx.core` along the chain every 0.04 s while it flies), `sparks` with a short streak at the head. Impact: the
hook point `flash` + `shock` 0.8 m + `sparks` back along the chain; `debris` if it hits stone; a `light` PULSE of 3.5. Drag: `dust`
along the floor behind the dragged foe (re-issue `dust` k 0.3 each 0.2 s), `sparks` where the chain is taut. Tail: the chain's links
shed `embers` (teal) for 1 s as it dissolves; a thin `scorch` at the hook.

**Shade Knives (`skill_knives.gd`, `shade_knife.gd`, UMBRAL).** Anticipation: the sweep of the staff leaves a short `stream` of motes.
Each knife: a small `core` at the tip, an ember `stream` (the pool has 4: give them to the first 4 knives, the rest keep the ribbon),
`sparks` at spawn. Impact: a 2-frame `flash` 0.4, `sparks` bouncing off stone, `smoke` wisp (count 0.12), a `light` 2.0, a pinch of
`dust`; on a foe a `mark_pop`-sized spray. Tail: a 0.3 m soot `decal` on stone and a wisp for 1 s.

**Bound Shade (`skill_familiar.gd`, `bound_shade.gd`, UMBRAL).** Anticipation: `NovaFx.implode` (small radius 2.0) at the summoning
point, a SWELL `core`. Impact: a `flash`, `smoke` (void, lit) column 1.6 m, `shock` 1.0 m, `sparks` up. Life: a `stream` of motes
riding the shade (one of the 4), a `light` negative low-energy riding it (via the shade's own light slot, not the kit's), its dart
attack = a `stream` burst + `mark_pop` where it strikes. Tail (despawn): the Implosion recipe in reverse (a `smoke` ring with positive
`ring_out`), motes up for 2 s.

**Founder's Peal (`skill_peal.gd`, LANTERN).** Anticipation: the bell tone gathers a `core` (warm white) at the chest, `light` SWELL
0.2 s, `haze` growing (sound made visible as heat shimmer). Impact: the cone: three `shock` rings on a cone's ground plane in quick
succession (0, 0.08, 0.16 s via `later`) the last at the cone length; `dust` fan (`dust` with `aim` the cone's direction is
`smoke` with `flat_k`, `ring_out` oriented: use `sparks`/`smoke` with `up` = the cone axis, `cone` = the cone's half angle); a
gold-white `flash`; `debris` shed from walls inside the cone; a `light` PULSE of 6. Tail: motes in the cone for 2 s, faint `haze`.

**Sealed / Not yet taught (`skill_sealed.gd`).** No cast. The slot's "sealed" read stays UI; if it needs an effect on use, a single
Grave `core` at the staff head (0.15 s, peak 0.8) and 3 `sparks` count 0.1 (the staff refusing).

**The orb (`orb_core.gd`, per core's element).** The held orb at the staff: a `core` HOLD sized 0.08-0.12 plus a `haze` 0.2 radius;
its element from `RealPalette.of` / `custom` (the staff core's tint). A shot loosed from it is `BoltFx` with that element.

**Afflictions (`afflict.gd`: burn, chill, shock/shatter marks).** Burn: `embers` (count 0.1) off the foe every 0.5 s while it burns
(re-issued by the existing tick), `smoke` count 0.1 `hot 0.3` rising from it, an Ember `light` flicker on it at low energy (shared with
the kit's 4). Chill: `frost` decal under the foe growing to 1.2 m over 2 s (re-issue larger), pale `dust` mist at its feet, no light;
the crust (third chill) = a Grave `flash` + `debris` (ice shards: Storm/Grave tint) when it forms; shatter (the Nova's bonus) = a flash,
`debris` count 1.0 in Grave, `sparks` pale. Mark: a small `core` HOLD orbiting the foe (pooled via the existing mark shader if one
exists; otherwise one `RealFx.core` per mark refreshed each 0.3 s).

**The staff arts (`staff_arts.gd`, the melee verbs).** Light strikes: the staff head leaves a short `stream`-like ember ribbon
(already the arc crescents; keep them, add HDR `flash` 2 frames at contact, `sparks` along the surface normal count 0.4, `dust` pinch
on a ground hit); heavy strike (charged): `flash` 3 frames, `shock` 1.4 m, `dust` skirt radius 2 m, `debris` count 0.6, `decal`
`crack` 1.2 m 6 s, `smoke` wisp, a `light` of 4; guard / parry: a Lantern `flash` at the contact point + `sparks` (pale-gold) fanning
off the blocked blow, a `shock` 0.6 m, nothing on the ground; riposte: the parry's flash then a Rift Lash-sized burst on the foe.
