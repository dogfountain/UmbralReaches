extends RefCounted
## The world map's landmarks, inked when seen. The map's baked ink shows a landmark only inside a country the wanderer has found
## (the fog); out in the charcoal-sketched ground (core/story/map_sketch.gd) a landmark the sketch has reached is drawn here, live,
## in ink: a small cream medallion with its mark, and its name (the label placer lays the names out with the region names:
## ui/world_map_labels.gd reads `ITEMS`, so a name never sits over another or a pin). Also holds the sketch's texture for the fog
## shader. Static; load by path (no class_name). Cost: a loop over two dozen landmarks while the map is open and a 23 KB texture
## update when it opens; nothing at all otherwise.

const LoreDB := preload("res://core/world/realm/lore_db.gd")
const Sketch := preload("res://core/story/map_sketch.gd")
const INK := Color(0.19, 0.12, 0.075)
const CREAM := Color(0.96, 0.92, 0.78, 0.9)
const SEEN := 0.8                                      ## the sketch must reach this at the landmark's place

## id, name, world xz, mark, and the country it stands for ("" none): such a landmark goes by that country's own name, and gives
## the name up to it once the country is found (nine places were lettered twice, one oak under two names).
const LIST := [
	["lm_keg", "The Kindled Keg", Vector2(18.0, 30.0), "house", ""],
	["lm_chapel", "", RealmLayout.CHAPEL_C, "ruin", "chapel"],
	["lm_henge", "", RealmLayout.HENGE_C, "ring", "henge"],
	["lm_spire", "The Spire", RealmLayout.SPIRE_C, "tower", ""],
	["lm_well", "", RealmLayout.WELL_C, "ring", "well"],
	["lm_oak", "", RealmLayout.OAK_C, "tree", "oak"],
	["lm_furnace", "The Furnace", Vector2(196.5, -183.0), "house", ""],
	["lm_field", "", Vector2(-49.0, 183.0), "crosses", "necropolis"],
	["lm_quarry", "", RealmLayout.QUARRY_C, "terrace", "quarry"],
	["lm_plinth", "", Vector2(-306.0, -172.5), "ruin", "plinth"],
	["lm_siege", "", Vector2(-309.0, 205.5), "ring", "siege"],
	["lm_pans", "", Vector2(341.0, 194.5), "terrace", "saltpans"],
	["lm_derrick", "The Derricks", Vector2(332.0, 254.5), "tower", ""],
	["lm_cells", "", Vector2(317.0, -218.5), "terrace", "anchorholds"],
	["lm_keep", "", Vector2(0.0, -104.0) + Endgame.O2, "tower", "summit"],
	["lm_reedholm", "Reedholm", Vector2(-469.0, 415.5), "house", ""],
	["lm_fallowmere", "", Vector2(-233.0, 429.5), "house", "fallow"],
	["lm_lastlight", "", Vector2(483.75, 64.75), "house", "lastlight"],
	["lm_broken_keep", "The Broken Keep", RealmReaches.KEEP_C, "tower", ""],
	["lm_arches", "", Vector2(0.0, RealmReaches.ARCH_Z), "arch", "arches"],
	["lm_nave", "", RealmReaches.NAVE_C, "ruin", "nave"],
	["lm_cairn_tower", "The Cairn Tower", Vector2(490.5, 469.5), "tower", ""],
	["lm_fallmtn", "", LandmarkSites.SUMMIT, "peak", "fallmtn"],
	["lm_drowned_tower", "", LandmarkSites.ISLE, "tower", "drowned_tower"],
	["lm_moonbridge", "", LandmarkSites.ARCH_C, "arch", "moonbridge"],
]

static var _tex: ImageTexture


## The landmarks the sketch has reached: [id, name, at, mark].
static func seen() -> Array:
	var out := []
	for l: Array in LIST:
		var at: Vector2 = l[2]
		if Sketch.at(at.x, at.y) >= SEEN:
			out.append(l)
	return out


## The landmarks to letter: the ones reached, but for those whose country is found (`countries`: its name is on the sheet already).
static func seen_ids(countries: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for l: Array in seen():
		if not countries.has(String(l[4])):
			out.append(String(l[0]))
	return out


static func name_of(l: Array) -> String:
	return String(l[1]) if String(l[4]) == "" else LoreDB.place_name(String(l[4]))


## Hand the fog shader the sketch grid (a one-channel texture on the fog grid), called when the map opens.
static func attach(mat: ShaderMaterial) -> void:
	Sketch.ensure()
	var img := Image.create_from_data(Sketch.W, Sketch.H, false, Image.FORMAT_R8, Sketch.cells)
	if _tex == null:
		_tex = ImageTexture.create_from_image(img)
	else:
		_tex.update(img)
	mat.set_shader_parameter("sketch_tex", _tex)


## Draw the inked marks of the seen landmarks that the baked ink does not show (outside the found countries).
## `to_screen` maps world xz to the screen, `fog` is the map's own found-country grid (bytes, the sketch's grid), `view` the visible rect.
static func paint(c: Control, to_screen: Callable, view: Rect2, fog: PackedByteArray) -> void:
	for l: Array in seen():
		var at: Vector2 = l[2]
		var k := clampi(int((at.y - Sketch.ORIGIN.y) / Sketch.CELL), 0, Sketch.H - 1) * Sketch.W + clampi(int((at.x - Sketch.ORIGIN.x) / Sketch.CELL), 0, Sketch.W - 1)
		if k < fog.size() and fog[k] >= 128:
			continue                                   # a found country: the baked ink already shows it
		var p: Vector2 = to_screen.call(at)
		if not view.has_point(p):
			continue
		_mark(c, String(l[3]), p)


static func _mark(c: Control, kind: String, p: Vector2) -> void:
	c.draw_circle(p, 12.0, CREAM)
	c.draw_arc(p, 12.0, 0.0, TAU, 24, Color(INK, 0.7), 1.2, true)
	match kind:
		"house":
			c.draw_rect(Rect2(p + Vector2(-5.0, -2.0), Vector2(10.0, 7.0)), Color(INK, 0.9), false, 1.6)
			c.draw_polyline(PackedVector2Array([p + Vector2(-6.5, -2.0), p + Vector2(0.0, -7.0), p + Vector2(6.5, -2.0)]), INK, 1.6, true)
		"ruin":
			c.draw_polyline(PackedVector2Array([p + Vector2(-6.0, 6.0), p + Vector2(-6.0, -4.0), p + Vector2(-2.0, -7.0), p + Vector2(-1.0, 0.0)]), INK, 1.6, true)
			c.draw_line(p + Vector2(3.0, 6.0), p + Vector2(3.0, -3.0), INK, 1.6, true)
			c.draw_line(p + Vector2(-8.0, 6.0), p + Vector2(8.0, 6.0), INK, 1.6, true)
		"ring":
			c.draw_arc(p, 6.0, 0.0, TAU, 16, INK, 1.6, true)
			c.draw_circle(p, 1.8, INK)
		"tower":
			c.draw_rect(Rect2(p + Vector2(-3.0, -7.0), Vector2(6.0, 14.0)), Color(INK, 0.9), false, 1.6)
			c.draw_line(p + Vector2(-5.0, -7.0), p + Vector2(5.0, -7.0), INK, 2.0, true)
		"tree":
			c.draw_circle(p + Vector2(0.0, -2.0), 5.5, Color(0.40, 0.50, 0.26, 0.85))
			c.draw_arc(p + Vector2(0.0, -2.0), 5.5, 0.0, TAU, 14, INK, 1.4, true)
			c.draw_line(p + Vector2(0.0, 3.0), p + Vector2(0.0, 8.0), INK, 2.2, true)
		"crosses":
			for dx: float in [-5.0, 0.0, 5.0]:
				c.draw_line(p + Vector2(dx, -5.0), p + Vector2(dx, 3.0), INK, 1.4, true)
				c.draw_line(p + Vector2(dx - 2.0, -2.0), p + Vector2(dx + 2.0, -2.0), INK, 1.4, true)
		"peak":
			c.draw_polyline(PackedVector2Array([p + Vector2(-8.0, 6.0), p + Vector2(-1.0, -7.0), p + Vector2(8.0, 6.0)]), INK, 1.6, true)
			c.draw_line(p + Vector2(-1.0, -4.0), p + Vector2(-1.0, 6.0), INK, 1.2, true)
		"arch":
			c.draw_arc(p + Vector2(0.0, 5.0), 8.0, PI, TAU, 14, INK, 1.6, true)
			c.draw_arc(p + Vector2(0.0, 5.0), 5.0, PI, TAU, 12, INK, 1.4, true)
		"terrace":
			for k in 3:
				c.draw_arc(p + Vector2(0.0, 5.0), 4.0 + 3.0 * float(k), PI * 1.1, PI * 1.9, 8, INK, 1.4, true)
