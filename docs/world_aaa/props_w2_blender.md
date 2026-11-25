# Wave 2: the code-built models rebuilt in Blender (24 Nov)

Luke, 24 Nov: "start converting all models created with code to blender models, so they work better, are easier to upgrade,
and work better with weather effects", then "all models not just those". Wave 2 is the summit mage statue, the waystone
lanterns, the chests, Weirford's houses, the Salt Ship and the Chain Span (docs/world_aaa/blender_conversion.md lists the
waves). Every model here is authored by a headless stage script under `tools/blender/props_w2/`, saved as a source under
`art/blender/props_w2/`, exported to `art/models/props_w2/`, and reviewed in night renders (Cycles CPU, <= 1280 px) before it
was wired in. The code builders they replace are deleted.

## The shared hand

- `tools/blender/props_w2/w2_lib.py`: geometry by material (`Parts`), metric box UVs (a tile is `TILE[set]` metres; boards and
  slates run their grain along the piece), the macro tone in the vertex colour (moss on stone tops, damp at the foot, rotted
  and silvered timber, lichened slate), a Cycles AO bake into that vertex colour, unique 1K/2K bakes for close props (albedo,
  tangent normal, AO/roughness/metal packed as ORM; the metal pass routes each source material's metallic to emission),
  `_LOD1/_LOD2` decimated copies, `-colonly` collision (boxes and ramps, the old builders' solids), GLB export, review renders.
- `tools/blender/props_w2/w2_review.py`: a glb or a .blend under a night (or day) sky, turntable and close-ups.
- Material names are the contract (the glb carries names only; `core/world/props_w2/w2_models.gd` dresses them):
  - `w2s_<set>`: a tiling PBR set (`art/textures/r37_<set>_*`: the bridge's, the mill's, the palisade's) x the vertex colour;
  - `w2b_<name>`: a unique bake (`art/textures/props_w2/<name>_*`);
  - `w2c_<set>`: a tiling set moved by the weather's wind (vertex alpha = how free it hangs: 0 lashed, 1 a loose corner);
  - `w2e_<kind>`: a light part (`window`, `glass`, `flame`, `rune`, `orb`, `coal`), driven per instance by `lit`.
- `core/world/props_w2/`:
  - The weather contract (25 Nov): every wave-2 shader reads the shared cover (`core/weather/surface_cover.gdshaderinc`,
    docs/world_aaa/weather_world.md), not the old `wetness` / `frost` floats, so snow settles on Weirford's roofs, the Salt
    Ship's deck and the Chain Span's walk, the rain wets and pools on them, ash greys them, frost and ice glaze them, as on
    the ground beside them. A clear night reads nothing (one uniform branch). This needs the weather-world branch's cover
    (its include, globals and sim) merged with or before this one.
  - `w2_surface.gdshader`: the tiling and baked surfaces through `cover_surface()` (the cover_master pattern): `porosity`
    per set is how dark the rain soaks it, `cover_pool` how much standing water its flat tops gather (0.25), the bake's AO is
    the cue (creases, joints and eaves' undersides catch drifts and puddles first); where the cover lies its own normal and
    smoothness win over the model's normal map. A cool `sky_fill` that follows the albedo keeps shaded timber and slate from
    crushing to black under the moon (the lead's note: a Weirford roof read as a flat black slab).
  - `w2_cloth.gdshader`: sails, banners, rigging and loose lines lean, billow and flutter with `wind_dir`, `wind_strength`,
    `wind_gust`, `wind_turbulence`, `wx_shear` (core/weather/wind.gdshaderinc); `cover_bend()` bows their free ends under
    snow and rain, a sail in falling rain hangs heavier, and `cover_foliage()` (cloth is a card) lays snow on what faces up,
    darkens it wet, greys it with ash and chars it.
  - `w2_glow.gdshader` (windows, flames, runes, the orb, coals) and `w2_glass.gdshader` (see-through amber lantern glass):
    `instance uniform lit`, a per-place flicker phase, rain-beaded gloss (the cover's falling rain or the water lying where
    the lamp stands, read once a lamp in the vertex stage).
  - `w2_models.gd`: `place()` instances a glb, dresses it, hands `_LOD1/_LOD2` over by distance, puts its `-colonly` bodies
    on WORLD (backface-solid) and rebuilds them unscaled when the model is scaled (the scale pilot); `parts()` gives the dressed
    meshes for MultiMeshes and per-part nodes (lanterns, chest lids); `set_lit()`.
- Photoscanned surfaces (25 Nov): CC0 sets from ambientCG (downloaded by the lead under Luke's approval; read as bake
  sources only, never committed) become the wave's tiling sets through `tools/blender/props_w2/w2_sets.py`: timber
  (Planks037A), daub (Plaster001), slate (Rock064), ashlar (PavingStones138), hewn (Rock063), stone (Rock058), iron
  (Metal055A), cloth (Fabric083); 1K, value matched to the r37 set each replaces and tinted to the palette, written as
  `art/textures/props_w2/w2set_<set>_*`. `w2_models.gd` and the Blender previews use them where they exist (the r37 sets
  otherwise), so every house, the ship, the span and the lanterns took them without a re-export; the chests were rebaked
  from them.
- The four shaders are drawn behind the loading cover (`core/world/stream_warm.gd` SHADERS); everything placed at Realm build
  is drawn by the pipeline sweep there too.

## The models

| Model | Script | Glb | Size | Wired in | Replaced |
| --- | --- | --- | --- | --- | --- |
| Summit mage | `summit_mage.py` (stages high, bake, export) | `summit_mage.glb` | 22k tris figure (2K bake) + pedestal, candles, orb; LOD 40% / 12% | `core/world/mage_statue.gd` | CreatureMesh figure, lathe robe, pedestal, runes, OssKit candles; the unused blocky `art/models/summit_mage.glb` |
| Waystone lanterns | `way_lanterns.py` | `way_lanterns.glb` | 4 variants, 0.9-1.2k tris, LOD 40% | `realm_wayfinding.gd` lanterns() | the OssKit plinth/shaft/cage/glow boxes |
| Chests | `chests.py` (one tier a process, then export) | `chests.glb` | wood, iron, reliquary, charm: body + hinged lid each, 1K bake a tier | `loot_chest.gd`, `charm_chest.gd` | BoxMesh bodies and lids, OssKit skull, the SurfaceTool half-barrel lid |
| Weirford's houses | `weirford_houses.py --id <id>` | `weirford_<id>.glb` | inn, smithy, cot_a, cot_b, stables, watch_hut | `realm_pois_west_marches.gd` _building | `_house`, `_window`, `_mats`, `cottage_hearth.gd` surround/plaster |
| The Salt Ship | `salt_ship.py` | `salt_ship.glb` | the hull, deck, castle, masts and rigging, ground pieces | `wonders/r39/salt_ship.gd` | `_hull`, `_deck`, `_stern`, `_mast`, `_drifts`, `_dress` |
| The Chain Span | `chain_span.py` | `chain_span.glb`, `chain_span_toll.glb` | pylons, flights, deck, cables, midspan; the toll hut | `wonders/r39/chain_span.gd` | `_pylon`, `_deck`, `_cables`, `_midspan`, `_toll_hut`, `_dress` |

What each kept exactly:
- **Statue**: the node's frame (feet at 1.55, facing -Z), the orb's light, breath and motes (the glb's `Orb` node), the
  collision cylinder and capsule (resized to the new figure).
- **Lanterns**: every spot (the same path walk, `_lantern_ok`, 26 m), the per-spot yaw, the WayLamp light with its
  LightPolicy fade and illumination (they were never flickered or switched: always lit). The plinth and shaft are solid boxes.
- **Chests**: `chest_id`, `tier`, `loot`, `big`, the save state (`world_pois.chests`), `open()`, the lid `_lid` turned about
  its hinge to -1.95 rad (the trailer and the tween read it), the motes, the collision box, the group. Every caller
  (code graph: 13 builders + zz/trailer) is unchanged. The charm casket keeps its lid thrown back (-1.83) and stays the root's
  last child.
- **Houses**: the walls' planes (t 0.34), the floor (0.66), each door's opening and the steps (each riser under 0.32 m), the
  hearth breast at x 0.3 w (cottage_hearth.gd fire() lays its fire in it), the windows' places (the window trails and room
  lights are the code's as before), FURNISH and the room dressing, the spots/WorldLanes registrations, the scale pilot's `s`
  (the glb is in design metres and scaled about its foot). The walls are occluders again (`_occluders`). The chimneys now
  smoke (`ChimneySmoke` at the pot's top, `chimney()`; settle_hearths ties it to the town's window lights).
- **Salt Ship**: the placement (`WK.place_first`, the heel and trim, the levelled flats), the chests (`salt_ship_hold`
  reliquary, `salt_ship_cabin` iron), the lamps and the sternpost fire, the hold's reverb zone, the beacon; the collision is
  the old solids (hull, keel, deck, hold floor, the hold and castle stairs and the gangway as ramps, castle, mast, casks, bunk).
- **Chain Span**: the crossing (-495, 13.5, bearing 1.2), the deck level and its sag, the four pier fires and the keeper's,
  the lamps, the chests (`chain_span_keeper` iron, `chain_span_toll` wood), the reserve; collision: deck, platform, piers,
  caps, lintels, the flights as ramps, the brazier and bench. The bench moved to the rail (it stood in the keeper's chest).

Triangles at LOD0 (each big piece has a 35-45% and a 10-16% copy): statue 27k (figure 22k at 2K, pedestal, candles, orb);
lanterns 0.9 / 1.0 / 0.9 / 1.2k; chests 9k for all four tiers (1.1-3.3k a tier, 1K bakes); inn 35k, smithy 14.5k, cot_a
24.7k, cot_b 23.6k, stables 38k, watch hut 16.3k (the roofs' laid courses are most of it); the Salt Ship 35k; the Chain Span
79k (the forged links of the cables are half of it) and its toll hut 6.4k.

## Optimisation (Luke: "optimisation is important, no leaks")

- One mesh and one material per part for every instance: `W2Models.mat()` caches a ShaderMaterial per material name (it
  carries the name, so a later instance of the scene re-dresses to the same one); `parts()` dresses the imported meshes in
  place (no copies) and caches the list; per-instance state is `instance uniform lit`, never a duplicated material.
- The lanterns are MultiMeshes per variant, LOD and 96 m cell (about 130 lanterns in 2 x (variants x cells) draws), one
  collision body for all; the chests draw the shared tier meshes on two nodes each (body, lid); the statue's orb breathes
  with no allocation a frame.
- Every static cache is cleared with the night (`realm.gd` `_STATIC_CACHES` lists `w2_models.gd` `_mats`, `_scenes`).
- LODs by distance on the big pieces (houses 70 / 190 m, the ship 90 / 260 m, the span 110 / 300 m, the statue 45 / 140 m);
  the last LOD never culls (they are landmarks); their glass and windows stay lit in every LOD.

The scale pilot is the shipping configuration: `core/world/realm/scale_pilot.gd` `on()` is true unless the game is started
with `-- --no-scale-pilot` (a debug A/B switch only). The houses are modelled at the pilot's proportions (its door heights
and wall heights, `ARCH`) and only fit it; that is fine. Under `--no-scale-pilot` they stand at s = 1 with those
proportions (the old design heights are not modelled).

## Review

Night renders (Cycles CPU, 1280 x 720, moon and warm lights) and day/clay passes, read at full size; what they showed and
what was fixed:
- **Summit mage.** The old `summit_mage.glb` (a blocky robe on a bent stick, a stick staff, a star for an orb) failed the bar:
  rebuilt. First SDF passes: the face read as a duck's bill (the brow and eye sockets made a shelf), the casting sleeve hung
  like a tongue, a hole showed through the staff fist (a carve), the mantle's hem rolls read as poles. Fixed: the face set back
  into the hood's shadow with only the nose, moustache and beard coming out of it (it reads as a hooded sage from the stair,
  below), a short bell cuff, no carve at the fist, no rolls, deeper hem folds; bake cage widened (black bake misses at the
  staff's foot and the girdle).
- **Lanterns.** First pass: the glass was an opaque white block hiding the flame. Now see-through amber glass with a lead
  transom round a visible flame (w2_glass); the four variants read apart at a glance (the hood, the lean, the open cage).
- **Chests.** First pass: the reliquary's gable lid was built as a valley (a tray), the hollow's dark floor sat at the rim (the
  open chest looked filled), the oak grain read corrugated (the timber set's boards at a 1.2 m tile). Fixed: the gable, the
  floor at the bottom, a 2.6 m tile; the reliquary's end boards lowered under the gable.
- **Houses.** The cottage and the inn: half-timbered plaster over a dressed stone course, braces, shingled and slated roofs
  in real courses, leaded windows lit warm, open shutters, the door ajar, chimney with pots. Fixed: the lead lattice clipped
  unevenly (now clipped to the frame on both axes), the gable loft window was buried inside its own frame, the backs and ends
  were blank walls at night (a lit window now in each end wall and the back wall, so a house reads from every side).
- **Salt Ship.** Hull planking, frames through the rotted strakes, the deck and hatch, rigging and the torn sail read well.
  Fixed: the salt drifts came out as upright eggs (a frame mix-up in the drift's scale), the backstay ended in the air (now on
  the sternpost pole), the sail's tears were stair-stepped (a finer sheet).
- **Chain Span.** Piers, caps and cressets, lintel chain, forged-link cables, deck, rails, lanterns and the toll hut read well
  from the bank and on the deck; no fixes needed beyond the bench.

In the game (zz/props_w2_shots.tscn through tools/run_capture.sh, the real camera at night):
- Weirford reads as a lit town from the bridge: half-timbered houses, the slate and shingle roofs take the moon (textured, not
  the black slab the lead saw), every lit window warm, the cottage's open door shows its hearth burning, smoke over the stacks.
- The statue stands on the summit facing the stair, the rune band cold blue under him, the orb lit in the claw.
- The Chain Span from the bank: four fires on the piers, banners, the lantern line across the stream, the keeper's fire.
- The Salt Ship's hull showed white sliver triangles (Godot's import-time LODs collapsing the separate plank boxes into long
  slivers): the wave-2 glbs now import with `meshes/generate_lods=false` (they carry their own LODs); the salt crust blend was
  softened at the same time.
- With the photoscanned sets the next captures showed the ship's hull and the inn's plaster as pale glazed sheets: the scans'
  roughness is a studio's, glossy under the night sky (and the wet gloss went to 0.14). Each set now has a roughness floor
  (`rough_min` in `w2_models.gd` SETS: timber 0.7, daub 0.78, stone 0.62, slate 0.5, iron 0.38; bakes 0.45) and a wet surface
  never drops under 0.3 (0.5 on walls).
- The Salt Ship and the Chain Span drew pure white from the second run on: their big meshes are cut into cells by
  `core/world/mesh_chunks.gd` split(), which caches the cut chunks and, loading them, re-applies the SOURCE MESH's surface
  materials (the glTF's white placeholders), not the node's overrides. `dress_mesh()` now dresses the mesh itself (and sets
  `material_override` on single-material pieces), so every pass that copies, merges or caches a piece keeps its material.
- By Weirford Bridge's west end a large flat orange "glow" quad hung at head height (the code's MillGlow panes on the mill,
  OssKit `glow`, and their MillTrail light shafts). Gone (25 Nov): the mill's south wall now carries two forged wall
  lanterns (`WallLantern`, a fifth piece of `way_lanterns.glb`: back plate, scrolled arm, hook and chain, the iron cage and
  amber glass of the waystone lanterns, 946 tris) either side of its door, each with a real flickering lamp (`MillLamp_*`,
  LightPolicy fade and illumination) that lights the wall, the door and the bank.
