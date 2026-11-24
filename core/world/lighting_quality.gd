class_name LightingQuality
extends RefCounted
## The night's lighting features as named tiers, in one place (Luke, 24 Nov: "a fully triple a lighting system, but performance
## cost shouldn't be crazy"). The tier is the Settings preset: 0 Low (Performance), 1 Medium (Balanced), 2 High (Cinematic).
## Budget for the whole lighting rework (both agents): at most +1.0 ms GPU at High, +0.3 ms at Medium, +0 at Low, 1080p on
## Apple Silicon. The environment half (this file's rows tagged ENV) is about 0.3 ms at High; the local-light half is the
## LightDirector's. Costs are expected, from the Godot docs and the 9 / 14 Nov measurements in light_policy.gd; the lead
## measures once at the end. Each row says what the frame looks like without it (Low must stay dark fantasy, never broken).
##
## feature            Low      Medium    High      cost (High)   without it
## ENV sky ambient    0.45     0.60      0.60      0 (baked)     one flat blue-violet ambient: shaded faces all one colour
## ENV moon shafts    off      0.30      0.34      0 (fog)       fog shows only the haze, no brighter beams (Low has no froxel fog)
## ENV ground mist    1.0      1.35      1.5       0 (depth fog) a thinner haze in the hollows and over water
## ENV eye adapt      off      on        on        0 (script)    the night keeps one exposure in and out of a firelit room
## ENV AgX contrast   1.3      1.3       1.3       0 (curve)     (always on: the tone curve is free)
## ENV moon atlas     1024     1024      2048      +0.25 ms      softer, blockier contact edges of the moon's shadows
## ENV SSAO (half)    off      off       off       +0.3-0.6 ms   not proposed: Luke cut it on 14 Nov; flip SSAO_HIGH to try
const SKY_AMBIENT := [0.45, 0.60, 0.60]       ## share of the ambient taken from the sky's baked up/down tint (rest: the flat colour)
const MOON_FOG_ENERGY := [0.0, 0.30, 0.34]    ## the moon's light_volumetric_fog_energy (Atmosphere.MOON_FOG when 0): the beams through canopies
const GROUND_MIST := [1.0, 1.35, 1.5]         ## multiplier on the depth fog's height density (hollows and water)
const EYE_ADAPT := [false, true, true]
const MOON_ATLAS := [1024, 1024, 2048]
const SSAO_HIGH := false                       ## (try: half-resolution, High only; see the row above)


static func tier() -> int:
	return clampi(Settings.quality_preset, 0, 2)


static func sky_ambient() -> float:
	return SKY_AMBIENT[tier()]


static func moon_fog(base: float) -> float:
	var v: float = MOON_FOG_ENERGY[tier()]
	return base if v <= 0.0 else v


static func ground_mist() -> float:
	return GROUND_MIST[tier()]


static func eye_adapt() -> bool:
	return EYE_ADAPT[tier()]


static func moon_atlas() -> int:
	return MOON_ATLAS[tier()]
