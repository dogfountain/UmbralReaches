class_name BossArena
extends Node3D
## The sanctum of a holy place. Walk in (within `radius`, under `ceiling`) and, if its boss is not
## yet slain and its requirements are met, the gate behind you closes, the boss rises, and a bar
## shows at the top of the screen. Kill it and the gate opens, the reward appears, and the victory
## persists (Travel.bosses_slain). Fall (hollowed) and the arena resets: boss gone, gate open.

const BossThemes := preload("res://core/life/wildlife/boss_themes.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

@export var boss_id := ""
@export var title := "Boss"
@export var radius := 7.0
## The fight starts inside this (0: `radius`): a room that is a sanctum plus its yard (the Speaking Crown's skull and the
## siege yard round it) pulls at the sanctum, so a road through the yard does not wake the boss.
@export var pull_radius := 0.0
## An elliptical floor (the summit's deck): `radius` east-west, radius * depth_scale north-south (the floor audit and the
## boss's leash read it).
@export var depth_scale := 1.0
@export var ceiling := 6.0
@export var requires_bosses: Array[String] = []
## r36 Act II: the Founder's bells answered for before the fight wakes (the Ascended Warden).
@export var requires_bells := 0
@export var subtitle := ""
@export var max_rise := 1.6             ## audit: how much the floor may step (tiered arenas allow more)
## The bar's name from a phase on (phase -> name): the Warden's bar names him at phase III.
var phase_titles: Dictionary = {}
## When the wardens' bosses are missing, what each one is called in the "Nothing answers" line.
const HOLDS := {"thornwarden": "The Ring's heart", "bone_abbot": "The crypt's crown", "r37_anchoress": "The cliff's vow",
	"r37_hierarch": "The skull's voice"}       ## (only the keepers are required today: the other two for any arena that asks)
const LEAVE := 6.0          ## run this far past the edge and the fight is held (r35: it used to reset)
## false: the boss is built in the pull's frame as it was before (zz/perf_tour.gd --bosses --no-stage measures that)
static var staging := true
const WARM_STAGES := 5     ## BossKit.warm slices (the rig follows as the last step)
const WARM_GAP := 0.25      ## seconds between warm steps
const GATE_CLEAR := 1.5     ## metres past the gate line before the fight starts and the gate closes
const RING_CLEAR := 0.5     ## and inside the floor's edge, for a floor that a RingWard shuts (enclose): never on the wrong side of it

var boss_script: GDScript
var boss_at := Vector3.ZERO
var gate: Node3D = null                 ## optional barrier that closes during the fight (its line is tested)
var gates: Array[Node3D] = []           ## further arena-mouth barriers shut with it (r30: the Ossuary chapel arch)
var on_slain: Callable                  ## reward spawner, called once (also on load if slain)
## r34 raids: the room the fight changes (core/world/henge_raid.gd, summit_raid.gd). Optional methods:
## room_begin(boss) on the pull, room_reset() on a wipe, room_won() on the kill (r35: a walk-out holds the room frozen).
var room: Node = null
var last_emote := ""                    ## the last raid-warning line shown (tests read it)
var _emote_lbl: Label
var _emote_layer: CanvasLayer           ## its own layer: the r33 unit frames hide the bar layer, not this
var intro_turn := false                ## BossFrame: he rises with his back to the wanderer and turns to him inside the title's time
var frame_look := 0.7                  ## BossFrame: the share of his height the intro view aims at (higher seats him lower, under the name card)
var _emote_t := 0.0
var _title_due := false                 ## the name card is still to show (held while the boss's first-time scene plays)
var _emote_wait: Array = []             ## [[text, colour], ...] asked for while the title card is up: said in turn after it
const EMOTE_T := 5.0
const EMOTE_READ := 2.6                 ## seconds a waiting line stands before the next takes its place

var _boss: Enemy
var _staged: Enemy                    ## the boss built ahead of the pull (_stage_boss), asleep and hidden
var _active := false
var _bar_layer: CanvasLayer
var _bar: BossBar
var _bar_name: Label
var _phase_seen := 1


## The boss bar: crimson fill, a pale trail that lags behind it so each chunk you take stays
## readable, notches where the boss changes phase, and a flash when it does.
class BossBar extends Control:
	var max_value := 1.0
	var value := 1.0
	var marks: Array[float] = []        ## hp ratios where a phase begins
	var _trail := 1.0
	var _hold := 0.0
	var _flash := 0.0
	var _last := 1.0

	func phase_flash() -> void:
		_flash = 1.0

	func _process(delta: float) -> void:
		var r := clampf(value / maxf(max_value, 0.001), 0.0, 1.0)
		if r < _last - 0.0001:
			_hold = 0.35
		_last = r
		if _hold > 0.0:
			_hold -= delta
		else:
			_trail = move_toward(_trail, r, delta * 0.6)
		_trail = maxf(_trail, r)
		_flash = maxf(0.0, _flash - delta * 1.5)
		queue_redraw()

	func _draw() -> void:
		var fl := _flash * preload("res://ui/access.gd").flash()
		var w := size.x
		var h := size.y
		var r := clampf(value / maxf(max_value, 0.001), 0.0, 1.0)
		draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.02, 0.07, 0.85))
		draw_rect(Rect2(0, 0, w * _trail, h), Color(1.0, 0.85, 0.75, 0.55))
		draw_rect(Rect2(0, 0, w * r, h), Color(0.7, 0.14, 0.22).lerp(Color(1.6, 0.9, 1.8), fl))
		draw_rect(Rect2(0, 0, w * r, h * 0.3), Color(1.0, 0.45, 0.5, 0.35))
		for m in marks:
			var x := w * m
			draw_line(Vector2(x, -4), Vector2(x, h + 4), Color(0.95, 0.85, 1.0, 0.9), 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(x - 5, -6), Vector2(x + 5, -6), Vector2(x, 1)]), Color(0.95, 0.85, 1.0, 0.9))
		draw_rect(Rect2(0, 0, w, h), Color(0.5, 0.35, 0.7).lerp(Color(1.6, 1.0, 2.0), fl), false, 1.0 + fl * 2.0)


## (30 Nov: audit EN-4) A ward round the whole floor, for an arena with no wall to shut: the Anchoress's terrace (open at
## both ends, its scree skirt walkable in places) and the Speaking Crown's yard (its earthwork a low bank). Walk-outs held
## those two fights while the wanderer mended at a fire. A ring of the seals' light veils (ward_veil.gdshader, the
## summit ward's look) rises with the fight and lifts after it, like any BossArena gate (close / reopen / release). Built
## at its first close, when the wanderer stands in the room and the ground under the rim is loaded: one body, one mesh.
class RingWard extends Node3D:
	const VEIL := preload("res://core/world/ward_veil.gdshader")
	const SEG := 4.5            ## metres of rim per veil panel (a seal's own width) and per box of the wall
	const VEIL_H := 5.5         ## the veil's height over the ground under it
	const WALL_UP := 7.0        ## the wall's top over the higher end of its panel: no hop or Rift Step over it
	const WALL_DOWN := 1.5      ## and its foot under the lower end, so a dip in the rim leaves no gap to slip under
	var margin := 2.0           ## metres outside the arena's radius, on the floor's own scale (the boss is drawn back at +0.5; LEAVE is 6)
	var tint := Color(0.5, 0.3, 1.0)
	var _body: StaticBody3D
	var _vis: MeshInstance3D
	var _tw: Tween

	func close() -> void:
		if _body == null:
			_build()
		_body.collision_layer = Layers.WORLD | Layers.PROPS
		_body.process_mode = Node.PROCESS_MODE_INHERIT
		_vis.visible = true
		_vis.scale = Vector3(1.0, 0.02, 1.0)
		_move().tween_property(_vis, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
		Sfx.chime("boss", (p.global_position if p != null else global_position) + Vector3.UP, 0.0)

	## Built on the approach (BossArena._warm_step, in the physics window), not in the pull's frame (the rim's rays, a
	## box per panel and the mesh landed in the pull), inert until close(); the veil drawn once as a speck on the rim and
	## by the lens, so its pipelines (the room's light state and the lantern's) are made then too.
	func prebuild(cam: Camera3D) -> void:
		if _body != null:
			return
		_build()
		_body.collision_layer = 0
		_body.process_mode = Node.PROCESS_MODE_DISABLED
		var box := _vis.mesh.get_aabb()
		var tiny := Basis.IDENTITY.scaled(Vector3.ONE * (0.01 / maxf(box.get_longest_axis_size(), 0.01)))
		var at: Array[Vector3] = [global_position + Vector3(box.end.x, box.get_center().y, 0.0)]     # on the rim: the room's lights
		if cam != null:
			at.append(cam.global_position - cam.global_basis.z * 3.0)                                   # by the lens: the lantern's
		for p in at:
			var sp := MeshInstance3D.new()
			sp.mesh = _vis.mesh
			sp.material_override = _vis.material_override
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(sp)
			sp.global_transform = Transform3D(tiny, p - tiny * box.get_center())
			get_tree().create_timer(0.25, false, true).timeout.connect(sp.queue_free)

	func reopen() -> void:
		release()

	func release() -> void:
		if _body == null:
			return
		_body.collision_layer = 0
		_body.process_mode = Node.PROCESS_MODE_DISABLED
		var tw := _move()
		tw.tween_property(_vis, "scale", Vector3(1.0, 0.02, 1.0), 1.0)
		tw.tween_callback(func() -> void: _vis.visible = false)

	func _move() -> Tween:
		if _tw != null and _tw.is_valid():
			_tw.kill()
		_tw = create_tween()
		return _tw

	func _build() -> void:
		var a := get_parent() as BossArena
		var r := (a.radius if a != null else 10.0) + margin
		var ds := a.depth_scale if a != null else 1.0
		var n := maxi(16, ceili(TAU * r * sqrt((1.0 + ds * ds) * 0.5) / SEG))
		var space := get_world_3d().direct_space_state
		var pts: Array[Vector3] = []                   # the rim, local to the arena, each at the ground under it
		for i in n:
			var ang := TAU * float(i) / float(n)
			var q := Vector3(cos(ang) * r, 0.0, sin(ang) * r * ds)
			var w := global_position + q
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(w + Vector3.UP * WALL_UP, w + Vector3.DOWN * 12.0, Layers.WORLD))
			q.y = clampf((hit.position as Vector3).y - global_position.y, -10.0, WALL_UP - 1.0) if not hit.is_empty() else 0.0
			pts.append(q)
		_body = StaticBody3D.new()
		_body.collision_mask = 0
		add_child(_body)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in n:
			var p0 := pts[i]
			var p1 := pts[(i + 1) % n]
			var lo := minf(p0.y, p1.y) - WALL_DOWN
			var hi := maxf(p0.y, p1.y) + WALL_UP
			var flat := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(flat.length() + 0.6, hi - lo, 0.6)
			cs.shape = bs
			cs.transform = Transform3D(Basis(Vector3.UP, atan2(-flat.z, flat.x)), Vector3((p0.x + p1.x) * 0.5, (lo + hi) * 0.5, (p0.z + p1.z) * 0.5))
			_body.add_child(cs)
			var b0 := p0 + Vector3.DOWN * 0.4
			var b1 := p1 + Vector3.DOWN * 0.4
			var t0 := b0 + Vector3.UP * VEIL_H
			var t1 := b1 + Vector3.UP * VEIL_H
			for v: Array in [[b0, Vector2(0, 1)], [b1, Vector2(1, 1)], [t1, Vector2(1, 0)], [b0, Vector2(0, 1)], [t1, Vector2(1, 0)], [t0, Vector2(0, 0)]]:
				st.set_uv(v[1] as Vector2)
				st.add_vertex(v[0] as Vector3)
		_vis = MeshInstance3D.new()
		_vis.mesh = st.commit()
		_vis.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = VEIL
		m.set_shader_parameter(&"tint", Color(tint.r, tint.g, tint.b))
		_vis.material_override = m
		_vis.visible = false
		add_child(_vis)


## Shut the whole floor while the fight runs (RingWard), for a room with no mouth of its own to gate. `tint` is the veil's.
func enclose(tint: Color) -> void:
	var w := RingWard.new()
	w.name = "RingWard"
	w.tint = tint
	add_child(w)
	gates.append(w)
	_enclosed = true


var _enclosed := false


var _warned := false
var _warned_bells := -1
const QuestBookScript := preload("res://core/story/quest_book.gd")
const Acts := preload("res://core/story/acts.gd")
var _gate_said := ""                    ## the last gate line said (a new reason speaks again)
var _cast_bar: CastBar
var _cast_lbl: Label


## r33: the boss's cast under its bar (Enemy.cast_info): the name, a fill, gold when it can be broken,
## pale grey with a shield edge when it cannot.
class CastBar extends Control:
	var progress := 0.0
	var interruptible := false
	var shown := false

	func _draw() -> void:
		if not shown:
			return
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(0.04, 0.03, 0.05, 0.8))
		var col := Color(1.0, 0.72, 0.3) if interruptible else Color(0.62, 0.6, 0.66)
		draw_rect(Rect2(0, 0, w * clampf(progress, 0.0, 1.0), h), col)
		draw_rect(Rect2(0, 0, w, h), Color(0.95, 0.85, 0.6) if interruptible else Color(0.8, 0.8, 0.9), false, 1.0 if interruptible else 2.0)


static func make(host: Node3D, id: String, label: String, at: Vector3, r: float, script: GDScript, spawn_at: Vector3) -> BossArena:
	var a := BossArena.new()
	a.boss_id = id
	a.title = label
	a.radius = r
	a.boss_script = script
	a.boss_at = spawn_at
	a.name = "Arena_" + id
	host.add_child(a)
	a.global_position = at
	return a


func _ready() -> void:
	add_to_group(&"boss_arena")
	Events.hollowed.connect(_on_hollowed)
	Events.respawned.connect(func(_at: Vector3) -> void:
		if _wiped:
			_reset())
	Events.enemy_killed.connect(_on_killed)
	if Travel.bosses_slain.has(boss_id):
		call_deferred("_grant", false)


func _exit_tree() -> void:
	if _staged != null and is_instance_valid(_staged):
		_staged.queue_free()
	_staged = null


func slain() -> bool:
	return Travel.bosses_slain.has(boss_id)


## Metres from the middle on the floor's own scale: an elliptical floor (depth_scale) is a circle of `radius` here.
func _floor_dist(at: Vector3) -> float:
	return Vector2(at.x - global_position.x, (at.z - global_position.z) / depth_scale).length()


func _physics_process(_d: float) -> void:
	if _wiped:
		return                                   # he lies where he fell: put back when he wakes at the fire
	if not _active and _emote_layer != null:
		_tick_emote(_d)                          # the last words, fading after the kill (_on_killed keeps them)
		if _emote_t <= 0.0 or not is_instance_valid(_emote_lbl):
			_hide_bar()
	if _active:
		_tick_emote(_d)
		if is_instance_valid(_boss):
			_tick_cast()
			if _bar:
				_bar.max_value = float(_boss.max_hp)
				_bar.value = _boss.hp
				var ph: Variant = _boss.get("phase")
				var lbl := String(_boss.get_meta(&"phase_label", ""))
				var warded := _boss is Enemy and BossKit.is_warded(_boss as Enemy)
				# the name's colour only when the ward changes (leak audit: an override every frame of the fight)
				if _bar_name and int(get_meta(&"_ward_col", -1)) != int(warded):
					set_meta(&"_ward_col", int(warded))
					_bar_name.add_theme_color_override("font_color", Color(0.7, 0.8, 1.0) if warded else Color(0.92, 0.84, 1.0))
				if warded != bool(get_meta(&"_shown_ward", false)) and _bar_name:
					set_meta(&"_shown_ward", warded)
					set_meta(&"_shown_label", "?")            # forces the name to be rewritten below
				if lbl != String(get_meta(&"_shown_label", "")) and _bar_name:
					set_meta(&"_shown_label", lbl)        # r34: an intermission names itself on the bar
					_bar.phase_flash()
					_bar_name.text = "%s  ·  %s%s" % [_named().to_upper(), lbl if lbl != "" else ["", "I", "II", "III", "IV"][clampi(_phase_seen, 0, 4)], _ward_tag(warded)]
				if ph is int and int(ph) != _phase_seen:
					_phase_seen = int(ph)
					_bar.phase_flash()
					if _bar_name and lbl == "":
						_bar_name.text = "%s  ·  %s" % [_named().to_upper(), ["", "I", "II", "III", "IV"][clampi(_phase_seen, 0, 4)]]
			# the boss keeps to its sanctum: drawn back inside the ring if it strays out
			if _floor_dist(_boss.global_position) > radius + 0.5:
				var bd := _boss.global_position - global_position
				var back := Vector2(bd.x, bd.z / depth_scale).normalized() * (radius - 0.5)
				back.y *= depth_scale
				_boss.global_position = Vector3(global_position.x + back.x, _boss.global_position.y, global_position.z + back.y)
		var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
		if pl:
			if _floor_dist(pl.global_position) > radius + LEAVE or pl.global_position.y < global_position.y - 6.0:
				_hold_fight()                    # r35: a walk-out pauses the fight; it no longer resets it
		return
	if _held and _tick_rest(_d):
		return
	if slain():
		return
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null or (p is Player and (p as Player).is_hollowing()):
		return                                  # (a body on the floor woke a fresh great one over itself)
	var d := p.global_position - global_position
	var near := Vector2(d.x, d.z).length() < radius + 24.0 and absf(d.y) < radius + 24.0
	if not near:
		_gate_said = ""                         # walked away: a sealed room says why again on the next visit
		_warned = false
	# as tall as it is wide: the summit stair and the Ossuary's descent come in 30-40 m below or above the floor, and with
	# `ceiling + 8` the Warden and the Abbot were never warmed or staged before their pulls (1 Dec: built in the pull's frame)
	if not _warmed and near:
		_warmed = true                          # first-use costs of the boss's moves, paid while it is quiet
		var themes := get_tree().get_first_node_in_group(&"boss_themes") as BossThemes
		if themes != null:
			themes.prepare(boss_id)             # the theme's stems read or rendered on a thread, not at the pull
		Events.boss_warming.emit(StringName(boss_id))
		_warm_step(0)
	# a held fight takes up again anywhere on its floor (the Crown's pull is at the skull, but the fight is the whole yard:
	# a wanderer back in the yard and not at the skull found him frozen and blow-proof, his cast bar stuck)
	# Measured on the floor's own scale, and inside the line of a ward that shuts the floor (the Anchoress's terrace is 28 m
	# wide and 18 deep: a plain circle woke her with the wanderer still on the track, and her ward shut him out)
	var wake_r := radius if _held else (pull_radius if pull_radius > 0.0 else radius)
	if _enclosed:
		wake_r = minf(wake_r, radius - RING_CLEAR)
	if _floor_dist(p.global_position) > wake_r or d.y < -1.0 or d.y > ceiling:
		return
	if not _past_gate(p.global_position):
		return                                  # still on the stair outside: the gate must not shut in your face
	var gate_why := "" if _held else Acts.why_not(boss_id)    # the great ones in order, each a level and a gear check (core/story/acts.gd)
	if gate_why != "":
		if gate_why != _gate_said:
			_gate_said = gate_why
			Events.toast.emit(gate_why)
		return
	for b in requires_bosses:
		if not Travel.bosses_slain.has(b):
			if not _warned:
				_warned = true
				Events.toast.emit(nothing_answers(requires_bosses))
			return
	if requires_bells > 0:
		var rung := QuestBookScript.bells()
		if not QuestBookScript.peal_open(requires_bells):
			if not _warned or rung != _warned_bells:      # a bell answered while away lets the door speak again
				_warned = true
				_warned_bells = rung
				Events.toast.emit(no_peal(rung, requires_bells))
			return
	_begin()


## The boss's first-use costs, one slice per step a quarter second apart (BossKit.warm stages 0..4,
## then the rig), so the approach never takes them all in one frame.
func _warm_step(i: int) -> void:
	if not is_inside_tree() or slain():
		return
	var t0 := Time.get_ticks_usec()
	if i < WARM_STAGES:
		BossKit.warm(self, i, StringName(boss_id))
	elif i == WARM_STAGES:
		if not BossKit.warm_landed(StringName(boss_id)) and _land_waits < 40:
			_land_waits += 1                    # its model and maps are still loading on the threads: stage it a beat later
			get_tree().create_timer(WARM_GAP, false, true).timeout.connect(_warm_step.bind(i))
			return
		_stage_boss()                           # the boss itself, built now and held for the pull
	else:
		_stage_draw(i - WARM_STAGES - 1)        # its first draws (the pipelines), as a speck: by the lens, at home, far
	if i == WARM_STAGES + 2:
		for g in _all_gates():
			if g is RingWard:
				(g as RingWard).prebuild(get_viewport().get_camera_3d())
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	if ms > 4.0:
		print("BOSSWARM %s step %d %.1f ms" % [boss_id, i, ms])
	if i < WARM_STAGES + 3:
		get_tree().create_timer(WARM_GAP, false, true).timeout.connect(_warm_step.bind(i + 1))


## The boss built ahead of the pull (the pull used to be `new` + `add_child` + the rig, 10-17 ms, and 223 ms for the
## Thornwarden's first). It stands at its spawn, hidden, asleep (process off), out of the enemy group and off every
## collision layer, so nothing sees or hits it; `_begin` wakes it. The fight starts when it always did.
func _stage_boss() -> void:
	if not staging or _staged != null or _active or _held or boss_script == null or slain() or not is_inside_tree():
		return
	var e := boss_script.new() as Enemy
	if e == null:
		return
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.visible = false
	get_parent().add_child(e)
	e.global_position = boss_at
	e.remove_from_group(Groups.ENEMY)
	e.set_meta(&"staged_layer", e.collision_layer)
	e.set_meta(&"staged_mask", e.collision_mask)
	e.collision_layer = 0
	e.collision_mask = 0
	_staged = e


## The staged boss's first draw: a speck for a beat (a culled thing compiles nothing), then home again. The health plate
## is sized in metres by its shader, so it stays hidden for the beat. Each light state it is drawn under is a pipeline of
## its own (pipeline_warm.gd): `where` 0 is 3 m in front of the lens (the lantern's soft light on it), 1 at its own
## spawn (the room's lights and projectors, as in the fight), 2 at 20 m (out of the lantern's reach: plain).
func _stage_draw(where := 0) -> void:
	var e := _staged
	if e == null or not is_instance_valid(e) or _active:
		return
	var plate := e.get_node_or_null("HealthBar") as Node3D
	if plate != null:
		e.set_meta(&"staged_plate", plate.visible)
		plate.visible = false
	var cam := get_viewport().get_camera_3d()
	e.scale = Vector3.ONE * 0.01
	if where == 1 or cam == null:
		e.global_position = boss_at + Vector3.UP * 1.0
	else:
		e.global_position = cam.global_position - cam.global_basis.z * (3.0 if where == 0 else 20.0)
	e.visible = true
	get_tree().create_timer(WARM_GAP, false, true).timeout.connect(func() -> void:
		if is_instance_valid(e) and e == _staged:
			_stage_home(e))


## The speck goes back to its spawn, hidden, plate and scale as they were.
func _stage_home(e: Enemy) -> void:
	e.visible = false
	e.scale = Vector3.ONE
	e.global_position = boss_at
	e.reset_physics_interpolation()
	if e.has_meta(&"staged_plate"):
		var plate := e.get_node_or_null("HealthBar") as Node3D
		if plate != null:
			plate.visible = bool(e.get_meta(&"staged_plate"))
		e.remove_meta(&"staged_plate")


## A staged boss wakes: home, the layers and the group it was built with, the process on, visible. Null when there is none.
func _wake_staged() -> Enemy:
	var e := _staged
	_staged = null
	if e == null or not is_instance_valid(e) or not e.is_inside_tree():
		return null
	_stage_home(e)
	e.process_mode = Node.PROCESS_MODE_INHERIT
	e.collision_layer = int(e.get_meta(&"staged_layer", Layers.HURTBOX | Layers.PROPS))
	e.collision_mask = int(e.get_meta(&"staged_mask", Layers.WORLD))
	e.remove_meta(&"staged_layer")
	e.remove_meta(&"staged_mask")
	e.add_to_group(Groups.ENEMY)
	e.visible = true
	return e


func _named() -> String:
	var named := title
	for k: int in phase_titles:
		if _phase_seen >= k:
			named = String(phase_titles[k])
	return named


## r34 raids: the boss's emote line (BossKit.emote): large, warm, under the cast bar, for 5 s.
func emote(text: String, col := Color(1.0, 0.82, 0.45)) -> void:
	# one message at a time: while the name card is up (or still to come after the scene) the lines wait, and play after it
	last_emote = text                        # what was announced, from the moment it is asked for (the card only delays showing it)
	if _wiped:
		return                                # nobody is left standing to read it
	if card_up():
		_emote_wait.append([text, col])
		return
	_emote_wait.clear()                      # what comes now is worth more than what is still waiting
	_say(text, col)


## The name card is up, or still to come after the boss's first-time scene: no line can be read yet.
func card_up() -> bool:
	return _title_due or get_node_or_null("BossTitle") != null


func _say(text: String, col: Color) -> void:
	if _emote_lbl == null or not is_instance_valid(_emote_lbl):
		Events.toast.emit(text)
		return
	_emote_lbl.text = text
	_emote_lbl.add_theme_color_override("font_color", col)
	_emote_lbl.modulate.a = 1.0
	_emote_t = EMOTE_T


func _tick_emote(d: float) -> void:
	if _title_due and not Cine.scene_up():
		_show_title()                           # the scene has handed back (or was skipped): the card now
	if not _emote_wait.is_empty() and _emote_t <= EMOTE_T - EMOTE_READ and not card_up():
		var w: Array = _emote_wait.pop_front()
		_say(String(w[0]), w[1] as Color)
	if _emote_t <= 0.0 or _emote_lbl == null or not is_instance_valid(_emote_lbl):
		return
	_emote_t -= d
	_emote_lbl.modulate.a = clampf(_emote_t / 1.2, 0.0, 1.0)


## True once the wanderer is through the gate, on the arena's side of its line. A stair or ramp that
## curls round the outside can run inside `radius` (the henge's slantwise pilgrim stair did, 1-2 m
## below the terrace lip): starting the fight there closed the seal ahead of them and locked them out.
## Only a gate on the arena's rim is a line to cross; one far off (an outer door) is not tested.
func _past_gate(at: Vector3) -> bool:
	if gate == null or not is_instance_valid(gate):
		return true
	var g := gate.global_position
	var inward := global_position - g
	inward.y = 0.0
	if inward.length() < 0.5 or inward.length() > radius + 2.0:
		return true
	var rel := at - g
	rel.y = 0.0
	return rel.dot(inward.normalized()) > GATE_CLEAR


## "Nothing answers. The crypt's crown still holds below.": names what is still missing.
## r36: the summit door waits for a peal of the Founder's bells.
static func no_peal(rung: int, need: int) -> String:
	if rung == 0:
		return "Nothing answers. The door was hung to a bell, and no bell rings below."
	if rung >= need:
		return "Nothing answers. The door hears %d of the Founder's bells." % rung
	return "Nothing answers. The door hears %d of the Founder's bells. It wants %d." % [rung, need]


static func nothing_answers(req: Array) -> String:
	var missing: Array[String] = []
	for b in req:
		if not Travel.bosses_slain.has(String(b)):
			missing.append(String(HOLDS.get(String(b), "A seal")))
	if missing.is_empty():
		return "Nothing answers."
	if missing.size() == 1:
		return "Nothing answers. %s still holds below." % missing[0]
	return "Nothing answers. %s and %s still hold below." % [", ".join(missing.slice(0, missing.size() - 1)), missing[missing.size() - 1].to_lower()]


func _begin() -> void:
	if boss_script == null:
		return
	if _held and is_instance_valid(_boss):
		_resume_fight()
		return
	_active = true
	var t0 := Time.get_ticks_usec()
	var was_staged := _staged != null
	_boss = _wake_staged()
	if _boss == null:                           # no one approached (a fast travel into the room): built in the pull's frame
		_boss = boss_script.new() as Enemy
		get_parent().add_child(_boss)
	_boss.global_position = boss_at
	_boss.set_meta(&"boss_id", boss_id)
	_boss.set_meta(&"display_name", title)      # r33: Enemy.display_name() for the HUD
	Acts.tune(_boss, boss_id)                   # its place in the order: the first great one is a first fight
	var gw := Acts.gear_warning(boss_id)        # under-dressed for it: said once (the gear warns, it does not lock; fix_01_story.md, SYS-11)
	if gw != "" and not _gear_warned:
		_gear_warned = true
		Events.toast.emit(gw)
	for g in _all_gates():
		if g.has_method("close"):
			g.call("close")
	_show_bar()
	# the name card: now (BossFrame's rise), or as the boss's first-time scene hands back, never over the scene's shots (30 Nov:
	# camera audit CAM-29); the boss's own emote (on_engaged) waits for the card either way
	_title_due = true
	if room != null and is_instance_valid(room) and room.has_method("room_begin"):
		room.call("room_begin", _boss)
	if _boss.has_method("on_engaged"):
		_boss.call("on_engaged", self)
	Events.boss_engaged.emit(_boss, title)
	# the boss's name is a title in the encounter HUD's voice (BossTitle) and the view turns to him
	# (BossFrame) for the beat he rises; the hud's zone card waited out the fight and then drew late
	if not Cine.boss_intro(self, _boss):        # the first time per save a scene frames the rise (core/cine); every later one is the old view
		BossFrame.start(self, _boss, frame_look, intro_turn)
	if not Cine.scene_up():
		_show_title()
	Sfx.chime("boss", boss_at, 4.0)
	SpellFx.rift_in(boss_at)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("BOSSPULL %s %.1f ms (%s)" % [boss_id, ms, "staged" if was_staged else "built in the pull"])


func _on_killed(e: Node) -> void:
	if (not _active and not _held) or e != _boss:
		return
	_title_due = false
	_wiped = false                          # his last bolt landed as he fell: the kill stands
	if _held:
		_held = false                       # slain while held (a bolt in flight): finish the fight properly
		_freeze(false)
	_active = false
	# its summons fall with it (only the Abbot's own _die did this: the other four left theirs fighting on in a won arena,
	# and they are built unleashed, so they followed the wanderer out of it)
	for n in get_tree().get_nodes_in_group(Groups.ENEMY):
		var add := n as Enemy
		if add != null and add != _boss and add.get_meta(&"summoned_by", "__") == boss_id:
			(func() -> void: BossKit.fell(add)).call_deferred()
	# the death line (each _die emotes before Enemy._die emits this, in the same tick) stays up its 5 s: freeing its layer
	# here deleted it before a frame was drawn, so no one ever read a great one's last words (30 Nov: audit EN-2)
	_hide_bar(true)
	_open_gates()
	if room != null and is_instance_valid(room) and room.has_method("room_won"):
		room.call("room_won")
	Events.boss_slain.emit(boss_id)
	if boss_id != "ascended_warden":         # the Warden's fall is the story's beat (story.gd), not a toast
		Events.toast.emit("%s falls." % title)
	_grant(true)


func _grant(fresh: bool) -> void:
	if on_slain.is_valid():
		on_slain.call(fresh)


var _wiped := false                     ## the wanderer has fallen in this fight, and has not woken at the fire yet


## He falls: the great one stands over him, its red and its words taken back, until the screen is black and he is at the
## fire (Events.respawned, 0.9 s on). Put back at once, the boss blinked out over the body and a fresh one rose in the next
## tick, its gates, bar and name card with it.
func _on_hollowed() -> void:
	if not _active and not _held:
		return
	_wiped = true
	_title_due = false
	if is_instance_valid(_boss):
		BossKit.hold(_boss)
		_boss._ward_t = 5.0                      # and it begins nothing new over him (freed long before that runs out)
	_hide_bar()


func _reset() -> void:
	_wiped = false
	if not _active and not _held:
		return
	_active = false
	_held = false
	_warned = false
	_title_due = false
	_freeze(false)
	if is_instance_valid(_boss):
		_boss.queue_free()
	for e in get_tree().get_nodes_in_group(Groups.ENEMY):
		if (e as Node).has_meta(&"summoned_by") and (e as Node).get_meta(&"summoned_by") == boss_id:
			(e as Node).queue_free()             # its summons go with it
	_hide_bar()
	_open_gates()
	if room != null and is_instance_valid(room) and room.has_method("room_reset"):
		room.call("room_reset")
	get_tree().create_timer(2.0, false, true).timeout.connect(_stage_boss)       # the next pull is cheap too


# --- r35: a fight is never reset mid-way ---------------------------------------------------------
# Walking (or falling) out of the arena used to free the boss and bring a fresh one, at full health,
# on the next pull. Now the fight is held as it stands: the boss, its adds and the room are frozen,
# the gates open, the bar goes away, and the dark gathers on you again out there. Coming back in
# resumes it where it was. Only being hollowed resets a fight (Events.hollowed -> _on_hollowed, put back as he wakes: _reset),
# or a rest at a fire while it is held (_tick_rest).

var _warmed := false                   ## BossKit.warm has run for this arena
var _land_waits := 0                   ## warm steps the staging has waited for the boss's files (10 s at most)
var _held := false                     ## walked out mid-fight: boss, adds and room frozen as they were
var _gear_warned := false              ## Acts.gear_warning toasted once (a great one woken under-dressed)
var _held_modes: Dictionary = {}       ## node instance id -> its process_mode before the hold
var _held_solid: Array = []            ## the room's bodies kept solid through the hold


func is_held() -> bool:
	return _held


var _rest_t := -1.0                    ## the held fight's rest check (TickPhase), half a second

## (30 Nov: audit EN-4) A held fight is a pause, not a rest stop: a wanderer who mends at a fire (stands in a kindled
## fire's light, LightGrid.is_fire: the rest test) while it is held comes back to a great one gathered whole. The
## fight starts over as after a hollowing (_reset: the boss is staged afresh at full health and phase I, its adds and
## room put back). Every arena, gated or not: a fall off a terrace is a walk-out too. True when it reset.
func _tick_rest(d: float) -> bool:
	if _rest_t < 0.0:
		_rest_t = TickPhase.first(self, 0.5)
	_rest_t -= d
	if _rest_t > 0.0:
		return false
	_rest_t = TickPhase.next(_rest_t, 0.5)
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if pl == null or not LightGrid.is_fire(pl.global_position):
		return false
	Events.toast.emit("%s is whole again. The dark rested while you did." % title)
	_reset()
	return true


func _hold_fight() -> void:
	if not _active:
		return
	_active = false
	_held = true
	if is_instance_valid(_boss):
		BossKit.hold(_boss)                      # what was in the air, half wound up or on its bar is taken back
	_freeze(true)
	_hide_bar()
	_open_gates()
	Events.toast.emit("%s waits where you left it." % title)


func _resume_fight() -> void:
	_held = false
	_active = true
	_freeze(false)
	for g in _all_gates():
		if g.has_method("close"):
			g.call("close")
	_show_bar()
	Events.toast.emit("%s turns to you again." % title)


## Freeze (or thaw) the boss, everything it summoned, and its room.
func _freeze(on: bool) -> void:
	var nodes: Array[Node] = []
	if is_instance_valid(_boss):
		nodes.append(_boss)
	for e in get_tree().get_nodes_in_group(Groups.ENEMY):
		if (e as Node).has_meta(&"summoned_by") and (e as Node).get_meta(&"summoned_by") == boss_id:
			nodes.append(e)
	if room != null and is_instance_valid(room):
		nodes.append(room)
		if on:
			# its walls and stones stay solid: a body whose processing stops leaves the physics world unless told not to
			for b: StaticBody3D in room.find_children("*", "StaticBody3D", true, false):
				if b.can_process():
					b.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
					_held_solid.append(b)
	for n in nodes:
		var id := n.get_instance_id()
		if on:
			if not _held_modes.has(id):
				_held_modes[id] = n.process_mode
			n.process_mode = Node.PROCESS_MODE_DISABLED
			if n is Enemy:
				n.set_meta(&"arena_held", true)      # Enemy.take_hit ignores blows while held (an add shot awake came out after him alone)
		elif _held_modes.has(id):
			n.process_mode = int(_held_modes[id]) as Node.ProcessMode
			n.remove_meta(&"arena_held")
	if not on:
		_held_modes.clear()
		for b in _held_solid:                    # (once it runs again: set while it is stopped, the floor would leave from under him for a moment)
			if is_instance_valid(b):
				b.disable_mode = CollisionObject3D.DISABLE_MODE_REMOVE
		_held_solid.clear()


func _all_gates() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if gate and is_instance_valid(gate):
		out.append(gate)
	for g in gates:
		if is_instance_valid(g) and not out.has(g):
			out.append(g)
	return out


## Arena gates lift; a progression seal used as a gate goes back to its own state (WardSeal.reopen),
## it is never forced open by a reset.
func _open_gates() -> void:
	for g in _all_gates():
		if g.has_method("reopen"):
			g.call("reopen")
		elif g.has_method("release"):
			g.call("release")


## The bar's lock state while the boss turns every blow: what to do instead, when it says.
func _ward_tag(warded: bool) -> String:
	if not warded:
		return ""
	var hint := String(_boss.get_meta(&"ward_hint", ""))
	return "   [WARDED: %s]" % hint.to_upper() if hint != "" else "   [WARDED]"


func _show_bar() -> void:
	if is_instance_valid(_emote_layer):
		_emote_layer.queue_free()                   # last words still fading from a fight just ended
	_bar_layer = CanvasLayer.new()
	_bar_layer.layer = 40
	add_child(_bar_layer)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.position = Vector2(-320, 36)
	box.custom_minimum_size = Vector2(640, 0)
	_bar_layer.add_child(box)
	_bar_name = Label.new()
	_bar_name.text = title.to_upper()
	_bar_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_name.add_theme_color_override("font_color", Color(0.92, 0.84, 1.0))
	set_meta(&"_ward_col", 0)                       # a new bar starts unwarded in colour
	_bar_name.add_theme_font_size_override("font_size", 22)
	box.add_child(_bar_name)
	_bar = BossBar.new()
	_bar.custom_minimum_size = Vector2(640, 14)
	_bar.max_value = float(_boss.max_hp)
	_bar.value = _boss.hp
	if _boss.has_method("phase_marks"):
		for m: float in _boss.call("phase_marks"):
			_bar.marks.append(m)
	_phase_seen = 1
	box.add_child(_bar)
	_cast_lbl = Label.new()
	_cast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cast_lbl.add_theme_font_size_override("font_size", 16)
	_cast_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.7))
	box.add_child(_cast_lbl)
	_cast_bar = CastBar.new()
	_cast_bar.custom_minimum_size = Vector2(360, 8)
	_cast_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_cast_bar)
	# r34: the raid-warning line (BossKit.emote), WoW's boss emote: big, warm, fading; on its own layer
	# under the boss frame (the r33 unit frames hide _bar_layer and draw their own boss plate)
	_emote_layer = CanvasLayer.new()
	_emote_layer.layer = 41
	add_child(_emote_layer)
	_emote_lbl = Label.new()
	_emote_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_emote_lbl.position = Vector2(-450, 196)   # its own band: under the bar and the boss frame's row of afflictions (to y 195), over the name card's row (the card has faded by then), above where his head may rise (BossFrame.TOP_LIMIT)
	_emote_lbl.size = Vector2(900, 60)
	_emote_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_emote_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_emote_lbl.custom_minimum_size = Vector2(900, 0)
	_emote_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_emote_lbl.add_theme_font_size_override("font_size", 21)
	_emote_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02, 0.9))
	_emote_lbl.add_theme_constant_override("outline_size", 6)
	_emote_lbl.text = " "
	_emote_lbl.modulate.a = 0.0
	_emote_layer.add_child(_emote_lbl)
	if has_meta(&"_shown_label"):
		remove_meta(&"_shown_label")


func _tick_cast() -> void:
	if not is_instance_valid(_cast_bar) or not _bar_layer.visible:
		return                                  # (the unit frames hide this layer and draw the cast on their own boss plate)
	var c := _boss.cast_info()
	if c.is_empty():
		if _cast_bar.shown:
			_cast_bar.shown = false
			_cast_lbl.text = " "
			_cast_bar.queue_redraw()
		return
	_cast_bar.shown = true
	_cast_bar.progress = float(c.progress)
	_cast_bar.interruptible = bool(c.interruptible)
	var line := String(c.name) + ("" if bool(c.interruptible) else "  (cannot be broken)")
	if line != _cast_lbl.text:
		_cast_lbl.text = line
		_cast_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55) if bool(c.interruptible) else Color(0.82, 0.8, 0.88))
	_cast_bar.queue_redraw()


func _hide_bar(keep_words := false) -> void:
	if is_instance_valid(_bar_layer):
		_bar_layer.queue_free()
	_bar_layer = null
	if keep_words and _emote_t > 0.0 and is_instance_valid(_emote_lbl):
		return                  # (30 Nov: audit EN-2) a great one's last words outlive its bar; _physics_process frees them when read
	if is_instance_valid(_emote_layer):
		_emote_layer.queue_free()
	_emote_layer = null
	_emote_lbl = null
	_emote_t = 0.0
	_emote_wait.clear()


func _show_title() -> void:
	_title_due = false
	BossTitle.show_for(self, title, subtitle)


## Audit hook: the arena floor must be walkable and flat enough, the boss spawn clear.
func audit() -> Array[String]:
	var out: Array[String] = []
	var space := get_world_3d().direct_space_state
	var lo := INF
	var hi := -INF
	for i in 12:
		var a := TAU * float(i) / 12.0
		for rr: float in [0.0, radius * 0.5, radius * 0.85]:
			var p := global_position + Vector3(cos(a) * rr, 0, sin(a) * rr * depth_scale)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 4.0, Layers.WORLD))
			if hit.is_empty():
				out.append("%s: no floor at %s" % [boss_id, p.snapped(Vector3.ONE * 0.1)])
				continue
			lo = minf(lo, (hit.position as Vector3).y)
			hi = maxf(hi, (hit.position as Vector3).y)
	if hi - lo > max_rise:
		out.append("%s: floor varies %.2f m" % [boss_id, hi - lo])
	var cap := CapsuleShape3D.new()
	cap.radius = 0.9
	cap.height = 3.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, boss_at + Vector3.UP * 1.7)
	q.collision_mask = Layers.WORLD | Layers.PROPS
	if not space.intersect_shape(q, 1).is_empty():
		out.append("%s: boss spawn %s is inside geometry" % [boss_id, boss_at.snapped(Vector3.ONE * 0.1)])
	return out
