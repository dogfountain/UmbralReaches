extends RefCounted
## West Marches: the places' writings (graves, notices, pages) laid along the new ground by RealmLore,
## in the manner of doubled_realm_places.gd (same carriers, same camp keep-out). Texts: west_marches_texts.gd. Built
## before the stamp and the flora, so every piece registers a site and keeps clear of the others.

const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const DoubledPlaces := preload("res://core/world/realm/lore/doubled_realm_places.gd")


static func build(parent: Node) -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--no-r37-west":
			return
	var L: RefCounted = LK.begin(parent, "R37WestPlaces", 37037)
	# --- Weirford ------------------------------------------------------------------------------
	DoubledPlaces._grave(L, "wf_grave", "r37w_wf_grave", [Vector2(-324.0, 94.5), Vector2(-326.0, 98.0), Vector2(-322.0, 99.0)], false, 4)
	# --- the Sorrow's Banks --------------------------------------------------------------------
	DoubledPlaces._notice(L, "sr_ford", "r37w_sr_ford", [Vector2(-289.0, -52.5), Vector2(-281.0, -44.5), Vector2(-296.0, -70.5)])
	DoubledPlaces._grave(L, "sr_reeve", "r37w_sr_reeve", [Vector2(-342.0, -49.5), Vector2(-328.0, -70.5), Vector2(-348.0, -34.5)], true)
	DoubledPlaces._page_stone(L, "sr_boats", "r37w_sr_boats", [Vector2(-333.0, -4.5), Vector2(-339.0, -19.5), Vector2(-312.0, 44.5)])
	# --- the empty plinth (the old valley) -------------------------------------------------------------------
	DoubledPlaces._notice(L, "hr_warning", "r37w_hr_warning", [Vector2(-290.5, -136.5), Vector2(-294.5, -128.5), Vector2(-286.5, -142.5)])
	DoubledPlaces._grave(L, "hr_mason", "r37w_hr_mason", [Vector2(-291.0, -149.5), Vector2(-288.0, -152.0), Vector2(-283.0, -158.0)], false, 1)       # (south of the plinth by the track's end; A Lamp for the Palm sends you here)
	DoubledPlaces._page_stone(L, "hr_boy", "r37w_hr_boy", [Vector2(-283.0, -187.5), Vector2(-297.0, -194.5), Vector2(-291.0, -194.5)])
	# --- the Siege Lines -------------------------------------------------------------------------
	DoubledPlaces._page_stone(L, "sg_roll_1", "r37w_sg_roll_1", [Vector2(-319.0, 177.5), Vector2(-323.0, 181.5), Vector2(-317.0, 171.5)])
	DoubledPlaces._page_stone(L, "sg_roll_2", "r37w_sg_roll_2", [Vector2(-279.0, 175.5), Vector2(-283.0, 169.5), Vector2(-273.0, 179.5)])
	DoubledPlaces._page_stone(L, "sg_roll_3", "r37w_sg_roll_3", [Vector2(-294.0, 310.5), Vector2(-282.0, 319.5), Vector2(-306.0, 304.5)])
	DoubledPlaces._grave(L, "sg_grave", "r37w_sg_grave", [Vector2(-279.0, 207.5), Vector2(-277.0, 217.5), Vector2(-281.0, 195.5)], true, 0)
	L.finish()
	L.note("The Outer Marches, west (r37)", Vector3(-312.0, 0.0, 60.5))
