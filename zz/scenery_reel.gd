extends Node
## SCENERY REEL: drone shots over the Realm at night, cut to a beat grid. A free camera flies each shot (an orbit round a
## landmark, a fly-over, a rising reveal, a pull-back), the wanderer hidden, the HUD and
## floating words hidden, cinematic settings in memory (the trailer's: High, TAA), saves held.
##   stills:  godot --path . res://zz/scenery_reel.tscn -- --stills=/abs/dir [--only=a,b]
##            three PNGs per candidate (start, middle, end), after the lens settles (TAA): to choose and check the shots.
##   record:  godot --path . --write-movie /abs/reel.avi --fixed-fps 60 --resolution 1920x1080 res://zz/scenery_reel.tscn \
##              -- --cut=/abs/cut.json
##            cut.json: {"shots": [[id, frames, k0, k1], ...]} (k0..k1: the part of the move the cut plays, 0..1 by default). A warm-up pass shows every shot for a moment first, then the reel plays
##            frame-exact; "REEL_START <frame>" names the first frame of the reel in the movie (trim the warm-up before it).
## Quits by itself. Load by path.

const RealmLand := preload("res://core/world/realm/realm_land.gd")

## Drone moves. Every shot is a Dictionary: "id", "kind" and the kind's terms; heights are over the land under the point
## (RealmLand.height_at) unless "y" gives an absolute base. Angles in degrees, yaw as the perf tour's (0 looks north, 90 west).
##   orbit  c (x, z), r, h, a0, a1 (around c, compass from c's north), look_h (the height looked at over c's ground)
##   fly    p (x, z), yaw, h, pitch, dist (forward over the shot), drift (m sideways), climb (m)
##   rise   p (x, z), yaw, h0, h1, pitch0, pitch1, push (m forward)
##   pull   c (x, z), yaw (the view's), d0, d1 (back from c), h0, h1, look_h
const CANDIDATES := [
	{"id": "hearth_orbit", "kind": "orbit", "c": Vector2(6, 38), "r": 48.0, "h": 30.0, "a0": 160.0, "a1": 205.0, "look_h": 4.0},
	{"id": "hearth_fly", "kind": "fly", "p": Vector2(8, 112), "yaw": 0.0, "h": 34.0, "pitch": -24.0, "dist": 40.0, "drift": 6.0, "climb": 2.0},
	{"id": "henge_orbit", "kind": "orbit", "c": Vector2(-86, -24), "r": 75.0, "h": 46.0, "a0": 60.0, "a1": 100.0, "look_h": 8.0},
	{"id": "henge_rise", "kind": "rise", "p": Vector2(-20, -24), "yaw": 90.0, "h0": 12.0, "h1": 52.0, "pitch0": 0.0, "pitch1": -22.0, "push": 10.0},
	{"id": "summit_orbit", "kind": "orbit", "c": Vector2(305, -118), "r": 66.0, "h": 40.0, "a0": 150.0, "a1": 195.0, "look_h": 6.0},
	{"id": "rift_fly", "kind": "fly", "p": Vector2(300, 10), "yaw": 0.0, "h": 45.0, "pitch": -30.0, "dist": 45.0, "drift": -8.0, "climb": 3.0},
	{"id": "crag_rise", "kind": "rise", "p": Vector2(316, -20), "yaw": 0.0, "h0": 8.0, "h1": 45.0, "pitch0": 8.0, "pitch1": -12.0, "push": 12.0},
	{"id": "abbey_orbit", "kind": "orbit", "c": Vector2(-13, 168), "r": 78.0, "h": 48.0, "a0": 0.0, "a1": 40.0, "look_h": 4.0},
	{"id": "field_fly", "kind": "fly", "p": Vector2(-2, 64), "yaw": 180.0, "h": 30.0, "pitch": -20.0, "dist": 45.0, "drift": 5.0, "climb": 3.0},
	{"id": "oak_orbit", "kind": "orbit", "c": Vector2(-70, 206), "r": 55.0, "h": 38.0, "a0": 200.0, "a1": 245.0, "look_h": 22.0},
	{"id": "well_rise", "kind": "rise", "p": Vector2(72, 250), "yaw": 0.0, "h0": 10.0, "h1": 50.0, "pitch0": -5.0, "pitch1": -40.0, "push": 15.0},
	{"id": "reedholm_orbit", "kind": "orbit", "c": Vector2(-316, 300), "r": 58.0, "h": 32.0, "a0": 100.0, "a1": 145.0, "look_h": 3.0},
	{"id": "fallowmere_fly", "kind": "fly", "p": Vector2(-146, 350), "yaw": 0.0, "h": 34.0, "pitch": -24.0, "dist": 40.0, "drift": 6.0, "climb": 2.0},
	{"id": "lastlight_orbit", "kind": "orbit", "c": Vector2(314, 64), "r": 60.0, "h": 36.0, "a0": 220.0, "a1": 265.0, "look_h": 5.0},
	{"id": "saltmarket_fly", "kind": "fly", "p": Vector2(212, 150), "yaw": 0.0, "h": 38.0, "pitch": -26.0, "dist": 45.0, "drift": -6.0, "climb": 2.0},
	{"id": "weirford_orbit", "kind": "orbit", "c": Vector2(-205, 66), "r": 55.0, "h": 34.0, "a0": 40.0, "a1": 85.0, "look_h": 3.0},
	{"id": "greyfell_orbit", "kind": "orbit", "c": Vector2(-277, -88), "r": 70.0, "h": 42.0, "a0": 100.0, "a1": 140.0, "look_h": 10.0},
	{"id": "caps_fly", "kind": "fly", "p": Vector2(-235, 8), "yaw": 90.0, "h": 26.0, "pitch": -12.0, "dist": 40.0, "drift": 5.0, "climb": 2.0},
	{"id": "barrows_fly", "kind": "fly", "p": Vector2(-230, 135), "yaw": 90.0, "h": 36.0, "pitch": -20.0, "dist": 45.0, "drift": -6.0, "climb": 3.0},
	{"id": "arches_orbit", "kind": "orbit", "c": Vector2(0, 277), "r": 70.0, "h": 34.0, "a0": 330.0, "a1": 15.0, "look_h": 8.0},
	{"id": "nave_orbit", "kind": "orbit", "c": Vector2(280, 146), "r": 55.0, "h": 32.0, "a0": 40.0, "a1": 85.0, "look_h": 8.0},
	{"id": "cairns_rise", "kind": "rise", "p": Vector2(320, 320), "yaw": 225.0 - 360.0 + 360.0, "h0": 8.0, "h1": 48.0, "pitch0": 0.0, "pitch1": -24.0, "push": 10.0},
	{"id": "spire_orbit", "kind": "orbit", "c": Vector2(242, 6), "r": 50.0, "h": 34.0, "a0": 170.0, "a1": 215.0, "look_h": 18.0},
	{"id": "downs_fly", "kind": "fly", "p": Vector2(-147, 250), "yaw": 0.0, "h": 50.0, "pitch": -30.0, "dist": 50.0, "drift": 8.0, "climb": 4.0},
	{"id": "lake_fly", "kind": "fly", "p": Vector2(178, 110), "yaw": -24.0, "h": 24.0, "pitch": -10.0, "dist": 50.0, "drift": 4.0, "climb": 3.0},
	{"id": "realm_pull", "kind": "pull", "c": Vector2(305, -118), "yaw": 180.0, "d0": 30.0, "d1": 90.0, "h0": 25.0, "h1": 70.0, "look_h": 2.0},
	# --- the second set (22 Nov, v4: a view of its own for every cut, no repeats) ---
	{"id": "foundry_orbit", "kind": "orbit", "c": Vector2(130.6, -115.0), "r": 55.0, "h": 34.0, "a0": 140.0, "a1": 185.0, "look_h": 5.0},
	{"id": "quarry_orbit", "kind": "orbit", "c": Vector2(-125.5, -100.7), "r": 60.0, "h": 40.0, "a0": 160.0, "a1": 205.0, "look_h": -4.0},
	{"id": "holds_orbit", "kind": "orbit", "c": Vector2(-151.0, 18.0), "r": 50.0, "h": 32.0, "a0": 60.0, "a1": 105.0, "look_h": 4.0},
	{"id": "merechapel_orbit", "kind": "orbit", "c": Vector2(79.0, 112.0), "r": 50.0, "h": 30.0, "a0": 200.0, "a1": 245.0, "look_h": 4.0},
	{"id": "landing_fly", "kind": "fly", "p": Vector2(136.0, 175.0), "yaw": 0.0, "h": 30.0, "pitch": -22.0, "dist": 40.0, "drift": 6.0, "climb": 2.0},
	{"id": "tor_orbit", "kind": "orbit", "c": Vector2(141.0, -24.0), "r": 55.0, "h": 34.0, "a0": 120.0, "a1": 165.0, "look_h": 10.0},
	{"id": "moorshrine_rise", "kind": "rise", "p": Vector2(149.7, 48.0), "yaw": 0.0, "h0": 8.0, "h1": 40.0, "pitch0": 0.0, "pitch1": -20.0, "push": 10.0},
	{"id": "mausoleum_orbit", "kind": "orbit", "c": Vector2(1.7, 140.9), "r": 45.0, "h": 28.0, "a0": 330.0, "a1": 15.0, "look_h": 5.0},
	{"id": "ranks_fly", "kind": "fly", "p": Vector2(-20.7, 162.0), "yaw": 0.0, "h": 28.0, "pitch": -24.0, "dist": 38.0, "drift": -5.0, "climb": 2.0},
	{"id": "orchard_orbit", "kind": "orbit", "c": Vector2(-84.2, 116.3), "r": 50.0, "h": 30.0, "a0": 40.0, "a1": 85.0, "look_h": 3.0},
	{"id": "press_fly", "kind": "fly", "p": Vector2(-128.0, 175.0), "yaw": 0.0, "h": 30.0, "pitch": -22.0, "dist": 40.0, "drift": 5.0, "climb": 2.0},
	{"id": "anchorhold_orbit", "kind": "orbit", "c": Vector2(214.0, -132.0), "r": 60.0, "h": 38.0, "a0": 150.0, "a1": 195.0, "look_h": 6.0},
	{"id": "cliffchapel_rise", "kind": "rise", "p": Vector2(236.0, -105.0), "yaw": 0.0, "h0": 12.0, "h1": 46.0, "pitch0": 4.0, "pitch1": -14.0, "push": 10.0},
	{"id": "crust_fly", "kind": "fly", "p": Vector2(238.0, 255.0), "yaw": 0.0, "h": 32.0, "pitch": -24.0, "dist": 40.0, "drift": -6.0, "climb": 2.0},
	{"id": "saltworks_orbit", "kind": "orbit", "c": Vector2(232.0, 168.0), "r": 50.0, "h": 30.0, "a0": 250.0, "a1": 295.0, "look_h": 3.0},
	{"id": "boathouse_orbit", "kind": "orbit", "c": Vector2(196.0, -14.0), "r": 45.0, "h": 28.0, "a0": 160.0, "a1": 205.0, "look_h": 0.0},
	{"id": "pilgrimchapel_orbit", "kind": "orbit", "c": Vector2(292.6, -36.8), "r": 45.0, "h": 34.0, "a0": 200.0, "a1": 245.0, "look_h": 2.0},
	{"id": "skychain_orbit", "kind": "orbit", "c": Vector2(86.6, -130.4), "r": 45.0, "h": 30.0, "a0": 150.0, "a1": 195.0, "look_h": 14.0},
	{"id": "crater_orbit", "kind": "orbit", "c": Vector2(178.0, 146.0), "r": 55.0, "h": 40.0, "a0": 300.0, "a1": 345.0, "look_h": 4.0},
	{"id": "falls_orbit", "kind": "orbit", "c": Vector2(-207.0, -18.0), "r": 45.0, "h": 30.0, "a0": 100.0, "a1": 145.0, "look_h": 6.0},
	{"id": "grotto_orbit", "kind": "orbit", "c": Vector2(-278.8, 365.0), "r": 45.0, "h": 30.0, "a0": 0.0, "a1": 45.0, "look_h": 3.0},
	{"id": "batcave_orbit", "kind": "orbit", "c": Vector2(-111.2, 279.2), "r": 45.0, "h": 30.0, "a0": 330.0, "a1": 15.0, "look_h": 3.0},
	{"id": "drownedcave_orbit", "kind": "orbit", "c": Vector2(94.0, 367.0), "r": 45.0, "h": 30.0, "a0": 0.0, "a1": 45.0, "look_h": 2.0},
	{"id": "chainspan_orbit", "kind": "orbit", "c": Vector2(-330.0, 20.0), "r": 50.0, "h": 34.0, "a0": 60.0, "a1": 105.0, "look_h": 10.0},
	{"id": "hollowking_orbit", "kind": "orbit", "c": Vector2(214.0, 350.0), "r": 55.0, "h": 34.0, "a0": 330.0, "a1": 15.0, "look_h": 6.0},
	{"id": "saltship_orbit", "kind": "orbit", "c": Vector2(264.0, 196.0), "r": 45.0, "h": 28.0, "a0": 220.0, "a1": 265.0, "look_h": 4.0},
	{"id": "sleeper_orbit", "kind": "orbit", "c": Vector2(150.0, 338.0), "r": 55.0, "h": 34.0, "a0": 0.0, "a1": 45.0, "look_h": 5.0},
	{"id": "gate_east_orbit", "kind": "orbit", "c": Vector2(179.2, -93.1), "r": 40.0, "h": 24.0, "a0": 240.0, "a1": 285.0, "look_h": 8.0},
	{"id": "gate_henge_orbit", "kind": "orbit", "c": Vector2(-50.5, 0.3), "r": 35.0, "h": 20.0, "a0": 80.0, "a1": 125.0, "look_h": 7.0},
	{"id": "gate_hierarch_orbit", "kind": "orbit", "c": Vector2(-155.4, 171.8), "r": 40.0, "h": 24.0, "a0": 100.0, "a1": 145.0, "look_h": 8.0},
	{"id": "hierarch_orbit", "kind": "orbit", "c": Vector2(-206.0, 148.0), "r": 50.0, "h": 34.0, "a0": 200.0, "a1": 245.0, "look_h": 4.0},
	{"id": "choir_orbit", "kind": "orbit", "c": Vector2(273.0, -72.0), "r": 50.0, "h": 32.0, "a0": 250.0, "a1": 295.0, "look_h": 4.0},
	{"id": "glade_orbit", "kind": "orbit", "c": Vector2(-28.0, 32.0), "r": 40.0, "h": 28.0, "a0": 260.0, "a1": 305.0, "look_h": 2.0},
	{"id": "kindling_orbit", "kind": "orbit", "c": Vector2(-72.0, 52.0), "r": 45.0, "h": 30.0, "a0": 60.0, "a1": 105.0, "look_h": 5.0},
	{"id": "barrowfield_orbit", "kind": "orbit", "c": Vector2(78.0, -42.0), "r": 45.0, "h": 30.0, "a0": 30.0, "a1": 75.0, "look_h": 2.0},
	{"id": "summit_high", "kind": "orbit", "c": Vector2(305.0, -118.0), "r": 85.0, "h": 70.0, "a0": 120.0, "a1": 160.0, "look_h": 0.0},
	{"id": "cairns_orbit", "kind": "orbit", "c": Vector2(286.8, 287.7), "r": 60.0, "h": 42.0, "a0": 300.0, "a1": 345.0, "look_h": 6.0},
	{"id": "greyfell_high", "kind": "orbit", "c": Vector2(-277.0, -88.0), "r": 75.0, "h": 65.0, "a0": 80.0, "a1": 120.0, "look_h": 8.0},
	{"id": "burners_orbit", "kind": "orbit", "c": Vector2(157.5, 282.0), "r": 45.0, "h": 30.0, "a0": 30.0, "a1": 75.0, "look_h": 3.0},
	{"id": "crossing_orbit", "kind": "orbit", "c": Vector2(310.0, -10.0), "r": 55.0, "h": 38.0, "a0": 140.0, "a1": 185.0, "look_h": 0.0},
	{"id": "fen_fly", "kind": "fly", "p": Vector2(52.0, 60.0), "yaw": 180.0, "h": 28.0, "pitch": -22.0, "dist": 40.0, "drift": 5.0, "climb": 2.0},
	{"id": "river_fly", "kind": "fly", "p": Vector2(-188.0, 90.0), "yaw": 0.0, "h": 26.0, "pitch": -18.0, "dist": 45.0, "drift": -5.0, "climb": 2.0},
	{"id": "marchwall_fly", "kind": "fly", "p": Vector2(-160.0, 65.0), "yaw": 0.0, "h": 34.0, "pitch": -22.0, "dist": 45.0, "drift": 6.0, "climb": 3.0},
	{"id": "llwalls_orbit", "kind": "orbit", "c": Vector2(266.0, 72.0), "r": 50.0, "h": 30.0, "a0": 60.0, "a1": 105.0, "look_h": 5.0},
	{"id": "kingsbarrows_orbit", "kind": "orbit", "c": Vector2(-279.0, 135.0), "r": 60.0, "h": 38.0, "a0": 60.0, "a1": 105.0, "look_h": 4.0},
	{"id": "thornwood_fly", "kind": "fly", "p": Vector2(-90.0, 12.0), "yaw": 0.0, "h": 30.0, "pitch": -20.0, "dist": 40.0, "drift": 5.0, "climb": 2.0},
	# --- the third set (22 Nov, v5: a cut on every beat and word needs 74 views): new landmarks, and the tree-hidden ones from above ---
	{"id": "keep_orbit", "kind": "orbit", "c": Vector2(-318.0, -108.0), "r": 60.0, "h": 46.0, "a0": 120.0, "a1": 165.0, "look_h": 12.0},
	{"id": "bellfall_orbit", "kind": "orbit", "c": Vector2(350.0, 102.0), "r": 55.0, "h": 44.0, "a0": 220.0, "a1": 265.0, "look_h": 0.0},
	{"id": "westtower_orbit", "kind": "orbit", "c": Vector2(-172.0, 128.0), "r": 50.0, "h": 42.0, "a0": 30.0, "a1": 75.0, "look_h": 12.0},
	{"id": "plinth_orbit", "kind": "orbit", "c": Vector2(-214.0, -104.0), "r": 55.0, "h": 44.0, "a0": 60.0, "a1": 105.0, "look_h": 8.0},
	{"id": "kingsbarrow_high", "kind": "orbit", "c": Vector2(-345.0, 152.0), "r": 65.0, "h": 52.0, "a0": 120.0, "a1": 165.0, "look_h": 4.0},
	{"id": "milestone_orbit", "kind": "orbit", "c": Vector2(-350.0, 44.0), "r": 55.0, "h": 44.0, "a0": 60.0, "a1": 105.0, "look_h": 4.0},
	{"id": "heron_orbit", "kind": "orbit", "c": Vector2(-340.0, 360.0), "r": 55.0, "h": 40.0, "a0": 0.0, "a1": 45.0, "look_h": 2.0},
	{"id": "easttower_orbit", "kind": "orbit", "c": Vector2(327.0, 324.0), "r": 60.0, "h": 50.0, "a0": 260.0, "a1": 305.0, "look_h": 14.0},
	{"id": "quarry_high", "kind": "orbit", "c": Vector2(-127.0, -104.0), "r": 70.0, "h": 58.0, "a0": 100.0, "a1": 145.0, "look_h": -4.0},
	{"id": "holds_high", "kind": "orbit", "c": Vector2(-151.0, 18.0), "r": 65.0, "h": 55.0, "a0": 200.0, "a1": 245.0, "look_h": 4.0},
	{"id": "hollow_high", "kind": "orbit", "c": Vector2(226.0, 362.0), "r": 65.0, "h": 55.0, "a0": 290.0, "a1": 335.0, "look_h": 4.0},
	{"id": "anchorhold_high", "kind": "orbit", "c": Vector2(214.0, -132.0), "r": 70.0, "h": 58.0, "a0": 200.0, "a1": 245.0, "look_h": 6.0},
	{"id": "grotto_high", "kind": "orbit", "c": Vector2(-278.8, 365.0), "r": 65.0, "h": 52.0, "a0": 60.0, "a1": 105.0, "look_h": 3.0},
	{"id": "barrowfield_high", "kind": "orbit", "c": Vector2(78.0, -42.0), "r": 65.0, "h": 55.0, "a0": 200.0, "a1": 245.0, "look_h": 2.0},
	{"id": "lake_rise", "kind": "rise", "p": Vector2(200.0, 60.0), "yaw": -20.0, "h0": 6.0, "h1": 44.0, "pitch0": 2.0, "pitch1": -18.0, "push": 12.0},
	{"id": "realm_high", "kind": "orbit", "c": Vector2(20.0, 60.0), "r": 160.0, "h": 120.0, "a0": 150.0, "a1": 180.0, "look_h": 0.0},
]
const SETTLE_FRAMES := 50                ## a still waits this long after the lens lands (TAA converges, fades finish)
const WARM_FRAMES := 12                  ## the record's warm-up shows each shot this long before the reel
const LOOK_FAR := 60.0

var main: Node
var cam: Camera3D
var _shots := {}                         ## id -> candidate row
var _mode := ""
var _out := ""
var _only: PackedStringArray = []
var _cut: Array = []
var _frame := 0


func _ready() -> void:
	for row: Dictionary in CANDIDATES:
		_shots[String(row.id)] = row
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stills="):
			_mode = "stills"
			_out = a.get_slice("=", 1)
		elif a.begins_with("--cut="):
			_mode = "record"
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(a.get_slice("=", 1)))
			_cut = (data as Dictionary).get("shots", []) if data is Dictionary else []
		elif a.begins_with("--only="):
			_only = a.get_slice("=", 1).split(",")
	if _mode == "":
		push_error("REEL: give --stills=<dir> or --cut=<json>")
		get_tree().quit(2)
		return
	Travel._busy = true                      # never write the save
	Settings.set_preset_fields(2)
	Settings.shadow_quality = 2
	Settings.aa_mode = 3                     # TAA (the trailer's: grass and gravel shimmered under SMAA)
	Settings.window_size_index = 2           # 1920x1080: the window sets Movie Maker's frame size
	Settings.fov = 70.0
	Settings.fullscreen = false
	Settings.monitor = -1
	Settings.vsync = false
	Settings.fps_limit = 0
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	_run.call_deferred()


func _process(_dt: float) -> void:
	_frame += 1


func _run() -> void:
	while main == null or not main.has_meta("realm_done"):
		await get_tree().process_frame
	for i in 240:                            # the post-build pass, the night's settle
		await get_tree().process_frame
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p != null:
		p.visible = false
		p.process_mode = Node.PROCESS_MODE_DISABLED
	cam = Camera3D.new()
	cam.name = "ReelCam"
	cam.fov = Settings.fov
	cam.far = 1200.0
	main.add_child(cam)
	cam.current = true
	if _mode == "stills":
		await _stills()
	else:
		await _record()
	get_tree().quit(0)


func _hide_overlays() -> void:
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if String(c.name) != "Grade":
			(c as CanvasLayer).visible = false
	for l in get_tree().root.find_children("*", "Label3D", true, false):
		(l as Label3D).visible = false


## The lens of shot `sh` at its eased progress k (0..1): mostly a steady drone glide, a soft start and end.
func _place(sh: Dictionary, k: float) -> void:
	var e := k * k * (3.0 - 2.0 * k) * 0.3 + k * 0.7
	var from := Vector3.ZERO
	var at := Vector3.ZERO
	match String(sh.kind):
		"orbit":
			var c: Vector2 = sh.c
			var gy := RealmLand.height_at(c.x, c.y)
			var a := deg_to_rad(lerpf(float(sh.a0), float(sh.a1), e))
			from = Vector3(c.x + sin(a) * float(sh.r), gy + float(sh.h), c.y - cos(a) * float(sh.r))
			at = Vector3(c.x, gy + float(sh.look_h), c.y)
		"fly":
			var p: Vector2 = sh.p
			var yaw := deg_to_rad(float(sh.yaw))
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var side := fwd.cross(Vector3.UP)
			var pos := Vector3(p.x, 0.0, p.y) + fwd * float(sh.dist) * e + side * float(sh.drift) * (e - 0.5)
			from = Vector3(pos.x, RealmLand.height_at(p.x, p.y) + float(sh.h) + float(sh.climb) * e, pos.z)
			var pitch := deg_to_rad(float(sh.pitch))
			at = from + (fwd * cos(pitch) + Vector3.UP * sin(pitch)) * LOOK_FAR
		"rise":
			var p2: Vector2 = sh.p
			var yaw2 := deg_to_rad(float(sh.yaw))
			var fwd2 := Vector3(-sin(yaw2), 0.0, -cos(yaw2))
			var pos2 := Vector3(p2.x, 0.0, p2.y) + fwd2 * float(sh.push) * e
			from = Vector3(pos2.x, RealmLand.height_at(p2.x, p2.y) + lerpf(float(sh.h0), float(sh.h1), e), pos2.z)
			var pitch2 := deg_to_rad(lerpf(float(sh.pitch0), float(sh.pitch1), e))
			at = from + (fwd2 * cos(pitch2) + Vector3.UP * sin(pitch2)) * LOOK_FAR
		"pull":
			var c3: Vector2 = sh.c
			var gy3 := RealmLand.height_at(c3.x, c3.y)
			var yaw3 := deg_to_rad(float(sh.yaw))
			var fwd3 := Vector3(-sin(yaw3), 0.0, -cos(yaw3))
			var back := lerpf(float(sh.d0), float(sh.d1), e)
			from = Vector3(c3.x, gy3, c3.y) - fwd3 * back + Vector3.UP * lerpf(float(sh.h0), float(sh.h1), e)
			at = Vector3(c3.x, gy3 + float(sh.look_h), c3.y) + fwd3 * 40.0
	var under := RealmLand.height_at(from.x, from.z) + 4.0
	from.y = maxf(from.y, under)                          # never under the land
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.current = true


func _stills() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	_hide_overlays()
	for sh: Dictionary in CANDIDATES:
		var id := String(sh.id)
		if not _only.is_empty() and not id in _only:
			continue
		for k: float in [0.0, 0.5, 1.0]:
			_place(sh, k)
			for i in SETTLE_FRAMES:
				if i % 20 == 0:
					_hide_overlays()
				await get_tree().process_frame
			await RenderRead.drawn()
			var path := _out.path_join("%s_%d.png" % [id, int(k * 2.0)])
			get_viewport().get_texture().get_image().save_png(path)
		print("REEL still ", id)


func _record() -> void:
	_hide_overlays()
	# warm-up: every shot of the cut a moment (its pipelines, its LODs, its nearby flora and fades)
	for sh: Array in _cut:
		var row: Dictionary = _shots.get(String(sh[0]), {})
		if row.is_empty():
			push_error("REEL: no candidate " + String(sh[0]))
			continue
		_place(row, float(sh[2]) if sh.size() > 2 else 0.0)
		for i in WARM_FRAMES:
			await get_tree().process_frame
	_hide_overlays()
	print("REEL_START ", Engine.get_frames_drawn() + 1)
	for sh: Array in _cut:
		var row: Dictionary = _shots[String(sh[0])]
		var n := int(sh[1])
		var k0: float = float(sh[2]) if sh.size() > 2 else 0.0      # the part of the move this cut plays
		var k1: float = float(sh[3]) if sh.size() > 3 else 1.0
		print("REEL shot ", sh[0], " frames ", n, " at ", Engine.get_frames_drawn() + 1)
		for f in n:
			_place(row, lerpf(k0, k1, float(f) / float(maxi(1, n - 1))))
			if f % 30 == 0:
				_hide_overlays()
			await get_tree().process_frame
	print("REEL_END ", Engine.get_frames_drawn() + 1)
