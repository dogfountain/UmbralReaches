class_name StreamingQuality
extends RefCounted
## Draw distance by tier, in one table (Luke, 24 Nov: the Realm spread 1.5x, 1110 x 822 m; "AAA, no pop-in, no stutter").
## The tier is the Settings preset: 0 Low (Performance), 1 Medium (Balanced), 2 High (Cinematic), the same as LightingQuality.
## Medium is what the ranges were before this table (FarDetail's constants), so the tier a player is on today is unchanged;
## Low draws less far (a cheaper frame), High further (the far woods and props hold longer). Every range here still ends in a
## dither fade (FADE_SELF over a margin), but for the land: its tiles geomorph onto the 4 m grid and then cut (terrain_tiles.gd,
## 30 Nov). The table moves where a thing fades, never whether it fades.
## Costs are expected from the 9 / 14 / 16 / 21 Nov measurements quoted in far_detail.gd, flora_emit.gd and terrain_tiles.gd; the
## lead measures once (perf_tour, vsync off, --loading).
##
## row                  Low     Medium   High     what it is
## LAND_FAR_BEGIN (m)   120     150      190      the land's 64 m tiles switch from the 2 m grid to the 4 m grid (terrain_tiles.gd), geomorph then a cut
## FAR_TREE_END (m)     190     230      280      the @far tree meshes end (the canopy shell carries on): flora_emit.gd
## FAR_CARD_END (m)     150     190      230      far leaf cards end (the canopy shell fades in under their last 40 m)
## CANOPY_BEGIN (m)     110     150      190      a forest chunk's canopy shell fades in; always FAR_CARD_END - 40
## PROP_K (x)           0.8     1.0      1.15     the size-class ends of FarDetail.generic_range: clutter 70, small props 130, props 240 m
## RANGE_K (x)          1.2     1.5      1.6      FadeGuard: every authored range is pushed out this far (1.5 was Luke's 7 Nov "show sooner")
## FAR_CAP (m)          340     400      400      FadeGuard: no range past this (the camera's far plane is FarDetail.VIEW_FAR 420)
## SHADOWS              (not here: LightPolicy.MOON_FAR 22 / 28 / 44 m by Settings.shadow_quality, the atlas by LightingQuality.moon_atlas();
##                      past MOON_FAR the land's far shadows are a baked mask: far_shadow.gd)
##
## Why these numbers: at 1110 m across the camera still sees VIEW_FAR 420 m and the depth fog is most of the way in by then (~0.82
## at 420 m since the 30 Nov fog: atmosphere.gd FOG_END 520, FOG_CURVE 0.8; LL-30), so the spread
## does not lengthen what is drawn; it lowers the density in it. The ranges stay what the 14 Nov hill test set (woods bare
## between 85 and 200 m); Low gives 40 m back of each (a hill view reads thinner, the walk through the woods is the same).
const LAND_FAR_BEGIN := [120.0, 150.0, 190.0]
const FAR_TREE_END := [190.0, 230.0, 280.0]
const FAR_CARD_END := [150.0, 190.0, 230.0]
const CANOPY_BEGIN := [110.0, 150.0, 190.0]
const PROP_K := [0.8, 1.0, 1.15]
const RANGE_K := [1.2, 1.5, 1.6]
const FAR_CAP := [340.0, 400.0, 400.0]


static func tier() -> int:
	return clampi(Settings.quality_preset, 0, 2)


static func land_far_begin() -> float:
	return LAND_FAR_BEGIN[tier()]


static func far_tree_end() -> float:
	return FAR_TREE_END[tier()]


static func far_card_end() -> float:
	return FAR_CARD_END[tier()]


static func canopy_begin() -> float:
	return CANOPY_BEGIN[tier()]


static func prop_k() -> float:
	return PROP_K[tier()]


static func range_k() -> float:
	return RANGE_K[tier()]


static func far_cap() -> float:
	return FAR_CAP[tier()]
