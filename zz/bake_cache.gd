extends Node
## Bake the shipped Realm cache (art/realm_cache, packed by the export). Two kinds of night, two bakes: the game's night is
## WINDOWED with the loading screen (RealmStream is on: the far wayside cells are built after the cover lifts, and the placement
## cache keys on `--stream`), the tests' is headless (everything built where it stands). A pack needs the first:
##   tools/run_capture.sh godot --path . res://zz/bake_cache.tscn -- --bake-cache --loading        (the game's night, windowed)
##   godot --headless --path . res://zz/bake_cache.tscn -- --bake-cache                            (the tests' night, optional)
## Loads the night, waits for the Realm to finish building (every generator has written its entries), builds what the stream
## still holds (its generators write theirs) and the minimap's picture is painted (seconds of a worker), makes what a night only makes when
## it is first met (`_bake_met`), waits for the cues' worker, then quits.
const Tiers := preload("res://core/life/encounters/tiers.gd")
const Variants := preload("res://core/life/encounters/variants.gd")
const BossThemes := preload("res://core/life/wildlife/boss_themes.gd")
const CueBank := preload("res://core/audio/cue_bank.gd")
var main: Node
var after := 0
var dial: Node
func _ready() -> void:
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	add_child(main)
func _physics_process(_d: float) -> void:      # (the drain builds with the physics space: from _process it was null, every job dropped)
	if not main.has_meta("realm_done"):
		return
	var rs := RealmStream.of(main)
	if rs != null and not main.has_meta("bake_drained"):
		main.set_meta("bake_drained", true)
		rs.drain()                       # (what the cover lifting would have built a little a tick)
		print("BAKE stream drained")
	after += 1
	if after == 300:
		dial = get_tree().root.find_child("Minimap", true, false)
		_bake_met()
	if after >= 300 and ((dial == null or dial.get("_tex") != null) and CueBank.ready() or after > 60 * 180):
		print("BAKE realm built; cache written", "" if dial == null or dial.get("_tex") != null else " (without the minimap's picture)")
		set_physics_process(false)
		get_tree().quit()


## Every look on every kind of foe (its parts are 4 to 17 ms of script the first time one is met) and the ending's great bell (24 s of
## partials: seconds), so that no player's machine makes them in the middle of a fight, or on the beat the bell rings.
func _bake_met() -> void:
	for kind: String in Tiers.KIND_PATHS:
		for look: String in Variants.VARIANTS:
			var e := Tiers.script_for(kind).new() as Enemy
			e.process_mode = Node.PROCESS_MODE_DISABLED
			Variants.pre(e, look)
			main.add_child(e)
			Variants.dress(e, look)
			e.free()
	BossThemes.great_bell()
	print("BAKE %d looks on %d kinds of foe, and the great bell" % [Variants.VARIANTS.size(), Tiers.KIND_PATHS.size()])
