extends RefCounted
## Every one-shot the sound rework adds, as data. A cue is {"len": seconds, "layers": [layer, ...], "post": [[filter, Hz]], "db": level}
## and a layer is [kind, t, ...] (see RECIPES below; kinds are synth_kit.gd's instruments). The bank renders the whole shelf once,
## on a worker thread started at the night's load, caches each cue's bytes through GenCache, and hands out AudioStreamWAVs; until a
## cue is rendered it is simply not played (never built on the main thread: frame stutter is the top complaint).
##   CueBank.warm()                         start the worker (the Soundstage does, once)
##   CueBank.play(host, id, db, pitch)      non-positional, on the UI bus for interface cues and the SFX bus for the rest
##   CueBank.play_at(id, at, db, pitch)     positional, through the shared voice pool (Sfx)
##   CueBank.stream(id)                     the stream or null
##   CueBank.has(id) / ids()                the shelf
##   CueBank.release()                      drop every stream and the bytes (the zone leaving the tree)
## Cue groups: ui_* (menus, map, Count, Chronicle, photo shutter), world (doors, chests, pickups, fires, beacons, camp, horse),
## night (eclipse, moths, fog), combat (hurt, block, parry, crit, schools, tells), story (quest, discovery, stingers) and the
## five bosses' intro / phase / death (boss_<id>_<what>). Load by path: const CueBank := preload("res://core/audio/cue_bank.gd")

const Kit := preload("res://core/audio/synth_kit.gd")
const GenCache := preload("res://core/world/realm/gen_cache.gd")
const TaskLedger := preload("res://core/util/task_ledger.gd")
const FamilyVoices := preload("res://core/audio/family_voices.gd")
const MusicBank := preload("res://core/audio/music_bank.gd")
const SELF := "res://core/audio/cue_bank.gd"
const VERSION := 2                      ## 30 Nov: the foley instruments and the reworked doors, chests, hazards and chimes

## layer kinds and their fields:
##   ["sine", t, dur, f, f_end, a, atk, dec]      ["bell", t, f, a, dec]            ["pluck", t, f, a, dec]
##   ["noise", t, dur, a, lo, hi, atk, dec, trem] ["thud", t, f, f_end, dur, a]     ["choir", t, dur, f, a, atk]    ["horn", t, dur, f, a, atk]
##   ["crackle", t, dur, a, rate, lo, hi]         ["creak", t, dur, rate0, rate1, a, res]          ["grains", t, dur, a, n, lo, hi]
##   ["ring", t, f, a, dec]                       ["sweep", t, dur, a, f0, f1, atk, dec]           (synth_kit.gd: the foley instruments, 30 Nov)
const RECIPES := {
	# --- the interface ---
	"ui_open": {"len": 0.4, "db": -19.0, "layers": [["sine", 0.0, 0.2, 392.0, 0.0, 0.5, 0.004, 0.07], ["sine", 0.05, 0.25, 587.0, 0.0, 0.4, 0.004, 0.09]]},
	"ui_close": {"len": 0.4, "db": -20.0, "layers": [["sine", 0.0, 0.2, 587.0, 0.0, 0.45, 0.004, 0.06], ["sine", 0.05, 0.25, 392.0, 0.0, 0.4, 0.004, 0.09]]},
	"ui_page": {"len": 0.45, "db": -23.0, "layers": [["noise", 0.0, 0.22, 0.5, 1500.0, 6500.0, 0.02, 0.09, 0.0], ["noise", 0.11, 0.2, 0.35, 1800.0, 7000.0, 0.02, 0.08, 0.0]]},
	"ui_map_open": {"len": 0.9, "db": -18.0, "layers": [["noise", 0.0, 0.55, 0.45, 700.0, 5000.0, 0.08, 0.3, 17.0], ["thud", 0.5, 150.0, 90.0, 0.12, 0.35], ["sine", 0.52, 0.3, 523.0, 0.0, 0.2, 0.01, 0.1]]},
	"ui_map_close": {"len": 0.7, "db": -20.0, "layers": [["noise", 0.0, 0.4, 0.4, 700.0, 4500.0, 0.05, 0.2, 14.0], ["thud", 0.35, 130.0, 80.0, 0.1, 0.3]]},
	"ui_map_pin": {"len": 0.3, "db": -17.0, "layers": [["thud", 0.0, 900.0, 300.0, 0.08, 0.5], ["noise", 0.0, 0.03, 0.4, 2500.0, 9000.0, 0.001, 0.01, 0.0], ["sine", 0.02, 0.2, 1175.0, 0.0, 0.18, 0.002, 0.07]]},
	"ui_deny": {"len": 0.45, "db": -17.0, "layers": [["sine", 0.0, 0.18, 196.0, 185.0, 0.55, 0.004, 0.08], ["sine", 0.12, 0.25, 165.0, 150.0, 0.55, 0.004, 0.1]]},
	"ui_buy": {"len": 0.8, "db": -16.0, "layers": [["bell", 0.0, 1568.0, 0.35, 0.35], ["bell", 0.07, 2093.0, 0.3, 0.3], ["noise", 0.0, 0.05, 0.4, 3000.0, 9000.0, 0.001, 0.015, 0.0]]},
	"ui_equip": {"len": 0.5, "db": -18.0, "layers": [["noise", 0.0, 0.14, 0.55, 400.0, 2600.0, 0.006, 0.05, 0.0], ["thud", 0.04, 210.0, 120.0, 0.1, 0.4], ["bell", 0.1, 1319.0, 0.12, 0.15]]},
	"ui_unequip": {"len": 0.4, "db": -20.0, "layers": [["noise", 0.0, 0.1, 0.45, 400.0, 2400.0, 0.006, 0.04, 0.0], ["thud", 0.03, 180.0, 110.0, 0.08, 0.3]]},
	"ui_toast": {"len": 0.7, "db": -22.0, "layers": [["bell", 0.0, 880.0, 0.35, 0.5]]},
	"ui_count_open": {"len": 1.6, "db": -16.0, "layers": [["bell", 0.0, 220.0, 0.5, 1.2], ["noise", 0.05, 0.3, 0.3, 1500.0, 6000.0, 0.03, 0.12, 0.0], ["choir", 0.2, 1.2, 330.0, 0.18, 0.5]]},
	"ui_chronicle": {"len": 1.3, "db": -18.0, "layers": [["noise", 0.0, 0.55, 0.3, 3000.0, 9500.0, 0.05, 0.4, 22.0], ["bell", 0.5, 1047.0, 0.3, 0.7]]},
	"ui_shutter": {"len": 0.35, "db": -14.0, "layers": [["noise", 0.0, 0.02, 0.8, 1000.0, 9000.0, 0.001, 0.008, 0.0], ["thud", 0.07, 260.0, 140.0, 0.06, 0.5], ["noise", 0.13, 0.025, 0.6, 900.0, 8000.0, 0.001, 0.01, 0.0]]},
	"ui_slider": {"len": 0.08, "db": -26.0, "layers": [["sine", 0.0, 0.05, 1800.0, 1700.0, 0.4, 0.001, 0.02]]},
	# --- the world ---
	# a door is a latch lifted, a hinge grinding (stick-slip on iron, its pitch climbing as the weight swings) and the leaf settling
	# against its stop; shut, it is the slam, the latch dropping and a rattle of the frame (WX-10: these were a sine glide and noise)
	"door_open": {"len": 1.3, "db": -11.0, "layers": [["ring", 0.0, 1850.0, 0.28, 0.05], ["noise", 0.0, 0.03, 0.3, 1500.0, 6000.0, 0.001, 0.01, 0.0], ["creak", 0.08, 0.8, 35.0, 95.0, 0.45, 620.0], ["noise", 0.1, 0.8, 0.12, 250.0, 1400.0, 0.2, 0.4, 0.0], ["thud", 0.95, 110.0, 65.0, 0.14, 0.4], ["grains", 0.96, 0.12, 0.12, 4, 900.0, 3500.0]]},
	"door_close": {"len": 0.9, "db": -10.0, "layers": [["noise", 0.0, 0.12, 0.25, 300.0, 1800.0, 0.04, 0.05, 0.0], ["thud", 0.1, 130.0, 52.0, 0.22, 0.75], ["noise", 0.1, 0.06, 0.4, 600.0, 3500.0, 0.001, 0.025, 0.0], ["ring", 0.2, 2100.0, 0.3, 0.06], ["grains", 0.12, 0.25, 0.15, 6, 700.0, 4000.0]]},
	"chest_open": {"len": 1.5, "db": -11.0, "layers": [["ring", 0.0, 2400.0, 0.22, 0.04], ["creak", 0.05, 0.55, 45.0, 110.0, 0.4, 780.0], ["noise", 0.05, 0.5, 0.12, 300.0, 1600.0, 0.1, 0.25, 0.0], ["thud", 0.62, 100.0, 58.0, 0.16, 0.45], ["grains", 0.63, 0.15, 0.1, 4, 1200.0, 4500.0], ["bell", 0.75, 1319.0, 0.18, 0.6]]},
	"pickup": {"len": 0.6, "db": -17.0, "layers": [["pluck", 0.0, 659.0, 0.4, 0.3], ["pluck", 0.07, 988.0, 0.35, 0.3]]},
	"pickup_rare": {"len": 1.4, "db": -13.0, "layers": [["bell", 0.0, 880.0, 0.35, 0.9], ["bell", 0.09, 1319.0, 0.3, 0.8], ["bell", 0.2, 1760.0, 0.25, 0.8]]},
	"ash_gain": {"len": 0.6, "db": -20.0, "layers": [["noise", 0.0, 0.3, 0.4, 2000.0, 8000.0, 0.002, 0.1, 40.0], ["bell", 0.05, 1568.0, 0.15, 0.3]]},
	"kindle_breath": {"len": 2.0, "db": -14.0, "layers": [["noise", 0.0, 1.8, 0.5, 200.0, 1500.0, 0.3, 0.6, 0.0], ["sine", 0.0, 1.8, 110.0, 220.0, 0.35, 0.4, 0.8]]},
	"beacon_light": {"len": 3.2, "db": -9.0, "layers": [["horn", 0.0, 2.6, 98.0, 0.5, 0.5], ["bell", 0.6, 196.0, 0.4, 1.6], ["choir", 0.8, 2.2, 392.0, 0.2, 0.7]]},
	"camp_begin": {"len": 4.0, "db": -14.0, "layers": [["choir", 0.0, 3.6, 196.0, 0.3, 1.4], ["noise", 0.0, 3.6, 0.15, 1500.0, 7000.0, 0.5, 2.5, 33.0]]},
	"camp_end": {"len": 3.0, "db": -12.0, "layers": [["bell", 0.0, 392.0, 0.4, 1.2], ["bell", 0.5, 587.0, 0.35, 1.0], ["choir", 0.3, 2.4, 294.0, 0.18, 0.8]]},
	"horse_bond": {"len": 1.8, "db": -14.0, "layers": [["sine", 0.0, 0.5, 260.0, 190.0, 0.3, 0.05, 0.25], ["noise", 0.0, 0.5, 0.25, 300.0, 1300.0, 0.05, 0.25, 14.0], ["bell", 0.6, 784.0, 0.22, 0.9]]},
	"horse_nicker": {"len": 0.7, "db": -15.0, "layers": [["sine", 0.0, 0.4, 300.0, 210.0, 0.25, 0.04, 0.2], ["noise", 0.0, 0.4, 0.3, 300.0, 1400.0, 0.04, 0.2, 16.0]]},
	"landmark_hum": {"len": 4.0, "db": -22.0, "layers": [["choir", 0.0, 3.8, 98.0, 0.3, 1.5], ["sine", 0.0, 3.8, 49.0, 0.0, 0.25, 1.0, 3.0]]},
	# --- the living night ---
	"eclipse_warn": {"len": 7.0, "db": -14.0, "layers": [["sine", 0.0, 6.5, 55.0, 0.0, 0.5, 3.0, 4.0], ["sine", 0.0, 6.5, 57.0, 0.0, 0.4, 3.0, 4.0], ["choir", 1.0, 5.5, 110.0, 0.15, 3.0]]},
	"eclipse_total": {"len": 8.0, "db": -12.0, "layers": [["choir", 0.0, 7.5, 110.0, 0.25, 2.0], ["choir", 0.0, 7.5, 165.0, 0.18, 2.0], ["bell", 0.4, 55.0, 0.5, 3.0], ["sine", 0.0, 7.5, 36.0, 0.0, 0.4, 1.5, 5.0]]},
	"eclipse_return": {"len": 5.0, "db": -11.0, "layers": [["bell", 0.0, 220.0, 0.4, 1.8], ["bell", 0.7, 330.0, 0.35, 1.6], ["bell", 1.4, 440.0, 0.3, 1.4], ["noise", 0.0, 4.0, 0.12, 2000.0, 8000.0, 1.5, 1.5, 0.0]]},
	"moth_flutter": {"len": 0.5, "db": -26.0, "layers": [["noise", 0.0, 0.35, 0.3, 3000.0, 9000.0, 0.03, 0.18, 38.0]]},
	"fog_breath": {"len": 3.2, "db": -24.0, "layers": [["noise", 0.0, 3.0, 0.5, 100.0, 700.0, 1.0, 1.2, 0.0]]},
	# --- the weather that hurts, heard (30 Nov, WX-5 / WX-22: hail, embers, a tremor's rock and a strike's charge were silent) ---
	"hail_hit": {"len": 0.5, "db": -12.0, "layers": [["ring", 0.0, 2900.0, 0.3, 0.05], ["noise", 0.0, 0.03, 0.5, 2500.0, 9000.0, 0.0005, 0.01, 0.0], ["thud", 0.0, 420.0, 230.0, 0.05, 0.4], ["grains", 0.03, 0.3, 0.3, 6, 3000.0, 8000.0]]},
	"ember_hit": {"len": 0.8, "db": -12.0, "layers": [["crackle", 0.0, 0.25, 0.6, 60.0, 1500.0, 7000.0], ["noise", 0.02, 0.7, 0.3, 2500.0, 9000.0, 0.01, 0.22, 0.0], ["thud", 0.0, 220.0, 140.0, 0.05, 0.25]]},
	"rock_whistle": {"len": 1.2, "db": -12.0, "layers": [["sweep", 0.0, 1.05, 0.5, 2600.0, 700.0, 0.35, 0.6], ["grains", 0.2, 0.85, 0.22, 10, 300.0, 2500.0]]},
	"rock_crunch": {"len": 1.4, "db": -7.0, "layers": [["thud", 0.0, 90.0, 40.0, 0.4, 0.9], ["noise", 0.0, 0.5, 0.6, 120.0, 2500.0, 0.001, 0.15, 0.0], ["grains", 0.02, 1.0, 0.5, 26, 400.0, 5000.0], ["sine", 0.0, 0.5, 55.0, 35.0, 0.5, 0.002, 0.25]]},
	"strike_static": {"len": 1.6, "db": -10.0, "layers": [["crackle", 0.0, 1.45, 0.25, 30.0, 2500.0, 9500.0], ["crackle", 0.6, 0.85, 0.4, 80.0, 2500.0, 9500.0], ["crackle", 1.1, 0.4, 0.55, 170.0, 3000.0, 9500.0], ["sweep", 0.0, 1.5, 0.22, 3000.0, 7500.0, 1.2, 0.3], ["sine", 0.2, 1.35, 110.0, 230.0, 0.12, 1.0, 0.4]]},
	"meteor_rush": {"len": 2.2, "db": -6.0, "layers": [["sweep", 0.0, 2.15, 0.6, 5000.0, 300.0, 0.8, 1.2], ["noise", 0.0, 2.15, 0.35, 60.0, 400.0, 1.5, 0.5, 0.0], ["crackle", 0.3, 1.85, 0.3, 70.0, 800.0, 4000.0], ["sine", 0.5, 1.65, 70.0, 40.0, 0.3, 1.0, 0.5]]},
	"meteor_warn": {"len": 2.6, "db": -12.0, "layers": [["sweep", 0.0, 2.5, 0.4, 1200.0, 4500.0, 2.2, 0.3], ["sine", 0.0, 2.5, 240.0, 900.0, 0.2, 2.2, 0.4], ["crackle", 1.2, 1.3, 0.2, 40.0, 1500.0, 6000.0]]},
	# --- each chime its own meaning (30 Nov, WX-16: one ward_chime.wav served sixteen things). Sfx.chime(meaning) plays these ---
	"chime_ward": {"len": 1.8, "db": -12.0, "layers": [["bell", 0.0, 784.0, 0.4, 0.9], ["bell", 0.12, 1175.0, 0.3, 0.8], ["sweep", 0.0, 0.8, 0.12, 2500.0, 6000.0, 0.05, 0.4]]},
	"chime_seal": {"len": 2.4, "db": -11.0, "layers": [["bell", 0.0, 294.0, 0.45, 1.4], ["ring", 0.0, 880.0, 0.25, 0.3], ["thud", 0.0, 110.0, 60.0, 0.2, 0.4], ["grains", 0.02, 0.4, 0.15, 8, 600.0, 3500.0]]},
	"chime_fire": {"len": 1.8, "db": -12.0, "layers": [["bell", 0.05, 523.0, 0.35, 0.8], ["sweep", 0.0, 0.9, 0.35, 300.0, 2200.0, 0.15, 0.4], ["crackle", 0.1, 1.0, 0.25, 50.0, 1500.0, 6500.0]]},
	"chime_boss": {"len": 3.6, "db": -9.0, "layers": [["bell", 0.0, 147.0, 0.55, 2.2], ["bell", 0.0, 220.0, 0.3, 1.8], ["choir", 0.2, 3.0, 147.0, 0.12, 1.0], ["sine", 0.0, 3.2, 49.0, 0.0, 0.3, 0.3, 1.6]]},
	"chime_loot": {"len": 1.4, "db": -13.0, "layers": [["pluck", 0.0, 1047.0, 0.3, 0.35], ["bell", 0.06, 1568.0, 0.3, 0.5], ["ring", 0.0, 3100.0, 0.12, 0.05]]},
	"chime_pickup": {"len": 1.0, "db": -14.0, "layers": [["pluck", 0.0, 880.0, 0.35, 0.3], ["pluck", 0.07, 1319.0, 0.3, 0.3], ["bell", 0.14, 1760.0, 0.18, 0.4]]},
	"mount_saddle": {"len": 0.9, "db": -14.0, "layers": [["creak", 0.0, 0.35, 30.0, 60.0, 0.35, 420.0], ["noise", 0.0, 0.3, 0.2, 400.0, 2500.0, 0.03, 0.12, 0.0], ["ring", 0.32, 3200.0, 0.14, 0.04], ["ring", 0.4, 2700.0, 0.12, 0.04], ["thud", 0.36, 140.0, 80.0, 0.1, 0.35]]},
	"gloom_tide": {"len": 3.0, "db": -14.0, "layers": [["choir", 0.0, 2.8, 73.4, 0.3, 1.2], ["sine", 0.0, 2.8, 41.0, 0.0, 0.4, 1.0, 1.5], ["sweep", 0.2, 2.6, 0.2, 200.0, 900.0, 1.2, 0.8], ["bell", 0.0, 55.0, 0.3, 2.0]]},
	# --- blows and casts ---
	"hurt_body": {"len": 0.5, "db": -9.0, "layers": [["thud", 0.0, 150.0, 55.0, 0.22, 0.7], ["noise", 0.0, 0.2, 0.35, 100.0, 1000.0, 0.002, 0.08, 0.0], ["sine", 0.04, 0.25, 180.0, 120.0, 0.18, 0.01, 0.1]]},
	"parry_ring": {"len": 0.7, "db": -11.0, "layers": [["sine", 0.0, 0.5, 1760.0, 1750.0, 0.4, 0.001, 0.25], ["sine", 0.0, 0.5, 2637.0, 2630.0, 0.25, 0.001, 0.18], ["noise", 0.0, 0.02, 0.6, 2500.0, 9000.0, 0.001, 0.008, 0.0]]},
	"block_thud": {"len": 0.45, "db": -10.0, "layers": [["thud", 0.0, 170.0, 80.0, 0.18, 0.7], ["noise", 0.0, 0.1, 0.4, 300.0, 3000.0, 0.002, 0.04, 0.0], ["sine", 0.0, 0.2, 900.0, 880.0, 0.15, 0.001, 0.08]]},
	"crit_shimmer": {"len": 0.6, "db": -17.0, "layers": [["sine", 0.0, 0.4, 2093.0, 3136.0, 0.3, 0.002, 0.15], ["sine", 0.03, 0.4, 3136.0, 3135.0, 0.2, 0.002, 0.15], ["noise", 0.0, 0.2, 0.2, 6000.0, 10000.0, 0.002, 0.08, 0.0]]},
	"school_ember": {"len": 0.6, "db": -20.0, "layers": [["noise", 0.0, 0.45, 0.5, 1200.0, 6500.0, 0.01, 0.2, 31.0]]},
	"school_umbral": {"len": 0.8, "db": -18.0, "layers": [["sine", 0.0, 0.6, 110.0, 55.0, 0.5, 0.02, 0.3], ["choir", 0.0, 0.6, 130.0, 0.1, 0.1]]},
	"school_light": {"len": 0.9, "db": -20.0, "layers": [["bell", 0.0, 1568.0, 0.3, 0.6], ["sine", 0.0, 0.5, 2349.0, 2400.0, 0.12, 0.01, 0.25]]},
	"kill_flourish": {"len": 0.9, "db": -18.0, "layers": [["thud", 0.0, 90.0, 45.0, 0.35, 0.5], ["bell", 0.05, 330.0, 0.2, 0.6]]},
	"tell_windup": {"len": 0.7, "db": -22.0, "layers": [["sine", 0.0, 0.55, 220.0, 880.0, 0.3, 0.1, 0.5]]},
	"tell_heavy": {"len": 1.0, "db": -19.0, "layers": [["sine", 0.0, 0.9, 82.0, 165.0, 0.4, 0.2, 0.8], ["noise", 0.0, 0.8, 0.15, 100.0, 800.0, 0.3, 0.5, 0.0]]},
	"tell_break": {"len": 0.4, "db": -13.0, "layers": [["noise", 0.0, 0.12, 0.6, 1500.0, 9000.0, 0.001, 0.04, 0.0], ["bell", 0.0, 1319.0, 0.25, 0.25]]},
	"gloom_heart": {"len": 0.7, "db": -16.0, "layers": [["thud", 0.0, 60.0, 42.0, 0.22, 0.7], ["thud", 0.28, 55.0, 40.0, 0.25, 0.5]]},
	# --- small life and small things, placed by the hour and the region (cue_router.gd _details) ---
	"bird_a": {"len": 0.5, "db": -24.0, "layers": [["sine", 0.0, 0.07, 3000.0, 3800.0, 0.5, 0.005, 0.03], ["sine", 0.11, 0.07, 3200.0, 4000.0, 0.45, 0.005, 0.03], ["sine", 0.22, 0.1, 2800.0, 3700.0, 0.5, 0.005, 0.04]]},
	"bird_b": {"len": 0.6, "db": -25.0, "layers": [["sine", 0.0, 0.05, 4200.0, 4600.0, 0.4, 0.003, 0.02], ["sine", 0.07, 0.05, 4300.0, 4700.0, 0.4, 0.003, 0.02], ["sine", 0.14, 0.05, 4200.0, 4650.0, 0.4, 0.003, 0.02], ["sine", 0.21, 0.05, 4300.0, 4800.0, 0.4, 0.003, 0.02], ["sine", 0.28, 0.06, 4200.0, 4900.0, 0.4, 0.003, 0.025]]},
	"bird_c": {"len": 0.9, "db": -23.0, "layers": [["sine", 0.0, 0.3, 2400.0, 2450.0, 0.45, 0.04, 0.18], ["sine", 0.38, 0.4, 1900.0, 1850.0, 0.45, 0.05, 0.22]]},
	"owl_far": {"len": 2.0, "db": -22.0, "layers": [["sine", 0.0, 0.45, 390.0, 340.0, 0.5, 0.08, 0.25], ["sine", 0.75, 0.9, 380.0, 300.0, 0.5, 0.1, 0.45], ["noise", 0.0, 1.4, 0.08, 300.0, 900.0, 0.1, 0.5, 0.0]]},
	"shutter_creak": {"len": 0.9, "db": -22.0, "layers": [["creak", 0.0, 0.45, 50.0, 85.0, 0.45, 900.0], ["noise", 0.0, 0.4, 0.12, 300.0, 1500.0, 0.05, 0.2, 0.0], ["thud", 0.47, 150.0, 90.0, 0.08, 0.35], ["grains", 0.48, 0.1, 0.1, 3, 1000.0, 3500.0]]},
	"chime_far": {"len": 2.4, "db": -26.0, "layers": [["bell", 0.0, 2093.0, 0.3, 0.9], ["bell", 0.5, 2637.0, 0.22, 0.8], ["bell", 1.2, 1760.0, 0.2, 0.9]]},
	"rockfall_far": {"len": 2.2, "db": -23.0, "layers": [["noise", 0.0, 1.8, 0.5, 150.0, 2500.0, 0.02, 0.5, 0.0], ["thud", 0.3, 90.0, 50.0, 0.15, 0.4], ["thud", 0.7, 80.0, 45.0, 0.15, 0.3], ["thud", 1.2, 100.0, 55.0, 0.12, 0.25]]},
	"bone_settle": {"len": 1.4, "db": -24.0, "layers": [["noise", 0.0, 0.06, 0.5, 2000.0, 7500.0, 0.001, 0.02, 0.0], ["noise", 0.35, 0.05, 0.45, 2200.0, 7500.0, 0.001, 0.02, 0.0], ["noise", 0.8, 0.07, 0.4, 1800.0, 7000.0, 0.001, 0.025, 0.0], ["thud", 0.82, 110.0, 70.0, 0.1, 0.3]]},
	"stone_tick": {"len": 0.5, "db": -25.0, "layers": [["thud", 0.0, 500.0, 300.0, 0.05, 0.4], ["noise", 0.0, 0.03, 0.4, 1500.0, 7000.0, 0.001, 0.01, 0.0]]},
	"wind_gust": {"len": 3.0, "db": -26.0, "layers": [["noise", 0.0, 2.8, 0.5, 200.0, 2200.0, 1.0, 1.0, 0.0]]},
	# --- the body: lighter and heavier, cloth and gear ---
	"hurt_light": {"len": 0.35, "db": -12.0, "layers": [["thud", 0.0, 190.0, 90.0, 0.12, 0.5], ["noise", 0.0, 0.1, 0.3, 200.0, 1800.0, 0.002, 0.04, 0.0]]},
	"hurt_heavy": {"len": 0.7, "db": -6.0, "layers": [["thud", 0.0, 120.0, 40.0, 0.35, 0.8], ["noise", 0.0, 0.3, 0.45, 80.0, 1200.0, 0.002, 0.12, 0.0], ["sine", 0.06, 0.45, 150.0, 90.0, 0.25, 0.02, 0.2]]},
	"dodge_cloth": {"len": 0.4, "db": -20.0, "layers": [["noise", 0.0, 0.3, 0.45, 800.0, 5000.0, 0.03, 0.12, 6.0]]},
	"land_soft": {"len": 0.3, "db": -18.0, "layers": [["thud", 0.0, 130.0, 70.0, 0.12, 0.6], ["noise", 0.0, 0.08, 0.3, 400.0, 3000.0, 0.002, 0.03, 0.0]]},
	"parry_spark": {"len": 0.5, "db": -14.0, "layers": [["sine", 0.0, 0.3, 2349.0, 2300.0, 0.35, 0.001, 0.12], ["noise", 0.0, 0.08, 0.5, 3000.0, 10000.0, 0.001, 0.03, 0.0]]},
	"whistle": {"len": 0.9, "db": -12.0, "layers": [["sine", 0.0, 0.3, 1500.0, 2300.0, 0.5, 0.02, 0.15], ["sine", 0.38, 0.4, 2000.0, 2900.0, 0.5, 0.02, 0.2], ["noise", 0.0, 0.7, 0.06, 2500.0, 8000.0, 0.02, 0.4, 0.0]]},
	"gear_clink": {"len": 0.3, "db": -24.0, "layers": [["sine", 0.0, 0.15, 1800.0, 1780.0, 0.3, 0.001, 0.06], ["noise", 0.0, 0.03, 0.3, 2500.0, 8000.0, 0.001, 0.01, 0.0]]},
	# --- the sound coverage audit: actions and events that had no sound ---
	"grab_clink": {"len": 0.35, "db": -16.0, "layers": [["noise", 0.0, 0.08, 0.5, 600.0, 4000.0, 0.002, 0.03, 0.0], ["thud", 0.03, 220.0, 120.0, 0.08, 0.4], ["sine", 0.0, 0.12, 1500.0, 1450.0, 0.1, 0.001, 0.05]]},
	"vault_whoosh": {"len": 0.5, "db": -17.0, "layers": [["noise", 0.0, 0.35, 0.5, 500.0, 3500.0, 0.06, 0.15, 0.0], ["thud", 0.32, 120.0, 70.0, 0.1, 0.4]]},
	"mantle_grunt": {"len": 0.6, "db": -15.0, "layers": [["sine", 0.0, 0.35, 150.0, 120.0, 0.3, 0.05, 0.15], ["noise", 0.0, 0.3, 0.3, 200.0, 1500.0, 0.05, 0.12, 0.0], ["thud", 0.35, 140.0, 80.0, 0.12, 0.5]]},
	"wade_splash": {"len": 0.7, "db": -15.0, "layers": [["noise", 0.0, 0.5, 0.5, 400.0, 5000.0, 0.01, 0.22, 0.0], ["thud", 0.02, 180.0, 90.0, 0.1, 0.4], ["grains", 0.05, 0.45, 0.25, 12, 900.0, 4500.0]]},
	"respawn_breath": {"len": 1.6, "db": -13.0, "layers": [["noise", 0.0, 1.2, 0.4, 150.0, 1200.0, 0.4, 0.5, 0.0], ["sine", 0.3, 1.0, 110.0, 196.0, 0.25, 0.3, 0.5], ["bell", 0.7, 392.0, 0.2, 0.9]]},
	"seal_break": {"len": 1.6, "db": -9.0, "layers": [["thud", 0.0, 90.0, 40.0, 0.5, 0.8], ["noise", 0.0, 0.8, 0.5, 100.0, 3000.0, 0.005, 0.3, 0.0], ["bell", 0.2, 196.0, 0.5, 1.3], ["bell", 0.5, 294.0, 0.3, 1.0]]},
	"seal_tick": {"len": 0.4, "db": -20.0, "layers": [["thud", 0.0, 200.0, 110.0, 0.1, 0.5], ["bell", 0.04, 784.0, 0.15, 0.3]]},
	"fire_whoosh": {"len": 1.2, "db": -12.0, "layers": [["noise", 0.0, 1.0, 0.5, 200.0, 4500.0, 0.08, 0.45, 0.0], ["sine", 0.0, 0.8, 90.0, 260.0, 0.3, 0.05, 0.4]]},
	"toll_grains": {"len": 0.7, "db": -18.0, "layers": [["noise", 0.0, 0.5, 0.4, 2000.0, 8500.0, 0.002, 0.15, 40.0], ["bell", 0.1, 1175.0, 0.12, 0.4]]},
	"status_buff": {"len": 0.6, "db": -20.0, "layers": [["bell", 0.0, 1047.0, 0.3, 0.5], ["sine", 0.02, 0.4, 700.0, 1400.0, 0.12, 0.01, 0.2]]},
	"status_debuff": {"len": 0.6, "db": -19.0, "layers": [["sine", 0.0, 0.5, 400.0, 150.0, 0.35, 0.01, 0.25], ["noise", 0.0, 0.3, 0.2, 200.0, 1800.0, 0.01, 0.1, 0.0]]},
	"night_turn": {"len": 3.6, "db": -11.0, "layers": [["bell", 0.0, 196.0, 0.45, 1.6], ["bell", 0.6, 294.0, 0.35, 1.4], ["choir", 0.3, 3.0, 392.0, 0.14, 1.0], ["noise", 0.0, 3.0, 0.08, 2500.0, 8500.0, 1.2, 1.2, 0.0]]},
	"event_warn": {"len": 2.4, "db": -13.0, "layers": [["horn", 0.0, 1.8, 98.0, 0.4, 0.4], ["bell", 0.5, 147.0, 0.3, 1.2]]},
	# --- the opening seat's features: the Hearthward races, the Long Ledger, the charcoal sketch, vows, the gear-gap warning ---
	"race_bell": {"len": 1.6, "db": -9.0, "layers": [["bell", 0.0, 523.0, 0.5, 1.0], ["bell", 0.45, 523.0, 0.4, 0.9]]},
	"race_tick": {"len": 0.25, "db": -14.0, "layers": [["thud", 0.0, 900.0, 500.0, 0.05, 0.5], ["noise", 0.0, 0.03, 0.4, 1200.0, 6000.0, 0.001, 0.012, 0.0]]},
	"race_go": {"len": 1.8, "db": -8.0, "layers": [["bell", 0.0, 784.0, 0.5, 1.0], ["horn", 0.0, 1.0, 196.0, 0.4, 0.05], ["noise", 0.0, 0.5, 0.3, 300.0, 3000.0, 0.01, 0.2, 0.0]]},
	"race_gate": {"len": 0.7, "db": -13.0, "layers": [["pluck", 0.0, 784.0, 0.4, 0.3], ["pluck", 0.08, 1175.0, 0.35, 0.3], ["noise", 0.0, 0.25, 0.3, 500.0, 4000.0, 0.02, 0.1, 0.0]]},
	"race_false": {"len": 1.4, "db": -10.0, "layers": [["bell", 0.0, 392.0, 0.45, 0.5], ["bell", 0.12, 415.0, 0.4, 0.5], ["sine", 0.3, 0.8, 160.0, 110.0, 0.2, 0.05, 0.4]]},
	"race_finish": {"len": 2.4, "db": -10.0, "layers": [["bell", 0.0, 659.0, 0.4, 1.0], ["noise", 0.1, 1.8, 0.35, 400.0, 3500.0, 0.2, 0.8, 7.0], ["thud", 0.3, 120.0, 60.0, 0.2, 0.4]]},
	"race_first": {"len": 4.0, "db": -9.0, "layers": [["bell", 0.0, 523.0, 0.5, 1.4], ["bell", 0.3, 659.0, 0.45, 1.3], ["bell", 0.6, 784.0, 0.45, 1.3], ["bell", 0.9, 1047.0, 0.4, 1.4], ["noise", 0.1, 3.0, 0.4, 400.0, 4000.0, 0.3, 1.2, 8.0], ["horn", 0.4, 1.8, 196.0, 0.3, 0.2]]},
	"race_place": {"len": 2.0, "db": -11.0, "layers": [["bell", 0.0, 440.0, 0.4, 0.9], ["noise", 0.1, 1.4, 0.25, 400.0, 3500.0, 0.2, 0.6, 7.0]]},
	"race_cup": {"len": 5.0, "db": -8.0, "layers": [["bell", 0.0, 392.0, 0.5, 2.0], ["bell", 0.5, 587.0, 0.45, 1.8], ["bell", 1.0, 784.0, 0.4, 1.8], ["choir", 0.6, 3.8, 294.0, 0.2, 1.0], ["noise", 0.2, 3.5, 0.4, 400.0, 4000.0, 0.4, 1.5, 8.0]]},
	"crowd_murmur": {"len": 3.0, "db": -22.0, "layers": [["noise", 0.0, 2.8, 0.5, 250.0, 1800.0, 0.6, 0.8, 4.0]]},
	"crowd_cheer": {"len": 2.4, "db": -15.0, "layers": [["noise", 0.0, 2.0, 0.5, 400.0, 3800.0, 0.15, 0.9, 6.0], ["noise", 0.1, 1.5, 0.3, 800.0, 5000.0, 0.2, 0.6, 9.0]]},
	"crowd_groan": {"len": 1.8, "db": -18.0, "layers": [["noise", 0.0, 1.5, 0.45, 200.0, 1400.0, 0.2, 0.7, 3.0], ["sine", 0.0, 1.2, 160.0, 100.0, 0.12, 0.1, 0.5]]},
	"ledger_post": {"len": 1.0, "db": -15.0, "layers": [["noise", 0.0, 0.25, 0.4, 1500.0, 6500.0, 0.03, 0.1, 0.0], ["thud", 0.25, 500.0, 300.0, 0.05, 0.45], ["bell", 0.3, 880.0, 0.2, 0.5]]},
	"ledger_pay": {"len": 0.9, "db": -14.0, "layers": [["bell", 0.0, 1568.0, 0.3, 0.4], ["bell", 0.08, 2093.0, 0.25, 0.4], ["noise", 0.0, 0.3, 0.35, 2500.0, 8500.0, 0.002, 0.1, 30.0]]},
	"ledger_rank": {"len": 2.6, "db": -11.0, "layers": [["bell", 0.0, 330.0, 0.45, 1.3], ["bell", 0.4, 440.0, 0.4, 1.2], ["bell", 0.8, 587.0, 0.35, 1.2], ["choir", 0.4, 2.0, 294.0, 0.12, 0.6]]},
	"charcoal": {"len": 0.7, "db": -24.0, "layers": [["noise", 0.0, 0.6, 0.4, 1800.0, 7500.0, 0.05, 0.28, 12.0]]},
	"landmark_inked": {"len": 1.4, "db": -19.0, "layers": [["noise", 0.0, 0.5, 0.3, 1800.0, 7500.0, 0.05, 0.2, 14.0], ["pluck", 0.3, 523.0, 0.3, 0.6], ["pluck", 0.5, 784.0, 0.3, 0.7]]},
	"gear_gap": {"len": 1.2, "db": -17.0, "layers": [["sine", 0.0, 0.5, 130.0, 123.0, 0.45, 0.02, 0.3], ["sine", 0.35, 0.7, 98.0, 92.0, 0.45, 0.02, 0.4], ["thud", 0.0, 90.0, 50.0, 0.3, 0.4]]},
	"vow_sworn": {"len": 3.0, "db": -11.0, "layers": [["bell", 0.0, 294.0, 0.5, 1.8], ["choir", 0.2, 2.4, 220.0, 0.18, 0.7], ["bell", 0.9, 440.0, 0.3, 1.3]]},
	# --- the story ---
	"quest_step": {"len": 0.6, "db": -19.0, "layers": [["pluck", 0.0, 784.0, 0.4, 0.35], ["bell", 0.06, 1175.0, 0.2, 0.3]]},
	"stinger_victory": {"len": 3.2, "db": -12.0, "layers": [["horn", 0.0, 2.4, 147.0, 0.4, 0.3], ["bell", 0.2, 294.0, 0.4, 1.4], ["choir", 0.3, 2.4, 220.0, 0.2, 0.6]]},
	"stinger_credits": {"len": 6.0, "db": -11.0, "layers": [["bell", 0.0, 147.0, 0.5, 2.4], ["bell", 1.2, 220.0, 0.4, 2.2], ["bell", 2.4, 294.0, 0.35, 2.0], ["choir", 0.8, 4.6, 220.0, 0.18, 1.5]]},
	"stinger_defeat": {"len": 3.0, "db": -12.0, "layers": [["sine", 0.0, 2.6, 98.0, 65.0, 0.5, 0.1, 1.4], ["bell", 0.0, 82.0, 0.4, 2.0]]},
	"stinger_act": {"len": 5.0, "db": -10.0, "layers": [["bell", 0.0, 110.0, 0.5, 2.0], ["bell", 0.7, 165.0, 0.4, 1.8], ["bell", 1.4, 220.0, 0.4, 1.6], ["bell", 2.1, 330.0, 0.35, 1.4], ["choir", 1.2, 3.4, 220.0, 0.16, 1.0]]},
	# --- the five great ones: what they do as they wake, turn, and fall ---
	"boss_thornwarden_intro": {"len": 3.0, "db": -9.0, "layers": [["sine", 0.0, 1.6, 70.0, 95.0, 0.5, 0.2, 1.0], ["noise", 0.0, 2.0, 0.35, 150.0, 1000.0, 0.3, 1.0, 6.0], ["thud", 1.5, 80.0, 40.0, 0.3, 0.6]]},
	"boss_thornwarden_phase": {"len": 2.0, "db": -11.0, "layers": [["noise", 0.0, 1.4, 0.5, 800.0, 5500.0, 0.05, 0.7, 24.0], ["sine", 0.0, 1.0, 90.0, 130.0, 0.35, 0.1, 0.5]]},
	"boss_thornwarden_death": {"len": 3.2, "db": -10.0, "layers": [["thud", 0.0, 80.0, 35.0, 1.2, 0.6], ["noise", 0.0, 1.8, 0.3, 150.0, 2500.0, 0.05, 0.9, 12.0], ["sine", 0.8, 1.8, 330.0, 196.0, 0.18, 0.3, 0.9]]},
	"boss_bone_abbot_intro": {"len": 3.2, "db": -9.0, "layers": [["bell", 0.0, 98.0, 0.6, 2.4], ["noise", 0.5, 0.5, 0.3, 2000.0, 8500.0, 0.01, 0.2, 30.0], ["noise", 1.3, 0.4, 0.25, 2000.0, 8500.0, 0.01, 0.15, 28.0]]},
	"boss_bone_abbot_phase": {"len": 2.4, "db": -10.0, "layers": [["bell", 0.0, 98.0, 0.6, 2.0], ["noise", 0.4, 0.05, 0.5, 2500.0, 8000.0, 0.001, 0.02, 0.0], ["noise", 0.9, 0.05, 0.5, 2500.0, 8000.0, 0.001, 0.02, 0.0], ["noise", 1.4, 0.05, 0.5, 2500.0, 8000.0, 0.001, 0.02, 0.0]]},
	"boss_bone_abbot_death": {"len": 3.6, "db": -9.0, "layers": [["bell", 0.0, 98.0, 0.6, 3.0], ["noise", 0.2, 1.6, 0.35, 1500.0, 8500.0, 0.05, 0.7, 26.0], ["choir", 0.6, 2.4, 147.0, 0.12, 0.8]]},
	"boss_ascended_warden_intro": {"len": 4.0, "db": -9.0, "layers": [["choir", 0.0, 3.4, 294.0, 0.3, 1.2], ["bell", 0.4, 147.0, 0.5, 2.2]]},
	"boss_ascended_warden_phase": {"len": 3.0, "db": -10.0, "layers": [["horn", 0.0, 2.0, 147.0, 0.45, 0.3], ["bell", 0.3, 220.0, 0.4, 1.6]]},
	"boss_ascended_warden_death": {"len": 5.0, "db": -9.0, "layers": [["choir", 0.0, 3.0, 294.0, 0.28, 0.4], ["bell", 0.0, 110.0, 0.6, 3.5], ["sine", 2.0, 2.8, 220.0, 110.0, 0.12, 0.5, 1.6]]},
	"boss_r37_anchoress_intro": {"len": 3.0, "db": -10.0, "layers": [["bell", 0.0, 1175.0, 0.25, 0.18], ["bell", 0.35, 1047.0, 0.22, 0.18], ["bell", 0.75, 1245.0, 0.22, 0.16], ["sine", 0.0, 2.8, 82.0, 0.0, 0.3, 0.6, 1.5]]},
	"boss_r37_anchoress_phase": {"len": 2.2, "db": -11.0, "layers": [["noise", 0.0, 1.6, 0.4, 500.0, 3500.0, 0.1, 0.9, 9.0], ["bell", 0.2, 1175.0, 0.25, 0.2], ["bell", 0.9, 1047.0, 0.25, 0.2]]},
	"boss_r37_anchoress_death": {"len": 3.6, "db": -10.0, "layers": [["bell", 0.0, 1175.0, 0.3, 0.3], ["choir", 0.5, 2.8, 196.0, 0.16, 0.8]]},
	"boss_r37_hierarch_intro": {"len": 4.0, "db": -9.0, "layers": [["horn", 0.0, 3.2, 147.0, 0.45, 0.6], ["choir", 1.2, 2.2, 880.0, 0.07, 0.6]]},
	"boss_r37_hierarch_phase": {"len": 3.0, "db": -10.0, "layers": [["horn", 0.0, 2.4, 147.0, 0.4, 0.3], ["horn", 0.0, 2.4, 155.0, 0.3, 0.3]]},
	"boss_r37_hierarch_death": {"len": 4.0, "db": -11.0, "layers": [["horn", 0.0, 1.2, 147.0, 0.4, 0.1], ["choir", 0.3, 1.8, 784.0, 0.1, 0.3]]},
}

## How many takes a cue has: the same recipe with its pitches nudged a few percent, its notes a few percent early or late and its
## noise reseeded, so a thing that sounds often (a blow, a pickup, a door) never sounds the same twice running.
const TAKES := 3
const FREQ_MUL := [1.0, 1.045, 0.958]
const TIME_MUL := [1.0, 0.93, 1.07]
const SINGLE_PREFIX := ["boss_", "eclipse_", "camp_", "beacon_", "stinger_", "landmark_", "horse_bond", "ui_count", "ui_chronicle", "gloom_tide"]
## cues the interface plays though they are not named ui_: on the UI bus (out of the room's reverb, under the Interface slider)
const UI_CUES := ["charcoal"]
## cues of the world map's sketch: heard only while the map is open (WX-17: the charcoal scratch played every 6 s while exploring with
## the map closed; core/story/map_sketch.gd asks for it on every new cell)
const MAP_ONLY := ["charcoal"]

static var _bytes := {}                 ## "id#take" -> PackedByteArray (filled by the worker, read on the main thread)
static var _turn := {}                  ## id -> the take played last
static var _streams := {}               ## id -> AudioStreamWAV
static var _mutex := Mutex.new()
static var _task := -1
static var _done := false
static var _stop := false               ## set by release() before it waits: the worker ends after the cue it is on


static func ids() -> Array:
	return RECIPES.keys() + FamilyVoices.recipes().keys()


## A cue's recipe: the shelf's own, or a creature family's (family_voices.gd generates those).
static func recipe(id: String) -> Dictionary:
	if RECIPES.has(id):
		return RECIPES[id]
	return FamilyVoices.recipes().get(id, {})


static func has(id: String) -> bool:
	return RECIPES.has(id) or FamilyVoices.recipes().has(id) or MusicBank.stinger(id) != null


## A cue's own level: a composed stinger (MusicBank, mastered to its target) plays at 0; the synth cues at their recipe's.
static func level_of(id: String) -> float:
	return 0.0 if MusicBank.stinger(id) != null else float(recipe(id).get("db", 0.0))


## How many takes `id` renders (one for the long, set-piece cues).
static func takes_of(id: String) -> int:
	for p: String in SINGLE_PREFIX:
		if id.begins_with(p):
			return 1
	return TAKES


## Start rendering the shelf on a worker thread (once). Cached cues load from disk; the rest are rendered one after another.
static func warm() -> void:
	if _task >= 0 or _done:
		return
	FamilyVoices.recipes()                      # built here, on the main thread, before the worker reads it through ids()
	_stop = false
	_task = TaskLedger.add(_work, "cue_bank")


static func ready() -> bool:
	_mutex.lock()
	var n := _bytes.size()
	_mutex.unlock()
	var want := 0
	for id: String in ids():
		want += takes_of(id)
	return n >= want


static func release() -> void:
	if _task >= 0:
		_stop = true
		TaskLedger.wait(_task)
	_stop = false
	_task = -1
	_done = false
	_mutex.lock()
	_bytes.clear()
	_mutex.unlock()
	_streams.clear()
	_turn.clear()


static func _key(id: String, take: int) -> String:
	return "cue_%s_t%d_v%d" % [id, take, VERSION]


static func _work() -> void:
	for id: String in ids():
		for take in takes_of(id):
			if _stop:
				return                              # stopped: _done stays false, so a later warm() starts again
			var key := _key(id, take)
			var data: Variant = GenCache.load_var(key, SELF)
			var bytes: PackedByteArray
			if data is PackedByteArray and (data as PackedByteArray).size() > 64:
				bytes = data
			else:
				bytes = Kit.encode(render(id, take))
				if _stop:
					return
				GenCache.save_var(key, SELF, bytes)
			_mutex.lock()
			_bytes["%s#%d" % [id, take]] = bytes
			_mutex.unlock()
	_done = true


## One take of a cue's samples (peak-normalised; the cue's own `db` is its playback level). Pure: safe on any thread.
static func render(id: String, take := 0) -> PackedFloat32Array:
	var r: Dictionary = recipe(id)
	var out := Kit.buf(float(r.len))
	var seed_v := hash(id) % 100000 + take * 1013
	var fm: float = FREQ_MUL[take % 3]
	var tm: float = TIME_MUL[take % 3]
	var n := 0
	for ly: Array in r.layers:
		n += 1
		var s := seed_v + n * 17
		var t := float(ly[1]) * tm
		match String(ly[0]):
			"sine":
				Kit.partial(out, t, float(ly[2]), float(ly[3]) * fm, float(ly[5]), float(ly[6]), float(ly[7]), float(ly[4]) * fm)
			"bell":
				Kit.bell(out, t, float(ly[2]) * fm, float(ly[3]), float(ly[4]))
			"pluck":
				Kit.pluck(out, t, float(ly[2]) * fm, float(ly[3]), float(ly[4]))
			"noise":
				Kit.noise(out, t, float(ly[2]), float(ly[3]), float(ly[4]), float(ly[5]) * fm, float(ly[6]), float(ly[7]), s, float(ly[8]))
			"thud":
				Kit.thud(out, t, float(ly[2]) * fm, float(ly[3]) * fm, float(ly[4]), float(ly[5]), s)
			"choir":
				Kit.choir(out, t, float(ly[2]), float(ly[3]) * fm, float(ly[4]), float(ly[5]))
			"horn":
				Kit.horn(out, t, float(ly[2]), float(ly[3]) * fm, float(ly[4]), float(ly[5]))
			"crackle":
				Kit.crackle(out, t, float(ly[2]) * tm, float(ly[3]), float(ly[4]), float(ly[5]) * fm, float(ly[6]) * fm, s)
			"creak":
				Kit.creak(out, t, float(ly[2]) * tm, float(ly[3]) * fm, float(ly[4]) * fm, float(ly[5]), float(ly[6]) * fm, s)
			"grains":
				Kit.grains(out, t, float(ly[2]) * tm, float(ly[3]), int(ly[4]), float(ly[5]) * fm, float(ly[6]) * fm, s)
			"ring":
				Kit.ring(out, t, float(ly[2]) * fm, float(ly[3]), float(ly[4]))
			"sweep":
				Kit.sweep(out, t, float(ly[2]) * tm, float(ly[3]), float(ly[4]) * fm, float(ly[5]) * fm, float(ly[6]), float(ly[7]), s)
	Kit.finish(out, 0.85, 0.02)
	return out


## The stream of a cue, or null while it has not rendered yet.
static func stream(id: String) -> AudioStream:
	var composed := MusicBank.stinger(id)                 # a stinger composed and rendered from the sample libraries wins over its synth cue
	if composed != null:
		return composed
	var k := takes_of(id)
	var last := int(_turn.get(id, -1))
	for i in k:
		var take := (last + 1 + i) % k              # round-robin: never the take just played while another is ready
		var tk := "%s#%d" % [id, take]
		if _streams.has(tk):
			_turn[id] = take
			return _streams[tk]
		_mutex.lock()
		var b: Variant = _bytes.get(tk)
		_mutex.unlock()
		if b != null:
			var w := Kit.wav(b as PackedByteArray)
			w.set_meta(&"cue", id)                  # 14 Dec: Sfx's repeat limiter counts every take of a cue as one sound (Sfx._limit_key)
			_streams[tk] = w
			_turn[id] = take
			return w
	return null


const STINGER_PREFIX := ["boss_", "stinger_", "eclipse_", "camp_", "beacon_"]
const COMBAT_PREFIX := ["hurt_", "parry_", "block_", "crit_", "school_", "kill_", "tell_", "dodge_", "gloom_heart", "land_", "gear_"]


## The bus a cue plays on: the interface on UI, stingers on Stingers, the combat layer on Combat, everything else of the world's on World.
## A great one's phase cue is a tell of the fight, so Combat: the Stingers bus follows the Music slider, and with the music off the turn was silent.
## 14 Dec: the eclipse's warning and totality are gameplay tells (the dark is coming), not music: World, so the Music slider at 0 keeps them.
## A family layer under a creature voice (fam_*) is part of that voice: Voices, beside EnemyAudio's take (it played on SFX, over the
## Voices compressor's head).
const WORLD_TELLS := ["eclipse_warn", "eclipse_total"]


static func bus_of(id: String) -> StringName:
	var b := "World"
	if id.begins_with("ui_") or UI_CUES.has(id):
		b = "UI"
	elif id.begins_with("fam_"):
		b = "Voices"
	elif WORLD_TELLS.has(id):
		b = "World"
	else:
		for p: String in STINGER_PREFIX:
			if id.begins_with(p):
				b = "Stingers"
		for p2: String in COMBAT_PREFIX:
			if id.begins_with(p2):
				b = "Combat"
		if id.begins_with("boss_") and id.ends_with("_phase"):
			b = "Combat"
	if AudioServer.get_bus_index(b) >= 0:
		return StringName(b)
	return &"SFX" if AudioServer.get_bus_index("SFX") >= 0 else &"Master"


static func _bus(id: String) -> StringName:
	return bus_of(id)


## A cue now, non-positional (interface, the wanderer's own body, stingers). `db` is added to the cue's own level.
static func play(host: Node, id: String, db := 0.0, pitch := 1.0) -> void:
	if host == null or not host.is_inside_tree() or not has(id):
		return
	if MAP_ONLY.has(id):
		var wm: Variant = host.get_tree().get_first_node_in_group(&"world_map")
		if wm == null or not wm.is_open():
			return
	var s := stream(id)
	if s == null:
		return
	var a := AudioStreamPlayer.new()
	a.name = "Cue_" + id
	a.stream = s
	a.bus = _bus(id)
	a.volume_db = level_of(id) + db
	a.pitch_scale = pitch
	a.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(a)
	a.finished.connect(a.queue_free)
	a.play()


## A cue at a place, through the shared 3D voice pool, with its kind's reach (Sfx fades it out toward it).
static func play_at(id: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	var s := stream(id)
	if s == null or not has(id):
		return
	Sfx.play_stream(s, at, level_of(id) + db, pitch, 0.08, reach_of(id), bus_of(id))     # 14 Dec: its own bus (World, Combat ...), not SFX


## How far a cue carries (m; 30 Nov, WX-18): a great one's, a stinger's and a beacon's far; a creature's voice and a blow as Sfx's own
## kinds; the weather's hazards far enough to be heard coming; the world's small things 40 m.
static func reach_of(id: String) -> float:
	for p: String in STINGER_PREFIX:
		if id.begins_with(p):
			return 90.0
	if id.begins_with("fam_"):
		return 55.0
	for p2: String in COMBAT_PREFIX:
		if id.begins_with(p2):
			return 45.0
	if id in ["rock_crunch", "rock_whistle", "meteor_warn", "chime_boss"]:
		return 60.0
	return 40.0


## A creature voice just played (EnemyAudio.say): the family's own character under it, from the shelf of generated `fam_<set>_<act>` cues.
static func family(voice_set: String, act: String, at: Vector3, db := 0.0) -> void:
	if FamilyVoices.FAMILIES.has(voice_set) and FamilyVoices.ACTS.has(act):
		play_at("fam_%s_%s" % [voice_set, act], at, db)
