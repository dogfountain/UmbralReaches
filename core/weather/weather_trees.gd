extends Node
## STRUCK TREES (weather_bolts.gd; Luke: "dry lightning striking a tree (it splits, burns and smokes)"). A lookup grid over
## RealmFlora.trees, built a slice a frame (no hitch), finds the tallest tree near a strike; a struck tree takes the bolt at its crown,
## throws splinters and sparks, then burns for most of a minute: flames licking up the crown, a smoke column, a fire's light (a WxState
## local light, rendered through the lighting's budget). At most three burn at once. Child of the bolts; load by path.

const WxState := preload("res://core/weather/wx_state.gd")
const NightFx := preload("res://core/world/night_life/night_fx.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const LeafFall := preload("res://core/weather/leaf_fall.gd")
const TREE_CELL := 32.0                      ## the lookup grid (m)
const BURNING := 3                           ## trees burning at once at most
## the same burst options the bolts throw (Vfx pools an emitter per colour and options: warmed by the bolts)
const FRAGMENTS := {"count": 34, "life": 2.2, "speed": Vector2(7.0, 19.0), "size": 0.16, "gravity": -9.0, "spread": 65.0, "damping": 0.25, "trail": 0.35}
const DEBRIS := {"count": 40, "life": 2.0, "speed": Vector2(6.0, 17.0), "size": 0.35, "gravity": -9.5, "spread": 60.0, "damping": 0.3, "additive": false}
const SMOKE := {"count": 22, "life": 7.0, "speed": Vector2(2.0, 7.0), "size": 5.0, "gravity": 1.1, "spread": 22.0, "damping": 0.7, "additive": false}
const COL_SMOKE := Color(0.16, 0.145, 0.135, 0.55)

var bolts: Node
var leaves: Node3D                          ## what comes down out of the crowns (leaf_fall.gd)
var rng := RandomNumberGenerator.new()
var _tree_grid := {}                        ## Vector2i cell -> PackedInt32Array of RealmFlora.trees indices (built in slices)
var _tree_i := 0
var _burning: Array[Dictionary] = []        ## struck trees on fire: {top, base, h, t, life, tick, smoke, key, light}


func setup(b: Node) -> void:
	name = "StruckTrees"
	bolts = b
	rng.seed = 7151
	leaves = LeafFall.new()
	add_child(leaves)
	leaves.setup(self, LightingQuality.tier())


func step(dt: float) -> void:
	_index()
	_burn(dt)


## The struck trees burning now: {top, base, h, t, life, ...} (read, not changed: weather_voices.gd hears them, the bolts keep stepping).
func burning() -> Array[Dictionary]:
	return _burning


# --- the grid and the strikes ------------------------------------------------------------------------------------------------------

## The lookup grid over RealmFlora.trees, built a slice per frame (1500 trees) once the Realm's flora exists: no hitch.
func _index() -> void:
	var tr: Array = Flora.trees
	if _tree_i >= tr.size():
		return
	var end := mini(_tree_i + 1500, tr.size())
	for i in range(_tree_i, end):
		var b: Vector3 = (tr[i] as Array)[0]
		var c := Vector2i(floori(b.x / TREE_CELL), floori(b.z / TREE_CELL))
		var arr: PackedInt32Array = _tree_grid.get(c, PackedInt32Array())
		arr.append(i)
		_tree_grid[c] = arr
	_tree_i = end


## How many trees the grid holds so far.
func count() -> int:
	return _tree_i


## The tallest tree within r of p (an index into RealmFlora.trees), -1 when none.
func near(p: Vector2, r: float) -> int:
	var best := -1
	var best_h := 0.0
	for i in within(p, r):
		var h := float((Flora.trees[i] as Array)[3])
		if h > best_h:
			best_h = h
			best = i
	return best


## Every tree whose foot lies within r of p (indices into RealmFlora.trees; shelter.gd stamps their crowns).
func within(p: Vector2, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c0 := Vector2i(floori((p.x - r) / TREE_CELL), floori((p.y - r) / TREE_CELL))
	var c1 := Vector2i(floori((p.x + r) / TREE_CELL), floori((p.y + r) / TREE_CELL))
	var tr: Array = Flora.trees
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var arr: Variant = _tree_grid.get(Vector2i(cx, cz))
			if arr == null:
				continue
			for i: int in arr:
				if i < tr.size():
					var b: Vector3 = (tr[i] as Array)[0]
					if Vector2(b.x, b.z).distance_to(p) < r:
						out.append(i)
	return out


## Lightning finds tree `i` (RealmFlora.trees): the bolt to its crown, the trunk split with a burst of splinters and sparks, then it
## burns: flames licking up the crown, a smoke column leaning on the wind, a fire's light (a local light) for most of a minute.
## The strike's ground is the tree's foot (30 Nov, WX-14: the crown was passed as the ground, so the 7 m scorch disc hung flat in the
## leaves for 70 s and the grass fire burned up there, out of reach); only the bolt itself ends at the crown. Its crackle is
## weather_voices.gd's (the nearest burning things are heard).
func strike(i: int, col: Color) -> void:
	var t: Array = Flora.trees[i]
	var base: Vector3 = t[0]
	var h := float(t[3])
	var top := base + Vector3(0, h * 0.92, 0)
	bolts.strike(base, col, {"fire": true, "crown": top})
	Vfx.burst(base + Vector3(0, h * 0.55, 0), Color(2.2, 1.4, 0.6), FRAGMENTS)
	Vfx.burst(base + Vector3(0, h * 0.45, 0), Color(0.2, 0.15, 0.1, 1.0), DEBRIS)
	leaves.shake(base, 40)
	if _burning.size() >= BURNING:
		WxState.set_local(String(_burning[0].key), {})
		_burning.remove_at(0)
	_burning.append({"top": top, "base": base, "h": h, "t": 0.0, "life": rng.randf_range(40.0, 60.0), "tick": 0.0, "smoke": 0.0, "key": "tree%d" % bolts.strikes, "light": {}})


func _burn(dt: float) -> void:
	var i := _burning.size() - 1
	while i >= 0:
		var b := _burning[i]
		b.t = float(b.t) + dt
		var life := float(b.life)
		if float(b.t) >= life:
			WxState.set_local(String(b.key), {})
			_burning.remove_at(i)
			i -= 1
			continue
		var k := smoothstep(0.0, 3.0, float(b.t)) * (1.0 - smoothstep(life * 0.7, life, float(b.t)))
		var h := float(b.h)
		var base: Vector3 = b.base
		b.tick = float(b.tick) - dt
		if float(b.tick) <= 0.0:
			b.tick = TickPhase.next(float(b.tick), 0.22)          # its phase kept (the periodic-tick rule: umbral-donts)
			var y := h * rng.randf_range(0.45, 0.95)
			var r := h * 0.12
			NightFx.burst(base + Vector3(rng.randf_range(-r, r), y, rng.randf_range(-r, r)), Color(2.2, 0.85, 0.25), "kindle", Vector3.UP, clampf(k, 0.2, 1.0))
		b.smoke = float(b.smoke) - dt
		if float(b.smoke) <= 0.0:
			b.smoke = TickPhase.next(float(b.smoke), 1.4)
			Vfx.burst(base + Vector3(0, h, 0), COL_SMOKE, SMOKE)
		var bl: Dictionary = b.light
		bl.pos = base + Vector3(0, h * 0.7, 0)
		bl.color = Color(1.0, 0.5, 0.18)
		bl.energy = 4.0 * k * (0.8 + 0.2 * sin(float(b.t) * 13.0))
		bl.range = 14.0 + h * 0.6
		WxState.set_local(String(b.key), bl)
		i -= 1


