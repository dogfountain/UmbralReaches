class_name LandmarkSites
extends RefCounted
## THE THREE SIGNATURE LANDMARKS' PLACES (Luke, 24 Nov: "add things like a mountain with waterfall, make the game
## actually triple a"; docs/world_aaa/landmarks.md): where each stands in the SPREAD Realm, the land it needs, the region
## and slot rows that make the map, compass and flora know it, and the sightlines kept open to it. Everything in
## real (spread) coordinates. The builders (falling_mountain.gd, drowned_tower.gd, moonbridge.gd) read their anchors
## from here, and the Blender pass reads the LOCAL frames in each builder's header.
##
## Wiring the lead owns (realm_layout.gd is not edited by this module):
##   RealmLayout.REGIONS  += LandmarkSites.REGIONS          RealmLayout.SLOTS += LandmarkSites.SLOTS (three new keys)
##   RealmLayout.RIVER.pts: replace the first point (-318, -100.5) by LandmarkSites.RIVER_HEAD
##   RealmLayout._land(): kind 3 (the final shape) only: v = LandmarkSites.landmark_shape(x, z, v), after the frames' blend
##   RealmWonders.LIST += falling_mountain.gd, drowned_tower.gd, moonbridge.gd (after upward_falls.gd): build(root) each
##   Tiers.REGION_BASE falls back to REGIONS' "tier": nothing to add. LoreDB takes landmark_texts.gd (done in lore_db.gd).
## Moved from landmarks.md (checked against master's regions, slots, paths and WorldLanes sites):
##   the mountain 35 m west of (-330, -200), so its skirt clears the Empty Plinth's feet (-321, -172.5);
##   the river's head routed round the Greyfell's Broken Keep and its west bailey camp (RealmReaches rows are not spread
##   yet: they land far west of here once they are, but the head keeps 20 m off their old figures);
##   the Moonbridge from (0, 470), which in the spread Realm is the Long Arches' valley bed and arches_way (old z 322 is
##   466 spread), to (0, 326) on the downs' south crest, at the scarp's lip, in sight of the Waiting Field, the Oak and the Well.

const Flora := preload("res://core/world/realm/realm_flora.gd")

# --- the Falling Mountain --------------------------------------------------------------------------------
const SUMMIT := Vector2(-372.0, -214.0)       ## the peak
const SUMMIT_ADD := 56.0                      ## metres it adds to the land under it (the Crowns' corner is high already)
const MOUNTAIN_R := 64.0                      ## its skirt
const POOL_C := Vector2(-350.0, -152.0)       ## the plunge pool's middle (the model's origin, at the water line)
const POOL_R := 13.0
const POOL_Y := 0.6                           ## its surface: the river's head level (RealmLayout.RIVER_L0)
const POOL_BED := -1.4
const CLIFF_END_BACK := 34.0                  ## the cliff mass's near end lies this far behind the pool's middle, along fall_dir()
## (was 20: the land's ridge then stood 25-40 m high at 16-20 m behind the pool, in front of the model's faces (z -12.4 .. -24.6) and
## over the water curtains, so the fall showed only at its foot (stills, 29 Nov). At 34 the land is under the model's faces everywhere.)
const CLIFF_ADD := 40.0
const CAVE_AT := Vector2(-366.1, -176.1)      ## the lookout cave's middle (falling_mountain.gd's CAVE_* in the fall's frame, as built)
## The river's first points, pool to the old river: the pool's outlet at its south rim, then round the keep's west
## and the camp's south (the Greyfell's west bailey camp stands at about (-337, -101) before the Reaches spread).
const RIVER_HEAD := [Vector2(-352.0, -139.0), Vector2(-356.0, -124.0), Vector2(-352.0, -107.0), Vector2(-338.0, -91.0), Vector2(-326.0, -86.0)]

# --- the Drowned Tower -----------------------------------------------------------------------------------
const ISLE := Vector2(322.0, -2.0)            ## the island's middle, in Stillwater's lake (LAKE_C (309,-10.5), semi-axes 45 x 60)
const ISLE_TOP := 2.4                         ## its flat top (the lake is at -0.9): the tower model's origin
const ISLE_R := 9.0
const CAUSEWAY_FROM := Vector2(318.0, 44.0)   ## where the stepping stones leave the south shore

# --- the Moonbridge --------------------------------------------------------------------------------------
const ARCH_C := Vector2(0.0, 326.0)           ## the arch's middle (its model's origin, at the ground)
const ARCH_R := 52.0                          ## the crest the downs rise to under it

const REGIONS := [
	{"id": "fallmtn", "name": "The Falling Mountain", "c": Vector2(-350.0, -176.0), "r": 40.0, "name_r": 30.0, "biome": "crag", "tier": 2,
		"purpose": "a signature landmark (docs/world_aaa/landmarks.md): a peak at the Crowns' west end, the Sorrow born from a two-stage fall into a plunge pool; a ledge path behind the water to a lookout cave with a shrine and a chest; a hermit's camp on the pool's bank",
		"lore": "The Sorrow does not rise from a spring. It falls from a cleft the mountain keeps, grey with ash, and the pool at its foot has never been still."},
	{"id": "drowned_tower", "name": "The Drowned Tower", "c": ISLE, "r": 24.0, "biome": "fen", "tier": 2,
		"purpose": "a signature landmark: a leaning tower on a rock island in Stillwater, one window lit at night; a causeway of stepping stones, a spiral stair, a lit room with a find and a page",
		"lore": "The lamplighters' first watch. When the lake rose, its keeper stayed. Someone still trims the lamp."},
	{"id": "moonbridge", "name": "The Moonbridge", "c": ARCH_C, "r": 36.0, "biome": "heath", "tier": 2,
		"purpose": "a signature landmark: a natural rock arch on the downs' south crest, moonlight through it onto a ring of standing stones; a stair up its back and a walk along its crest to a find and a view",
		"lore": "The wind cut it, the shepherds say, and the moon keeps the key. On the right night the stones remember what they were for."},
]

const SLOTS := {
	"fallmtn": [
		{"kind": "poi", "at": POOL_C, "note": "the plunge pool: the fall, the hermit's camp on its west bank, the ledge path's foot"},
		# (30 Nov, the assets audit: the slot was (-358, -190) after the cave moved to the model, 15 m off it; the cave's middle as
		# built is fall_xf() * (-11.5, 33, -26.6) = (-366.1, -176.1))
		{"kind": "poi", "at": CAVE_AT, "note": "the lookout cave behind the fall (shrine, chest), 33 m up"}],
	"drowned_tower": [
		{"kind": "poi_wet", "at": ISLE, "note": "the Drowned Tower on its island: the door, the spiral stair, the lit room"}],
	"moonbridge": [
		{"kind": "poi", "at": ARCH_C, "note": "the Moonbridge's foot: the ring of standing stones under the arch, the stair up its back"}],
}

## Viewpoints a landmark must be seen from: [from, to, count, landmark id]. A few small clearings along each line (tree_clear),
## not a cut avenue: the flora thins along it and the silhouette shows between the trunks.
const SIGHT := [
	[Vector2(-307.5, 82.5), Vector2(-350.0, -152.0), 6, "fall"],      # Weirford -> the fall
	[Vector2(-330.0, -30.0), Vector2(-350.0, -152.0), 4, "fall"],     # the Sorrow's banks -> the fall
	[Vector2(363.0, -7.5), Vector2(322.0, -2.0), 3, "tower"],          # the Spire -> the tower
	[Vector2(318.0, 121.5), Vector2(322.0, -2.0), 5, "tower"],         # Saltmarket -> the tower
	[Vector2(196.0, 70.0), Vector2(322.0, -2.0), 4, "tower"],          # the east road's gate -> the tower
	[Vector2(-37.0, 203.5), Vector2(0.0, 326.0), 5, "arch"],          # the Waiting Field's mausoleum -> the arch
	[Vector2(-107.0, 265.0), Vector2(0.0, 326.0), 4, "arch"],         # the Oak -> the arch
	[Vector2(108.0, 289.5), Vector2(0.0, 326.0), 4, "arch"],          # the Well -> the arch
]


# --- the local frames (the Blender pass and the builders agree on these) -------------------------------------

## The fall's direction on the ground: from the pool's middle to the cliff (the model's local -Z).
static func fall_dir() -> Vector2:
	return Vector2(-0.18, -0.98).normalized()


## The fall model's frame: origin at the pool's middle on the water line, local -Z toward the cliff.
static func fall_xf() -> Transform3D:
	var d := fall_dir()
	return Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Vector3(POOL_C.x, POOL_Y, POOL_C.y))


# --- the land --------------------------------------------------------------------------------------------

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## The land the landmarks add, AFTER RealmLayout's stretched land (kind 3, the final shape), in real coordinates:
## `h` is what the land says at (x, z), the result what it should. Each shape is local (zero beyond its reach), so the
## frames the layout already keeps are untouched and nothing here costs outside its disc.
##   the mountain  a steep cone at the summit and a long cliff mass running from it to behind the fall's head (a plateau
##                 CLIFF_ADD high that drops over 12 m on the pool's side, inside the model: its own cliff faces stand in front)
##   the pool      a round bowl to POOL_BED, its rim easing up over 5 m (only ever lowers: the river's outlet stays open)
##   the isle      a rock island lifted to ISLE_TOP in the lake, its slope reaching the lake bed over 8 m
##   the crest     the downs lifted into a broad crest under the arch
static func landmark_shape(x: float, z: float, h: float) -> float:
	var p := Vector2(x, z)
	var ds := p.distance_to(SUMMIT)
	var dp := p.distance_to(POOL_C)
	if ds < MOUNTAIN_R + 40.0 or dp < 90.0:
		var end := POOL_C + fall_dir() * CLIFF_END_BACK
		var cone := pow(maxf(0.0, 1.0 - ds / MOUNTAIN_R), 1.7) * SUMMIT_ADD
		var ridge := (1.0 - smoothstep(4.0, 16.0, _seg_dist(p, end, SUMMIT))) * CLIFF_ADD
		ridge *= 1.0 - smoothstep(MOUNTAIN_R * 0.7, MOUNTAIN_R * 1.1, ds)     # fades past the summit so the cone stays the peak
		h += maxf(cone, ridge) + minf(cone, ridge) * 0.25
		if dp < POOL_R + 5.0:
			var w := 1.0 - smoothstep(POOL_R, POOL_R + 5.0, dp)
			h = lerpf(h, POOL_BED + 0.8 * smoothstep(0.0, 1.0, dp / POOL_R), w)
	var di := p.distance_to(ISLE)
	if di < ISLE_R + 8.0:
		h = lerpf(h, ISLE_TOP, 1.0 - smoothstep(ISLE_R - 2.0, ISLE_R + 8.0, di))
	var da := p.distance_to(ARCH_C)
	if da < ARCH_R:
		h += 5.5 * pow(1.0 - smoothstep(10.0, ARCH_R, da), 1.4)
	return h


## The Sorrow's new head: RIVER_HEAD from the pool down to where the old river began (sp of its first point, (-318, -100.5)).
## The stretched land (land_q) knows only the old river, so RealmLayout._land carves this stretch, floods it and masks it.
const HEAD_JOIN := Vector2(-318.0, -100.5)
const HEAD_HALF_W := 4.5                      ## half the spread river's width (RealmLayout.RIVER.w 9)
const HEAD_BANK := 6.0                        ## m the banks ease back to the land over

static func head_dist(p: Vector2) -> float:
	var d := INF
	var pts: Array = RIVER_HEAD + [HEAD_JOIN]
	for i in pts.size() - 1:
		d = minf(d, _seg_dist(p, pts[i], pts[i + 1]))
	return d


## The head's bed under `h` (final shape): the channel cut to the river's bed (RIVER_L0 - RIVER_DEPTH), its banks eased.
static func head_shape(x: float, z: float, h: float) -> float:
	var d := head_dist(Vector2(x, z))
	if d > HEAD_HALF_W + HEAD_BANK:
		return h
	var bed := RealmLayout.RIVER_L0 - RealmLayout.RIVER_DEPTH
	var w := 1.0 - smoothstep(HEAD_HALF_W, HEAD_HALF_W + HEAD_BANK, d)
	return minf(h, lerpf(h, bed, w))


# --- the sites and the sightlines -----------------------------------------------------------------------------

## A landmark's WorldLanes sites and its sightlines, before the flora (`which`: "fall", "tower" or "arch"). Each builder calls
## its own, so a rebuilt Realm re-registers them. Sites keep the flora, the dress and the props off; nothing is cut (cut_y far
## above the ground). The sightlines are a few tree_clear circles along each viewpoint's line, wider near the viewer: the flora
## thins and the silhouette shows between the trunks.
static func prepare(which: String) -> void:
	match which:
		"fall":
			# (the two rects reach further toward the cliff than out over the pool: x +-30 / +-24 and z -30..+26 / -24..+16 round centres
			# 10 m and 26 m toward the cliff along fall_dir(): the pool's banks, then the face, the shelf and the cave behind the fall)
			var d := fall_dir()
			WorldLanes.register_site("fall_pool", Rect2(POOL_C + d * 10.0 - Vector2(30.0, 30.0), Vector2(60.0, 56.0)), 0.6, 80.0)
			WorldLanes.register_site("fall_face", Rect2(POOL_C + d * 26.0 - Vector2(24.0, 24.0), Vector2(48.0, 40.0)), 0.6, 160.0)
		"tower":
			var r := ISLE_R + 2.0
			WorldLanes.register_site("drowned_isle", Rect2(ISLE - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), 0.6, 80.0)
			var cw := Rect2(Vector2(minf(CAUSEWAY_FROM.x, ISLE.x) - 4.0, ISLE.y + ISLE_R), Vector2(absf(CAUSEWAY_FROM.x - ISLE.x) + 8.0, CAUSEWAY_FROM.y - ISLE.y - ISLE_R))
			WorldLanes.register_site("drowned_causeway", cw, 0.6, 80.0)
		"arch":
			WorldLanes.register_site("moonbridge_arch", Rect2(ARCH_C - Vector2(22.0, 16.0), Vector2(44.0, 32.0)), 0.6, 80.0)
			WorldLanes.register_site("moonbridge_ring", Rect2(ARCH_C + Vector2(-12.0, 4.0), Vector2(24.0, 30.0)), 0.6, 80.0)
	for sl: Array in SIGHT:
		if String(sl[3]) != which:
			continue
		var a: Vector2 = sl[0]
		var b: Vector2 = sl[1]
		var n: int = sl[2]
		var dir := (b - a).normalized()
		var span := a.distance_to(b)
		for k in n:
			var f := 0.12 + 0.62 * float(k) / float(maxi(n - 1, 1))
			Flora.tree_clear.append([a + dir * span * f, lerpf(7.0, 4.5, f)])
