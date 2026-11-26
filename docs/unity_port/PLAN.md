# Umbral Reaches → Unity: the port plan

Written 26 Nov at the end of the Godot round. The Godot game at master `351789c6` (GitHub `dogfountain/UmbralReaches`) is the
**reference build**: every system below is ported to match it, and every look and feel check compares against it.

## 0. Locked decisions (Luke, 26 Nov)

| Decision | Choice |
|---|---|
| Engine | Unity 6 LTS (latest 6000.x LTS at install time), Apple Silicon, C# |
| Renderer | **URP** (Universal Render Pipeline) |
| Upscaling | **Allowed**, at Quality: URP's STP (Spatial-Temporal Post-processing) first; FSR or MetalFX only if measured better |
| Scope | **Full port**, straight away (no throwaway slice). The milestones below still make it playable early |
| Machine | The other Mac. This Mac keeps the Godot reference |
| Look | The Godot look is the target: dark fantasy night, jewel tones, bright landmarks (see `docs/PILLARS.md`, memory notes) |

## 1. Set-up on the other Mac (day 1)

1. **Luke**: install Unity Hub from unity.com, sign in, accept the licence, install **Unity 6 LTS** with *Mac Build Support (IL2CPP)*.
   (An agent may not sign in or accept licences.)
2. Clone both repos side by side:
   - `UmbralReaches` (Godot, read-only reference: `git lfs pull` so the art is real files)
   - a **new** repo `UmbralReachesUnity` (Unity project at its root, Git LFS for `*.fbx *.glb *.png *.ogg *.wav *.blend *.asset` binaries,
     Unity's standard `.gitignore`: never commit `Library/ Temp/ Logs/ obj/ UserSettings/`).
3. Packages: URP, Input System, AI Navigation (NavMeshSurface), Cinemachine, VFX Graph, Shader Graph, glTFast (GLB import),
   Unity Test Framework, Burst + Collections + Mathematics (for flora, world build and cloth), Addressables (later, for load).
4. Carry the house rules into the new repo's `AGENTS.md` / `CLAUDE.md`:
   - commits come only from Luke: **no Co-Authored-By or "Generated with" lines**;
   - build everything, test once at the end; no long bot runs;
   - keep the Mac clean (no stray builds, caches, captures);
   - no visual cost without asking;
   - frame stutter is the top complaint;
   - animation smoothing is critical;
   - painted icons only;
   - agents: Sonnet by default, Opus for animation and cloth; at most two heavy (Unity/Blender) runs at once.
5. Headless Unity for agents (needs the activated licence on that Mac):
   `"/Applications/Unity/Hub/Editor/<ver>/Unity.app/Contents/MacOS/Unity" -batchmode -nographics -projectPath . -executeMethod <Class.Method> -logFile -`
   and `-runTests -testPlatform EditMode|PlayMode -testResults results.xml`. Port a memory guard and run queue like
   `tools/blender/run_guarded.sh` / `tools/run_capture.sh` before the first heavy run (they saved the Mac on 24-26 Nov).
6. A code index like `tools/code_graph.py` for C# (namespaces, `[SerializeField]` refs, events, tags) before the codebase grows.

## 2. What is being ported (inventory of the reference)

| Area | Godot size | Notes |
|---|---|---|
| World generation `core/world/realm` | 54k lines, 206 files | procedural Realm 740 x 548 m: layout, land, flora, POIs, wayside, towns, wonders, lore, vistas, nav, caches |
| Other world `core/world` | 17.5k, 61 | atmosphere, light policy, zone shell, static draws, mesh merge, interiors, mount, night life, reactive (prints, trample) |
| Enemies `core/enemy` | 19k, 66 | grunts, AAA foes, bosses, AI, spawners |
| Story `core/story` | 15k, 78 | quests, acts, dialogue, guide, objectives, readables |
| Player `core/player` | 14k, 35 | controller, camera, skills, wanderer look, lantern, staff |
| Wildlife, village, secrets, encounters, progression, folk, wayfarers | ~38k | |
| Weather `core/weather` | 5.7k, 19 | director, kinds, FX, bolts, cover sim, wind, sounds |
| Anim `core/anim` | 3.6k + GPU robe sim | clip mixer, foot IK, cloth springs, robe cloth on GPU (`robe_sim.glsl`) |
| Audio `core/audio` | 2.9k | mix director, score director, foley, ambience; 761 audio files; music stems + manifest |
| UI `ui/` | 22k, 70 | HUD, menus, map, satchel, gear, codex, settings, loading screen |
| Autoloads | Events, LightGrid, InputSetup, Settings, Travel | |
| Shaders | 152 files, 12k lines | flora, rock, terrain, water, sky (vortex), weather, cloth, VFX, post (grade, lens flare) |
| Assets | 453 GLB, 1,365 images, 761 audio, 132 .blend | carry over; the Blender pipeline in `tools/blender` stays the source |
| Tests | 95 `zz/*_test.tscn` | the behaviour spec: port the important ones as Unity tests |

Total ~238k lines of GDScript. Expect the C# to be similar in size; agents port it area by area against the reference.

## 3. Godot → Unity mapping

| Godot | Unity (URP) | Watch out for |
|---|---|---|
| Node tree, scenes built in code | GameObjects + components built in code (same procedural approach) | keep building in code; few prefabs |
| Autoloads | `[RuntimeInitializeOnLoadMethod]` services / a bootstrap scene with `DontDestroyOnLoad` singletons | |
| Signals (`Events` bus), groups (`Groups.*`) | a C# static event bus (Action events); a registry or tags + lists for groups | no `FindObjectsOfType` in hot paths |
| GDScript `_process` / `_physics_process` | `Update` / `FixedUpdate` (or one central ticker for many objects) | Unity's per-component Update cost: batch tickers |
| `MultiMeshInstance3D` (flora, 47k batches) | `Graphics.RenderMeshInstanced` or **BatchRendererGroup** (GPU Resident Drawer in Unity 6) | flora is the frame's biggest cost: design for it from day one |
| `RenderingServer` direct draws (StaticDraws) | BatchRendererGroup / `Graphics.RenderMesh` | |
| Mesh merge (MeshMerge) | `Mesh.CombineMeshes` / static batching / GPU Resident Drawer | the Godot post-build merge may be unnecessary in Unity |
| Jolt physics | PhysX (built in) | movement feel changes: re-tune the controller against the reference |
| NavigationServer + cached nav mesh | AI Navigation `NavMeshSurface` (bake at runtime, cache the data) | 355k-polygon Realm: bake in tiles |
| `RandomNumberGenerator` (PCG32), `FastNoiseLite` | **port PCG32 and FastNoiseLite to C# bit-exact** | needed so the Realm, flora and POI layout come out *identical* (treehash `e7d9d97030eefccd`) |
| Godot shaders (`.gdshader`, includes) | Shader Graph or hand-written URP HLSL (`.hlsl` includes) | port the includes first (`wind`, `surface_cover`, `trample`, `ripples`) |
| DirectionalLight PSSM 2 splits, omni cube shadows with PCSS | URP main light cascades; additional light shadows | URP's point-light soft shadows are simpler than PCSS: compare the lantern |
| Volumetric fog (froxels) + depth fog + height fog | **URP has no built-in volumetric fog**: custom froxel fog (compute) or a vetted asset; depth/height fog in a custom pass | a key part of the look: a dedicated workstream |
| SSR | URP has no SSR: custom screen-space reflection pass, or reflection probes and planar reflections for water | |
| Glow, colour grade, motion blur | URP Volume: Bloom, Color Adjustments/Lookup (bake the grade to a LUT), Motion Blur | grade has custom sharpen and grain: a custom pass |
| Sky (`vortex.gdshader`, radiance) | custom skybox shader + reflection probe / ambient from the sky | the fog reads the sky's horizon: keep that link |
| GPUParticles3D (weather, VFX) | VFX Graph (Metal compute) | 605 systems: pool them |
| GPU robe cloth (`robe_sim.glsl`) | compute shader (HLSL) on the same grid; or Unity Cloth as a fallback | Opus work; vet in motion frame by frame |
| Skeleton3D + clip mixer + foot IK | Animator with Playables (custom mixer), Animation Rigging (IK) | keep the dt-damped blends; no pops |
| AudioStreamPlayer3D, buses | AudioSource + AudioMixer groups and snapshots | the score director's stem crossfades |
| Control UI | UI Toolkit (or uGUI) | painted icons from the in-house kit |
| `user://` saves and settings | `Application.persistentDataPath`, JSON | save format 2: keep it readable |
| Loading cover + warm tour (PSO warm) | async scene/world build behind a loading screen; `ShaderVariantCollection` / PSO tracing warm-up | target under 20 s (Unity's async APIs make streaming easy if Luke allows it later) |

## 4. Phases and milestones

Each phase ends **playable** and is checked against the Godot reference (stills from the same views, the same tour, fps).

**Phase 0: Foundations (1-2 weeks)**
- the project, packages, render settings (URP asset: Forward+, HDR, STP upscaling at Quality, shadow cascades);
- the event bus, ticker, settings, input (Input System, the same bindings as `InputSetup`);
- PCG32 + FastNoiseLite ports with unit tests that match Godot's output bit for bit;
- the asset import pipeline:
  - GLB via glTFast, or switch the Blender export to FBX for skinned characters, decided by testing the wanderer;
  - textures as ASTC on Apple;
  - audio as Vorbis;
- a capture tool (screenshot at named views, an fps log) mirroring `zz/perf_tour.gd`.
- **Milestone:** a scene with the terrain tile at Fallowmere and the reference camera views.

**Phase 1: The wanderer (2-3 weeks)**
- the controller and camera (all four camera styles), locomotion, the clip mixer, foot IK, cloth springs;
- the robe GPU sim (Opus);
- the lantern and staff lights.
- **Milestone:** the wanderer walks, runs, sprints, jumps and mantles at Fallowmere, frame-by-frame smooth, robe correct (the round-13 numbers as the bar).

**Phase 2: The Realm (4-6 weeks, the biggest)**
- layout, land, terrain tiles, rocks;
- flora (instanced: the 47k Godot batches become BatchRendererGroup chunks);
- POIs, wayside, towns, wonders, lore, vistas, lamps, waymarks;
- the nav mesh, and the realm cache (keyed binary files).
- **Milestone:** the whole Realm built, treehash identical to Godot, stills match at the tour views.

**Phase 3: Atmosphere and lighting (3-4 weeks, parallel with phase 2)**
- the moon and its shadows, light policy, the night's ambient, the sky, depth and height fog;
- **custom volumetric fog**, glow, grade (LUT + sharpen + grain), lens flare, SSR replacement, interiors.
- **Milestone:** the stills at Fallowmere, the village and the Rift match the reference within taste; fps measured at 1080 and 1440 (with STP).

**Phase 4: Weather (2-3 weeks)**
- the director, kinds and state;
- VFX Graph rain, snow, hail, ash, debris; the tornado funnel;
- lightning bolts and the recorded thunder;
- wind (flora sway);
- the surface cover sim (snow, wet, scorch, puddles, prints).
- **Milestone:** every weather kind on the tour, same transforms of the world (memory: weather transforms the world).

**Phase 5: Gameplay (6-10 weeks, parallel tracks)**
- combat and skills;
- enemies, bosses and AI;
- loot, items and progression;
- quests, story, acts and dialogue;
- NPCs, village, encounters, secrets, wildlife;
- mount and horse; cine.
- **Milestone:** the full night playable start to finish; the ported tests green.

**Phase 6: UI and audio (3-4 weeks, parallel)**
- the HUD, menus, map, satchel, gear, codex, settings, loading screen;
- the mix director, score director (stems, crossfades), foley, ambience.
- **Milestone:** feature parity checklist complete.

**Phase 7: Performance, loading, packaging (2-3 weeks)**
- fps targets at 1080 and 1440 with STP;
- load under 20 s;
- memory under 3 GB;
- Mac app build and signing for Luke's own use.

**Pace (corrected 26 Nov, Luke: "I built this game in 3 weeks"):** the original game, design included, took about 3 weeks with
agents. A port is translation against a finished spec with every asset in hand, so plan on about **2-4 weeks** to a fully
playable port, with the phases run as parallel agent workstreams rather than in sequence. Rough guide:
- days 1-3: phases 0-1 (foundations, the wanderer at Fallowmere);
- week 1-2: the Realm, atmosphere and weather in parallel;
- week 2-3: gameplay, UI and audio in parallel;
- then look-and-feel parity polish and perf.

The real bottlenecks are:
- the engine gaps (custom volumetric fog, SSR, the robe compute cloth, flora instancing): a few days each;
- tuning the look and the feel side by side, which needs Luke's eyes;
- machine throughput (at most two heavy runs at once).

The phase durations below are the old sequential estimates; read them as relative size only.

## 5. How the agents work there

- One workstream per area (realm, flora, atmosphere, weather, player and anim, enemies, story and quests, UI, audio).
  Each brief names:
  - the Godot files to port (paths under `UmbralReaches/`);
  - the reference views and tests to match;
  - what done looks like.
- Port behaviour, not line by line: read the Godot system and its tests, then write idiomatic C# (data-oriented where hot).
- Every merge needs:
  - A/B stills against the Godot reference at the same views;
  - an fps line;
  - the ported tests green;
  - no new hitches.
- Keep `docs/DECISIONS.md`-style notes in the new repo; carry the relevant Godot decisions forward, for example the depth pre-pass and flora findings.

## 6. Risks and how to handle them

| Risk | Handling |
|---|---|
| Identical world layout | bit-exact PCG32 and FastNoiseLite ports with unit tests; the treehash check |
| URP lacks volumetric fog and SSR | dedicated custom passes in phase 3; decide early whether a vetted asset is acceptable |
| Movement and feel drift (PhysX vs Jolt, Animator vs the clip mixer) | frame-by-frame captures against the reference; Luke plays both |
| Flora cost (the frame's biggest) | BatchRendererGroup from day one; consider opaque or blade geometry, which behaves differently in Unity's pipeline (measure) |
| Robe cloth on GPU | a straight port of the grid sim to HLSL compute; Unity Cloth only as a fallback |
| Scope (238k lines) | phases with playable milestones; parallel agent workstreams; the Godot build stays playable throughout |
| Licence | Unity Personal terms apply to Luke's account; check before any release |

## 7. Day-one checklist for the other Mac

- [ ] Unity Hub + Unity 6 LTS installed, signed in, licence accepted (Luke)
- [ ] `git clone` + `git lfs pull` of `UmbralReaches` (reference), new repo `UmbralReachesUnity` created with LFS
- [ ] `AGENTS.md` with the house rules; a memory guard and run queue for Unity batchmode
- [ ] URP project with the packages in section 1; STP at Quality
- [ ] PCG32 + FastNoiseLite ports and their bit-exact tests
- [ ] Capture tool (views from `zz/perf_tour.gd`) and the first reference stills from the Godot build
