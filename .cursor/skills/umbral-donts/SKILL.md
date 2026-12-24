---
name: umbral-donts
description: Binding owner rejections and do-not-undo art for Umbral Reaches. Use before making models, robes, gothic architecture, shades, portals, glow, crystals, or stones, and when a request sounds like restore/rebuild/refine those.
---

# Do not undo

These were tried, rejected, and cost hours. Do not recreate them. Do not "improve" by going back.

## Rejected assets (never restore)

- `art/models/gothic_bay.glb` and `art/models/toad.glb` as **level meshes**. Gothic is **lights only**. The toad was a prop of the removed Crimson Vale (`vale_toad.gd` is gone); nothing loads it and the export leaves it out.
- Bead-arches, blob guardians, mint glass panes, paper-strip robes, Sketchfab priest.
- Cape, hem, asymmetric sleeves, oversized shade, silver cloth, purple `arcane_robe.gdshader` on the wanderer.
- Wide fire bloom, far DoF, 1440 internal height, summit-portal terrain snap.
- Draping Path or snapping Step / Base / Deck to terrain.

The owner said the generated modelwork was terrible and to **stop rewriting** the wanderer and shade. Refine in place only if they ask. Staff, gauntlets, boots, void face, robe pieces + procedural stride stay.

## Glow and camera budget

Do not widen:

| Knob | Value |
| --- | --- |
| Glow intensity | 0.62 |
| Bloom | 0.06 |
| HDR threshold | 1.15 |
| Glow levels | 0 and 1 only |
| Internal height cap | 960 |
| Far DoF | off |
| Player lantern shadows | ON at High (Luke, 25 Nov: "no visual costs"); its cube map throws the wanderer's proxy and the props, never the terrain or undergrowth (`light_policy.gd` `LANTERN_CASTERS`). Do not switch them off to save frame time |

Saved preset is Cinematic; `dof_enabled` stays false. Stair: four lanterns only. Arch walkable: `ARCH_W` 1.16, `ARCH_Y0` 0.46.

## Static MultiMeshes

Every `MultiMeshInstance3D` that never moves (flora, dressing, props) gets `physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF` before it enters the tree, and so does a live pool rewritten from `_process` (moths, mist, glints, the Tether's links). `zz/interp_audit_test` reads every script under core, world, ui and autoload: the OFF line must sit within eight lines of the `MultiMeshInstance3D.new()`. The project runs physics interpolation, and an interpolated MultiMesh waits on the GPU when it is added: 12-20 ms for the first add of a frame, 2.4 ms on average in play, 10x the whole flora build. Off, an add is 6-37 us (measured in a side clone of the repository; its probe and notes never reached this tree).

## Periodic ticks

A timer that runs a system every P seconds (`_t -= dt; if _t <= 0.0: _t = P`) starts at `TickPhase.first(self, P)` and
resets with `_t = TickPhase.next(_t, P)` (`core/util/tick_phase.gd`). Started together and reset with `= P`, two dozen
half- and quarter-second ticks fired on one frame twice a second: that frame was the 1% low of half the perf tour's views
(fps pass, 20 Nov: once they were spread the tour's frames over 20 ms mostly went, t_reedholm's p99 12-20 -> 10 ms).

## Reference cycles (a long session's memory)

Never bind a RefCounted (a `SceneTreeTimer`, a `Tween`, a query object) into its own signal: `t.timeout.connect(f.bind(t))`
holds the timer in its own connection, so it is never freed. Use `CONNECT_ONE_SHOT` (the connection goes when it fires) or
bind an id instead. Sway's far-nap did this: 147 timers a second leaked while a camera was up, ~25 MB a minute, the 6 GB
Luke saw after long play (23 Nov; found with `tools/quit_probe.tscn -- --mode=watch --drop=...`: objects grew, nodes flat).
To check a change: `--mode=watch` prints the object count each second; a flat count over 20 s of standing is the bar.

## What their words actually mean

| They said | They meant | Not |
| --- | --- | --- |
| Remove stones around the bridge | Shrine ring menhirs + baked Posts/Piles | All world stone |
| Remove the crystal on the bridge | Shrine Heart + AltarLight only | EmberCrystals / CrystalLights |
| Random diamond lights | GlowShards octahedrons from `glimmers._scatter_shards` | Existing crystals |
| Delete all the glb stuff | Stop using rejected generated/Sketchfab meshes as levels | Wipe every glTF |
| Gothic | Window spots / hero lights | Bead-arch architecture |
| Deploy / pack | The app in Applications, by `tools/deploy_mac.sh` (24 Dec) | A pack left under `build/`, or a hand-assembled bundle |

If a request is ambiguous, prefer **runtime dress** over rebake, and prefer **hide/skip one node** over deleting a whole class of props.
