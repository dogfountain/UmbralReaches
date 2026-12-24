extends Node
## No two places stand in one another: every pair of WorldLanes.sites (circle or rect) must be apart,
## unless the pair is listed in tools/site_overlap_baseline.txt as sharing ground (written on the first run;
## read it before committing it). Stair flights run into what they serve and are left out, as are the pieces
## of one place (names that differ only by their number) and what a zone names as its own.
## Run: tools/run_tests.sh site_overlap
const BASELINE := "res://tools/site_overlap_baseline.txt"
const SLACK := 0.25                    ## m two footprints may share at an edge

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
		print("OVERLAP TEST FAIL timed out waiting for the Realm")
		done = true
		get_tree().quit(1)
		return
	if main == null or not main.has_meta("realm_done") or t < 4.0:
		return
	done = true
	var now := _pairs()
	if not FileAccess.file_exists(BASELINE):
		var out := FileAccess.open(BASELINE, FileAccess.WRITE)
		for k: String in now:
			out.store_line(k)
			print("OVERLAP listed ", k)
		print("OVERLAP TEST PASS (baseline recorded: %d pairs, commit %s)" % [now.size(), BASELINE])
		get_tree().quit(0)
		return
	var known := FileAccess.get_file_as_string(BASELINE).split("\n", false)
	var fails := 0
	for k: String in now:
		if not known.has(k):
			fails += 1
			print("OVERLAP FAIL ", k)
	print("OVERLAP %d sharing pairs, %d listed" % [now.size(), known.size()])
	print("OVERLAP TEST %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(1 if fails > 0 else 0)


func _pairs() -> Array[String]:
	var out: Array[String] = []
	var all: Array = WorldLanes.sites.filter(func(s: Dictionary) -> bool: return not s.has("seg"))
	var tail := RegEx.create_from_string("(_-?\\d+)+$")
	for i in all.size():
		var a: Dictionary = all[i]
		var an := String(a.name)
		for j in range(i + 1, all.size()):
			var b: Dictionary = all[j]
			var bn := String(b.name)
			var cut := (a.rect as Rect2).intersection(b.rect)
			if cut.size.x <= SLACK or cut.size.y <= SLACK:
				continue
			if tail.sub(an, "") == tail.sub(bn, "") or _owns(a, bn) or _owns(b, an) or not _meet(a, b):
				continue
			out.append("%s | %s" % ([an, bn] if an < bn else [bn, an]))
	out.sort()
	return out


func _owns(zone: Dictionary, other: String) -> bool:
	for o: String in zone.get("owners", []):
		if other.begins_with(o):
			return true
	return false


## Do the real shapes (a round floor's circle, else the rect) reach into one another?
func _meet(a: Dictionary, b: Dictionary) -> bool:
	if a.has("circle") and b.has("circle"):
		var p: Vector3 = a.circle
		var q: Vector3 = b.circle
		return Vector2(p.x, p.y).distance_to(Vector2(q.x, q.y)) < p.z + q.z - SLACK
	if a.has("circle"):
		return WorldLanes.site_hits_rect(a, b.rect, -SLACK)
	if b.has("circle"):
		return WorldLanes.site_hits_rect(b, a.rect, -SLACK)
	return true
