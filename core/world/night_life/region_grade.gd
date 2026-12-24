extends Node
## A GRADE THAT KNOWS WHERE IT IS (subtle). The night's colour grade (world/post/grade.gdshader) is one tint for the whole Realm; this
## eases three of its terms (the shadow tint, the mid tint and the saturation) toward a small offset by the biome of the region the
## wanderer stands in (RealmLayout.region_at, twice a second, eased at 0.5 per second so a walk from the heath into the wood is
## a minute-long drift, never a change). 30 Nov (the visuals audit, VIS-2): every biome's mid tint was blue-dominant (blue 0.8-1.0), so
## "regional identity" only moved between blues; the regions now carry their own hue in the mid-tones: the moor and the ash country a
## warm ochre, the glade green, the old forest moss, the fen teal, and blue only on the crags and the ruins. The shade stays the night's
## (the shadow tints are the blue-violets they were: blue is kept for the shade and the sky). Each mid tint has the luminance of the
## base's (~0.5), so a region changes hue, never brightness. The last tenth of the night warms the mid tint a little toward the grey
## before morning. Never brighter: the shadow tint's value is not raised, only its hue.
## Cost: three uniform writes ten times a second while it is easing, none when it has arrived. Settings.night_life off eases back to the base.
const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")

## biome -> [shadow tint, mid tint, saturation]. 24 Nov AAA pass: RELATIVE to the grade's own base (grade_material.tres): the tints are
## blended in by REGION_MIX and the saturation is a factor over BASE_SAT (the rows were written against a 1.55 base). They used to replace
## the base outright, so the material's own grade never reached the screen in any region with a biome, and every region was navy.
const REGION_MIX := 0.35
const BASE_SAT := 1.55
const BIOME := {
	"oldforest": [Vector3(0.06, 0.04, 0.22), Vector3(0.40, 0.55, 0.52), 1.7],      # amethyst shade, moss mid-tones (was a blue 0.24, 0.36, 0.96)
	"fen": [Vector3(0.0, 0.07, 0.19), Vector3(0.36, 0.54, 0.60), 1.7],             # deep teal (was 0.12, 0.44, 0.84)
	"ruin": [Vector3(0.04, 0.04, 0.24), Vector3(0.48, 0.50, 0.66), 1.55],          # cold stone: one of the two blue regions
	"ash": [Vector3(0.09, 0.03, 0.17), Vector3(0.60, 0.48, 0.42), 1.5],            # ember and violet-black shade, warm grey-ochre mid-tones
	"crag": [Vector3(0.02, 0.04, 0.25), Vector3(0.42, 0.48, 0.72), 1.6],           # cold heights: the other blue region
	"glade": [Vector3(0.0, 0.07, 0.21), Vector3(0.42, 0.58, 0.44), 1.85],          # green (was 0.14, 0.46, 1.0)
	"heath": [Vector3(0.05, 0.03, 0.22), Vector3(0.62, 0.50, 0.38), 1.7],          # moor and downs: violet shade, warm ochre mid-tones
}

var _mat: ShaderMaterial
var _base_shadow := Vector3(0.08, 0.05, 0.2)     ## (fallbacks = grade.gdshader's defaults = grade_material.tres: one set, 30 Nov)
var _base_mid := Vector3(0.55, 0.48, 0.62)
var _base_sat := 1.38
var _shadow := Vector3.ZERO
var _mid := Vector3.ZERO
var _sat := 0.0
var _goal_shadow := Vector3.ZERO
var _goal_mid := Vector3.ZERO
var _goal_sat := 0.0
var _tick := 0.0
var _ready_ok := false
var _ease_dt := 0.0


func _ready() -> void:
	_tick = TickPhase.first(self, 0.5)
	# up from here to the night's root, which holds the Grade (24 Dec: it asked its own parent, the NightLife node, found nothing and
	# switched itself off in silence: no region has had its own grade since it moved under NightLife)
	var rect: ColorRect = null
	var up := get_parent()
	while up != null and rect == null:
		rect = up.get_node_or_null(^"Grade/Rect") as ColorRect
		up = up.get_parent()
	if rect == null:
		push_warning("RegionGrade: no Grade/Rect above %s; the regions keep one grade" % get_path())
	if rect != null and rect.material is ShaderMaterial:
		_mat = rect.material as ShaderMaterial
		var s: Variant = _mat.get_shader_parameter("shadow_tint")
		var m: Variant = _mat.get_shader_parameter("mid_tint")
		var v: Variant = _mat.get_shader_parameter("saturation")
		_base_shadow = s if s is Vector3 else _base_shadow
		_base_mid = m if m is Vector3 else _base_mid
		_base_sat = float(v) if v is float else _base_sat
	_shadow = _base_shadow
	_mid = _base_mid
	_sat = _base_sat
	_goal_shadow = _base_shadow
	_goal_mid = _base_mid
	_goal_sat = _base_sat
	_ready_ok = _mat != null


func _process(delta: float) -> void:
	if not _ready_ok:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = TickPhase.next(_tick, 0.5)
		_choose()
	# a minute-long drift: eased ten times a second (a tenth of a second's step is far under what the eye reads), and arrived
	# once within a thousandth, so the grade's material is written a few times a second while it drifts and not at all once
	# there (it was every frame: the exponential never quite arrives; Living Night costs, 21 Nov)
	_ease_dt += delta
	if _ease_dt < 0.1:
		return
	var k := 1.0 - exp(-0.5 * _ease_dt)
	_ease_dt = 0.0
	var ns := _shadow.lerp(_goal_shadow, k)
	var nm := _mid.lerp(_goal_mid, k)
	var nsat := lerpf(_sat, _goal_sat, k)
	if ns.distance_to(_goal_shadow) < 0.001 and nm.distance_to(_goal_mid) < 0.001 and absf(nsat - _goal_sat) < 0.001:
		ns = _goal_shadow
		nm = _goal_mid
		nsat = _goal_sat
	if ns == _shadow and nm == _mid and nsat == _sat:
		return
	_shadow = ns
	_mid = nm
	_sat = nsat
	_mat.set_shader_parameter("shadow_tint", _shadow)
	_mat.set_shader_parameter("mid_tint", _mid)
	_mat.set_shader_parameter("saturation", _sat)


func _choose() -> void:
	_goal_shadow = _base_shadow
	_goal_mid = _base_mid
	_goal_sat = _base_sat
	if not Reg.enabled:
		return
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if player == null:
		return
	var r := RealmLayout.region_at(player.global_position.x, player.global_position.z)
	var biome := String(r.get("biome", ""))
	if BIOME.has(biome):
		var row: Array = BIOME[biome]
		_goal_shadow = _base_shadow.lerp(row[0], REGION_MIX)
		_goal_mid = _base_mid.lerp(row[1], REGION_MIX)
		_goal_sat = _base_sat * float(row[2]) / BASE_SAT
	# the grey before the morning: the mid tint warms a little (30 Nov: toward a warm grey; the old (0.30, 0.38, 0.82) was bluer than
	# the base it was meant to warm)
	var dawn := maxf(smoothstep(0.88, 1.0, Reg.clock), smoothstep(0.08, 0.0, Reg.clock))
	_goal_mid = _goal_mid.lerp(Vector3(0.60, 0.53, 0.50), 0.4 * dawn)
