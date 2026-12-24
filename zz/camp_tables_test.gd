extends Node
## The wonders keep off every hostile camp: WK.camps() (wonder_kit.gd, read by protect()) holds the whole of EnemySpawner.REALM_CAMPS,
## and every constant camp of a core/enemy/realm_camps*.gd table is in it, so a new table left out of the spawner's fails here. (The
## list named two of the tables until 23 Dec and left the valley's own 69 packs without a keep-out: 23 stood where a set piece could.)
##   godot --headless --path . res://zz/camp_tables_test.tscn

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")


func _ready() -> void:
	var bad := 0
	var held := {}
	for q: Vector2 in WK.camps():
		held[q] = true
	WK.protect()
	for c: Dictionary in EnemySpawner.REALM_CAMPS:
		var at: Vector3 = c.at
		if not held.has(Vector2(at.x, at.z)) or not WK.site_hit(Rect2(at.x - 1.0, at.z - 1.0, 2.0, 2.0), 0.0):
			print("FAIL the pack at (%.1f, %.1f) has no keep-out" % [at.x, at.z])
			bad += 1
	for fn: String in DirAccess.get_files_at("res://core/enemy"):
		var f := fn.trim_suffix(".remap").trim_suffix(".gdc").trim_suffix(".gd")
		if not f.begins_with("realm_camps") or fn.ends_with(".uid"):
			continue
		for v: Variant in (load("res://core/enemy/%s.gd" % f) as GDScript).get_script_constant_map().values():
			if not (v is Array):
				continue
			for e: Variant in (v as Array):
				if e is Dictionary and (e as Dictionary).has("at") and not held.has(Vector2(e.at.x, e.at.z)):
					print("FAIL %s.gd holds a camp at %s that WK.camps() does not" % [f, e.at])
					bad += 1
	if held.size() < 60:
		print("FAIL only %d camps found" % held.size())
		bad += 1
	print("CAMP TABLES %s (%d camps)" % ["PASS" if bad == 0 else "FAIL", held.size()])
	get_tree().quit(1 if bad > 0 else 0)
