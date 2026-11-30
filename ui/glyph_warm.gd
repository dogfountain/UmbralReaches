class_name GlyphWarm
extends Node
## Font glyphs drawn into their size caches before the text needs them, so text never writes a new glyph into an atlas the
## render thread is uploading.
##
## Why (22 Nov, the renderer on its own thread): Godot's text server hands a font atlas's Image itself to the render thread's
## update queue and keeps writing new glyphs into that same Image. A glyph written while the render thread uploads the atlas
## races it (Godot issue #122206, open in 4.7.2): "ERROR: Condition p_image.is_null() || p_image->is_empty()" in
## _texture_2d_update, and that upload is dropped (letters missing until the atlas changes again). 23 in one tour: the
## loading screen, the panel warm, the banners in play. A glyph already in its cache is never written again, so every
## glyph of the game's character set goes into each size cache ahead of the text, on the render thread itself
## (RenderingServer.call_on_render_thread), where a write cannot meet an upload:
##  - sizes drawn at 1x (Label3D's outlines; the whole window at a scale of 1): font_render_range rasterizes, no upload;
##  - the window's oversampled sizes (its scale over 1920x1080) are reached only by drawing: each glyph is drawn once.
## SEEDS (every size a tour and the panel warm made) are filled at boot, while the Realm builds and the render thread idles;
## a scan every SCAN_S fills any size that appears later (the first draw of a size no seed knew can still race, once).
## Skipped headless and with the renderer on the main thread. One per night, a child of the Zone (core/world/zone.gd).

const UIType := preload("res://ui/type.gd")
const ItemCard := preload("res://ui/item_card.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

## Printable ASCII and every other character the game's strings use (22 Nov: ° · × — … − ◆), with the typographic quotes.
const CHARS := " !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~°·×—…−◆–‘’“”"
const SCAN_S := 0.5
const DRAW_US := 3000                    ## render-thread drawing a frame in play (each new glyph uploads its atlas once)
const DRAW_US_COVER := 40000             ## ... while the loading cover is up (the Realm's build frames are longer: it runs beside them)
const BOOT_US := 150000                  ## the first slice, sent as the night opens (the cover's own text sizes come first)

## [font, size, outline, where]: font "title" (Cinzel), "body" (the body serif), "italic" (item cards' sheared body),
## "fallback" (Godot's default); where "root" (the window, oversampled) or "1x". From the glyph census of 22 Nov
## (zz/perf_tour.gd --glyphs, the window at 0.83: the loading cover, the panel warm, the HUD and a whole tour). A listed
## size at an oversampling under 1 can come from two sizes: both are here.
const SEEDS: Array = [
	["body", 14, 0, "root"], ["body", 14, 3, "root"], ["body", 14, 4, "root"], ["body", 14, 7, "root"],
	["body", 15, 0, "root"], ["body", 16, 0, "root"], ["body", 16, 3, "root"], ["body", 17, 0, "root"],
	["body", 17, 3, "root"], ["body", 18, 0, "root"], ["body", 18, 3, "root"], ["body", 19, 0, "root"],
	["body", 21, 0, "root"], ["body", 21, 3, "root"], ["body", 22, 0, "root"], ["body", 23, 0, "root"],
	["body", 24, 0, "root"], ["body", 28, 0, "root"], ["fallback", 16, 0, "root"], ["fallback", 17, 0, "root"],
	["fallback", 18, 0, "root"], ["fallback", 20, 0, "root"], ["fallback", 21, 0, "root"], ["fallback", 21, 5, "root"],
	["fallback", 21, 6, "root"], ["fallback", 22, 0, "root"], ["title", 11, 0, "root"], ["title", 11, 2, "root"],
	["title", 12, 0, "root"], ["title", 12, 2, "root"], ["title", 13, 0, "root"], ["title", 13, 3, "root"],
	["title", 14, 0, "root"], ["title", 14, 2, "root"], ["title", 14, 3, "root"], ["title", 14, 4, "root"],
	["title", 15, 0, "root"], ["title", 16, 0, "root"], ["title", 16, 3, "root"], ["title", 17, 0, "root"],
	["title", 17, 4, "root"], ["title", 18, 0, "root"], ["title", 18, 4, "root"], ["title", 19, 0, "root"],
	["title", 19, 2, "root"], ["title", 19, 3, "root"], ["title", 20, 0, "root"], ["title", 20, 2, "root"],
	["title", 20, 3, "root"], ["title", 22, 0, "root"], ["title", 26, 0, "root"], ["title", 26, 8, "root"],
	["title", 29, 0, "root"], ["title", 30, 0, "root"], ["title", 32, 0, "root"], ["title", 32, 2, "root"],
	["title", 40, 0, "root"], ["title", 40, 5, "root"], ["title", 40, 6, "root"], ["title", 41, 0, "root"],
	["title", 41, 5, "root"], ["title", 41, 6, "root"], ["title", 44, 0, "root"], ["title", 44, 5, "root"],
	["title", 44, 6, "root"], ["title", 64, 0, "root"], ["title", 64, 8, "root"], ["title", 65, 0, "root"],
	["title", 65, 8, "root"]
]

var _ts: TextServer
var _fonts := {}                         ## name -> Font
var _done := {}                          ## "rid|size_px|outline|level" (a cache as the text server lists it) -> true: seen
var _queued := {}                        ## "rid|size|outline|level" -> true: a fill asked for
var _jobs: Array = []                    ## [rid, size, outline, level]: level 0 = 1x (render_range), else 64 x oversampling
var _glyphs := {}                        ## rid -> PackedInt32Array of CHARS' glyph indices
var _ci: RID
var _scan_t := 0.0
var _level := 64
var _drawing := false                    ## a render-thread slice is queued and has not answered yet
var _box: Array = [null]                 ## its answer, [jobs it did not reach, µs, jobs done] (written on the render thread)
var _sent := -1                          ## the process frame it was sent in (its answer is read from the next one on)
var stats := {"filled": 0, "us": 0}      ## caches filled, render-thread µs spent filling them


func _ready() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.is_on_render_thread():
		set_process(false)                   # (no render thread of its own: the text's writes and uploads are one thread's,
		return                               # nothing races; the fill would only cost the main thread, ~1.1 s at boot)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ts = TextServerManager.get_primary_interface()
	_fonts = {"title": UIType.title(), "body": UIType.body(), "italic": ItemCard.italic(), "fallback": ThemeDB.fallback_font}
	_ci = RenderingServer.canvas_item_create()
	_level = _root_level()
	get_tree().root.size_changed.connect(_on_resized)
	for s: Array in SEEDS:
		_seed(s)
	_pump(true)                          # queued now: the render thread draws them while the Realm builds


func _exit_tree() -> void:
	if _ci.is_valid():
		RenderingServer.free_rid(_ci)
		_ci = RID()


func _root_level() -> int:
	var os := get_tree().root.get_oversampling() if get_tree().root.is_using_oversampling() else 1.0
	return int(clampf(os, 0.1, 100.0) * 64.0)


func _on_resized() -> void:
	var lv := _root_level()
	if lv == _level:
		return
	_level = lv
	for s: Array in SEEDS:
		_seed(s)
	_scan()
	_pump(true)                          # (sent now: the render thread fills them while this frame's text is still to draw)


func _seed(s: Array) -> void:
	var f: Font = _fonts.get(String(s[0]))
	if f == null:
		return
	var lv := _level if String(s[3]) == "root" else 64
	for rid: RID in f.get_rids():
		_add(rid, int(s[1]), int(s[2]), lv)


## A size cache to fill: the key the text server gives it is [size x level, outline x level / 64] (level 64 at 1x).
func _add(rid: RID, size: int, outline: int, level: int) -> void:
	var q := "%d|%d|%d|%d" % [rid.get_id(), size, outline, level]
	if _queued.has(q):
		return
	_queued[q] = true
	_done["%d|%d|%d|0" % [rid.get_id(), size * level / 64, outline * level / 64]] = true   # (listed without one)
	_jobs.append([rid, size, outline, 0 if level == 64 else level])


func _process(delta: float) -> void:
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = TickPhase.next(_scan_t, SCAN_S)
		_scan()
	_pump(false)


## Every size cache the fonts hold that is not filled yet. The text server lists a cache as its key / 64 and, when the
## window's oversampling made it, that oversampling; size and outline are found back from them (at an oversampling under 1
## two sizes can share a listed key: both are filled).
func _scan() -> void:
	var seen := {}
	for n: String in _fonts:
		var f: Font = _fonts[n]
		if f == null:
			continue
		for rid: RID in f.get_rids():
			if seen.has(rid):
				continue
			seen[rid] = true
			for info: Dictionary in _ts.font_get_size_cache_info(rid):
				var sp: Vector2i = info.get("size_px", Vector2i.ZERO)
				var vo := float(info.get("viewport_oversampling", 0.0))
				var lv := int(roundf(vo * 64.0)) if vo > 0.0 else 0
				# (the level is part of the key: a 1x cache and an oversampled one can list the same size, 22 Nov)
				var dk := "%d|%d|%d|%d" % [rid.get_id(), sp.x, sp.y, lv]
				if sp.x <= 0 or _done.has(dk):
					continue
				if vo <= 0.0:
					# a 1x size: every label's shaping makes one (its glyphs are measured there and never drawn, so never
					# uploaded); the ones drawn at 1x with an outline are the world's Label3D text: those are filled
					if sp.y > 0:
						_add(rid, sp.x, sp.y, 64)
					_done[dk] = true
					continue
				for size in range(maxi(1, sp.x * 64 / lv - 1), sp.x * 64 / lv + 3):
					if size * lv / 64 != sp.x:
						continue
					for o in range(maxi(0, sp.y * 64 / lv - 1), sp.y * 64 / lv + 3):
						if o * lv / 64 == sp.y:
							_add(rid, size, o, lv)
				_done[dk] = true


## The jobs go to the render thread a slice at a time (1x sizes rasterized, the rest drawn): there the writes cannot meet an
## upload of the same atlas (the render thread is busy with them), and the main thread spends nothing. A slice's answer is
## read a frame after it was sent (the frame's sync ran it); what it did not reach goes back in the queue. At boot the
## seeds go first, smallest first, one long slice and then one a frame: the build's frames are long, so a slice runs beside
## the main thread's work (a slice longer than the frame's work holds the frame's end until it is done).
func _pump(boot: bool) -> void:
	if _drawing:
		if Engine.get_process_frames() == _sent:
			return
		var ans: Variant = _box[0]
		if ans == null:
			return
		_drawing = false
		_box[0] = null
		_jobs.append_array(ans[0])
		stats.us = int(stats.us) + int(ans[1])
		stats.filled = int(stats.filled) + int(ans[2])
	if _jobs.is_empty():
		return
	var budget := DRAW_US_COVER if boot or get_tree().get_first_node_in_group(&"loading_screen") != null else DRAW_US
	var drawn: Array = _jobs
	_jobs = []
	drawn.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) < int(b[1]))   # small sizes first: cheap, and the cover's
	for j: Array in drawn:
		if j.size() < 5:
			j.append(_glyph_list(j[0]))     # (the render thread gets its own list: nothing here is shared with it)
			j.append(0)                      # how far the fill got (a slice stops between glyphs)
	var ci := _ci
	var box := _box
	var ts := _ts
	var limit := BOOT_US if boot else budget
	_drawing = true
	_sent = Engine.get_process_frames()
	RenderingServer.call_on_render_thread(func() -> void:
		var s0 := Time.get_ticks_usec()
		var end := s0 + limit
		var rest: Array = []
		var done := 0
		for j: Array in drawn:
			if Time.get_ticks_usec() > end:
				rest.append(j)
				continue
			var at := GlyphWarm.raster_job(ts, j, end) if int(j[3]) == 0 else GlyphWarm.draw_job(ts, ci, j, end)
			if at < 0:
				done += 1
			else:
				j[5] = at
				rest.append(j)
		RenderingServer.canvas_item_clear(ci)
		box[0] = [rest, Time.get_ticks_usec() - s0, done])


## On the render thread: every glyph of the job's cache drawn once at each quarter-pixel offset (the subpixel copies small
## sizes keep), so each is rasterized and its atlas uploaded here; from glyph j[5] until `end` (µs). The glyph to go on
## from, or -1 when the cache is full (each new glyph uploads its whole atlas, a large size's up to 2 MB: a whole cache in
## one go held a frame in play).
static func draw_job(ts: TextServer, ci: RID, j: Array, end: int) -> int:
	var glyphs: PackedInt32Array = j[4]
	var rid: RID = j[0]
	var size: int = j[1]
	var outline: int = j[2]
	var os := float(j[3]) / 64.0
	for k in range(int(j[5]), glyphs.size()):
		if Time.get_ticks_usec() > end:
			return k
		var g := glyphs[k]
		for q in 4:
			var at := Vector2(0.25 * q, float(size))
			if outline > 0:
				ts.font_draw_glyph_outline(rid, ci, size, outline, at, g, Color.WHITE, os)
			else:
				ts.font_draw_glyph(rid, ci, size, at, g, Color.WHITE, os)
	return -1


## On the render thread: a 1x size's glyphs rasterized into its cache (each subpixel copy), not uploaded: its first draw
## uploads the atlas once.
static func raster_job(ts: TextServer, j: Array, end: int) -> int:
	var rid: RID = j[0]
	var sz := Vector2i(int(j[1]), int(j[2]))
	for i in range(int(j[5]), CHARS.length()):
		if Time.get_ticks_usec() > end:
			return i
		var c := CHARS.unicode_at(i)
		ts.font_render_range(rid, sz, c, c)
	return -1


func _glyph_list(rid: RID) -> PackedInt32Array:
	if _glyphs.has(rid):
		return _glyphs[rid]
	var out := PackedInt32Array()
	for i in CHARS.length():
		var g := _ts.font_get_glyph_index(rid, 16, CHARS.unicode_at(i), 0)
		if g > 0:
			out.append(g)
	_glyphs[rid] = out
	return out


## Every size cache the fonts hold, one line each (zz/perf_tour.gd --glyphs): [font, size_px, outline, oversampling, glyphs, textures].
func census() -> Array:
	var out: Array = []
	var seen := {}
	for n: String in _fonts:
		var f: Font = _fonts[n]
		if f == null:
			continue
		for rid: RID in f.get_rids():
			if seen.has(rid):
				continue
			seen[rid] = true
			for info: Dictionary in _ts.font_get_size_cache_info(rid):
				var sp: Vector2i = info.get("size_px", Vector2i.ZERO)
				out.append([n, sp.x, sp.y, float(info.get("viewport_oversampling", 0.0)), int(info.get("glyphs", 0)), int(info.get("textures", 0))])
	return out
