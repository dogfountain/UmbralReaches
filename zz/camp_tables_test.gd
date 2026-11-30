extends Node
## The wonders' camp keep-outs (wonder_kit.gd CAMP_TABLES) name every camp table there is. The list replaced a DirAccess scan
## of res://core/enemy that found nothing in a packed build (its scripts are listed as .gdc / .gd.remap there), so a new
## realm_camps*.gd must be added to it by hand: this test is what catches a missing one (30 Nov, the assets audit).
##   godot --headless --path . res://zz/camp_tables_test.tscn

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")


func _ready() -> void:
	var bad := 0
	var listed: Array = WK.CAMP_TABLES
	for fn: String in DirAccess.get_files_at("res://core/enemy"):
		var f := fn.trim_suffix(".remap").trim_suffix(".gdc").trim_suffix(".gd")
		if f.begins_with("realm_camps") and not fn.ends_with(".uid"):
			var path := "res://core/enemy/%s.gd" % f
			if not listed.has(path):
				print("FAIL camp table %s is not in WK.CAMP_TABLES" % path)
				bad += 1
	# (a table may fill a static at Realm build instead, as realm_camps_explore.gd does: protect() reads constants only, so only the
	# total is required, as in the editor)
	var camps := 0
	for path: String in listed:
		var s := load(path) as GDScript
		if s == null:
			print("FAIL WK.CAMP_TABLES names %s, which does not load" % path)
			bad += 1
			continue
		var n := 0
		for v: Variant in s.get_script_constant_map().values():
			if v is Array:
				for e: Variant in (v as Array):
					if e is Dictionary and (e as Dictionary).has("at"):
						n += 1
		print("camp table %s: %d constant camps" % [path.get_file(), n])
		camps += n
	if camps == 0:
		print("FAIL the camp tables hold no camp with an \"at\": protect() would keep nothing out")
		bad += 1
	print("CAMP TABLES %s (%d listed, %d camps)" % ["PASS" if bad == 0 else "FAIL", listed.size(), camps])
	get_tree().quit(1 if bad > 0 else 0)
