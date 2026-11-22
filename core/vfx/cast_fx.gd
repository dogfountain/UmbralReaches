extends RefCounted
## Cast feedback in layers, shared by every skill and staff art, built the way modern action games
## build their abilities: a hard white-hot flash on the very frame something happens, a fast thin
## shockwave with a slower, softer one behind it, sharp sparks with streaks, slower embers that hang
## and drift, a dark puff for weight, a light that blooms and dies, and the camera punched by how
## close it was. Each piece takes the skill's own HDR colour; the white-hot core is shared, so every
## skill reads as one family. Bursts keep fixed presets (only the colour and `ratio` vary: see
## Vfx.burst on preset growth). Everything frees itself.
## Load by path (no class_name): const CastFx := preload("res://core/vfx/cast_fx.gd")

const WHITE_HOT := Color(3.4, 3.2, 3.6)
const SMOKE := Color(0.035, 0.025, 0.05, 0.7)
const DEBRIS := Color(0.09, 0.08, 0.085, 1.0)
const DUST := Color(0.2, 0.18, 0.2, 0.45)


## The staff head as a spell leaves it: a star, a tight white ring and a wider coloured one along the
## shot, a cone of sparks thrown after it, a light. `big` for the Lance and other heavy casts.
static func muzzle(at: Vector3, dir: Vector3, col: Color, big := false) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	Vfx.impact(at, col, d, big)
	Vfx.ring(at + d * 0.12, 0.42 if big else 0.26, WHITE_HOT, 0.1, 0.05, d, 1.4)
	Vfx.ring(at + d * 0.3, 0.95 if big else 0.55, col, 0.22, 0.09, d, 1.0)
	Vfx.burst(at, col, {"count": 22, "life": 0.28, "speed": Vector2(5.0, 11.0), "size": 0.035, "dir": d, "spread": 16.0,
		"gravity": 0.0, "damping": 3.0, "trail": 0.06, "ratio": 1.0 if big else 0.55})
	Vfx.light(at, col, 3.6 if big else 2.2, 5.5 if big else 4.0, 0.12, 3)


## A blow or a shot landing on something: the flash and the sparks thrown off the surface (`n`), a
## ring on it, embers that drift up after, a puff of smoke. `k` 0.3 (a held trigger's small pops)
## to 1.5 (a finisher).
static func hit(at: Vector3, n: Vector3, col: Color, k := 1.0) -> void:
	var nn := n.normalized() if n.length_squared() > 0.0001 else Vector3.UP
	var r := clampf(k, 0.2, 1.0)
	Vfx.impact(at, col, nn, k >= 1.0)
	Vfx.ring(at + nn * 0.04, 0.25 + 0.45 * k, WHITE_HOT, 0.09, 0.04, nn, 1.3)
	Vfx.burst(at, col, {"count": 16, "life": 1.1, "speed": Vector2(0.3, 1.4), "size": 0.03, "gravity": 0.9, "radius": 0.2,
		"turbulence": true, "ratio": r})
	Vfx.burst(at + nn * 0.1, SMOKE, {"count": 6, "life": 0.7, "speed": Vector2(0.3, 1.0), "size": 0.35, "gravity": 0.5,
		"radius": 0.15, "additive": false, "ratio": r})


## Something driven into the ground at `feet` (a staff butt, a heavy, a detonation): a white
## shockwave racing out ahead of a slower coloured one, debris thrown up and falling, a dust skirt
## rolling out, a spark fountain, a light, and the camera punched by distance. `power` 0.3..1.
static func slam(feet: Vector3, radius: float, col: Color, power := 1.0) -> void:
	var p := clampf(power, 0.3, 1.0)
	Vfx.ring(feet + Vector3.UP * 0.06, radius * 0.7, WHITE_HOT, 0.16, 0.06, Vector3.UP, 1.6)
	Vfx.ring(feet + Vector3.UP * 0.08, radius * 1.05, col, 0.5, 0.18, Vector3.UP, 1.0)
	Vfx.burst(feet + Vector3.UP * 0.1, DEBRIS, {"count": 26, "life": 0.9, "speed": Vector2(2.5, 6.5), "size": 0.06,
		"gravity": -12.0, "dir": Vector3.UP, "spread": 60.0, "radius": 0.4, "additive": false, "ratio": p})
	Vfx.burst(feet + Vector3.UP * 0.15, DUST, {"count": 18, "life": 1.1, "speed": Vector2(1.5, 3.5), "size": 0.5,
		"gravity": 0.25, "damping": 3.5, "ring": 0.5, "dir": Vector3.UP, "spread": 88.0, "additive": false, "ratio": p})
	Vfx.burst(feet + Vector3.UP * 0.1, col, {"count": 32, "life": 0.6, "speed": Vector2(4.0, 9.5), "size": 0.035,
		"gravity": -9.0, "dir": Vector3.UP, "spread": 40.0, "trail": 0.07, "ratio": p})
	Vfx.light(feet + Vector3.UP * 0.5, col, 5.0 * p, radius * 2.2, 0.35, 3)
	kick_near(feet, 0.7 * p, 10.0)


## The staff head's path through a swing as a glowing smear with a white-hot leading edge.
## `pts`: the path, oldest first (CharacterRig.staff_arc()).
static func swipe(pts: PackedVector3Array, col: Color, big := false) -> void:
	if pts.size() < 3:
		return
	Vfx.ribbon(pts, 0.03, 0.24 if big else 0.15, Color(col.r, col.g, col.b, 0.85), 0.22 if big else 0.16)
	Vfx.ribbon(pts, 0.01, 0.06, Color(WHITE_HOT.r, WHITE_HOT.g, WHITE_HOT.b, 0.9), 0.1)


## A column of light rising from something planted (a ward, a well catching fire).
static func pillar(feet: Vector3, col: Color, height := 4.0) -> void:
	Vfx.burst(feet + Vector3.UP * 0.1, col, {"count": 40, "life": 0.7, "speed": Vector2(6.0, 12.0), "size": 0.04,
		"gravity": 0.0, "damping": 2.0, "dir": Vector3.UP, "spread": 5.0, "radius": 0.3, "trail": 0.12})
	Vfx.ring(feet + Vector3.UP * 0.06, 0.9, WHITE_HOT, 0.14, 0.05, Vector3.UP, 1.4)
	Vfx.light(feet + Vector3.UP * height * 0.4, col, 4.0, height * 1.8, 0.45, 3)


## The camera punch for an effect, falling off with the player's distance from it.
static func kick_near(at: Vector3, amount: float, rng: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var p := tree.get_first_node_in_group(Groups.PLAYER) as Player
	if p == null:
		return
	var d := p.global_position.distance_to(at)
	if d < rng:
		p.kick(amount * (1.0 - d / rng))
