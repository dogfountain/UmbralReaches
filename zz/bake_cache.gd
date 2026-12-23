extends Node
## Bake the shipped Realm cache (art/realm_cache, packed by the export). Two kinds of night, two bakes: the game's night is
## WINDOWED with the loading screen (RealmStream is on: the far wayside cells are built after the cover lifts, and the placement
## cache keys on `--stream`), the tests' is headless (everything built where it stands). A pack needs the first:
##   tools/run_capture.sh godot --path . res://zz/bake_cache.tscn -- --bake-cache --loading        (the game's night, windowed)
##   godot --headless --path . res://zz/bake_cache.tscn -- --bake-cache                            (the tests' night, optional)
## Loads the night, waits for the Realm to finish building (every generator has written its entries), builds what the stream
## still holds (its generators write theirs) and the minimap's picture is painted (seconds of a worker), then quits.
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
	if after >= 300 and (dial == null or dial.get("_tex") != null or after > 60 * 180):
		print("BAKE realm built; cache written", "" if dial == null or dial.get("_tex") != null else " (without the minimap's picture)")
		set_physics_process(false)
		get_tree().quit()
