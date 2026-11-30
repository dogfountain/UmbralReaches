# 09 Weather, sound, music and immersion (auditor 9 of 12)

This is a read-only audit of /home/claude/umbralreaches, done on 29-30 Nov 2026. **The game was NOT run, so none of the sounds
described here were heard.** Every claim comes from code, data or the sound files themselves (ffprobe, ffmpeg decode, numpy). The
simulations are Python re-implementations of the game's own code, and each one says so where it is used. Two items already listed
in docs/PROBLEMS.md are not repeated:
- rain does not shrink a fire's sanctuary (PROBLEMS.md:250);
- `lit_by_director` is never set, and the fallback lights sit outside the light budget (PROBLEMS.md:311, 612).

## 1. Verdict

**Strengths.**
- The weather is a strong system. One eased wind field moves grass, trees, bark, cloth, flames and water.
- The recorded rain changes with the surface it falls on.

**Weaknesses.**
- The lightning of the 23 intense kinds is silent beyond about 343 m, because of a slot-recycling bug. Only near strikes thunder, so an
  approaching storm flickers on the horizon without a sound.
- 14 of the 23 kinds use 5.5-second, 16 kHz synth loops whose sound is mostly sub-bass.
- The rest of the soundscape ignores the weather. Crickets sing in frost and in a gale, and birds sing at dawn in a storm.
- Hail, rock, lightning and fire wound you without making any sound.
- The composed music is good but never responds to the weather.
- A cave's own background sound goes silent the second time you enter it (a bug).
- Doors and chests still use synthesised beeps instead of foley.

## 2. Findings, most severe first

- **Severity:** major means a player notices it within an hour; minor means a player notices it sometimes; polish is a refinement.
  There are no blockers.
- **Fix size:** S is under half a day, M is 1-3 days, L is a week or more.

### WX-1 (major, bug) Lightning more than ~343 m away makes no thunder
- **What the player experiences.** A thunderstorm, dry lightning, an eclipse storm or a void storm approaching from the horizon
  shows silent flashes. Within a storm, only strikes closer than about 343 m are heard. The mid (400-1100 m) and far (>1100 m) thunder
  recordings are never used for these kinds. Only the slow front's thunder (weather.gd) and the sheet-lightning rolls use them.
- **Evidence.**
  - weather_bolts.gd:355 sets the delay to `slot.snd = dist / 343`.
  - The countdown and the `_thunder(s)` call happen only while the slot is live (`_animate`, :463-473).
  - The slot goes idle once `s.t > 1.0` (:474-477).
  - Idle slots are skipped (:463-464).
  - So a strike whose sound is due after more than about 1.0 s never sounds, and nothing else plays it (grep: `_thunder(` is called
    only at :473).
  - In contrast, meteor booms use their own `_booms` queue (:828, :839-863), so they are heard at any distance.
- **Why it matters.**
  - docs/world_aaa/weather.md says "lightning seen far off is half the drama", and docs/weather_sounds.md is built around mid and far
    thunder sets.
  - Also, `last.delay` is still reported to `Weather.note_strike` (:361-363), so a test that only checks the recorded strike would
    pass while the player hears nothing.
- **Fix (S).** Move the pending thunder into a queue like `_booms`: `{t: dist/343, at, dist}` stepped every frame, independent of the
  slot.

### WX-2 (major) Close thunder repeats: about 19 strikes a minute, played from five recordings
- **What the player experiences.** Under a thunderstorm at its peak there is a crack every 3-5 s for over two minutes. Each of the 5
  close recordings plays several times per storm, varied only by ±6 % pitch.
- **Evidence.**
  - weather_kinds.gd:34 sets a rate of 16 strikes per minute.
  - weather_bolts.gd:242-245 sets the interval to 60/rate x U(0.35, 1.7), with a second strike 22 % of the time: about 19 strikes a minute.
  - When you are under the storm, 60 % of strikes land 45-260 m from you (weather_bolts.gd:272-274). The highest of five points
    within 45 m is then chosen (:289-293).
  - Every strike under 400 m uses the CLOSE set (weather_sounds.gd:90-91).
  - Three of the five close files have exactly the length of a mid file (3.79/3.72/4.68 s by ffprobe), i.e. the same roll under a
    different crack (docs/weather_sounds.md says so).
  - `pick()` only avoids repeating the file that was just played (weather_sounds.gd:128-135).
  - Three players are shared by thunder, sheet rolls and meteor booms (weather_bolts.gd:166-173).
  - The slow front's storm has one player, and each new `play()` cuts off a far roll of up to ~14 s (weather.gd:198-204, 887).
- **Why it matters.** Thunder is the most memorable weather sound. A real storm has only a few close strikes a minute, and the
  silence between them builds tension.
- **Fix (S).**
  - Cap close strikes at 3-5 a minute, and turn the rest into sheet lightning or far rolls (once WX-1 is fixed).
  - Cut 12 or more close variants and avoid repeating any of the last 3.
  - Give the front's thunder a small pool of players.

### WX-3 (major) Most intense weathers sound like a short synth loop, and many are nearly silent on speakers
- **What the player experiences.**
  - A blood moon's heartbeat stumbles every 5.5 s.
  - Wisp chimes, hail pings, fire crackles and quake crumbles repeat in the same order every 5.5 s for 2-3 minutes.
  - On a laptop or TV the void storm, eclipse storm, tremors and blood moon are close to silent.
- **Evidence.**
  - The beds are 16 kHz, 6 s buffers (weather_synth.gd:7-9). `_seam` removes 0.5 s, so each loop is 5.5 s (:186-197, :20-22).
  - The blood bed's beat has a 0.9 s period (:151-157). That does not divide 5.5 s, so the beat jumps at every loop point.
  - Only "gale" is recorded (the howl, weather_audio.gd:34). The other 14 beds are synthesised.
  - I ported `_build` to numpy (same filters, different noise seeds). Share of energy below 80 Hz: rumble 90 % (80 % below 40 Hz),
    void 89 %, blood 87 %, quake 85 %, ash 81 %, fire 73 %, tornado 63 %.
  - Each bed is peak-normalised to 0.85 (weather_synth.gd:200-207). That means the inaudible low energy sets the level, and it also
    drives the Master compressor (threshold -12 dB, comp_master in default_bus_layout.tres).
  - The loudest top levels are quake at -8 dB and rumble at -9 dB (weather_audio.gd:15-16).
- **Fix (M).** Render 30-60 s beds at 44.1 kHz from recordings, using the pipeline already used for rain and wind
  (tools/audio/weather_beds.py). High-pass them at about 35 Hz and normalise by loudness, not peak.

### WX-4 (major) The soundscape responds to rain and to nothing else
- **What the player experiences.**
  - Crickets and the meadow's chirr keep singing in the "frost" front ("a still, clear, freezing night", weather.gd:51), in a gale,
    in a dust storm, in an ash storm and at a blizzard's edge.
  - A dawn chorus of 2-3 birds plays during a thunderstorm, and owls call in hail.
  - "Fog breathing over the fen" plays on clear nights.
  - Frogs croak in frost.
- **Evidence.**
  - ambience.gd:617-622 thins crickets and meadow only by Weather.state.rain.
  - ambience.gd:747-748 hushes birds only when rain > 0.5.
  - The hourly multipliers in soundstage.gd:62-70 ignore weather.
  - The gale and the blizzard put no rain into `over` (weather_kinds.gd:44, 66).
  - cue_router.gd:381-425 `_details` has no weather gate at all.
  - `_fog` (cue_router.gd:431-441) never checks for mist.
  - Frogs lose 4 dB at full rain and nothing for cold (life_pond.gd:165).
- **Why it matters.** Pillar 1 makes the dark the clock, and these living sounds are how the night feels alive or hostile.
- **Fix (S).** Compute one `life_k` from WxState (cold, gale, ash and dust, rain) and apply it to crickets, meadow, frogs, spot birds
  and `_details`. Gate `_fog` on mist or the fog_bank weight.

### WX-5 (major) Weather that hurts makes no sound, and the cover test uses the camera
- **What the player experiences.**
  - Hail and ember hail wound you every 2.4-3 s with only a puff of particles.
  - A tremor rock lands 0-7 m away silently.
  - The 1.4 s warning before lightning strikes you (32 wounds) is visual only.
  - Under a full oak you are still hit by hail, even though the rain you see is thinned 45 %.
  - Standing under an archway with the camera out in the open, you are still hit.
- **Evidence.**
  - weather_play.gd:118-157 has no audio, although its header (:5-7) promises "a clink" and says "a roof, a canopy or an archway
    ends it". wx_state.gd:44 makes the same promise.
  - `open` (weather_play.gd:56) is `Weather.outdoor`, a ray cast straight up from the CAMERA on layer 1 (weather.gd:968-974).
  - Trees only have a 3.5 m trunk cylinder (flora_emit.gd:241-243), so no canopy can block that ray.
  - weather_fx.gd:574 and :732 thin the visible rain and hail under trees (CANOPY_SHELTER) while the damage continues.
  - The lightning strike: weather_bolts.gd:285-287, 309-324 and 371-376. `_exposed` also uses the camera ray (:299).
- **Fix (S).**
  - Cast the cover ray from the wanderer's head on WORLD|PROPS, and treat WxState.forest > 0.6 as canopy.
  - Add impact sounds through `CueBank.play_at`: a hail tick, an ember hiss, a rock crunch, and a rising static crackle before a strike.

### WX-6 (major, bug) A cave's or hall's background sound is silent the second time you enter
- **What the player experiences.** The first cave you enter has its bed. When you return to it, or enter any other cave, there is no
  bed, although the reverb still changes. Walking straight from one zone into another cuts one bed off into the next.
- **Evidence.**
  - interior_beds.gd:168-174.
  - Leaving fades out and calls `stop()` (:178-181).
  - On re-entry, `_player.stream != s` is false because `stream()` returns the cached object (:83-93), so `play()` never runs.
  - Moving directly between zones swaps the stream while it is playing (:173).
  - The header (:10) says "one player pair", but there is one player (:43-47).
  - If the stream is not ready on entry, `current` is set anyway and the load is never retried for that visit.
- **Fix (S).** Call `play()` whenever `current` changes and nothing is playing. Use two players and crossfade between them.

### WX-7 (major) Interior and landmark beds cut out every 12 seconds
- **What the player experiences.** This affects caves, halls, the Wardens' tower and the beds near the Salt Ship, Hollow King, Chain
  Span, Titan Gates and the hermit caches. The air or wind in the bed stops dead at 11.5 s, there is half a second of silence, then
  it swells back in over 2 s, every 12 s.
- **Evidence.**
  - `noise()` has an attack and a decay but no release, so it stops abruptly at `t + dur` (synth_kit.gd:56-82).
  - The beds lay their air as `noise(o, 0.0, LEN - 0.5, ..., atk 2.0, dec 1.0e6)`: interior_beds.gd:112, 115, 127, 133, 143 and
    landmark_voices.gd:111, 115, 123, 128, 135, 137.
  - The Sleeper's last breath (landmark_voices.gd:107) is still at about 19 % when the buffer ends.
  - `finish()` also fades the first 2 ms of every loop (synth_kit.gd:149-154, called with fade_out 0 from interior_beds.gd:73 and
    landmark_voices.gd:70).
- **Fix (S).** Lay the air over the whole loop and crossfade the seam, as `weather_synth._seam` and `foley._seam` already do. Skip the
  fade-in for loops.

### WX-8 (major) The Far Reaches get almost no regional weather
- **What the player experiences.** None of the Lanternwood, Reedmere, Nave, Greyfell, Bellfall or Cairns ever gets a fog bank, wisps,
  ghost mist, ash, a blizzard or a dust storm forming over it.
- **Evidence.**
  - Every `home` in weather_kinds.gd is one of the 30 core regions. None of the 11 regions in realm_reaches.gd or the LandmarkSites
    appears.
  - I simulated this in Python (weather_director.gd:130-301, 300 seeded nights of 1500 s, camera held still):

    | place | weather present (w > 0.05) | kinds felt per night | notes |
    |---|---|---|---|
    | Hearthward | 72 % of the night | 6.8 | |
    | Lanternwood (-472, -3) | 49 % | 4.4 | fog bank in 30 % of nights, wisps never |
    | Greyfell (-472, -166) | 46 % | 4.1 | fog bank in 1 % of nights |
- **Fix (S).** Add the reaches as homes:
  - fog_bank and wisp_swarm: reedmere, nave, lanternwood;
  - blizzard and freezing_sleet: greyfell, bellfall, cairns;
  - ghost_mist: kingsbarrows;
  - dust_storm: arches, fallow.

### WX-9 (major, design) The weather changes too often to build
- **What the player experiences.** At the hub, intense weather is present 72 % of the night and strong 56 % of it. That is about 7
  kinds per 25 minutes, on top of a front cycle in which only 4 of 16 fronts are clear (weather.gd:53). A void storm reaches
  Hearthward in 56 % of nights (its Thorn Henge home is 162 m away, with a radius of 230 m).
- **Evidence.** The simulation above. In weather_director.gd: a roll every 35-80 s (:134), up to 3 events at once (:23), and only
  20-75 s of rest per slot (:122). docs/world_aaa/weather.md's own takeaway from RDR2 is that weather should be regional and have a rhythm.
- **Why it matters.** Nothing can build and nothing is rare. Starfall in 56 % of nights is no longer a wonder, and the dark (Pillar 1)
  is rarely the main event.
- **Fix (M).** Give each night a forecast of 2-3 placed events, with fronts in between. Limit the sky wonders to rare, at most once a
  night. Aim for 40-50 % of the night clear and still.

### WX-10 (major) The world's one-shot sounds are still synthesised
- **What the player experiences.**
  - A door "creaking open on iron hinges" is a 140→215 Hz sine glide, noise with an 11 Hz tremolo and a thud (cue_bank.gd:44).
  - Chests, pickups, splashes, climbing clinks, crowd cheers, birds, owls and all interface sounds are sines, bells and noise at
    22.05 kHz mono (synth_kit.gd:20).
  - Each spot call is a single fixed-seed take (scape_synth.gd:39-62). The heath's nightjar (weight 0.45) plays every 7-16 s with
    only ±8 % pitch variation (ambience.gd:128).
- **Evidence.** docs/sound_aaa/basis.md §5 plans Stable Audio replacements, and basis.md:180 says they are "not yet wired". The
  folder art/audio_ai does not exist. This is not in PROBLEMS.md.
- **Fix (M/L).** Feed generated or recorded takes through `CueBank.stream`, keeping the synth as a fallback (it already prefers composed
  stingers, cue_bank.gd:288). Start with doors, chests, wading, grabs, birds and owls.

### WX-11 (major) The hub's most-heard loops are 4 s and 1 s long
- **What the player experiences.** In Hearthward the crickets loop every 4 s, and each of the four crickets stutters at the seam. The
  fire's crackle, the sound of rest (Pillar 2), loops every 1.02 s.
- **Evidence.**
  - The crickets' four periods (0.42-0.62 s) do not divide the 4.0 s buffer, and the events are wrapped with `% n`
    (life_synth.gd:229-248).
  - crickets.wav is 4.00 s; the village crickets play at 0.85 (ambience.gd:65).
  - brazier_loop.wav is 1.02 s (brazier.gd:24, 76-85).
  - For contrast, the night bed is handled well: 18 s plus a detuned twin (ambience.gd:277-285, 489-494).
- **Fix (S).** Use a 20-30 s cricket bed whose periods fit the loop length, and a 20-30 s recorded fire bed started at a random offset.

### WX-12 (minor) Snow and ice on the ground above follow you indoors and underground
- **What the player experiences.** After a blizzard, inside the tavern, a cave or a deep hall under snow-covered ground, the wanderer
  is up to 15 % slower and is heard 15 % less, and ice on the slope above makes him slip.
- **Evidence.**
  - The cover probe samples by x and z only, with no shelter or depth check (cover_probe.gdshader:9-19). The materials do have one
    (cover_sim.gd:513-543).
  - cover_sim.gd:761-799 then sets underfoot, ground_speed, heard and slip from the probe. These are applied everywhere:
    player.gd:513, :519 and enemy.gd:1181.
  - A frozen puddle reads as "puddle" and splashes (cover_sim.gd:770-781).
- **Fix (S).** Return a neutral surface when WxState.shelter > 0.5 or when more than 4 m below the terrain height.

### WX-13 (minor, script error) Dry lightning can raise "Invalid access to key"
- **Evidence.**
  - weather_bolts.gd:379-381 reads `fires[0].key`.
  - Fires added by `grass_fire()` (:386-389, called from cover_sim.gd:706-708 for the dry_lightning and ember_hail spots) have no "key".
  - `_fire_step` already uses `f.get("key", "")` (:614).
  - The two caps differ: 4 in one place, 6 in the other.
- **Fix (S).** Use `.get` and a single cap.

### WX-14 (minor) A lightning-struck tree gets a scorch disc in its crown, and its fire cannot hurt you
- **What the player experiences.** A flat 7 m scorch disc hangs in the crown for 70 s. The fire cannot hurt anyone on the ground, and
  the tree burns for 40-60 s without a sound.
- **Evidence.**
  - weather_trees.gd:82-83 calls `strike(top, ...)` with the crown as the ground point.
  - The scorch quad (FACE_Y, weather_bolts.gd:151) is placed at that point + 0.07 (:576).
  - The fire is placed at crown height (:377-378), which `abs(fp.y - pos.y) < 3.0` excludes (weather_play.gd:97).
- **Fix (S).** Pass the tree's base as the ground point and keep the crown only for the bolt mesh. Add a burning-tree sound loop.

### WX-15 (minor) A door creaks when you walk into a cave
- **Evidence.**
  - cue_router.gd:305-317 plays door_open/door_close whenever the reverb zone changes, except into the Rift.
  - Caves, deep halls and the Hollow King's hollow all register such zones (caves.gd:190, deep_halls.gd:118, landmark_voices.gd:222).
- **Fix (S).** Add a `has_door` flag to zones and only play the door sounds for those.

### WX-16 (minor) One chime is used for sixteen different things
- **Evidence.**
  - ward_chime.wav (a single 2.6 s take) is referenced 20 times across 16 scripts:
    - spells and fire: the lantern ward, fire flight, kindling, the hearth, the cresset;
    - seals and bosses: ward seals, the boss arena, the summit raid, boss_kit (x3), the tollman;
    - loot and pickups: the reliquary, loot chests, charm and core pickups;
    - other: the horse mount (horse.gd:178, flagged in THE_NIGHT.md sheet 88 on 6 Nov) and the growth UI.
  - The foe wind-up sound `tell_heavy` also marks the Gloom tide (cue_router.gd:246).
  - The gloom heartbeat (cue_router.gd:264-268) plays alongside the blood moon bed's heartbeat (weather_synth.gd:151-157), out of step.
- **Fix (S).** Give each meaning its own sound, and use foley for mounting.

### WX-17 (minor) Interface sounds play in the world and echo in caves
- **What the player experiences.** While you explore new ground, a charcoal scratch plays every 6 s (the cell size is 5 m), even with
  the map closed. Menu sounds pick up the cave's or crypt's reverb.
- **Evidence.**
  - The scratch: map_sketch.gd:163-168.
  - The UI bus sends to SFX (default_bus_layout.tres, bus/8), and SFX carries the room reverb (ambience.gd:443-452).
- **Fix (S).** Send UI to Master, and play the scratch only while the map is open.

### WX-18 (minor) Sounds stop abruptly at 34 m
- **What the player experiences.** In a 740 x 548 m world, a fight 40 m away is silent. At 34 m a sound goes from about -19 dB
  straight to silence.
- **Evidence.**
  - MAX_D = 34 (sfx.gd:43); sounds beyond 36 m are skipped (:65).
  - max_distance 34 with unit_size 4 and inverse attenuation gives -18.6 dB at the edge (:198-199).
  - Occlusion costs only 3-7 dB (occlusion.gd:37).
- **Fix (S/M).** Give each sound category its own reach, and use a curve that reaches -60 dB at max_distance.

### WX-19 (minor) The music ignores the weather, and the tension layer gives away hidden foes
- **Evidence.**
  - Nothing in core/audio, scape_music.gd or boss_themes.gd reads WxState (grep; the only mention is a comment at score_director.gd:271).
  - Tension rises whenever any *awake* foe is within 45 m, whether or not it has noticed you (score_director.gd:194, :313-323;
    foe_index.gd:81-88).
- **Fix (S).**
  - Add a "storm" colour to the music via the existing `cue()` hook (score_director.gd:154).
  - Drive tension from foes that are alert or chasing, not merely awake.

### WX-20 (minor) The weather's screen effects follow you indoors
- **Evidence.** Only the lens drops are scaled by `_out` (weather_fx.gd:830). Frost, vignette and tint stay at full strength inside
  the tavern (:531-538, :828-834).
- **Fix (S).** Scale frost and vignette by `_out`, and halve the tint indoors.

### WX-21 (minor) Footsteps on weather-covered ground borrow other surfaces' sounds
- **Evidence.**
  - Snow plays the salt-pan crunch, ice plays stone, dust plays road and mud plays fen (character_rig.gd:1445-1447). This only
    happens on terrain (:1438-1443).
  - Hooves ignore the weather cover (foley.gd:127-150).
  - Foley has no snow, ice or leaf-litter sound (foley.gd:22, 402-441).
- **Fix (S).** Add "snow" and "ice" to `Foley._step`, and read the underfoot surface in `surface_at`.

### WX-22 (polish) Things you see but cannot hear
- Breath vapour appears only in the "frost" front (weather_life.gd:130), not in a blizzard or sleet.
- Rain hiss on fires and eave drips are particles with no sound (weather_life.gd:330-365, although :11 says they hiss).
- The lantern and the wanderer's breathing make no sound.
- The brazier sounds the same in the rain (brazier.gd:76-85).
- A meteor gives no whistle during its 2.6 s warning, and its boom is a close thunder file pitched down to 0.5 (weather_bolts.gd:852-854).
- The tornado's roar is a non-positional bed (weather_audio.gd:31-38).
- Grass fires make no sound (weather_bolts.gd:599-629).

### WX-23 (polish) The mix rules are only half wired
- The "dialogue" and "menu" priorities (mix_priorities.gd:15-21) are never requested. A conversation ducks music by only 4 dB
  (ambience.gd:42).
- The Stingers bus routes to Master (settings.gd:70, bus/9), so stingers ignore the Music slider.
- There are 10 volume sliders (settings_menu.gd:250-255). The "Music" slider describes the generative lyre, which is off whenever the
  composed score plays (score_director.gd:327-329).
- At an act change the next suite is not preloaded. Until it loads, the synth stems and the lyre come back while the old suite holds
  its last levels, because `drive()` stops being called (score_director.gd:326-331, score_suites.gd:102-111). The 7 s silence after
  a boss usually hides this.
- **Fix (S).** Route Stingers under Music, call `priority("dialogue")` from the dialogue box, and preload the next suite when a boss
  is engaged.

### WX-24 (polish) Docs and comments that contradict the code
| where | says | code |
|---|---|---|
| weather.md tiers table | lens drops are off at Medium | weather_fx.gd:64 LENS_ON is [false, true, true] |
| weather.md, kind 10 | fog bank "muffled" | nothing muffles; the only bed is ghost at 0.12 (weather_kinds.gd:88) |
| weather_play.gd:5-7, wx_state.gd:44 | hail makes a clink; a canopy ends hail | no sound; no canopy check (WX-5) |
| interior_beds.gd:10 | "one player pair" | there is one player (WX-6) |
| family_voices.gd:3-4 | 75 cues, 225 takes | 8 acts x 15 families = 120 cues, 360 takes (:34) |
| air_push.gd:83 | strength is in `out_k[0]` | it is in out[2] (:98) |
| weather_fx.gd:902-904 | warm() warms every profile of every pool | it `break`s after the first one (:914) |
| cue_bank.gd:155 | SINGLE_PREFIX contains "fam_x_" | no cue matches it |
| basis.md §3 | hearthward is 72 bpm, 107 s | 66 bpm, 116.4 s (music_manifest.gd:7; ffprobe) |
| weather.md "Sound" | 15 procedural beds | 14 synthesised plus one recorded howl |

### WX-25 (polish) Per-frame writes that the project's own rule forbids
- air_push.gd:46-47 writes two shader globals every frame.
- weather_fx.gd:598 writes `air_light` to every pool every frame.
- The rule against this is stated in weather_wind.gd:11, weather_life.gd:127 and weather_fx.gd:859.

## 3. Weather table

How to read the table:
- **slot, weight:** the slot the kind occupies and its relative chance of being rolled.
- **sound:** the weather_synth beds unless marked otherwise. Every kind also raises the shared rain, wind and mist through `over`.
- **felt:** the % of simulated nights in which the kind reached weight > 0.3 at Hearthward (H) and at the Lanternwood (L).

| kind | slot, weight, home | sound | play | felt H/L | gaps |
|---|---|---|---|---|---|
| thunderstorm | air 9, roams | rain, wind, howl .35, rumble .5, thunder (close only, WX-1) | sight .8, fire .75, strike 32 | 47/47 | WX-1, WX-2 |
| torrential_rain | air 8, roams | rain, rumble .15 | sight .7, fire .7, speed .92 | 44/44 | rain surface follows biome, not canopy (weather.gd:1032) |
| gale | air 8, roams | recorded howl, wind, gusts | push 5, speed .96 | 47/47 | crickets and birds carry on (WX-4) |
| ash_storm | air 6, rift/foundry/orchard | ash (81 % <80 Hz), howl .3 | sight .55, push 2.5 | 0/0 | WX-3 |
| fire_sky | sky 5, rift/foundry | fire (73 % <80 Hz) | fire x1.15 | 9/0 | |
| ember_hail | air 4, rift/foundry/orchard | fire .6, hail .5 | 3 wounds / 2.4 s in the open | 0/0 | WX-5, WX-13 |
| blizzard | air 6, crags/anchorholds/plinth/quarry/summit | blizzard, howl .4 | sight .45, speed .86, push 3 | 16/0 | WX-20, WX-21, WX-22 |
| freezing_sleet | air 6, crags/moor/holds/plinth/summit/sorrow | hail .3, howl .25, rain | speed .93, sight .8 | 21/15 | ice footsteps sound like stone |
| hailstorm | air 6, roams | hail (5.5 s ping loop), rumble .3, rain | 2 wounds / 3 s | 38/38 | WX-5 |
| fog_bank | ground 10, nine core homes | ghost .12 | sight .33 | 69/30 | not "muffled"; WX-8 |
| dust_storm | air 5, saltpans/downs/saltmarket/road | dust, howl .5 | sight .5, push 3.5 | 22/0 | |
| blood_moon | sky 3, global, clock .18-.8 | heartbeat bed (stumbles) | foe sight 1.4, regen .9 | 34/34 | WX-3, WX-16 |
| aurora_storm | sky 4, global | aurora chord | regen 1.35 | 55/55 | |
| void_storm | sky 3, summit/rift/henge | 41/43 Hz drone (89 % <80 Hz) | sight .8, speed 1.04 | 56/0 | near silent on speakers |
| starfall | sky 5, global | aurora .3; boom is thunder at pitch .5 | meteor hurts within 4.5 m | 56/56 | no whistle |
| ghost_mist | ground 5, ossuary/necropolis/barrows/chapel | ghost | sight .5 | 27/0 | |
| wisp_swarm | ground 5, fen/mere/barrows/stillwater | chimes (5.5 s loop) | sight .9 | 18/0 | never in the Lanternwood |
| tornado | air 3, stillwater/moor/saltpans/downs | tornado bed, howl .5, not positional | pull 7 m/s | 5/1 | |
| dry_lightning | air 6, moor/downs/road/holds/saltmarket | rumble .6, howl .3, thunder | fires: 4 wounds / 1.1 s | 31/16 | WX-1, WX-13, WX-14 |
| eclipse_storm | sky 2, global .3-.8 | rumble .8, void .4 | moon .55, sight .7 | 20/20 | sub-bass only |
| tremors | ground 4, rift/foundry/quarry/well | quake (85 % <80 Hz) | rock: 7 wounds within 2.5 m | 0/0 | silent rock |
| locust_swarm | ground 4, orchard/downs/road/saltmarket | buzz | sight .7, regen .85 | 29/0 | |
| monsoon | air 6, roams | rain, rumble .2 | sight .62, fire .6, speed .9 | 36/36 | |

**Slow fronts.** These are clear, mist, gusts, drizzle, storm, fogbound, windstorm, sleet and frost. They run as a 16-step cycle with
100-190 s per front, offset by 5 steps each saved night (weather.gd:41-53, :169). Mist banks in 14 regions roll downhill (:693-726).

**How other characters react:**
- **Foes** feel the weather only through chase range x sight x heard (enemy.gd:1181).
- **Villagers** switch to a "rain" routine when rain > 0.5 (village.gd:652-658), and to nothing else.
- **Herds** take fright at thunder within 140 m (life_director.gd:1172-1184).
- **Shade cloth** follows the wind (shade.gd:593).

## 4. Sound coverage

| action / place | sound | note |
|---|---|---|
| footsteps | 8 recorded stone takes + synth texture + cloth + staff tap | well layered (character_rig.gd:1391-1416); WX-21 |
| landing, climb, vault, mantle, wade | synth cues | |
| horse hooves | synth, by surface | ignores the weather cover |
| mounting | ward chime | WX-16 |
| lantern, breathing, exertion | none | WX-22 |
| rain | 6 recorded beds by surface, 3 intensities | roof detected by the camera ray |
| wind | recorded bed, 3 gusts, howl | wind_gust_2 is 1.47 s against 5.8 s for the other two |
| thunder | 18 recorded files | WX-1, WX-2 |
| intense kinds | 14 synth 5.5 s loops | WX-3 |
| hail, ember, rock, a strike on you | none | WX-5 |
| grass fire, burning tree, falling meteor, tornado at its base | none / pitched thunder / bed not positional | WX-22 |
| brazier | 1.02 s loop | WX-11 |
| doors, chests, pickups, UI | synth | WX-10, WX-15, WX-17 |
| ambience beds | night 18 s + twin; crickets 4 s; meadow 9 s; leaves 11.8 s; fen 10.5 s; chasm 12.5 s; high wind 13.5 s | short synth loops (scape_synth.gd:246-372) |
| interiors, landmarks | 8 + 7 beds of 12 s | WX-6, WX-7 |
| music | 4 suites, 8 region pieces, 5 boss themes, 5 stingers, 3 interior pieces; measured seams < 0.006 | good; ignores weather (WX-19) |
| unreferenced or duplicate files | enemy_die.wav, pounce_shriek.wav and bolt_impact.wav have no path anywhere | kit/bone_0..2 and kit/flesh_0..2 are byte-identical to hit_bone_* and hit_flesh_* (md5) |

**Inventory:**
- art/audio totals 172 MB.
- Music: 111 MB of 48 kHz stereo Vorbis.
- Weather: 29 files of 44.1 kHz Vorbis, 4.9 MB.
- Enemy: 534 mono WAVs, 46 MB.
- Life: 13 WAVs at 22.05 kHz.

## 5. What is good

- **One wind field for everything.** weather_wind.gd writes eased global wind values every frame (direction over 3 s, strength
  rising in 1.6 s and falling in 3 s, gust phase integrated). 13 shaders read it: grass, leaves, bark, flame, cloth and water.
- **Thunder physics.** The delay is distance / 343 m/s, the sound set is chosen by distance, each strike gets its own low-pass bus,
  and the same file is never played twice in a row. Herds startle at thunder.
- **Rain by surface.** Rain sounds differ by what they fall on, crossfaded at equal power.
- **A well-built composed score.**
  - Stems are started together on one frame.
  - Act changes wait for the bar line, and combat interrupts urgently.
  - Region pieces leave 60-150 s of composed silence.
  - The seams are clean.
- **Careful mixing.**
  - The smallest duck request wins.
  - Occlusion rays run within a budget.
  - The oldest voice is stolen when the pool is full.
  - Stacked repeats step down 4 dB.
  - A 14 ms rise prevents clicks.
  - The night bed has a detuned twin.
  - Indoor muffling is applied.
- **Readable weather state.** WxState exposes eased multipliers that are each read in one place. Snow prints, puddle splashes and
  muffled snow steps work.

## 6. Most immersion per hour of work

1. Make thunder from distant lightning audible (WX-1): one small queue, S.
2. Make the night's living sounds respond to the weather (WX-4): about 1 hour.
3. Fix the interior-bed bug and the 12 s seams (WX-6, WX-7): about 2 hours.
4. Cap the thunder rate and add variants (WX-2): about half a day.
5. Give the hazards impact sounds and an honest cover test (WX-5): about half a day.
6. Lengthen the cricket and fire loops (WX-11): about 2 hours.
7. Remove the charcoal scratch, the cave-door creak and the mount chime (WX-15, WX-16, WX-17): under an hour.
8. Then replace the synth with recorded weather beds and foley (WX-3, WX-10): M to L.

## 7. Coverage table

| file | lines | read in full | verdict |
|---|---|---|---|
| core/life/wildlife/weather.gd | 1139 | yes | solid; the cover ray is cast from the camera; the front's thunder has one player |
| core/weather/weather_director.gd | 371 | yes | clean; the frequency is the problem (WX-9) |
| core/weather/weather_kinds.gd | 227 | yes | homes leave out the Far Reaches (WX-8) |
| core/weather/weather_audio.gd | 76 | yes | sound material is poor (WX-3) |
| core/weather/weather_sounds.gd | 117 | yes | good; too few close takes |
| core/weather/weather_synth.gd | 214 | yes | WX-3 |
| core/weather/weather_wind.gd | 76 | yes | excellent |
| core/weather/weather_play.gd | 166 | yes | WX-5 |
| core/weather/wx_state.gd | 140 | yes | comment at :44 is false |
| core/weather/wx_light.gd | 123 | yes | no defect found |
| core/weather/air_push.gd | 108 | yes | WX-24, WX-25 |
| core/weather/weather_fx.gd | 978 | yes | WX-20, WX-24, WX-25 |
| core/weather/weather_bolts.gd | 977 | no (1-640, 835-870) | WX-1, WX-13, WX-14; meteors (640-835) and warm (870-977) not swept |
| core/weather/weather_trees.gd | 124 | no (1-30, 76-123) | WX-14 |
| core/weather/cover_sim.gd | 881 | no (680-812) | WX-12; the rest not swept |
| core/weather/cover_materials.gd, weather_shapes.gd, weather_litter.gd, weather_bolt_fx.gd, weather_bolt_mesh.gd, weather_fx_tables.gd | 254, 646, 126, 52, 120, 110 | no | not swept (grep found no audio in shapes and litter; bolt_fx pattern() read) |
| core/weather shaders (13) | - | no | not swept |
| core/audio/acoustic_zones.gd | 32 | yes | WX-15 |
| core/audio/cue_bank.gd | 365 | yes (recipe data partly) | WX-10; dead prefix |
| core/audio/cue_router.gd | 446 | yes | WX-4, WX-15, WX-16; the beacon sound plays at the wanderer (:133-136) and toasts are matched by text |
| core/audio/family_voices.gd | 114 | yes | header count is wrong |
| core/audio/interior_beds.gd | 194 | yes | WX-6, WX-7 |
| core/audio/landmark_voices.gd | 235 | yes | WX-7 |
| core/audio/mix_director.gd, mix_priorities.gd | 124, 23 | yes | WX-23 |
| core/audio/music_bank.gd, music_manifest.gd | 106, 32 | yes | fine |
| core/audio/occlusion.gd, race_voice.gd | 37, 66 | yes | mild occlusion; the crowd is not positional |
| core/audio/score_director.gd, score_suites.gd, score_stems.gd | 351, 198, 311 | yes | WX-19, WX-23 |
| core/audio/soundstage.gd, synth_kit.gd | 70, 183 | yes | no weather input; noise() has no release |
| core/world/ambience.gd | 789 | yes | WX-4, WX-11 |
| core/vfx/sfx.gd | 264 | yes | WX-18 |
| core/vfx/foley.gd | 618 | no (1-250, 400-445, 600-618) | WX-21 |
| core/world/atmosphere.gd | 954 | weather parts only (72-98, 276-310) | fine |
| default_bus_layout.tres | 108 | yes | WX-17, WX-23 |
| autoload/settings.gd | 408 | audio parts only | 10 sliders |
| core/world/night_life/weather_life.gd | 379 | no (1-60, 85-240, 330-366) | WX-22 |
| scape_music.gd, scape_synth.gd, life_synth.gd, boss_themes.gd | 301, 917, 392, 671 | no (headers and the parts cited) | another sweep needed |
| enemy_audio.gd, staff_sfx.gd, synth.gd, ui/ui_sound.gd | 386, 513, 360, 118 | no | another sweep needed |

## 8. Not checked

- **Nothing was heard.** Engine levels, whether the master compressor pumps on the sub-bass, and how audible the seams are were all
  inferred from code and decoded files.
- **Brazier loop.** The imported brazier_loop resource's loop_end was not decoded (its import file says loop_end -1, and brazier.gd:79
  forces FORWARD looping).
- **Landmark sounds.** It was not checked whether `landmark_voices._bounds` (:226-235, direct children only) finds every landmark's meshes.
- **Files not swept.** The shaders, most of cover_sim, cover_materials, weather_shapes, weather_litter, weather_bolts 640-835 and
  870-977, and the creature, spell and UI sound scripts.
- **Simulation limits.** The simulation held the camera still and kept the wind direction fixed.
- **Accessibility.** No closed-caption or visual-sound option exists (grep of settings_menu.gd, access.gd and settings.gd). Whether
  one is planned was not checked.
