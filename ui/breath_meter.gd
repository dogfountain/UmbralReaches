extends Control
## Breath meter (r31): a thin arc left of the crosshair, drawn only while Breath is not full (and a
## moment after). Grey-violet when fine, pale blue while winded, a flash on a refused move (red) or a
## perfect dodge / parry (gold). A heavy's draw shows as an inner ember arc. Built by the Player.

var player: Node
const StaminaT := preload("res://core/player/stamina.gd")
const ArtsT := preload("res://core/player/staff_arts.gd")
const R := 34.0
const W := 3.0
const A0 := PI * 0.62              ## the arc spans the left side of the crosshair
const A1 := PI * 1.38
var _alpha := 0.0
var _shown := 0.0
var _was_on := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Paused (a talk's framed shot, the photo mode, a menu) it stops where it was, on a layer of its own that nothing hides: it hides itself.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		hide()                                # (_process shows it again as it runs on)


## The wanderer's Breath and staff arts, typed (30 Nov: four calls by string name every frame, PROBLEMS A4's pattern).
func _st() -> StaminaT:
	var p := player as Player if player != null and is_instance_valid(player) else null
	return p.stamina() as StaminaT if p != null else null


func _arts() -> ArtsT:
	var p := player as Player if player != null and is_instance_valid(player) else null
	return p.arts() as ArtsT if p != null else null


func _process(delta: float) -> void:
	var st := _st()
	if st == null:
		return
	var r := st.ratio()
	var arts := _arts()
	var draw_c := arts.heavy_charge() if arts else 0.0
	var want := 1.0 if r < 0.995 or st.flash() > 0.0 or draw_c > 0.0 else 0.0
	_shown = lerpf(_shown, r, 1.0 - exp(-14.0 * delta))
	_alpha = move_toward(_alpha, want, delta * (6.0 if want > 0.0 else 1.2))
	visible = _alpha > 0.01
	# redraw across the fade and while on screen; a full bar that is invisible is not a picture
	if want > 0.0 or _alpha > 0.0 or _was_on:
		queue_redraw()
	_was_on = _alpha > 0.0 or want > 0.0


func _draw() -> void:
	var st := _st()
	if st == null:
		return
	var c := size * 0.5
	var winded: bool = st.winded
	var fl := st.flash()
	var good := st.flash_good()
	var base := Color(0.62, 0.68, 0.95) if winded else Color(0.82, 0.74, 1.0)
	if fl > 0.0:
		base = base.lerp(Color(1.0, 0.85, 0.4) if good else Color(1.0, 0.35, 0.3), fl)
	draw_arc(c, R, A0, A1, 40, Color(0.05, 0.04, 0.08, 0.45 * _alpha), W + 2.0, true)
	IconArt.draw_mark(self, "hud", "breath", c + Vector2(-R - 13.0, 0.0), 17.0, Color(1, 1, 1, 0.9 * _alpha))   # painted lungs at the arc's belly
	var end := lerpf(A1, A0, clampf(_shown, 0.0, 1.0))
	if _shown > 0.005:
		draw_arc(c, R, end, A1, 40, Color(base.r, base.g, base.b, 0.9 * _alpha), W, true)
	var arts := _arts()
	var dc := arts.heavy_charge() if arts else 0.0
	if dc > 0.0:
		var col := Color(1.0, 0.55, 0.25, 0.95) if dc < 0.99 else Color(1.0, 0.9, 0.5, 1.0)
		draw_arc(c, R - 6.0, lerpf(A1, A0, dc), A1, 32, col, W, true)
