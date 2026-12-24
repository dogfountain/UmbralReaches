extends RefCounted
## Whether a menu may open now. While the wanderer is hollowing (the 0.9 s before the respawn, core/player/
## player_vitals.gd hollow()) none does: the respawn's timer does not wait for a window, and the screen opening
## on it paused the world over a teleport. Nor while a cutscene or a framed conversation holds the camera (30 Nov:
## audit CAM-9): photo mode, the map or a panel opened over a scene left the scene running unseen and, when it ended, the
## follow camera and the HUD came back under the menu. The new game's opening shot is such a scene too (group `opening_shot`:
## Cine.playing() does not know it). A caller that may open over a world-running scene, which now pauses with the world (the
## settings menu: Esc in a scene is a pause), passes `scene_ok` true.
## Preload it (`const MenuGate := preload("res://ui/menu_gate.gd")`).


static func blocked(node: Node, scene_ok := false) -> bool:
	var p := node.get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	if p != null and p.is_hollowing():
		return true
	return not scene_ok and (Cine.playing() or node.get_tree().get_first_node_in_group(&"opening_shot") != null)
