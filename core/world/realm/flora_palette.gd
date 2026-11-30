extends RefCounted
## EACH REGION'S COLOUR IN ITS PLANTS (Luke, 24 Nov: "the world needs to be colourful and meaningful"). The flora's plants are one
## family of green meshes and one violet flower texture; the colour of a place is a multiplier on the instance colour (the same
## MultiMesh colour the grass tint uses: no new buffers, no per-frame work). Each region id (and, behind it, each biome) names a
## palette per plant group: [base, accent, lo]. The accent comes in as DRIFTS (a low-frequency value noise, 15 m clumps with a 6 m
## fleck on top, thresholded at `lo`), so heather goes violet in a swathe and gorse flares yellow in a stand, never a uniform wash.
## The multipliers stay near the night's value; only the accents reach for saturation.
## Driven by RealmLayout.region_at, never by a point: a region that moves takes its colours with it. The region of a 4 m cell is
## looked up once, lazily (a byte per cell over RealmLayout.BOUNDS). The flora's placement cache is salted by this file
## (flora_cache.gd READS). No class_name: preload by path.

const G_GRASS := 0
const G_FLOWERS := 1
const G_HEATHER := 2
const G_FERN := 3
const G_SHRUB := 4
const G_MOSS := 5
const G_GORSE := 6
const G_GLOW := 7

## The flora's KCODE -> group (absent: no palette).
const CODE_GROUP := {0: G_GRASS, 1: G_GRASS, 2: G_FLOWERS, 3: G_HEATHER, 4: G_FERN, 6: G_MOSS, 9: G_SHRUB, 12: G_GORSE, 11: G_GLOW}

const CELL := 4.0
const FIELD := 15.0
const FLECK := 6.0

## biome -> {group: [base, accent, lo]}; a missing group is left alone (white).
const HEATH_G := {
	# (30 Nov, the tour's TOUR-10: the heath's tufts read as confetti, pale yellow, cyan and violet side by side) each group's accent in its
	# own base's hue family: the grass's clumps pale straw (were a cool silver), the flowers the heather's violet (were white, gold in
	# drifts); the heather's violet swathes and the gorse's yellow stands stay (Luke, 24 Nov: each plant its own colour)
	G_GRASS: [Color(1.1, 1.0, 0.74), Color(1.14, 1.06, 0.86), 0.6],       # ochre grass, pale straw in clumps
	G_HEATHER: [Color(1.12, 0.78, 1.32), Color(1.5, 0.62, 1.2), 0.62],     # violet heather, magenta swathes
	G_FLOWERS: [Color(1.1, 0.9, 1.15), Color(1.3, 0.78, 1.3), 0.7],       # pale violet, the heather's family
	G_GORSE: [Color(1.5, 1.35, 0.5), Color(1.9, 1.6, 0.3), 0.6],
}
const BIOME := {
	"meadow": {G_GRASS: [Color(1.03, 1.0, 0.86), Color(1.12, 1.0, 0.7), 0.66], G_FLOWERS: [Color(1.5, 1.35, 0.9), Color(1.7, 1.2, 0.55), 0.6]},
	"heath": HEATH_G,
	"oldforest": {
		G_GRASS: [Color(0.78, 0.94, 0.8), Color(0.9, 0.9, 0.62), 0.7],
		G_FERN: [Color(1.45, 0.88, 0.5), Color(0.82, 1.0, 0.8), 0.55],      # rust bracken, green flecks
		G_SHRUB: [Color(0.85, 0.95, 0.8), Color(1.6, 0.62, 0.5), 0.74],     # red thorn-berries in clumps
		G_MOSS: [Color(0.8, 1.0, 0.85), Color(0.7, 1.05, 0.95), 0.6],
		G_FLOWERS: [Color(1.2, 0.7, 0.6), Color(1.6, 0.5, 0.5), 0.7],
	},
	"fen": {
		G_GRASS: [Color(0.78, 1.0, 1.0), Color(0.9, 1.05, 0.85), 0.66],      # teal-green
		G_HEATHER: [Color(1.15, 0.72, 1.42), Color(1.4, 0.6, 1.5), 0.55],    # violet heather
		G_MOSS: [Color(0.7, 1.12, 1.12), Color(0.8, 1.2, 0.95), 0.6],
		G_FLOWERS: [Color(0.7, 1.3, 1.9), Color(0.9, 1.6, 1.4), 0.7],
		G_SHRUB: [Color(0.8, 1.0, 1.0), Color(1.0, 0.9, 1.3), 0.7],
	},
	"ruin": {
		G_GRASS: [Color(0.9, 0.96, 0.94), Color(1.05, 1.02, 0.88), 0.66],
		G_FLOWERS: [Color(1.6, 1.55, 1.4), Color(1.9, 1.7, 1.1), 0.7],       # bone and candle
		G_MOSS: [Color(0.85, 1.0, 1.0), Color(0.8, 1.0, 1.15), 0.6],
	},
	"ash": {
		G_GRASS: [Color(1.0, 0.86, 0.7), Color(1.2, 0.8, 0.5), 0.7],
		G_SHRUB: [Color(0.9, 0.8, 0.7), Color(1.5, 0.7, 0.4), 0.76],         # ember-coloured scrub
	},
	"crag": {
		G_GRASS: [Color(1.02, 0.96, 0.8), Color(0.92, 0.98, 1.06), 0.62],
		G_HEATHER: [Color(0.98, 0.86, 1.18), Color(1.2, 0.7, 1.2), 0.66],    # grey-violet
		G_MOSS: [Color(0.9, 1.0, 0.95), Color(0.85, 0.95, 1.1), 0.6],
	},
	"glade": {
		G_GRASS: [Color(0.8, 1.06, 1.02), Color(0.9, 1.1, 0.9), 0.62],       # teal and moon-green
		G_FERN: [Color(0.78, 1.1, 1.0), Color(0.9, 1.15, 0.85), 0.6],
		G_FLOWERS: [Color(1.7, 1.8, 2.0), Color(1.9, 1.5, 1.7), 0.62],       # pale blossom
		G_MOSS: [Color(0.75, 1.1, 1.05), Color(0.7, 1.15, 1.2), 0.6],
	},
}

## region id -> {group: row}: overrides over its biome. A region's flower is its signature (the old rect table's hues, now by id so
## a moved place keeps its flower).
const REGION := {
	"hearth": {G_GRASS: [Color(1.05, 1.0, 0.82), Color(1.12, 0.98, 0.7), 0.7], G_FLOWERS: [Color(1.7, 1.3, 0.8), Color(1.9, 1.1, 0.6), 0.6]},
	"thornwood": {G_FERN: [Color(1.5, 0.84, 0.46), Color(1.3, 0.7, 0.4), 0.5], G_SHRUB: [Color(0.8, 0.9, 0.76), Color(1.7, 0.55, 0.45), 0.7]},
	"henge": {G_SHRUB: [Color(1.1, 0.8, 0.65), Color(1.9, 0.5, 0.4), 0.45], G_FERN: [Color(1.5, 0.8, 0.45), Color(1.4, 0.6, 0.4), 0.45],
		G_FLOWERS: [Color(1.9, 0.45, 0.4), Color(1.9, 0.7, 0.4), 0.6]},
	"moor": {G_GRASS: [Color(1.12, 0.98, 0.66), Color(1.2, 1.05, 0.75), 0.6], G_GORSE: [Color(1.7, 1.5, 0.35), Color(2.0, 1.7, 0.3), 0.5],
		G_HEATHER: [Color(1.1, 0.75, 1.3), Color(1.45, 0.65, 1.2), 0.6], G_FLOWERS: [Color(1.9, 1.75, 0.4), Color(1.9, 1.4, 0.4), 0.6]},
	"crowns": {G_GRASS: [Color(1.08, 0.96, 0.7), Color(0.95, 0.98, 1.05), 0.62], G_GORSE: [Color(1.6, 1.45, 0.4), Color(1.9, 1.65, 0.3), 0.55]},
	"holds": {G_HEATHER: [Color(1.4, 0.62, 1.1), Color(1.55, 0.5, 1.0), 0.6], G_FLOWERS: [Color(1.55, 0.5, 1.05), Color(1.7, 0.6, 1.2), 0.65]},
	"downs": {G_GRASS: [Color(0.94, 1.02, 1.1), Color(1.12, 1.0, 0.72), 0.7], G_FLOWERS: [Color(1.85, 1.9, 2.0), Color(1.7, 1.8, 2.0), 0.7],
		G_HEATHER: [Color(0.98, 0.9, 1.18), Color(1.0, 0.95, 1.15), 0.7]},
	"cairns": {G_GRASS: [Color(0.96, 1.0, 1.06), Color(1.1, 1.0, 0.8), 0.7], G_FLOWERS: [Color(1.9, 1.9, 2.0), Color(1.7, 1.8, 2.0), 0.7]},
	"glade": {G_FLOWERS: [Color(1.7, 1.8, 2.0), Color(1.9, 1.5, 1.7), 0.55]},
	"orchard": {G_GRASS: [Color(0.8, 0.84, 0.74), Color(1.0, 0.9, 0.78), 0.7], G_FLOWERS: [Color(1.85, 1.6, 1.7), Color(1.9, 1.75, 1.6), 0.45],
		G_SHRUB: [Color(1.0, 0.9, 0.85), Color(1.8, 1.55, 1.6), 0.55]},
	"foundry": {G_GRASS: [Color(0.8, 0.66, 0.55), Color(1.3, 0.7, 0.35), 0.74]},
	"rift": {G_GRASS: [Color(0.7, 0.62, 0.55), Color(1.3, 0.65, 0.3), 0.76]},
	"barrows": {G_HEATHER: [Color(1.15, 0.78, 1.35), Color(1.5, 0.6, 1.2), 0.6], G_FLOWERS: [Color(0.7, 1.3, 1.9), Color(1.9, 1.8, 1.4), 0.65]},
	"kingsbarrows": {G_HEATHER: [Color(1.5, 0.62, 1.0), Color(1.6, 0.8, 1.1), 0.55], G_FLOWERS: [Color(1.6, 0.62, 1.0), Color(1.8, 1.0, 1.1), 0.6]},
	"necropolis": {G_FLOWERS: [Color(1.7, 1.7, 1.5), Color(1.9, 1.7, 1.0), 0.6]},
	"ossuary": {G_FLOWERS: [Color(1.8, 1.8, 1.7), Color(1.9, 1.75, 1.0), 0.6], G_GRASS: [Color(0.88, 0.94, 0.92), Color(0.82, 0.9, 1.0), 0.7]},
	"mere": {G_GRASS: [Color(0.72, 1.0, 1.04), Color(0.82, 1.08, 0.9), 0.6], G_MOSS: [Color(0.66, 1.14, 1.16), Color(0.75, 1.2, 1.0), 0.55]},
	"stillwater": {G_GRASS: [Color(0.76, 0.98, 1.02), Color(0.9, 1.05, 0.9), 0.65]},
	"lanternwood": {G_FLOWERS: [Color(0.45, 1.25, 1.65), Color(0.8, 1.5, 1.6), 0.6]},
	"southwood": {G_FLOWERS: [Color(1.75, 1.3, 0.38), Color(1.9, 0.8, 0.4), 0.6], G_FERN: [Color(1.5, 0.86, 0.48), Color(1.3, 0.7, 0.4), 0.5]},
	"fallow": {G_FLOWERS: [Color(1.9, 0.38, 0.45), Color(1.9, 0.9, 0.4), 0.6], G_GRASS: [Color(1.12, 1.0, 0.7), Color(1.2, 0.95, 0.6), 0.6]},
	"reedmere": {G_FLOWERS: [Color(1.9, 1.9, 0.45), Color(1.6, 1.8, 1.0), 0.65], G_GRASS: [Color(0.82, 1.0, 0.92), Color(1.0, 1.05, 0.7), 0.6]},
	"nave": {G_FLOWERS: [Color(0.4, 1.6, 1.35), Color(0.8, 1.7, 1.1), 0.6]},
	"greyfell": {G_FLOWERS: [Color(1.85, 1.9, 2.0), Color(1.7, 1.8, 2.0), 0.7]},
	"arches": {G_FLOWERS: [Color(1.7, 1.5, 0.28), Color(1.9, 1.3, 0.4), 0.6], G_GORSE: [Color(1.65, 1.5, 0.35), Color(1.9, 1.65, 0.3), 0.55]},
	"lastlight": {G_FLOWERS: [Color(1.8, 1.5, 1.0), Color(1.9, 1.3, 0.7), 0.6]},
}

## the bioluminescent caps' hue by biome (the glow itself is the mesh's own emission: this only chooses cyan, violet or green)
const GLOW := {
	"fen": [Color(0.5, 1.5, 0.7), Color(0.4, 1.3, 1.5), 0.55], "oldforest": [Color(0.9, 0.6, 1.7), Color(0.5, 1.2, 1.5), 0.6],
	"glade": [Color(0.4, 1.4, 1.5), Color(0.6, 1.6, 0.9), 0.55], "ruin": [Color(0.5, 0.8, 1.7), Color(0.7, 1.4, 1.2), 0.6],
	"crag": [Color(0.5, 1.2, 1.6), Color(0.9, 0.7, 1.6), 0.6], "heath": [Color(0.8, 0.6, 1.6), Color(0.5, 1.4, 1.2), 0.6],
	"ash": [Color(1.6, 0.8, 0.3), Color(1.5, 1.2, 0.4), 0.6], "meadow": [Color(0.5, 1.4, 1.2), Color(0.9, 0.8, 1.6), 0.6],
}

static var _pals: Array = []                ## palette index -> {group: row}; cell byte 0 = not asked, 1 = none
static var _idx := {}                       ## region id -> palette index
static var _cells := PackedByteArray()
static var _nx := 0
static var _nz := 0


static func _build() -> void:
	var b: Rect2 = RealmLayout.BOUNDS
	_nx = int(ceil(b.size.x / CELL)) + 1
	_nz = int(ceil(b.size.y / CELL)) + 1
	_cells.resize(_nx * _nz)
	_cells.fill(0)
	_pals = [null, null]


static func _palette_of(r: Dictionary) -> int:
	if r.is_empty():
		return 1
	var id := String(r.get("id", ""))
	if _idx.has(id):
		return int(_idx[id])
	var merged: Dictionary = (BIOME.get(String(r.get("biome", "")), {}) as Dictionary).duplicate()
	if GLOW.has(String(r.get("biome", ""))):
		merged[G_GLOW] = GLOW[String(r.get("biome", ""))]
	var over: Dictionary = REGION.get(id, {})
	for g: int in over:
		merged[g] = over[g]
	var k := 1
	if not merged.is_empty() and _pals.size() < 250:
		_pals.append(merged)
		k = _pals.size() - 1
	_idx[id] = k
	return k


static func _vn(x: float, z: float, seed_v: int) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - ix
	var fz := z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	return lerpf(lerpf(_h(ix, iz, seed_v), _h(ix + 1, iz, seed_v), fx), lerpf(_h(ix, iz + 1, seed_v), _h(ix + 1, iz + 1, seed_v), fx), fz)


static func _h(ix: int, iz: int, seed_v: int) -> float:
	var n := (ix * 73856093) ^ (iz * 19349663) ^ (seed_v * 83492791)
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


## The colour multiplier of a plant of KCODE `code` at (x, z): Color.WHITE where the group has no palette.
static func mul(code: int, x: float, z: float) -> Color:
	if not CODE_GROUP.has(code):
		return Color.WHITE
	if _cells.is_empty():
		_build()
	var g: int = CODE_GROUP[code]
	var i := clampi(roundi((x - RealmLayout.BOUNDS.position.x) / CELL), 0, _nx - 1)
	var j := clampi(roundi((z - RealmLayout.BOUNDS.position.y) / CELL), 0, _nz - 1)
	var k := j * _nx + i
	var p := _cells[k]
	if p == 0:
		p = _palette_of(RealmLayout.region_at(RealmLayout.BOUNDS.position.x + float(i) * CELL, RealmLayout.BOUNDS.position.y + float(j) * CELL))
		_cells[k] = p
	if p == 1:
		return Color.WHITE
	var pal: Dictionary = _pals[p]
	if not pal.has(g):
		return Color.WHITE
	var row: Array = pal[g]
	var n := _vn(x / FIELD, z / FIELD, g + 1) * 0.72 + _vn(x / FLECK, z / FLECK, g + 11) * 0.28
	return (row[0] as Color).lerp(row[1] as Color, smoothstep(float(row[2]), float(row[2]) + 0.12, n))
