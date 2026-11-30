extends RefCounted
## The South pass's written lore: waystones, graves, cairns and notices on the southern downs, in the
## oak's shade and by the Well. The carriers are the Waiting Field's builders' (doubled_realm_places.gd: a stone, a
## grave, a notice board, a page under a stone), the texts are in lore_db.gd (poi_r37s_* are the
## places' own, built in realm_pois_south_marches.gd). Built by RealmLore after the places reserved their
## ground, so every piece registers a site and keeps clear of the others.

const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const Places := preload("res://core/world/realm/lore/doubled_realm_places.gd")


static func build(parent: Node) -> void:
	var L: RefCounted = LK.begin(parent, "SouthPlaces", 37037)
	# --- the Southern Downs ----------------------------------------------------------------------
	Places._way(L, "r37s_down_way", "r37s_site_dway", "downs_track", [40.0, 60.0, 200.0, 215.0, 80.0])
	Places._grave(L, "r37s_down_grave", "r37s_site_dgrave", [Vector2(-59.0, 273.0), Vector2(-51.0, 279.0), Vector2(-7.0, 277.0), Vector2(-21.0, 285.0)], false, 3)
	Places._rune(L, "r37s_down_cairn", "r37s_site_dcairn", [Vector2(-79.0, 279.0), Vector2(100.0, 309.5), Vector2(156.0, 310.5), Vector2(-150.0, 313.5)], 0.0)
	# --- the Grandmother Oak ---------------------------------------------------------------------
	Places._notice(L, "r37s_oak_notice", "r37s_site_onotice", [Vector2(-113.0, 233.0), Vector2(-117.0, 236.0), Vector2(-101.0, 232.0), Vector2(-97.0, 235.0)])   # on the approach, past the earth heaped round the roots
	# --- the Well of Echoes ----------------------------------------------------------------------
	# (30 Nov: the candidates were at the Ossuary's south lip and 55 m east of the Well, 110 m from the edge the page is about; now
	# 23 m from WELL_C, 3 m back from the rim (WELL_R 20), each inside the Well's name)
	Places._page_stone(L, "r37s_well_page", "r37s_site_wpage", [Vector2(108.0, 266.5), Vector2(131.0, 289.5), Vector2(91.7, 305.8), Vector2(85.0, 289.5)])
	L.finish()
	L.note("The Southern Downs", Vector3(-37.0, 0, 269.0))
