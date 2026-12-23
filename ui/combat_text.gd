extends Control
## Screen-space floating combat text (r33, after WoW's scrolling combat text). In-world hit numbers on
## foes stay core/vfx/hit_text.gd's (3D, pooled); this adds the wanderer's own side of a fight, at
## his shoulder: the Wounds a blow opened (red; a heavy blow bigger) and the Wounds a kill, spent
## Resonance or a fire closed (lantern gold, like a heal). r35: these were Gloom before the split.
##
## r33: a critical hit you deal (Events.combat_damage, crit) bursts as a big gold number at the foe,
## WoW-style, over the small in-world number its take_hit already shows; ordinary hits stay in-world.
##
## Anyone can pop text here too (group "combat_text"):
##   get_tree().get_first_node_in_group(&"combat_text").call("pop", world_pos, "Parry", "parry")
## kinds: damage, crit (bigger, punches in), heal, hurt, parry, dodge, immune, miss, info.
## Added by ui/hud.gd. Off with HudPrefs.combat_text (settings menu, Controls tab).

const HudPrefs := preload("res://ui/hud_prefs.gd")
const LIFE := 1.15
const MAX := 14
const MEND_GAP := 0.6          ## a stream of mending (a fire's 14/s) pops its sum this often; a lump pops when it is done
const MEND_MIN := 2.0          ## less than this is not worth a number (it waits for more)

const KINDS := {
	"damage": {"col": Color(1.0, 0.95, 0.88), "pt": 22, "drift": Vector2(0, -70)},
	"crit": {"col": Color(1.0, 0.72, 0.3), "pt": 34, "drift": Vector2(0, -80), "punch": true},
	"heal": {"col": Color(1.0, 0.84, 0.42), "pt": 20, "drift": Vector2(36, -64)},
	"hurt": {"col": Color(1.0, 0.36, 0.28), "pt": 22, "drift": Vector2(-40, -64)},
	"hurt_big": {"col": Color(1.0, 0.28, 0.2), "pt": 30, "drift": Vector2(-46, -72), "punch": true},
	"parry": {"col": Color(1.0, 0.86, 0.5), "pt": 22, "drift": Vector2(0, -56), "punch": true},
	"dodge": {"col": Color(0.7, 0.82, 1.0), "pt": 22, "drift": Vector2(0, -56)},
	"immune": {"col": Color(0.85, 0.78, 1.0), "pt": 20, "drift": Vector2(0, -50)},
	"miss": {"col": Color(0.8, 0.8, 0.85), "pt": 20, "drift": Vector2(0, -50)},
	"info": {"col": Color(0.9, 0.88, 1.0), "pt": 20, "drift": Vector2(0, -50)},
}

var _font: Font
var _pops: Array = []          ## {pos (world), text, kind, t, jitter}
var _last_wounds := -1.0       ## the Wounds last frame (L-27, 30 Nov: it was called _last_gloom, and held Wounds)
var _mended := 0.0             ## Wounds closed since the last gold pop
var _mend_t := 0.0             ## seconds since the last gold pop (or since mending began)
var _player: Node3D


func _ready() -> void:
	name = "CombatText"
	add_to_group(&"combat_text")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = load("res://ui/fonts/Cinzel.ttf")
	HudPrefs.ensure()
	Events.player_hurt.connect(_on_hurt)                      # (14 Dec: typed, no has_signal guards)
	Events.respawned.connect(func(_at: Vector3) -> void: _lose_count())      # waking at the fire closes every Wound at once
	Events.combat_damage.connect(_on_damage)


func _on_damage(_target: Node, amount: float, crit: bool, _school: StringName, at: Vector3) -> void:
	if not crit or amount <= 0.0 or at == Vector3.INF:
		return
	pop(at + Vector3.UP * 0.45, str(maxi(1, roundi(amount))) + "!", "crit")      # whole numbers (14 Dec: "7.4!")


## Pop `text` at `at` (world), styled by `kind` (KINDS).
func pop(at: Vector3, text: String, kind := "damage") -> void:
	if not HudPrefs.combat_text or text == "":
		return
	if _pops.size() >= MAX:
		_pops.pop_front()
	_pops.append({"pos": at, "text": text, "kind": kind if KINDS.has(kind) else "info", "t": 0.0,
		"jitter": Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 6.0))})


## The amount the plate took: a whole stays whole, a fraction keeps its hundredths (6.25, 21.6).
static func amount_text(amount: float) -> String:
	if is_equal_approx(amount, roundf(amount)):
		return str(roundi(amount))
	var t := "%.2f" % amount
	return t.rstrip("0").rstrip(".")


func _on_hurt(amount: float, _from: Vector3) -> void:
	if amount < 0.5 or _player == null:
		return
	pop(_player.global_position + Vector3.UP * 1.9, "−" + amount_text(amount), "hurt_big" if amount >= 20.0 else "hurt")
	_lose_count()


## Mending is counted from the next frame's Wounds. Some blows land before their signal (lava, the pit's catch), some after, and
## one that hollows you stops at the bar's end: a baseline worked out here called the difference mending, in gold.
func _lose_count() -> void:
	_last_wounds = -1.0
	_mended = 0.0
	_mend_t = 0.0


func _process(delta: float) -> void:
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		_player = get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if _player and "wounds" in _player:
		# (L-27, 30 Nov) the baseline was reset every frame, so only a lump of 2+ in one frame popped (a kill, a Resonance
		# spend) and a fire's 14 a second never did: the mending is gathered and popped as a sum
		var w := float(_player.get("wounds"))
		var closed := maxf(0.0, _last_wounds - w) if _last_wounds >= 0.0 else 0.0
		_last_wounds = w
		_mended += closed
		_mend_t += delta
		if _mended >= MEND_MIN and (closed <= 0.0 or _mend_t >= MEND_GAP):
			pop(_player.global_position + Vector3.UP * 1.7, "+%d" % roundi(_mended), "heal")
			_mended = 0.0
			_mend_t = 0.0
		elif _mended < MEND_MIN and closed <= 0.0 and _mend_t > 2.0:
			_mended = 0.0                          # a crumb that never grew: forgotten
			_mend_t = 0.0
	var had := not _pops.is_empty()
	for i in range(_pops.size() - 1, -1, -1):
		_pops[i].t = float(_pops[i].t) + delta
		if float(_pops[i].t) > LIFE:
			_pops.remove_at(i)
	visible = not get_tree().paused
	# redraw only while a pop is alive, and through the frame the last one dies
	if visible and (had or not _pops.is_empty()):
		queue_redraw()


func _draw() -> void:
	if _pops.is_empty() or _font == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var cam_vp := Vector2(cam.get_viewport().get_visible_rect().size)
	var k := vp / cam_vp if cam_vp.x > 0.0 else Vector2.ONE
	for p: Dictionary in _pops:
		var at: Vector3 = p.pos
		if cam.is_position_behind(at):
			continue
		var spec: Dictionary = KINDS[p.kind]
		var t := float(p.t)
		var u := t / LIFE
		var base := cam.unproject_position(at) * k + (p.jitter as Vector2)
		var drift: Vector2 = spec.drift
		var pos := base + drift * (1.0 - pow(1.0 - u, 2.2))
		var pt := int(spec.pt)
		if spec.get("punch", false):
			pt = int(float(pt) * (1.0 + 0.55 * clampf(1.0 - t * 7.0, 0.0, 1.0)))
		var a := clampf((LIFE - t) / (LIFE * 0.4), 0.0, 1.0)
		var col: Color = spec.col
		var txt := String(p.text)
		var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x
		var o := pos - Vector2(w * 0.5, 0.0)
		draw_string_outline(_font, o, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, pt, 8, Color(0.02, 0.01, 0.03, 0.9 * a))
		draw_string(_font, o, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, pt, Color(col, a))
