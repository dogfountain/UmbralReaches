extends "res://core/life/progression/charm_pickup.gd"
## A staff core lying in the world (progression, r28): the charm's casket (charm_chest.gd), tinted (no light of its own:
## the glint and motes carry it at night). [E] takes it; with the Hollow Core in the orb it goes in at once, otherwise it
## waits to be set at a fire (kindling.gd _on_item says which). Since 30 Nov no core lies in the open (UpgradeDB.CORE_SPOTS:
## the hidden places pay them); this stays for a spot given an `at` again.


func interact(_by: Node) -> void:
	if Travel.count(item_id) > 0:
		return
	Travel.give(item_id, 1)
	remove_from_group(Groups.INTERACTABLE)
	var tint: Color = ItemDB.def(item_id).get("tint", Color.WHITE)
	Vfx.burst(global_position + Vector3.UP * 0.55, Color(tint.r * 2.6, tint.g * 2.6, tint.b * 2.6), {"count": 40, "life": 0.7, "speed": Vector2(1.0, 4.0), "size": 0.045, "gravity": -2.0, "trail": 0.07})
	Sfx.chime("pickup", global_position, -4.0, 0.9)
	var tw := create_tween()
	tw.tween_property(_vis, "scale", Vector3.ONE * 0.01, 0.4)
	tw.parallel().tween_property(_glint, "scale", Vector3.ONE * 0.01, 0.4)
	tw.tween_callback(queue_free)
