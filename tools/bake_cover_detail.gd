extends SceneTree
## Bakes the weather cover's close-up detail (core/weather/cover_detail.png: a 5-slice texture array, 256 x 256 a slice) from CC0
## photoscans (ambientCG, CC0 1.0; the sources stay out of the repo):
##   godot --headless --path . -s tools/bake_cover_detail.gd -- --src=<folder holding Snow015/ Ice003/ Ground109/ Ground054/ Lava004/>
## Slices: 0 snow (Snow015), 1 ice (Ice003), 2 mud (Ground109), 3 sand and dust (Ground054), 4 scorch and embers (Lava004).
## Channels: r, g the GL normal's x and y; b the albedo's detail (luminance around 0.5: the colour stays the game's own palette, set in
## surface_cover.gdshaderinc), for scorch the emission mask; a roughness. Read by surface_cover.gdshaderinc near the camera only.

const N := 256
const SETS := [["Snow015", false], ["Ice003", false], ["Ground109", false], ["Ground054", false], ["Lava004", true]]


func _init() -> void:
	var src := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="):
			src = a.trim_prefix("--src=")
	var out := Image.create(N, N * SETS.size(), false, Image.FORMAT_RGBA8)
	for k in SETS.size():
		var name: String = SETS[k][0]
		var lava: bool = SETS[k][1]
		var col := _load(src, name, "Color")
		var nrm := _load(src, name, "NormalGL")
		var rgh := _load(src, name, "Roughness")
		var emi := _load(src, name, "Emission") if lava else null
		if col == null or nrm == null or rgh == null:
			push_error("bake_cover_detail: %s missing under %s" % [name, src])
			quit(1)
			return
		# the detail as luminance around its own mean, stretched to use the range
		var mean := 0.0
		var lo := 1.0
		var hi := 0.0
		for y in N:
			for x in N:
				var l := col.get_pixel(x, y).get_luminance()
				mean += l
				lo = minf(lo, l)
				hi = maxf(hi, l)
		mean /= float(N * N)
		var span := maxf(maxf(hi - mean, mean - lo), 0.02)
		for y in N:
			for x in N:
				var n := nrm.get_pixel(x, y)
				var d := 0.5 + 0.5 * (col.get_pixel(x, y).get_luminance() - mean) / span
				if lava and emi != null:
					d = emi.get_pixel(x, y).get_luminance()
				out.set_pixel(x, y + k * N, Color(n.r, n.g, clampf(d, 0.0, 1.0), rgh.get_pixel(x, y).r))
		print("BAKE %s mean %.3f span %.3f" % [name, mean, span])
	var path := ProjectSettings.globalize_path("res://core/weather/cover_detail.png")
	out.save_png(path)
	print("BAKE wrote ", path)
	quit()


func _load(src: String, name: String, map: String) -> Image:
	var p := src.path_join(name).path_join("%s_2K-JPG_%s.jpg" % [name, map])
	if not FileAccess.file_exists(p):
		return null
	var img := Image.load_from_file(p)
	if img == null:
		return null
	img.convert(Image.FORMAT_RGBA8)
	img.resize(N, N, Image.INTERPOLATE_LANCZOS)
	return img
