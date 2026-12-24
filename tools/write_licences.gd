extends SceneTree
## The licence texts an app of this game has to carry, as one text file: Godot's own and those of the libraries inside it (from the
## engine itself), the two fonts' (ui/fonts/OFL*.txt), and the free works named in assets/provenance.csv.
##   godot --headless --path . --script res://tools/write_licences.gd -- --out=<file>


func _init() -> void:
	var to := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			to = a.trim_prefix("--out=")
	var t := PackedStringArray(["UMBRAL REACHES", "", "Made with Godot Engine (https://godotengine.org).", "", "--- Godot Engine ---", "", Engine.get_license_text()])
	t.append_array(["", "--- Libraries inside Godot Engine ---", ""])
	for c: Dictionary in Engine.get_copyright_info():
		t.append("* %s" % c.name)
		for p: Dictionary in c.parts:
			for who: String in p.copyright:
				t.append("    (c) %s" % who)
			t.append("    Licence: %s" % p.license)
	var texts := Engine.get_license_info()
	for id: String in texts:
		t.append_array(["", "--- Licence text: %s ---" % id, "", String(texts[id])])
	for f in ["OFL.txt", "OFL_EBGaramond.txt"]:
		t.append_array(["", "--- Font: ui/fonts/%s ---" % f, "", FileAccess.get_file_as_string("res://ui/fonts/" + f)])
	t.append_array(["", "--- Free works (CC0) ---", ""])
	var csv := FileAccess.open("res://assets/provenance.csv", FileAccess.READ)
	while csv != null and not csv.eof_reached():
		var row := csv.get_csv_line()
		if row.size() >= 3 and row[2].begins_with("CC0") and not t.has("* " + row[1]):
			t.append("* " + row[1])
	var out := FileAccess.open(to, FileAccess.WRITE) if to != "" else null
	if out == null:
		printerr("LICENCES: give --out=<file>")
		quit(1)
		return
	out.store_string("\n".join(t) + "\n")
	out.close()
	print("LICENCES %d lines -> %s" % [t.size(), to])
	quit()
