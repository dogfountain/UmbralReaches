# Waymarks and breadcrumbs (core/world/realm/realm_waymarks.gd)

Scale-3 landmarks along every way (RealmLayout.PATHS, the Reaches' too), module "waymarks", built after the stamp and before the
flora. Rule: walk each way in 5 m steps; a pull is a registered site (reach 7 m) or a named place within 30 m of the road or a
waymark; after 70 to 135 m with none, put one beside the way (side, offset hw+half+1.6 / 3.6 / 6.5, up to 14 m on) where the footprint
is clear (LK.clear_of, 1.4 m), dry, inside BOUNDS-14 and the ground's rise is small. Kinds follow the biome's weights. Night: lit kinds
are group `night_signal` nodes (LightSignatures rows, jewel tones: amber shrines, teal/violet lamps by biome, violet/cyan menhirs,
crimson warning posts) with their own coloured light, capped at 44 and faded by LightPolicy. Breadcrumbs: for each world_poi named
hermit_cache_*, cave_*, climb_stair_* between 48 and 330 m from a way, 3..9 cairns run from the way to it, tighter as they go, the
last one glowing. `-- --no-waymarks` turns it off.

## Props still to model in Blender (not faked in code)
fallen tree across a stream with a log bridge; fox den; spring with a cup (basin, trickle, tin cup); gibbet (a real one: the warning
post uses the lantern pole and a leaning fingerpost); cloth and ribbon variants in crimson, saffron and indigo (the lore flags are
single-toned; per-instance colour is not available); candle clusters and offering bowls for the shrines; a proper small hut ruin
(the hut is dry-stone walls); a pack and bedroll set tied for the dead camp; chalk arrows and hand-carved trail marks for the
breadcrumbs (they are cairns and the lore flags).
