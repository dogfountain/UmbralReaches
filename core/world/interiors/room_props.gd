extends RefCounted
## The props a room can be dressed with (no class_name: preload by path). A LOGICAL name ("bed", "pot") maps to the glbs that
## can stand for it, best first: the first one that exists in art/models/props wins (`vary`: any of them), so a prop the Blender pass has not made yet
## (prop_bed_straw.glb, prop_pot_hearth.glb ...) is a quiet gap today and fills in the day its file lands, with no code change.
## Only Blender-made models are listed (Luke: never code-built boxes). Every name that had no file is remembered in `missing`
## (docs/world_aaa/interiors.md lists them for the Blender queue).
##
## An entry: files (candidates; `vary`: they are equals, one is drawn), part (only that part of the model, "" = all), also (more
## files at the same transform), col (collider height, 0 none: things a foot moves or steps over), top (surface height things can stand on), dy (lift), mount (hangs on a wall at that height),
## plus (its model's front is +z, the back plate at the origin: lamps and hangings), light (a warm light at that height over
## the origin: {e, r, y}), hang (hung from the ceiling, that far below it), xs (its x stretch), cloth/paint (takes jewel tints).

const StoneProps := preload("res://core/world/realm/lore/stone_props.gd")
const DIR := "res://art/models/props/"

static var missing: Dictionary = {}        ## logical name -> candidate files, for every prop that was wanted and had no model
static var _tints: Dictionary = {}

const CAT := {
	# --- made today ---
	"bed": {"files": ["prop_bed_straw.glb", "camp_bedroll.glb"], "col": 0.5, "cloth": true},
	"table": {"files": ["tavern_table.glb"], "col": 0.8, "top": 0.8, "paint": true, "candles": true},
	"table_small": {"files": ["tavern_table.glb"], "xs": 0.75, "col": 0.8, "top": 0.8, "paint": true, "candles": true},
	"chair": {"files": ["tavern_chair.glb"], "col": 0.47, "paint": true},
	"chair_tipped": {"files": ["tavern_chair.glb"], "tipped": true, "paint": true},
	"bench": {"files": ["bench.glb"], "col": 0.47, "paint": true},
	"shelf": {"files": ["bar_shelf.glb", "bar_shelf_b.glb"], "vary": true, "mount": 0.0, "paint": true},
	"barrel": {"files": ["barrel.glb"], "col": 0.85, "top": 0.85},
	"barrel_tipped": {"files": ["barrel_tipped.glb"], "col": 0.6},
	"crate": {"files": ["crate.glb"], "col": 0.68, "top": 0.68, "paint": true},
	"crate_broken": {"files": ["crate_broken.glb"]},
	"sack": {"files": ["sack.glb"], "col": 0.5, "cloth": true},
	"sack_open": {"files": ["sack_open.glb"], "cloth": true},
	"firewood": {"files": ["firewood.glb"], "col": 0.6},
	"tub": {"files": ["trough.glb"], "col": 0.46},
	"rack": {"files": ["camp_rack.glb"], "cloth": true, "col": 1.0},
	"hanging": {"files": ["banner_cloth.glb"], "mount": 2.1, "plus": true, "cloth": true},      # (a cloth nailed up over the furniture: the camps' hide frame hung there with its legs in the air)
	"lectern": {"files": ["lore_lectern.glb"], "also": ["lore_lectern_book.glb"], "col": 1.2, "cloth": true},
	"book": {"files": ["lore_lectern_book.glb"], "dy": -1.09, "cloth": true},
	"chandelier": {"files": ["chandelier.glb"], "hang": 0.9, "light": {"e": 1.3, "r": 6.5, "y": 0.0}},
	"lamp": {"files": ["lamp_hang.glb"], "mount": 1.7, "plus": true, "light": {"e": 0.62, "r": 4.4, "y": -0.2}},
	"niche_lamp": {"files": ["lamp_niche.glb"], "mount": 1.05, "plus": true, "light": {"e": 0.55, "r": 3.8, "y": 0.35}},
	"pews": {"files": ["sig_pews.glb"], "paint": true},
	"bier": {"files": ["lore_plinth_block.glb"], "col": 1.0, "top": 1.0},
	"saint": {"files": ["lore_saint_0.glb", "lore_saint_1.glb", "lore_saint_2.glb", "lore_saint_3.glb"], "vary": true, "col": 1.5},
	"tablet": {"files": ["lore_tablet_leaning.glb"]},
	"rubble": {"files": ["lore_rubble_c_p.glb", "lore_rubble_a_p.glb", "lore_rubble_b_p.glb"], "vary": true},
	"anvil": {"files": ["works_smithy.glb"], "part": "Anvil", "col": 0.8},
	"forge": {"files": ["works_smithy.glb"], "part": "Hearth", "col": 1.4},
	# --- wanted, not made yet (the Blender queue): each falls back to something near, or to nothing ---
	"chest": {"files": ["prop_chest.glb", "crate.glb"], "col": 0.6, "top": 0.6, "paint": true},
	"stool": {"files": ["prop_stool.glb"], "paint": true},
	"cradle": {"files": ["prop_cradle.glb"], "col": 0.5, "cloth": true},
	"pot": {"files": ["prop_pot_hearth.glb"]},
	"crocks": {"files": ["prop_crock_set.glb"]},
	"herbs": {"files": ["prop_herb_bundle.glb"], "mount": 1.9, "plus": true},
	"rug": {"files": ["prop_rug_round.glb"], "cloth": true, "flat": true},
	"rug_long": {"files": ["prop_rug_long.glb"], "cloth": true, "flat": true},
	"candle": {"files": ["prop_candlestick.glb"], "light": {"e": 0.5, "r": 3.4, "y": 0.2}},
	"toy": {"files": ["prop_toy_horse.glb"]},
	"letter": {"files": ["prop_letter.glb"], "cloth": true},
	"shelf_books": {"files": ["prop_bookshelf.glb"], "col": 1.9, "paint": true},
	"loom": {"files": ["prop_loom.glb"], "col": 1.5, "cloth": true},
	"wheel": {"files": ["prop_spinning_wheel.glb"], "col": 0.9},
	"bucket": {"files": ["prop_bucket.glb"]},
	"cupboard": {"files": ["prop_cupboard.glb"], "col": 1.7, "paint": true},
	"cauldron": {"files": ["prop_cauldron.glb"]},
	"sarcophagus": {"files": ["prop_sarcophagus.glb", "lore_plinth_block.glb"], "col": 1.0, "top": 1.0},
	"urn": {"files": ["prop_urn.glb"]},
	"censer": {"files": ["prop_censer.glb"]},
	"altar_cloth": {"files": ["prop_altar_cloth.glb"], "cloth": true, "flat": true},
	"cobweb": {"files": ["prop_cobweb.glb"], "mount": 1.8, "plus": true},
}


## The catalogue entry for a logical name with its model chosen ("file" key), or {} when no candidate exists (remembered in `missing`).
static func resolve(key: String, pick := 0) -> Dictionary:
	if not CAT.has(key):
		return {}
	var e: Dictionary = (CAT[key] as Dictionary).duplicate()
	var avail: Array = []
	for f: String in e.files:
		if ResourceLoader.exists(DIR + f):
			avail.append(f)
	if avail.is_empty():
		missing[key] = e.files
		return {}
	e["file"] = avail[pick % avail.size()] if e.get("vary", false) else avail[0]
	e["key"] = key
	return e


## The parts of an entry: [{set, mesh, name}] from its file (only `part` when given) and its `also` files.
static func parts(e: Dictionary) -> Array:
	var out: Array = []
	var files: Array = [e.file]
	files.append_array(e.get("also", []))
	for f: String in files:
		if not ResourceLoader.exists(DIR + f):
			continue
		for p: Dictionary in (StoneProps.info(f).parts as Array):
			if String(e.get("part", "")) != "" and String(p.name) != String(e.part):
				continue
			out.append(p)
	return out


## The box of an entry (every part): size and corner.
static func aabb(e: Dictionary) -> AABB:
	var box := AABB()
	var first := true
	for p: Dictionary in parts(e):
		var a := (p.mesh as Mesh).get_aabb()
		box = a if first else box.merge(a)
		first = false
	box.position.x *= float(e.get("xs", 1.0))
	box.size.x *= float(e.get("xs", 1.0))
	return box


## `mesh` with every vertex colour multiplied by `c` (a jewel-toned cloth, painted wood): the material reads vertex colour as albedo,
## so a tint is data in the mesh and a whole room still merges into one draw per material set. Cached.
static func tinted(mesh: Mesh, c: Color) -> Mesh:
	if c == Color.WHITE or not (mesh is ArrayMesh):
		return mesh
	var key := "%d|%s" % [mesh.get_instance_id(), c.to_html(false)]
	if _tints.has(key):
		return _tints[key]
	var src := mesh as ArrayMesh
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols := PackedColorArray()
		if arr[Mesh.ARRAY_COLOR] is PackedColorArray:
			cols = arr[Mesh.ARRAY_COLOR]
		if cols.size() != vs.size():
			cols = PackedColorArray()
			cols.resize(vs.size())
			cols.fill(Color.WHITE)
		for i in cols.size():
			var o := cols[i]
			cols[i] = Color(o.r * c.r, o.g * c.g, o.b * c.b, o.a)
		arr[Mesh.ARRAY_COLOR] = cols
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arr)
	_tints[key] = out
	return out


static func release() -> void:
	_tints.clear()
