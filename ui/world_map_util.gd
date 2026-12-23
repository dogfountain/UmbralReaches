extends RefCounted
## Pure helpers of the world map sheet (moved out of ui/world_map.gd to keep it under the line ceiling).
## Load by path (no class_name): const MapUtil := preload("res://ui/world_map_util.gd")


static func sorted_z(a: PackedVector3Array) -> PackedVector3Array:
	var arr: Array = Array(a)
	arr.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.y < q.y)
	return PackedVector3Array(arr)


static func blur(a: PackedFloat32Array, w: int, h: int, r: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	tmp.resize(w * h)
	var out := PackedFloat32Array()
	out.resize(w * h)
	var inv := 1.0 / float(2 * r + 1)
	for j in h:
		for i in w:
			var s := 0.0
			for k in range(-r, r + 1):
				s += a[j * w + clampi(i + k, 0, w - 1)]
			tmp[j * w + i] = s * inv
	for j in h:
		for i in w:
			var s2 := 0.0
			for k in range(-r, r + 1):
				s2 += tmp[clampi(j + k, 0, h - 1) * w + i]
			out[j * w + i] = s2 * inv
	return out


## A one-shot viewport the sheet's paper or ink is drawn in once (ui/world_map.gd _assemble), under `host`.
static func sheet_viewport(host: Node, px: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = px
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.msaa_2d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	host.add_child(vp)
	return vp


## Worker thread (ui/world_map.gd's sheets): the mipmaps of each image in `imgs`. A static method, so the pool's task holds
## no lambda of a script (perf audit PERF-1).
static func mip_all(imgs: Array) -> void:
	for im in imgs:
		if im != null and not (im as Image).is_empty():
			(im as Image).generate_mipmaps()


# --- the fog's countries -----------------------------------------------------------------------------

const FEATHER := 26.0                      ## m past its edge a found country's ink runs out (whole for the first 5)


## Metres from `p` to region `r`: 0 inside its rect, its circle or one of its blobs (the ground RealmLayout.region_at names it on).
static func region_dist(r: Dictionary, p: Vector2) -> float:
	if not r.has("rect"):
		return maxf(p.distance_to(r.c) - float(r.r), 0.0)
	var rc: Rect2 = r.rect
	var d := p.distance_to(p.clamp(rc.position, rc.end))
	for b: Dictionary in r.get("blobs", []):
		d = minf(d, maxf(p.distance_to(b.c) - float(b.r), 0.0))
	return d


## The country nearest to `p` ({} never: there is always one).
static func nearest_region(p: Vector2) -> Dictionary:
	var best := {}
	var bd := INF
	for r: Dictionary in RealmLayout.REGIONS:
		var d := region_dist(r, p)
		if d < bd:
			bd = d
			best = r
	return best


## What the plate calls the ground at `p` where no country's name reaches.
static func wilds_at(p: Vector2, place_name: Callable) -> String:
	var n: String = place_name.call(String(nearest_region(p).id))
	return "The wilds by " + ("the " + n.substr(4) if n.begins_with("The ") else n)


static func _reach_box(r: Dictionary) -> Rect2:
	var box: Rect2 = r.rect if r.has("rect") else Rect2(r.c, Vector2.ZERO).grow(float(r.r))
	for b: Dictionary in r.get("blobs", []) if r.has("rect") else []:
		box = box.merge(Rect2(b.c, Vector2.ZERO).grow(float(b.r)))
	return box


## What each country uncovers when it is found, on the sheet's grid of `cell` m: region id -> [cells, how clear (bytes)], only the
## cells it touches. Whole on its own ground, feathered out over FEATHER beyond it. Ground no country covers (the old rift's
## meadow north of Hearthward, the land round the burn) belongs to the nearest: every distance there is counted from that one's.
## Also `__w`, `__h` and `__margin` (255 outside the Realm: the border always shows). Worker thread; reads only the layout.
static func coverage(sheet: Rect2, cell: float) -> Dictionary:
	var b := RealmLayout.BOUNDS
	var fw := int(ceil(sheet.size.x / cell))
	var fh := int(ceil(sheet.size.y / cell))
	var out := {"__w": fw, "__h": fh}
	var margin := PackedByteArray()
	margin.resize(fw * fh)
	var near := PackedFloat32Array()
	near.resize(fw * fh)
	near.fill(INF)
	for j in fh:
		for i in fw:
			var p := sheet.position + Vector2(i + 0.5, j + 0.5) * cell
			margin[j * fw + i] = 0 if (p.x > b.position.x and p.x < b.end.x and p.y > b.position.y and p.y < b.end.y) else 255
	out["__margin"] = margin
	var far := PackedInt32Array()                            # cells no country comes within FEATHER of
	for r: Dictionary in RealmLayout.REGIONS:
		for k in _cells(_reach_box(r).grow(FEATHER), sheet, cell, fw, fh):
			near[k] = minf(near[k], region_dist(r, _at(k, sheet, cell, fw)))
	for k in fw * fh:
		if margin[k] == 0 and near[k] > FEATHER:
			near[k] = region_dist(nearest_region(_at(k, sheet, cell, fw)), _at(k, sheet, cell, fw))
			far.append(k)
	for r: Dictionary in RealmLayout.REGIONS:
		var at := PackedInt32Array()
		var clear := PackedByteArray()
		var box := _cells(_reach_box(r).grow(FEATHER * 2.0), sheet, cell, fw, fh)
		for pass_i in 2:
			for k in box if pass_i == 0 else far:
				if margin[k] != 0 or (pass_i == 0 and near[k] > FEATHER):
					continue
				var v := int((1.0 - smoothstep(5.0, FEATHER, region_dist(r, _at(k, sheet, cell, fw)) - near[k])) * 255.0)
				if v > 0:
					at.append(k)
					clear.append(v)
		out[String(r.id)] = [at, clear]
	return out


static func _at(k: int, sheet: Rect2, cell: float, fw: int) -> Vector2:
	return sheet.position + Vector2(k % fw + 0.5, k / fw + 0.5) * cell


static func _cells(box: Rect2, sheet: Rect2, cell: float, fw: int, fh: int) -> PackedInt32Array:
	var lo := ((box.position - sheet.position) / cell).floor()
	var hi := ((box.end - sheet.position) / cell).ceil()
	var out := PackedInt32Array()
	for j in range(maxi(int(lo.y), 0), mini(int(hi.y), fh)):
		for i in range(maxi(int(lo.x), 0), mini(int(hi.x), fw)):
			out.append(j * fw + i)
	return out


## What the sheet draws where the night built it, read from the builders (main thread, once, before the bake):
##   built     poi id -> xz (group "world_poi")          breaches  side (-1 / 1) -> the z of each opening in the March Wall
##   pans      the middle of every salt pan              arches    the aqueduct: [its piers' x, the index of the fallen span]
## The builders are loaded here, not preloaded: they are large, and the world has them in memory by now.
static func built(tree: SceneTree) -> Dictionary:
	var places := {}
	for n in tree.get_nodes_in_group(&"world_poi"):
		if n.has_meta(&"centre"):
			var c: Vector3 = n.get_meta(&"centre")
			places[String(n.get_meta(&"poi", ""))] = Vector2(c.x, c.z)
	var south: Variant = load("res://core/world/realm/realm_pois_south_marches.gd")
	var east: Variant = load("res://core/world/realm/realm_pois_east_marches.gd")
	var deep: Variant = load("res://core/world/realm/realm_pois_deep_south.gd")
	var pans := PackedVector2Array()
	for f: Dictionary in east.PAN_FIELDS:
		for x: float in east.PAN_XS:
			for z: float in f.rows:
				pans.append(Vector2(x, z))
	var piers := PackedFloat32Array()
	for k in int(deep.N_BAYS) + 1:
		piers.append(float(deep.BAY0) + float(deep.PITCH) * (k - 0.5))
	return {"built": places, "breaches": south.breaches, "pans": pans, "arches": [piers, int(deep.BROKEN)]}
