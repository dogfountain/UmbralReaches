# 4K at 144 fps: harness, baseline, plan (9 Dec, step 1)

Target (the lead, 9 Dec): output 3840x2160, every frame of the perf tour and of lift_probe's real-game run <= 6.94 ms: average >= 144,
1% low >= 130, no frame over 10 ms in steady state. Internal resolution may be lower (an upscaler), the look rules are binding
(`umbral-donts`: glow 0.62, bloom 0.06, HDR threshold 1.15, far DoF off, player lantern shadows off (the table; the game casts them on High since Luke's 25 Nov call: lever 4), the 960 cap as the
look reference).
Machine: M5 Max 40-core GPU, Metal 4, Godot 4.7.2, panel 1920x1080 at 144 Hz.

## 1. The harness

| Flag (zz/perf_tour.gd and tools/lift_probe.gd, code in zz/perf_out.gd) | What it does |
| --- | --- |
| `--out=3840x2160` | the root viewport renders at 3840x2160 (content scale VIEWPORT, `Settings.output_force`, read by `Zone._apply_output`) inside the 1080p window: the whole 3D, upscale, post, grade and UI cost of a 4K frame |
| `--out-window` | a real 3840x2160 borderless window instead (a titled window is clamped by macOS to 3840x937). Its presents are held at 144 Hz: frame time cannot read under 6.94 ms there; GPU (HUD) only |
| `--upscale=bilinear\|fsr\|fsr2\|metalfx_spatial\|metalfx_temporal\|nearest` | `Viewport.scaling_3d_mode` (default, and sweep `game`: left as `Zone._apply_render_scale` sets it: MetalFX spatial at a 4K output on Metal since stream D; until 10 Dec the harness forced FSR 1 here). Every `PERF4K` line names `[mode scale WxH]` |
| `--rows=N` / `--scale=F` | internal rows / the scale itself (default the game's own, its 960-row cap) |
| (no flag) | the perf tools skip the New Game opening themselves (`Engine` meta `no_opening`, read by `Story._play_opening` in debug builds; `--no-opening` still works). Before 10 Dec a run without `--no-opening` on a HOME with no save measured the opening's letterbox and sky (r_meadow 1,295 draws instead of ~3,000) |
| `--mip-bias=F` | `Viewport.texture_mipmap_bias` A/B |
| `--uncapped` | vsync off, `max_fps` 0, held every frame (prints `PERFOUT pacing was reset` if anything changes it), window always on top |
| `--sweep=game:960,fsr:1440,metalfx_temporal:1280,...` (perf_tour) | every point once per upscaler:rows, back to back, one load |
| output | `PERF4K <view> avg .. p50 .. p99 .. 1%low .. worst .. over 6.94/8.33/10 ms: a/b/c of n` per window; lift_probe: `PERF4K lift_all` / `lift_5s+`; `PERFWIN` lines carry wall times |
| GPU ms | `MTL_HUD_ENABLED=1 MTL_HUD_LOG_ENABLED=1` on the run, then `python3 zz/perf_hud.py <log>`: per window GPU mean/p95/max, and `ATTRIB-GPU` per feature (on minus off). Matched by wall time now (the frame-number match was hundreds of frames off) |
| shadow-filter stills | `zz/move_char_shot.gd --shadow-filter=0..5 --key-angular=0.42 --atlas=N --taa` |

```sh
# the four runs of this baseline (each one process, windowed, through the capture queue)
MTL_HUD_ENABLED=1 MTL_HUD_LOG_ENABLED=1 GUARD_RSS_GB=12 tools/run_capture.sh godot --path . res://zz/perf_tour.tscn -- \
  --points-only --out=3840x2160 --uncapped --clean-quit > base.log 2>&1                      # every view, shipped settings at 4K
... res://zz/perf_tour.tscn -- --points-only --only=t_hearthward,t_lastlight,r_summit_back,fr_lanternwood,fr_drowned_nave,r_thorn_deep,r37_lake,r_orchard_save \
  --out=3840x2160 --uncapped --sweep=game:960,bilinear:960,fsr:1440,bilinear:2160,metalfx_temporal:720,metalfx_temporal:960,metalfx_temporal:1280,metalfx_temporal:1440,metalfx_spatial:1080,fsr2:1080,fsr2:1440 --clean-quit
... res://zz/perf_tour.tscn -- --points-only --only=t_hearthward,r_meadow --attrib --reps=3 --out=3840x2160 --uncapped --clean-quit
... res://tools/lift_probe.tscn -- --loading --no-opening --out=3840x2160 --uncapped --seconds=70 --budget=10
python3 zz/perf_hud.py base.log
```

What works and what does not (measured):

| Question | Answer |
| --- | --- |
| A 3840x2160 window on the 1080p panel | titled: clamped to 3840x937; borderless: 3840x2160 drawable, presents held to 6.90 ms |
| Godot's GPU timer (`viewport_get_measured_render_time_gpu`) on Metal 4.7.2 | reads 0.000 always. `_cpu` reads garbage (851 ms) after a scaling-mode change |
| Metal HUD log (`MTL_HUD_LOG_ENABLED`) | works: per-frame GPU ms on stderr. Short windows (2 s attrib pairs) are noisy where pipelines compile |
| Uncapped frame time on this Mac | **not always honest**: in the 21:50 sweep run frames ran 4-6 ms; in every later run (also with the window on top, max_fps 0 and vsync off held every frame) macOS held presents to the panel's 144 Hz (p50 6.93 in every light view). So "over 6.94" counts are inflated by jitter around 6.94 in those runs; use the 8.33/10 ms counts, the 1% low and the HUD GPU ms for headroom. Probable cause: the compositor's drawable back-pressure while the display is awake (the sweep ran while it was likely asleep); not proven |
| Screen locked (10 Dec from ~00:00: `ioreg -n Root -d1 -a \| grep -A1 CGSSessionScreenIsLocked` -> true) | no `metal-HUD:` lines at all (libMTLHud loads, nothing is composited) and presents held to ~120 Hz (8.33 ms): every HUD and frame-time number taken locked is invalid; use the locked-screen method below. Not the env or the guard's tee (an NSLog through the same `> >(tee) 2>&1` path arrives). AC power, no thermal or low-power state |
| Xcode / xctrace Metal System Trace headless | not tried (needs a GUI session for the trace template and is not scriptable from the agent) |

### The locked-screen method (GPU ms without the HUD)

`ioreg -r -c AGXAccelerator` reports the driver's `Device / Renderer / Tiler Utilization %` whether or not the screen is locked.
`zz/perf_util.py` samples it every ~120 ms around the run and averages it per `PERFWIN` window (wall times, first 0.5 s
skipped): **gpu ms = device % x mean frame interval**. With frames held to 8.33 ms that is the GPU time per frame while the GPU
is faster than the hold; a view whose frames run past 8.33 ms at high utilisation is GPU-bound. The counters cover the whole GPU
(another window or bake running counts too: the capture queue keeps windows apart, headless bakes are not). The HUD method stays
the reference once the screen is unlocked.

```sh
MTL_HUD_ENABLED=1 MTL_HUD_LOG_ENABLED=1 GUARD_RSS_GB=12 python3 zz/perf_util.py run run.log -- tools/run_capture.sh godot --path . \
  res://zz/perf_tour.tscn -- --points-only --only=<views> --seconds=4 --out=3840x2160 --uncapped [--sweep=game,fsr:960] --clean-quit
python3 zz/perf_util.py report run.log      # again later; python3 zz/perf_hud.py run.log too once the screen is unlocked
```

First run (10 Dec ~01:40, screen locked, frames held at 8.33-8.4 ms; `metal-HUD:` lines 0; the window reported 144 Hz). 4K output,
4 s per view. `game` is the shipped path, now MetalFX spatial from 960 rows (stream D). `metalfx_spatial:960` is the same
configuration again, run later in the same view, so it is the repeat. Draws at r_meadow are 3,004-3,083: the opening is skipped.

| view | game (MetalFX 960) | repeat (MetalFX 960) | fsr:960 (old path) | native bilinear:2160 | native frame ms |
| --- | --- | --- | --- | --- | --- |
| r_meadow | 5.55 | 5.34 | 5.59 | 7.25 | 8.86 |
| r_spawn_north | 4.16 | 4.92 | 5.61 | 10.39 (100 %, GPU-bound) | 10.39 |
| r37_lake | 4.05 | 4.18 | 4.04 | 9.02 | 9.37 |
| t_hearthward | 2.27 | 4.61 | 3.06 | 8.42 | 9.87 |

(gpu ms = device % x frame interval, ~27 samples per view)

- **Validation.** Native 2160 reads 1.7-6 ms above 960 rows in every view, and spawn_north pins at 100 %. That matches
  section 3's +3.0-4.3 ms in sign and size.
- **Noise.** A repeat of the same configuration moves 0.1-0.8 ms, and 2.3 ms once (hearthward, where `game` ran first after
  the move). Treat a single 4 s view as +/-1 ms, so it only resolves differences of about 2 ms. For a 0.3 ms lever, use several
  views, longer `--seconds`, or wait for the HUD.
- **Stream D's re-time.** MetalFX spatial vs FSR 1 at 960 rows: the mean of game and repeat against fsr is meadow -0.1,
  spawn_north -1.1, lake +0.1, hearthward +0.4 ms. That is equal within this method's noise, consistent with section 3's "same
  pass cost". The HUD re-time is still owed for a sub-ms answer.
- Log, samples and stills: `/private/tmp/claude-501/s/139863617463/scratchpad/k4/runs/util1.log` (`.util`) and
  `/private/tmp/claude-501/s/139863617463/scratchpad/k4/shots3/`.

## 2. Baseline at 3840x2160 (shipped settings: Balanced, FSR 1 from 960 rows)

Frame stats are the real frame delta; GPU is the Metal HUD mean; CPU columns are the tour's own (scripts = every _process/_physics_process,
render-cpu = the render thread's CPU). Paced runs: see above.

### Sweep run (unpaced), the 8 heavy views, shipped config (game:960)

| view | fps | 1% low | p50 | p99 | worst | >6.94 | >10 / n | scripts | render-cpu | GPU | draws |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t_hearthward | 130.4 | 70.9 | 7.57 | 9.42 | 23.5 | 522 | 4/522 | 2.56 | 3.92 | 6.85 | 2861 |
| t_lastlight | 171.6 | 113.8 | 5.76 | 7.09 | 11.3 | 11 | 2/687 | 1.74 | 2.91 | 5.50 | 1749 |
| r37_lake | 178.5 | 126.0 | 5.58 | 6.74 | 10.5 | 6 | 2/715 | 1.69 | 2.55 | 5.49 | 1656 |
| fr_lanternwood | 169.4 | 102.7 | 5.80 | 7.86 | 12.7 | 13 | 3/678 | 1.76 | 2.90 | 5.57 | 1975 |
| fr_drowned_nave | 183.3 | 123.9 | 5.40 | 6.62 | 12.0 | 5 | 1/734 | 1.59 | 2.82 | 5.20 | 2052 |
| r_summit_back | 179.8 | 109.1 | 5.45 | 6.87 | 13.4 | 7 | 2/720 | 1.53 | 2.68 | 4.07 | 1844 |
| r_thorn_deep | 226.5 | 117.4 | 4.40 | 6.60 | 19.8 | 6 | 1/907 | 1.60 | 2.05 | 4.24 | 893 |
| r_orchard_save | 237.9 | 129.6 | 4.00 | 6.26 | 11.1 | 8 | 1/952 | 1.93 | 2.05 | 3.69 | 1288 |

(The first window at each view had fewer draws than the later configs at the same view: orchard 1288 vs 2087, thorn 893 vs 2015;
streaming was still filling. Read orchard/thorn from the bilinear:960 row: 5.34 / 5.06 ms p50.)

### Every view (run `base`, 48 views)

Paced at 144 Hz by macOS (section 1): fps 144 means "held"; read the 1% low, worst, >10 ms and GPU. 5 of 48 views under 144 average,
**all 48 under 130 for the 1% low**, 11 with a frame over 10 ms (single 19-23 ms frames: downs_w_n, glade, rim, chapel, mere: not GPU).
GPU median 5.5 ms, max 7.1 (hearthward). The 14 worst:

| view | fps | 1% low | p99 | worst | >10 / n | scripts | render-cpu | GPU | draws |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t_hearthward | 119.9 | 99.5 | 9.76 | 10.29 | 3/480 | 2.65 | 3.94 | 7.11 | 2814 |
| r_meadow | 124.6 | 102.5 | 9.54 | 10.17 | 1/499 | 2.43 | 4.02 | 6.57 | 3058 |
| r_spawn_north | 136.6 | 104.1 | 8.95 | 11.82 | 1/547 | 2.38 | 3.61 | 6.45 | 2855 |
| r_downs_w_n | 143.2 | 80.1 | 8.29 | 19.50 | 3/573 | 1.82 | 2.18 | 5.11 | 1533 |
| r_thorn_edge | 143.4 | 100.1 | 8.48 | 11.77 | 3/574 | 2.14 | 3.05 | 6.48 | 2741 |
| r37_marches | 143.5 | 107.0 | 8.41 | 11.46 | 2/575 | 1.87 | 3.19 | (HUD gap) | 2375 |
| r_glade | 143.6 | 93.4 | 7.93 | 22.93 | 1/575 | 2.23 | 3.13 | 5.74 | 2209 |
| r_thorn_deep | 143.6 | 104.7 | 8.98 | 10.36 | 2/575 | 1.94 | 2.77 | 6.12 | 1883 |
| r34_mere | 143.7 | 94.2 | 8.02 | 21.72 | 1/576 | 1.89 | 3.07 | 6.20 | 2159 |
| r_chapel | 143.7 | 96.5 | 7.87 | 21.73 | 1/575 | 1.97 | 2.77 | 5.56 | 2521 |
| r_rim | 143.7 | 96.8 | 7.90 | 20.92 | 1/576 | 1.71 | 2.11 | 4.69 | 1495 |
| r_downs_w_w | 143.8 | 120.8 | 7.93 | 8.81 | 0/576 | 2.08 | 3.11 | 6.95 | 2545 |
| r_road | 143.9 | 122.5 | 7.96 | 8.64 | 0/576 | 2.15 | 3.41 | 5.69 | 2579 |
| r_orchard_save | 144.0 | 120.8 | 7.82 | 9.66 | 0/576 | 1.92 | 1.93 | 5.37 | 1309 |

Full per-view lines: the run's log (`PERF4K` lines); video memory at the end 7,071 MB, heap 3,673 MB, 114,588 nodes (4K buffers add little: J's 1080p figure was 7.3-7.5 GB).


### lift_probe at the wake (4K, shipped config, 70 s, unpaced)

| window | avg | fps | p50 | p99 | 1% low | worst | >6.94 / >8.33 / >10 | GPU |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0-70 s | 7.31 | 136.7 | 7.25 | 9.36 | 97.2 | 25.3 | 5548 / 1309 / 27 of 9571 | 6.63 |
| 5-70 s | 7.31 | 136.8 | 7.25 | 9.29 | 97.0 | 25.3 | 5157 / 1172 / 25 of 8892 | 6.63 |

The two 25 ms frames are at 21.56 s and 53.56 s: **32.0 s apart, the F0 (a) period is still there** after the far-shadow fix.

### Bosses (4K, fight 8 s each)

Paced run (fps 144 = held); GPU from the HUD. The process aborted on quit after the last window (the known T6 teardown abort).

| fight | fps | 1% low | p99 | worst | >8.33 / >10 / n | scripts | render-cpu | GPU | draws |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| bone_abbot | 140.5 | 56.5 | 12.9 | 22.4 | 47 / 22 / 1124 | 2.02 | 2.62 | 5.23 | 1392 |
| thornwarden | 142.4 | 105.5 | 8.5 | 11.6 | 17 / 3 / 1140 | 2.32 | 3.58 | 6.30 | 2517 |
| ascended_warden (fight not begun) | 143.9 | 109.5 | 7.8 | 21.4 | 2 / 1 / 1151 | 1.56 | 2.11 | 4.64 | 1194 |
| r37_hierarch | 144.0 | 116.0 | 8.1 | 9.8 | 8 / 0 / 1152 | 1.79 | 2.26 | 4.89 | 1305 |
| r37_anchoress | 145.4 | 126.4 | 7.7 | 8.5 | 1 / 0 / 1164 | 1.68 | 2.25 | 4.94 | 1485 |

Pull frames 12.5-23.0 ms (warden 17.7, anchoress 23.0). The Abbot fight's 22 frames over 10 ms with GPU 5.2: CPU-side (18 "other" slow frames), not fill.


## 3. Cost curve: internal rows and upscaler at 3840x2160 output (sweep, 7 views, means)

| config | internal | fps | 1% low | p50 | p99 | GPU | draws |
| --- | --- | --- | --- | --- | --- | --- | --- |
| FSR 1 (shipped) | 1707x960 | 177.1 | 109.1 | 5.71 | 7.31 | 5.27 | 1861 |
| bilinear | 1707x960 | 175.9 | 105.5 | 5.69 | 7.20 | 5.14 | 2014 |
| MetalFX spatial | 1920x1080 | 168.1 | 112.8 | 5.94 | 7.25 | 5.56 | 2026 |
| FSR 1 | 2560x1440 | 151.2 | 107.9 | 6.62 | 8.01 | 6.60 | 2045 |
| FSR 2 | 1920x1080 | 149.2 | 106.5 | 6.70 | 8.47 | 6.56 | 2647 |
| FSR 2 | 2560x1440 | 128.4 | 97.2 | 7.86 | 8.89 | 7.85 | 2658 |
| MetalFX temporal | 1280x720 | 135.3 | 72.3 | 7.34 | 9.98 | 7.15 | 2662 |
| MetalFX temporal | 1707x960 | 132.9 | 80.5 | 7.49 | 9.69 | 7.32 | 2653 |
| MetalFX temporal | 2276x1280 | 124.2 | 68.6 | 8.00 | 10.26 | 7.96 | 2650 |
| MetalFX temporal | 2560x1440 | 117.0 | 78.9 | 8.55 | 10.39 | 8.53 | 2651 |
| native (bilinear 1:1) | 3840x2160 | 110.4 | 99.6 | 9.39 | 10.24 | 9.41 | 2044 |

- GPU grows ~0.64 ms per internal megapixel (5.14 at 1.64 MP -> 9.41 at 8.29 MP); **~4.1 ms of the 4K GPU frame does not depend on the
  internal resolution** (shadow maps, vertex work on 2.4 M primitives, volumetric fog froxels, sky, compute particles, the 4K output passes).
  So "the frame is mostly fill" (DECISIONS) no longer holds at 960 rows: halving the pixels again would buy ~1 ms.
- The 4K output itself (same 960 internal, 4K vs 1080 output, run `ref1080b`): +0.3 to +0.6 ms GPU (grade ColorRect, FSR, UI at 4K).
- **MetalFX temporal is unusable at 4K output in Godot 4.7.2**: a ~7 ms floor whatever the internal size (720 rows: 7.15 ms GPU in every
  view, 7.1-7.2 ms p50), the same on a near-empty scene (probe: native 4K 2.15 ms GPU, MetalFX temporal at 50 % 9.2, at 100 % 9.7; at
  1080p output it costs ~0.1 ms). Also +600-800 draws (the motion-vector pass) and 1% lows of 60-90. Engine-side; not fixable in project code.
  At a 1080 output it also printed `ERROR: Parameter "uniform_set" is null` (draw_list_bind_uniform_set) 3,060 times in 20 s (none at 4K).
- FSR 2 at 1080 rows: +1.3 ms GPU over FSR 1 at 960 and the same +600 draws (motion vectors), 1% low unchanged. FSR 2 is the only temporal
  path that fits; it is the price of a temporal resolve.
- MetalFX spatial at 1080 rows costs the same as FSR 1 at 960 (+0.3 ms GPU for 27 % more pixels): the cheapest quality step.
- Native 4K (the stretch goal) needs ~4.3 ms more GPU than the shipped frame: out of reach without first taking ~3 ms out of the fixed part.
- Engine TAA and a temporal upscaler are never on together (FSR 2 / MetalFX temporal are their own TAA: `Zone._apply_aa` and
  `zz/perf_out.gd` switch use_taa off under them). Engine TAA at 960 rows: +0.4 to +1.2 ms frame. Decision for the campaign: **FSR 1 (or
  MetalFX spatial), no temporal path**; FSR 2 is the fallback (+1.3 ms) if a temporal resolve is ever needed. TAA does not fix the coat
  dither (section 4).

## 4. Attribution at 3840x2160 (shipped config; ms, + = what the feature costs)

At r_meadow (frame ~7.6 ms, GPU 6.6, draws 3,050, 628 positional lights), 3 on/off pairs each. "frame" = the median pair of real frame
times (the off state cannot read under 6.94 ms in a paced run, so costs over ~0.6 ms read low there: use GPU); "GPU" = Metal HUD on minus off.
Hearthward's pass was killed by the memory guard (other agents' runs on the machine took all Godot+Blender over 16 GB); its re-run (`--only=t_hearthward --attrib=t_hearthward --feat=...`) was refused at boot by a parse error in another stream's half-edited `core/world/realm/flora_emit.gd` (`UNDER_CELL`, 10 Dec 00:10): not measured. At hearthward the GPU is 6.9-7.1 and the render thread 3.9: expect the same parts (flora, lights, shadow draws) plus the Village (+0.34 GPU at meadow).

| feature (off = removed) | frame ms | GPU ms | where the cost is |
| --- | --- | --- | --- |
| native rows (2160 vs 960) | +4.21 | +3.00 | fill |
| flora (all) | +0.32 (capped) | +1.45 | GPU: undergrowth +0.60, leaf cards +0.50 |
| shadow: every caster (9,710) | +0.81 | +0.25 | render thread (shadow-pass draws) |
| point/spot lights (628) | +0.81 | +0.45 | both |
| render scale 50 % (960 -> 480 rows) | +0.63 | +0.75 | fill: halving the pixels again buys < 1 ms |
| lights: player (2) / lantern shadow | +0.56 / +0.48 | +0.21 / +0.05 | the lantern's cube shadow is render-thread work (6 passes), not GPU |
| shadow: other casters (6,105) | +0.54 | +0.27 | render thread |
| RealmLore | +0.50 | +0.50 | (its meshes in view: one of the heavy parts) |
| moon shadow | +0.49 | +0.39 | both |
| Player | +0.46 | +0.30 | |
| Village | +0.39 | +0.34 | |
| shadow: player (55) | +0.36 | -0.24 | render thread |
| undergrowth range x0.65 / density 60 % | +0.25 / +0.20 | +0.48 / +0.27 | GPU |
| particles (529) | +0.22 | -0.02 | CPU (node/instance updates) |
| HollowLantern | +0.22 | +0.18 | |
| **moon filter q3 (vs shipped q1)** | **+0.21** | **+0.16** | the dither fix (below) |
| FSR 1 (vs bilinear) | +0.15 | +0.19 | the 4K upscale pass |
| grade (4K ColorRect) | +0.14 | +0.37 | runs at OUTPUT resolution |
| motion blur (camera at rest: hidden) | +0.12 | +0.03 | |
| engine TAA | +0.36 | (compile noise) | +1.24 median in the earlier paced pass |
| sky background, glow, volumetric fog, fog grid, mesh LOD x2, moon atlas 2048 | 0.00-0.11 each | <= 0.08 | the post stack and fog cost nothing at 960 rows |
| moon filter q2 / q4 / q0 | -0.02 / 0.00 / -0.01 | noise | |

The binding look knobs (glow, bloom, HDR threshold, far DoF) are not where the time is: glow +0.02, fog 0.00. Nothing to gain by touching them.

### The wanderer's screen-door dither (agent M; directional soft-shadow filter, `LightPolicy.MOON_FILTER` = [1, 1, 1])

Stills: `zz/move_char_shot.tscn --bows --body --only=breath,death_a --dist=2.4 --shadow-filter=N` (shots/char_k4f*_breath_back.png),
the upper coat / mantle from behind in the bend, zoomed 2x:

| filter (RenderingServer.ShadowQuality) | dither | look |
| --- | --- | --- |
| 1 very low (shipped) | strong screen-door over the mantle, sleeves, satchel | - |
| 2 low | faint pattern still visible | soft |
| **3 medium** | **gone** | soft, as authored |
| 4 high | gone | same as 3 |
| 0 hard | gone | hard stair-stepped self-shadow edges (a look change) |
| 1 + engine TAA | **still there** (the filter noise is screen-stable: TAA has nothing to average) | - |
| 1, key angular 0.42 (the game moon's softness) | weaker, a speckled band under the collar remains | - |
| **3, key angular 0.42** | **gone** | soft |

Cheapest fix: `MOON_FILTER = [3, 3, 3]` (`core/world/light_policy.gd:267`). Its cost at 4K: **+0.21 ms frame / +0.16 ms GPU** (meadow, 3 pairs; the old comment "2 low costs 1-2.6 ms" in `light_policy.gd` is not what 4K at 960 rows pays). The studio was also shot with the moon's angular 0.42 (rows above): q3 still the cheapest clean one. Stream C confirms on an in-game still.

## 5. The ranked plan (gap: worst view hearthward p50 7.6-8.3 ms, meadow 7.9, spawn_north 7.2-7.4; 1% lows 70-130; the 25 ms frame every 32 s)

Where the frame goes at the worst views (4K, shipped): GPU 6.6-7.1 ms, render thread 3.6-4.0 ms, main thread scripts 2.4-2.7 ms (+ physics
on its own thread). The frame runs at max(GPU, render thread, main) plus the sync: the GPU is the limit, the render thread the next
one. Needed: about -1.5 ms GPU at hearthward/meadow for p50 <= 6.94, and ~-2.5 ms (to ~5.5 ms) for a 1% low >= 130 (the frame jitter
is ~1.5 ms), plus every spike over 10 ms gone. Expected gains are from the tables above (4K, 960 rows); "risk" is to the look rules.

| # | lever | expected at 4K | risk to the look | files / settings |
| --- | --- | --- | --- | --- |
| 1 | **Spikes**: the 25 ms frame every 32.0 s (lift_probe 21.56 / 53.56 s: F0 (a) is still there after the far-shadow fix), the single 19-23 ms frames in 11 of 48 views, BOSSWARM 7-15 ms steps, pull frames 12-27 ms | removes the >10 ms frames and most of the 1% low gap | none | `tools/lift_probe.gd --time=far_shadow.gd,moon_course.gd` then `perf_tour --hitches --probe` at glade/rim/chapel/mere; `core/world/realm/far_shadow.gd`, `core/world/night_life/moon_course.gd`, `core/world/boss_arena.gd` |
| 2 | **Flora GPU**: undergrowth (range, density, fade), leaf cards | up to -1.45 ms (all); undergrowth range x0.65 -0.48, density 60 % -0.27 | medium: Luke's density; 26 Nov flora pass found no free cut at 1600x1000 | `core/world/realm/flora_*.gd`, `realm_foliage.gdshader`, `umbral-culling` rules (do not zero margins) | **10 Dec, stream B: no pixel-neutral flora cut found.** (a) 2x2 undergrowth cells: MultiMeshes 46,749 -> 29,917, draws -40 to -100, but prims +7-19 % (the cells cull 17 m later, so more collapsed plants run the vertex shader); fps -1 to -4 % at native rows (screen locked: counts valid, ms indicative); reverted. (b) Alpha-hull trim of the ground cards: the empty texels lie between the blades, a mip-safe row trim keeps 91-100 % of the area; not done. (c) Grass `cn` smaller chunks: ~30k collapsed triangles a view to win: not worth it. What is left costs pixels: range, density, or lighting per fragment (lever 3) |
| 3 | **Positional lights** (628 in view at meadow): visibility_range + distance fade per class, fewer shadowed omnis, cluster limit | up to -0.45 GPU / -0.8 frame | low if faded past ~60 m (froxel streak note in light_policy) | `core/world/light_policy.gd` (classes, `realm_pass`), `limits/cluster_builder/max_clustered_elements` |
| 4 | **Shadow-pass draws** (render thread): every caster -0.8 frame; other casters 6,105 (-0.54); player 55 (-0.36); the lantern's cube map -0.48 frame (GPU 0.05) | -0.5 to -1.0 ms of render thread | low: caster masks / LOD-1 shadow proxies, `cast_shadow` off on small far props; the lantern cube shadow is Luke's 25 Nov choice on High (the donts table says "Player lantern shadows: off": the two disagree, the lead decides) | `core/world/light_policy.gd` (LANTERN_CASTERS, MOON_PROXY_LAYER), `core/player/wanderer_lantern.gd`, `--casters` in perf_tour to list them |
| 5 | **Draw calls / render-thread CPU** (2,800-3,050 draws, 47k MultiMeshes, 3.9-4.0 ms render-cpu at towns): merge flora chunks per kind, visibility ranges on town dressing, occlusion culling (`rendering/occlusion_culling/use_occlusion_culling` + baked occluders in towns) | -0.5 to -1.5 ms render thread; only pays once the GPU is under it | low-medium (fade/pop: `umbral-culling`) | `core/world/static_draws.gd`, `core/util/mesh_merge.gd`, `core/world/realm/flora_emit.gd` (F2g), Village / RealmLore dressing |
| 6 | **Moon soft filter q1 -> q3** (the coat dither) | **+0.16 GPU / +0.21 frame** (a cost, not a gain) | fixes Luke's artefact | `core/world/light_policy.gd:267` `MOON_FILTER := [3, 3, 3]` |
| 7 | **Upscaler**: keep FSR 1 at 960, or MetalFX spatial at 1080 rows for the same cost (+0.3 GPU, 27 % more pixels). MetalFX temporal: reject (7 ms floor at 4K in 4.7.2). FSR 2: +1.3 ms, only if a temporal resolve is wanted. Engine TAA: +0.4 to +1.2, does not fix the dither: off | 0 / +0.3 | MetalFX spatial needs a still review (sharpening: no RCAS control) | `core/world/zone.gd` `_apply_render_scale` / `_apply_aa`, `autoload/settings.gd` (an upscaler choice; `render_height_cap` stays 960 = the bound), `ui/settings_menu.gd` (Anti-Aliasing / Render Scale rows; a "4K output" row: `native_output` is the 4K path today, off by default: a 4K screen then renders 1080 and blits, -0.3 to -0.6 ms) |
| 8 | **Grade at output resolution**: the ColorRect runs on 8.3 MP at 4K; the pre-tonemap CompositorEffect path (`grade_hdr.gd`, `umbral/rendering/grade_pre_tonemap`) runs at 960 rows | -0.2 to -0.3 GPU | the grade's masks read a 2.2-gamma stand-in (zone.gd note): a look review | `core/world/zone.gd` `_apply_grade_path`, `world/post/grade_hdr.gd` |
| 9 | **Scripts on the main thread** (2.4-2.7 ms at towns; 260 processing parts, Village +0.39, RealmLore +0.5, particles +0.22) | -0.5 to -1.0 main thread (pays once the GPU is under it) | none | F5 list; `--blame`, `--feat=proc_`; the parts in the table |
| 10 | Shadow atlas / moon reach (atlas 1024 vs 2048: 0.05; r29 setup 0.07): nothing to gain | 0 | - | - |
| 11 | Post stack (glow, bloom, fog, volumetric fog grid, sky, motion blur): 0.00-0.11 ms each | 0 | binding knobs | leave |
| 12 | Native 4K (stretch goal) | +3.0 to +4.3 GPU | - | only after 1-5 have taken ~4 ms out |

Engine/project settings checked: `driver/depth_prepass/enable.macos=false` stays (26 Nov: on was worse); `thread_model=2` keep (render-cpu
runs beside the main thread; its "experimental" warning is printed every boot); `mesh_lod` threshold x2 bought 0.03 ms (LOD is not the cost);
`vram_compression/import_etc2_astc=true` already; pipeline cache on (only 1 canvas + 1 specialization compile after the lift).
Godot's `--print-fps` / visual profiler: the visual profiler's GPU side uses the same timestamps that read 0 on Metal: no use.
Libraries: none needed. MetalFX is built in (and rejected for temporal); FSR 1/2 built in; Metal HUD (`MTL_HUD_*`) is the GPU timer.

## 6. Parallel streams (file ownership)

Each stream owns its files; none edits another's. Every stream measures with the harness above (one batched run per change set) and logs in `docs/DECISIONS.md` (append only).

| stream | owns | does |
| --- | --- | --- |
| A spikes | `core/world/realm/far_shadow.gd`, `core/world/night_life/moon_course.gd`, `core/world/boss_arena.gd`, `core/enemy/boss_kit.gd` | the 32 s 25 ms frame, BOSSWARM / pull frames, the 19-23 ms single frames (name them with `--hitches --probe`) |
| B flora | `core/world/realm/flora_*.gd`, `realm_flora.gd`, flora shaders (`*foliage*.gdshader`, `flora_*.gdshader`) | lever 2 and the flora half of lever 5 (chunk merge) |
| C lights and shadows | `core/world/light_policy.gd`, `core/world/lighting_quality.gd`, `core/player/wanderer_lantern.gd`, `project.godot` [rendering] lights_and_shadows keys | levers 3, 4, 6 (MOON_FILTER [3,3,3] + the in-game still of the wanderer from behind) |
| D upscaler and output | `core/world/zone.gd` (`_apply_output`, `_apply_render_scale`, `_apply_aa`, `_apply_grade_path`), `autoload/settings.gd`, `ui/settings_menu.gd`, `world/post/*` | levers 7, 8: upscaler choice, 4K output default, grade at internal res, presets; stills vs 960p |
| E draws and scripts | `core/world/static_draws.gd`, `core/util/mesh_merge.gd`, village / lore / wayside dressing (`core/life/village/*`, `core/world/realm/realm_lore.gd`, `lore/*`), F5 tick scripts outside A-D | levers 5 (non-flora) and 9 |
| harness | `zz/perf_out.gd`, `zz/perf_tour.gd`, `zz/perf_hud.py`, `tools/lift_probe.gd`, `zz/move_char_shot.gd` | the lead's; streams only call them |

## 7. Not measured, and why

| what | why |
| --- | --- |
| honest uncapped frame times in most runs | macOS held presents to 144 Hz in every run after 22:15 (not occlusion: the window was on top; not Godot: max_fps 0 / vsync off checked every frame). GPU from the HUD, CPU from the tour's stamps instead |
| hearthward attribution | the memory guard killed the pass (all Godot + Blender over 16 GB, other agents' runs); the re-run hit another stream's parse error in `flora_emit.gd` |
| a second full `base` run (repeat) | same parse error; spread from the sweep vs base below |
| Xcode Metal frame capture / Instruments Metal System Trace | GUI tools; `xctrace record --template "Metal System Trace"` needs a signed, launched app and a session: not run headless here |
| per-pass GPU split (shadow vs opaque vs post) | no timestamps on Metal in 4.7.2; only on/off pairs |
| MetalFX temporal's 7 ms | engine side (4.7.2); not traced |
| repeat spread | sweep vs base, same views, shipped config, GPU: hearthward 6.85 / 7.11 (4 %), lastlight 5.50 / 5.18 (6 %), lake 5.49 / 5.29 (4 %), nave 5.20 / 5.38 (3 %); summit 4.07 / 4.87, lantern 5.57 / 7.06, thorn 4.24 / 6.12 moved > 10 % (the sweep's first window at a view was still streaming; HUD lines over a compile) |
| the coat dither in the game (not the studio) | studio only (angular 0 and 0.42); the game's 1024 atlas and cascade reach differ: the in-game still is stream C's acceptance test |

## 8. Re-run without `--psolog` (10 Dec, stream A; supersedes the hitch numbers above)

**Every hitch figure taken with `--psolog` is void.** On a frame that compiled, the compile log (zz/pso_watch.gd) re-keyed
every instance in view: ~40 ms of script landing in the next frame's delta, outside the tour's scripts column. It made the
"45-76 ms boss pull frames" and most single 19-63 ms frames after a compile. Spec compiles themselves cost no frame time
(zz/spec_probe: worst 9-10 ms with spec+7); only a draw compile (instance transparency on a never-blended material) stalls.

The screen was locked (presents held near 8.33 ms, section 1), so the p50 is the pacing, not the GPU; spikes are judged
against each view's own p50. All 48 views, `--points-only --no-opening --loading --out=3840x2160 --uncapped --hitches=20
--clean-quit` (MetalFX spatial 0.444): mean p50 8.29 ms, max 8.74; **one view with a frame over 2x its p50**
(r_downs_w_w, 24.6 ms); every other view's worst is 9.6-11.2 ms (1% lows 93-105 fps; r_downs_w_w 77). Between the views (not in a window) one 97.3 ms frame:
the staged Thornwarden's first build beside the henge (95 ms of script in one frame, deferred work of its rig: no
BOSSWARM line, so not BossArena._warm_step's own time); a player walking past the Thornwood edge meets it. Open.

Bosses, same flags plus `--bosses --fight-secs=8 --hitches=15`: approach worst 10.3-13.9 ms, pull worst 10.3-13.0 ms,
0 frames over 16 ms in any approach, pull or fight; in-play compiles 18 (canvas 1, surface 2, spec 15), none in a slow frame.
Moments (`--moments`): fades (five foes killed, a reveal faded in by the lens) worst 10.5 ms, no draw compile; the fight's
15-22 ms frames carry no compile and no script cost (the frame's "pre" time: present back-pressure on the locked screen).

| view | p50 | p99 | worst | 1% low fps | >10 ms / n | frames > 2x p50 |
|---|---|---|---|---|---|---|
| r_spawn_west | 8.16 | 9.55 | 10.70 | 101.1 | 1/480 | 0 |
| r_orchard_save | 8.52 | 9.50 | 9.85 | 103.7 | 0/480 | 0 |
| r_downs_w_n | 8.23 | 9.99 | 10.55 | 97.3 | 4/481 | 0 |
| r_downs_w_e | 8.09 | 9.68 | 10.06 | 101.2 | 1/481 | 0 |
| r_downs_w_s | 8.12 | 9.88 | 10.30 | 99.5 | 3/481 | 0 |
| r_downs_w_w | 8.47 | 9.95 | 24.57 | 77.1 | 3/479 | 1+ (worst 24.6) |
| r_thorn_edge | 8.09 | 9.82 | 10.27 | 99.4 | 3/481 | 0 |
| r_thorn_deep | 8.28 | 10.04 | 10.73 | 96.8 | 6/480 | 0 |
| r_thorn_in | 8.41 | 9.80 | 10.23 | 100.1 | 2/480 | 0 |
| r_glade | 8.20 | 10.39 | 10.67 | 95.5 | 19/481 | 0 |
| r_meadow | 8.34 | 10.58 | 10.60 | 94.4 | 16/477 | 0 |
| r_fen | 7.99 | 9.92 | 10.06 | 100.1 | 3/480 | 0 |
| r_road | 8.48 | 9.66 | 10.77 | 100.4 | 1/480 | 0 |
| r_spawn_north | 8.18 | 9.63 | 10.43 | 101.5 | 1/480 | 0 |
| r_tavern_in | 8.16 | 9.99 | 10.15 | 99.2 | 3/480 | 0 |
| r_rim | 8.38 | 9.66 | 10.16 | 101.8 | 1/481 | 0 |
| r_crag | 8.53 | 9.92 | 10.62 | 98.8 | 3/481 | 0 |
| r_summit | 8.72 | 9.75 | 10.04 | 101.1 | 1/480 | 0 |
| r_summit_back | 8.69 | 9.67 | 10.10 | 102.0 | 1/481 | 0 |
| r_henge | 8.65 | 9.65 | 10.17 | 101.1 | 2/480 | 0 |
| r_barrows | 8.59 | 9.81 | 10.23 | 99.9 | 3/481 | 0 |
| r_chapel | 8.20 | 9.83 | 10.55 | 99.5 | 2/480 | 0 |
| r34_quarry | 8.48 | 10.54 | 11.07 | 93.3 | 15/480 | 0 |
| r34_holds | 8.15 | 10.06 | 10.19 | 98.9 | 10/480 | 0 |
| r34_foundry | 8.17 | 10.23 | 10.36 | 97.1 | 11/480 | 0 |
| r34_moor | 8.13 | 9.98 | 10.10 | 99.5 | 4/481 | 0 |
| r34_orchard | 8.34 | 9.85 | 10.34 | 99.7 | 2/481 | 0 |
| r34_necropolis | 8.04 | 9.85 | 10.36 | 98.9 | 3/480 | 0 |
| r34_mere | 8.09 | 10.10 | 10.31 | 97.8 | 7/480 | 0 |
| r34_henge_raid | 8.07 | 10.14 | 11.21 | 95.5 | 6/480 | 0 |
| r37_river | 8.05 | 10.00 | 10.52 | 98.0 | 4/480 | 0 |
| r37_lake | 8.71 | 9.69 | 9.98 | 102.2 | 0/480 | 0 |
| r37_well | 8.74 | 9.65 | 10.00 | 101.9 | 1/480 | 0 |
| r37_pans | 8.13 | 10.19 | 10.51 | 97.0 | 6/480 | 0 |
| r37_marches | 8.22 | 10.20 | 10.79 | 95.4 | 6/480 | 0 |
| r37_far_east | 8.01 | 9.82 | 10.32 | 100.5 | 1/481 | 0 |
| t_reedholm | 8.05 | 10.11 | 10.46 | 98.1 | 10/481 | 0 |
| t_fallowmere | 8.21 | 9.87 | 10.31 | 100.1 | 1/481 | 0 |
| t_lastlight | 8.10 | 10.08 | 10.27 | 98.4 | 5/481 | 0 |
| t_ll_road | 8.23 | 10.01 | 10.95 | 97.2 | 5/480 | 0 |
| t_hearthward | 8.53 | 9.69 | 10.10 | 101.5 | 1/476 | 0 |
| fr_greyfell | 8.00 | 9.98 | 10.05 | 99.8 | 4/480 | 0 |
| fr_lanternwood | 8.15 | 10.23 | 10.40 | 97.1 | 11/481 | 0 |
| fr_kings_barrows | 8.04 | 9.89 | 10.54 | 98.5 | 4/481 | 0 |
| fr_long_arches | 8.29 | 10.30 | 10.61 | 96.4 | 10/480 | 0 |
| fr_southwood | 8.64 | 9.70 | 10.23 | 101.5 | 1/480 | 0 |
| fr_drowned_nave | 8.26 | 10.01 | 10.60 | 97.9 | 5/480 | 0 |
| fr_cairns | 8.63 | 9.47 | 9.65 | 104.7 | 0/481 | 0 |
