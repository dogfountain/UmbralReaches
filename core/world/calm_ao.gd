extends Node
## CONTACT SHADE BETWEEN THINGS, WHEN IT CAN BE AFFORDED (Luke, 28 Nov: "fix all": ambient occlusion and indirect light back on
## High, outside fights). Screen-space AO went out on 14 Nov (0.6 ms of a fight frame, barely seen at night); nothing has
## stood in for it but contact_ao.gd's blob decals under trunks, rocks and people. The gaps where a wall meets the ground, a
## post meets a fence, roots meet a trunk read flat. On the High tier, and only while no foe is awake near the wanderer
## (Stamina.in_fight(), checked four times a second), Godot's SSAO (and SSIL: the fire's and the windows' light carried a step
## onto what faces them) eases in over ~1.5 s; a fight eases them out again so the fight frame keeps its 0.6 ms. Medium and Low
## never run them. Attached by LightDirector only with `--calm-ao` (30 Nov, the visuals audit VIS-3: off in the shipped game, Luke's
## 14 Nov cut of SSAO honoured; this stays as the A/B that prices it on the Mac). While it runs it owns the SSAO/SSIL switch and
## knobs: Atmosphere.apply_zone_settings turns both off on every settings apply and this turns them on again the next frame.
## Load by path (no class_name).

const LightingQuality := preload("res://core/world/lighting_quality.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const Stamina := preload("res://core/player/stamina.gd")
const CHECK := 0.25                     ## s between looks
const EASE := 0.7                       ## per second the weight moves
const AO_INT := 1.6                     ## SSAO intensity at full weight
const IL_INT := 0.7                     ## SSIL intensity at full weight

var _env: Environment = null
var _player: Player = null
var _t := 0.0
var _want := 0.0
var _k := 0.0


func _ready() -> void:
	name = "CalmAo"
	_t = TickPhase.first(self, CHECK)


func _process(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = TickPhase.next(_t, CHECK)
		_look()
	if _env == null:
		return
	var k := move_toward(_k, _want, EASE * dt)
	if k == _k and (k > 0.0) == _env.ssao_enabled:
		return
	_k = k
	var on := k > 0.001
	if _env.ssao_enabled != on:
		_env.ssao_enabled = on
		_env.ssil_enabled = on
	if on:
		var s := k * k * (3.0 - 2.0 * k)
		_env.ssao_intensity = AO_INT * s
		_env.ssil_intensity = IL_INT * s


func _look() -> void:
	if _env == null:
		var we := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if we == null or we.environment == null:
			return
		_env = we.environment
		_env.ssao_radius = 1.1
		_env.ssao_power = 1.6
		_env.ssao_detail = 0.5
		_env.ssao_horizon = 0.06
		_env.ssao_light_affect = 0.15       # (mostly the ambient: the moonlit faces keep their light)
		_env.ssao_ao_channel_affect = 0.0
		_env.ssil_radius = 4.0
		_env.ssil_sharpness = 0.98
		_env.ssil_normal_rejection = 1.0
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	var st := _player.stamina() as Stamina if _player != null else null
	var fight := st != null and st.in_fight()
	_want = 1.0 if LightingQuality.tier() >= 2 and not fight else 0.0
