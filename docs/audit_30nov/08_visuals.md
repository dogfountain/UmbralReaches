# 08: Rendering and look (lighting, post, sky, fog, ground, water, foliage, VFX, presets)

Auditor 8 of 12. Read-only. Godot was not run. Evidence is code (file:line), the docs named in the brief, and the in-game stills in
/tmp/real/{r2,r3,w3,hearth,ground,wood}/ and /tmp/out/, measured with Python (scripts in /tmp/audit/scripts/, crops in
/tmp/audit/crops/). All stills are lavapipe (software Vulkan) renders from the cloud session, 1600x900; the tier of most is not in
the file name (only `w3/water_tower_lo2_g.png` is marked Low). The tonemap and grade are shader maths, so values carry over to a GPU;
motion (shimmer, crawl) cannot be judged from stills.

## 1. Verdict

No, the world is not vibrant enough. It is saturated but monochrome, and it is crushed. In 33 measured stills the median luminance is
2-33 of 255 (one outlier, VIS-9); in 27 of them 30-87 % of all pixels are under 12/255; in 26 of them 66-97 % of the coloured
pixels sit in one hue band (200-250 deg, blue). Warm pixels are under 6 % of the frame in 28 of 33. The cause is not one knob: nine separate systems push toward blue, and
the post grade deletes the bottom of the range that the lighting work (fill, ambient, SSAO/SSIL, canopy haze) is trying to lift.
Depth is weak past ~45 m because every shadow (moon, trees, clouds) stops there and the fog does not lighten distance. Up close, at a
fire on cobbles, it looks good (`hearth/h4_h.png` is the best frame I saw). The fixes that matter most are cheap (constants).

## 2. Findings, most severe first

### VIS-1 (major) The grade throws away the shadows the lighting builds
- **What the player sees:** whole regions of the frame are flat black: the canopy in a wood, the shade side of everything, the
  space between trees. `wood/in_w.png`, `edge_w.png`: the top half of the frame is 67 % under 8/255 (mean 8.0-8.4). `r3/fm_close_g`:
  64 % of pixels under 12/255, median 8. `r2/mb_stair_g`: median 2.1, 87 % under 12.
- **Evidence:** the grade runs after the tonemapper on the 8-bit screen (`world/post/grade.gdshader:3`, canvas_item) and applies
  black_crush 0.045 then an S-curve contrast 1.36 about pivot 0.18 (`grade.gdshader:130-137`; values `grade_material.tres:32,37`),
  on top of AgX contrast 1.3 (`core/world/atmosphere.gd:136`) and a 0.34 vignette (`grade_material.tres:33`). I computed the
  transfer (luminance only, from those lines): input 0-12/255 -> 0; 16 -> 2; 20 -> 5; 25 -> 9; 32 -> 16; 40 -> 26; 51 -> 40.
  The bottom 5 % of code values are clipped and the bottom 10 % squeezed into 0-9. The shade side of the land (fill 0.22 at 24 deg,
  `atmosphere.gd:192-195`; ambient 0.11, `:82`) lands right there.
- **Why it matters:** it is the main reason the night reads murky rather than dark. It also defeats Pillar 1: the gloom darkens the
  world (`grade.gdshader:145-155`), but a base already at 0 has nothing left to take, so the clock stops reading as change. And it
  makes every shadow-side feature invisible (VIS-3).
- **Fix (S):** black_crush 0.045 -> 0.012 and contrast 1.36 -> 1.15 with pivot 0.12; keep AgX 1.3. Re-shoot the 8 views lighting.md
  names and check p25 rises to ~8-10/255 while p99 is unchanged. Longer term (M): move hue pull, split tone and contrast before the
  tonemap (a Compositor effect on the HDR buffer, as GoT's Purkinje shift is done in its tonemapping space, cited in
  `docs/world_aaa/lighting.md`), so the curve never quantises 8-bit darks.

### VIS-2 (major) Nine systems push the night blue; local colour survives only at fires
- **What the player sees:** one navy/teal band everywhere. Hue histograms (saturation > 0.25, value > 40): share in 200-250 deg is
  0.97 `w3/water_lake_g`, 0.96 `hearth/h1_h`, 0.96 `ground/tower_n_g`, 0.89 `ground/tower_door_g`, 0.86 `r3/fm_close_g`,
  0.82 `r3/mb_north_g`, 0.80 `r3/fm_front_g`. Mean saturation of non-black pixels is 0.70-0.87: it is not grey, it is all blue.
  The old critiques said this (r39 `4_light_visuals.md` F-1, `visual_perf.md` AD2); the AAA pass did not fix it.
- **Evidence, the nine pushes:** (1) moon (0.76, 0.83, 1.0) `atmosphere.gd:165`; (2) fill (0.44, 0.42, 0.92) `:194`;
  (3) ambient from a blue-violet sky bake `world/sky/vortex.gdshader:157` plus flat (0.24, 0.22, 0.34) `atmosphere.gd:131`;
  (4) depth fog navy `atmosphere.gd:88` (from #12183A, `world/main.gd:36`); (5) grade hue pull of the darks to 200-245 deg
  `grade_material.tres:12-13`; (6) shadow tint blue-violet `grade_material.tres:23`; (7) region grade: all seven biome mid tints are
  blue-dominant (blue channel 0.8-1.0) `core/world/night_life/region_grade.gd:17-25`, so "regional identity" moves between blues;
  (8) foliage and leaves carry a fixed blue fresnel emission (0.4, 0.68, 1.0) that ignores the moon and shadow
  `core/world/realm/flora/realm_foliage.gdshader:36,239` (strength 0.16, `art/materials/realm_foliage.tres:19`),
  `flora_leaf.gdshader:34-35,197`: shaded crowns glow blue at their edges; lighting.md "Rejected" lists the moon-directional foliage
  rim as owed and it is not done; (9) the grade's +38 % saturation and +45 % jewel at dark values (`grade_material.tres:16,26`)
  then turns dark blue into vivid navy.
- **Why it matters:** Luke's own brief (lighting.md: "extremely vibrant but still dark fantasy", jewel tones) needs several hues.
  Hue contrast is also a readability tool: foes, paths and pickups separate by hue when value is low.
- **Fix (S):** take out three of the nine, not all: fill toward a neutral cool (0.55, 0.58, 0.75); foliage rim colour = the leaf's
  own albedo, gated by `moon_dir_w` like the characters' rim (`core/vfx/char_look.gdshaderinc:109-118`); give the region grade real
  hues (moor/ash mid tint warm ochre, glade green, fen teal; blue only for crag/ruin). Keep the moon and the sky as they are.

### VIS-3 (major) SSAO + SSIL are back on High, against two decisions, under the crush, and they flip with combat
- **What the player sees:** on Cinematic, out of a fight, contact shade and fire bounce ease in over ~1.4 s; when a foe wakes they
  ease out. The shading of the world changes with combat state. Most of what they add sits under 12/255 and is erased (VIS-1).
- **Evidence:** `core/world/calm_ao.gd:41-51,73` turns `ssao_enabled` and `ssil_enabled` on at tier 2 when not in a fight (AO 1.6,
  IL 0.7, SSIL radius 4 m `:66`). `ssao_light_affect` 0.15 `:64`: it darkens the 0.11 ambient only. The code's own costs:
  "SSIL: +2.8 to +5.6 ms" (`atmosphere.gd:12`), SSAO "0.6 ms of a fight frame" (`autoload/settings.gd:373`). `docs/DECISIONS.md:45`
  (16 Nov, adopted): no depth pre-pass on macOS, saving ~0.8 ms, and "turning one of those [SSAO, SSR, SSIL] on brings the pre-pass
  back by itself". Contradicted in the code's own tables: `lighting_quality.gd:24` (SSAO/SSIL/SDFGI "off, rejected"),
  `lighting_quality.gd:64` (`SSAO_HIGH := false`, referenced nowhere), `settings.gd:373` ("ambient occlusion is out of the game"),
  `atmosphere.gd:58` (sets ssao false on every settings change; calm_ao turns it back on the next frame). PROBLEMS.md:606 notes the
  cost is not measured; the conflict with the decisions and with the grade is new here.
- **Why it matters:** 3-6 ms on Luke's own preset for detail the grade deletes; a frame-time swing of that size at every fight start
  and end; a first-use pipeline (pre-pass variant) when it first eases in, on the complaint Luke ranks first (hitches).
- **Fix (S):** remove calm_ao from LightDirector (or ship it behind an explicit "Ambient Occlusion" option, default off) until a
  Mac A/B prices it. Do VIS-1 first: if the shade is no longer crushed, contact_ao's blob decals may be enough.

### VIS-4 (major) No shadow of any kind past 44 m: the far field is flat-lit, and cloud shadows live in a 44 m bubble
- **What the player sees:** beyond ~44 m (28 m on Performance) nothing shades anything: woods, rocks and houses are lit evenly on
  their moon side, so distance reads as a flat plane. In `hearth/h1_h.png` the ground's mean luminance is 15.4 / 17.1 / 16.2 / 16.6
  from the foreground to ~300 m (my samples): no value change with depth, only a hue shift (blue channel 27 -> 44).
- **Evidence:** `core/world/light_policy.gd:258` MOON_FAR [22, 28, 44] with fade over the last fifth (PROBLEMS.md:385); cloud
  shadows are a shadow-only quad drawn into the same map, "within the moon's shadow reach" (`core/world/night_air.gd:9-11`,
  `cloud_shadow.gdshader:3-6`), with ~120 m cells (`cloud_shadow.gdshader:10`) inside a 44 m disc: the player sees the land round
  him dim and brighten as one, with a ring where it stops, not shadows sweeping over far hills (the RDR2 effect the code cites).
  V4 (PROBLEMS.md:29) covers the trees' reach; the far-field and cloud consequences are not listed.
- **Fix (M-L, ~0 ms per frame):** bake a far shadow mask once per moon move (the moon course changes direction slowly): march the
  terrain height grid (`RealmLand`) and the flora's crown placement toward `moon_dir_w` into a 2-4 m/texel texture over the Realm,
  sample it in the ground and foliage shaders past MOON_FAR (crossfade in the last 10 m). Evaluate the cloud noise analytically in
  the same shaders at every distance instead of through the shadow map. Do not widen MOON_FAR (it was cut for cost, 14 Nov).

### VIS-5 (major) Dither everywhere, nothing temporal to resolve it, and a sharpen that amplifies it
- **What the player sees:** salt-and-pepper speckle on shaded faces and screen-door crowns. Pixel noise (std of pixel minus 3x3 mean,
  flat regions): crystal face 14.9 on a mean of 30 (`ground/crystals_hi_g.png` 1150-1300 x 300-450); kit ruin 15.4 on a mean of 15
  (`hearth/h1_h.png` 1150-1250 x 650-750); smooth terrain in the same still 2.2. A whole tree crown at mid distance drawn as a 50 %
  checker (`r3/mb_south_g.png`, crop `/tmp/audit/crops/mbs_tree.png`).
- **Evidence:** AA is Off by default (`autoload/settings.gd:44`); with AA off the code sets sharpen 1.85 (`core/world/zone.gd:368,380`),
  so the 1.15 in `grade_material.tres:7` never reaches the screen; FSR 1 upscales 960 -> 1080 rows with its own sharpening
  (`zone.gd:399-400`). Dither sources: moon penumbra at filter "very low" (`light_policy.gd:255`, angular 0.42,
  `atmosphere.gd:181`); FADE_SELF on ~8k ranged meshes (`core/world/fade_guard.gd:26`); the near-camera leaf fade
  (`realm_foliage.gdshader:38`); cloud edges (`cloud_shadow.gdshader:11`); grain 0.014. The finer crown fade was half-built:
  `crown_fade_end` exists in `realm_foliage.gdshader:52,189` but no builder sets it (grep: only `fade_end` at
  `core/world/realm/flora_emit.gd:460`), so crowns still use the engine's coarse screen door (`docs/r39/light_backlog.md` item 11).
  Known parts: PROBLEMS.md:27 (V2), :638-640 (near ferns). New: it is on every shaded surface, measured, and the half-built fix.
- **Why it matters:** the soft moon shadow costs 0.6-0.8 ms at 4x pixels (`docs/r39/fps_pass.md`, attribution table) and renders
  as noise. AAA nights rely on a temporal resolve for exactly these effects.
- **Fix (S-M):** offer FSR 2.2 (`Viewport.SCALING_3D_MODE_FSR2`) at the same 960-row cap as the Balanced/Cinematic default (temporal
  AA and upscale in one pass; the cap is binding, this keeps it); sharpen 0.5 with it. Set `crown_fade_end` per crown MultiMesh as
  light_backlog.md spells out. If Luke keeps AA off, make the moon shadow hard at Balanced (angular 0): it saves 0.6-0.8 ms and the
  noise.

### VIS-6 (major) Distance has no value structure: the fog is the colour of the land
- **What the player sees:** ridges and woods at 60 m and 300 m have the same value (VIS-4 numbers); only the mountains against the
  lit horizon band separate (`hearth/h1_h.png` rows 262-280: 41/255 against land 15-17).
- **Evidence:** depth fog colour is dark navy at energy 0.74 (`atmosphere.gd:88-89`), so fog adds no lift. Past 50 m the volumetric
  fog's last slice "veils all land past volumetric_fog_length alike" (the code's own note, `atmosphere.gd:115-117`): a flat veil, no
  gradient. Depth fog reaches only about 0.9 x ((420 - 30) / 970)^0.48 = 0.55-0.58 at the 420 m far plane (my arithmetic from
  `atmosphere.gd:95-98` and `core/world/far_detail.gd:17`; the range depends on whether the engine eases the ramp), so the comment
  there, "the fog has swallowed the world by then", does not hold. Two fogs overlap from 30 to 50 m.
- **Fix (S):** fog light a step lighter and less saturated than moonlit ground (fog_light_energy 0.74 -> ~1.1, colour toward
  (0.32, 0.38, 0.52)); depth curve 0.48 -> 0.8 with end 520 so the fog is ~0.85 at the far plane. Ridges then stack lighter with
  distance (the classic night aerial perspective).

### VIS-7 (major) The ground's jewel patches: the rainbow band's cause, and camouflage everywhere else
- **What the player sees:** an oil-slick band (violet, emerald, teal, amber) across the downs (`r3/mb_north_g.png`, crop
  `/tmp/audit/crops/mb_rainbow.png`), and on open ground a cow-hide of chalk white, rust and magenta blotches (`r3/mb_south_g.png`).
- **Evidence (new; PROBLEMS.md:587 says "nothing in the code is a rainbow"):** `world/realm/realm_ground.gdshaderinc:482-494`: an
  ordered palette of eight colours is indexed by a continuous noise value (`sel_p` in 0..7, neighbours blended over 0.3-0.7). Where
  the low-frequency noise (`* 0.014`, ~70 m) runs as a gradient, the ground walks the palette in order. The order in the crop,
  violet -> emerald -> teal -> amber, is PATCH[5] -> [4] -> [3] -> [2]. Strength 0.65 (`:62`).
- **Fix (S):** choose the patch per hashed cell (a cellular/Voronoi id over `wq`), crossfade only at cell borders, so two
  neighbours are never palette neighbours by construction; patch_strength 0.65 -> 0.4 on chalk and downs.

### VIS-8 (minor) Settings that are mislabelled, hidden or dead
- "Screen Reflections" (tooltip "wet stone and lava", `ui/settings_menu.gd:234`) sets only the engine SSR (`atmosphere.gd:252`). The
  water's own screen-space reflection follows the tier (`core/world/realm/water_flow.gd:54`), so on Balanced the water reflects with
  the box unticked and nothing turns it off. Its cost: "about the water's own cost again" (`lighting_quality.gd:36`), unmeasured on a
  GPU (PROBLEMS.md:531).
- "Quality Preset" says "Cinematic turns on reflections and a heavier blur" (`settings_menu.gd:190`); the tier actually drives ~30
  rows (froxel grid, SSAO/SSIL, moon atlas, terrain shader and parallax, water SSR, bounces, panes, flare...).
- "Custom" keeps a hidden tier: `_custom()` (`settings_menu.gd:641-646`) leaves `quality_preset` at its last value and
  `LightingQuality.tier()` (`lighting_quality.gd:121`) keeps reading it. Cinematic with one box changed shows "Custom" and still runs
  every High row.
- "Shadows" has no hint (`settings_menu.gd:215`); the moon atlas follows the tier, not this option (`light_policy.gd:316`).
- Dead rows: `LightingQuality.WX_LENS` (0 / 0.5 / 1) is read nowhere; `weather_fx.gd:64` has its own `LENS_ON` (Medium gets all of
  it). `SSAO_HIGH` dead (VIS-3). `light_policy.gd:253` MOON_ATLAS [1024 x3] is used only when shadows are off.
- Stale comments that will mislead the next agent: `atmosphere.gd:8-13` (froxels "stay 24 x 12", SSIL "off"), `:178-179` (moon fog
  "Medium 0.30, High 0.34"; the table is 0.9 / 1.5, `lighting_quality.gd:58`).
- **Fix (S):** one tooltip per preset listing what it switches; bind the water variant to `ssr_enabled` or relabel the box
  "Reflections (water and wet stone)"; make Custom pick its tier from a visible "Lighting Quality" option; delete the dead rows.

### VIS-9 (minor) One place lit like day
- `ground/crystals_hi_g.png` and `crystals_hi2_g.png` (the Crystal Crust, salt pans): mean luminance 66-74, median 61-66, against
  medians of 2-27 elsewhere; 3-5x the Realm's level, pale lilac with moire on the faces (crop `cry_moire.png`, VIS-5's noise).
  Cause not traced (the crust's albedo, `realm_pois_east_marches.gd:745-762`, or the analytic salt in the ground shader). Fix (S):
  cap the crystals' albedo to the land's range; let their light come from a glint, not the whole face.

### VIS-10 (minor) Constellation stars are 12-pixel soft squares
- Crop `/tmp/audit/crops/mb_stars.png` from `r3/mb_north_g.png`: the bright constellation stars are squares with square halos.
  The constellations are a 512 x 256 equirect (`core/world/night_life/sky_life.gd:166-169`) sampled per pixel
  (`vortex.gdshader:221-222`): ~0.7 deg a texel, ~12 px at 1600 wide. Fix (S): draw the ~40 constellation stars analytically (a
  uniform array of directions through `sky_star_layer`'s round body, `world/sky/sky_stars.gdshaderinc`), keep the texture for the
  faint lines only, or raise it to 4096 x 2048.

### VIS-11 (minor) Three moon flares stacked
- The sky shader's corona, streak, cross and ghost (`vortex.gdshader:192-219`); the SkyFlare halo quad 24 m from the camera that
  pulses 16 % (`world/sky_flare.gdshader:19-21`, built by `atmosphere.gd:935-953`); and the lens flare post (halo, starburst, four
  ghosts, streak: `world/post/lens_flare.gdshader:3-8`). Two of them breathe or move independently. Fix (S): keep the sky's crisp
  disc and the lens flare; delete SkyFlare.

### VIS-12 (minor) Expensive features with little visible return (the code's own numbers)
- SSIL/SSAO on High: VIS-3. Soft moon penumbra 0.6-0.8 ms at 4x pixels that renders as dither: VIS-5.
- Froxel grid 96 x 64 with the blur off on High (`lighting_quality.gd:89,93`): about 2.25x Godot's default froxel count, against
  0.23-0.35 ms measured at 24 x 12 (fps_pass.md attribution, 20 Nov). Never measured: lighting.md "Performance" says the A/B tours
  "price nothing". Its payoff (shafts) appears only looking toward the moon; none show in the three wood stills (`wood/*.png`).
- Pane area lights 0 / 2 / 4 (`core/world/pane_glow.gd:10`): first measured at "+3..6 levels of 255" and the gain doubled; unmeasured
  cost (Godot 4.7's new AreaLight3D).
- Fix: price these three in one `perf_tour --attrib` on the Mac before anything else is added.

### VIS-13 (polish) Smaller things seen
- Low-tier window streak on the Drowned Tower's water is an opaque orange ribbon with no ripple break-up
  (`w3/water_tower_lo2_g.png`, bottom centre). Break it with the water's ripple noise in alpha.
- Strong red/blue fringes on stars and bright points (`/tmp/audit/crops/h1_star.png`, 3-4 px). `chroma` is 0.0008
  (`grade_material.tres:35`), under a pixel at the screen edge by the formula (`grade.gdshader:61-64`), so the fringe is not that
  term alone; not traced (the sky's star tint, `sky_stars.gdshaderinc:67`, or the sharpen).
- Combat VFX cores and sparks are `fog_disabled` (`core/vfx/real/real_core.gdshader:2`, `real_spark.gdshader:2`): in mist a far hit
  flash is as bright as a near one. Fog them by distance (multiply by `1 - fog` read from depth) or accept it.
- Three vignettes can stack: the grade's (0.34), the weather post's (`weather_fx.gd:19`), the gloom fringe. Check together.
- Engine errors "BUG, indexing did not unpair geometries from light" in 52 of 61 capture logs in /tmp/real (664 in a typical run:
  2 during the post-build pass, the rest at quit, e.g. `/tmp/real/run_g10.log:329-341`). Cause not traced.

## 3. Settings table

Presets are three, not four: Performance / Balanced / Cinematic = LightingQuality Low / Medium / High (`settings.gd:15,375-379`).
Costs are the code's or docs' own numbers; "4x px" = measured at 2x2 the pixels (fps_pass.md), "unmeasured" = no number anywhere.

| Option | What it changes (code) | Works? | Cost |
|---|---|---|---|
| Quality Preset | 7 fields (`settings.gd:375-379`) and the tier for ~30 LightingQuality, StreamingQuality, ReactiveQuality rows | yes; tooltip undersells, Custom hides the tier (VIS-8) | sum of rows below |
| Render Scale (Auto / 50-100 %) | Auto caps 960 rows (810 at detail 0, `settings.gd:369-370`); FSR 1 below 1:1 (`zone.gd:399`) | yes | binding cap; half the pixels ~2.5 of ~7 ms (`settings.gd:367-368`) |
| Shadows Off / Low / High | moon on/off; reach 28 / 44 m; 1 map vs 2 splits; lantern, fire and hero spot shadows High only (`light_policy.gd:160-185,258,285-289`) | yes; no hint | moon shadow 1.3-1.6 ms at 4x px, 0.6-0.8 of it the soft search |
| Anti-Aliasing | FXAA / SMAA / TAA / MSAA 2x, 4x; halves sharpen (`zone.gd:372-380`) | yes; default Off | not priced; no FSR 2 option (VIS-5) |
| Volumetric Fog | froxel fog, canopy haze, fire haze (`atmosphere.gd:67-69`, `lighting_quality.gd:155-168`) | yes | 0.23-0.35 ms at 24 x 12, 4x px; 48 x 32 and 96 x 64 unmeasured |
| Glow | env.glow (`atmosphere.gd:59`); budget locked | yes | 0.65-0.8 ms at 4x px |
| Living Night | sky life, region grade, moths, windows, mist (`night_life.gd:18`) | yes | not priced in one number |
| Colour Grade | hides the grade layer, and with it the gloom fringe and hurt bite (`zone.gd:240`) | yes | 0.40 ms at 4x px |
| Screen Reflections | engine SSR, 32 steps (`atmosphere.gd:252-260`); not the water (VIS-8) | partly | unmeasured (PROBLEMS.md:377) |
| Motion Blur | camera-only reprojection quad (`core/vfx/motion_blur.gd`) | yes | ~1.3 ms at 4x px while moving (`motion_blur.gd:10-11`) |
| Full-Res Output | 1080p output base vs native (`settings.gd:22`) | yes | "much slower" (menu text) |
| (no control) World detail 0/1/2 | LOD threshold 4 / 1.6 / 1 px, light budget 14 / 24 / 36, undergrowth, soft moon off at 0, height cap | preset only | leaf cards are the largest GPU cost: 1.8-3.6 ms at 4x px |
| (tier) Froxel grid | 24x12 / 48x32 / 96x64, blur off at High | yes | unmeasured above 24 x 12 |
| (tier) Moon atlas | 1024 / 1024 / 2048 | yes | +0.22-0.31 ms (`light_policy.gd:252`) |
| (tier) SSAO + SSIL out of fights | High only (`calm_ao.gd`) | yes | SSIL +2.8-5.6 ms, SSAO 0.6 ms, + depth pre-pass on Mac (VIS-3) |
| (tier) Terrain | 2 / 3 / 4 layers, parallax at High (`lighting_quality.gd:101-107`) | yes | budget +0.8 ms High, parallax ~0.2 ms; A/B invalid (busy machine) |
| (tier) Water SSR | off / 12 steps / 20 + 4 refine (`water_flow.gd:54`) | yes | ~the water's own cost again (software bench) |
| (tier) Bounce, contact, panes, flare, cloud shadows | 0/2/4; 2/12/24; 0/2/4; off/halo/full; off/on/on | yes | ~0.15, ~0.08, unmeasured, ~0.05, ~0.05 ms (expected, `lighting_quality.gd:16-29`) |

## 4. What is good

- One policy table for every light (`light_policy.gd:25-45`), one tier table with a cost and a "without it" line per row
  (`lighting_quality.gd:10-56`), a light budget that fades instead of popping (`light_director.gd:10-13`), phased ticks.
- The brazier on cobbles (`hearth/h4_h.png`): a warm pool with real reach, cobbles with relief, the cool sky behind. The grade's warm
  protection works (`grade.gdshader:80-98`): fires never go blue.
- Highlights are disciplined: clipped pixels (any channel >= 250) are under 0.6 % in every still; the glow budget holds.
- The sky: a crisp phased moon, layered tinted stars, an aurora, a lit horizon band the mountains read against (`hearth/h1_h.png`).
- Water: flow maps, shore foam, caustics; the fen pond's teal shallows over a dark body read well (`/tmp/out/water_reflections.png`).
- The terrain library (22 CC0 photoscans, height-blended) and the 27-28 Nov bug hunts (white fog veil, additive cards in fog) were
  real, measured fixes.

## 5. What a AAA night has that this lacks (concretely)

1. Shade that is dark but never clipped: you can read form inside a shadow (VIS-1). 2. Several hues at night: green grass, brown wood,
grey stone under a cool key, blue kept for shade and sky (VIS-2). 3. Shadows and cloud shadows across the whole vista, not a 44 m
bubble (VIS-4). 4. Distance that gets lighter and lower in contrast layer by layer (VIS-6). 5. A temporal resolve so foliage, soft
shadows and fades are stable (VIS-5). 6. The moon's specular: a glint path on water, sheen on wet stone and grass; here dry ground
keeps a fifth of its moon lobe (terrain_surfaces.md round 2) and no moon path shows in the water stills (`w3/water_lake_g.png`).

## 6. Not checked

- Anything in motion (shimmer, crawl, flicker, pop): stills only. Combat VFX, telegraphs and hit flashes at night: no combat stills
  in the folders. Interiors and the 24 weather kinds: read, not seen.
- GPU costs on Luke's Mac of the 96 x 64 froxels, SSAO/SSIL, water SSR, pane lights, engine SSR: nobody has measured them.
- Whether SSAO forces the depth pre-pass in 4.7.2: taken from DECISIONS.md:45, not read in the engine. Whether MetalFX temporal is
  exposed in 4.7.2 (an option on the Mac besides FSR 2).
- The cause of the crystal field's brightness, the star fringes, and the light-pairing engine errors.
- The tier each still was taken at (only `_lo2` is marked). Godot was not run, by the brief.

---

# Line-by-line pass (second pass, 30 Nov)

Same rules as the first pass: read-only, Godot not run, every claim from a line I read. Findings are numbered LL-n and appended as
each file is read. Severity in brackets. The coverage table is at the end of this section.

## A. Cross-file checks (script: every `uniform` in every shader against every setter in .gd/.tres/.tscn, and the project's shader globals)

- LL-1 [minor] Three shaders in world/ are referenced by nothing (no path or uid in any .gd/.tscn/.tres outside zz/):
  `world/water.gdshader` (100 lines), `world/zones/foliage.gdshader` (111), `world/vfx/rune_circle.gdshader` (51). They ship in the
  pack and are compiled by `zz/shader_check`. Delete them (or move under zz/ if a probe needs one).
- LL-2 [minor] Uniforms declared and never used in their own shader body (or by any includer):
  `world/water.gdshader:10,15,16,22,23,25` (`depth_distance`, `normal_map_a/b`, `refract_strength`, `depth_texture`, `screen_tex`:
  the file is dead anyway, LL-1); `core/weather/weather_post.gdshader:12` `clock`; `core/weather/weather_lens.gdshader:15` `px`;
  `core/world/realm/wonders/star_crater/crater_shaders.gd:16` `glow_h` (inline shader); `core/life/wildlife/surge_sky.gdshader:17`
  `col_rift`; `core/npc/dwarf.gdshader:23-24` `skin_relief`, `hair_relief`. Any code writing them writes nothing.
- Checked and clean: every `set_instance_shader_parameter` name has an `instance uniform`; every `global_shader_parameter_set`
  literal is in project.godot [shader_globals]; every global the shaders declare is in project.godot. (The setters my script flagged
  in `cover_sim.gd:631-641`, `trample_sim.gd:102-103`, `cloth_body.gd:422-423` are array uniforms, e.g.
  `core/weather/cover_sim.gdshader:26-28`: false positives.) The `sky_*` globals are set through a built name
  (`core/world/night_life/sky_life.gd:153`, `StringName("sky_" + nm)`), so no literal search finds their writer: a rename of one
  of them breaks silently. `cover_*` and `trample_tex` are set through `RdMirror` by name (`trample_sim.gd:108`).

## B. Post and sky (world/post, world/sky, world/sky_flare, world/zones/ascension/environment.tres)

- LL-3 [minor] `world/zones/ascension/environment.tres` (the night's Environment, `world/main.tscn:4,407`) disagrees with the code
  that overwrites it on nearly every value: glow_intensity 0.85 / bloom 0.05 (tres:32-33) against the binding 0.62 / 0.06
  (`core/world/atmosphere.gd:142-143`); exposure 0.84 (tres:30) vs 1.0 (`atmosphere.gd:132`); ambient energy 0.34 (tres:28) vs
  0.11 (`:82`); volumetric density 0.032, length 40, sky affect 0.48, ambient inject 0.6 (tres:43-50) vs 0.011, 50, 0.15, 0.06
  (`:80-81,115-119`); vortex detail_scale 11 (tres:14) vs shader default 9. Every frame drawn before `Atmosphere.apply` (and every
  tool or test that loads the tres without it: tools/anim_sheet.gd, fx_bench.gd, walk_video.gd, zz/atmos_studio.gd) renders with
  a glow 37 % over the locked budget. Make the tres hold the code's values (one source), or have Atmosphere be the only author.
- LL-4 [polish] `world/post/lens_flare.gdshader:62-71`: the 12-tap moon occlusion depends only on `moon_uv`, yet it runs in every
  covered pixel; the wide halo term (`:40`, radius 0.3) keeps `m` above the discard (`:58-61`) over roughly half a screen height
  round the moon, so ~12 depth reads a pixel over that disc. Compute the visibility once (a 1-pixel pass, or a ray from script into
  a uniform, as `night_air.gd` already sets `gain`).
- LL-5 [polish] `world/sky/vortex.gdshader:177-190`: the Milky Way dust (two value noises), the band and the cirrus (one more noise)
  are low-frequency and run in the FULL-resolution pass on every sky pixel; they could move to the half-resolution pass
  (`AT_HALF_RES_PASS`, `:160`) beside the vortex and the veils, leaving only the stars, moon disc and ranges at full resolution
  (the sky costs 0.46-0.56 ms at 4x pixels, fps_pass.md). `:184` adds `col_rift * dust * 0.02` without the `above` /
  `HALF_RES_COLOR.a` mask the other terms carry, so it shows through the cloud deck and below the horizon.
- LL-6 [polish] precision: `world/sky/sky_vistas.gdshaderinc:12` hashes with `fract(sin(n * 127.1) * 43758.5453)`; in the veils
  `ru` reaches ~5,500 (`:93`, with `s` up to ~320 from `:75` when `dh.y` nears 0.02), so `sin` runs at arguments near 7e5 where fp32
  steps are ~0.06 rad: the hash degrades into visible patterns low on the southern sky. Use the integer hash already in
  `sky_stars.gdshaderinc:8-12`.
- LL-7 [polish] `world/sky/vortex.gdshader:22`: the comment says "the zone's environment.tres sets its own" intensity; it sets the
  same 0.2 (tres:17). `vortex.gdshader:2` `use_half_res_pass` with `Atmosphere._swirl_vortex` (`atmosphere.gd:922-923`)
  INCREMENTAL radiance at 256: fine, noted.
- Grade (`world/post/grade.gdshader`, read in full in the first pass) line notes, beyond VIS-1/VIS-5:
  - LL-8 [polish] `grade.gdshader:4-5,8,17-20,25,29-31` defaults (sharpen 1.85, hue_pull 0.28, mid_tint (0.22, 0.36, 1.0),
    split 0.22, saturation 1.55, black_crush 0.055, vignette 0.42, grain 0.038, chroma 0.0018) all differ from the material
    (`grade_material.tres`), and `core/world/night_life/region_grade.gd:28-30,48-54` falls back to the shader's values when a
    read fails. Harmless while the material loads; three sets of numbers for one grade (shader, material, `zone.gd:368`) is how
    VIS-5's dead 1.15 happened.
  - LL-9 [minor] `grade.gdshader:3` samples the screen with `filter_nearest`, and the chromatic offset `dir * chroma` (`:62-63`) is
    under a pixel everywhere (0.0008 x 0.7 x 1600 = 0.9 px at the corner): with nearest filtering it snaps to 0 or 1 pixel, so
    the "mild aberration" is a 1-pixel hard red/blue split in the outer ring of the screen and nothing in the middle. Either drop
    it or use a linear sampler.
  - LL-10 [polish] `grade.gdshader:75-117`: full RGB->HSV->RGB per pixel, plus a second HSV->RGB for the pull (`:122`), plus five
    smoothstep masks: on the 0.40 ms the grade costs at 4x pixels. The warm/teal/violet masks could share one hue evaluation.
  - LL-11 [polish] `grade.gdshader:174` seeds the grain from `TIME`, which the engine wraps every hour by default
    (rendering/limits/time/time_rollover_secs, not set in project.godot): harmless for grain; every TIME-driven animation in the
    world shaders (flames, flares, water) jumps once an hour at the wrap. Not seen; by the engine setting's default.
- LL-12 [polish] `world/sky_flare.gdshader:21` animates with `TIME` (a 16 % pulse at 1.35 rad/s) while the sky runs on its own
  `sky_time` (`zone.gd:165`, ticks since start): two clocks for one moon. (Its removal is VIS-11.)

## C. Zone render setup, LightDirector, NightAir, calm AO (read in full: light_director.gd, night_air.gd, calm_ao.gd; zone.gd in full)

- LL-13 [minor] `core/world/zone.gd:15,178` say the eye's exposure is "never above 1" / "Clamped to 1.0: the night never
  brightens itself"; the code caps it at 1.15 (`zone.gd:202,205`). Comment contradicts code (the weather's whiteout uses the
  headroom, so the code is the intent).
- LL-14 [minor] `zone.gd:195` resets the eye timer with `_eye_t = 0.25`, the pattern the binding rule forbids (umbral-donts
  "Periodic ticks": start with `TickPhase.first`, reset with `TickPhase.next`); `Interiors.at` runs on that tick.
- LL-15 [polish] `zone.gd:199-201` and `light_director.gd:449-452` look for NightAir / Moon with a whole-tree `find_child` (110k
  nodes after the build, PROBLEMS.md F2c): NightAir up to ten times, the Moon once a second for as long as it is missing. Hand the
  references over (LightDirector creates NightAir, `light_director.gd:100`; Zone owns `$Moon`, `zone.gd:10`).
- LL-16 [minor] `zone.gd:213-216` ships a hotkey (`render_scale` action) that cycles QUICK_SCALES [auto, 1.0, 0.85, 0.7, 0.5];
  1.0 is "native rows" (`zone.gd:390`), so one key press takes a 1440p screen to 1440 internal rows. `zone.gd:390` cites Luke
  allowing it (25 Nov) while umbral-donts lists "Internal height cap 960" and "1440 internal height" as do-not-undo: the two
  binding sources disagree; Luke should say which wins. (Not a recommendation to widen.)
- LL-17 [minor] `zone.gd:292-298`: `refresh_lights()` caches the zone's lights once (`finish_zone_setup`, `:58`), and
  `LightPolicy.apply_all` uses that cache on every settings change (`light_policy.gd:192-195`). The ~477 Realm lights added later
  (log line "ATMOS realm lights 477", `/tmp/real/run_g10.log:326`) never get the policy again when Shadows or the preset changes
  in play; today none of them casts (same log line: "shadows kept 0"), so it bites only when one does.
- LL-18 [minor] `light_director.gd:122`: a camp or hearth fire's fog energy is set once from the tier when the light is governed;
  a preset change in play leaves every governed fire at the old tier's FIRE_HAZE (`lighting_quality.gd:79`). Same for the fire
  shadow's light_size (`light_director.gd:289`), set when a fire becomes the caster.
- LL-19 [minor] Cost notes disagree about one shadow: `light_director.gd:197` "one map, ~0.1 ms"; `lighting_quality.gd:28`
  FIRE_SHADOW_SIZE "~0.03 ms"; `docs/r39/fps_pass.md` (Not done) measured "two shadow hemispheres: 128 draws, 186k triangles at
  the spawn"; `light_policy.gd:167-170` says a lit brazier never casts ("two full scene renders") while LightDirector makes the
  nearest one cast (`light_director.gd:208,227`). One cost line, one policy line.
- LL-20 [polish] `light_director.gd:285` forces the fire's omni to dual-paraboloid (cheaper, but it bends straight edges near the
  seam on low-poly kit walls, the Godot docs' own caveat); with one caster at a time, a cube map's cost may be affordable: A/B it.
- LL-21 [polish] `light_director.gd:409,435`: the bounce sits 0.4 m under the flame, "from the ground below the flame" says the
  comment; a brazier's flame is a metre or more up, so the bounce is mid-air, not ground. `:435-438` write the slot's position
  every frame for a source that does not move.
- LL-22 [minor] `core/world/night_air.gd:280`: the cloud quad rides at `at.y + CLOUD_UP` (camera height + 58 m). The pattern is
  fixed in world x/z (`cloud_shadow.gdshader:30-34`), but its shadow on the ground is that pattern projected along the moon: when
  the camera climbs or drops, the cloud shadows slide over the ground by about the height change / tan(46 deg), i.e. one metre per
  metre climbed. "it never swims" (`:279`) holds only for level movement. Put the quad at a fixed world height.
- LL-23 [minor] dead branch: `night_air.gd:303-306,338-345` (the "not published" path) never runs: `WxState.light` is a Dictionary
  from the first frame (`core/weather/wx_state.gd:67`), as the comment at `night_air.gd:293` itself says. With it, `CLOUD_SPEED`
  2.2 m/s (`:39`, "a clear night's clouds drift") is dead: the clear night drifts at the contract's 1.5 (`wx_state.gd:61`), and
  `CLOUD_CLEAR` 0.18 (`:38`) is overridden by the contract's 0.2. Delete the branch and the two constants or make them the
  contract's values.
- LL-24 [polish] `night_air.gd:7` says the forest count uses "every TreeBody shape"; the code counts TreeBody and FloraBody
  (`:155`), as the 25 Nov look-dev found. `:243-245` write gain, level and tint to the flare material every frame.
- LL-25 [minor] `calm_ao.gd:52-67`: the SSAO/SSIL quality knobs (radius, power, detail, horizon, light affect, IL radius 4 m,
  sharpness, normal rejection) are written once on the shared Environment the first time it is found and never restored; with
  `atmosphere.gd:58` turning SSAO off on every settings apply and `calm_ao.gd:45-47` turning it on again a frame later, two writers
  own one flag (VIS-3).

## D. Distance: terrain_tiles.gd, fade_guard.gd, far_detail.gd, streaming_quality.gd (all read in full)

- LL-26 [minor] `core/world/realm/terrain_tiles.gd:197-219`: the 2 m tile and its 4 m twin cross over a 30 m band (`FAR_BAND`,
  `:27`) with BOTH dithering (FADE_SELF on each, `:200,216`), and the twin's surface is not the tile's (odd vertices sag; a 3 m
  skirt, `:28,257-283`). Inside the band neither may draw a pixel: the magenta strips PROBLEMS.md:575-584 measured. A geomorph (the
  2 m tile's odd vertices eased onto the 4 m plane in the vertex shader by distance, one mesh, no dither) removes the band and the
  skirt. M.
- LL-27 [polish] `terrain_tiles.gd:3` says the Realm is "740 x 548 m", `:15` says 569 x 427 cells (1138 x 854 m at 2 m) and
  `core/world/streaming_quality.gd:3` says 1110 x 822 m; AGENTS.md and PROBLEMS.md P1 say 740 x 548. `:190` copies `lod_bias`
  to the near tile but `:204-219` not to the twin (no LODs on either today). `far_detail.gd:5` still says "terrain is one whole mesh".
- LL-28 [minor] `core/world/fade_guard.gd:182-192`: `_rk` (the tier's RANGE_K) is a static cached on first use and never reset, so
  a preset change keeps the first tier's range push for every mesh fixed afterwards for the life of the PROCESS (a new night
  loaded through Travel keeps it too). PROBLEMS.md:384 says distances follow "at the next load": for FadeGuard they follow only
  after a restart. Reset `_rk` on `Settings.changed`.
- LL-29 [minor] `fade_guard.gd:16-17` RANGE_K 1.5 and FAR_CAP 400 are the old Medium values; the code uses
  `StreamingQuality.range_k()` / `far_cap()` (`:135-140`), but `core/world/realm/camp_dress.gd:132` still reads
  `FadeGuard.FAR_CAP` (400) where Low's cap is 340 (`streaming_quality.gd:31`): camp flames draw 60 m past everything else on Low.
  `far_detail.gd:18-21` FAR_TREE_END / FAR_CARD_END / CANOPY_BEGIN are referenced nowhere (grep): dead duplicates of
  StreamingQuality's rows.
- LL-30 [polish] `far_detail.gd:17` and `streaming_quality.gd:20` both say the fog "has swallowed the world" at 420 m; it is about
  55-58 % there (VIS-6).
- LL-31 [polish] `far_detail.gd:248-254` bakes the canopy shell's light into vertex colour ("the tops catch the moon"), teal-green
  (0.03, 0.05, 0.05) -> (0.15, 0.24, 0.21): a fixed key that ignores the moon's bearing and the weather's key, and one more teal
  (VIS-2). `core/world/canopy_shell.gdshader:28-33` adds two 3D value noises a pixel (16 hashes) at 150-420 m, where a 0.6 m noise
  wavelength is 2-4 pixels: it sparkles in motion. Fade the fine octave out with distance.

## E. Light that the game reads vs light that is drawn (autoload/light_grid.gd read in full; brazier.gd lines 1-20, 175-215)

- LL-32 [minor] The visible pool of a lit brazier is 40 % wider than its sanctuary. The braziers in `world/main.tscn` author
  `omni_range = 11.0` (e.g. `main.tscn:557,601,645,689,733`) and register an 11 m LightGrid zone (`core/world/brazier.gd:6,196,272`);
  the policy then widens every beacon's range x1.4 (`core/world/light_policy.gd:26`, raised from 1.3 in the 24 Nov AAA pass), so
  the warm light reaches 15.4 m while safety ends at 11 m. `brazier.gd:186-188,206-207` ("the pool equals the sanctuary",
  `_pool_range = light_radius / 1.4`) only runs after the Hearthfire upgrade calls `set_reach`. Pillar 3 ("the world teaches")
  says the light's edge should be the rule's edge. Fix (S): apply `_pool_range()` at `_ready` too.
- `autoload/light_grid.gd` itself: clean. The binning, the epoch de-duplication and the registration-order guarantee match the
  header; `repel` (`:178-191`) guards a zero distance. `_gather` sorts on every query (`:126`), a small cost the header measured.

## F. Ground (world/realm/realm_ground.gdshaderinc, 697 lines, and its three tier wrappers: read in full)

- LL-33 [minor] Derivatives in divergent flow, against the file's own rule. `:304-306` take `dFdx/dFdy` once "in uniform flow"
  because "a texture() inside the per-layer branches would take its derivatives in non-uniform flow", and the layer fetches use
  `textureGrad`. The triplanar rock (`:527-557`) then calls plain `texture()` inside `if (flat_k < 0.999)` and the three
  `if (bw.* > 0.01)` branches. Where those conditions differ inside one 2x2 pixel quad (the rim of every cliff, the axis where a
  triplanar weight crosses 0.01) the mip level is undefined: speckled seams along cliff edges. Use the same `textureGrad` with
  `dFdx(wpos.zy) * csc` etc. taken before the branch.
- LL-34 [minor] Hard switches at a moving distance. `:532-534` and `:561-565`: past `fz > 0.5` (`fz = smoothstep(90, 150, cdist)`,
  `:175`, i.e. 120 m from the camera) the triplanar weights snap to one axis and the "pale ledges and dark crevice streaks"
  (`sin(wpos.y * 0.45 ...)`) switch on. A cliff therefore changes texture and gains horizontal stripes on a ring 120 m from the
  player that moves as he walks. The striped far hills in `/tmp/real/r3/fm_front_g.png` (right third) look like this term. Blend both
  by `fz` instead of the `if`.
- LL-35 [minor] Local lights are 2.8x stronger on the ground than on anything else. `light()` multiplies every positional light's
  diffuse by `lamp_gain` 2.8 and undoes 75 % of the cool `tint` (`:70-71,679-681`); walls, props, foliage and characters use the
  engine's lighting at 1x. A brazier's pool on the cobbles and the same brazier on the wall beside it disagree by 2.8x, and the
  bounce, pane and lantern lights inherit the gain on the ground only. That is why pools "read" while walls and people near fires
  stay dark (r39 F-5, VIS-2). Better: lift the warm local lights in LightPolicy for everything and take the ground's gain to ~1.2.
- LL-36 [polish] AO applied three times on the ground: the layers' AO darkens the albedo itself by up to 50 % (`cavity` 0.5,
  `:60,609`), is output as `AO` at 0.85 (`:625`) and reaches direct light at 35 % (`AO_LIGHT_AFFECT`, `:626`).
- LL-37 [polish] One more cool push (VIS-2): the ground's albedo is multiplied by `tint` (0.86, 0.9, 1.0) (`:46,618`) before the grade
  pulls it blue again; and two saturation boosts stack (ground vibrance 1.65 `:47,617`, then the grade's 1.38 and jewel 0.45).
- LL-38 [polish] per-pixel work that could be per-vertex (the land is a 2 m grid; these are 20-40 m wavelengths): the salt-pan warp
  (four `sin`, `:199`), the patch warp `wq` (two value noises at 0.027/m, `:180`), the map warp (two at 0.11/m, `:184`), the tiling
  warp (two at 0.045/m, `:302`), `pA` and `pC` (`:215,217`). Eight value noises and four sines a pixel on every ground pixel could
  be varyings.
- LL-39 [polish] dead and debug code in the shipped ground: with `GROUND_COVER` defined in all three wrappers
  (`realm_ground*.gdshader:6`), the ground's own rain and frost blocks are `if (false)` (`:583-606`); `dbg_skip` loops 22 compares a
  pixel (`:279-281`) and `dbg_view` (`:655-658`) ship in every tier. Put them under `#ifdef`.
- LL-40 [polish] `:219-221` claims "Every index below is a constant ... a dynamically indexed local array spills"; the selection loop
  (`:288-298`) and `NRM_MEAN[L]` / `NRM_MEAN[CL]` (`:371,381,542`) index the 22-entry arrays with runtime values. `:458,663` drive the
  scorch pulse and frost glitter with `TIME` (the hourly wrap jump, LL-11).

## G. Water (world/realm/realm_water.gdshaderinc 477 lines and both wrappers: read in full)

- LL-41 [minor] The two custom `light()` functions disagree on albedo: the water multiplies its diffuse by `ALBEDO`
  (`realm_water.gdshaderinc:465`), the ground does not (`realm_ground.gdshaderinc:682`). Godot 4 multiplies `DIFFUSE_LIGHT` by the
  albedo after `light()` (engine behaviour as I know it; not read in the 4.7.2 source here), so the water's diffuse is albedo
  squared: with a body albedo of ~0.01-0.05 (`:23-24,371-375`) a fire lights the water body at 1-5 % of what it should, and foam
  (albedo `fcol * 0.5`, `:420`) at about half. Check one against the engine and make the other match.
- LL-42 [minor] Light that is not earned (Pillar 2): the water's sky mirror (`night_sky()`, `:193-201`, emitted at `:381`) and its
  "moonlit" foam (`EMISSION += fcol * foam * 0.30`, `:437`) are fixed emission. Nothing scales them by the moon's key, the eclipse,
  cloud cover or the weather (no `sky_dim`, `sky_cloud_cover` or `Reg.light_key` reaches this shader), so under an eclipse storm or a
  black overcast the pools still mirror a clear night and the foam still glows moonlit. Feed one global (the moon key x (1 - cloud))
  into both.
- LL-43 [polish] `:28` "vortex_dir = the sky material's vortex_dir" (0, 0.35, -1); the night's sky material is (0, 1.2, -1)
  (`world/zones/ascension/environment.tres:11`): the vortex's glow and glint path in the water (`:196-199`) sit ~30 deg lower than
  the vortex in the sky. `sky_zenith`, `sky_horizon` and `vortex_tint` (`:25-27`) are hand copies of the sky's colours with no link.
- LL-44 [polish] stale header: `:12-13` "No SSR, no extra texture reads" (the WATER_SSR variant reads the screen, `:211`); `:36-37`
  "the player's 82 m far plane" (it is 420 m, `far_detail.gd:17`).
- LL-45 [polish] SSR march (`:217-270`): geometric steps from 0.35 m to 90 m (`:219`; 12 steps on Medium is a x1.59 stride, ~10 m
  per step at 20-40 m) with a hit tolerance of 1.6 strides (`:244`): thin things (posts, trunks) are stepped over and a surface far
  behind a near object can be taken as the hit. Expect smeared or wrong reflections at mid range; not seen in the stills (the
  water review stills show only dark shapes, PROBLEMS.md:527-536).
- LL-46 [polish] every animation runs on `TIME` (`:281`): the hourly wrap jumps all water phases at once (LL-11).

## H. Flora (realm_foliage 254, flora_leaf 198, flora_grass 207, flora_bark 126, flora_lod.gdshaderinc 26: read in full)

- LL-47 [minor] Two tree systems lit two ways, side by side in the same woods: the procedural cards (`realm_foliage.gdshader:2`
  `specular_disabled`, a fixed blue fresnel emission `:239`, backlight 0.5) and the Blender trees (`flora_leaf.gdshader:2` default
  GGX with `SPECULAR = 0.32` `:191`, normal maps `:192`, AO reaching direct light at 0.6 `:189`, the same blue emission `:197`).
  Under the moon the Blender crowns take a highlight and the card crowns cannot. Pick one model (the Blender one) for both.
- LL-48 [minor] `flora_grass.gdshader:15` says the cover is "read per vertex"; the fragment reads it again per pixel
  (`cover_at(wpos)`, `:175-176`, texture fetches inside `cover_at`), while `flora_leaf` and `flora_bark` pass it down as four
  varyings (`flora_leaf.gdshader:58-61,116-120`). Grass is the densest overdraw in the game (fps_pass.md: undergrowth +1.0-1.8 ms at
  4x pixels). Also `:94` reads the cover for every vertex before the collapse test (collapsed plants still pay it), and `:154`
  `bool clear` is never used.
- LL-49 [polish] Implicit-derivative fetches after `discard` (undefined by the GLSL/SPIR-V rules once a lane of the 2x2 quad is
  killed; whether it shows depends on the GPU): `flora_leaf.gdshader:124-127` (the LOD dither discard, then `texture()` and
  `dFdx`), `:149-152,192`; `flora_grass.gdshader:155-158,202`; `flora_bark.gdshader:69-81`. In the LOD hand-over bands half the
  pixels are discarded by design, so mip selection there is at the driver's mercy. Fetch first, discard after (as
  `realm_foliage.gdshader:165-188` does).
- LL-50 [polish] Atlas layout hard-coded as UV rectangles in the shader: willow/moss strands (`realm_foliage.gdshader:175`), the
  shrub cells (`:219`), the birch cell (`:232`), the hanging moss cell (`flora_leaf.gdshader:139-140`). Regenerating the atlas
  (`tools/gen_realm_foliage.gd`) silently re-targets these value fixes to other plants. Carry the class in a vertex attribute.
- LL-51 [polish] precision: per-plant hashes are `fract(sin(dot(org.xz, (12.9898, 78.233))) * 43758.5453)` and
  `sin(dot(o, (41.37, 289.11)))` on world positions (`realm_foliage.gdshader:89,121`, `flora_leaf.gdshader:67,97`,
  `flora_grass.gdshader:64,96`, `flora_bark.gdshader:50`). With the Realm ~1100 m across, the argument reaches ~1.6e5, where fp32
  `sin` steps are ~0.016 rad: the plant-to-plant hue lean and the thinning order lose their randomness toward the Realm's edges.
  The Hoskins hash already in the ground shader (`realm_ground.gdshaderinc:117-121`) avoids it.
- LL-52 [polish] the dither fades in the flora are fixed screen patterns (interleaved gradient noise on `FRAGCOORD`, no frame
  index: `realm_foliage.gdshader:184,191`, `flora_leaf.gdshader:176`, `flora_grass.gdshader:188`, `flora_bark.gdshader:75`,
  `flora_lod.gdshaderinc:20`). With TAA they would still not resolve (the pattern does not move); add a per-frame offset if
  VIS-5's temporal AA is adopted.
- Good, noted: `flora_lod.gdshaderinc:16-25` hands LODs over with complementary dither (never a pixel twice, never one empty), the
  right design, unlike the engine's FADE_SELF pairs (LL-26).

## I. Rock (rock_kit.gdshader 142, rock_baked.gdshader 175: read in full)

- LL-53 [minor] `core/world/realm/rock_kit.gdshader:101-109` fetches the moss albedo twice and the moss normal three times on every
  pixel whatever `moss_amount` is, and the detail normal (`:96`) at every distance; `rock_baked.gdshader` gates both (`:135`
  `if (moss_amount > 0.0)`, `:111-115` near-only detail). rock_kit's 23+ fetches a pixel (r39 TA3) are partly this. Copy the two
  gates.
- LL-54 [polish] `rock_baked.gdshader:117,128,130`: seven 3D value noises (56 hashes) a pixel on every rock at every distance; the
  finest lichen octave (`wpos * 15.0`, a 6.7 cm wavelength) is below a pixel past ~15 m and sparkles in motion. Fade it by
  `length(VERTEX)` as `:111` already does for the detail normal.
- LL-55 [polish] `rock_kit.gdshader:54` builds its world normal with `MODEL_MATRIX` (wrong under a non-uniform instance scale);
  `rock_baked.gdshader:53` uses `MODEL_NORMAL_MATRIX`. RockKit bakes its own stretch into the vertices (`rock_kit.gd:400-407`, with
  inverse-transpose normals), so this bites only meshes placed with a non-uniform node scale.
- LL-56 [polish] contact shade reaches direct light by a different share in every material: `AO_LIGHT_AFFECT` 0.15 rock_baked
  (`:167`), 0.4 rock_kit (`:121`), 0.35 ground (`realm_ground.gdshaderinc:626`) and bark (`flora_bark.gdshader:117`), 0.5 grass
  (`flora_grass.gdshader:199`), 0.6 leaves (`flora_leaf.gdshader:189`). A rock at a trunk's foot and the ground between them darken
  differently in the moon. `rock_kit.gdshader:22` tints the stone blue (0.55, 0.6, 0.72) x 1.6 (one more cool push, VIS-2).

## J. Landmarks, vistas and wonders (read in full: landmark_glow, unkindled_glow, rift/plume, landmarks/{moon_beam, window_streak, fall_sheet, fall_foam}, vistas/{beacon_flame, beacon_smoke, valley_mist, fall_spray, veil_fall}, well_waterfall, sleeper_body, sky_chain/far_links, upward_falls/rise, ward_veil, canopy_haze, canopy_shell, cloud_shadow)

- LL-57 [minor] The far landmarks are drawn outside the fog and at a constant angular size, so they never recede: `landmark_glow`
  (`fog_disabled` `:5`, a fixed 0.011 rad on screen at any distance `:17,38`), `beacon_flame` (`fog_disabled` `:7`; it GROWS up to
  3.2x with distance `:34`, its halo brightens with distance `:48`), `upward_falls/rise` (`fog_disabled` `:2`; wider x1.9 and
  2.4x more opaque far off `:36,86`), `unkindled_glow` (`:4`). `beacon_flame.gdshader:3-4` says it "dims with the depth fog by
  hand"; the code dims it by at most 20 % at 380 m (`:66`), while the fog is ~55 % there (VIS-6). Wayfinding wants them visible;
  depth wants them placed. Multiply their alpha by about half the depth-fog factor (the same 30 m / curve 0.48 ramp) so a beacon at
  80 m and one at 400 m stop looking equally near.
- LL-58 [minor] Set once, never followed: `rift/plume.gdshader:18,84` lights the smoke from a `moon_dir` the builder writes once
  at build (`core/world/realm/rift/plume.gd:32,43`), while the moon course moves the moon through the night
  (`core/world/night_life/moon_course.gd:152` updates only the sky). Its default (0.5, 0.72, -0.5) points north-east; the moon's
  bearing is 135 deg (`atmosphere.gd:158`, z = +0.49). Use the `moon_dir_w` global the characters read (`char_look.gdshaderinc:113`).
  Likewise `vistas/beacon_smoke.gdshader:9` leans every column along a fixed per-place `wind` (`realm_pois_deep_south.gd:297`,
  `realm_pois_east_reach.gd:184`) while the grass and trees lean with the weather's wind globals.
- LL-59 [minor] Three waterfalls, three lighting models: `landmarks/fall_sheet.gdshader:2` unshaded (its white water emits ~0.67-0.78
  at any moon, eclipse included: the brightest thing in `/tmp/real/r3/fm_front_g.png`), `vistas/veil_fall.gdshader:7,48` lit plus
  0.3 self-glow, `well_waterfall.gdshader:2,42` lit plus 0.12. Pick the lit-plus-small-glow model for all three.
- LL-60 [minor] `sky_chain/far_links.gdshader:41` writes `ALPHA` (for the fade above 150 m), which makes the whole material
  transparent: every link, also the ones below 150 m at alpha 1, draws in the sorted transparent pass and casts no moon shadow.
  `:39-40` rim emission `sky_tint * rim * 2.2` reaches 1.36 in blue at the silhouette, over the locked 1.15 HDR threshold: the
  chain's edges bloom (the bright violet chain in `/tmp/real/r3/mb_south_g.png`). Use an alpha-hash / dither fade or a second
  material for the high links, and cap the rim under 1.15. `:24` inverts the model matrix per vertex.
- LL-61 [polish] fixed-colour, unlit layers that ignore the moon, the weather and the eclipse (Pillar 2): `vistas/valley_mist`
  (`:10,58`), `vistas/fall_spray` (`:7,42`), `landmarks/fall_foam` (`:2`), `canopy_shell` lit but its moon baked (LL-31). Feed the
  moon key (as for LL-42).
- Clean: `moon_beam`, `window_streak`, `ward_veil` fade in alpha through `additive_fog.gdshaderinc` (the 27 Nov fix holds);
  `valley_mist.gdshader:54-55` and `fall_spray.gdshader:41` soften against depth correctly; `sleeper_body` is sound
  (`:75` builds its normal through `MODEL_MATRIX`, uniform scale only).

## K. Props and lava (w2_surface 69, w2_glow 44, w2_glass 42, w2_cloth 63, world/zones/lava.gdshader 220, lava_look.gdshaderinc 23, world/brazier_flame.gdshader 47: read in full)

- LL-62 [minor, a real bug] `core/world/props_w2/w2_surface.gdshader:67-68`: the "sky fill" for "faces the moon misses" (the
  header, `:9-10`) shades by a hard-coded moon direction (0.35, 0.7, -0.4). The night's moon is at bearing 135 deg, i.e. toward
  (0.49, 0.72, +0.49) (`core/world/atmosphere.gd:157-158,172-174`): the z sign is flipped, so the fill lands on the SOUTH faces the
  moon already lights and is weakest on the north faces in moon shade. Every wave-2 model draws with this (Weirford's houses, the
  lanterns, the chests, the Salt Ship, the Chain Span; `:1-2`). Read `moon_dir_w` instead (it also follows the moon's course).
  The fill is EMISSION (`:68`, `w2_cloth.gdshader:62`), so it ignores shadows, the eclipse and the weather (Pillar 2, as LL-42).
- LL-63 [polish] `w2_glow.gdshader:31,35` and `w2_glass.gdshader:21-22,33` seed each lamp's flicker with
  `fract(sin(dot(floor(w_org * 3.0), ...)) * 43758.5453)` on world positions (the LL-51 precision issue: neighbouring lamps far
  from the origin can share a phase, the "row of lanterns never pulses together" promise at `w2_glow.gdshader:4` weakens with
  distance from the origin). `w2_cloth.gdshader:41` and `world/brazier_flame.gdshader:29` invert the model matrix per vertex.
- LL-64 [polish] `world/zones/lava.gdshader:145` moves the whole plate field by `flow_rate * noise_scale * TIME` (178 noise units
  an hour): at the engine's hourly TIME wrap (LL-11) the lake's crust jumps in one frame. `lava.gdshader:216-219` ships a debug
  view branch. Otherwise the file is careful (no divergent derivatives: `:203`; fwidth-softened cracks `:164,170`).
- LL-65 [polish] `world/main.tscn:5,420` still gives `Zone/Terrain` the old `art/materials/terrain.tres` (world/zones/terrain.gdshader)
  and a baked mesh; RealmLand builds the real ground with `realm_ground.tres` (`core/world/realm/realm_land.gd:52,716`). Whether the
  old node is replaced before its first frame was not traced; if it is drawn once, the old shader's pipeline is compiled for
  nothing.

## L. Small world shaders (world/flare 29, world/sky_flare 27, world/wisp 30, world/fire_frame 49, signature_pool 62: read in full; pattern scan over all 135 shaders)

- LL-66 [minor, a real bug] Two depth tests written for the old depth direction. Godot 4.3+ stores depth reversed (near 1, far 0,
  the sky 0), as this project's newer shaders say (`world/post/lens_flare.gdshader:62`, `vistas/valley_mist.gdshader:54`,
  `realm_water.gdshaderinc:236`). `world/sky_flare.gdshader:22-24` keeps the moon's halo where `scene_d - FRAGCOORD.z > 0`, i.e.
  where the scene is NEARER than the quad (which the depth test has already removed); against the sky (0) or the far land the
  difference is negative and `a *= edge` is 0. The SkyFlare (`atmosphere.gd:935-953`, a script moving it every frame,
  `world/sky_flare.gd:13-21`) draws nothing at all. So VIS-11's "three moon flares" is two plus a dead one: delete it.
  `world/flare.gdshader:24-26` has the same inverted test with a floor (`mix(0.15, 1.0, edge)`): the magic bolt's, the spit orb's
  and the staff piece's starbursts (`core/player/magic_bolt.gd`, `core/enemy/spit_orb.gd`, `core/items/staff_piece.gd`) draw at
  15 % except where they cut into a surface.
- LL-67 [minor] `world/flare.gdshader:27` and `world/sky_flare.gdshader:25` write only `EMISSION` in an `unshaded` material, leaving
  `ALBEDO` at its default white: the project found this exact fault in the brazier flame ("only EMISSION was written, so ALBEDO stayed
  its default white and every lit brazier showed a soft white sheet", `world/brazier_flame.gdshader:5-6`). The bolt's cyan
  (`flare.gdshader:5`) and a spit orb's colour therefore reach the screen as white (plus their colour, depending on how the
  engine treats emission in unshaded mode; not checked in engine source). Write `ALBEDO = color.rgb * a` as `wisp.gdshader:27` does. The wanderer's staff orb has the same shape (`core/player/orb_flare.gdshader:2,43-44`: unshaded, EMISSION and ALPHA only; used by `core/player/wanderer_staff.gd`), so its idle/cast colours may reach the screen as white too.
- Checked and clean: every other additive card fades in ALPHA (`fire_frame.gdshader:47-48`, `wisp.gdshader:27-29`,
  `signature_pool.gdshader:55-61`, `brazier_flame.gdshader:45-46`), so the 27 Nov fog fix holds for them without the include.
  Materials that write ALPHA without a blend mode (whole material transparent): `sky_chain/far_links` (LL-60),
  `life/wildlife/ghost.gdshader`, `world/vfx/shock_distort.gdshader` (both meant to be transparent), the water and the sky (by design).

## M. VFX and screen overlays (core/vfx/danger_zone.gdshader 161, additive_fog.gdshaderinc 13, core/weather/weather_post.gdshader 115: read in full; weather_lens.gdshader header)

- LL-68 [minor, a real bug] The weather's screen tint is multiplied by its alpha twice. `core/weather/weather_post.gdshader:74-75`
  builds `col.rgb = tint.rgb * tint.a * (0.35 + v)` and `col.a = tint.a * 0.5 + v * 0.55`, then outputs them through `blend_mix`
  (`:2`), which multiplies by alpha again. A blood-red tint at `tint.a` 0.25 adds about 1 % red and darkens the frame by 12 %: the
  "ash brown, blood red, void violet" (`:6`) read as a slight darkening, not a colour. The frost block (`:107-110`) composites
  straight (non-premultiplied) colour onto that premultiplied one. Write `col.rgb = tint.rgb` and let the alpha carry the amount.
  The same overlay adds a second, black vignette (`:73-75`) on top of the grade's (`grade.gdshader:156`) and the gloom fringe.
- LL-69 [minor] Reduce Flashes does not reach the telegraph's own flicker: `core/vfx/danger_zone.gdshader:131` pulses the last 12 %
  of every windup at `sin(TIME * 40.0)` (6.4 Hz, over deck-sized zones on the big bosses) with no uniform to scale it, while
  `Access.flash()` scales the lights and cores (`core/vfx/vfx.gd:467,699`, `core/vfx/real/real_host.gd:343,433,516`). 6.4 Hz is over
  the 3 Hz that photosensitivity guidance asks to avoid for large areas. Add a `flash_k` uniform fed from `Access.flash()`.
- LL-70 [polish] `core/world/lighting_quality.gd:49` says the weather lens is "an alpha-only overlay: no screen copy";
  `core/weather/weather_lens.gdshader:11` reads `hint_screen_texture` with `filter_linear_mipmap` (a screen copy plus a mip chain
  each frame), as `core/weather/weather_fx.gd:61` itself says. The cost row is wrong.
- `danger_zone.gdshader` otherwise: sound. Mix blending so overlaps deepen instead of whitening (`:3-4`), its own depth test with a
  1.4 m see-through allowance (`:35,133-138`), safe pools cut out with a pale contour (`:91-104`), the deck-sized hatch (`:121-129`).

## N. VFX scripts and the LightDirector (core/vfx/vfx.gd lines 455-549 read; the other VFX scripts scanned, see coverage)

- LL-71 [minor] Settings the governor overwrites. Every flash light is tagged `light_class = "player_orb"` (`core/vfx/vfx.gd:514`)
  with `light_volumetric_fog_energy = 0.6` (`:513`); LightDirector governs it the next frame (`light_director.gd:103-118`), and
  because it has no distance fade, `LightPolicy.apply_fade` runs and sets a player_orb's fog energy to 0 (`light_policy.gd:89-92`).
  The 0.6 never shows: hit flashes light no air. Tagging every enemy hit "player_orb" also exempts them from the budget and from any
  distance fade (`light_director.gd:115-116`, `light_policy.gd:89-90`). Same for shot lights: `Vfx.carry` sets fog 0.0 for a dim
  shot / 0.3 (`vfx.gd:543`) and class "glimmer" (`:544`); apply_fade then sets 0.28 and a 16 m fade (`light_policy.gd:134-138`).
- LL-72 [minor] `vfx.gd:534-535` says a carried shot light "is never culled"; "glimmer" is in the LightDirector's BUDGETED list
  (`light_director.gd:35`) at priority 1.2 (`:36-37`, among the first cut), so in a lamp-lit town an enemy shot that is not under
  an ENEMY-group node (`light_director.gd:125,135-141`) can fly dark. Give shot lights `ld_gov` (as the bounce and pane pools do,
  `light_director.gd:321`, `pane_glow.gd:39`) or exempt the class.

## O. Character rims (core/vfx/char_look.gdshaderinc lines 85-177 read; callers checked by grep)

- LL-73 [minor] Three rim models for the people of one night. The moon-directional rim the 24 Nov plan describes
  (`docs/world_aaa/lighting.md` item 6) is `cl_moon_side()` (`core/vfx/char_look.gdshaderinc:113-120`), and only the wanderer's robe
  calls it (`core/player/robe_skin.gdshader:276`, gain 0.30). The villagers and folk (`core/npc/dwarf.gdshader:120`, set to 0.35
  outdoors by `core/npc/dwarf_look.gd:37`) get a fixed cool fresnel EMISSION that ignores where the moon is (lit from any side,
  in shadow too). The foes and bosses moved to the engine's lit `RIM` (`core/enemy/boss_pbr.gdshader:78-81`) plus a kind-coloured
  `cl_accent` fresnel. `cl_moon_rim()` (`char_look.gdshaderinc:94-98`) is called by nothing. Put the villagers on `cl_moon_side`
  (or the lit RIM) so a figure's edge comes from the moon's side, as the wanderer's does, and delete `cl_moon_rim`.
  (Correction to my own first reading: an earlier grep cut at 12 lines hid the robe's call; checked again in full.)

## P. What this pass adds, in order of weight

1. LL-62 [minor bug]: every wave-2 model's fake fill uses a moon pointing the wrong way (z flipped), and it is emission.
2. LL-66 / LL-67 [minor bugs]: two flares test depth the pre-4.3 way: the moon's SkyFlare draws nothing; the bolt and spit-orb
   starbursts draw at 15 %, and both (plus the staff orb) leave ALBEDO white in an unshaded material.
3. LL-68 [minor bug]: the weather's screen tint is multiplied by its alpha twice; weather colours read as darkening.
4. LL-35 / LL-41 / LL-47 / LL-56 / LL-73: the materials disagree about light: the ground takes local lights at 2.8x, the water at
   albedo squared, two tree systems use two models, contact AO reaches direct light at six different shares, and the people of one
   night have three rim models (only the wanderer's follows the moon).
5. LL-32: a brazier's visible pool is 40 % wider than its sanctuary (the AAA pass widened the light, not the rule).
6. LL-33 / LL-34 / LL-26: derivative misuse at cliff edges, a texture-and-stripes switch on a ring 120 m from the player, and the
   land's double-dither hand-over band.
7. LL-28 / LL-18 / LL-58 / LL-17: things set once from the tier or the moon and never followed (range push, fire haze, the plume's
   moon, the cached light list).
8. LL-69: Reduce Flashes does not reach the 6.4 Hz telegraph pulse. LL-71/72: the light governor silently overrides the VFX
   lights' fog settings and can cut an enemy shot's light.
9. LL-1 / LL-2 / LL-23 / LL-29 / LL-39: dead shaders, dead uniforms, dead branches and dead constants to delete.

## Q. Coverage table

Not every file was read line by line. 67 of 214 files in the slice were read in full, 15 in part, and 132 were covered only by the
scripted cross-checks (section A: uniforms and globals; section L: render modes, ALPHA/ALBEDO, depth tests; the lights and particles
grep in section N). The ones not read in full are mostly character, weather, wildlife and audio files that other seats own, and the
inline shaders in large builder scripts. Their "verdict" below says only what the scan showed; it is not a clean bill.

| File | Lines | Read in full | Verdict |
|---|---|---|---|
| `core/world/atmosphere.gd` | 954 | yes | VIS-1..6 sources; stale header (LL-8 area), cull by name; two fogs overlap (VIS-6) |
| `core/world/light_director.gd` | 466 | yes | LL-15,18,19,20,21; budget/fade design sound |
| `core/world/light_policy.gd` | 390 | yes | LL-17,19,32; MOON_ATLAS dup (LL-29 note); beacon x1.4 vs sanctuary |
| `core/world/lighting_quality.gd` | 221 | yes | LL-70; SSAO_HIGH dead, WX_LENS dead (VIS-8); costs mostly expected, not measured |
| `core/world/calm_ao.gd` | 73 | yes | VIS-3, LL-25: SSAO+SSIL on High against two decisions |
| `core/world/night_air.gd` | 440 | yes | LL-22 clouds slide with height, LL-23 dead branch, LL-24 |
| `core/world/zone.gd` | 401 | yes | LL-13,14,15,16,17; sharpen 1.85 overrides tres (VIS-5) |
| `autoload/settings.gd` | 408 | yes | VIS-8: Custom keeps hidden tier; presets tooltip; graphics part read in full |
| `autoload/light_grid.gd` | 193 | yes | clean (LL-32 is the brazier side) |
| `core/world/realm/terrain_tiles.gd` | 317 | yes | LL-26 dither crossover, LL-27 stale sizes |
| `core/world/fade_guard.gd` | 192 | yes | LL-28 static range_k never reset, LL-29 dead consts |
| `core/world/far_detail.gd` | 429 | yes | LL-29,30,31 |
| `core/world/streaming_quality.gd` | 62 | yes | LL-27,30 (comments) |
| `core/world/pane_glow.gd` | 131 | partial | lines 1-40 (header, pool build) |
| `core/world/brazier.gd` | 335 | partial | lines 1-20, 175-215 (LL-32) |
| `world/post/grade_material.tres` | 40 | yes | VIS-1,2; sharpen 1.15 dead (VIS-5) |
| `world/zones/ascension/environment.tres` | 50 | yes | LL-3: glow 0.85 etc. disagree with code |
| `world/sky_flare.gd` | 21 | yes | LL-66: moves a quad that draws nothing |
| `world/main.tscn` | 785 | partial | grep: environment, terrain node, brazier ranges (LL-3,32,65) |
| `core/enemy/beast_rig.gd` | 373 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/boss_pbr.gdshader` | 86 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/boss_tile.gdshader` | 122 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/clip_rig.gd` | 836 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/flesh.gdshader` | 96 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/grunt_pbr.gdshader` | 5 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/grunt_pbr_2s.gdshader` | 8 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/health_bar.gdshader` | 61 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/sac_membrane.gdshader` | 38 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/villager_boss_rig.gd` | 449 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/enemy/weak_glow.gdshader` | 17 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/items/loot_beam.gdshader` | 20 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/life/encounters/encounter_hud.gd` | 319 | no | life/wildlife shader: pattern scan only |
| `core/life/secrets/beam.gd` | 146 | no | life/wildlife shader: pattern scan only |
| `core/life/secrets/kit.gd` | 949 | no | life/wildlife shader: pattern scan only |
| `core/life/village/lamp_glass.gdshader` | 18 | no | life/wildlife shader: pattern scan only |
| `core/life/village/lamp_halo.gdshader` | 25 | no | life/wildlife shader: pattern scan only |
| `core/life/wayfarers/wayfarer_lamp.gdshader` | 41 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/bolt.gdshader` | 21 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/creature.gdshader` | 76 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/eyeshine.gdshader` | 53 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/firefly.gdshader` | 48 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/ghost.gdshader` | 38 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/marsh_light.gdshader` | 51 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/meteor.gdshader` | 83 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/orbit.gdshader` | 74 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/ripple.gdshader` | 51 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/sky_flash.gdshader` | 22 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/storm_veil.gdshader` | 30 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/surge_sky.gdshader` | 59 | no | life/wildlife shader: pattern scan only |
| `core/life/wildlife/track.gdshader` | 72 | no | life/wildlife shader: pattern scan only |
| `core/npc/dwarf.gdshader` | 139 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/player/arcane_robe.gdshader` | 46 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/player/orb_flare.gdshader` | 45 | partial | output lines (LL-67) |
| `core/player/robe_skin.gdshader` | 277 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/player/robe_wave.gdshader` | 176 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/player/void_face.gdshader` | 28 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/player/wanderer_cloth.gdshader` | 69 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/player/wanderer_gear.gdshader` | 73 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/player/wanderer_orb.gdshader` | 40 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/player/wanderer_snow.gdshader` | 44 | no | character shader/rig: pattern scan only (uniform, ALBEDO, depth tests); another seat |
| `core/skills/well_heart.gdshader` | 22 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/vfx/danger_zone.gdshader` | 161 | yes | LL-69 6.4 Hz pulse unscaled; otherwise sound |
| `core/vfx/motion_blur.gd` | 147 | partial | lines 1-60 (first pass); camera-only blur, sound |
| `core/vfx/real/real_core.gdshader` | 38 | partial | lines 1-12 + output lines (fog_disabled, LL-57 family) |
| `core/vfx/real/real_chunk.gdshader` (was real_debris.gdshader, renamed 9 Dec) | 29 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_haze.gdshader` | 39 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_motion.gdshader` | 148 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_shock.gdshader` | 41 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_smoke.gdshader` | 82 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_spark.gdshader` | 57 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/spike.gdshader` | 21 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/weather/cover_copy.gdshader` | 9 | no | weather shader: pattern scan only; weather seat |
| `core/weather/cover_master.gdshader` | 131 | no | weather shader: pattern scan only; weather seat |
| `core/weather/cover_probe.gdshader` | 20 | no | weather shader: pattern scan only; weather seat |
| `core/weather/cover_sim.gdshader` | 201 | no | weather shader: pattern scan only; weather seat |
| `core/weather/tree_bark.gdshader` | 63 | no | weather shader: pattern scan only; weather seat |
| `core/weather/weather_air.gdshader` | 314 | no | weather shader: pattern scan only; weather seat |
| `core/weather/weather_bolt.gdshader` | 42 | no | weather shader: pattern scan only; weather seat |
| `core/weather/weather_fog.gdshader` | 56 | no | weather shader: pattern scan only; weather seat |
| `core/weather/weather_funnel.gdshader` | 96 | no | weather shader: pattern scan only; weather seat |
| `core/weather/weather_ghost.gdshader` | 55 | no | weather shader: pattern scan only; weather seat |
| `core/weather/weather_lens.gdshader` | 86 | partial | header + uniforms (LL-70) |
| `core/weather/weather_mote.gdshader` | 31 | no | weather shader: pattern scan only; weather seat |
| `core/weather/weather_mote_add.gdshader` | 27 | no | weather shader: pattern scan only; weather seat |
| `core/weather/weather_post.gdshader` | 115 | yes | LL-68 tint alpha twice; LL-2 unused clock |
| `core/weather/weather_sky.gdshader` | 117 | no | weather shader: pattern scan only; weather seat |
| `core/weather/weather_wisp.gdshader` | 37 | no | weather shader: pattern scan only; weather seat |
| `core/world/canopy_haze.gdshader` | 37 | yes | clean; 2 3D noises a froxel |
| `core/world/canopy_shell.gdshader` | 36 | yes | LL-31 far noise sparkle |
| `core/world/cloud_shadow.gdshader` | 42 | yes | VIS-4, LL-22; dithered edges (VIS-5) |
| `core/world/fire_plume.gd` | 93 | no | script with an inline shader: pattern scan only |
| `core/world/lava_works.gd` | 552 | no | script with an inline shader: pattern scan only |
| `core/world/night_life/signature_card.gdshader` | 67 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/world/night_life/signature_pool.gdshader` | 62 | partial | output lines only (fade in alpha: clean) |
| `core/world/props_w2/w2_cloth.gdshader` | 63 | yes | LL-62,63 |
| `core/world/props_w2/w2_glass.gdshader` | 42 | yes | LL-63 |
| `core/world/props_w2/w2_glow.gdshader` | 44 | yes | LL-63 |
| `core/world/props_w2/w2_surface.gdshader` | 69 | yes | LL-62 fill from a flipped moon |
| `core/world/reactive/footprint.gdshader` | 219 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/world/reactive/puff.gdshader` | 59 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/world/reactive/trample_sim.gdshader` | 58 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/world/realm/casting_pits.gd` | 140 | no | script with an inline shader: pattern scan only |
| `core/world/realm/flora/flora_bark.gdshader` | 126 | yes | LL-49,51 |
| `core/world/realm/flora/flora_grass.gdshader` | 207 | yes | LL-48,49,51 |
| `core/world/realm/flora/flora_leaf.gdshader` | 198 | yes | LL-47,49,51,52 |
| `core/world/realm/flora/realm_foliage.gdshader` | 254 | yes | VIS-2 rim, LL-47,50,51,52; crown_fade_end unset (VIS-5) |
| `core/world/realm/landmark_glow.gdshader` | 54 | yes | LL-57 unfogged, constant size |
| `core/world/realm/landmarks/fall_foam.gdshader` | 42 | yes | LL-61 unlit |
| `core/world/realm/landmarks/fall_sheet.gdshader` | 59 | yes | LL-59 unshaded water |
| `core/world/realm/landmarks/moon_beam.gdshader` | 36 | yes | clean (additive_fog) |
| `core/world/realm/landmarks/window_streak.gdshader` | 29 | yes | clean; Low-only card (VIS-13) |
| `core/world/realm/lore/inscription.gd` | 131 | no | script with an inline shader: pattern scan only |
| `core/world/realm/lore/lore_assets.gd` | 892 | no | script with an inline shader: pattern scan only |
| `core/world/realm/oak_hollow_glow.gd` | 97 | no | script with an inline shader: pattern scan only |
| `core/world/realm/realm_pois_east_marches.gd` | 956 | no | script with an inline shader: pattern scan only |
| `core/world/realm/rift/features.gd` | 548 | no | script with an inline shader: pattern scan only |
| `core/world/realm/rift/plume.gdshader` | 98 | yes | LL-58 stale moon_dir |
| `core/world/realm/rock_baked.gdshader` | 175 | yes | LL-54,56 |
| `core/world/realm/rock_kit.gdshader` | 142 | yes | LL-53,55,56 |
| `core/world/realm/unkindled_glow.gdshader` | 24 | yes | LL-57 |
| `core/world/realm/vistas/beacon_flame.gdshader` | 69 | yes | LL-57 grows with distance, unfogged |
| `core/world/realm/vistas/beacon_smoke.gdshader` | 49 | yes | LL-58 fixed wind |
| `core/world/realm/vistas/fall_spray.gdshader` | 44 | yes | LL-61 |
| `core/world/realm/vistas/valley_mist.gdshader` | 60 | yes | LL-61; depth softening correct |
| `core/world/realm/vistas/veil_fall.gdshader` | 49 | yes | LL-59 |
| `core/world/realm/well_waterfall.gdshader` | 43 | yes | LL-59 |
| `core/world/realm/wonders/r39/sleeper_body.gdshader` | 77 | yes | clean |
| `core/world/realm/wonders/sky_chain/cloth.gdshader` | 26 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/world/realm/wonders/sky_chain/far_links.gdshader` | 42 | yes | LL-60 transparent + rim over 1.15 |
| `core/world/realm/wonders/star_crater/crater_shaders.gd` | 314 | no | script with an inline shader: pattern scan only |
| `core/world/realm/wonders/upward_falls/flow.gdshader` | 59 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/world/realm/wonders/upward_falls/pool.gdshader` | 50 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/world/realm/wonders/upward_falls/rise.gdshader` | 89 | yes | LL-57 |
| `core/world/ward_veil.gdshader` | 26 | yes | clean (additive_fog) |
| `world/areas/ossuary/candle_flame.gdshader` | 48 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/areas/ossuary/candle_halo.gdshader` | 39 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/areas/ossuary/oss_glow.gdshader` | 9 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/areas/ossuary/oss_glow.gdshaderinc` | 40 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/areas/ossuary/oss_glow_one.gdshader` | 5 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/brazier_flame.gdshader` | 47 | yes | clean (fade in alpha); per-vertex inverse |
| `world/cap.gdshader` | 49 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/fire_frame.gdshader` | 49 | partial | output lines only (fade in alpha: clean) |
| `world/flare.gdshader` | 29 | yes | LL-66 inverted depth test (15 %), LL-67 white ALBEDO |
| `world/portal_glass.gdshader` | 54 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/post/grade.gdshader` | 177 | yes | VIS-1, LL-8..11 |
| `world/post/lens_flare.gdshader` | 73 | yes | LL-4; reverse-z test correct |
| `world/realm/realm_ground.gdshader` | 7 | yes | wrapper; GROUND_COVER on (LL-39) |
| `world/realm/realm_ground.gdshaderinc` | 697 | yes | VIS-7, LL-33..40 |
| `world/realm/realm_ground_low.gdshader` | 6 | yes | wrapper (LL-39) |
| `world/realm/realm_ground_medium.gdshader` | 6 | yes | wrapper (LL-39) |
| `world/realm/realm_water.gdshader` | 6 | yes | wrapper (Low) |
| `world/realm/realm_water.gdshaderinc` | 477 | yes | LL-41..46 |
| `world/realm/realm_water_ssr.gdshader` | 6 | yes | wrapper (Medium/High); VIS-8 not on the SSR box |
| `world/sky/sky_stars.gdshaderinc` | 71 | yes | clean (integer hash, round stars) |
| `world/sky/sky_vistas.gdshaderinc` | 109 | yes | LL-6 sin-hash precision |
| `world/sky/vortex.gdshader` | 237 | yes | LL-5,7; VIS-10 constellation texture |
| `world/sky_flare.gdshader` | 27 | yes | LL-66 inverted depth test: draws nothing; LL-67 no ALBEDO |
| `world/vfx/aoe_disc.gdshader` | 60 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/energy_fx.gdshader` | 92 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/flame_column.gdshader` | 31 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/heat_distort.gdshader` | 23 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/rift_tear.gdshader` | 45 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/ring_wave.gdshader` | 30 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/rune_circle.gdshader` | 51 | partial | unreferenced (LL-1) |
| `world/vfx/shade_bone.gdshader` | 52 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/shade_cloth.gdshader` | 76 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/shade_glow.gdshader` | 18 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/shell.gdshader` | 41 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/shock_distort.gdshader` | 18 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/vfx/target_ring.gdshader` | 31 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/water.gdshader` | 100 | partial | unreferenced (LL-1); uniforms scanned (LL-2) |
| `world/wisp.gdshader` | 30 | partial | output lines only (fade in alpha: clean) |
| `world/zones/foliage.gdshader` | 111 | partial | unreferenced (LL-1) |
| `world/zones/heat_haze.gdshader` | 34 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `world/zones/lava.gdshader` | 220 | yes | LL-64; careful otherwise |
| `world/zones/lava_look.gdshaderinc` | 23 | yes | clean (one lava look) |
| `world/zones/terrain.gdshader` | 91 | no | pattern scan only (render mode, ALPHA/ALBEDO, depth tests, uniforms) |
| `core/vfx/additive_fog.gdshaderinc` | 13 | yes | clean |
| `core/vfx/audio_prefetch.gd` | 107 | no | audio, not rendering: grep-scanned for lights only (none) |
| `core/vfx/cast_fx.gd` | 403 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/char_look.gdshaderinc` | 176 | partial | lines 85-177 + defines (LL-73: cl_moon_side used by the robe only, cl_moon_rim dead) |
| `core/vfx/enemy_audio.gd` | 386 | no | audio, not rendering: grep-scanned for lights only (none) |
| `core/vfx/enemy_bank.gd` | 71 | no | audio, not rendering: grep-scanned for lights only (none) |
| `core/vfx/foley.gd` | 618 | no | audio, not rendering: grep-scanned for lights only (none) |
| `core/vfx/hit_text.gd` | 96 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/arc_fx.gd` (deleted 9 Dec: the stroke is RealFx.bolt in `core/vfx/real/real_fx.gd`, drawn by CastFx.lightning) | 24 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_curves.gd` | 53 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_decals.gd` | 165 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_fx.gd` | 310 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_host.gd` | 641 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/real_palette.gd` | 102 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/afflict_fx.gd` | 75 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/bolt_fx.gd` | 76 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/familiar_fx.gd` | 69 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/knife_fx.gd` | 137 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/lance_fx.gd` | 80 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/nova_fx.gd` | 62 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/orb_fx.gd` | 35 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/peal_fx.gd` | 70 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/sealed_fx.gd` | 20 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/shade_fx.gd` | 84 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/staff_fx.gd` | 173 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/step_fx.gd` | 65 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/storm_fx.gd` | 80 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/tether_fx.gd` | 142 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/wake_fx.gd` | 21 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/ward_fx.gd` | 76 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/real/skills/well_fx.gd` | 101 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/sfx.gd` | 264 | no | audio, not rendering: grep-scanned for lights only (none) |
| `core/vfx/shot_light.gd` | 18 | yes | clean (see LL-72 for its governance) |
| `core/vfx/spell_fx.gd` | 330 | no | scanned (lights, particles, fog flags); not read line by line |
| `core/vfx/staff_sfx.gd` | 513 | no | audio, not rendering: grep-scanned for lights only (none) |
| `core/vfx/synth.gd` | 360 | no | audio, not rendering: grep-scanned for lights only (none) |
| `core/vfx/vfx.gd` | 754 | partial | lines 455-549 (LL-71,72); rest grep-scanned for lights/particles |

Totals: 214 files; read in full 67, partly 15, scanned only 132.
