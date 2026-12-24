class_name ReactiveQuality
extends RefCounted
## The reactive world's features as named tiers, in one place (Luke, 24 Nov: grass that bends and keeps your trail, footprints,
## ripples, cloth in the wind). Same shape as LightingQuality: the tier is the Settings preset, 0 Low (Performance), 1 Medium
## (Balanced), 2 High (Cinematic). Everything is camera-local, pooled and fixed-size; nothing allocates per frame.
## Budget for the whole set: at most +0.35 ms GPU at High, +0.15 ms at Medium, +0.03 ms at Low (1080p, Apple Silicon), and
## script time under 40 us a frame. Costs are expected (from the Godot docs and the passes' sizes); the lead measures once.
## Each row says what the frame looks like without it (Low must stay a living night, never broken).
##
## feature                 Low     Medium   High     cost (High)    without it
## TRAMPLE texture (px)    0       96       128      ~0.03 ms       grass still parts round the wanderer (push_pos) but forgets him at once
## TRAMPLE stamps          0       8        16       (in the pass)  only the wanderer's own push; no horse, no foes bending the grass
## TRAMPLE steps / s       0       every    every    (in the pass)  --   (a step every frame, never stepped: the spring-back is dt-damped)
## TRAMPLE vertex read     off     on       on       ~0.10 ms       one texture fetch per ground-card vertex near the camera
## PRINTS pooled           24      64       128      ~0.03 ms       no footprints
## PRINT_LIFE (s)          25      50       80       --             prints fade sooner (wet ground and cold hold them longer)
## PUFFS pooled            8       20       36       ~0.02 ms       no dust, mud or splash at a footfall
## STAINS pooled           8       24       48       ~0.03 ms       a fight leaves nothing on the ground
## STAIN_LIFE (s)          30      60       110      --             they go sooner
## WALKERS laying prints   2       4        6        (script)       the wanderer and the horse only; no foes' prints
## RIPPLES live rings      6       12       16       ~0.03 ms       water does not answer a wader (the fen's own rain and fish rings stay)
## CLOTH wind lean        yes     yes      yes      ~0 ms          banners keep their authored yaw (they still flap with the gust)
const TRAMPLE_PX := [0, 96, 128]
const TRAMPLE_STAMPS := [0, 8, 16]                 ## shader array size is 16: the pool never grows
const PRINTS := [24, 64, 128]
const PRINT_LIFE := [25.0, 50.0, 80.0]
const PUFFS := [8, 20, 36]
const STAINS := [8, 24, 48]                        ## blood, soot, scuffs and blow marks (ground_stain.gdshader); no draw while none lies
const STAIN_LIFE := [30.0, 60.0, 110.0]
const WALKERS := [2, 4, 6]
const RIPPLES := [6, 12, 16]                       ## shader loop bound is 16
const REACH := 36.0                                ## m: a pusher or walker farther from the camera than this is left out
const WINDOW := 64.0                               ## m: the trample texture's span (matches trample.gdshaderinc's TRAMPLE_WIN)


static func tier() -> int:
	return clampi(Settings.quality_preset, 0, 2)


static func trample_px() -> int:
	return TRAMPLE_PX[tier()]


static func trample_stamps() -> int:
	return TRAMPLE_STAMPS[tier()]


static func prints() -> int:
	return PRINTS[tier()]


static func print_life() -> float:
	return PRINT_LIFE[tier()]


static func puffs() -> int:
	return PUFFS[tier()]


static func stains() -> int:
	return STAINS[tier()]


static func stain_life() -> float:
	return STAIN_LIFE[tier()]


static func walkers() -> int:
	return WALKERS[tier()]


static func ripples() -> int:
	return RIPPLES[tier()]
