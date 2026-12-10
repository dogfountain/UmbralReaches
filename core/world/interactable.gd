class_name Interactable
extends Node3D
## Something the wanderer can use with E. Add to Groups.INTERACTABLE in _ready.

func _init() -> void:
	var area := Area3D.new()
	area.name = "InteractSense"
	area.collision_layer = Layers.INTERACT
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	var reach := interact_reach()
	sph.radius = reach if reach > 0.0 else 1.6
	cs.shape = sph
	area.add_child(cs)
	add_child(area)


func can_interact() -> bool:
	return false


func interact_text() -> String:
	return ""


func interact(_by: Node) -> void:
	pass


## How the wanderer acts it out: &"cast" (the staff spell gesture, burst and sound: fires, wards,
## bells), &"talk" (nothing magical: the NPC answers in its own voice), &"use" (a plain reach of the
## hand). Anything with an npc_life (`life`) is a person. Override for magic.
func interact_feel() -> StringName:
	return &"talk" if get("life") != null else &"use"


## True for someone who stands behind a counter: the sight test (a wall between you) does not apply to them.
func ignores_sight() -> bool:
	return false


## True for a prompt that gives way to any other in reach, however near (a passer-by's greeting beside a brazier or a well).
func yields_prompt() -> bool:
	return false


## Override to use a wider reach than the player's default. <= 0 means use the player range.
func interact_reach() -> float:
	return -1.0


## A second action on the same prompt, taken by holding [interact] for HOLD_ALT seconds (30 Nov, SYS-9: a lit fire had
## "Tend the fire" and "Make camp" as two prompts a metre apart). A tap still does interact(); while can_alt() is true the
## tap is taken on release, so the first action waits for the key to come up. The prompt draws alt_text() on a second cap of the
## key, "Hold: <alt_text()>", ringed as the hold fills (ui/hud.gd).
const HOLD_ALT := 0.5


func can_alt() -> bool:
	return false


func alt_text() -> String:
	return ""


func alt_interact(_by: Node) -> void:
	pass


static func prompt_key() -> String:
	if Settings.using_pad:                      # the last input was a pad: name its button
		for ev in InputMap.action_get_events("interact"):
			if ev is InputEventJoypadButton:
				return InputSetup.pad_name((ev as InputEventJoypadButton).button_index)
	# (30 Nov, UI-13: named by InputSetup, the one layout-aware namer: AZERTY's A for the physical Q, a PlayStation pad's Cross)
	for ev in InputMap.action_get_events("interact"):
		if ev is InputEventKey:
			return InputSetup.key_name(ev as InputEventKey)
		if ev is InputEventJoypadButton:
			return "X"
	return "E"
