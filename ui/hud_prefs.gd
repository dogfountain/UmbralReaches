extends RefCounted
## HUD preferences (r33): what the minimap tracks, whether combat text and the unit frames show, the guidance marks, the
## crosshair, the HUD's opacity, the comfort options (ui/access.gd), and a request to show the control prompts again. Kept in
## hud.cfg next to settings.cfg (SaveDir, so tests with --save-dir never touch the real one). hud.cfg is the player's, not the
## slot's: one file for every save. Static: the settings menu (Settings > Interface) writes, the HUD reads.
## Load by path (no class_name): const HudPrefs := preload("res://ui/hud_prefs.gd")

const SaveDir := preload("res://core/util/save_dir.gd")
const FILE := "hud.cfg"

## Minimap tracking groups: each map_kind belongs to one.
const TRACK := {
	"quests": ["quest_available", "quest_turnin", "quest_target"],
	"rares": ["rare"],
	"travel": ["travel"],
	"gather": ["gather"],
	"town": ["vendor", "trainer"],
	"foes": ["foe"],
	"chests": ["chest"],
}
const TRACK_NAMES := {
	"quests": "Tasks", "rares": "Rare foes", "travel": "Fires & bells", "gather": "Gathering",
	"town": "Traders", "foes": "Foes nearby", "chests": "Chests nearby",
}

static var track := {"quests": true, "rares": true, "travel": true, "gather": true, "town": true, "foes": false, "chests": false}
const TRACK_DEFAULT := {"quests": true, "rares": true, "travel": true, "gather": true, "town": true, "foes": false, "chests": false}   ## (30 Nov, MAP-4: nearby foes and chests off by default: the compass found every chest for you)
static var combat_text := true
static var unit_frames := true
static var enemy_plates := false       ## world health bars over every foe, and the target frame on foes you only struck (off: the locked-on target only)
static var guide := true               ## the new player's guide (core/story/guide.gd): waypoint, pinned objective, prompts
static var opening := true             ## a new game plays the opening shot (core/story/opening_shot.gd)
static var compass_density := 1        ## the compass strip: 0 minimal (the objective and danger), 1 standard, 2 full (ui/compass_feed.gd)
static var immersion := true           ## the HUD rests while the wanderer is simply walking (ui/hud_rest.gd). On by default since
                                       ## 30 Nov (UI audit UI-10: the calmer HUD is the one the pillars ask for)
static var reduce_shake := false       ## camera kicks and shakes off (ui/access.gd)
static var reduce_flash := false       ## the brightest flashes dimmed to a quarter
static var subtitle_style := 0         ## 0 standard, 1 high contrast, 2 large
static var palette := 0                ## 0 original, 1 colour-blind safe (the danger scale and telegraphs)
static var card_request := 0           ## bumped by Settings > Interface > Control Prompts: the HUD's one-line prompts are owed again
## Guidance marks (30 Nov, UI-10: one objective was shown five ways at once and the mark over the place and the trail on the
## ground had no off switch). MARKS_FULL: the waypoint over the place (ui/waypoint.gd) and the trail of marks on the ground
## (core/story/quest_trail.gd); MARKS_COMPASS: neither, the objective's mark on the compass only; MARKS_OFF: no mark anywhere
## (the compass keeps its heading and danger; the objective line still names the step).
const MARKS_FULL := 0
const MARKS_COMPASS := 1
const MARKS_OFF := 2
const MARKS_NAMES := ["Full", "Compass Only", "Off"]
static var markers := MARKS_FULL
static var crosshair := true           ## the aim mark at the centre of the screen (ui/hud.gd)
static var opacity := 1.0              ## the HUD's opacity, 0.4-1 (ui/hud.gd's root; the prompts and the text lanes stay whole)
## HUD Width (14 Dec): 0 the whole screen, 1 a 16:9 band in its middle, so on an ultrawide the corner gauges (the frames, the
## minimap, the XP strip) and the threat marks sit where the eye already is. ui/hud.gd insets its gauges by safe_inset().
static var hud_width := 0
const HUD_WIDTH_NAMES := ["Full Screen", "16:9"]
static var minimap_range := 0          ## the dial's own key (N): 0 near, 1 wide, 2 off (ui/minimap.gd)
const PREFS_VERSION := 2               ## 2 (30 Nov): HUD Rests on by default; a file written before it takes the new default
static var _loaded := false


## Every HUD choice back to its default (Settings' Reset to Defaults), saved; the four accessibility choices stay.
static func reset() -> void:
	ensure()
	for k: String in track:
		track[k] = bool(TRACK_DEFAULT.get(k, true))
	combat_text = true
	unit_frames = true
	enemy_plates = false
	guide = true
	opening = true
	immersion = true
	compass_density = 1
	markers = MARKS_FULL
	crosshair = true
	opacity = 1.0
	hud_width = 0
	minimap_range = 0
	# reduce_shake, reduce_flash, subtitle_style and palette stay: a player undoing a bad graphics setting lost the
	# photosensitivity and colour-blind choices with it. Each has its own row to turn off.
	save()


## The next ensure() reads hud.cfg again (an erased save calls it; the file is the player's, so it reads the same choices).
static func forget() -> void:
	_loaded = false


static func ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SaveDir.path(FILE)) != OK:
		SaveDir.set_aside(SaveDir.path(FILE))      # (one that is there: the next change wrote the defaults over it)
		return
	# (30 Nov: every value type-checked like settings.cfg's, Settings._v: a hand-edited "x" fell to int("x") = 0 and a String
	# passed bool() unchecked)
	for k: String in track:
		track[k] = _b(cfg, "track", k, bool(TRACK_DEFAULT.get(k, true)))
	combat_text = _b(cfg, "hud", "combat_text", true)
	unit_frames = _b(cfg, "hud", "unit_frames", true)
	enemy_plates = _b(cfg, "hud", "enemy_plates", false)
	guide = _b(cfg, "hud", "guide", true)
	opening = _b(cfg, "hud", "opening", true)
	var ver := _i(cfg, "hud", "prefs_version", 1)
	immersion = _b(cfg, "hud", "immersion", true) if ver >= PREFS_VERSION else true
	compass_density = clampi(_i(cfg, "hud", "compass_density", 1), 0, 2)
	markers = clampi(_i(cfg, "hud", "markers", MARKS_FULL), 0, MARKS_NAMES.size() - 1)
	crosshair = _b(cfg, "hud", "crosshair", true)
	hud_width = clampi(_i(cfg, "hud", "hud_width", 0), 0, HUD_WIDTH_NAMES.size() - 1)
	minimap_range = clampi(_i(cfg, "hud", "minimap_range", 0), 0, 2)
	var op: Variant = cfg.get_value("hud", "opacity", 1.0)
	opacity = clampf(float(op), 0.4, 1.0) if (op is float and is_finite(op)) or op is int else 1.0
	reduce_shake = _b(cfg, "access", "reduce_shake", false)
	reduce_flash = _b(cfg, "access", "reduce_flash", false)
	subtitle_style = clampi(_i(cfg, "access", "subtitle_style", 0), 0, 2)
	palette = clampi(_i(cfg, "access", "palette", 0), 0, 1)


static func _b(cfg: ConfigFile, sec: String, key: String, def: bool) -> bool:
	var v: Variant = cfg.get_value(sec, key, def)
	return v if v is bool else def


static func _i(cfg: ConfigFile, sec: String, key: String, def: int) -> int:
	var v: Variant = cfg.get_value(sec, key, def)
	return int(v) if v is int or (v is float and is_finite(v)) else def


static func save() -> void:
	var cfg := ConfigFile.new()
	for k: String in track:
		cfg.set_value("track", k, bool(track[k]))
	cfg.set_value("hud", "combat_text", combat_text)
	cfg.set_value("hud", "unit_frames", unit_frames)
	cfg.set_value("hud", "enemy_plates", enemy_plates)
	cfg.set_value("hud", "guide", guide)
	cfg.set_value("hud", "opening", opening)
	cfg.set_value("hud", "immersion", immersion)
	cfg.set_value("hud", "compass_density", compass_density)
	cfg.set_value("hud", "markers", markers)
	cfg.set_value("hud", "crosshair", crosshair)
	cfg.set_value("hud", "opacity", opacity)
	cfg.set_value("hud", "hud_width", hud_width)
	cfg.set_value("hud", "minimap_range", minimap_range)
	cfg.set_value("hud", "prefs_version", PREFS_VERSION)
	cfg.set_value("access", "reduce_shake", reduce_shake)
	cfg.set_value("access", "reduce_flash", reduce_flash)
	cfg.set_value("access", "subtitle_style", subtitle_style)
	cfg.set_value("access", "palette", palette)
	SaveDir.save_atomic(cfg, SaveDir.path(FILE))


## The waypoint over the place and the trail on the ground show (Guidance Marks: Full).
## How far each side of the gauges stands in from the screen's edge on a canvas `vs` (0 on Full Screen, or a screen no wider
## than 16:9).
static func safe_inset(vs: Vector2) -> float:
	if hud_width != 1:
		return 0.0
	return maxf(0.0, (vs.x - vs.y * 16.0 / 9.0) * 0.5)


static func marks_in_world() -> bool:
	ensure()
	return markers == MARKS_FULL


## The objective's mark shows on the compass (Guidance Marks: Full or Compass Only).
static func marks_on_compass() -> bool:
	ensure()
	return markers != MARKS_OFF


## Is a minimap kind tracked? Unknown kinds show.
static func tracks(kind: String) -> bool:
	ensure()
	for k: String in TRACK:
		if kind in (TRACK[k] as Array):
			return bool(track.get(k, true))
	return true


static func set_track(group: String, on: bool) -> void:
	ensure()
	track[group] = on
	save()


# --- the staged opening ----------------------------------------------------------------------

## A new game: the story has not had its arrival yet, and there is no progress in the save.
static var test_force := false          ## zz/opening_test: stage the opening in a headless run too
static func new_game_open() -> bool:
	var flags: Variant = Travel.story.get("flags", {})
	if flags is Dictionary and bool((flags as Dictionary).get("arrived", false)):
		return false
	return Travel.bosses_slain.is_empty() and Travel.seals_broken.is_empty() and Travel.lit_by_path.is_empty() and (test_force or DisplayServer.get_name() != "headless")


## The Gloom bar is not drawn until Gloom first rises above 0 (once per save; an older save already knows it).
static func gloom_known() -> bool:
	return bool(Travel.story.get("gloom_seen", false)) or not new_game_open_cached()


static var _new_game_cache := -1


static func new_game_open_cached() -> bool:
	if _new_game_cache < 0:
		_new_game_cache = 1 if new_game_open() else 0
	return _new_game_cache == 1


## The HUD asks this once as it builds: a fresh look at whether this is a new game.
static func reset_stage() -> void:
	_new_game_cache = -1


static func note_gloom(value: float) -> void:
	if value > 0.0005 and not bool(Travel.story.get("gloom_seen", false)):
		Travel.story["gloom_seen"] = true
		Travel.save_soon()
