extends Node
## Contact occlusion without SSAO (Luke, 24 Nov: "lighting is so important"; SSAO is out of the game, 0.6 ms of a fight
## frame): a small POOL of soft dark blob Decals on the ground right under what stands on it, near the camera only.
##   props      trunks, root flares, rocks and standing stones (the static bodies the flora, rock and stone kits already
##              make, and the props, walls and huts since 24 Dec: their CollisionShape3Ds), the nearest few within LightingQuality.CONTACT_R metres, so a tree
##              sits IN the ground instead of on it;
##   characters a foot shadow under the wanderer (always) and the nearest folk and foes.
## Cost: the decals are clustered (a pool of 12 / 24 at Medium / High, 2 at Low); the sweep reads a packed position array,
## SWEEP entries a frame (no node property reads, no allocation); a decal is placed once and stays until its source is
## out of reach, where the engine's own distance fade has already taken it to nothing (no pop). Characters follow
## every frame (<= 5 decals). Terrain height from RealmLand (a shape not standing on the terrain is ignored, so interiors
## and arenas, whose floors are not the Realm's ground, get only the characters' foot shadows).
## Load by path (no class_name); LightDirector attaches it. Tiers: LightingQuality.CONTACT_N / CONTACT_CHAR_N / CONTACT_R.

const SWEEP := 220                          ## cached shapes looked at per frame
const MAX_CACHE := 60000
## (24 Dec: only the first four were read, so every crate, post, lantern, wall and hut stood on the ground with no shade under it)
const BODY_NAMES := ["TreeBody", "FloraBody", "RockBody", "StoneBody", "PropSolids", "PropsBody", "TownBody", "HutBody", "FoldBody", "GateBody",
	"StatueBody", "MonumentBody", "BrazierBody", "WayLanternBody", "LanternBody", "PostBody", "ChestBody", "TableBody", "CrossBody", "CairnBody",
	"OutcropBody", "RiftRockBody", "ScorchRockBody", "ShedHeapBody"]
const PROP_ALPHA := 0.8
const FOOT_ALPHA := 0.55
const FOOT_REFRESH := 1.0                   ## s between looking for the nearest folk and foes
const FOOT_REACH := 14.0
const FOOT_SIZE := {"player": 1.5, "villager": 1.3, "enemy": 2.0}

const RealmLand := preload("res://core/world/realm/realm_land.gd")
const NodeHooks := preload("res://core/util/node_hooks.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

static var _tex: GradientTexture2D
static var _tex_box: ImageTexture           ## the same shade with a box's foot: a wall's, a crate's

var _holder: Node3D
var _props: Array[Decal] = []
var _foot: Array[Decal] = []
var _nodes: Array = []                      ## cached CollisionShape3Ds
var _pos := PackedVector3Array()            ## where each stood when it joined
var _cur := 0
var _taken := {}                            ## shape -> true while a decal stands under it
var _p_src: Array = []                      ## prop slot -> its shape
var _look_again := 0                        ## the prop slot whose shape is asked after next
var _p_pos := PackedVector3Array()
var _f_src: Array = []                      ## foot slot -> its character (slot 0: the wanderer)
var _f_t := 0.0
var _tier := -1
var _player: Node3D = null


func attach_to(parent: Node) -> void:
	name = "ContactAO"
	parent.add_child(self)


func _ready() -> void:
	_holder = Node3D.new()
	_holder.name = "Blobs"
	add_child(_holder)
	var foot_n: int = LightingQuality.CONTACT_CHAR_N[2]
	var prop_n: int = LightingQuality.CONTACT_N[2] - foot_n
	for i in prop_n:
		_props.append(_decal())
		_p_src.append(null)
		_p_pos.append(Vector3.ZERO)
	_decal().texture_albedo = _box_tex()         # (never shown: it keeps the box's shade in the decal atlas, so no swap in play packs it again)
	for i in foot_n:
		_foot.append(_decal())
		_f_src.append(null)
	NodeHooks.watch(self, &"CollisionShape3D", _on_added)      # one node_added hook for the tree (perf audit PERF-8)
	for n in get_tree().root.find_children("*", "CollisionShape3D", true, false):
		_on_added(n)


func _decal() -> Decal:
	if _tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
		g.colors = PackedColorArray([Color(0.01, 0.008, 0.014, 0.92), Color(0.01, 0.008, 0.014, 0.62),
			Color(0.01, 0.008, 0.014, 0.2), Color(0.01, 0.008, 0.014, 0.0)])
		_tex = GradientTexture2D.new()
		_tex.gradient = g
		_tex.width = 64
		_tex.height = 64
		_tex.fill = GradientTexture2D.FILL_RADIAL
		_tex.fill_from = Vector2(0.5, 0.5)
		_tex.fill_to = Vector2(0.5, 0.0)
	var d := Decal.new()
	d.texture_albedo = _tex
	d.albedo_mix = 1.0
	d.upper_fade = 0.5
	d.lower_fade = 0.5
	d.normal_fade = 0.2
	d.distance_fade_enabled = true
	d.distance_fade_length = 6.0
	d.visible = false
	_holder.add_child(d)
	return d


static func _box_tex() -> ImageTexture:
	if _tex_box == null:
		var im := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var u := absf((x + 0.5) / 32.0 - 1.0)
				var v := absf((y + 0.5) / 32.0 - 1.0)
				var d := pow(pow(u, 4.0) + pow(v, 4.0), 0.25)       # a square with round corners
				im.set_pixel(x, y, Color(0.01, 0.008, 0.014, 0.9 * (1.0 - smoothstep(0.42, 1.0, d))))
		_tex_box = ImageTexture.create_from_image(im)
	return _tex_box


func _on_added(n: Node) -> void:
	if not (n is CollisionShape3D) or _nodes.size() >= MAX_CACHE:
		return
	var par := n.get_parent()
	if par == null or not (par is StaticBody3D):
		return
	var pn := String(par.name)
	var ok := false
	for b: String in BODY_NAMES:
		if pn.begins_with(b):
			ok = true
			break
	if not ok:
		return
	var sh: Shape3D = (n as CollisionShape3D).shape
	if sh == null or not (sh is CapsuleShape3D or sh is CylinderShape3D or sh is SphereShape3D or sh is BoxShape3D):
		return
	_nodes.append(n)
	_pos.append((n as CollisionShape3D).global_position)


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var t := LightingQuality.tier()
	if t != _tier:
		_tier = t
		var foot_n: int = LightingQuality.CONTACT_CHAR_N[t]
		var prop_n: int = LightingQuality.CONTACT_N[t] - foot_n
		for i in _props.size():
			if i >= prop_n and _props[i].visible:
				_props[i].visible = false
				_taken.erase(_p_src[i])
				_p_src[i] = null
		for i in _foot.size():
			if i >= foot_n:
				_foot[i].visible = false
				_f_src[i] = null
	var at := cam.global_position
	_look_again = (_look_again + 1) % maxi(_props.size(), 1)
	if _look_again < _props.size() and _props[_look_again].visible:
		var src: Variant = _p_src[_look_again]
		if not is_instance_valid(src) or (src as CollisionShape3D).disabled:       # broken or taken away: its shadow goes with it
			_props[_look_again].visible = false
			_taken.erase(src)
			_p_src[_look_again] = null
	_sweep(at, t)
	_feet(at, t, dt)


## Look at SWEEP cached shapes; of those in reach and without a decal, the nearest takes a free slot (empty, or whose
## source has gone out of reach and so is faded to nothing). One placement a frame at most.
func _sweep(at: Vector3, t: int) -> void:
	var n := _nodes.size()
	if n == 0:
		return
	var reach: float = LightingQuality.CONTACT_R[t]
	var best := -1
	var bd := reach * reach
	for _s in mini(SWEEP, n):
		if _cur >= n:
			_cur = 0
		var p := _pos[_cur]
		var dx := p.x - at.x
		var dz := p.z - at.z
		var d2 := dx * dx + dz * dz
		if d2 < bd and not _taken.has(_nodes[_cur]):
			best = _cur
			bd = d2
		_cur += 1
	if best < 0:
		return
	var prop_n: int = LightingQuality.CONTACT_N[t] - LightingQuality.CONTACT_CHAR_N[t]
	var slot := -1
	for i in mini(prop_n, _props.size()):
		if not _props[i].visible:
			slot = i
			break
		var q := _p_pos[i]
		var ex := q.x - at.x
		var ez := q.z - at.z
		if ex * ex + ez * ez > (reach + 2.0) * (reach + 2.0):
			slot = i
			break
	if slot < 0:
		return
	var held: Variant = _nodes[best]
	var node := held as CollisionShape3D if is_instance_valid(held) else null       # (a cast of a freed one is an error: a raid's pillars go)
	if node == null or not node.is_inside_tree() or node.disabled:
		_drop(best)
		return
	if node.global_position.distance_squared_to(_pos[best]) > 1.0:
		_pos[best] = node.global_position                  # it moved after it joined: place it next time round
		return
	if not _place(slot, node):
		_drop(best)


func _drop(i: int) -> void:
	var last := _nodes.size() - 1
	_nodes[i] = _nodes[last]
	_pos[i] = _pos[last]
	_nodes.pop_back()
	_pos.resize(last)


## Put prop slot `slot` under `node`'s shape. False when the shape does not stand on the Realm's ground (or is too small
## or too big): the caller forgets it.
func _place(slot: int, node: CollisionShape3D) -> bool:
	var sh := node.shape
	var gt := node.global_transform
	var sc := gt.basis.get_scale().x
	var r := 0.0
	var half := 0.0
	var box := Vector2.ZERO                                # a box's own foot, half its width and depth
	if sh is CapsuleShape3D:
		r = (sh as CapsuleShape3D).radius * sc
		half = (sh as CapsuleShape3D).height * 0.5 * sc
	elif sh is CylinderShape3D:
		r = (sh as CylinderShape3D).radius * sc
		half = (sh as CylinderShape3D).height * 0.5 * sc
	elif sh is SphereShape3D:
		r = (sh as SphereShape3D).radius * sc
		half = r
	elif sh is BoxShape3D:
		var bs := (sh as BoxShape3D).size
		box = Vector2(bs.x, bs.z) * 0.5 * sc
		r = maxf(box.x, box.y) if minf(box.x, box.y) > 1.6 else minf(maxf(box.x, box.y), 3.5 if maxf(box.x, box.y) <= 5.5 else 9.0)      # (a wall is long, not big)
		half = bs.y * 0.5 * sc
	else:
		return false
	if r < 0.12 or r > 3.5:
		return false
	var up := gt.basis.y.normalized()
	if up.y < 0.8:
		return false                                       # a limb or a root laid over: no contact under it
	var c := gt.origin
	var ground := RealmLand.height_at(c.x, c.z)
	if absf((c.y - up.y * half) - ground) > 0.8:
		return false                                       # not the foot of the thing (a trunk's upper segment, a limb)
	var d := _props[slot]
	var old: Variant = _p_src[slot]
	if old != null:
		_taken.erase(old)
	var size := clampf(r * 3.8 + 0.7, 1.4, 6.0)
	if box != Vector2.ZERO:
		# (it was a round blob as wide as the box is long: a disc of shade beside a wall's middle, none at its ends)
		d.size = Vector3(box.x * 2.0 + 0.9, 1.0, box.y * 2.0 + 0.9)
		d.texture_albedo = _box_tex()
		d.global_basis = Basis(Vector3.UP, atan2(-gt.basis.x.z, gt.basis.x.x))
	else:
		d.size = Vector3(size, 1.0, size)
		d.texture_albedo = _tex
	d.modulate = Color(1.0, 1.0, 1.0, PROP_ALPHA)
	d.distance_fade_begin = maxf(LightingQuality.CONTACT_R[_tier] - 6.0, 2.0)
	d.global_position = Vector3(c.x, ground + 0.25, c.z)
	d.visible = true
	_p_src[slot] = node
	_p_pos[slot] = c
	_taken[node] = true
	return true


## The foot shadows: slot 0 the wanderer's, the rest the nearest folk and foes (looked for every FOOT_REFRESH seconds;
## the arrays those lookups return are one second apart and a few entries long).
func _feet(at: Vector3, t: int, dt: float) -> void:
	var n: int = LightingQuality.CONTACT_CHAR_N[t]
	_f_t -= dt
	if _f_t <= 0.0:
		_f_t = TickPhase.next(_f_t, FOOT_REFRESH)
		_refresh_feet(at, n)
	for i in n:
		var src: Variant = _f_src[i]
		var d := _foot[i]
		if src == null or not is_instance_valid(src) or not (src as Node3D).is_inside_tree():
			d.visible = false
			_f_src[i] = null
			continue
		var p := (src as Node3D).global_position
		var th := RealmLand.height_at(p.x, p.z)
		var air := src is Player and not (src as Player).is_on_floor()
		var gy := th if air or absf(p.y - th) < 1.0 else p.y        # on the terrain: its height (a jump leaves its shadow on the ground)
		var a := FOOT_ALPHA * clampf(1.0 - (p.y - gy) / 1.8, 0.0, 1.0)
		d.global_position = Vector3(p.x, gy + 0.2, p.z)
		d.modulate = Color(1.0, 1.0, 1.0, a)
		d.visible = a > 0.01


func _refresh_feet(at: Vector3, n: int) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if n <= 0:
		return
	_f_src[0] = _player
	if _player != null:
		_set_foot(0, "player")
	# the rest: nearest of the villagers and foes within FOOT_REACH, one per free slot, kept while they stay in reach
	for i in range(1, n):
		var cur: Variant = _f_src[i]
		if cur != null and is_instance_valid(cur) and (cur as Node3D).global_position.distance_to(at) < FOOT_REACH + 2.0:
			continue
		_f_src[i] = null
	for g: String in ["villager", Groups.ENEMY]:
		for m: Node in get_tree().get_nodes_in_group(g):
			var m3 := m as Node3D
			if m3 == null or not m3.is_inside_tree() or not m3.visible or m3.global_position.distance_to(at) > FOOT_REACH or m3 in _f_src:
				continue
			for i in range(1, n):
				if _f_src[i] == null:
					_f_src[i] = m3
					_set_foot(i, "enemy" if g == Groups.ENEMY else "villager")
					break


func _set_foot(i: int, kind: String) -> void:
	var s: float = FOOT_SIZE[kind]
	_foot[i].size = Vector3(s, 0.9, s)
