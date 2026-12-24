extends Node
## Skipped placements (core/world/realm/placement_log.gd): after the Realm is built, every skip that is
## not listed in tools/placement_baseline.txt fails. A baseline key that no longer skips is only an info line
## (delete it from the baseline when you fix that spot). A line starting with "#" is a comment: the reason for the key below it.
## Only skips are read here: what was placed wrongly (FLOAT, SUNK, DUP) is zz/placement_audit's, gated by the suite on
## tools/audit_baseline.txt.
## Run: SCRATCH=<dir> JOBS=1 tools/run_tests.sh placement
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
const BASELINE := "res://tools/placement_baseline.txt"

var main: Node
var t := 0.0
var done := false


func _ready() -> void:
	Travel._busy = true
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(d: float) -> void:
	t += d
	if done:
		return
	if t > 220.0:
		print("PLACEMENT TEST timed out waiting for the Realm")
		done = true
		get_tree().quit(1)
		return
	if main == null or not main.has_meta("realm_done") or t < 4.0:
		return
	done = true
	var base: Array[String] = []
	var f := FileAccess.open(BASELINE, FileAccess.READ)
	if f == null:
		print("PLACEMENT cannot read ", BASELINE)
		get_tree().quit(1)
		return
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line != "" and not line.begins_with("#"):      # ("# ..." lines give the reason for the key under them)
			base.append(line)
	var now := PlacementLog.keys()
	var fails := 0
	for k: String in now:
		if not base.has(k):
			fails += 1
			print("PLACEMENT FAIL new skip ", k)
	for k: String in base:
		if not now.has(k):
			fails += 1                  # a dead key would hide a later skip of the same name
			print("PLACEMENT FAIL stale baseline key (remove it) ", k)
	# the site index reads what a look through the whole list reads (24 Dec: stale, it laid out another world on a first boot)
	var off := 0
	for i in 4000:
		var q := Vector2(-560.0 + fmod(float(i) * 79.19, 1120.0), -320.0 + fmod(float(i) * 104.729, 880.0))
		var want := {}
		for st: Dictionary in WorldLanes.sites:
			if not is_nan(WorldLanes.site_floor(st, q, 3.0)):
				want = st
				break
		if String(WorldLanes.site_at(q, 3.0).get("name", "")) != String(want.get("name", "")):
			off += 1
	if off > 0:
		fails += 1
		print("PLACEMENT FAIL the site index is stale at %d of 4000 points" % off)
	print("PLACEMENT %d skips, %d in the baseline" % [now.size(), base.size()])
	if fails == 0:
		print("PLACEMENT TEST PASS")
	else:
		print("PLACEMENT TEST FAIL ", fails)
	get_tree().quit(fails)
