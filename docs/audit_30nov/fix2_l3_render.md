# Fix log round 2: L3 rendering and the look

Implementer L3. Started 30 Nov afternoon. Worktree /home/claude/wt_code only; Godot and Blender not run; no commits.

## Already done before I started (checked in the worktree, not redone)
- LL-29 camp_dress.gd:132 already reads `StreamingQuality.far_cap()`; `FadeGuard.FAR_CAP` already gone (grep: no reader, no const).
- LL-29/30/31 far_detail.gd consts, fog comment and canopy-shell ramp: done by the assets fixer (fix_07); checked below.
- zz/perf_tour.gd:1410 reads `LightingQuality.moon_atlas()`; `LightPolicy.MOON_ATLAS` gone (grep). zz/free_shots.gd:275 swaps in
  realm_ground_debug.gdshader before dbg_skip / dbg_view (the patcher).
- project.godot `taa_on` global and zone.gd `_apply_aa()` writing it (the patcher).

## Files
(read in full unless a range is given)
- core/world/realm/flora/flora_hash.gdshaderinc, flora_lod.gdshaderinc (full); flora_bark / flora_leaf / flora_grass / realm_foliage
  .gdshader: only the dither lines changed (grep + the lines round them), not re-read in full this round (read in full in round 1).
- core/weather/wind.gdshaderinc (full: LL-51 was already done, flora_keep).
- core/world/props_w2/w2_glow.gdshader, w2_glass.gdshader (full).
- core/world/brazier.gd (full).
- core/weather/weather_post.gdshader (1-30), weather_lens.gdshader (1-25), weather_fx.gd (840-875 only).
- core/world/realm/wonders/star_crater/glass.gdshader (full).
- core/world/realm/landmark_glow.gdshader, unkindled_glow.gdshader, unkindled_glow.gd (full); new far_fog.gdshaderinc.
- core/world/realm/realm.gd (full).
- core/world/realm/lamps/lamp.gd (full); lamp_places.gd 330-380; lore/road.gd 100-130; realm_pois_west_marches.gd 225-260.
- core/world/realm/vistas/: beacon_flame, beacon_smoke, valley_mist, fall_spray, veil_fall (.gdshader), beacon_fire.gd,
  vista_places.gd (all full).
- core/world/realm/rift/plume.gd, plume.gdshader (full).
- core/world/realm/realm_pois_east_marches.gd: 1-80, 199-270, 620-800 only (989 lines). realm_pois_east_reach.gd 178-188 and
  realm_pois_deep_south.gd 290-300 only (one dead line each).
- core/world/realm/terrain_tiles.gd (full, rewritten in part); world/realm/realm_ground.gdshaderinc: 1-100, 120-200, 755-810 (the
  uniforms, vertex(), light()); grid_mesh.gd 30-50 (the triangulation); flora_cam.gd (full).
- new core/world/realm/far_shadow.gd; core/world/far_detail.gd 1-30, 336-440; core/world/realm/ground_map.gd 54-120.
- world/post/grade.gdshader (full); new world/post/grade_hdr.gd, grade_hdr.glsl; core/world/zone.gd (full).
- core/world/streaming_quality.gd (full); core/world/realm/camp_dress.gd 120-140; core/weather/tree_bark.gdshader 25-40.
- project.godot [shader_globals] and the new [umbral] section (lines touched only).

## Findings
### Asked for
- LL-52 DONE. core/world/realm/flora/flora_hash.gdshaderinc: new `flora_ign(fragcoord)` (interleaved gradient noise; under
  `taa_on` 1 it steps 5.588238 px a frame, 64 frames round, frame index from TIME x 60), with `global uniform float taa_on`.
  flora_lod.gdshaderinc includes flora_hash and uses it; flora_bark, flora_leaf, flora_grass, realm_foliage (two fades) and
  core/weather/tree_bark.gdshader call it. Every caller reads one value a pixel, so the LOD hand-over stays complementary. zone.gd
  already wrote taa_on (patcher); project.godot already declared it.
- LL-26 DONE (needs a render: see below). terrain_tiles.gd: the 2 m tile and its 4 m twin no longer dither over a 30 m band.
  Each 2 m tile carries per-vertex morph data (CUSTOM0 RGBA float: height step to the 4 m surface, R + 2 m, the target normal's
  x/z; CUSTOM1/2 RGBA8: target splat weights; 24 B a vertex, ~5.5 MB for the Realm); realm_ground.gdshaderinc vertex() eases odd
  vertices onto the 4 m triangles by distance to `flora_cam` (so the shadow pass agrees) over MORPH_BAND 24 m, complete at
  `land_morph.x - R` (R = the vertex's farthest distance to the box centre of any tile it belongs to; the engine measures a tile's
  visibility range to that centre: checked in godot master renderer_scene_cull.cpp, `vd.position = transformed_aabb.get_center()`).
  The swap is then a hard cut at `begin` (FADE_DISABLED, margin 0) with both tiles given one custom AABB, so they swap on the same
  frame. The skirt is kept but cut from 3 m to 0.5 m (T-junction pinholes). Cut and odd tiles morph too (no twin), so a cut tile's
  edge meets a 4 m neighbour without a crack. New shader global `land_morph` (vec2) in project.godot. Checked by hand: the morphed
  2 m triangles lie exactly in the 4 m triangles for the GridMesh diagonal (each of the four sub-cells worked through).
  Load cost: one GDScript pass over every odd vertex (~170 k) at the tile cut; `TERRAIN_TILES ... ms` is printed to price it.
  Shading difference left at the cut: the per-vertex warps (v_wq_mw etc.) are computed at the morphed positions, not interpolated
  from the 4 m ones, so the slow (9-70 m) warps can differ by a hair at 120-190 m. Not seen in a render.
- LL-29 / LL-30 / LL-31: already done (camp_dress reads StreamingQuality.far_cap(); FadeGuard.FAR_CAP gone; far_detail consts gone,
  fog comment and canopy ramp fixed by fix_07). DONE now: streaming_quality.gd's header ("the fog has taken the world", the land
  "dither crossfade", `LightingQuality.MOON_ATLAS` -> moon_atlas(), the far shadow pointer).
- LL-51: already done (wind.gdshaderinc uses flora_keep). Nothing to do.
- LL-63 DONE. w2_glow / w2_glass: the lamp's phase is computed once per lamp in vertex() (a flat varying) with a sin-free Hoskins
  hash; the `w_org` varying gone; w2_glass's header said "per MultiMesh custom colour alpha": the shader reads no custom colour (fixed).
- LL-32: already done by fix_11 (POOL_PAST 1.25 in _set_lit and set_reach). brazier.gd: two doc comments sat on the wrong
  declarations (_pool_range's above _loop_start; the coals' "Emissive caps" above StaffSfx): moved, with the real coal values.
- LL-2 DONE where mine: weather_post.gdshader `clock` and its write (weather_fx.gd), weather_lens.gdshader `px` and its write,
  star_crater/glass.gdshader `glow_h` (crater_shaders.gd's inline shader moved there). Not mine: surge_sky `col_rift`, dwarf
  `skin_relief` / `hair_relief` (Needs).
- VIS-4 DONE for the ground (needs a render). New core/world/realm/far_shadow.gd (made by terrain_tiles after each cut): a 4 m mask
  over the Realm from the terrain grid with the tall trees' crowns as columns (FarDetail.crown_tops, kept by FarDetail.shells),
  marched toward `moon_dir_w` on the worker pool (rows in parallel, at most 64 steps, early out once the ray clears the highest
  occluder), uploaded as an RGF ImageTexture: r = shadow height over the ground, g = ground height. Re-baked when the moon turns
  > ~0.8 deg (looked at once a second, TickPhase). realm_ground.gdshaderinc light(): past the shadow map's reach, crossfaded by the
  same far_k as the far cloud shadow, the moon's diffuse and highlight x a soft (+-1.5 m, 0.4 m bias) test against the mask. Off
  with Shadows Off and with the moon under 0.06. Globals far_shadow_tex / far_shadow_rect / far_shadow_on in project.godot.
  NOT DONE: the crowns themselves do not read the mask (realm_foliage / flora_leaf have no light(); writing one changes the whole
  crown look and needs a look-dev A/B). The mask stores a height, so they can when that is wanted.
- VIS-1 DONE, OFF by default (the coordinator switches it on after a run): world/post/grade_hdr.gd (a CompositorEffect, post-
  transparent, on the HDR colour) + grade_hdr.glsl (compute; the grade's warm/teal/violet masks, hue pull, saturation, split tone
  and contrast, on a 2.2-gamma stand-in, back to linear; contrast below 1 only; black_crush not applied: AgX's toe). zone.gd
  `_apply_grade_path()` installs it on the WorldEnvironment's Compositor when project setting `umbral/rendering/grade_pre_tonemap`
  is true (new [umbral] section in project.godot, false) or with `-- --grade-hdr`, copies the material's numbers to it every 0.25 s
  (region_grade moves them; the render thread never reads the material), and sets grade.gdshader's new `pre_tonemap` so the canvas
  grade skips that block. TO SWITCH ON: set `rendering/grade_pre_tonemap=true` under [umbral] in project.godot after checking it.
  The .glsl must be imported (RDShaderFile) by the coordinator's import.
- Assets fixer's needs:
  - landmark_glow.gdshader DONE (LL-57): alpha x half the depth fog (new core/world/realm/far_fog.gdshaderinc: density x
    smoothstep(30, 520, d)^0.8, atmosphere.gd's numbers), size on screen falls as d^-0.25 past 70 m (0.65 x at 400 m).
  - unkindled_glow.gdshader DONE (the same fog keep). unkindled_glow.gd: `_sync` did bool(parent.get("lit")) on any parent (an
    error on one without `lit`): typed Brazier now; the duplicated albedo write gone (the shader's default); `_tex` released with the
    night (realm.gd).
  - vistas DONE: beacon_flame.gdshader: half the fog; the halo no longer brightens with distance (0.32 -> 0.70 before, 0.32 -> 0.50
    now); NEW BUG fixed: the quad was rebuilt from the unscaled VERTEX and put back through inverse(MODEL_MATRIX), which undid the
    node's scale, so beacon_fire.gd's rise (0.35 -> 1) and flare (to 1.45) never showed in size: the scale is applied now. Sine
    hashes -> Hoskins (beacon_flame, beacon_smoke, valley_mist, fall_spray). beacon_smoke (LL-58): leans with the weather's wind
    (wind.gdshaderinc: wx_dir, 0.25 + 2 x strength, capped 1.4; 0.65 on a clear night = the old fixed lean); the dead per-place
    `wind` writes in realm_pois_east_reach.gd:184 and realm_pois_deep_south.gd:297 removed. valley_mist / fall_spray (LL-61): x the
    moon key mix(0.35, 1, sky_moon_glow x (1 - 0.7 cloud)); veil_fall's self glow x mix(0.4, 1, same). beacon_fire.gd: its header
    said "asleep" while it polls every 0.4 s (fixed). vista_places.gd: the three spray quads shared nothing; one material now.
  - rift/plume DONE (LL-58): reads `moon_dir_w` (the moon as it moves) and dims with sky_moon_glow; plume.gd's one-off moon
    direction and its builder removed.
  - Crystal Crust DONE (VIS-9; needs a render): the crystals used the works' "salt" material, albedo texture mean 0.79 sRGB (measured
    from art/models/r37e_hamlet_r37e_salt_albedo.png in the main checkout, read only). realm_pois_east_marches.gd `_crystal()`: a
    shared duplicate at 0.5 x albedo (~0.15 linear), roughness 0.45, specular 0.7 (the light is a glint), normal_scale <= 0.6,
    anisotropic filtering (the moire). Released with the night (release(); `_brine_mat` too, which was never released).
  - lamp.gd `lamp_pane.glb`: NOT WIRED, on purpose. Every "pane" lamp (lamp_places.gd: the road's cold lanterns, lore/road.gd
    lamp_post; Weirford's lamp_street.glb cages) stands inside a cage that is already built; the glb is a whole lantern (frame, hat,
    tray), so listing it would hang a second frame in the first. Said in lamp.gd's MODELS comment. Using only its Glass/Flame needs
    them checked against both cages in a render (Luke / a windowed run). Also in lamp.gd: dead `static func release()` (no caller)
    deleted; `_kits` (the glb meshes) now released with the night in realm.gd's table.
  - realm.gd DONE: landmark_sound.gd `_cache`, landmark_kit.gd `_soft`, landmark_beacon.gd `_tex`, unkindled `_tex`, lamp `_kits`,
    far_detail `crown_tops` added to _STATIC_CACHES.
- zz/perf_tour.gd:1410, zz/free_shots.gd:275: already done (patcher); checked.

### Not done
- The crowns do not take the far shadow mask (above).
- lamp_pane.glb (above).
- LL-63's other half (w2_cloth.gdshader:41, world/brazier_flame.gdshader:29 per-vertex inverse): left as fix_08 left it (a
  non-uniform scale anywhere makes the inverse the right answer).
- The whole realm_pois_east_marches.gd was not read (see Files).

## Needs from others
- core/life/wildlife/surge_sky.gdshader:17 `col_rift` is declared and never read (LL-2); phenomena.gd:212 copies it across from the
  sky material: delete the uniform and drop "col_rift" from that list (L2's files).
- core/npc/dwarf.gdshader:23-24 `skin_relief`, `hair_relief` are never read (LL-2): delete them (whoever owns core/npc).
- docs/PROBLEMS.md (the magenta strips, :575-584): the far land's dither band is gone (LL-26); mark it fixed once seen in a render.

## Tests to run
- zz/shader_check (every .gdshader: flora x4, tree_bark, w2_glow, w2_glass, landmark_glow, unkindled_glow, beacon_flame,
  beacon_smoke, valley_mist, fall_spray, veil_fall, plume, glass (star crater), weather_post, weather_lens, the four ground tiers,
  grade). It does not compile world/post/grade_hdr.glsl: run once with `-- --grade-hdr` and look for "grade_hdr:" warnings.
- tools/run_tests.sh --quick; zz/static_draws_test, zz/session_state_test, zz/interp_audit_test (nothing added there, but the
  static tables changed), zz/lamps_test, zz/star_crater_test, zz/world_sound_test (landmark sounds now made again each night),
  zz/robust_test (zone.gd), zz/world_poi_test, zz/world_weather_test.
- The terrain tiles and the far shadow are off in headless runs: no test reaches them. A windowed run must.
- tools/lint.sh: run here, no rise.

## What to look at in the game
- Far land (LL-26): stand on the downs' scarp (e.g. under the Arches Beacon, (60, 357)) and pan slowly at 100-200 m: no dithered
  strip, no magenta line, no pop as tiles hand over (150 m on Balanced, 120 Performance, 190 Cinematic). Walk toward a hillside
  from 220 m to 80 m and watch its outline: it should firm up smoothly, never snap. The log line `TERRAIN_TILES n tiles cut in X ms`
  gives the load cost.
- Far moon shadows (VIS-4): from Hearthward look east/north over the land at 60-300 m on a clear night: ridges cast shadow down-moon,
  woods cast shade on the ground beside them; no ring at the shadow map's edge (~44 m Cinematic). Shadows Off: none. Watch for
  4 m stair-stepping at shadow edges near 50-80 m. Let the moon move (or force the moon course): the shadows re-bake without a hitch.
- Flora dither (LL-52): Settings AA = TAA (and a render scale under 100 % for FSR 2): crown fades, LOD hand-overs and the grass
  near fade should resolve smooth; with AA Off they must look as before (no crawling).
- Beacons (LL-57): kindle a March beacon and watch the fire rise and flare in SIZE now; from Hearthward compare a near and a far
  beacon/landmark glow: the far one smaller and dimmer. Beacon smoke leans with the weather's wind (change the weather).
- Unkindled fire glints, landmark glows: dimmer far off, not gone.
- Valley mist (Long Arches' valley, Reedmere) and the Crowns' fall spray: darker in an eclipse or under full cloud; the veil fall's
  glow too.
- Rift plume (Ashen Rift, seen from Lastlight): lit side follows the moon through the night.
- Crystal Crust (salt pans, East Marches): crystals no longer day-lit; edges glint, faces sit in the land's range; no moire.
- Wave-2 lanterns (Weirford, the Chain Span): each flickers on its own phase.
- VIS-1 (only with `-- --grade-hdr`): compare to the default at Hearthward square and in a wood: the shade should hold more steps
  in the darks and the same hues; check fires keep their colour and the moon is not shifted.
