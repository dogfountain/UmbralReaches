extends RefCounted
## The folk's made pieces (10 Dec, S2-16): what the cast wears that the human bodies' own glTFs do not carry, a felt brim hat, a wool cap, a head
## kerchief with its knot and tails, a shawl, a leather or linen apron. Each is built once per body from that body's own surfaces (the scalp and
## hair for a hat, the worn garment for a shawl and an apron) as a skinned ArrayMesh on the glTF's own skin (the skin's weights carried over from
## the nearest vertex of the surface under it), so it follows the bones that carry the body there. Closed: a hem has its thickness, a hat its slab.
## Double sided cloth in the project's own woven pictures (folk_tex/), tinted by the villager's palette in folk_model.gd _material.
## Load by path (no class_name): const Outfits := preload("res://core/life/village/folk_outfits.gd")

const GenCache := preload("res://core/world/realm/gen_cache.gd")
const SELF := "res://core/life/village/folk_outfits.gd"
const TEX := "res://art/models/aaa/folk_tex/"
const INFO := {
	&"Hat_kerchief": {"cut": false, "tint": &"kerchief", "covers": [], "tex": "folk_linen_apron.webp"},
	&"Hat_brim": {"cut": false, "tint": &"felt", "covers": [], "tex": "folk_wool_cap.webp"},
	&"Hat_cap": {"cut": false, "tint": &"cap", "covers": [], "tex": "folk_wool_cap.webp"},
	&"Top_shawl": {"cut": false, "tint": &"shawl", "covers": [], "tex": "folk_wool_cap.webp"},
	&"Top_apron_leather": {"cut": false, "tint": &"leather_apron", "covers": [], "tex": "folk_wool_cap.webp"},
	&"Top_apron_linen": {"cut": false, "tint": &"linen_apron", "covers": [], "tex": "folk_linen_apron.webp"},
	&"Legs_under": {"cut": false, "tint": &"cloth2", "covers": [&"Thighs", &"Shins"], "tex": ""},
}
const TILE := 0.12                ## one repeat of the cloth's picture (m)
const FT := 60                    ## the head's radius field: bins round (6 deg) ...
const FP := 36                    ## ... and from the foot of the head to the crown (5 deg)
const RCAP := 0.19                ## farther than this from the head's centre a vertex is neck or shoulder, not the scalp

static var _made := {}            ## "body|piece|worn" -> its ArrayMesh
static var _base := {}            ## picture -> the one base material (folk_model.gd _material copies and tints it)


static var _pale := {}            ## a skin's picture -> the same, drained of its colour

static func release() -> void:
	_made.clear()
	_base.clear()
	_pale.clear()


## A skin's picture for a pale villager: most of its colour drained (the tint alone would leave the nose and lips as red as ever).
static func pale(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var k := tex.resource_path
	if not _pale.has(k):
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.adjust_bcs(1.06, 0.9, 0.22)
		img.generate_mipmaps()
		_pale[k] = _tex(img, "pale:" + k)
	return _pale[k]


static func _tex(img: Image, path: String) -> ImageTexture:
	var t := ImageTexture.create_from_image(img)
	t.take_over_path(path)                              # (a path of its own: folk_model.gd _material keys a material by its picture's path)
	return t


## The made pieces this villager wears, to go with `want` (folk_model.gd outfit()): [] where the body's own model has the piece.
static func wear(cfg: Dictionary, want: Array[StringName], pieces: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	var hat := String(cfg.get("hat", ""))
	if not (bool(cfg.get("hood", false)) or hat == "hood" or want.has(&"Hat_helm")):
		if hat == "kerchief":
			out.append(&"Hat_kerchief")
		elif hat == "brim":
			out.append(&"Hat_brim")
		elif hat == "cap" and not pieces.has(&"Hat_cap"):
			out.append(&"Hat_cap")
	if want.has(&"Top_robe") and pieces.has(&"Legs_wool"):
		out.append(&"Legs_under")                      # trousers under a robe, drawn a little inside the leg: a slit or a tear shows cloth, not skin
	if want.has(&"Top_smock") or want.has(&"Top_wool"):
		if bool(cfg.get("shawl", false)):
			out.append(&"Top_shawl")
		if String(cfg.get("apron", "")) != "" and not pieces.has(&"Top_apron"):
			out.append(&"Top_apron_leather" if String(cfg.get("apron", "")) == "leather" else &"Top_apron_linen")
	return out


## Build (or take from the cache) each made piece of `wear` and hang it on the body's skeleton beside the glTF's own pieces.
static func make(inst: Node3D, body: StringName, wear_: Array[StringName]) -> void:
	var donor := inst.find_child("G_Skin_Head", true, false) as MeshInstance3D
	var worn := ""
	for p in wear_:
		if not INFO.has(p):
			worn += "%s," % p
	for p in wear_:
		if not INFO.has(p) or donor == null or inst.find_child("G_%s" % p, true, false) != null:
			continue                       # (a body with its own authored piece, the dwarves' Hat_cap, wears that one: a made dome over it showed through as cream patches)
		var key := "%s|%s|%s" % [body, p, worn]
		if not _made.has(key):
			_made[key] = _piece(inst, body, p, wear_, key)
		if _made[key] == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "G_%s" % p
		mi.mesh = _made[key]
		mi.skin = donor.skin
		mi.skeleton = donor.skeleton
		mi.transform = donor.transform
		donor.get_parent().add_child(mi)


## The piece from the disk cache, or built and kept there: a hat's or a shawl's walk over the body's vertices was run again for every body at
## every load, and in play for whoever came later in the night.
static func _piece(inst: Node3D, body: StringName, p: StringName, wear_: Array[StringName], key: String) -> ArrayMesh:
	var ck := "folk_outfit|%s|%d" % [key, source(body)]
	var m := GenCache.load_mesh(ck, SELF)
	if m == null:
		m = _build(inst, p, wear_)
		if m == null:
			return null
		GenCache.save_mesh(ck, SELF, m)
	m.surface_set_material(0, (inst.find_child("G_Legs_wool", true, false) as MeshInstance3D).mesh.surface_get_material(0) if p == &"Legs_under"
		else _material(String(INFO[p].tex)))                  # (made here each night: none goes into the cache)
	return m


## What the body's own model is now (its glTF's bytes): in the key of whatever is cut from its surfaces.
static func source(body: StringName) -> int:
	return GenCache.salt("res://art/models/aaa/folk_%s.gltf" % body)


static func _build(inst: Node3D, piece: StringName, wear_: Array[StringName]) -> ArrayMesh:
	var sk := inst.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var hair: Array = []
	var garment: Array = []
	var tops: Array = []
	for p in wear_:
		var s := String(p)
		if s.begins_with("Hair_") or s.begins_with("Beard_"):
			if s.begins_with("Hair_") and piece != &"Hat_kerchief":
				hair.append("G_" + s)
		elif s.begins_with("Top_") or s.begins_with("Legs_"):
			garment.append("G_" + s)
			if s.begins_with("Top_"):
				tops.append("G_" + s)
	var buf := Buf.new()
	var refs := Ref.new()
	var skin := _ref(inst, ["G_Skin_Head"])
	var eyes := inst.find_child("G_Eyes", true, false) as MeshInstance3D
	match piece:
		&"Legs_under":
			refs = _ref(inst, ["G_Legs_wool"])
			for i in refs.v.size():
				buf.add(refs.v[i] - refs.n[i] * 0.014, refs.n[i], refs.uv[i], Color.WHITE)
			buf.idx.append_array(refs.idx)
		&"Hat_kerchief", &"Hat_brim", &"Hat_cap":
			var h := _head(skin, _ref(inst, hair), eyes.mesh.get_aabb().get_center().y)
			refs = skin
			if piece == &"Hat_brim":
				_brim(buf, h)
			else:
				_dome(buf, h, piece == &"Hat_cap", _ref(inst, garment))
		&"Top_shawl":
			refs = _ref(inst, tops)
			_shawl(buf, refs, sk)
		_:
			refs = _ref(inst, garment)
			_apron(buf, refs, sk, piece == &"Top_apron_leather")
	if buf.v.is_empty():
		return null
	if piece == &"Hat_brim" or piece == &"Hat_cap":
		buf.rigid(refs.bones[refs.top() * 4])        # (a hat is the head's alone: the nearest skin's weights took its brim's edge to the neck, and a tilted head tore it into steps)
	else:
		buf.weights(refs)
	return buf.mesh()


static func _material(tex: String) -> StandardMaterial3D:
	if not _base.has(tex):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(TEX + tex) as Texture2D
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.9
		_base[tex] = m
	return _base[tex]


# --- reference surfaces: the body's own meshes, read back ------------------------------------------------------------

class Ref extends RefCounted:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var bones := PackedInt32Array()          ## four to a vertex
	var wts := PackedFloat32Array()
	var idx := PackedInt32Array()
	var cell := 0.02
	var grid := {}

	func add(mi: MeshInstance3D) -> void:
		var a := mi.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var nb := bo.size() / maxi(vs.size(), 1)
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var base := v.size()
		v.append_array(vs)
		n.append_array(a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		uv.append_array(a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
		for i in vs.size():
			for j in 4:
				bones.append(bo[i * nb + j])
				wts.append(we[i * nb + j])
		for i in ix:
			idx.append(i + base)

	## The vertex that stands highest: the crown, which is the head bone's.
	func top() -> int:
		var best := 0
		for i in v.size():
			if v[i].y > v[best].y:
				best = i
		return best

	func index() -> void:
		grid.clear()
		for i in v.size():
			var k := Vector3i(floori(v[i].x / cell), floori(v[i].y / cell), floori(v[i].z / cell))
			if not grid.has(k):
				grid[k] = []
			(grid[k] as Array).append(i)

	func nearest(p: Vector3) -> int:
		if grid.is_empty():
			index()
		var k := Vector3i(floori(p.x / cell), floori(p.y / cell), floori(p.z / cell))
		var best := -1
		var bd := INF
		for r in range(1, 9):
			for dx in range(-r, r + 1):
				for dy in range(-r, r + 1):
					for dz in range(-r, r + 1):
						if grid.has(k + Vector3i(dx, dy, dz)):
							for i: int in grid[k + Vector3i(dx, dy, dz)]:
								var d := v[i].distance_squared_to(p)
								if d < bd:
									bd = d
									best = i
			if best >= 0 and bd <= pow(float(r) * cell, 2.0):
				break
		return best


## What it is built of: a vertex list with normals, the picture's coordinates and a colour (the cloth's wear), the triangles.
class Buf extends RefCounted:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()

	func add(p: Vector3, nn: Vector3, u: Vector2, c: Color) -> int:
		v.append(p)
		n.append(nn)
		uv.append(u)
		col.append(c)
		return v.size() - 1

	func tri(a: int, b: int, c: int) -> void:
		# Godot's front face winds clockwise: wind each so its own turn opposes the normal the cloth was given
		if (v[b] - v[a]).cross(v[c] - v[a]).dot(n[a] + n[b] + n[c]) > 0.0:
			idx.append_array(PackedInt32Array([a, c, b]))
		else:
			idx.append_array(PackedInt32Array([a, b, c]))

	## A grid of nu x nv points (p[j * nu + i]): normals from its neighbours, leaning away from `from`; `wrap`: its last column is its first
	func grid(p: PackedVector3Array, nu: int, nv: int, uvs: PackedVector2Array, cols: PackedColorArray, from: Vector3, wrap: bool) -> void:
		var b := v.size()
		for j in nv:
			for i in nu:
				var il := (nu - 2 if i == 0 else i - 1) if wrap else maxi(i - 1, 0)
				var ir := (1 if i == nu - 1 else i + 1) if wrap else mini(i + 1, nu - 1)
				var ja := maxi(j - 1, 0)
				var jb := mini(j + 1, nv - 1)
				var q := p[j * nu + i]
				var nn := (p[j * nu + ir] - p[j * nu + il]).cross(p[jb * nu + i] - p[ja * nu + i])
				if nn.length() < 1.0e-9:
					nn = q - from
				if nn.dot(q - from) < 0.0:
					nn = -nn
				add(q, nn.normalized(), uvs[j * nu + i], cols[j * nu + i])
		for j in nv - 1:
			for i in nu - 1:
				var a := b + j * nu + i
				tri(a, a + 1, a + nu)
				tri(a + 1, a + nu + 1, a + nu)

	## Each vertex takes the four bone weights of the nearest vertex of the reference surfaces.
	func weights(r: Ref) -> void:
		_bones = PackedInt32Array()
		_wts = PackedFloat32Array()
		for p in v:
			var k := r.nearest(p)
			for j in 4:
				_bones.append(r.bones[k * 4 + j])
				_wts.append(r.wts[k * 4 + j])

	var _bones := PackedInt32Array()
	var _wts := PackedFloat32Array()

	func rigid(bone: int) -> void:
		_bones = PackedInt32Array()
		_wts = PackedFloat32Array()
		for p in v:
			_bones.append_array(PackedInt32Array([bone, 0, 0, 0]))
			_wts.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))

	func mesh() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_INDEX] = idx
		a[Mesh.ARRAY_BONES] = _bones
		a[Mesh.ARRAY_WEIGHTS] = _wts
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return am


static func _ref(inst: Node3D, names: Array) -> Ref:
	var r := Ref.new()
	for nm: String in names:
		var mi := inst.find_child(nm, true, false) as MeshInstance3D
		if mi != null:
			r.add(mi)
	return r


static func _bone(sk: Skeleton3D, nm: String) -> Vector3:
	return sk.get_bone_global_rest(sk.find_bone(nm)).origin


## The height field's cell at (x, y).
static func _cell(a: PackedFloat32Array, nx: int, ny: int, x0: float, y0: float, dx: float, x: float, y: float) -> float:
	return a[clampi(roundi((y - y0) / dx), 0, ny - 1) * nx + clampi(roundi((x - x0) / dx), 0, nx - 1)]


static func _noise(p: Vector3) -> float:
	return 0.5 + 0.25 * sin(p.x * 61.0 + p.y * 37.0) * cos(p.z * 53.0 - p.y * 29.0) + 0.25 * sin(p.x * 17.0 - p.z * 41.0 + p.y * 23.0)


static func _wear_col(p: Vector3, k: float) -> Color:
	var s := 1.0 - k * (1.0 - _noise(p))
	return Color(s, s, s)


# --- the head: a radius field seen from the middle of the skull, and what is built over it -----------------------

static func _head(skin: Ref, hair: Ref, eye_y: float) -> Dictionary:
	var lo := INF
	var hi := -INF
	for p in skin.v:
		if p.y > eye_y + 0.04 and p.y < eye_y + 0.09 and absf(p.x) < 0.09:
			lo = minf(lo, p.z)
			hi = maxf(hi, p.z)
	var c := Vector3(0.0, eye_y, (lo + hi) * 0.5)
	var f := PackedFloat32Array()
	f.resize(FT * FP)
	f.fill(-1.0)
	var top := eye_y
	for r: Ref in [skin, hair]:
		for p in r.v:
			var d := p - c
			var l := d.length()
			if l > RCAP or l < 0.03 or d.y < -0.2:
				continue
			if absf(d.x) < 0.09 and absf(d.z) < 0.1:
				top = maxf(top, p.y)
			var i := mini(int(fposmod(atan2(d.x, d.z), TAU) / TAU * FT), FT - 1)
			var j := mini(int((asin(clampf(d.y / l, -1.0, 1.0)) + PI * 0.5) / PI * FP), FP - 1)
			f[j * FT + i] = maxf(f[j * FT + i], l)
	var crown := 0.0
	for i in FT:
		crown = maxf(crown, f[(FP - 1) * FT + i])
	for i in FT:
		f[(FP - 1) * FT + i] = crown
	for pass_ in 8:                                 # an empty bin takes its filled neighbours' mean
		var g := f.duplicate()
		for j in FP:
			for i in FT:
				if f[j * FT + i] < 0.0:
					var s := 0.0
					var m := 0
					for dj in range(-1, 2):
						for di in range(-1, 2):
							var q := f[clampi(j + dj, 0, FP - 1) * FT + posmod(i + di, FT)]
							if q >= 0.0:
								s += q
								m += 1
					if m > 0:
						g[j * FT + i] = s / float(m)
		f = g
	var dil := f.duplicate()                        # a bin reads the farthest of its neighbours (a bump is cleared), then softens
	for j in FP:
		for i in FT:
			var m := 0.0
			for dj in range(-1, 2):
				for di in range(-1, 2):
					m = maxf(m, f[clampi(j + dj, 0, FP - 1) * FT + posmod(i + di, FT)])
			dil[j * FT + i] = m
	var out := dil.duplicate()
	for j in FP:
		for i in FT:
			var s := 0.0
			for dj in range(-1, 2):
				for di in range(-1, 2):
					s += dil[clampi(j + dj, 0, FP - 1) * FT + posmod(i + di, FT)]
			out[j * FT + i] = maxf(s / 9.0, f[j * FT + i])
	return {"c": c, "f": out, "top": top, "hs": (top - eye_y) / 0.115, "skin": skin}


static func _fr(f: PackedFloat32Array, th: float, ph: float) -> float:
	var x := fposmod(th, TAU) / TAU * FT - 0.5
	var y := clampf((ph + PI * 0.5) / PI * FP - 0.5, 0.0, FP - 1.001)
	var i0 := floori(x)
	var j0 := floori(y)
	var fx := x - float(i0)
	var fy := y - float(j0)
	var a := lerpf(f[j0 * FT + posmod(i0, FT)], f[j0 * FT + posmod(i0 + 1, FT)], fx)
	var b := lerpf(f[(j0 + 1) * FT + posmod(i0, FT)], f[(j0 + 1) * FT + posmod(i0 + 1, FT)], fx)
	return lerpf(a, b, fy)


static func _dir(th: float, ph: float) -> Vector3:
	return Vector3(sin(th) * cos(ph), sin(ph), cos(th) * cos(ph))


## `keys` by the angle from the front (0, 0.45, 0.9, 1.57, 2.27, 3.14 rad), smoothly between.
static func _by_angle(keys: Array, a: float) -> float:
	var xs := [0.0, 0.45, 0.9, 1.5708, 2.27, PI]
	for k in 5:
		if a <= float(xs[k + 1]):
			return lerpf(float(keys[k]), float(keys[k + 1]), smoothstep(float(xs[k]), float(xs[k + 1]), a))
	return float(keys[5])


## A close cap over the skull, from a lower edge (`lows`: metres from the eyes' height by the angle from the front) up to the crown, with a
## rolled hem; the scarf has a bump for the bun under it and a knot with two tails at the nape.
static func _dome(buf: Buf, h: Dictionary, cap: bool, garment: Ref) -> void:
	var c: Vector3 = h.c
	var f: PackedFloat32Array = h.f
	var hs: float = h.hs
	var lows: Array = [0.05, 0.047, 0.03, 0.0, -0.025, -0.045] if cap else [0.064, 0.05, -0.01, -0.06, -0.1, -0.14]      # (the scarf's edge drops over the temples, to the ears)
	var off := 0.009 if cap else 0.006
	var nu := 49
	var nv := 17
	var p := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var edge := PackedVector3Array()
	var inner := PackedVector3Array()
	p.resize(nu * nv)
	uvs.resize(nu * nv)
	cols.resize(nu * nv)
	for i in nu:
		var th := PI + float(i) / float(nu - 1) * TAU
		var a := absf(fposmod(th + PI, TAU) - PI)
		var dy := (float(_by_angle(lows, a)) + (0.0 if cap else 0.003 * sin(th * 5.0) * (1.0 - smoothstep(0.0, 1.6, a)))) * hs
		var ph := atan2(dy, _fr(f, th, 0.0))
		for it in 2:
			ph = asin(clampf(dy / _fr(f, th, ph), -0.95, 0.95))
		ph = maxf(ph, -1.2)
		var arc0 := (PI * 0.5 - ph) * 0.1
		for j in nv:
			var t := float(j) / float(nv - 1)
			var phj := lerpf(ph, PI * 0.5, t)
			var dst := t * arc0
			var r := _fr(f, th, phj) + off
			r += (0.006 if cap else 0.0065) * exp(-pow(dst / (0.022 if cap else 0.014), 2.0))
			r += 0.0016 * sin(th * 9.0 + t * 5.0) * smoothstep(0.0, 0.3, t)
			if cap:
				r += 0.022 * exp(-(pow(a - PI, 2.0) / 0.8 + pow(phj - 0.9, 2.0) / 0.35))          # the crown slumps back
			else:
				r += 0.026 * exp(-(pow(a - PI, 2.0) / 0.3 + pow(phj - 0.55, 2.0) / 0.12))          # ...the knot of hair beneath
			var q := c + _dir(th, phj) * r
			p[j * nu + i] = q
			var cyl := Vector2(float(i) / float(nu - 1) * 5.0, (PI * 0.5 - phj) * 0.1 / TILE)
			uvs[j * nu + i] = cyl.lerp(Vector2(q.x, q.z) / TILE, smoothstep(0.55, 0.95, phj))
			cols[j * nu + i] = _wear_col(q, 0.1 if cap else 0.06) * (0.86 if cap and dst < 0.03 else 1.0)
		edge.append(p[i])
		inner.append(c + _dir(th, ph) * (_fr(f, th, ph) + 0.001))
	buf.grid(p, nu, nv, uvs, cols, c, true)
	var rp := PackedVector3Array()                      # the hem turns under to the head: no open edge
	var ru := PackedVector2Array()
	var rc := PackedColorArray()
	for q in edge:
		rp.append(q)
		ru.append(Vector2(q.x, q.z) / TILE)
		rc.append(Color(0.8, 0.8, 0.8))
	for q in inner:
		rp.append(q)
		ru.append(Vector2(q.x, q.z) / TILE)
		rc.append(Color(0.7, 0.7, 0.7))
	buf.grid(rp, nu, 2, ru, rc, c, true)
	for k in range(buf.n.size() - nu * 2, buf.n.size()):
		buf.n[k] = (buf.v[k] - c).normalized()           # (the hem's wall is lit as the cloth above it: seen edge-on it was a black line)
	if not cap:
		_knot(buf, h, garment)


## The kerchief's knot at the nape and its two tails, hung down the back clear of the garment's collar.
static func _knot(buf: Buf, h: Dictionary, garment: Ref) -> void:
	var c: Vector3 = h.c
	var f: PackedFloat32Array = h.f
	var hs: float = h.hs
	var th := PI
	var ph := asin(clampf(-0.108 * hs / _fr(f, th, -0.6), -0.95, 0.95))
	var k := c + _dir(th, ph) * (_fr(f, th, ph) + 0.014)
	var rad := Vector3(0.026, 0.018, 0.02) * hs
	var kp := PackedVector3Array()
	var ku := PackedVector2Array()
	var kc := PackedColorArray()
	for j in 7:
		for i in 11:
			var u := float(i) / 10.0 * TAU
			var v := -PI * 0.5 + float(j) / 6.0 * PI
			var q := k + Vector3(cos(v) * sin(u) * rad.x, sin(v) * rad.y, cos(v) * cos(u) * rad.z - 0.004)
			kp.append(q)
			ku.append(Vector2(u / TAU * 1.2, (v + PI * 0.5) / PI * 1.2))
			kc.append(_wear_col(q, 0.1) * 0.9)
	buf.grid(kp, 11, 7, ku, kc, k, true)
	for side in [-1.0, 1.0]:
		var tp := PackedVector3Array()
		var tu := PackedVector2Array()
		var tc := PackedColorArray()
		for j in 8:
			var s := float(j) / 7.0
			var w := lerpf(0.022, 0.05, s) * hs
			var x := k.x + float(side) * (0.012 + 0.038 * s)
			var y := k.y - 0.012 - 0.15 * hs * s
			var z := k.z - 0.006 - 0.014 * s
			var back := 9.0
			for q in garment.v:                                      # (the farthest the garment's back stands out at this height)
				if absf(q.y - y) < 0.03 and absf(q.x - x) < 0.04 and q.z < z + 0.02:
					back = minf(back, q.z)
			if back < 8.0:
				z = minf(z, back - 0.009)
			for m in 3:
				var xx := x + (float(m) - 1.0) * w * 0.5
				tp.append(Vector3(xx, y + 0.006 * absf(float(m) - 1.0) * (1.0 + s), z - 0.004 * (1.0 - absf(float(m) - 1.0))))
				tu.append(Vector2(xx / TILE, y / TILE))
				tc.append(_wear_col(tp[tp.size() - 1], 0.14) * (0.94 + 0.06 * s))
		buf.grid(tp, 3, 8, tu, tc, Vector3(k.x, k.y, k.z + 0.4), false)


## A felt hat: a crown (a band at the foot, a dent along the top) over the head and its hair, and a brim with its thickness, pushed back so
## the face stays open to a camera above.
static func _brim(buf: Buf, h: Dictionary) -> void:
	var c: Vector3 = h.c
	var f: PackedFloat32Array = h.f
	var hs: float = h.hs
	var nu := 49
	var rho := PackedFloat32Array()
	var yb := PackedFloat32Array()
	for i in nu:
		var th := PI + float(i) / float(nu - 1) * TAU
		var a := absf(fposmod(th + PI, TAU) - PI)
		var y := c.y + hs * (0.03 + 0.052 * (1.0 + cos(a)) * 0.5)
		var ph0 := asin(clampf((y - c.y) / _fr(f, th, 0.2), -0.95, 0.95))
		var m := 0.0
		for k in 12:
			var phk := lerpf(ph0, 1.35, float(k) / 11.0)
			m = maxf(m, _fr(f, th, phk) * cos(phk))
		rho.append(m + 0.014 * hs)
		yb.append(y)
	# the hat's radius round the head: its first two harmonics, raised to clear every sample (the field's dips at the temples and
	# the ears were steps in the brim's edge)
	var n := nu - 1
	var lp := PackedFloat32Array()
	lp.resize(nu)
	var co := [0.0, 0.0, 0.0, 0.0, 0.0]
	for i in n:
		var t := float(i) / float(n) * TAU
		co[0] += rho[i] / float(n)
		co[1] += rho[i] * cos(t) * 2.0 / float(n)
		co[2] += rho[i] * sin(t) * 2.0 / float(n)
		co[3] += rho[i] * cos(2.0 * t) * 2.0 / float(n)
		co[4] += rho[i] * sin(2.0 * t) * 2.0 / float(n)
	var pad := 0.0
	for i in nu:
		var t := float(i) / float(n) * TAU
		lp[i] = float(co[0]) + float(co[1]) * cos(t) + float(co[2]) * sin(t) + float(co[3]) * cos(2.0 * t) + float(co[4]) * sin(2.0 * t)
		pad = maxf(pad, rho[i] - lp[i])
	for i in nu:
		rho[i] = lp[i] + pad
	var y_top: float = float(h.top) + 0.032 * hs
	var y_wt := y_top - 0.05 * hs
	var nw := 9
	var nd := 7
	var nv := nw + nd
	var p := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	p.resize(nu * nv)
	uvs.resize(nu * nv)
	cols.resize(nu * nv)
	for i in nu:
		var th := PI + float(i) / float(nu - 1) * TAU
		for j in nv:
			var rr: float
			var y: float
			var band := 1.0
			if j < nw:
				var s := float(j) / float(nw - 1)
				rr = rho[i] * (1.0 - 0.05 * s * s)
				y = lerpf(yb[i], y_wt, s)
				band = 0.5 if s < 0.2 else 1.0
				rr += 0.003 if s < 0.2 else 0.0
			else:
				var ang := float(j - nw + 1) / float(nd) * PI * 0.5
				rr = rho[i] * 0.95 * pow(cos(ang), 0.9)
				y = y_wt + 0.05 * hs * sin(ang)
				var x := sin(th) * rr
				y -= 0.012 * hs * exp(-pow(x / 0.03, 2.0)) * sin(ang)             # the crown is dented along its top
			var q := Vector3(c.x + sin(th) * rr, y, c.z + cos(th) * rr)
			p[j * nu + i] = q
			var cyl := Vector2(float(i) / float(nu - 1) * 5.0, (y - yb[i]) / TILE)
			uvs[j * nu + i] = cyl.lerp(Vector2(q.x, q.z) / TILE, smoothstep(0.0, 1.0, float(j - nw) / float(nd)) if j >= nw else 0.0)
			cols[j * nu + i] = _wear_col(q, 0.12) * band
	buf.grid(p, nu, nv, uvs, cols, Vector3(c.x, y_wt, c.z), true)
	var nb := 6
	var tp := PackedVector3Array()
	var tu := PackedVector2Array()
	var tc := PackedColorArray()
	var bp := PackedVector3Array()
	var bu := PackedVector2Array()
	var bc := PackedColorArray()
	var ep := PackedVector3Array()
	var eu := PackedVector2Array()
	var ec := PackedColorArray()
	tp.resize(nu * nb)
	tu.resize(nu * nb)
	tc.resize(nu * nb)
	bp.resize(nu * nb)
	bu.resize(nu * nb)
	bc.resize(nu * nb)
	for i in nu:
		var th := PI + float(i) / float(nu - 1) * TAU
		var a := absf(fposmod(th + PI, TAU) - PI)
		var w := hs * (0.03 + 0.034 * smoothstep(0.0, 1.2, a))
		var droop := hs * (0.006 + 0.014 * smoothstep(0.0, 2.2, a))
		for m in nb:
			var s := float(m) / float(nb - 1)
			var rr := rho[i] + w * s
			var y := yb[i] - droop * pow(s, 1.6)
			var q := Vector3(c.x + sin(th) * rr, y, c.z + cos(th) * rr)
			tp[m * nu + i] = q
			bp[m * nu + i] = q - Vector3(0.0, 0.004, 0.0)
			tu[m * nu + i] = Vector2(q.x, q.z) / TILE
			bu[m * nu + i] = Vector2(q.x, q.z) / TILE + Vector2(0.37, 0.21)
			tc[m * nu + i] = _wear_col(q, 0.14) * lerpf(1.0, 0.92, s)
			bc[m * nu + i] = _wear_col(q * 1.7, 0.16) * 0.66
		ep.append(tp[(nb - 1) * nu + i])
		ep.append(bp[(nb - 1) * nu + i])
		eu.append(tu[(nb - 1) * nu + i])
		eu.append(tu[(nb - 1) * nu + i])
		ec.append(Color(0.62, 0.62, 0.62))
		ec.append(Color(0.62, 0.62, 0.62))
	buf.grid(tp, nu, nb, tu, tc, Vector3(c.x, yb[0] - 0.1, c.z), true)
	buf.grid(bp, nu, nb, bu, bc, Vector3(c.x, yb[0] + 0.3, c.z), true)
	var er := PackedVector3Array()
	var eru := PackedVector2Array()
	var erc := PackedColorArray()
	for k in 2:
		for i in nu:
			er.append(ep[i * 2 + k])
			eru.append(eu[i * 2 + k] + Vector2(0.0, 0.02 * k))
			erc.append(ec[i * 2 + k])
	buf.grid(er, nu, 2, eru, erc, c, true)


# --- the shawl: the garment's own shoulders, offset and cut to a triangle -------------------------------------------

## How far inside the shawl's outline a point of the garment is (negative: outside), from the joints' places: the neck, the shoulder.
static func _shawl_f(p: Vector3, par: Dictionary) -> float:
	var s := clampf(absf(p.x) / float(par.ux), 0.0, 1.0)
	var back: float = lerpf(float(par.ny) - 0.32, float(par.ysh) - 0.01, pow(s, 0.8))
	var front: float = lerpf(float(par.ny) - 0.23, float(par.ysh) - 0.01, pow(s, 0.9))
	var e := lerpf(back, front, smoothstep(float(par.nz) - 0.025, float(par.nz) + 0.045, p.z))
	if absf(p.x) > float(par.ux):
		e = float(par.ysh) - 0.01
	return p.y - e


static func _shawl(buf: Buf, g: Ref, sk: Skeleton3D) -> void:
	var nk := _bone(sk, "Neck")
	var ua := _bone(sk, "LeftUpperArm")
	var par := {"ny": nk.y + 0.02, "nz": nk.z, "ux": maxf(ua.x, 0.1), "ysh": ua.y + 0.015}
	var fv := PackedFloat32Array()
	for p in g.v:
		fv.append(_shawl_f(p, par))
	var tris := PackedVector3Array()
	var verts: Array = []                               # [position, normal, source vertex]
	var map := {}
	for t in range(0, g.idx.size(), 3):
		var ids := [g.idx[t], g.idx[t + 1], g.idx[t + 2]]
		var poly: Array = []                            # of [key, position, normal, source]
		for k in 3:
			var a: int = ids[k]
			var b: int = ids[(k + 1) % 3]
			if fv[a] >= 0.0:
				poly.append(["v%d" % a, g.v[a], g.n[a], a])
			if (fv[a] >= 0.0) != (fv[b] >= 0.0):
				var u := fv[a] / (fv[a] - fv[b])
				poly.append(["e%d_%d" % [mini(a, b), maxi(a, b)], g.v[a].lerp(g.v[b], u), g.n[a].lerp(g.n[b], u).normalized(), a if u < 0.5 else b])
		if poly.size() < 3:
			continue
		var ix := PackedInt32Array()
		for e: Array in poly:
			var key: String = e[0]
			if not map.has(key):
				map[key] = verts.size()
				verts.append([e[1], e[2], e[3]])
			ix.append(map[key])
		for k in range(1, ix.size() - 1):
			tris.append(Vector3(ix[0], ix[k], ix[k + 1]))
	if tris.is_empty():
		return
	var base := buf.v.size()
	var edges := {}                                     # position-keyed, so a seam in the garment's pictures is not a rim
	for e: Array in verts:
		var p: Vector3 = e[0]
		var d := _shawl_f(p, par)
		var o := 0.007 + 0.004 * (0.5 + 0.5 * sin(15.0 * atan2(p.x, p.z - float(par.nz)) + 6.0 * p.y)) * (1.0 - smoothstep(0.0, 0.16, d))
		o += 0.004 * exp(-d / 0.018)
		var nn: Vector3 = e[1]
		var q := p + nn * o
		var ax := absf(nn.x) > maxf(absf(nn.y), absf(nn.z))
		var uvv := Vector2(q.z, q.y) / TILE if ax else (Vector2(q.x, q.z) / TILE if absf(nn.y) > absf(nn.z) else Vector2(q.x, q.y) / TILE)
		buf.add(q, nn, uvv, _wear_col(q, 0.18))
	for t: Vector3 in tris:
		var a := base + int(t.x)
		var b := base + int(t.y)
		var c := base + int(t.z)
		buf.tri(a, b, c)
		for pr in [[t.x, t.y], [t.y, t.z], [t.z, t.x]]:
			var k0 := _pkey(verts[int(pr[0])][0])
			var k1 := _pkey(verts[int(pr[1])][0])
			var ek := "%s|%s" % [k0, k1] if k0 < k1 else "%s|%s" % [k1, k0]
			if not edges.has(ek):
				edges[ek] = []
			(edges[ek] as Array).append([int(pr[0]), int(pr[1])])
	for ek: String in edges:                            # a cut edge turns down to the garment: the cloth has its thickness
		var lst: Array = edges[ek]
		if lst.size() != 1:
			continue
		var a: int = lst[0][0]
		var b: int = lst[0][1]
		var pa: Vector3 = verts[a][0]
		var pb: Vector3 = verts[b][0]
		var na: Vector3 = verts[a][1]
		var nb: Vector3 = verts[b][1]
		var i0 := buf.add(buf.v[base + a], na, Vector2(pa.x, pa.y) / TILE, Color(0.7, 0.7, 0.7))
		var i1 := buf.add(buf.v[base + b], nb, Vector2(pb.x, pb.y) / TILE, Color(0.7, 0.7, 0.7))
		var i2 := buf.add(pa - na * 0.002, na, Vector2(pa.x, pa.y) / TILE, Color(0.6, 0.6, 0.6))
		var i3 := buf.add(pb - nb * 0.002, nb, Vector2(pb.x, pb.y) / TILE, Color(0.6, 0.6, 0.6))
		buf.tri(i0, i1, i2)
		buf.tri(i1, i3, i2)


static func _pkey(p: Vector3) -> String:
	return "%d,%d,%d" % [roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0)]


# --- the apron: a panel over the garment's front, a tie round the waist, straps over the shoulders (leather) ----------

static func _apron(buf: Buf, g: Ref, sk: Skeleton3D, leather: bool) -> void:
	var uc := _bone(sk, "UpperChest")
	var sp := _bone(sk, "Spine")
	var hp := _bone(sk, "Hips")
	var kn := _bone(sk, "LeftLowerLeg")
	var zax := (hp.z + uc.z) * 0.5
	var x0 := -0.34
	var dx := 0.008
	var nx := 86
	var y_hi := uc.y + 0.2
	var y_lo := kn.y - 0.2
	var ny := int((y_hi - y_lo) / dx) + 1
	var zf := PackedFloat32Array()
	var zb := PackedFloat32Array()
	zf.resize(nx * ny)
	zb.resize(nx * ny)
	zf.fill(-9.0)
	zb.fill(9.0)
	for t in range(0, g.idx.size(), 3):                  # the garment's triangles, laid on the grid: the outermost front and back at each cell
		var a := g.v[g.idx[t]]
		var b := g.v[g.idx[t + 1]]
		var c := g.v[g.idx[t + 2]]
		var den := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
		if absf(den) < 1.0e-9:
			continue
		var front := (a.z + b.z + c.z) / 3.0 > zax
		for j in range(maxi(ceili((minf(a.y, minf(b.y, c.y)) - y_lo) / dx), 0), mini(floori((maxf(a.y, maxf(b.y, c.y)) - y_lo) / dx), ny - 1) + 1):
			for i in range(maxi(ceili((minf(a.x, minf(b.x, c.x)) - x0) / dx), 0), mini(floori((maxf(a.x, maxf(b.x, c.x)) - x0) / dx), nx - 1) + 1):
				var px := x0 + float(i) * dx
				var py := y_lo + float(j) * dx
				var l1 := ((b.y - c.y) * (px - c.x) + (c.x - b.x) * (py - c.y)) / den
				var l2 := ((c.y - a.y) * (px - c.x) + (a.x - c.x) * (py - c.y)) / den
				if l1 < -0.02 or l2 < -0.02 or 1.0 - l1 - l2 < -0.02:
					continue
				var z := l1 * a.z + l2 * b.z + (1.0 - l1 - l2) * c.z
				if front:
					zf[j * nx + i] = maxf(zf[j * nx + i], z)
				else:
					zb[j * nx + i] = minf(zb[j * nx + i], z)
	_fill(zf, nx, ny, -9.0)
	_fill(zb, nx, ny, 9.0)
	var wide := _reach(zf, nx, ny, 3, true, 11)           # (below the waist it hangs straight, across the gap between a man's legs)
	zf = _reach(zf, nx, ny, 3, true)                      # the cloth clears every pleat and tatter within a hand's width
	for j in ny:
		if y_lo + float(j) * dx < sp.y - 0.02:
			for i in nx:
				zf[j * nx + i] = wide[j * nx + i]
	zf = _soft(zf, nx, ny)
	zb = _soft(_reach(zb, nx, ny, 3, false), nx, ny)
	var y_t := uc.y + 0.03 if leather else sp.y + 0.02
	var y_w := sp.y
	var y_h := kn.y - 0.03 if leather else kn.y - 0.12
	var cols_n := 17
	var rows_n := 30
	var p := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cs := PackedColorArray()
	p.resize(cols_n * rows_n)
	uvs.resize(cols_n * rows_n)
	cs.resize(cols_n * rows_n)
	for j in rows_n:
		var t := float(j) / float(rows_n - 1)
		var y := lerpf(y_t, y_h, t)
		var half: float
		if leather:
			half = lerpf(0.085, 0.118, smoothstep(0.0, 1.0, (y_t - y) / maxf(y_t - y_w, 0.01))) if y > y_w else lerpf(0.118, 0.17, smoothstep(0.0, 1.0, (y_w - y) / maxf(y_w - y_h, 0.01)))
		else:
			half = lerpf(0.125, 0.19, t)
		for i in cols_n:
			var u := float(i) / float(cols_n - 1) * 2.0 - 1.0
			var x := u * half
			var z: float = _cell(zf, nx, ny, x0, y_lo, dx, x, y) + 0.007 + 0.003 * sin(u * 4.5 + t * 3.0) * smoothstep(0.2, 1.0, t) + 0.005 * exp(-(1.0 - t) / 0.03)
			var q := Vector3(x, y, z)
			p[j * cols_n + i] = q
			uvs[j * cols_n + i] = Vector2(x, y) / TILE
			var edge := 1.0 - 0.18 * smoothstep(0.8, 1.0, absf(u)) - 0.16 * smoothstep(0.93, 1.0, t)
			cs[j * cols_n + i] = _wear_col(q, 0.34 if leather else 0.2) * edge
	buf.grid(p, cols_n, rows_n, uvs, cs, Vector3(0.0, (y_t + y_h) * 0.5, zax - 0.3), false)
	# the tie: a flat band round the waist at the garment's farthest, with its thickness
	var ring := PackedVector3Array()
	var ru := PackedVector2Array()
	var rc := PackedColorArray()
	var nr := 36
	var hw := 0.016 if leather else 0.012
	for i in nr + 1:
		var ps := float(i) / float(nr) * TAU
		var dir := Vector3(sin(ps), 0.0, cos(ps))
		var rad := 0.0
		for q in g.v:
			if absf(q.y - y_w) < 0.025:
				var d := Vector3(q.x, 0.0, q.z - zax)
				if d.length() > 0.02 and d.normalized().dot(dir) > 0.96:
					rad = maxf(rad, d.dot(dir))
		rad = maxf(rad, 0.11) + 0.012
		for m in 5:
			var yy := y_w + (hw if m in [0, 1, 4] else -hw)
			var r2 := rad + (0.0 if m in [0, 3, 4] else 0.005)
			var q := Vector3(dir.x * r2, yy, zax + dir.z * r2)
			ring.append(q)
			ru.append(Vector2(float(i) / float(nr) * 6.0, float(m) * 0.3))
			rc.append(_wear_col(q, 0.2) * 0.84)
	# (the band's loop is 5 points: it is laid as a grid of loops round the body, rows being the loop's points)
	var rg := PackedVector3Array()
	var rgu := PackedVector2Array()
	var rgc := PackedColorArray()
	for m in 5:
		for i in nr + 1:
			rg.append(ring[i * 5 + m])
			rgu.append(ru[i * 5 + m])
			rgc.append(rc[i * 5 + m])
	buf.grid(rg, nr + 1, 5, rgu, rgc, Vector3(0.0, y_w, zax), true)
	if not leather:
		return
	for sd in [-1.0, 1.0]:                              # two straps: bib corner, over the shoulder, to the tie at the back
		var xs: float = float(sd) * 0.085
		var top_y := -9.0
		for q in g.v:
			if absf(q.x - float(sd) * 0.095) < 0.02 and absf(q.z - (uc.z + 0.02)) < 0.05:
				top_y = maxf(top_y, q.y)
		var path := [
			Vector3(xs, y_t, _cell(zf, nx, ny, x0, y_lo, dx, xs, y_t) + 0.012),
			Vector3(xs * 1.05, y_t + 0.09, _cell(zf, nx, ny, x0, y_lo, dx, xs * 1.05, y_t + 0.09) + 0.012),
			Vector3(float(sd) * 0.095, top_y + 0.012, uc.z + 0.02),
			Vector3(float(sd) * 0.092, top_y - 0.09, _cell(zb, nx, ny, x0, y_lo, dx, float(sd) * 0.092, top_y - 0.09) - 0.012),
			Vector3(float(sd) * 0.07, y_w, _cell(zb, nx, ny, x0, y_lo, dx, float(sd) * 0.07, y_w) - 0.014),
		]
		var sp_p := PackedVector3Array()
		var sp_u := PackedVector2Array()
		var sp_c := PackedColorArray()
		var ns := 16
		for i in ns:
			var s := float(i) / float(ns - 1) * 4.0
			var q := _cr(path, s)
			for m in 5:
				var ox := 0.013 if m in [0, 1, 4] else -0.013
				var oz := 0.0 if m in [0, 3, 4] else 0.004
				var o := Vector3(ox, 0.0, oz if i < 8 else -oz)
				sp_p.append(q + o)
				sp_u.append(Vector2(float(i) * 0.1, float(m) * 0.2))
				sp_c.append(_wear_col(q * 3.0, 0.2) * 0.9)
		var tp := PackedVector3Array()
		var tu := PackedVector2Array()
		var tc := PackedColorArray()
		for m in 5:
			for i in ns:
				tp.append(sp_p[i * 5 + m])
				tu.append(sp_u[i * 5 + m])
				tc.append(sp_c[i * 5 + m])
		buf.grid(tp, ns, 5, tu, tc, Vector3(float(sd) * 0.09, top_y - 0.1, uc.z), false)


## Each cell's farthest (`hi`: the largest, else the smallest) within `r` cells up and down and `rx` (or `r`) across: along the rows, then the columns.
static func _reach(a: PackedFloat32Array, nx: int, ny: int, r: int, hi: bool, rx := 0) -> PackedFloat32Array:
	var h := a.duplicate()
	for j in ny:
		for i in nx:
			var m: float = a[j * nx + i]
			for di in range(-maxi(r, rx), maxi(r, rx) + 1):
				var q := a[j * nx + clampi(i + di, 0, nx - 1)]
				m = maxf(m, q) if hi else minf(m, q)
			h[j * nx + i] = m
	var b := h.duplicate()
	for j in ny:
		for i in nx:
			var m: float = h[j * nx + i]
			for dj in range(-r, r + 1):
				var q := h[clampi(j + dj, 0, ny - 1) * nx + i]
				m = maxf(m, q) if hi else minf(m, q)
			b[j * nx + i] = m
	return b


## Three passes of a 3 x 3 mean (along the rows, then the columns): the field's steps become a surface.
static func _soft(a: PackedFloat32Array, nx: int, ny: int) -> PackedFloat32Array:
	for pass_ in 3:
		var h := a.duplicate()
		for j in ny:
			for i in nx:
				h[j * nx + i] = (a[j * nx + maxi(i - 1, 0)] + a[j * nx + i] + a[j * nx + mini(i + 1, nx - 1)]) / 3.0
		var b := h.duplicate()
		for j in ny:
			for i in nx:
				b[j * nx + i] = (h[maxi(j - 1, 0) * nx + i] + h[j * nx + i] + h[mini(j + 1, ny - 1) * nx + i]) / 3.0
		a = b
	return a


## A Catmull-Rom through `pts`, `s` along them (0 .. pts.size() - 1).
static func _cr(pts: Array, s: float) -> Vector3:
	var k := clampi(int(s), 0, pts.size() - 2)
	var t := s - float(k)
	var p0: Vector3 = pts[maxi(k - 1, 0)]
	var p1: Vector3 = pts[k]
	var p2: Vector3 = pts[k + 1]
	var p3: Vector3 = pts[mini(k + 2, pts.size() - 1)]
	return 0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t)


## Fill the cells nothing landed in from the nearest filled one up or down their column (a garment's gap at a hem), then soften.
static func _fill(a: PackedFloat32Array, nx: int, ny: int, none: float) -> void:
	for i in nx:
		var last := none
		for j in ny:
			if a[j * nx + i] != none:
				last = a[j * nx + i]
			elif last != none:
				a[j * nx + i] = last
		last = none
		for j in range(ny - 1, -1, -1):
			if a[j * nx + i] != none:
				last = a[j * nx + i]
			elif last != none:
				a[j * nx + i] = last
	for i in nx:                                   # a column the body never reached takes its neighbour's
		for j in ny:
			if a[j * nx + i] == none:
				var k := 1
				while k < nx and a[j * nx + clampi(i - k, 0, nx - 1)] == none and a[j * nx + clampi(i + k, 0, nx - 1)] == none:
					k += 1
				var l := a[j * nx + clampi(i - k, 0, nx - 1)]
				a[j * nx + i] = l if l != none else a[j * nx + clampi(i + k, 0, nx - 1)]
	var b := a.duplicate()
	for j in ny:
		for i in nx:
			var s := 0.0
			var m := 0
			for dj in range(-1, 2):
				for di in range(-1, 2):
					var q := b[clampi(j + dj, 0, ny - 1) * nx + clampi(i + di, 0, nx - 1)]
					if q != none:
						s += q
						m += 1
			if m > 0:
				a[j * nx + i] = maxf(s / float(m), b[j * nx + i]) if none < 0.0 else minf(s / float(m), b[j * nx + i])
