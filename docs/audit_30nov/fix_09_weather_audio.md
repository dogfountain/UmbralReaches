# Fix log: 09 Weather, sound, music and immersion (fixer, 30 Nov 2026)

Godot was NOT run (another agent was playing from this tree). Checks done: `gdparse` on every edited script (all pass), a numpy port of
synth_kit / CueBank / the beds (scratch, /tmp/fix09) for the cue and loop numbers, a Python port of weather_director.gd for the
pacing, ffmpeg ebur128 / numpy on every rendered file, `tools/lint.sh` before and after. **Nothing here was heard in the engine.**

Status: DONE as far as my files reach; what needs other owners is under "Needs from others".

Lint before: `calls=528 has_method=231 private_get=38 round_comments=851`, exit 0.
Lint after: `calls=504 has_method=209 private_get=37 round_comments=835`, tick_resets=58; no LINT line names any file of mine. The run
exits 1 on `core/world/mount/horse.gd: 1204 lines (over 1000), baseline 0` (another fixer's file, not touched by me). The lint script
gained a tick-reset rule while I worked; my files are at or under its baseline.

## IMPORTANT: run the import before playing or testing

New audio files (16 `art/audio/weather/bed_*.ogg`, `thunder_close_5..11.ogg`), re-rendered `art/audio/life/crickets.wav` and
`art/audio/brazier_loop.wav`, and changed `.import` params need `godot --headless --path . --import --quit` (the pack skill already
does it). Until then the code falls back cleanly: `ResourceLoader.exists` guards every new file (the synth beds play, the close set has
its old 5 takes), and the old imported crickets/brazier data keep playing.

## Per finding

- **WX-1** (verified: weather_bolts slot.snd counted down only while the slot lived, slot idle at t > 1 s). DONE. New
  `core/weather/weather_voices.gd` (a child of WeatherBolts, keeps that file under the 1000-line lint cap): a queue of its own (strike,
  layer, roll, boom) stepped every frame, five players, `thundered` emitted on arrival. `weather_bolts.gd`: `strike()` queues
  `voices.strike(at, dist, delay)`; `_thunder`, `_snd`, `_booms`, `_booms_step` removed; the sheet's far roll and the meteor boom go
  through the queue too (`voices.roll`, `voices.boom`, the camera kick kept). `last.delay` is the real delay.
- **WX-2** (verified). DONE: close-strike cap `CLOSE_CAP` = 4 a minute (`_close_ok` in `_auto`; over the cap half become sheet
  lightning, half land 440-900 m out on the same bearing; the strike called for the wanderer is never capped). 7 new close takes
  (`thunder_close_5..11.ogg`: a take's crack or a designed crack over another take's roll, a new sub sweep, levelled toward the old
  takes' -20.5 LUFS where the peak ceiling allowed: -20.8 to -24.7 LUFS), so 12 close takes after import; `weather_sounds.gd count()`
  finds every imported take, `pick()` avoids the last 3; a close strike gets a mid/far roll laid under it 45 % of the time, a mid strike
  a far roll 30 %; two thunders due within 0.25 s are one. The slow front's single `_rumble` (weather.gd, not mine) is fixed through
  the bank: `Sounds.fit()` hands a roll still ringing to a tail player made beside it, so no strike cuts the last one's roll; buses and
  tails are made at setup (`Sounds.prepare`) for the bolts' players, lazily for the front's.
- **WX-3** (verified the 16 kHz 6 s buffers, 5.5 s loops, peak normalisation, the 0.9 s beat). DONE: 16 recorded/designed beds, 40 s
  loops (fire_near 24 s), 32 kHz mono OGG, equal-power seam, 35 Hz high-pass warmed by the loop's own tail (a cold causal filter clicked
  at the seam: measured, fixed), -20 LUFS (aurora/wisps -22, fire_near -18), peaks <= -1.5 dBFS. Built by
  `/home/claude/audit_reports/fix09_tools/weather_beds2.py` from the game's own CC0 recordings (far/mid thunder rolls -> rumble and
  quake; wind bed and howl -> blizzard, ash, dust, ghost, tornado; heavy rain -> hail's melt layer; the brazier's loop granulated ->
  fire) plus synthesis (hail pings, pops, chimes, the void drone moved up to 82 Hz with harmonics, a two-part heartbeat with a knock a
  laptop can play). Share of energy under 80 Hz now (decoded files): rumble 17.8 % (audit's port of the old bed: 90 %), void 13.7 %
  (89 %), quake 60 % (85 %), ash 2.2 % (81 %), fire 0.6 % (73 %), blood 0.5 % (87 %), tornado 1.0 % (63 %). `weather_audio.gd` plays
  `Sounds.bed(id)` at `REC_TOPS` when imported, else the synth at its old `TOPS`, from a random start. The synth fallback
  (`weather_synth.gd`) now loops at 6.0 s on whole periods, is high-passed at 35 Hz (run round the loop), and the heartbeat is its own
  bed `blood_beat` at 1.2 s (five to the loop). Total new audio 4.2 MB OGG (+ 2 MB of WAV for crickets and brazier).
- **WX-4** (verified: only rain thinned crickets/meadow; birds only by rain > 0.5; `_details` and `_fog` ungated). DONE:
  `WxState.life(kind)` ("insects", "birds", "frogs"; from cold = ground_frost/ice/blizzard/sleet, wind, ash/dust/locusts, storms, the
  dread nights). Applied in `ambience.gd` (`_pick`: crickets and meadow x life("insects") on top of the rain rule; `_spots`: bird calls
  by life("birds")) and `cue_router.gd` (`_details`: birds and owls by life("birds"); `_fog`: only with mist >= 0.35 from the front, a
  fog bank, ghost mist or the fogbound night; `Ambience.front_state()` added for it). Frogs: Needs from others.
- **WX-5** (verified). DONE: `weather_play.gd _look_up()`: a ray from the wanderer's head straight up on WORLD|PROPS (on the physics
  tick, 4 Hz, TickPhase), a tree crown over him (the bolts' tree grid, tallest within 3.4 m and taller than his head), forest > 0.6 or
  shelter; published as `WxState.open_sky`; `weather_bolts._exposed` reads it. Sounds: `hail_hit`, `ember_hit` on his head,
  `rock_whistle` at the dust shadow (1.1 s ahead), `rock_crunch` on landing, `strike_static` as a strike is called for him
  (`voices.static_rise`). The header promises (`weather_play.gd:5-7`, `wx_state.gd:44`) are now true.
- **WX-6** (verified). DONE: `interior_beds.gd` two players crossfading (`_switch`), a bed still sounding taken back up, a bed not yet
  rendered asked for again each poll (`_pending`); header corrected.
- **WX-7** (verified). DONE: `synth_kit.loop_seam()` + `finish(..., loop)`; interior and landmark beds 20 s, the air over the whole loop,
  tremolos and hums fitted, VERSION 2 (caches rebuild). Numpy port: no quarter second under 0.3 x the median (the old beds had 0.5 s of
  silence each turn). The Sleeper breathes three times a loop, its last breath's tail wrapped round.
- **WX-8** (verified). DONE (`weather_kinds.gd`): fog_bank and wisp_swarm + reedmere, nave, lanternwood; blizzard and freezing_sleet +
  greyfell, bellfall, cairns; ghost_mist + kingsbarrows; dust_storm + arches, fallow; also (mine) dry_lightning + kingsbarrows, arches;
  locust_swarm + fallow. All ids resolve (parsed from realm_reaches.gd; the new test checks it too).
- **WX-9** (verified). DONE (`weather_director.gd`): a per-night forecast (`plan`: 4-5 majors spread over the night, a sky wonder in
  half the nights and never two), minors only between, MAX_EVENTS 2, slot rest 30-90 s, a 15-45 s lull after any event, gaps 30-70 s
  (25-50 s after an empty roll); `only` and `frequency` kept; the clock falls back to the director's own time when Reg is off; a new
  forecast when the night comes round. Python port (/tmp/fix09/dirsim.py) reproduced the audit for the old code (hub 73.6 % present,
  6.9 kinds a night). New, 160 seeded nights: hub 48.7 % present (about 51 % of the night clear of intense weather; the slow fronts'
  own rain and mist come on top), 3.7 kinds a night; Lanternwood 33.7 %, Greyfell 25.6 %, Reedmere 32.0 %, Rift 41.9 %; a wonder felt
  in about a third of nights.
- **WX-10** (verified). PARTLY DONE (no recording or generation possible here): new synth instruments (`synth_kit.gd` crackle, creak =
  stick-slip friction, grains, ring, sweep) and CueBank layer kinds for them; door_open, door_close, chest_open, shutter_creak,
  wade_splash rebuilt (latch, hinge grind, settle, rattle); CueBank VERSION 2. Every new/changed cue passes sound_rework_test's rules in
  the numpy port. Heath nightjar weight 0.45 -> 0.25, interval 9-19 s, birds' pitch +/- 12 %. What real recordings would add: doors and
  chests (wood and iron), wading, grabs, owls, the nightjar and the heath's birds (scape_synth.gd's single takes), the crowd, every UI
  sound; docs/sound_aaa/basis.md section 5 is still the plan and `CueBank.stream` the place to feed it.
- **WX-11** (verified crickets.wav 4.00 s, brazier_loop.wav 1.02 s). DONE: crickets.wav 24 s, four crickets whose periods divide 24 s,
  each swelling over the loop; brazier_loop.wav 24 s granulated from the original (kept as `fix09_tools/brazier_loop_orig.wav`) with
  pops and a roar. Found while there (not in the audit): the LifeSynth loops (crickets, frogs, wind, rain) were imported as QOA
  (`compress/mode=2`), and `life_synth.gd` sets `loop_end = data.size() / 2`, the sample count only for 16-bit PCM: the crickets looped
  after about 0.8 s, not 4 s (the imported crickets sample holds 36 KB of QOA data). Their `.import` now say `compress/mode=0`.
  `brazier_loop.wav.import` had loop mode "detect" and no loop in the file (loop_end 0 under brazier.gd's FORWARD): now
  `edit/loop_mode=2` (forward over the whole file). A random start per brazier: Needs.
- **WX-12** (verified). DONE (`cover_sim.gd _ground_from`): bare footing when WxState.shelter > 0.5 or the wanderer is > 4 m under the
  land; ice wins over a puddle (a glazed puddle no longer splashes). The probe shader is unchanged (the CPU side decides).
- **WX-13** (verified). DONE: `_cap_fires()` with `.get("key", "")`, one cap `FIRES` = 6.
- **WX-14** (verified). DONE: the tree's foot is the strike's ground and `{"crown": top}` only the bolt mesh's end; the fire is at the
  foot (it can hurt now); burning trees and grass fires crackle (`weather_voices._fires`, the three nearest within 45-55 m,
  `Sounds.fire_loop()` = bed_fire_near or the brazier loop with a proper loop end). `weather_trees.burning()` accessor; its two tick
  timers keep their phase (TickPhase).
- **WX-15** (verified). DONE: `AcousticZones.register(..., door := false)` + `door_at()`; `cue_router._poll_room` creaks only into the
  tavern or a zone registered with a door, and closes only out of one.
- **WX-16** (verified: 20 refs in 16 scripts, all `Sfx.play(".../ward_chime.wav")`, none mine). DONE on my side: `Sfx.chime(meaning,
  at, db, pitch)` with chime_ward, chime_seal, chime_fire, chime_boss, chime_loot, chime_pickup and `mount_saddle` (foley, not a
  chime); the Gloom tide has its own `gloom_tide` cue (was tell_heavy); the blood moon's heartbeat steps back (x0.15) while the Gloom's
  heart beats (weather_audio listens to Events.gloom_changed). The callers must switch: Needs.
- **WX-17** (verified). DONE: the UI bus sends to Master (`default_bus_layout.tres` bus/8, and `mix_director._ensure_buses`);
  "charcoal" is a UI-bus cue and plays only while the world map is open (`CueBank.MAP_ONLY`, group "world_map" `is_open()`).
- **WX-18** (verified). DONE: `sfx.gd` per-kind reach (enemy voices 55 m, kit blows 45, nova 60, default 34; `CueBank.reach_of`:
  stingers/bosses 90, creature layers 55, combat 45, hazards 60, world 40), an edge fade (-48 dB x k^2 over the last 45 %: about -70 dB
  at the reach), the engine's cut at reach + 4 m, the quietest voice stolen first; `occlusion.gd` 5-14 dB (was 3-7).
- **WX-19** (verified). DONE (`score_director.gd`): tension only from foes not IDLE/DEAD (threat_cues.gd reads the same `_state`); the
  weather's colour from WxState once a second: storm (bed_high back, bed_low up, no region piece starts), dread (a low tension stem:
  blood moon, void, eclipse), wonder (bed_high up: aurora, starfall); the synth stems get the dread floor too.
- **WX-20** (verified). DONE (`weather_fx._post_step`): frost and vignette x the open sky, the tint's alpha x 0.5 indoors.
- **WX-21** (verified). DONE (`foley.gd`): snow, ice and leaves steps and hooves; `Foley.step` takes the weather's cover where the rig
  passed its stand-in (snow -> salt, ice -> stone) and leaves under the old woods; `surface_at` (the horse) reads WxState.underfoot
  within 4 m of the wanderer, leaves in oldforest. The rig's own mapping should still change (Needs).
- **WX-22** partly mine. DONE: the meteor's rush (`voices.meteor`, timed to the impact), a rising whine over a warned spot
  (`meteor_warn`), the boom with a far roll under it, the tornado bed on the funnel's bearing, grass fires and burning trees heard.
  Not mine: breath vapour, rain hiss on fires, eave drips (weather_life.gd), lantern and breathing (player), the brazier in rain.
- **WX-23** (verified). DONE: `mix_director._listen()` asks "dialogue" while the group "dialogue_open" exists and "menu" while paused
  (Ambience's own DUCK_TALK and DUCK_PAUSE now 0, the beds' pause duck -4 dB, so nothing stacks); the Stingers bus has an amplify at
  the Music slider (it still sends to Master, so a stinger is not ducked by its own stinger duck); the next act's suite is preloaded
  on boss_engaged and the sounding suite carries on (`_hold_suite`) until the new one is ready. Slider texts: Needs.
- **WX-24** comments in my files fixed: weather_play header, wx_state:44, interior_beds header ("one player pair"), family_voices header
  (120 cues, 360 takes), air_push live_blast (`out[2]`), weather_fx warm() comment (the first profile only), cue_bank SINGLE_PREFIX
  (dead "fam_x_" removed), ui_sound header (UI bus). Docs rows: Needs.
- **WX-25** (verified). DONE: air_push writes air_body / air_vel only on a 1 cm / 0.05 m/s change; weather_fx writes a pool's
  air_light only on a change > 0.004.
- **LL-68** (visuals audit, asked by the coordinator; verified: the tint was scaled by its alpha in the shader and again by blend_mix,
  1 % red and 12 % darkening at tint.a 0.25). DONE in `core/weather/weather_post.gdshader`: straight colour, the amount in the alpha,
  the black vignette composited over it, so the frost's straight-over composite gets straight colour. Not compiled here. Left alone:
  the overlay's own vignette on top of the grade's, the unused `clock` uniform (LL-2).

## Changed files (mine)

core/weather: weather_bolts.gd, weather_voices.gd (new), weather_sounds.gd, weather_audio.gd, weather_synth.gd, weather_play.gd,
weather_trees.gd, weather_kinds.gd, weather_director.gd, wx_state.gd, cover_sim.gd, weather_fx.gd, air_push.gd, weather_post.gdshader.
core/audio: synth_kit.gd, cue_bank.gd, cue_router.gd, interior_beds.gd, landmark_voices.gd, acoustic_zones.gd, mix_director.gd,
score_director.gd, occlusion.gd, family_voices.gd. core/world/ambience.gd. core/vfx/sfx.gd, foley.gd. ui/ui_sound.gd.
default_bus_layout.tres. Audio: art/audio/weather/bed_*.ogg (16, new), thunder_close_5..11.ogg (new), art/audio/life/crickets.wav,
art/audio/brazier_loop.wav (re-rendered); .import of crickets, frogs, wind, rain (compress 0) and brazier_loop (loop forward).
Tests: zz/weather_audio_fix_test.gd + .tscn (new). Build script (outside the repo, see Needs): fix09_tools/weather_beds2.py.
Not touched: core/vfx/staff_sfx.gd, core/vfx/enemy_audio.gd (no finding of the audit names a line in them).

## Needs from others

- **tools/ owner**: move `/home/claude/audit_reports/fix09_tools/weather_beds2.py` and `brazier_loop_orig.wav` into `tools/audio/`
  (the script reads the original brazier loop from beside itself); add `weather_audio_fix` to `tools/fast_tests.txt` (world-free).
- **WX-16 callers** (switch `Sfx.play("res://art/audio/ward_chime.wav", at, db, pitch)` to `Sfx.chime(meaning, at, db, pitch)`):
  lantern_ward.gd ("ward"); ward_seal.gd x2 ("seal"); fire_flight.gd x2, kindling.gd, hearth.gd, wardens_cresset.gd ("fire");
  boss_arena.gd, summit_raid.gd, boss_kit.gd :290 and :729, tollman.gd ("boss"); reliquary.gd, loot_chest.gd ("loot");
  charm_pickup.gd, core_pickup.gd ("pickup"); horse.gd:178 ("mount"); ui/growth.gd: `UiSound.play(self, "level_up")`.
- **core/life/wildlife/life_pond.gd** (WX-4): multiply the frogs' level by `WxState.life("frogs")`.
- **core/life/wildlife/life_synth.gd**: `loop_end` from `int(get_length() * mix_rate)` (as ambience.gd does), not `data.size() / 2`,
  so a compressed import can never shorten a loop again (the .import fix covers today's four files). Also add to docs/PROBLEMS.md.
- **core/story/map_sketch.gd** (WX-17): ask for "charcoal" only while the map is open (CueBank gates it anyway now).
- **core/player/character_rig.gd** (WX-21, WX-22): in `_surface()`, map underfoot snow -> &"snow", ice -> &"ice" (Foley has both and
  undoes the stand-ins today) and oldforest -> &"leaves"; SURF_TONE rows for them. Lantern and breathing foley.
- **core/world/brazier.gd** (WX-11, WX-22): `_crackle.play(randf() * _crackle.stream.get_length())`; a rain hiss on the fire.
- **core/world/night_life/weather_life.gd** (WX-22): breath vapour in blizzard and sleet; a hiss for rain on fires and eave drips.
- **Zone builders** (WX-15): a zone that really has a door (a keep's hall, a chapel) registers with `door = true`; caves, deep halls
  and the Hollow King's hollow correctly have none.
- **core/enemy/enemy.gd** (WX-19): a public `is_alert()` would be cleaner than reading `_state` (score_director and threat_cues both do).
- **autoload/settings.gd, ui/settings_menu.gd** (WX-17, WX-23): the UI bus is no longer "under Effects" (SUB_BUSES and the slider
  text); Stingers now also follow the Music slider; the Music slider's text should say it scales the composed score.
- **docs** (WX-24): weather.md tiers table (LENS_ON is [false, true, true]), kind 10 "muffled" (nothing muffles), "Sound" (16
  recorded beds with a synth fallback); basis.md section 3 (hearthward is 66 bpm, 116.4 s); docs/weather_sounds.md (the beds, the 12
  close takes, weather_beds2.py).
- **Godot import** before tests and play (see the top).

## Tests to run (from code_graph impact)

Directly reached: `weather_audio_fix_test` (new), `world_weather_test` (weather_sounds), `cover_test` (weather_kinds, cover_sim),
`sound_rework_test` (cue_bank, interior_beds, landmark_voices, synth_kit, mix_director, acoustic_zones), `critD_sound_test`,
`world_sound_test`, `world_react_test` (cue_router, interior_beds, landmark_voices, score_director), `foley_test`, `enemy_audio_test`
(synth_kit, cue_bank, foley), `guide_test`, `opening_test`, `story_test` (landmark_voices). wx_state.gd, sfx.gd, ambience.gd,
foley.gd and ui_sound.gd each reach 85-149 tests (the whole suite), so run `tools/run_tests.sh` in full after the import.
What the existing tests pin and was kept: Sfx's rise_db meta and stacking, the 24-voice pool, no voice for a sound 300 m off, rain
hushes the crickets (now rain x life), the front's `_rumble.stream` path names the set, the cues' length/peak/rms/end rules, the
interior beds' seam rule, every Foley SURFACE renders distinct takes.

## What to listen for in the game

- A thunderstorm coming from the horizon: flashes far off followed by rolls 3-8 s later, not silence.
- Under a storm: close cracks at most about four a minute, varied (12 takes, rolls laid under some), silence between; sheet lightning
  in the cloud with far rolls; no roll cut off by the next strike.
- On a rise in a storm: static crackling up round you 1.4 s before the strike that comes for you.
- Hail: a tick on your hood when it hurts; under a big tree or an arch (camera out in the open) it stops.
- Tremors: a hiss and tumble overhead, then the crunch where the rock lands.
- Starfall: the tearing rush ending on the impact; over a marked spot, a rising whine first.
- Dry lightning on a tree: the bolt in the crown, the scorch on the ground at its foot, the tree crackling as it burns; grass fires
  crackling as you near them.
- Void storm, eclipse, tremors, blood moon on laptop/TV speakers: audible now; the blood moon's heart drops away when the Gloom's own
  heart starts past 80 %.
- Hail, wisps, fire, quake: no pattern repeating every 5.5 s (40 s loops, random starts).
- Frost front, gale, dust or ash storm: no crickets or chirr; thunderstorm at dawn: no chorus; fog breaths only in fog.
- Caves and halls: the bed on every entry, no cut-out every 12 s, a crossfade from one zone to the next; no door creak into a cave
  (still one into the tavern).
- The village at night: crickets without a stutter (they had been looping at about 0.8 s); the brazier no longer a 1 s loop.
- Menus in a cave: dry; the map's charcoal scratch only with the map open.
- A fight 40-50 m off: heard, quiet and dull, fading rather than stopping at 34 m; behind a ridge clearly muffled.
- Music: a pack that has not seen you no longer raises tension; in a storm the explore bed darkens (no bright layer, no regional
  piece starting); a blood moon brings a low tension; after a main boss the next act's suite takes over without the lyre popping in.
- A conversation: music down about 10 dB, ambience 7 (was 4 and 3). Music slider at zero: stingers silent too.
- Snow and ice underfoot: their own crunch and click for steps and hooves; leaf litter in the old woods; indoors after a blizzard:
  normal speed and steps.
- Screen: a blood moon reads red, ash grey, void violet (not just darker); indoors the frost and vignette fade.
- Pacing: about half the night without intense weather at the hub, 3-4 kinds a night, sky wonders rare; the Lanternwood gets fog and
  wisps, the Greyfell blizzards and sleet.
