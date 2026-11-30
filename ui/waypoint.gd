extends Control
## The tracked task's one waypoint (core/story/quest_track.gd), Destiny 2's way (Luke, 17 Nov): a single painted mark,
## the same one the whole way, with the metres to the place under it (as the compass strip counts them). While the way bends it hangs over the next bend
## (core/story/quest_trail.gd says where, from the route along the roads and the navigation mesh) and moves on as you
## round it; on the last straight it hangs over the place itself (the Keg's door, a cold brazier, a seal, a keeper's
## ring, the person or the thing a task wants). It reads from a few metres to the far side of the Realm (~500 m), and
## goes in the last few metres (the place's own mark or prompt takes over). Behind the camera or off the screen it is
## not drawn (the compass strip carries the bearing); on the screen it is kept inside the HUD's frame. It steps aside
## for a menu, a conversation, the loading screen and a locked-on fight, never for a banner (it draws over one). Added by ui/hud.gd (one line); polls the
## tracker and the trail every frame (found once and kept).
## (30 Nov, UI audit UI-10 / UI-5: it follows Settings > Interface > Guidance Marks (HudPrefs.markers: off unless Full), and its
## metres are drawn at the Text Scale with a 16 px floor: they were 13 px at the 1920 canvas, the smallest text on the HUD.)

const QuestTrack := preload("res://core/story/quest_track.gd")
const QuestTrail := preload("res://core/story/quest_trail.gd")
const Forge := preload("res://ui/hud_forge.gd")
const INK := Color(0.96, 0.9, 0.78)
const SIZE := 25.0                          ## half the 50 it was (Luke, 21 Nov: "50% smaller")
const LOOK_IN := 0.07                       ## the mark is whole within this share of the screen's height from its middle
const LOOK_OUT := 0.3                       ## and faint from here out (Luke: "transparent when not looking directly at it")
const LOOK_MIN := 0.22                      ## how faint
const FONT := 16                            ## the metres under it (17 at the old size; 13 read at about 11 px in a 900-row window)
const HudPrefs := preload("res://ui/hud_prefs.gd")
const TextDirector := preload("res://ui/text_director.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const SAFE := Vector2(70.0, 96.0)           ## kept this far inside the screen's edges: x, and y under the compass strip
const FOOT := 170.0                         ## and above the hotbar and the cast bar
const NEAR_OUT := 3.5                       ## gone this close to the place (metres, flat)
const NEAR_IN := 7.0                        ## whole from here
const UPDOWN := 4.0                         ## an arrow above or below the mark when its point is this far over or under you
const HOP := 1.5                            ## the point moved this far (the next bend): the mark dips out and back

var _alpha := 0.0
var _look := 1.0                            ## 1 looking straight at it, LOOK_MIN when it sits off to the side (eased)
var _at := Vector2.ZERO
var _art := ""
var _dist := 0.0
var _font: Font
var _t := 0.0
var _loading := false
var _load_t := 0.0
var _drawn := 0.0
var _pt := Vector3.INF                      ## the world point the mark is drawn over
var _next := Vector3.INF                    ## the point it is moving to (after a dip)
var _dy := 0.0                              ## the point's height over the wanderer's eyes
var _area := 0.0                            ## a search area's radius (clues, a trail): the mark goes in at its edge, not at the place


func _ready() -> void:
	name = "Waypoint"
	_load_t = TickPhase.first(self, 0.25)           # its own phase, not the compass's and the minimap's (perf audit PERF-9)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 5                                 # over the "Next" banner and the prompts, under the menus (their own layers)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = load("res://ui/fonts/Cinzel.ttf")


## The tracker, the trail and the wanderer, found once and kept while they live (three group lookups a frame before).
var _tr: QuestTrack
var _trail: QuestTrail
var _pl: Player


func _process(delta: float) -> void:
	_t += delta
	var want := 0.0
	var tree := get_tree()
	if not is_instance_valid(_tr):
		_tr = tree.get_first_node_in_group(&"quest_track") as QuestTrack
	if not is_instance_valid(_trail):
		_trail = tree.get_first_node_in_group(&"quest_trail") as QuestTrail
	if not is_instance_valid(_pl):
		_pl = tree.get_first_node_in_group(Groups.PLAYER) as Player
	var tr := _tr
	var trail := _trail
	var cam := get_viewport().get_camera_3d()
	var p := _pl
	_load_t -= delta
	if _load_t <= 0.0:                     # the loading screen comes and goes in seconds: a look four times a second
		_load_t = TickPhase.next(_load_t, 0.25)
		var zone := tree.current_scene
		_loading = zone != null and zone.has_node(^"LoadingScreen")
	var hidden := tree.paused or _loading or (trail != null and trail.quiet) or not HudPrefs.marks_in_world()
	if tr != null and cam != null and p != null and not hidden and p.lock_target() == null:
		var st := tr.current()
		var t: Vector3 = st.get("target", Vector3.INF)
		if t != Vector3.INF:
			_art = String(st.get("art", "followed"))
			var straight := Vector2(t.x - p.global_position.x, t.z - p.global_position.z).length()
			var g: Vector3 = trail.guide if trail != null else Vector3.INF
			_next = t if g == Vector3.INF else g
			_dist = straight                        # to the place, as the compass strip counts it (one number on the HUD)
			if _pt == Vector3.INF or _alpha <= 0.02:
				_pt = _next                         # unseen: it moves at once
			_area = float(st.get("area", 0.0))
			want = smoothstep(NEAR_OUT + _area, NEAR_IN + _area, straight)
			if _pt.distance_to(_next) > HOP:
				want = 0.0                          # on to the next bend: out here, in there
			elif _pt != _next:
				_pt = _next                         # a small shift (the place's own mark drifting) follows quietly
			_dy = _pt.y - (p.global_position.y + 1.6)
			if cam.is_position_behind(_pt):
				want = 0.0
			else:
				var vp := get_viewport_rect().size
				var cam_vp := Vector2(cam.get_viewport().get_visible_rect().size)
				var at := cam.unproject_position(_pt) * (vp / cam_vp if cam_vp.x > 0.0 else Vector2.ONE)
				if at.x < 0.0 or at.y < 0.0 or at.x > vp.x or at.y > vp.y:
					want = 0.0                      # off the screen: the compass strip carries the bearing
				else:
					_at = at.clamp(SAFE, Vector2(vp.x - SAFE.x, vp.y - FOOT))   # on it: kept inside the HUD's frame
				# (it no longer waits under a "Next" banner: straight ahead is where the banner is, and the mark hid
				# there for the banner's whole stay; it draws over the banner instead, z_index)
	_alpha = move_toward(_alpha, want, delta * (3.0 if want > _alpha else 6.0))
	var vs := get_viewport_rect().size
	var off := (_at - vs * 0.5).length() / maxf(vs.y, 1.0)
	_look = lerpf(_look, lerpf(1.0, LOOK_MIN, smoothstep(LOOK_IN, LOOK_OUT, off)), 1.0 - exp(-8.0 * delta))
	if _alpha > 0.0 or _drawn > 0.0:
		_drawn = _alpha
		queue_redraw()                         # an unseen waypoint is not redrawn


func _draw() -> void:
	if _alpha <= 0.01 or _art == "":
		return
	var a := _alpha * _look
	var bob := sin(_t * 2.2) * 1.0
	var c := _at + Vector2(0.0, bob)
	var glow := 0.5 + 0.5 * sin(_t * 2.2 + 1.2)
	# a soft dark pool behind the mark, so it reads on a lit wall and on the night sky alike, and a slow lantern breath round it
	draw_circle(c, SIZE * 0.66, Color(0.02, 0.015, 0.01, 0.45 * a))
	draw_arc(c, SIZE * 0.7 + 1.5 * glow, 0.0, TAU, 40, Color(1.0, 0.7, 0.3, 0.18 * a), 3.0, true)
	draw_arc(c, SIZE * 0.58 + 1.0 * glow, 0.0, TAU, 40, Color(1.0, 0.8, 0.42, (0.7 + 0.3 * glow) * a), 2.0, true)
	if not IconArt.draw_mark(self, "mark", _art, c, SIZE, Color(1, 1, 1, a)):
		draw_circle(c, SIZE * 0.3, Color(1.0, 0.72, 0.3, a))
	var rim := SIZE * 0.66 + 3.0                # just outside the glow ring
	var s := SIZE * 0.2
	var below := 0.0                            # room the down arrow takes above the label
	if absf(_dy) > UPDOWN:                      # Destiny's inset arrow: the point is well above or below
		var dir := -1.0 if _dy > 0.0 else 1.0
		var tip := c + Vector2(0.0, dir * (rim + s))
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-s, -dir * s), tip + Vector2(s, -dir * s)]), Color(1.0, 0.82, 0.45, a))
		if dir > 0.0:
			below = s + 2.0                         # the label steps down under it (it sat on the "237 m")
	var text := "%d m" % roundi(_dist)
	var fpx := TextDirector.px(FONT)
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fpx).x
	Forge.label(self, _font, c + Vector2(-w * 0.5, rim + below + float(fpx) - 2.0), text, fpx, Color(INK.r, INK.g, INK.b, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)
