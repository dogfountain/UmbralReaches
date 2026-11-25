# AAA tracker: everything Luke asked for (24 Nov)

Luke: "everything else we are building is triple a, all the other stuff I asked you, dont forget". The game today rates single-A.
Scope now (Luke, 25 Nov): finish everything running; the landmark, creature, horse-clip, villager/wildlife, remaining code-built,
186-prop/352-GLB and exploration-site waves are deferred ("We will resume this another time"). The final critique judges the rest.
Nothing here is done until the lead has judged it at full size, in the game's own light, against AAA (and motion against "butter
smooth, Destiny 2 tier"). Perf is not tested in this round (Luke, 25 Nov: "Perf doesn't need to be tested"; he judges it
himself later): nothing is held back or sent back for frame rate; agents keep sensible budgets (LODs, no leaks, the RAM guard). States:
merged (on master, not yet judged in game), running (an agent owns it), sent back (failed review), queued, done (judged AAA).

| Ask (Luke's words, short) | Owner | State |
|---|---|---|
| Full zone placement audit; trees solid (roots, branches); no doubled braziers | lead | merged; audit re-run after the model waves |
| World 1.5x, same content spread out; places feel apart | lead | merged; fixes from the merged audit in |
| Quests, stories, markers all map to the new world | lead | merged; inside-solid rows on objects reviewed; re-audit after waves |
| Colourful, meaningful, vibrant dark fantasy; varied ground colours | terrain + lighting agents (stopped) | merged 25 Nov (Luke: merge and view all at once); judged in the merged review |
| Mountain with waterfall and the other signature landmarks | landmark Blender wave | deferred (Luke, 25 Nov: resume another time); land shapes and water merged, models not built |
| AAA lighting system, modest cost ("lighting is so important") | rendering and night lighting agent (stopped) | merged 25 Nov; judged in the merged review |
| Moon shafts through forest canopy: visible volumetric beams and dappled moonlight from inside any wood (Luke asked directly; master's shafts do not read) | rendering and night lighting agent (stopped) | merged 25 Nov; judged in the merged review |
| Lens flares when looking up (moon, lightning, close fires): restrained, occluded by leaves, as AAA games do (Luke) | rendering and night lighting agent (stopped) | merged 25 Nov; judged in the merged review |
| Weather drives the lighting: every kind produces its own lighting (docs/world_aaa/weather_lighting.md: contract WxState.light, per-kind table) | weather intensity + lighting + weather-world agents | lighting + weather-world merged 25 Nov; weather intensity agent still running |
| Terrain surfaces (CC0 photoscanned layers, height blending) | terrain surfaces agent (stopped) | merged 25 Nov, weather cover on (GROUND_COVER); judged in the merged review |
| Weather: 20+ intense kinds, frequent, impactful; trees and grass sway with it | weather intensity agent | sent back: all 23 captured at peak; most only tint the sky (no rain streaks, snow, funnel, fog, ash, swarms) |
| Glowing particles meaningful, not cartoonish (wisps, ghost mist, starfall, embers, fireflies, ambient motes) | weather intensity agent | running |
| Weather transforms the world: snow covers everything, ash scorches, rain floods, prints in snow, mud and puddles, every kind leaves its mark | weather-world agent (stopped) | merged 25 Nov (surface_cover include on master); judged in the merged review |
| Skills like Destiny, 5x more realistic | skills (merged) | merged; to judge in captures |
| Sound rework, new music (ambient was terrible) | sound (merged) + render | merged, score rendered; not yet listened to; AI SFX wait on Luke's Hugging Face login |
| Combat feel, reactive world, cutscenes, faces and hands | merged | merged; to judge in game |
| Water vibrant and AAA | water (merged) + lead | merged; night caustics toned down by the lead; lighting agent re-judges |
| Streaming, LOD, no pop-in | streaming (merged) | merged; perf pass after waves |
| Living settlements, interiors, exploration | merged | merged; exploration sites stay off (Blender rebuild deferred (Luke, 25 Nov: resume another time)) |
| Wanderer: AAA model, clothes that work and react | wanderer agent | PASSED lead review (25 Nov); merges with the clips (branch worktree-agent-a0752145dc0ec1e19) |
| Player and horse animation, Destiny 2 tier, butter smooth | wanderer clips agent (round 4: clips baked onto his own skeleton); horse clips | running (139 clips; gait blends, casts, jumps, death clean; transitions on the refit model still slide 2-11 m/s: the library and his skeleton differ in rest frames, so the clips are being baked onto his rig); horse clips deferred (Luke, 25 Nov: resume another time) |
| AAA enemies (10 kinds) | two model agents (stopped) | merged 25 Nov, Luke happy for now; owed later: faces read as dark mannequin heads, shared base body shows, Chanter and Tollman robes near-identical, Spitter's green belt glow cartoonish; Spitter specs need porting to the merged kit before any rebuild (docs/characters/aaa_pipeline.md) |
| Bosses | bosses agent (stopped) | merged 25 Nov, approved for now by Luke ("we will improve bosses later"); owed later: hands, faces, Anchoress habit and stones, Warden robe moire and waist gap, Abbot lantern and spine, Thornwarden bark and walk slide (docs/world_aaa/bosses_aaa.md) |
| The four creatures (crawler, leaper, burrower, mite) | creatures wave | deferred (Luke, 25 Nov: resume another time) |
| Shade: something way better | shade agent (stopped) | merged 25 Nov, approved for now by Luke; owed later: body near-black at night, flat shard cutouts that do not follow the body, even robe pleats |
| Every code-built model to Blender (trees, grass, all of them) | flora, rocks (stopped), props-wave-2 agent (running) | trees and grass, rocks merged 25 Nov (judged in the merged review); wave 2 props running; remaining code-built models deferred (Luke, 25 Nov) |
| Every existing GLB to AAA (352, 329 untextured) | waves after the above | deferred (Luke, 25 Nov: resume another time); triage in blender_conversion.md |
| Villagers and folk, wildlife (skinned jobs) | later waves | deferred (Luke, 25 Nov: resume another time) |
| RAM: never overloaded; Blender may use half (12 GB) | run_guarded.sh | in force |
| Disk: managed carefully | lead | in force (worktrees removed on merge; >= 40 GB free) |
| No leaks: CPU tasks, scheduling, RAM, memory, disk, GPU (Luke); a 20-minute soak with no counter growing after warm-up | audit merged (instance-uniform overflow, disk hygiene, ticks, decals, stems); issues routed to owners; unowned three in a fix agent; lead runs zz/soak 20 min on a quiet Mac | running |
| "Parameter material is null" (125-420 at night teardown, headless dummy renderer only, no script backtrace): check in the lead's windowed soak whether it occurs in a real renderer | lead | queued (soak) |
| World build RAM peak ~6.2 GB resident (seen when captures load the night): find what peaks (land heights, flora build, mesh caches) and bring it down before shipping (Luke: RAM must not be overloaded) | lead / perf pass | queued |
| Script time per frame: the audit's soak (busy Mac) read 55-113 ms of scripts per frame; profile on a quiet machine before the perf pass | lead | queued (quiet machine) |
| Frame rate held (120 mean, 1% lows >= 100 on High) | Luke | deferred: Luke judges perf himself later (25 Nov); no agent A/B or perf tour |
| Final critique of the whole game (Luke: "if anything misses by the hair on your chin, send back immediately"): eleven-role panel, full size, in game light, motion frame by frame; zero tolerance | lead | after every wave lands; repeated until it finds nothing |
| Hail and ice cover on distant upright stone (the Stone row's slabs at ~40 m) reads as flat white cards; find the cause in surface_cover's ice/rime at distance | lead | owed (seen in the weather reel, 25 Nov) |
| Weather polish owed after the 25 Nov rounds: wisps not yet seen in the reel (culling fixed), mud prints unconfirmed, locust swarm reads quietly (not a dark cloud), starfall streaks seldom in stills, gale trees bending unchecked, prints still faint/peanut-shaped | weather (next round) | owed |
| Wanderer clothing owed after round 6: boot toe/heel shows under the back hem at the push-off peak and the sprint kick; the leading leg shows through the front split in the run (more than a slight peek); torso and hood stretch past 30% (needs corrective shapes or more cloth bones); fog lantern-raise arm a little stiff | animation (next round, Opus) | owed |
| Easy models owed after round 2: check lamps, clue markers, bounty board, fences and fire rings where the game places them; stump and log collision; clue markers still crude; flowers, moss, mushrooms and the misc small props (section 11) not started | easy models (next round) | owed |
| Ship: one suite, push, app rebuild (perf left to Luke) | lead | after the final critique passes |
