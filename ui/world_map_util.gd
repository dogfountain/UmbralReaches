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
