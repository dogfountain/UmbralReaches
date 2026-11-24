# Spread log (1.5x about (0, 33))

Per file: what was spread, what was left, why. Fires: the fire spreads, its facing point keeps its offset.

- core/world/realm/realm_bosses.gd: BRAZIERS + R34_FIRES spread (fire = sp, facing = new fire + old offset); CrossingFire left (Endgame.O2 local); oss_landing Rect2 left (OssFrame-local). Note: fires "4 m off a track bend" now sit 6 m off (offset x1.5 via sp), still beside the track.
