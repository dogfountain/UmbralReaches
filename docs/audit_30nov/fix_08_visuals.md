# Fix log: 08 Visuals (rendering and look)

Fixer for /home/claude/audit_reports/08_visuals.md. Started 30 Nov. Godot not run (another agent runs the game from this tree).
Every claim below is from a line I read or a number I computed; where I could not check something it says so.

## Lint before I started (tools/lint.sh, exit 1, other fixers' files)
LINT core/cine/cine_lib_story.gd private_get 3 > 0; core/player/grapple.gd calls 4 > 3; core/skills/combat_state.gd round 2 > 1;
core/world/mount/horse.gd 1204 lines; world/areas/ossuary/oss_hall.gd 1263; oss_kit.gd 1003; ossuary.gd 1133. None are mine.

## Findings
(in progress)

### Routed by the coordinator (wanderer fixer, WAN-15)
- DONE `core/world/gloom_world.gd` `_lantern_guttering()` (was :109): `_lantern.light_energy = maxf(e, 0.12) * float(_lantern.get_meta(&"gear_energy", 1.0))`.
  The gear code sets the meta; when the Gloom lifts the light is handed back to the rig as before (unchanged).

## NEW FINDING (30 Nov, while fixing VIS-1): six of the grade material's values never loaded
`world/post/grade_material.tres` used `#` comment lines. A .tres has no `#` comments (Godot's variant_parser.cpp: `;` is the comment;
in `parse_tag_assign_eof` every non-space character before `=` is the key, newlines included), so each `#` line ran on into the next
key and that key was silently dropped; the shader's own defaults drew instead. Checked in the parser source (godot master and
4.4-stable `core/variant/variant_parser.cpp`; 4.7.2's not read). It is the only .tres/.tscn in the project with `#` lines (grep).
What actually drew until today vs what the material (and the audit, and lighting.md) said:
| key | drawn (shader default) | material said |
|---|---|---|
| hue_pull | 0.28 | 0.16 |
| pull_lit | 1.0 (lit faces took the full pull) | 0.35 |
| jewel | 0.0 | 0.45 |
| shadow_tint | (0.02, 0.04, 0.22) | (0.08, 0.05, 0.2) |
| black_crush | 0.055 | 0.045 |
| highlight_gain | 0.0 | 0.10 |
So the 24 Nov AAA look-dev and every audit still were taken with a harder crush and a full blue pull on lit faces. Fixed: every
comment is `;` now, and grade.gdshader's defaults equal the material (one set; LL-8).

## Done so far (details per finding below as they are finished)
- VIS-1 DONE. `world/post/grade_material.tres` (rewritten; `;` comments), `world/post/grade.gdshader` (defaults = material).
  black_crush 0.055 (drawn) -> 0.012, contrast 1.36 / pivot 0.18 -> 1.15 / 0.12, highlight_gain 0 (drawn) -> 0.14. AgX 1.3 kept.
  Grade re-implemented in Python (/tmp/v8s/grade_full.py: the shader's colour path line by line; centre of frame, no grain), grey input:
  | in /255 | 0 | 4 | 8 | 12 | 16 | 20 | 25 | 32 | 40 | 51 | 64 | 100 | 128 | 160 | 200 | 230 | 250 |
  |---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
  | drawn until today | 0 | 0 | 0 | 0 | 0 | 3 | 6 | 13 | 22 | 36 | 56 | 106 | 142 | 182 | 226 | 250 | 255 |
  | material as written (the audit's model) | 0 | 0 | 0 | 0 | 2 | 4 | 9 | 16 | 25 | 39 | 58 | 108 | 146 | 188 | 231 | 251 | 254 |
  | now | 0 | 0 | 4 | 7 | 11 | 15 | 20 | 28 | 38 | 51 | 66 | 108 | 142 | 182 | 225 | 248 | 254 |
  Inputs that go to black: drawn 0-16, now 0-4. Output codes 0-9 took inputs 0-28 (drawn), now 0-14. The top: 200 -> 226 drawn,
  225 now; 250 -> 255 / 254. Coloured examples (display in -> out, drawn | now): shade grass h200 s0.43 v18 -> h240 s1.00 v1 |
  h201 s0.72 v12; shade stone h240 s0.29 v18 -> v1 | v12 s0.48; moonlit earth h24 v41 -> v21 s0.57 | v38 s0.41; heather h288 v38 ->
  h275 s0.74 v14 | h281 s0.50 v33; firelit wall h23 v102 -> v96 | v107. Not done (M, long term): moving the pull/split/curve before
  the tonemap (a Compositor effect on the HDR buffer) — needs a Godot run to build and check.
- LL-8 DONE: grade.gdshader defaults = material values; region_grade.gd fallbacks = the same; zone.gd reads the material's sharpen.
- LL-9 DONE: the chromatic aberration removed (grade.gdshader; `chroma` gone from the material): it snapped to 0/1 px through the
  nearest sampler (the outer-ring red/blue split; probably part of VIS-13's star fringes, not verified in a still).
- LL-10 checked, nothing to gain: the masks already share the one rgb2hsv; the pull's hsv2rgb is skipped where there is no pull.
- LL-11 not mine (project.godot `rendering/limits/time/time_rollover_secs`): Needs.
- VIS-2 DONE (four pushes taken out, the moon and the sky kept):
  (2) the fill `atmosphere.gd` FILL_COLOR (0.44, 0.42, 0.92) -> (0.432, 0.455, 0.589): a neutral cool at the SAME luminance (0.460), so
      shaded faces keep the 24 Nov value; blue/red 2.1 -> 1.36.
  (5) the grade's hue pull: lit faces now keep 35 % of it (pull_lit finally loads) at 0.16 (drawn: the full 0.28 on every face).
  (7) the region grade `region_grade.gd` BIOME mid tints: heath/moor warm ochre (0.62, 0.50, 0.38), ash warm grey-ochre, glade green
      (0.42, 0.58, 0.44), old forest moss (0.40, 0.55, 0.52), fen teal (0.36, 0.54, 0.60); crag (0.42, 0.48, 0.72) and ruin
      (0.48, 0.50, 0.66) the two blue ones; every row's luminance 0.49-0.54 against the base's 0.505 (hue changes, not brightness);
      the shade rows kept. The dawn tint (0.30, 0.38, 0.82) was bluer than the base it "warms": now (0.60, 0.53, 0.50).
  (9) jewel stays 0 (it never drew; turning the 0.45 on would push the already 0.7-0.87 saturation further).
  (8) the foliage rim: see below. The moon (0.76, 0.83, 1.0) and the sky are as they were.
- VIS-3 DONE: `light_director.gd` attaches calm_ao.gd only with `--calm-ao` (an A/B to price it on the Mac); `calm_ao.gd` header says
  so; `atmosphere.gd apply_zone_settings` turns SSIL off too (it only turned SSAO off). LightingQuality SSAO_HIGH (dead) deleted.
- LL-25: with calm_ao an opt-in A/B, the two writers only meet under `--calm-ao`; its header says it owns the switch then.
- VIS-6 DONE (`atmosphere.gd _fog`): fog_depth_end 1000 -> 520 (FOG_END), curve 0.48 -> 0.8 (FOG_CURVE), aerial perspective
  0.78 -> 0.6, fog light colour = #12183A lerped 0.7 toward FOG_AIR (0.32, 0.38, 0.52) = (0.245, 0.294, 0.432), energy 0.74 -> 0.8.
  The engine's depth fog is smoothstep(begin, end, d)^curve x density (read in Godot 4.4's scene_forward_clustered.glsl
  fog_process). Fog amount at 60 / 100 / 200 / 300 / 420 m: before 0.053 / 0.12 / 0.27 / 0.40 / 0.55; now 0.024 / 0.089 / 0.32 /
  0.58 / 0.82 (the froxel fog ends at 50 m: the two no longer overlap, 1.3 % at 50 m). Fog colour (fog light share + 0.6 x the sky's
  horizon radiance ~(0.09, 0.135, 0.31) read from vortex.gdshader's cubemap pass, away from the vortex): before ~(0.091, 0.132,
  0.292) lum 0.135, blue/red 3.2; now ~(0.132, 0.175, 0.324) lum 0.176, blue/red 2.45. Not checked in a render (Godot not run).
  GloomWorld pulls fog_depth_end in by FOG_END_LOSS: 0.72 on the new ramp would have hazed 100 m to 0.64 at full Gloom (0.41
  before); `gloom_world.gd` FOG_END_LOSS 0.72 -> 0.62 keeps it at 0.41 (file reached through the coordinator's routed request).
- VIS-11 / LL-12 / LL-66 (sky_flare) DONE: SkyFlare deleted (`atmosphere.gd` `_sky_flare` and its call; `world/sky_flare.gd`,
  `world/sky_flare.gdshader` and their .uid files removed). Its reverse-z test meant it drew nothing (verified the shader lines).
- LL-3 DONE: `world/zones/ascension/environment.tres` holds atmosphere.gd's values (High tier rows): glow 0.62 / 0.06 / threshold
  1.15 / levels 1-2 only / screen blend, exposure 1.0, AgX contrast 1.3, ambient 0.11 (sky share 0.6, colour 0.24, 0.22, 0.34), the
  new depth fog, the froxel fog (density 0.011 x 1.35, albedo 0.07/0.075/0.12, emission #1E4AA0 x 0.07, aniso 0.62, length 50, sky
  0.15, inject 0.06). Comments with `;`.
- VIS-8 comment part DONE: atmosphere.gd header (froxels by tier, SSIL/SSAO off and why), the moon-fog comment (0.9 / 1.5);
  lighting_quality.gd lens row (it reads the screen with mips: LL-70), froxel row marked unmeasured (VIS-12). WX_LENS (dead) deleted.
  The menu part was done by the UI fixer (fix_10_ui.md). The water's reflection stays on the tier (their hint says so).
- LL-13 DONE (zone.gd comments: never above 1.15, the room never lifts it). LL-14 DONE (zone.gd `_eye_t` TickPhase.first / next).
  LL-15 DONE: zone.gd NightAir by path `LightDirector/NightAir`; light_director.gd Moon by path (parent's `Moon`).
- LL-17 DONE: `LightPolicy.realm_pass` hands its whole light list to `Zone.set_cached_lights` (new, zone.gd), so apply_all reaches the
  Realm's ~477 lights on a Shadows/preset change. Lights spawned after the build are still governed by the LightDirector only.
- LL-16 left for Luke: QUICK_SCALES' 1.0 is native rows (his 25 Nov "100% is native") against umbral-donts' 960 cap; not widened.
- VIS-5 (part) DONE in zone.gd: the grade sharpen is the material's (1.15, halved under AA) instead of 1.85; with TAA chosen, below
  1:1 the upscale is `SCALING_3D_MODE_FSR2` (temporal resolve + upscale, same internal rows: the 960 cap untouched), TAA stays at 1:1.
  The default AA is Off (settings.gd, the UI fixer's): Needs.
- LL-69 DONE: `danger_zone.gdshader` `flash_k` uniform (spell_fx.gd sets Access.flash() on each zone): with Reduce Flashes the last
  pulse is 1.9 Hz and a quarter as deep (was 6.4 Hz, unscaled).
- LL-71 / LL-72 DONE, with a correction: the governor does NOT zero the flashes' fog (light_director returns before apply_fade for
  player_orb); LightPolicy.apply_all on a settings change does, for any flash light in the zone's cache. vfx.gd's flash pool, its
  carried shot lights and real_host.gd's light pool are now class `vfx` with `policy_own` + `ld_gov`: LightPolicy leaves them, the
  LightDirector neither governs nor budgets them (the shot light's "never culled" holds); their fog 0.6 / 0.3 / 0.5 stays.
- LL-18 DONE: light_director.gd `_on_settings` (deferred, after the zone's pass) re-applies FIRE_HAZE to every governed camp/hearth
  fire and the casting fire's light_size to the new tier.
- LL-19 DONE: one cost line in light_director.gd's budget pass (one dual-paraboloid map, 128 draws / 186k tris at the spawn, never
  timed); LightPolicy and LightingQuality point to it (see below).
- LL-21 DONE: the bounce sits on the ground under its source (RealmLand.height_at + 0.3, never more than 0.9 m down, 0.4 m under a
  source the terrain is over), and is re-placed only when the source moves.

## Resumed (second fixer, 30 Nov): checks of the first fixer's work
- Every changed .gd parses (gdparse): real_host, spell_fx, vfx, atmosphere, calm_ao, gloom_world, light_director, light_policy,
  lighting_quality, night_air, region_grade, zone. Shaders re-read: danger_zone (flash_k, complete), grade (below).
- `world/realm/realm_water.gdshaderinc` has a MAP-9 change (FLOOD_RISE_MAX) from the water-placement fixer: not mine, left alone.
- night_air.gd held three unlogged, finished edits from the stop; checked and logged here:
  - LL-22 DONE: `cloud_slide(qy)` shifts the noise offset by the moon's run per metre x (quad height - CLOUD_REF_Y 0). Checked the
    algebra: a ground point at height g reads noise at g.xz + d.xz/d.y x (ref - g) - drift: no camera height in it.
  - LL-23 DONE: the "not published" branch removed; CLOUD_CLEAR 0.18 -> 0.2, CLOUD_SPEED 2.2 -> 1.5 (the contract's values, now the
    defaults read). Left from the stop: an `if true:` wrapper (flattened now) and the dead `_NONE` const (deleted).
  - LL-24 DONE: header says TreeBody and FloraBody; the flare's gain/level/tint are written only on change. The Moon is found by
    path (zone's `Moon`), the whole-tree search only every 60th frame in a zone-less probe.

## Flora (second fixer)
- VIS-2 (8) DONE: `realm_foliage.gdshader` and `flora_leaf.gdshader`: the rim is the leaf's own colour (it was already x ALBEDO,
  but tinted (0.4, 0.68, 1.0)); `rim_color` now neutral 0.64 (the old blue's luminance, 0.643), gated by the moon's side
  (`moon_dir_w`, smoothstep(-0.05, 0.55, N.moon) as `cl_moon_side`), the moon's height (fades as it sets), `sky_moon_glow` (0.08 in
  an eclipse) and cloud (x (1 - 0.7 x sky_cloud_cover)). Shaded crowns no longer glow blue at their edges. Nothing else sets
  rim_color on these materials (grep). realm_foliage_ground.tres (rim 0.04) is not mine but takes the same shader.
- LL-47 PART: the two crown systems now share one rim model (above). Not done: specular on the procedural cards
  (`specular_disabled`): turning GGX on for the leaf cards, the largest GPU cost in the game (1.8-3.6 ms at 4x px), needs a Mac
  A/B first.
- LL-48 DONE: `flora_grass.gdshader` passes the cover down in four varyings (as leaf and bark do); the fragment no longer calls
  cover_at; a collapsed plant no longer reads the cover; the unused `bool clear` deleted.
- LL-49 DONE: leaf, grass, bark take dFdx/dFdy(UV) before the first discard and read every texture with textureGrad (no extra
  fetches; empty texels still skip them). realm_foliage was already fetch-first. (cover_foliage / cover_surface in
  core/weather/surface_cover.gdshaderinc may read textures after the discard: not my file, not read.)
- LL-51 DONE: new `core/world/realm/flora/flora_hash.gdshaderinc` (the ground's sin-free Hoskins hash); the seven world-position
  sine hashes in realm_foliage, flora_grass, flora_leaf, flora_bark now `flora_keep(org.xz)` / `flora_lean(org.xz)`. Bark and leaf
  keep one order (same function). The per-plant thinning order and hue lean are re-dealt once (a different random set, same
  distribution). `core/weather/wind.gdshaderinc:52,75` has the same sine hash for the sway phase: not mine (Needs).
- LL-50 NOT DONE (needs the builders): carrying the atlas class in a vertex attribute is a change to tree_gen.gd /
  tools/gen_realm_foliage.gd (not mine): Needs.
- LL-52 NOT DONE: a per-frame dither offset only helps under TAA/FSR 2 and would flicker without it; it needs a project global
  saying a temporal method is on (project.godot [shader_globals], not mine): Needs.
- VIS-5 crown_fade_end: the shader side exists; the setter is in core/world/realm/flora_emit.gd (not mine): Needs.

## Ground (second fixer; world/realm/realm_ground.gdshaderinc, + new world/realm/realm_ground_debug.gdshader)
- LL-35 FINISHED (it was half-made at the stop): light_policy.gd already lifted the warm classes by WARM_LIFT 1.25 and its comment
  said the ground's gain was 2.24, but the shader still had `lamp_gain` 2.8, so for the ground every warm pool was 1.25x too bright.
  Now 2.24 (2.8 / 1.25). Fire pool on the ground = as before; walls, props, folk x1.25. Cold local lights (bounce, lantern, panes)
  light the ground x0.8 of before (the gain is not per light class).
- VIS-7 DONE: the patch palette is chosen per warped cell (`patch_cell` 36 m, hash per cell, bilinear crossfade only over the middle
  third round each border: smoothstep(0.34, 0.66)), not by indexing an ordered palette with a continuous noise: no gradient can
  walk violet -> emerald -> teal -> amber any more. Two value noises (`big`) out, four hashes in. `patch_chalk` 0.4 on the chalk downs
  (patch_strength 0.65 elsewhere, blended by smoothstep(0.2, 0.5, chalk)). The palette is now drawn uniformly (the old clamp x2.7
  piled the extremes PATCH[0] and [7]).
- LL-33 DONE: dFdx/dFdy(wpos) taken in uniform flow before the rock branch; the six triplanar fetches are textureGrad.
- LL-34 DONE: the one-axis far triplanar is mixed in by fz (90-150 m) and so are the far ledge stripes (was a hard switch at 120 m).
- LL-36 DONE: AO_LIGHT_AFFECT 0.35 -> 0 on the ground (the albedo cavity is the direct-light contact shade; AO now ambient only).
  Direct light at the mean layer AO (0.8): x0.94 -> x1.0 (+6 %); in a full crevice (ao 0): 0.35 -> 0.5. Ambient unchanged.
- LL-37 DONE: ground `tint` (0.86, 0.9, 1.0) -> neutral 0.9 (luminance 0.899 -> 0.900): moonlit ground red +4.7 %, blue -10 %.
  Lamps on the ground are unchanged within 1 % (lamp_untint divides the tint back out: before (0.965, 0.975, 1.0) of the light,
  now 0.975 on every channel). The ground's grazing rim colour also neutral 0.64 (was (0.45, 0.72, 1.0); 0.03 strength, mixed 60 %
  with the ground's hue). The two saturation boosts (ground 1.65, grade 1.38) left: the 1.65 is Luke's of 28 Nov.
- LL-38 DONE: the place warp wq, the map warp, the tiling warp, the salt-pan warp and pA / pC are computed per vertex (2 m grid;
  wavelengths 9-70 m) and passed in 2 vec4 + 1 vec2 varyings: eight value noises and four sines a pixel removed. vertex() moved under
  the helper functions it now calls. The fine salt noise (3 m) stays per pixel.
- LL-39 DONE: the `if (false)` rain and frost blocks compiled out with `#ifndef GROUND_COVER`; dbg_skip / dbg_view only exist under
  `#define GROUND_DEBUG`, which only the new `world/realm/realm_ground_debug.gdshader` (High + cover + debug) defines.
  zz/free_shots.gd:275-277 sets those two parameters on the shipped materials: Needs (swap in the debug wrapper first).
- LL-40 DONE (comment): the "every index is a constant" claim now says it holds for the share-out block only. The TIME-driven scorch
  pulse and frost glitter: the hourly wrap is LL-11 (project setting): Needs.
- TOUR-10 (heath maroon) PART: heath BIOME_TINT (1.1, 0.95, 1.02) -> (1.06, 1.0, 0.86) (brown-olive, luminance 0.987 -> 1.003).
  Measured on /tmp/audit/shots/r1/hw_over_a.png (taken 00:01, before any of today's grade edits), lower third (y 600-900):
  hue 290-360 (the maroon) 38 % of coloured pixels, 250-290 25 %, 200-250 23 %, warm 3 %, green 4 %, median V 31/255.
  Re-graded in Python (pre-grade colour recovered by nearest match through the drawn grade, 29^3 grid, median fit error
  ~4/255): new grade alone 52 / 8 / 25 / 3 / 4 % (the softer blue pull lets more magenta through: the colour sits upstream), median V
  46. With today's upstream changes applied as screen-space ratios (approximate: AgX is not linear, region grade not modelled):
  moonlit heath (ground tint + heath tint) maroon 12 %, warm 51 %, green 24 %; shaded heath (+ the fill's new colour) maroon 0 %,
  warm 57 %, green 40 %. To be checked in a render.
  The tufts' random pale-yellow / cyan / violet: they are separate plant kinds' palettes (flora_assets.gd / flora_emit.gd instance
  colours, not mine): Needs. The old blue fill turned the green ones cyan; the fill is neutral now.
- TOUR-9 (cyan leaf streaks) DONE with VIS-2 (8) above, and the rim is also x the card's facing (`edge`, the same term that thins
  edge-on cards), so no rim on a card seen edge-on.

### The grade change measured on the tour's stills (taken before it; same method as above, whole frame, every 4th pixel)
| still | median L | p25 | % under 12/255 | blue share 200-250 (coloured px) | coloured px % (S>0.25, V>40) |
|---|---|---|---|---|---|
| r1/hw_over_a | 20.6 -> 36.0 | 13.7 -> 27.3 | 20.4 -> 4.1 | 72 -> 62 | 36 -> 73 |
| r1/hw_eye_a (Hearthward square) | 47.9 -> 59.2 | 19.0 -> 34.9 | 18.0 -> 4.6 | 22 -> 28 | 69 -> 84 |
| r1/glade_a | 17.6 -> 32.6 | 3.4 -> 14.5 | 42.0 -> 20.7 | 44 -> 47 | 24 -> 42 |
(grade only: fill, ground and region-grade changes are upstream and not in these numbers. In glade_a 8 % of pixels were pure black
in the still; their pre-grade value is unknown, taken as the grid's darkest match.) The blue share among coloured pixels barely falls
from the grade alone because twice as many pixels now count as coloured; the hue moves are upstream (fill, ground tint, region grade).

## Water (second fixer; world/realm/realm_water.gdshaderinc: lighting and look only, the MAP-9 flood cap is the other fixer's)
- LL-41 DONE: `light()` no longer multiplies DIFFUSE_LIGHT by ALBEDO. Checked in the engine source (godot master
  scene_forward_clustered.glsl: `diffuse_light *= albedo;` after the lights; 4.7.2's file not read). The body (albedo ~0.01-0.05) now
  takes a fire or the moon at 20-100x what it did (it was albedo squared), i.e. still 1-5 % of the light; foam (albedo ~0.4) 2.5x.
- LL-42 DONE: the mirrored sky x `sky_lit` = mix(0.4, 1, sky_moon_glow x (1 - 0.6 x sky_cloud_cover)) and the "moonlit" foam
  emission x sky_moon_glow x (1 - 0.7 x sky_cloud_cover) (existing globals from sky_life.gd: no new global needed). Eclipse: sky
  mirror 0.43, foam glow 0.08. Note: sky_life's cloud_cover is 0-0.45 on a dry night by the night's hash, so on a cloudier clear
  night the mirror is up to 16 % and the foam glow up to 31 % dimmer than before.
- LL-43 DONE: vortex_dir default (0, 0.35, -1) -> (0, 1.2, -1) (= environment.tres:11; nothing sets it on the water: grep). The
  zenith / horizon / vortex colours are marked as hand copies of vortex.gdshader (no link built).
- LL-44 DONE: header comments (the SSR variant exists; the far plane is 420 m).
- LL-45 DONE: the hit test now asks for a crossing: gap < max(0.6, min(1.6 x step length, 1.5 x the ray's depth advance + 0.3)):
  never wider than before, much tighter where the ray runs away from the eye. Medium now refines the hit with 2 halvings (High 4).
  Cost on Medium: two more depth reads on pixels that hit. Not seen in a render.
- LL-46: the hourly TIME wrap is LL-11 (project.godot): Needs.

## Sky and lens flare (second fixer)
- VIS-10 / TOUR-11 DONE: the constellations' 33 stars are drawn analytically in vortex.gdshader's full-resolution pass: a round core
  (smoothstep 0.0032 -> 0.0011 rad, ~1.5 px at 900 rows / 75 deg) and a faint halo (0.08 x exp(-220 d)), tested against each shape's
  reach first (5 dot products a pixel outside them). sky_life.gd `_set_stars()` writes `const_shape` (centre, cos(reach + 1.5 deg)),
  `const_star` (direction, magnitude 1.0 / 0.7 as the bake had) and `const_span` once, beside the texture (the same single radiance
  re-bake as before). Directions use the shader's own equirect mapping inverted: (cos el sin az, sin el, -cos el cos az). The 512 x
  256 texture keeps only the faint lines (`_star` deleted). The lines are still 0.7 deg texels (the tour: "thin straight blue lines,
  reads as UI"): left, they are faint (0.1, 0.16, 0.26).
- LL-5 DONE: the Milky Way band, its dust (two value noises) and the cirrus (one) moved to the half-resolution pass, before the cloud
  deck composites (so the cloud covers them as it covered them through HALF_RES_COLOR.a). The full-res pass keeps the stars, moon,
  constellations and ranges; the faint stars' band density uses the band shape x 0.75 (the dust's mean factor) instead of the
  dust. `col_rift * dust * 0.02` is now masked by height (it showed under the horizon and through cloud).
- LL-6 DONE: the veils' rays and gather use a sin-free hash11 (vs_noise1b); the ranges keep the old hash (small arguments; their
  silhouettes unchanged).
- LL-7 DONE (comment: environment.tres sets the same 0.2).
- LL-4 DONE (reduced): lens_flare.gdshader takes 4 of the 12 occlusion taps where the pixel adds under 0.03 (the wide halo's skirt and
  the ghosts' rims), all 12 on the core: full-tap area ~r 0.21 of the screen height instead of ~0.38 (with gain 0.55). A true once-per-
  frame visibility (a 1-pixel pass, or a depth read in vertex()) needs a Godot run to check that vertex() may read the depth texture.

## Small shaders, VFX, distance, policy (second fixer)
- LL-1 DONE: deleted world/water.gdshader, world/zones/foliage.gdshader, world/vfx/rune_circle.gdshader and their .uid (no
  res:// path, uid or file name in any .gd/.tscn/.tres/.gdshader*/project file outside zz/audit; code_graph `who`: nowhere).
  The water.gdshader dead uniforms (LL-2) go with it.
- LL-66 (flare) / LL-67 DONE: world/flare.gdshader's soft-depth test is reverse-z now (FRAGCOORD.z - scene_d), so the bolt's,
  spit orb's and staff piece's starbursts draw at full strength, not at the 15 % floor. Unshaded materials draw ALBEDO, not
  EMISSION (engine: `frag_color = vec4(albedo, alpha)` under MODE_UNSHADED, read on godot master): flare.gdshader and
  core/player/orb_flare.gdshader wrote only EMISSION, so they drew white. Both now ALBEDO = their colour normalised to a brightest
  channel of 1 (the white's peak; under the 1.15 glow threshold). LOOK AT: bolts and spit orbs show their colour, and their star is
  up to ~6.7x what was seen (it was drawing at its 0.15 floor). If too strong, lower the `color` the scripts set, not the floor.
- LL-62 DONE: w2_surface.gdshader's sky fill reads moon_dir_w (was a hard-coded moon with z flipped: the fill sat on the moonlit
  south faces) and is x mix(0.5, 1, sky_moon_glow x (1 - 0.6 cloud)). w2_cloth.gdshader:62 has the same fault: not mine (Needs).
- LL-64 DONE: world/zones/lava.gdshader runs on `sky_time` (zone.gd writes it every frame, never wrapped; TIME when no zone), so the
  crust no longer jumps at the hourly TIME wrap. The `debug_view` branch stays: zz/crossing_shots.gd:90 drives it (a uniform branch).
- LL-63 (brazier_flame per-vertex inverse) SKIPPED: the flame cards are built by five scripts, some may scale non-uniformly; the
  inverse is right under any scale and costs a 3x3 inverse on a few vertices.
- LL-73 PART: char_look.gdshaderinc `cl_moon_rim` (called by nothing) deleted. Putting the villagers on `cl_moon_side` is
  core/npc/dwarf.gdshader:120 / dwarf_look.gd:37: not mine (Needs).
- VIS-13 (VFX fog) DONE: core/vfx/real/real_core.gdshader and real_spark.gdshader are no longer fog_disabled; their whole fade is in
  ALPHA through add_rgba (core/vfx/additive_fog.gdshaderinc), so clear air draws them exactly as before and mist dims a far hit.
- LL-28 DONE: fade_guard.gd resets its cached range push on Settings.changed (new meshes take the new tier's push; meshes already
  scaled this night keep theirs: distances follow at the next load, as PROBLEMS.md says).
- LL-29 PART: fade_guard RANGE_K (read by nothing) deleted; FAR_CAP kept and marked DEPRECATED because camp_dress.gd:132 reads it
  (Needs: use StreamingQuality.far_cap()). far_detail.gd's dead FAR_TREE_END / FAR_CARD_END / CANOPY_BEGIN: not mine (Needs).
- VIS-8 dead row DONE: light_policy MOON_ATLAS [1024 x3] (only "off" read) -> OFF_ATLAS 1024; a MOON_ATLAS alias kept and marked
  DEPRECATED because zz/perf_tour.gd:1410 reads it (and reports 1024 on High where the atlas is 2048): Needs. Comment order of
  `_moon_far` / `_moon_maps` fixed.
- VIS-5 (rest) DONE: Balanced with AA off (Luke's default) draws the moon's shadow hard (angular 0): saves the 0.6-0.8 ms soft search
  and its dither there. Cinematic unchanged; any AA or FSR 2 brings the softness back on Balanced (light_policy.gd `_moon`). Note:
  it is re-applied on the next settings apply; whether apply_all runs `_moon` on an AA change was not traced.
- VIS-4 PART (cloud shadows): the ground now draws cloud shadows past the moon's reach itself (realm_ground.gdshaderinc light():
  the cloud_shadow.gdshader noise, same hash and octaves, projected along moon_dir_w from the reference height, crossfaded over
  the last fifth of the reach as the map fades, on the moon's diffuse and highlight only). night_air.gd writes `cloud_far_cover` /
  `cloud_far_drift` on the shared art/materials/realm_ground.tres (RealmLand loads that resource; the tier only swaps its shader).
  Cost: three value noises on ground pixels past ~35 m, when clouds are on. NOT DONE: the far terrain/crown shadow mask (a
  baked texture marched along the moon over RealmLand's height grid and the flora placements): it needs a builder in RealmLand /
  flora (not mine) and a Godot run; and the foliage does not take the far cloud shadow yet.

## Not done in my files, and why
- VIS-12 (price froxels 96x64, SSAO/SSIL, pane lights): needs `perf_tour --attrib` on Luke's Mac. Godot not run here.
- LL-20 (fire omni cube map vs dual-paraboloid): an A/B in a render. Left.
- LL-52, LL-50, VIS-5 crown_fade_end: see Flora (builders / project globals).
- VIS-1 long term (grade before the tonemap, a Compositor effect): needs a Godot run to build and check.
- VIS-4 far terrain/crown shadow mask: see above.
- VIS-13 vignettes: the grade's own is 0.34 (26 % darker in a corner: smoothstep(0.32, 0.88, 0.707) x 0.34); the weather post's and
  the gloom fringe stack on it. weather_post.gdshader is not mine; not judged without a render.
- VIS-13 engine "BUG, indexing did not unpair geometries from light": not traced.
- TOUR-3 (pale pond behind Hearthward): water placement / the ground under Hearthward, not mine. (LL-42 now dims the mirrored sky
  with the moon and cloud; the pond's far sky sheen `far_sky` 0.55 is unchanged.)

## Needs from others (file, line, change)
- project.godot: `rendering/limits/time/time_rollover_secs` unset (default 3600): every TIME-driven shader jumps once an hour (LL-11,
  LL-40, LL-46). Set it high (e.g. 86400) or move shaders to `sky_time` as lava.gdshader now does.
- project.godot [shader_globals]: a `taa_on` float (1 when TAA or FSR 2 is chosen), so the flora dithers can add a per-frame offset
  (LL-52); zone.gd would write it (zone.gd's render setup is mine once the global exists).
- zz/free_shots.gd:275-277: dbg_skip / dbg_view now exist only in world/realm/realm_ground_debug.gdshader: set
  `sm.shader = load("res://world/realm/realm_ground_debug.gdshader")` before setting them (LL-39).
- zz/perf_tour.gd:1410: read `LightingQuality.moon_atlas()` (not LightPolicy.MOON_ATLAS, deprecated, and wrong on High); then delete
  the alias in light_policy.gd.
- core/world/realm/camp_dress.gd:132: `FadeGuard.FAR_CAP` -> `StreamingQuality.far_cap()` (Low: 340); then delete FAR_CAP (LL-29).
- core/world/far_detail.gd:18-21: delete FAR_TREE_END / FAR_CARD_END / CANOPY_BEGIN (dead, LL-29); :17 and
  streaming_quality.gd:20 "the fog has swallowed the world at 420 m": with the 30 Nov fog it is ~0.82 there (LL-30); :248-254 canopy
  shell's baked teal moon (LL-31).
- core/world/canopy_shell.gdshader:28-33: fade the fine noise octave with distance (LL-31).
- core/world/realm/flora_emit.gd:460 area: set `crown_fade_end` per crown MultiMesh (VIS-5, docs/r39/light_backlog.md item 11).
- core/world/realm/flora/flora_assets.gd / flora_emit.gd: the tuft palettes (pale yellow, cyan, violet side by side): one hue family
  per biome (TOUR-10). tree_gen.gd / tools/gen_realm_foliage.gd: carry the atlas class in a vertex attribute (LL-50).
- core/weather/wind.gdshaderinc:52,75: the sway phase's sine hash on world positions (LL-51): use flora_hash.gdshaderinc's
  `flora_keep` (include it).
- core/world/realm/terrain_tiles.gd:197-219: geomorph instead of the double FADE_SELF band (LL-26); :3/:15 sizes, :204 lod_bias (LL-27).
- core/world/brazier.gd: apply `_pool_range()` in `_ready` (the pool is 1.4x the sanctuary until Hearthfire) (LL-32). Note the
  LightPolicy beacon energy is now x1.25 (WARM_LIFT); the range factor 1.4 is unchanged.
- core/world/realm/rock_kit.gdshader:96,101-109 gate moss and detail as rock_baked does (LL-53); :54 MODEL_NORMAL_MATRIX (LL-55);
  :22 the blue (0.55, 0.6, 0.72) x 1.6 stone tint (VIS-2); rock_baked.gdshader:117-130 fade the 6.7 cm lichen octave (LL-54);
  AO_LIGHT_AFFECT: ground is now 0 (its cavity is in the albedo), bark 0.35, rocks 0.15 / 0.4 (LL-56).
- core/world/realm/landmark_glow, vistas/beacon_flame, upward_falls/rise, unkindled_glow: fog by half the depth-fog factor (LL-57;
  the fog ramp is now atmosphere.gd FOG_END 520 / FOG_CURVE 0.8). rift/plume.gdshader:18,84 read `moon_dir_w` (LL-58);
  vistas/beacon_smoke wind globals. landmarks/fall_sheet lit + small glow (LL-59). sky_chain/far_links.gdshader:39-41 alpha-hash fade
  and rim under 1.15 (LL-60). valley_mist / fall_spray / fall_foam: x the moon key, e.g. sky_moon_glow x (1 - 0.7 sky_cloud_cover)
  as the water now does (LL-61). landmarks/window_streak: ripple break-up on Low (VIS-13).
- core/world/props_w2/w2_cloth.gdshader:62: the same flipped-moon fill as w2_surface (LL-62): use moon_dir_w.
  w2_glow.gdshader:31,35, w2_glass.gdshader:21-22,33: sin hash on world positions (LL-63).
- world/main.tscn:5,420: Zone/Terrain still uses art/materials/terrain.tres (LL-65): check whether it is drawn before RealmLand
  replaces it.
- core/weather/weather_post.gdshader:74-75: tint alpha applied twice (`col.rgb = tint.rgb`) (LL-68); :12 unused `clock`;
  weather_lens.gdshader:15 unused `px`; crater_shaders.gd:16 `glow_h`; surge_sky.gdshader:17 `col_rift`; dwarf.gdshader:23-24 (LL-2).
- core/npc/dwarf.gdshader:120 / dwarf_look.gd:37: villagers on `cl_moon_side` instead of the fixed cool fresnel (LL-73).
- core/world/realm/realm_pois_east_marches.gd:745-762: the Crystal Crust's albedo to the land's range (VIS-9; cause not traced).
- autoload/settings.gd:57: AA default is Off; FSR 2 is offered with TAA below 1:1 (zone.gd). Luke's call (VIS-5).
- LL-16: QUICK_SCALES' "1.0 native" vs umbral-donts' 960 cap: Luke's call (not widened).

## Tests to run (Godot not run here)
- zz/shader_check (every .gdshader compiles: ground (3 tiers + debug), water (2), flora (4), vortex, lens_flare, flare, orb_flare,
  w2_surface, lava, real_core, real_spark, grade); zz/water_shader_check; zz/additive_fog_probe; zz/night_light_test (night_air);
  zz/night_life_test (sky_life); tools/run_tests.sh --quick; zz/pop_audit (fade_guard).

## What to look at in the game
- The overall grade: shade has detail (no flat black), heath brown-olive not maroon, crowns with no cyan edge streaks.
- The downs: patches as separate blotches of colour, no rainbow band; cliffs at ~120 m: no ring where texture and stripes switch.
- Far land under a cloudy night: cloud shadows past ~35 m drifting over hills, no ring at the moon's shadow reach.
- The sky: constellation stars are crisp points; the Milky Way and cirrus unchanged in look; veils low in the south.
- A bolt / spit orb / staff orb: coloured stars, now at full strength (they drew at 15 % and white before).
- Wave-2 houses (Weirford): the cool fill on their north (moon-shaded) faces, not the moonlit south.
- Fire by a wall: the wall and folk lit x1.25 more, the ground pool the same.
- Water by a fire: the body takes the firelight (it was albedo squared); in an eclipse the pools stop mirroring a clear sky.
- Balanced with AA off: hard moon shadows (no dither).
