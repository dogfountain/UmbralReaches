extends RefCounted
## THE LIT WINDOW'S SOFT LIGHT (Luke, 28 Nov: "fix all"). A lit window already throws a warm cone onto the yard (Interiors.shaft: a
## SpotLight3D with the pane gobo). What it lacked is the pane itself as a source: the glow lights the sill, the wall either side,
## the ground under it and a face that comes close, with a soft, wide falloff a spot cannot make. The nearest few lit windows
## (shaft lights the budget kept, within REACH m of the camera) each get one pooled light just out of the pane, the shaft's
## colour, its energy following the shaft's (and so its flicker) and eased in and out over ~0.9 s as windows come and go.
## Shadowless; PANE_N by tier (0 Low, 2 Medium, 4 High). Owned and driven by LightDirector (its budget pass hands over the ranked
## lights). Load by path (no class_name).
## W28 (2 Dec): these were AreaLight3Ds (new in Godot 4.7). On the Mac (Metal) a lit area light drew the screen tiles it touched as
## black/white static with a bloomed white rim (big stepped "cards" round the wanderer outside the Kindled Keg, at a run, in clear
## weather): tools/w28_run.gd's bisect, every light within 14 m hidden -> static 392 to 1, glow off -> 2, Pane0 alone 392 -> 229,
## every other light alone no change. Now an OmniLight3D standing OUT metres in front of the pane: no area light anywhere.
const LightingQuality := preload("res://core/world/lighting_quality.gd")
const PANE_N := [0, 2, 4]               ## area lights kept, by LightingQuality tier
const REACH := 26.0                     ## m: a window farther than this from the camera gets none
const RANGE := 5.5                      ## m it reaches
const OUT := 0.3                        ## m in front of the pane it stands (on the glass, the sill and the reveal flared)
const GAIN := 1.3                       ## x the shaft's energy (an omni puts it all near the window; the area light took 3.0 to spread over a hemisphere)
const EASE := 1.1                       ## per second a slot's weight moves

var lights: Array[OmniLight3D] = []
var _src: Array = []                    ## slot -> the shaft it stands in (or null)
var _k := PackedFloat32Array()
var _want := PackedFloat32Array()
var _work: Array = []
var active := 0
var _off := "--no-panes" in OS.get_cmdline_user_args()      ## A/B
var _log := "--pane-log" in OS.get_cmdline_user_args()      ## look-dev: the lit slots when they change
var _logged := -1


func build(host: Node) -> void:
	var holder := Node3D.new()
	holder.name = "PaneGlow"
	host.add_child(holder)
	for i in PANE_N[2]:
		var l := OmniLight3D.new()
		l.name = "Pane%d" % i
		l.set_meta(&"light_class", &"pane")
		l.set_meta(&"policy_own", true)         # (LightPolicy leaves it: this module sets its energy)
		l.set_meta(&"ld_gov", true)             # (the budget's own: not governed or budgeted)
		l.omni_range = RANGE
		l.omni_attenuation = 1.6                # soft near the pane, gone well before the range's edge
		l.light_size = 0.0
		l.shadow_enabled = false
		l.light_specular = 0.25
		l.light_volumetric_fog_energy = 0.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = REACH
		l.distance_fade_length = 6.0
		l.light_energy = 0.0
		l.visible = false
		holder.add_child(l)
		lights.append(l)
		_src.append(null)
		_k.append(0.0)
		_want.append(0.0)


static func _is_pane(l: Light3D) -> bool:
	return l is SpotLight3D and l.get_meta(&"light_class", &"") == &"shaft"


## The budget pass's ranked lights in reach ([score, light, distance]); `cut` the budget's verdicts.
func pick(cand: Array, keep: int, cut: Dictionary) -> void:
	var n := 0 if _off else mini(PANE_N[LightingQuality.tier()], lights.size())
	_work.clear()
	if n > 0:
		for c in mini(cand.size(), keep):
			var l: Light3D = cand[c][1]
			if not is_instance_valid(l) or bool(cut.get(l, false)) or float(cand[c][2]) > REACH:
				continue
			if l.light_energy < 0.05 or not _is_pane(l):
				continue
			_work.append(l)
			if _work.size() >= n:
				break
	for i in lights.size():
		var s: Variant = _src[i]
		_want[i] = 1.0 if i < n and s != null and is_instance_valid(s) and s in _work else 0.0
	for w: Light3D in _work:
		if w in _src:
			continue
		for i in n:
			if _k[i] <= 0.001 and (_src[i] == null or _want[i] == 0.0):
				_src[i] = w
				_want[i] = 1.0
				_k[i] = 0.0
				_place(i, w)
				break
	active = 0
	for i in lights.size():
		if _want[i] > 0.0 or _k[i] > 0.0:
			active += 1
	if _log and active != _logged:
		_logged = active
		for i in lights.size():
			if _src[i] != null and is_instance_valid(_src[i]):
				print("PANES slot %d at %s e %.2f from %s" % [i, lights[i].global_position, (_src[i] as Light3D).light_energy, (_src[i] as Node).name])
		print("PANES active %d of %d" % [active, n])


## Out of the pane (the shaft stands 5 cm out of it) by OUT, level, its light's colour.
func _place(i: int, src: Light3D) -> void:
	var l := lights[i]
	var out := -src.global_basis.z
	out.y = 0.0
	if out.length() < 0.05:
		out = Vector3.FORWARD
	out = out.normalized()
	l.light_color = src.light_color
	l.global_position = src.global_position + out * OUT
	l.visible = true


## Every frame while a slot is live: its weight eased, its energy the shaft's (flicker and all) x GAIN.
func step(dt: float) -> void:
	for i in lights.size():
		var l := lights[i]
		var src: Variant = _src[i]
		var alive: bool = src != null and is_instance_valid(src) and (src as Light3D).is_inside_tree() and (src as Light3D).visible
		var want := _want[i] if alive else 0.0
		var k := move_toward(_k[i], want, EASE * dt)
		_k[i] = k
		if k <= 0.0 and want <= 0.0:
			if l.visible:
				l.visible = false
				l.light_energy = 0.0
			_src[i] = null
			continue
		if alive:
			l.light_energy = (src as Light3D).light_energy * GAIN * k * k * (3.0 - 2.0 * k)
