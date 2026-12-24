extends Node
## Every light in the night, governed in one place (Luke, 9 Nov: "do we have a fully globalised lighting system").
## LightPolicy holds the rules (class, distance fade, fog energy, who may cast, the brightness table); this node makes
## sure every light gets them, including the ~17 builders that never called it (bosses, rares, events, seals, mirrors,
## the watch, the grapple anchor) and anything spawned after the Realm's build.
##   1 GOVERN: a Light3D entering the world is classified at the end of its frame (builders set their metas just after
##     add_child). A light with no distance fade gets its class's fade, shadows follow the class policy (only the moon
##     and the hero window spots may cast, plus the one fire below), and a light a builder already put through the
##     table is left as tuned. A light with no `base` keeps its authored energy: governing never re-brightens.
##   2 BUDGET: of the local lights (lamps, window shafts, fills, glimmers, braziers, the Realm's own), only the nearest
##     BUDGET[detail] stay lit. The rest fade out through their own distance fade (over CUT_S, so nothing pops; 24 Dec) and,
##     once fully faded, the renderer skips them. Braziers count as nearer than they are (they are
##     the gameplay lights). Four lights on every window of a village (a Cursor pass, 9 Nov) can't happen again.
##   3 FIRE SHADOW: on high shadows (any detail), the nearest fire (a lit brazier, a camp, outpost or hearth fire)
##     within FIRE_SHADOW_R casts a shadow
##     (one dual-paraboloid map at most), its opacity eased in and out as the nearest one changes.
##   4 BOUNCE (24 Nov lighting pass): the nearest few lit fires and lit windows each get a faint, wide, shadowless
##     bounce light (class "bounce" in LightPolicy's table), warm amber tinted by the source, pooled and eased in and
##     out (LightingQuality.BOUNCE_N by tier: 0 / 2 / 4 lights), so a fire lights the people and walls round it like
##     a fire. It follows its source's flicker. Chosen in the budget pass, eased per frame (4 lights at most).
##     HAZE (24 Nov AAA pass): each bounce slot whose source is an OUTDOOR fire also carries a soft ellipsoid FogVolume (warm-neutral
##     albedo, LightingQuality.FIRE_HAZE_D by tier), so the fire's own light scatters into a halo of smoke and night air round it,
##     eased with the slot. The world's fog albedo stays dark (every other light's haze is tuned for it); only round a fire is
##     the air bright enough to carry its light.
##   5 CONTACT: contact_ao.gd's pooled blob decals (trunks, rocks, the wanderer and folk), attached from here.
##   6 MOON global: `moon_dir_w` (toward the moon, world) for the characters' moon-side rim, set when it moves.
##   8 CALM AO (28 Nov): SSAO and SSIL eased in on High while no foe is awake near the wanderer (core/world/calm_ao.gd). OFF since
##     30 Nov (the visuals audit, VIS-3): Luke cut SSAO on 14 Nov, SSIL is +2.8-5.6 ms, either one brings back the macOS depth
##     pre-pass (DECISIONS.md, 16 Nov), the shading changed with combat, and most of what it added sat under the grade's black crush.
##     `--calm-ao` attaches it for a Mac A/B that prices it; nothing else does.
##   7 PANES (28 Nov): the nearest lit windows (shaft lights kept by the budget) each get a pooled OmniLight3D just out of
##     the pane (core/world/pane_glow.gd): it lights the sill, the wall and a face that comes near. (It was an AreaLight3D, new in
##     Godot 4.7, until W28, 2 Dec: on Metal a lit area light drew the screen tiles it touched as black/white static.)
## Attached by world/main.gd. Load by path (no class_name). `--no-light-director` to A/B.

const TickPhase := preload("res://core/util/tick_phase.gd")
const RL := preload("res://core/world/realm/realm_land.gd")     ## the ground's height under a fire (the bounce sits on it)
const NodeHooks := preload("res://core/util/node_hooks.gd")
const PaneGlow := preload("res://core/world/pane_glow.gd")   ## 7 PANES (28 Nov): the nearest lit windows' soft area light
const BUDGET := [14, 24, 36]                ## local lights kept lit, by Settings.detail
const BUDGETED := [&"lamp", &"shaft", &"fill", &"hero_fill", &"glimmer", &"beacon", &"realm", &"river"]
const PRIORITY := {&"beacon": 0.6, &"shaft": 0.9, &"lamp": 1.0, &"hero_fill": 1.0, &"realm": 1.0, &"fill": 1.15,
	&"glimmer": 1.2, &"river": 1.3}          ## distance multipliers: lower = kept first
const CUT_S := 0.6                          ## s a light the budget cuts (or gives back) takes to fade (24 Dec: its fade start moved at
                                            ## 60 m/s through an 8 m fade, so a window or a candle went out in 0.13 s: a pop)
const KEEP := 0.9                           ## a kept light's score, a casting fire's distance: a light must be this much nearer to take
                                            ## its place (24 Dec: two at the line swapped with every step the camera took)
const TICK := 0.2                           ## s between budget passes
const SLICES := 6                           ## frames a pass is spread over (~500 lights in one frame was a 0.4-0.6 ms spike)
const FIRE_SHADOW_R := 14.0                 ## m: the nearest lit brazier this close casts
## (FIRE_SHADOW_IN, a linear 2.5/s, was replaced 24 Nov by FIRE_SHADOW_OUT's exponential ease below)

var _lights: Array[Light3D] = []            ## budgeted lights
var _own := {}                              ## light -> its own fade start (what a kept light eases back to)
var _prio := {}                             ## light -> PRIORITY multiplier
var _cut := {}                              ## light -> true while the budget cuts it
var _moving := {}                           ## light -> true while its fade start is easing (only these are touched a frame)
var _phase := {}                            ## light -> 0 lit .. 1 cut, where its fade stands (absent: lit)
var _best: Light3D = null                   ## the nearest lit brazier in reach (the budget pass finds it)
var _t := 0.0
var _sweep := -1                            ## the next light the pass under way looks at (-1: none)
var _cand: Array = []                       ## the pass's lights in reach so far: [distance x priority, light, distance]
var _fire: Light3D = null
var _stats := Vector3i.ZERO                 ## governed, budgeted in range, cut
var _no_fire := "--no-fire-shadow" in OS.get_cmdline_user_args()   ## A/B
const BOUNCE_COLOR := Color(1.0, 0.6, 0.3)  ## 24 Nov: what a fire's light turns to after a bounce off stone and earth (warm amber)
const BOUNCE_MIX := 0.5
const BOUNCE_ROOM := 2.2                    ## x a fire's bounce in a room, at most ...
const BOUNCE_ROOM_E := 1.0                  ## ... and up to this energy (the Keg's great hearth is near it already)
const BOUNCE_FAR := 26.0                    ## m: the widest wash (a great brazier's; the Drowned Tower's window asked for 40)
const BOUNCE_EASE := 1.1                    ## per second a bounce light's weight moves (0.9 s in or out)
const FIRE_SHADOW_OUT := 2.2                ## 1/s: the fire shadow's exponential ease in and out (24 Nov: was a linear 2.5/s, a visible pop)
const FIRE_SHADOW_MAX := 0.85
const HAZE_SIZE := Vector3(11.0, 6.0, 11.0) ## m: a fire's halo of air (an ellipsoid, its edge faded all the way in)
const HAZE_LIFT := Vector3(0.0, 1.2, 0.0)   ## over the flame light: the smoke rises
const HAZE_ALBEDO := Color(0.62, 0.56, 0.5) ## smoke and night air: warm-neutral, so it takes the fire's own colour
const MOON_TICKS := 5                       ## budget passes between moon_dir_w writes
var _bnc: Array[OmniLight3D] = []           ## the bounce pool
var _haze: Array[FogVolume] = []            ## slot -> its haze volume (24 Nov AAA pass)
var _hazed := PackedByteArray()             ## slot -> 1 while its source is an outdoor fire
var _bsrc: Array = []                       ## slot -> the light it follows (or null)
var _bk := PackedFloat32Array()             ## slot -> weight 0..1
var _bwant := PackedFloat32Array()          ## slot -> 0 or 1
var _bgain := PackedFloat32Array()          ## slot -> a room fire's gain (BOUNCE_ROOM), else 1
var _bwork: Array = []                      ## scratch: the sources picked this pass
var _bactive := 0
var _bholder: Node3D = null
var _panes: PaneGlow = null
var _moon: DirectionalLight3D = null
var _moon_last := Vector3.ZERO
var _moon_n := 0
var _fire_prev := {}                        ## the fire light -> [light_size, shadow_blur] before it cast (restored when it stops)
var _hazed_fires: Array = []                ## camp / hearth fires given the tier's FIRE_HAZE (set again on a preset change)
var _bpos := PackedVector3Array()           ## slot -> where its source stood when the bounce was placed


static func attach(root: Node) -> void:
	if root.has_meta(&"light_director") or "--no-light-director" in OS.get_cmdline_user_args():
		return
	root.set_meta(&"light_director", true)
	var d := (load("res://core/world/light_director.gd") as GDScript).new() as Node
	d.name = "LightDirector"
	root.add_child(d)


func _ready() -> void:
	_t = TickPhase.first(self, TICK)
	NodeHooks.watch(self, &"Light3D", _on_added)      # one node_added hook for the tree (perf audit PERF-8)
	Settings.changed.connect(_on_settings, CONNECT_DEFERRED)     # (deferred: after the zone's own settings pass, which this node beats to the signal)
	for n in get_tree().root.find_children("*", "Light3D", true, false):
		_on_added(n)
	_build_bounce()
	_panes = PaneGlow.new()
	_panes.build(self)
	if "--calm-ao" in OS.get_cmdline_user_args():
		add_child((load("res://core/world/calm_ao.gd") as GDScript).new())    # 8 SSAO + SSIL on High out of fights: an A/B only (see the header)
	(load("res://core/world/contact_ao.gd") as GDScript).new().attach_to(self)
	add_child((load("res://core/world/night_air.gd") as GDScript).new() as Node)     # canopy haze, cloud shadows, the weather's light


func _on_added(n: Node) -> void:
	if n is Light3D and not (n is DirectionalLight3D):
		_govern_later.call_deferred(weakref(n))


func _govern_later(w: WeakRef) -> void:
	var l := w.get_ref() as Light3D
	if l == null or not l.is_inside_tree():
		return
	# (`ld_gov` is true on a light that opts out, else the id of the light it was written on: most of the night's fires are
	# duplicate()s of another, and a copy carries its source's metas)
	var gov: Variant = l.get_meta(&"ld_gov", 0)
	if gov is bool or gov == l.get_instance_id():
		return
	l.set_meta(&"ld_gov", l.get_instance_id())
	_stats.x += 1
	var raw := not l.has_meta(&"light_class")
	var kind := LightPolicy.classify(l)
	if kind == &"player_lantern" or kind == &"player_orb" or kind == &"moon":
		return                                   # the wanderer's own lights: LightPolicy set them; never cut
	var faded := l.distance_fade_enabled
	if not faded:
		LightPolicy.apply_fade(l)               # (an authored fade stays as it is)
	if (kind == &"prop" or (raw and kind == &"fill")) and not _under_enemy(l) and LightPolicy.lift_warm(l):
		if raw:
			kind = &"realm"
			l.set_meta(&"light_class", kind)
		if not faded:
			l.distance_fade_begin = LightPolicy.REALM_FADE_BEGIN
			l.distance_fade_length = LightPolicy.REALM_FADE_LEN
	if l.has_meta(&"fire") and kind != &"beacon":
		# 24 Nov: a camp / hearth fire lights a faint haze halo (Interiors.light zeroed every lamp's: a floating sphere near the
		# camera); LightingQuality.FIRE_HAZE by tier, well under a beacon's 0.45, so no 3-6 m "pink ball"
		l.light_volumetric_fog_energy = LightingQuality.FIRE_HAZE[LightingQuality.tier()]
		_hazed_fires.append(l)
	if not (kind == &"hero" and l.shadow_enabled):
		LightPolicy.apply_shadows(l)            # one shadow policy for every light
	_vol.append(l)
	if kind in BUDGETED and not _under_enemy(l):
		_own[l] = l.distance_fade_begin
		# a room's key lights can ask to be kept first (meta ld_prio, the distance multiplier): in the Bone Abbot's hall the
		# hundred candle clusters near the camera filled the budget and the corona and the bays' lamps were cut (the floor
		# read black: 19 Nov, the visual pass)
		_prio[l] = float(l.get_meta(&"ld_prio", PRIORITY.get(kind, 1.0)))
		_lights.append(l)
		var br := LightPolicy._brazier_of(l)
		if br != null:
			br.lit_changed.connect(_reclass.bind(l), CONNECT_DEFERRED)     # (deferred: the class is set just after the signal)


## A brazier kindled (or gone cold) changes class: its reach and its rank are the new class's.
func _reclass(_on: bool, l: Light3D) -> void:
	LightPolicy.apply_fade(l)               # (the budget may have moved its fade start since)
	_own[l] = l.distance_fade_begin
	_prio[l] = float(PRIORITY.get(LightPolicy.classify(l), 1.0))


## A preset change in play (30 Nov, the visuals audit LL-18): the tier's rows that were set once when a light was governed follow it.
## It runs deferred, after the zone's settings pass (LightPolicy.apply_all: main.gd attaches this node before Zone._ready connects),
## so the class's own fog energy that pass writes on a camp fire is replaced by the tier's FIRE_HAZE here, and the casting fire's
## contact softness follows the tier.
func _on_settings() -> void:
	var fh: float = LightingQuality.FIRE_HAZE[LightingQuality.tier()]
	var keep: Array = []
	for v: Variant in _hazed_fires:
		if is_instance_valid(v):
			(v as Light3D).light_volumetric_fog_energy = fh
			keep.append(v)
	_hazed_fires = keep
	if _fire != null and is_instance_valid(_fire) and _fire_prev.has(_fire):
		_fire.light_size = maxf(float(_fire_prev[_fire][0]), LightingQuality.FIRE_SHADOW_SIZE[LightingQuality.tier()])


## A boss's or a foe's own light (its telegraph, its lantern) is part of the fight: never budgeted.
static func _under_enemy(n: Node) -> bool:
	var p := n.get_parent()
	while p != null:
		if p.is_in_group(Groups.ENEMY):
			return true
		p = p.get_parent()
	return false


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	_t -= dt
	if _t <= 0.0 and _sweep < 0:
		_t = TickPhase.next(_t, TICK)
		_sweep = 0
		_cand.clear()
	if _sweep >= 0:
		_budget(at)
	_vol_step(at)
	if not _moving.is_empty():
		_ease(at, dt)
	if _fire != null or _best != null:
		_fire_shadow(dt)
	if _bactive > 0:
		_bounce_ease(dt)
	if _panes != null and _panes.active > 0:
		_panes.step(dt)


## (1 Dec, tour C 220/239 and D 293/299/300: hard-edged glow columns and haze sheets over fires, chimneys and the summit) the
## froxels end at Environment.volumetric_fog_length (atmosphere.gd, 50 m) and their last slice is laid, in screen tiles, over all
## that lies past it: a light whose reach touched that slice lit a tile-edged column up the sky. A light's fog share fades out as
## its reach nears the slice (VOL_FADE m short of it); its own light on the land is untouched. A pass a slice of the list a frame.
const VOL_END := 46.0                       ## m: where the last slice begins (50 m grid, detail spread 1.15)
const VOL_FADE := 14.0
var _vol: Array = []                        ## governed lights (untyped: a freed one is dropped here)
var _vol_i := 0


func _vol_step(at: Vector3) -> void:
	var n := ceili(float(_vol.size()) / float(SLICES))
	while n > 0 and not _vol.is_empty():
		n -= 1
		_vol_i = _vol_i % _vol.size()
		var lv: Variant = _vol[_vol_i]
		if not is_instance_valid(lv):
			_vol.remove_at(_vol_i)
			continue
		_vol_i += 1
		var l := lv as Light3D
		var cur := l.light_volumetric_fog_energy
		# the energy as its owner set it: what this pass last wrote stands for the stored one; anything else is a new setting
		var base := float(l.get_meta(&"vol_e", 0.0)) if l.has_meta(&"vol_w") and is_equal_approx(cur, float(l.get_meta(&"vol_w"))) else cur
		if base <= 0.0:
			continue
		var r: float = l.omni_range if l is OmniLight3D else ((l as SpotLight3D).spot_range if l is SpotLight3D else 0.0)
		var w := base * (1.0 - smoothstep(VOL_END - VOL_FADE, VOL_END, at.distance_to(l.global_position) + r))
		l.set_meta(&"vol_e", base)
		l.set_meta(&"vol_w", w)
		if not is_equal_approx(w, cur):
			l.light_volumetric_fog_energy = w


## Rank the lights in reach; mark the nearest BUDGET kept and the rest cut; find the nearest lit brazier.
## (Every 0.2 s: the per-frame work is only the lights still easing, Luke's PC being bound by the CPU.) A pass
## measures its lights over SLICES frames, then ranks and cuts them all at once on its last.
func _budget(at: Vector3) -> void:
	var i := _sweep
	var stop := i + ceili(float(_lights.size()) / float(SLICES))
	while i < _lights.size() and i < stop:
		var lv: Variant = _lights[i]             # (untyped: a freed light may not be assigned to a Light3D)
		if not is_instance_valid(lv) or not (lv as Light3D).is_inside_tree():
			_lights.remove_at(i)
			_own.erase(lv)
			_prio.erase(lv)
			_cut.erase(lv)
			_moving.erase(lv)
			_phase.erase(lv)
			continue
		var l := lv as Light3D
		i += 1
		var d := at.distance_to(l.global_position)
		if d > float(_own[l]) + l.distance_fade_length + 2.0 or l.light_energy < 0.01 or not l.is_visible_in_tree():
			_set_cut(l, false, d)                    # out of its own reach, dark or hidden: nothing to decide, no slot taken
			continue
		_cand.append([d * float(_prio[l]) * (1.0 if bool(_cut.get(l, false)) else KEEP), l, d])
	_sweep = i
	if i < _lights.size():
		return
	_sweep = -1
	var cand: Array = []
	for c: Array in _cand:
		if is_instance_valid(c[1]):                 # (freed since it was measured)
			cand.append(c)
	_cand.clear()
	# (shadows High at any detail: one dual-paraboloid map, two hemisphere renders of what is round the fire: 128 draws and 186k
	# triangles at the spawn in the fps pass, never timed. The one cost line for it: LightPolicy's beacon row and
	# LightingQuality.FIRE_SHADOW_SIZE point here)
	var fire_on := Settings.shadow_quality > 1 and not _no_fire
	var bd := FIRE_SHADOW_R
	_best = null
	cand.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var keep: int = BUDGET[clampi(Settings.detail, 0, 2)]
	var cut := 0
	for k in cand.size():
		var l: Light3D = cand[k][1]
		var c := k >= keep
		_set_cut(l, c, float(cand[k][2]))
		cut += 1 if c else 0
		var fd := float(cand[k][2]) * (KEEP if l == _fire else 1.0)
		if fire_on and not c and float(cand[k][2]) < FIRE_SHADOW_R and fd < bd and _is_fire(l):
			bd = fd
			_best = l
	_stats.y = cand.size()
	_stats.z = cut
	if bool(_cut.get(_best, false)):
		_best = null
	_bounce_pick(cand, keep)
	if _panes != null:
		_panes.pick(cand, keep, _cut)
	_moon_n += 1
	if _moon_n >= MOON_TICKS:
		_moon_n = 0
		_moon_global()


## A fire that may cast: a lit brazier (class beacon) or a light its builder marked `fire` (camp and outpost fires,
## the Marches' hearths, the tavern's and the Rooted Holds' hearths, the First Hearth).
static func _is_fire(l: Light3D) -> bool:
	return l.has_meta(&"fire") or l.get_meta(&"light_class", &"") == &"beacon"


func _set_cut(l: Light3D, c: bool, d: float) -> void:
	if bool(_cut.get(l, false)) != c:
		_cut[l] = c
		_moving[l] = true
	elif not c and l.distance_fade_begin != float(_own[l]):
		_moving[l] = true                        # kept but not yet back at its own fade start
	elif c and l.distance_fade_begin > d - l.distance_fade_length - 1.0 - CUT_SLACK * 0.5:
		_moving[l] = true                        # cut, and the camera has come nearer: its fade start goes in again


## Fade each light the budget has cut (or given back) over CUT_S. The engine fades a light by its distance from the camera, so its
## fade start is set from where the camera is now: `p` of the way through the light's own fade, however fast he rides at it. A cut
## light that is wholly faded goes CUT_SLACK further in and leaves the set, and the budget pass (every TICK) puts it back once the
## camera has closed half of that.
## It followed the camera's distance every frame (~60-150 cut lights in a town, each a renderer call a frame on the move).
const CUT_SLACK := 10.0                     ## (half of it is ~0.35 s of a gallop: the pass comes round every ~0.2-0.3 s)


func _ease(at: Vector3, dt: float) -> void:
	for key: Variant in _moving.keys():
		if not is_instance_valid(key):
			_moving.erase(key)                       # (a freed light: never assigned to a typed Light3D)
			_phase.erase(key)
			continue
		var l := key as Light3D
		var own := float(_own[l])
		var c := bool(_cut.get(l, false))
		var p := move_toward(float(_phase.get(l, 0.0)), 1.0 if c else 0.0, dt / CUT_S)
		if p <= 0.0:
			l.distance_fade_begin = own
			_phase.erase(l)
			_moving.erase(l)                         # its own light again
			continue
		_phase[l] = p
		var past := (l.distance_fade_length + 1.0) * p
		if p >= 1.0:
			past += CUT_SLACK
			_moving.erase(l)                         # cut with room to spare: done
		l.distance_fade_begin = clampf(at.distance_to(l.global_position) - past, 0.0, own)


## The nearest lit brazier on high settings casts; the last one's shadow eases out.
## 24 Nov: soft with contact hardening (PCSS: light_size by tier, so the shadow is sharp where a post meets the ground
## and softens as it runs out), and an exponential ease (a fast start, a long soft tail) in and out.
func _fire_shadow(dt: float) -> void:
	var best := _best if is_instance_valid(_best) else null
	var k := 1.0 - exp(-FIRE_SHADOW_OUT * dt)
	if best != _fire and _fire != null and is_instance_valid(_fire):
		_fire.shadow_opacity = lerpf(_fire.shadow_opacity, 0.0, k)
		if _fire.shadow_opacity <= 0.02:
			_fire_release()
		return
	if _fire != null and not is_instance_valid(_fire):
		_fire = null
	if best == null:
		return
	if _fire != best:
		_fire = best
		_fire.shadow_opacity = 0.0
		_fire_prev[_fire] = [_fire.light_size, _fire.shadow_blur]
		if _fire is OmniLight3D:
			(_fire as OmniLight3D).omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		_fire.shadow_caster_mask = LightPolicy.FIRE_CASTERS    # no terrain or undergrowth in the fire's map
		_fire.shadow_bias = 0.08
		_fire.shadow_normal_bias = 1.5
		_fire.light_size = maxf(_fire.light_size, LightingQuality.FIRE_SHADOW_SIZE[LightingQuality.tier()])
		_fire.shadow_blur = maxf(_fire.shadow_blur, 1.4)
		_fire.distance_fade_shadow = FIRE_SHADOW_R
	if not _fire.shadow_enabled:
		_fire.shadow_enabled = true
	var op := lerpf(_fire.shadow_opacity, FIRE_SHADOW_MAX, k)
	if op != _fire.shadow_opacity:                       # (arrived: no light parameter written, no light re-synced, every frame after)
		_fire.shadow_opacity = op


func _fire_release() -> void:
	_fire.shadow_enabled = false
	var p: Variant = _fire_prev.get(_fire)
	if p != null:
		_fire.light_size = float(p[0])
		_fire.shadow_blur = float(p[1])
	_fire_prev.erase(_fire)
	_fire = null


# --- bounce -----------------------------------------------------------------------------------------------

func _build_bounce() -> void:
	_bholder = Node3D.new()
	_bholder.name = "Bounce"
	add_child(_bholder)
	var n: int = LightingQuality.BOUNCE_N[2]
	for i in n:
		var l := OmniLight3D.new()
		l.name = "Bounce%d" % i
		l.set_meta(&"light_class", &"bounce")
		l.set_meta(&"policy_own", true)         # (LightPolicy.apply_all leaves it: this node sets its energy and range)
		l.set_meta(&"ld_gov", true)             # (not governed or budgeted: it is the budget's own)
		l.light_specular = 0.0
		l.shadow_enabled = false
		l.omni_attenuation = float((LightPolicy.ILLUM[&"bounce"] as Array)[2])
		l.light_energy = 0.0
		l.visible = false
		l.light_volumetric_fog_energy = 0.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = 30.0
		l.distance_fade_length = 8.0
		_bholder.add_child(l)
		_bnc.append(l)
		var fv := FogVolume.new()
		fv.name = "Haze%d" % i
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		fv.size = HAZE_SIZE
		var fm := FogMaterial.new()
		fm.albedo = HAZE_ALBEDO
		fm.density = 0.0
		fm.edge_fade = 1.0
		fv.material = fm
		fv.visible = false
		_bholder.add_child(fv)
		_haze.append(fv)
		_hazed.append(0)
		_bpos.append(Vector3.ZERO)
		_bsrc.append(null)
		_bk.append(0.0)
		_bwant.append(0.0)
		_bgain.append(1.0)


## A source that bounces: a lit fire, or a lit window's fill or a kindled lamp.
static func _is_bounce_src(l: Light3D) -> bool:
	if _is_fire(l):
		return true
	# (24 Dec: a warm one. The crags' and the Moonbridge's cold fills, 44 m wide, and an unkindled lamp's blue glint are of these classes
	# too: near one, a pinkish wash of up to 100 m came up over the land with nothing burning)
	if l.light_color.r <= l.light_color.b * 1.25:
		return false
	var kind: StringName = l.get_meta(&"light_class", &"")
	return kind == &"hero_fill" or kind == &"lamp"


## Pick the nearest few sources (fires count as nearer than they are), keep the slots of those still wanted, give free
## slots to new ones, and mark the rest to ease out. `cand` is the budget pass's ranked, in-reach lights.
func _bounce_pick(cand: Array, keep: int) -> void:
	var n := mini(LightingQuality.BOUNCE_N[LightingQuality.tier()], _bnc.size())
	_bwork.clear()
	if n > 0:
		for k in mini(cand.size(), keep):
			var l: Light3D = cand[k][1]
			if not is_instance_valid(l) or bool(_cut.get(l, false)) or float(cand[k][2]) > LightingQuality.BOUNCE_REACH:
				continue
			if l.light_energy < 0.05 or not _is_bounce_src(l):
				continue
			_bwork.append(l)
			if _bwork.size() >= n:
				break
	for i in _bnc.size():
		var s: Variant = _bsrc[i]
		_bwant[i] = 1.0 if i < n and s != null and is_instance_valid(s) and s in _bwork else 0.0
	for w: Light3D in _bwork:
		if w in _bsrc:
			continue
		for i in n:
			if _bk[i] <= 0.001 and (_bsrc[i] == null or _bwant[i] == 0.0):
				_bsrc[i] = w
				_bwant[i] = 1.0
				_bk[i] = 0.0
				_bounce_setup(i, w)
				break
	_bactive = 0
	for i in _bnc.size():
		if _bwant[i] > 0.0 or _bk[i] > 0.0:
			_bactive += 1


## Colour, range and place of slot i for its source (energy follows the source every frame in _bounce_ease).
func _bounce_setup(i: int, src: Light3D) -> void:
	var l := _bnc[i]
	var tint := src.light_color
	if src.has_meta(&"bounce_tint"):
		tint = src.get_meta(&"bounce_tint")      # a builder may say what its fire lands on (a deeper brown for earth)
	else:
		tint = tint.lerp(BOUNCE_COLOR, BOUNCE_MIX)
	l.light_color = tint
	var r := 0.0
	if src is OmniLight3D:
		r = (src as OmniLight3D).omni_range
	elif src is SpotLight3D:
		r = (src as SpotLight3D).spot_range
	var m := LightPolicy.illum(&"bounce")
	# (24 Dec) in a room a fire's bounce is the room's: it stands in the middle of it (_bounce_at) and reaches its corners, so the far wall
	# and the near sides of the tables are lit, and it is stronger (to BOUNCE_ROOM_E), as light that has nowhere to go is. Beside the
	# fire, with 9 m and more of reach, it lit what the fire lit already and lay on the road outside, through the walls. A lamp's stays
	# at the lamp, and in the room too
	var room := Interiors.room_of(src.global_position)
	_bgain[i] = 1.0
	if not room.is_empty() and _is_fire(src):
		_bgain[i] = clampf(BOUNCE_ROOM_E / maxf(src.light_energy * m.x, 0.01), 1.0, BOUNCE_ROOM)
	l.omni_range = clampf(r * m.y, 9.0, BOUNCE_FAR) if room.is_empty() else clampf(Vector2(room.half.x, room.half.z).length() * 1.25, 4.0, 12.0)
	_bpos[i] = src.global_position
	l.global_position = _bounce_at(src.global_position, _is_fire(src))
	l.visible = true
	_hazed[i] = 1 if _is_fire(src) and Interiors.at(src.global_position) <= 0.0 and LightingQuality.fire_haze_d() > 0.0 else 0
	_haze[i].visible = _hazed[i] == 1
	_haze[i].global_position = src.global_position + HAZE_LIFT


## Where a source's bounce sits: on the ground under it, a little up (30 Nov, the visuals audit LL-21: "from the ground below the
## flame" was 0.4 m under the flame light, mid-air under a brazier's metre-high bowl). Never more than 0.9 m under the source (a hearth
## on a floor over the terrain, a window high in a wall), and 0.4 m under it where the terrain is over the source (a crypt, a cave).
static func _bounce_at(src: Vector3, fire := false) -> Vector3:
	var room := Interiors.room_of(src) if fire else {}
	if not room.is_empty():
		var c: Vector3 = room.c
		return Vector3(lerpf(src.x, c.x, 0.7), lerpf(src.y, c.y, 0.7), lerpf(src.z, c.z, 0.7))
	var g := RL.height_at(src.x, src.z)
	if g > src.y - 0.2:
		return src + Vector3(0.0, -0.4, 0.0)
	return Vector3(src.x, maxf(g + 0.3, src.y - 0.9), src.z)


## Ease each slot's weight and follow its source's energy (at most BOUNCE_N[2] lights a frame; no allocation).
func _bounce_ease(dt: float) -> void:
	for i in _bnc.size():
		var l := _bnc[i]
		var src: Variant = _bsrc[i]
		var alive: bool = src != null and is_instance_valid(src) and (src as Light3D).is_inside_tree() and (src as Light3D).visible
		var want := _bwant[i] if alive else 0.0
		var k := move_toward(_bk[i], want, BOUNCE_EASE * dt)
		_bk[i] = k
		if k <= 0.0 and want <= 0.0:
			if l.visible:
				l.visible = false
				l.light_energy = 0.0
			if _haze[i].visible:
				_haze[i].visible = false
			_bsrc[i] = null
			continue
		var ks := k * k * (3.0 - 2.0 * k)
		if alive:
			var sp := (src as Light3D).global_position
			if sp.distance_squared_to(_bpos[i]) > 0.0025:      # (only a source that moved: fires and windows stand still)
				_bpos[i] = sp
				l.global_position = _bounce_at(sp, _is_fire(src as Light3D))
				if _hazed[i] == 1:
					_haze[i].global_position = sp + HAZE_LIFT
			l.light_energy = (src as Light3D).light_energy * LightPolicy.energy_mult(&"bounce") * _bgain[i] * ks
		if _hazed[i] == 1:
			var hd := LightingQuality.fire_haze_d() * ks
			var fm := _haze[i].material as FogMaterial
			if absf(fm.density - hd) > 0.0005:
				fm.density = hd


## `moon_dir_w` (project shader global): toward the moon in world space, for the characters' moon-side rim. Written only
## when it moved (every ~1 s). Below the horizon its y is negative and the rim shader turns itself off.
func _moon_global() -> void:
	if _moon == null or not is_instance_valid(_moon):
		# (30 Nov, LL-15: the zone's own $Moon, by path; it was a find_child over the whole tree once a second while it was missing)
		_moon = get_parent().get_node_or_null(^"Moon") as DirectionalLight3D if get_parent() != null else null
		if _moon == null:
			return
	var d := _moon.global_basis.z
	if d.distance_squared_to(_moon_last) > 0.00001:
		_moon_last = d
		RenderingServer.global_shader_parameter_set(&"moon_dir_w", d)


## The light casting the fire shadow now, or null (perf_watch --fps-log prints it).
func fire_light() -> Light3D:
	return _fire if _fire != null and is_instance_valid(_fire) and _fire.shadow_enabled else null


## (governed, local lights in reach, cut by the budget): perf_watch --fps-log prints it.
func stats() -> Vector3i:
	return Vector3i(_stats.x, _stats.y, _stats.z + (1000 if _fire != null and _fire.shadow_enabled else 0))
