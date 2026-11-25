# Weather sounds (recorded, 25 Nov)

Luke: "Why does lightning not sound like lightning." Thunder, rain and wind were synthesised in code; they are now cut and cleaned from real
CC0 / public-domain recordings. The synth stays for every other voice (wisp hum, pulse, pads, chime, bolide, the location `high_wind` bed).

## Sources (not committed; all CC0 or public domain, no attribution required)

| Used for | Recording | Author, where | Licence |
|---|---|---|---|
| thunder rolls (bodies) | Porch 1, Porch 2, Chimney 2 of "Rain and Thunder" | CluckFox, itch.io | public domain |
| thunder crackle (the crack's real part) | Dark_Rainy_Night | OpenGameArt | CC0 |
| rain: light, heavy, torrential, leaves, water | Rain_OGG 1-4 | Ylmir, OpenGameArt | CC0 |
| rain on the roof | amb_rain2 (GoPro rain field recording) | OpenGameArt | CC0 |
| water lapping under the water layer, air hiss in the howl | sfx_100_v2 loop_water_01-03, air_01-02 | rubberduck, OpenGameArt | CC0 |
| wind: gust swells, howl | Wind, Wind2, Wind3 | IgnasD, OpenGameArt | CC0 |
| wind bed | dungeon_ambient_1 (drips median-filtered out) | OpenGameArt | CC0 |

## What is in art/audio/weather/

- `thunder_close_0..4` (3.7-6.2 s), `thunder_mid_0..5` (3.7-7.4 s), `thunder_far_0..6` (6.2-11.7 s): mono 44.1 kHz OGG. Rolls are the recordings' own
  events (rain bed removed by spectral subtraction against a rolling percentile floor, then low-passed: 650 Hz close, 950 Hz mid, 330 Hz far).
  The crack is designed: a 1 ms-attack snap, a one-cycle N-wave, a sizzle of sparse clicks and a real crackle burst from Dark_Rainy_Night, over a
  decaying sub-bass sweep (72 to 30 Hz). Close = crack + body + sub, mid = softer crack (4.5 kHz low-pass) + body, far = rolls only.
- `rain_light`, `rain_heavy`, `rain_torrential` (open ground), `rain_leaves`, `rain_roof`, `rain_water`: stereo loops, 21-30 s, equal-power
  crossfaded seams, `loop=true` in the import.
- `wind_bed` (44 s loop), `wind_gust_0..2` (one-shot swells), `wind_howl` (24 s loop, swells pitched 1.35-2.1x laid round a ring: no seam).

Levels follow the old synth streams (peak-normalised 0.9, integrated -22 to -15 LUFS): close thunder about -20 LUFS, mid and far -22, heavy rain
-15.5, torrential -13, light -17, roof -16.5, leaves -15, water -16, wind bed -21, gusts and howl -17.

## How the game uses them

`core/weather/weather_sounds.gd` is the bank. Thunder: the callers keep the distance / 343 m/s delay; the set is chosen by distance (close under
400 m, mid under 1100 m, far beyond), a variant never plays twice running, pitch and level jitter, and each thunder player sits on its own
low-pass bus whose cutoff falls with distance (20 kHz at the strike's foot to 1 kHz at 3 km). Rain: the Weather node crossfades the three open
beds by the rain's strength and keeps the surface layers (leaves, roof, water) driven as before. Wind: the bed follows the gust as before, a gust
swell plays when a gust arrives, the gale kind's bed is the howl.

## Rebuilding

`tools/audio/weather_thunder.py` and `tools/audio/weather_beds.py` (numpy, scipy, soundfile, pyloudnorm; run through `tools/blender/run_guarded.sh`):
`weather_thunder.py <sources_dir> art/audio/weather [report_dir]`, same for `weather_beds.py`. After a rebuild, `--import` and set `loop=true` in the
bed `.import` files.
