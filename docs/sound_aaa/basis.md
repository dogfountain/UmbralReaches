# Sound rework: basis and design (24 Nov)

Luke: "Sound needs a complete rework and the ambient music is Terrible." The source changes: music is **composed** (melody, harmony,
orchestration as note data) and rendered from CC0 sample libraries (VSCO 2 Community Edition, VCSL); effects and ambience are generated
locally with an open model (Stable Audio Open) and edited and layered in-house. The runtime systems (score_director, cue_router,
mix_director, acoustic_zones, occlusion, soundstage, interior_beds, landmark_voices, family_voices) stay; they get better material.
NPC babble (family_voices) stays as it is: Luke's rule.

## 1. Research, and what it says for us

Searches done 24 Nov. Where a search returned nothing on a point, the point is marked and the design rests on general craft, not on a citation.

**Adaptive music.** Two families. *Horizontal re-sequencing* switches between musical cues as the game changes, rearranging the order
of segments; *vertical layering* adds and removes instrument layers that fade in and out with the action; the usual answer is a hybrid
(a horizontal structure of segments, with layers inside each; Winifred Phillips' GDC 2021 talk describes a "success" melody layered
over whatever segment is playing). Stingers should be written to sit in the current key and harmony so they never clash.
- Horizontal re-sequencing and dynamic transitions, Game Developer (GDC 2021): https://www.gamedeveloper.com/audio/horizontal-resequencing-and-dynamic-transitions-for-game-music-composers-from-spyder-to-sackboy-gdc-2021-
- Hybrid horizontal/vertical structure, Game Developer (GDC 2021): https://www.gamedeveloper.com/game-platforms/hybrid-horizontal-vertical-structure-for-game-music-composers-from-spyder-to-sackboy-gdc-2021-
- Berklee Online, dynamic music techniques (layers, stingers): https://online.berklee.edu/takenote/?p=14985
- Overview: https://en.wikipedia.org/wiki/Adaptive_music
- *Not found by the searches:* implementation details of Red Dead Redemption 2's and Ghost of Tsushima's systems, and bar-synchronous
  transitions as such. We use the standard technique (quantise a change to the next bar line of the playing material), which needs no citation.

**Ambient-first scoring (Elden Ring and its kind).** The open-world score is sparse and situational: long stretches carry only the
environment, music arrives in brief bursts for places and for combat, and the gentler pieces are kept apart from the boss themes. The
ambient writing is long-held notes: drone, slow string figures, a lone voice or woodwind; "figurative silence" is composed.
- Sound and Screen: Analysis of Elden Ring: https://blog.richmond.edu/mus226-sp22-02/?p=38
- Elden Ring OST review (sparse use, ambient vs boss disc): https://www.rpgfan.com/music-review/elden-ring-original-soundtrack/
- Video game active ambient music and figurative silence, Game Developer: https://gamedeveloper.com/audio/video-game-active-ambient-music-and-figurative-silence
- The sound of silence, PC Gamer: https://www.pcgamer.com/uk/the-sound-of-silence
- *Not found:* a developer statement that Elden Ring's ambient layers use choir or bowed metal; we take the palette from the genre, not from a source.

**Mix, HDR, priorities.** HDR audio (Wwise, Frostbite) treats loudness as a stand-in for importance: sounds above a threshold are pushed
down and duck the quieter ones; two sounds at equal loudness do not duck each other; the waveform is not compressed, the *relationship* is
managed. It suits 3D-world sounds, not UI or non-diegetic music. Beds are a 2D omnipresent base with 3D spot ambiences attached to
places to pull the ear around. Reference targets: music, ambience, SFX and UI near -16 dB RMS, dialogue +4 above; long-term loudness
spans roughly -13 to -23 LU with background ambience at the quiet end.
- Wwise HDR overview and best practices, Audiokinetic: https://www.audiokinetic.com/en/blog/wwise-hdr-overview-and-best-practices-for-game-mixing
- Adaptive mixing in Frostbite (HDR): https://www.slideshare.net/slideshow/adaptive-mixing-in-frostbite/3128152
- Roblox, Beyond the Dark sound design (beds and spot ambiences): https://create.roblox.com/docs/en-us/resources/beyond-the-dark/sound-design
- Loudness processing for games, Audiokinetic: https://audiokinetic.com/zh/loudness-processing-best-practice-chapter-3-scalable-loudness-processing-for-games
- *Not found:* transient + body + tail layering as a named recipe. It is standard sound-design practice (a click for the contact, the
  body for the weight, a tail for the room); the recipe in section 5 is ours.

## 2. The music design

**Palette.** Dark fantasy, modal, sparse. Drones in low strings and horn, a tubular bell (the realm's bell), a solo cello or flute for the
tune, a harp's single notes, choir (until a VCSL choir is mapped: the quiet organ stands in), tam-tam and timpani for weight.
Nothing is a loop wall: the regions' pieces are 100 to 135 s each, played once, followed by 60 to 150 s of nothing; the act's bed breathes
(swells and hushes on a 105 s cycle).

**One tune through the whole game.** The Hearth motif (D F A G F E D: scale degrees 1 3 5 4 3 2 1) is the village's tune. In the peal
(act 2) bells ring its skeleton rising from the bottom. In Aurel's act the *same notes* sound in a scale whose fourth has gone sharp (G
sharp): the tune with one wrong note; then upside down. In the ending it is D major: the wrong note put right. The Ascended Warden's
theme is that tune inverted in brass; the Anchoress's is the peal motif gone sharp. A player who has walked the acts hears the same
phrase change colour. The regions each have their own mode and a short tune of their own.

**Structure.** *Suites* (4: hearthward, peal, aurel, ending): eight stems sharing tempo, key and length (32 bars), so any set fades in
together and stays locked: `bed_low`, `bed_mid`, `bed_high` (the explore bed in three layers), `tension`, `combat_lo`, `combat_hi`,
`aftermath`, `rest`. *Regions* (8): one long ambient piece each. *Bosses* (5): two stems (`base`, `high`), looped, `high` fades in as the
phases heat. *Stingers* (5): short phrases in the act's key.

**Transitions.** All stems of the active suite play from one frame and only their volumes move (no drift, no seam; the loop folds the
reverb tail onto the start). A change of suite (an act turns) waits for the playing suite's next *bar line* and crosses over for one bar.
Stingers are cues (CueBank) that duck the music and beds through mix_director.

## 3. The composition list

| piece | key / mode | tempo | length | instruments (VSCO 2 CE) |
|---|---|---|---|---|
The score is GOTHIC AND MARTIAL, carried by a full orchestra (Luke, 25 Nov; build style of Destiny 2's Taken King and Red War, never their tunes):
a men's choir chanting plainchant in unison and organum (Latin-like syllables), a church organ with a 16' and 32' pedal, slow low brass, tolling
bells, ritual field drum, marching snare and timpani, mournful solo voice and strings over drones, grand swelling climaxes, modal harmony
(aeolian, phrygian, dorian) with the occasional cluster, a heavy low end (sub drops under every hit and braam) and a lifted top (air shelf on
the bright stems). The choir is synthesised (`synth.py`: per-singer formants, vibrato, detune, onset scatter, breath, consonants). Folk colour
stays only in the village: Hearthward's `rest` stem (harp, cello, viola). Instrument names below are `instruments.json` names; pitches are
written as semitones above the tonic (`compose/cine.py`; `chant`, `organ_floor`, `sub_under` are the gothic helpers). The per-piece
descriptions below are the v2 cinematic palette; v3 adds the chant, organ floor, field drum and snare, solo voice and sub drops to each.

| piece | key / mode | tempo | length | instruments |
|---|---|---|---|---|
| hearthward (act 1 suite) | D dorian | 66, 4/4 | 32 bars, 116 s | sub, basses, divisi cellos, tuba pedal, choir (oo), horns, violas, violin harmonics, brass swells (braams) cut by war drum and gong; the tune in solo cello and horn; bells, celesta, wine glass; tension: tremolo cluster, heartbeat, air; combat: taiko, war drum, bass/cello ostinato, trombone stabs, anvil, then horn motif, spiccato violins, choir, toms, cymbal risers; `rest` (village): harp, cello, viola |
| peal (act 2 suite) | A aeolian | 88, 4/4 | 32 bars, 87 s | as above; the tune in tubular bells; a fifth drone in horns; bells rising from the bottom; E major (the wrong note) at the cadence |
| aurel (act 3 suite) | D "wrong" (D E F G# A Bb C) | 58, 4/4 | 32 bars, 132 s | as above with a morphing choir, wine glass and violin; diminished and tritone chords; a clock tick counting under the tension |
| ending (the door is shut) | D ionian | 54, 4/4 | 32 bars, 142 s | as above, the tune in major; the choir (ah) in most segments |
| region_thornwood | E phrygian | 64, 3/4 | 44 bars, 124 s | sub, basses, cellos on a flat second, bass pizzicati, wood knocks (tom), far heartbeat, men's choir, horn and tuba swell with a hit, timpani roll, violin harmonics, breath |
| region_fen | F# aeolian | 84, 6/4 | 28 bars, 120 s | sub, cellos, far women's choir (ah), violas, drowned tubular bells, wine glass, celesta tune, a deep rumble, far thunder |
| region_moor | A dorian | 62, 5/4 | 30 bars, 145 s | wind (air), a lone horn tune, answer in cello, frame-drum heartbeat, empty fifths, a choir in the wind, distant brass |
| region_downs | E aeolian | 92, 4/4 | 28 bars, 73 s | horns and violas in slow minor chords, timpani roll swells landing on the war drum, the tune in horn and cello, choir, bell |
| region_rift | C locrian | 40, 4/4 | 24 bars, 144 s | tuba, trombones, horns in long swells cut by war drum and gong, choir cluster, anvil far down, rumble, cymbal swell, gong scrape |
| region_ossuary | B phrygian | 46, 4/4 | 28 bars, 146 s | pipe organ, men's choir, tolled bell, bones (toms), gong, grave drum, the tune in cello and horn |
| region_heights | Bb lydian | 58, 3/4 | 28 bars, 87 s | high strings, violin harmonics, horn calls, trombone and tuba swells, timpani thunder rolls, soprano choir, wine glass, celesta |
| region_salt | F# dorian | 84, 7/4 | 26 bars, 130 s | breath (air), wine glass, deep sub, violin harmonic tune, choir (oo), a taiko hit once in a long while, bass pizzicati |
| boss_thornwarden | E phrygian | 100, 3/4 (6/8 lurch) | 40 bars, 72 s | taiko, war drum, cello/bass ostinato on the flat second, trombones, tuba, men's choir, wood tune in horns; high: toms, violins, shouted choir, cymbal risers; a two-bar breakdown and a landing |
| boss_bone_abbot | B phrygian dominant | 56, 4/4 | 24 bars, 103 s | pipe organ, basses, choir chanting the tune, tolling bells every second bar, slow war drum |
| boss_ascended_warden | D "wrong" | 112, 4/4 | 40 bars, 86 s | cello/bass ostinato, trombones, horns, choir, snares; the Hearth motif inverted |
| boss_r37_anchoress | A phrygian dominant | 132, 7/4 | 28 bars, 89 s | anvil pulse, cellos, soprano choir, bells (the peal gone sharp); high: shrieking tremolo violins, brake drum |
| boss_r37_hierarch | C# locrian | 52, 4/4 | 24 bars, 111 s | tuba, sub, organ, full choir (morphing), gong and taiko, bells; high: choir top, rumble |
| stinger_victory | D ionian | 72 | 6 bars, 20 s | war drum, gong, the Hearth motif in low horns over trombones, choir on D major, bells rising, celesta |
| stinger_defeat | D aeolian | 60 | 5 bars, 20 s | war drum, gong, trombones and tuba sinking, cellos 5-4-3-2-1, men's choir dying, rumble |
| stinger_act | A aeolian | 80 | 6 bars, 18 s | the peal in tubular bells, horn fifth, trombones, choir, timpani roll, hit and gong |
| stinger_discovery | D lydian | 76 | 3 bars, 9.5 s | celesta, wine glass, choir (ah), violas, sub, a bell |
| stinger_quest | D dorian | 84 | 2 bars, 5.7 s | celesta, solo cello, a horn swell, a soft war drum |

14 Dec: the tempo, metre and length columns are the rendered pieces' (`core/audio/music_manifest.gd`: bpm, beats per bar, bars x
bar_sec); they had kept the first plan's figures (Hearthward read 72 bpm, 107 s; it is 66 bpm, 116 s). A stinger's length is its bars:
its file runs on for the ring-out (stinger_discovery's 3 bars are 9.5 s, its file 14.5 s).

22 pieces, 52 stems. The notes are plain data (`tools/music/build.py dump DIR`); `build.py list` prints the table with note counts.
"Composed" means the motifs, modes, progressions, instrumentation, entrances and silences are written by hand in `tools/music/compose/`;
accompaniment figures (ostinati, arpeggios, drips) are expanded from them by seeded functions, so the same score always renders the same.

## 4. The pipeline (tools/music)

`score.py` (Piece, Track, Note as JSON-serialisable data) -> `compose/` (the pieces) -> `render.py` (SFZ renderer) -> `master.py`
(loudness and limiter) -> `build.py` (OGG stems, `piece.json`, and `core/audio/music_manifest.gd`). `sfz.py` parses the libraries;
`extras.py` writes SFZ for VSCO's loose one-shot WAVs (bass drum, snare, log drum, gong, claves); `instruments.json` maps our instrument
names to the library's SFZ files per articulation. `test_renderer.py` proves the renderer on a synthetic sine SFZ.

Renderer: per note it picks the region by key and velocity layer and round-robin (`seq_*` cycling, `lorand/hirand` random), pitch-shifts
by Catmull-Rom resampling, sustains past the sample by crossfade-looping (SFZ loop points, else the back half), shapes attack/release
(the gate closes at the note's end; plucks and drums ring out), places it with constant-power pan. Per track: gain, dB automation line,
legato (a slur melts the old note into the new), seeded humanised timing and velocity. Per stem: sends summed per space and convolved with a
synthetic hall (three bands decaying at their own rates); a looping piece folds its tail back onto the start. Mastering: BS.1770
K-weighted gated loudness on the reference mix to the role's target (suite -30 LUFS, region -31, stinger and boss -23), then one linked
look-ahead limiter (-1.5 dBFS) computed on the sum of all stems and applied to each (any combination of stems stays under the ceiling).

## 5. SFX and ambience (tools/sfx_ai)

371 sounds on the list (`docs/sound_aaa/sfx_list.md`, generated from the game's banks, with a check that fails when a sound has no
prompt): 114 cue_bank cues, 21 creature voice sets x acts (168 voices), 24 enemy footstep sets, 39 kit/player/life one-shots,
11 ambience beds, 15 ambience spot sounds. Each has a prompt and a **layering recipe** by kind:

- *transient* (the first 20 to 80 ms: the click, the strike; high-passed, dry), *body* (the sound itself), *sub* (a low thump under big
  things), *tail* (the room: a decaying ring, delayed under the body, quiet). Impacts use all four; UI one or two; bosses sub + body + a
  10 s hall tail; creature voices body + breath + small-cave tail.
- `generate.py` makes each layer as its own clip (Stable Audio Open, seeds fixed per sound/take/layer); `post.py` trims, band-limits,
  aligns on the onsets, sums, fades, sets peak/loudness, and for beds crossfades the end into the start (equal power) and checks the seam.
- Beds are 30 s loops at -34 LUFS; they carry no melody and no sharp transients so the loop cannot be heard.

## 6. The mix

Priorities (mix_priorities.gd, MixDirector.priority): **dialogue > boss stinger > combat > stinger > music > ambience spots > ambience
beds**, as a fixed loudness window (0, -3, -6, -8, -14, -17, -22 LU under dialogue). A category speaking pushes the ones beneath it down
by its table of dB for its hold and eases them back slowly; the smallest request wins so nothing stacks into silence. Dialogue: Music -10,
Ambience -7. Boss stinger: Music -14, Ambience -9. Stinger: -10 / -6. Combat (re-issued every 5 s while the fight is on): Ambience -4.5.
Menu: -4 / -6. The SFX buses keep their gentle compressor; the Music bus a slow one; the master limiter sits last.
HDR here is bus-level and by category rather than a per-voice threshold, because the engine's buses are the tool; the table is the
single place to tune.

**Ambience by place.** Beds (a 2D omnipresent base from `Ambience.SCAPES`, 11 beds blended per soundscape) and spot sounds (3D, scattered
by `Ambience.SPOTS` per soundscape, 15 sounds) are unchanged in structure; the AI pass replaces their material. The composed score plays
the explore bed per region (table below); the generative lyre is off while composed stems play.

| soundscapes | composed explore piece | acoustic room (Ambience.PLACES / ROOMS / AcousticZones) |
|---|---|---|
| village, chapel, heath, tavern, fields | the act's suite bed (hearthward / peal / aurel / ending) | open air; tavern: small warm room |
| wood, ring, holds, orchard, lanternwood, southwood, sorrow | region_thornwood | wood: short soft reverb |
| fen, tally, mere, reedmere, stillwater, nave, barrowheath | region_fen | marsh: damp, short |
| moor | region_moor | open |
| downs | region_downs | open |
| salt | region_salt | open, a far echo |
| crossing (the Rift) | region_rift | rift: enormous slow reverb |
| ossuary, necropolis, charnel | region_ossuary | ossuary / crypt: long dark reverb |
| summit, quarry, foundry, anchorholds, fell, cairns, bellfall, arches, plinth, siege, well | region_heights | heights: a single far echo |
| interiors (hall, cave, crypt) | (the beds of interior_beds.gd) | hall / cave / crypt rooms |

## 7. Running it once the libraries and the model are in

```sh
PY=/Applications/Blender.app/Contents/Resources/5.2/python/bin/python3.13    # any python with numpy
$PY tools/music/test_renderer.py                                              # the renderer's checks (no samples)
$PY tools/music/build.py render --lib art/audio/_libs/vsco2 --out art/audio/music      # all 22 pieces: OGG stems (minutes, not hours)
$PY tools/music/build.py manifest                                             # core/audio/music_manifest.gd (already committed)
# SFX (after the model is installed, in a venv with torch + diffusers):
python tools/sfx_ai/sfx_list.py --check && python tools/sfx_ai/generate.py --model ~/models/stable-audio-open-1.0 --out $SCRATCH/sao_raw
$PY tools/sfx_ai/post.py --raw $SCRATCH/sao_raw --out $SCRATCH/sao_final --ogg
```
The choir is synthesised (`synth.py`: no sung-voice samples exist in the CC0 libraries) and the VCSL drums come from
`build.py vcsl` (extracts the folders the score uses from `art/audio/_libs/VCSL-1.2.2-RC.zip`). Review tools (nobody can listen in CI):
`analyze.py` (loudness, band shares, clipping, loop-seam test, `--notes` ranges, `--voicing` chords, `--spec` spectrograms), `probe.py`
(level and spectrum of one note per instrument), `suite.py` (the listening suite MP3: every piece at the same loudness, with a tracklist).
Sounds the model makes are not yet wired to the cue bank (it plays synth cues today); the AI pass writes files under
`art/audio_ai/` and CueBank/Enemy audio pick them up in the next step.

**Round 9, score v8 (Luke 25 Nov).** Two asks done in `tools/music/compose/v8.py` (a finishing pass every piece goes through after its builder; Hearthward is left as it was) and `compose/organ.py`:
- *Organ in about 30% of the whole score* (`analyze.py --organ`: share of stem-seconds with an organ note sounding). The old flat organ tracks are removed; PLANS in v8.py write real organ onto the
  sections of Aurel, Peal and the Ending, the Ossuary, Rift and Heights regions, the Bone Abbot and Hierarch, three stingers (act, victory, defeat) and the hall and crypt: pedal lines (root, fifth, approach tone),
  three-voice chorales that move by the smallest steps and are lifted before each phrase end, manual melodies in four-bar arches, box swells, a hard-played `drive` under fights; registration changes
  (soft = quiet organ + 16', mid = loud organ, full = + mixture an octave up and the 32', tutti = + a second manual and 4' pedal) are changes of track, phrase hairpins are a volume line on each track.
  Everything else (Hearthward, Thornwood, Fen, Moor, Downs, Salt, Thornwarden, Ascended Warden, Anchoress, the cave, discovery, quest) has no organ.
- *Organ-like sustain capped* (`analyze.py --sustain`): long held string, brass and wind notes are cut into 2 to 3 s bow strokes and breaths on a phrase arc (swell in, decay out, new onset at each change); the
  longest end in spiccato, pizzicato or staccato figures; chords of four or more notes are thinned to three; velocity humanised about 10% and timing 16 to 24 ms; combat and boss music sends 45% less to the hall.
- *Rift*: the chord moved every six bars, and the three swells stood on one pitch set for 30 s; the plan now moves every two bars and each swell and the choir cluster change half-way (`--stasis`: H0/12s).
- *Seams*: `render._seam_fix` shares a level step across the loop point out over 0.7 s each side and bends away a real jump over the last 6 ms; `analyze.py --seam` now skips the pieces that do not loop (regions end in silence by design).
