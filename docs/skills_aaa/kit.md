# The real-FX kit (core/vfx/real): what it is, and every skill's recipe

State on 9 Dec 2026, after the Path of Exile round (`basis.md` is the research and the rules). Every player skill draws through
this kit. The legacy `Vfx` / `CastFx` / `SpellFx` dot, ring and arc helpers are still there for enemies and the world, but no
skill script calls them for a look any more.

## Files

| File | What it is |
|---|---|
| `real_fx.gd` (`RealFx`) | The API. Static calls, position first, element second. Its header lists every call and option. |
| `real_host.gd` | The pools and the one `_process` that runs them. |
| `real_palette.gd` | The five elements (umbral, lantern, ember, storm, grave) and `custom(Color)`. The colour script. |
| `real_decals.gd` | The ground marks: scorch, crack, frost, lichtenberg, sigil_lantern, sigil_umbral (albedo, emission, normal). |
| `real_curves.gd` | Envelopes: FLASH, PULSE, SWELL, TAIL. |
| `real_layer.gdshaderinc`, `real_mesh.gdshader`, `real_card.gdshader` | The textured shapes: two-layer scroll, distortion, mask, erosion with a colour ramp behind the eaten edge. |
| `real_motion.gdshader`, `real_spark.gdshader`, `real_smoke.gdshader`, `real_chunk.gdshader` | Particles: one process shader; streaks, flipbook smoke with normals, lit mesh debris. |
| `real_core.gdshader`, `real_haze.gdshader`, `real_shock.gdshader` | The HDR point, heat haze, the refraction ring. |
| `skills/*_fx.gd` | One recipe file per skill (below). |
| `art/textures/vfx/` | `flow_pack`, `shape_pack`, `noise_pack`, `puff_flip`, `bolt_strip`, six decal sets. From `tools/gen_vfx_textures.py`. |
| `art/models/vfx/` | `chunk.obj`, `shard.obj`, `blade.obj`. From `tools/gen_vfx_meshes.py`. |

## What the kit gives a recipe

- **Textured shapes** (the body of every skill): `ring`, `dome`, `pillar`, `surf` (any surface of revolution), `card`, `strip`,
  `bolt` (lightning that re-strikes). 30 surfaces and 26 cards, pooled, driven by instance uniforms. A `look` picks the paint:
  `fire`, `wisp`, `arc`, `streak` scroll; `star`, `crescent`, `tear`, `splat` are painted once. A shape can `hold` until
  `layer_stop`, `follow` a node, and be tied to a stream (`stream_layer`).
- **Ground marks**: `decal` with a normal map, an emission that cools (`cool`), a turn (`spin`), a tint (`hue`).
- **Matter**: `debris` (lit stones, or `mesh: &"shard"` dark slivers), `smoke` (flipbook, lit), `dust`.
- **Light and air**: `light` (pooled, four at once, `negative` for a void), `core` / `flash`, `haze`, `shock`.
- **Accents**: `sparks` (scaled to about a dozen), `embers`, `stream` (a trail riding a node).
- **Drop-ins** for the old helpers, same argument order: `burst` (was `Vfx.burst`: a star card and a few sparks), `wave` (was
  `Vfx.ring` / `SpellFx.disc` / `CastFx.surface_ring`: a wisp ring), `strand` (was `Vfx.arc`: an arc strip), `pop` (was `CastFx.pop`).
- `later(delay, callable)` for staging, `ground(at)`, `kick(at, amount, range)`.

Pools (flat cost, a play steals the oldest slot): 8 smoke, 4 dust, 8 spark, 5 ember, 4 debris and 10 stream emitters; 8 cores,
4 hazes, 5 shocks, 4 lights, 6 decals, 30 surfaces, 26 cards. `RealFx.warm` (called by `ui/loading_screen.gd`) builds them and
draws each shader once behind the loading cover. Nothing is allocated per cast.

## The recipes

Element in brackets. Each is in `core/vfx/real/skills/<name>_fx.gd`.

- **Rift Bolt** `bolt_fx` [umbral, or the staff core's tint]: a star at the muzzle; in flight a dense core inside a comet cone
  (a `streak` surface riding the bolt) shedding a thin stream; on impact a flash, a small star, a wisp ring, a few streaks, a
  scorch. The Lash is the same, heavier, with a crown and slivers. Core riders in `core/player/magic_bolt.gd` use the drop-ins.
- **Ember Lance** `lance_fx` [ember]: the charge rig on the staff; a strip down the flight line; at impact a small flash and
  star, a dome and a crown of `fire`, a ring of fire on the ground, flipbook smoke lit from inside, stones, a crack whose glow cools.
- **Umbral Nova** `nova_fx` [umbral]: a ring drawn in, then three walls of violet `wisp` racing out, slivers (no smoke: its puffs were dark lumps at night),
  a crack (never wider than 2.4 m) and a faint scorch. `implode` is the same shapes run inward. The Wake `wake_fx` is a wide
  creeping wisp ring for the field's life.
- **Lantern Ward** `ward_fx` [lantern]: the `sigil_lantern` decal turning for the ward's life, a low curtain of golden `wisp`
  on its rim, embers rising off the rim, a soft ripple every third pulse, a snuff at the end.
- **Rift Step** `step_fx` [umbral]: a torn rift card where you leave and where you land (eroded, tall), a streak strip between,
  a negative light, a shock and a few dark slivers on arrival.
- **Founder's Peal** `peal_fx` [lantern]: a small crescent thrown forward, then three fronts in the cone, each a thin broken rim,
  a soft drag of light on the ground (`wisp`: as streaks it was a comb of hatch lines) and a low veil of golden flame. The Carillon is the same front as a full ring, three times.
- **Storm** `storm_fx` [storm]: a core and star gather; `CastFx.lightning` now draws `RealFx.bolt` strokes that re-strike; where
  it lands a flash, an `arc` ring, a lichtenberg mark and a few slivers. Thunderhead is the larger build.
- **Tether** `tether_fx` [grave, teal by rank]: the chain itself is `core/skills/tether_chain.gd` (real links, unchanged); the
  hook lands with a star and a shock; the reel is a star, an arc ring, a wisp ring and a crack; the anchor is a held `sigil_umbral`.
- **Umbral Well** `well_fx` [umbral]: a thread to the place, a ring drawn in, then a whirlpool (a wide twisted wisp ring) round
  a funnel, the sigil turning under it and a held negative light. The Maelstrom adds a pillar of fire. It collapses to a star,
  a crown and slivers.
- **Familiar** `familiar_fx`, `shade_fx` [umbral]: summoned through a ring drawn in and a column of violet `fire` over a seal;
  the shade's dart is a streak strip, its strike a blot and a flash, its dive a crown, a wisp ring, slivers and a crack. The
  shade's body is `core/skills/bound_shade.gd` (a model, unchanged).
- **Shade Knives** `knife_fx` [umbral]: a crescent sweep tipped toward the camera; each knife is the authored dagger
  (`blade.obj`, dark metal with a violet edge) with a thin streak cone riding it; a cut is a crescent, a blot and a few short streaks.
- **Sealed slot** `sealed_fx` [grave]: a grey core and star snuffed, a seal on the ground, a ring drawn in.
- **Afflictions** `afflict_fx`: burn is a small lick of `fire` with embers (no smoke: at night it was a black clump); chill is
  hoarfrost on the ground and mist; freeze and shatter throw ice slivers with a broken star and a ring.
- **Statuses, pickups, the level** `core/world/night_life/vfx_library.gd` (9 Dec, were NightFx dot sprays and flat rings): one
  small shape per carrier, four a second at most, no particle emitter. Ember Scar the burn's lick; Sundered a violet blot;
  Shaken a red star over the head; wounded a dim red blot; Resonance a faint violet veil round the wanderer; Rift Surge a gold
  ring at the feet; Umbral Mark a violet ring closing under the foe. A pickup is a small gold star and ring; a level is two
  bands of gold running out with embers under the old column card. A staged cast's rune ring and its end bursts are kit calls too.
- **Staff blows** `staff_fx`: a hit is a flash, a star and a crescent; a slam a wisp ring, dust and stones (a crown and a crack
  when heavy); a parry the same in lantern gold. The swing ribbon is the old pooled mesh.
- **The staff's orb** `orb_fx`: `dress` (called by `core/skills/orb_core.gd`) puts a small held tongue of `fire` in the core's
  colour on the orb and redraws the staff's own two emitters (`core/items/staff_piece.gd`) as a few fine embers and cast sparks
  in place of 80 round dots. Flame and emitters ride an `OrbSeat` on the model's `Prop_Orb` bone, where the orb is drawn: the
  gear's own orb node stands 0.25 m above it. `attune` is the breath when the core changes.

## Checking a look

- `tools/skill_fx_bench.tscn` (`--fx=<case,case> --tag=<t> [--big]`): a studio with posts; one sheet per case in
  `shots/sfx_<case>_<tag>_sheet.png`. Cases cover every recipe; `parse` loads the skill scripts; `status` plays the night library's statuses, a pickup and a level; `h_*` hunts blown-out pixels.
- Bench cases `orb` and `orb_day` stand a wanderer up and look closely at the staff head (night, and a sun with a pale wall).
- `zz/skill_shots.tscn` (`--tag= --more --only= --big --no-opening`): every hotbar skill cast in the Realm from the play camera.
  This is the one that counts. Both go through `tools/run_capture.sh`, never directly.
- Before and after: `shots/skills_before_sheet.png`, and the latest `shots/skills_after*_sheet.png`.

## Known limits

- Fog does not tint the textured shapes (they are unshaded and skip it), so a far effect is a little too clear.
- Frame cost was not measured this round. The pools did not grow, and a cast plays fewer particles than before.
- `tools/fx_bench.gd` (not this kit's bench) still calls older looks.
- The orb's flame holds one of the 30 surfaces all night. The staff's emitters are still built in `staff_piece.gd` and only
  redressed (and moved to the drawn orb) from here: the clean fix is to build them right there.
- `CharacterRig.muzzle()` and `muzzle_drawn()` return the model's `Prop_Orb` bone (9 Dec), the same bone the orb's flame
  rides: a bolt, a lance and the charge light begin on the orb that is drawn.
- The lance's fireball smoke still turns dark for a second over the scorch (its muzzle puff and lingering soot are gone), and
  the tether's hook still lands in a cluster of specks: the two weakest reads left.
- Sparks are x 0.22 of a recipe's count (was 0.35 while bursts were born smeared off their mark).
- The pooled emitters have physics interpolation OFF (9 Dec). With it on, an emitter moved and restarted in one frame was
  drawn part-way from its last place, so a burst of sparks, dust or slivers was born metres off its mark.
- A shape's depth fade defaults to 0.3 m (`soft`). Anything that rides or touches something solid sets it small (0.03 to 0.08):
  the orb's flame, the three wakes, the burn lick, the ward's curtain, the contact cards of knives, staff, shade and tether.
