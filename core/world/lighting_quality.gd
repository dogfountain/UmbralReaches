class_name LightingQuality
extends RefCounted
## The night's lighting features as named tiers, in one place (Luke, 24 Nov: "a fully triple a lighting system, but performance
## cost shouldn't be crazy"). The tier is the Settings preset: 0 Low (Performance), 1 Medium (Balanced), 2 High (Cinematic).
## Budget for the whole lighting rework (both agents): at most +1.0 ms GPU at High, +0.3 ms at Medium, +0 at Low, 1080p on
## Apple Silicon. The environment half (rows ENV) is about 0.25 ms at High; the local-light half (rows LOCAL: the LightDirector's
## bounce pool, contact_ao.gd, the fire shadow) about 0.31 ms. One tier for both: the Settings preset. Costs are expected, from the Godot docs and the 9 / 14 Nov measurements in light_policy.gd; the lead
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
## LOCAL BOUNCE lights         0         2         4         ~0.15 ms     a fire lights a spot, not the people and walls round it
## LOCAL CONTACT blobs         2         12        24        ~0.08 ms     props and trunks float; the wanderer has no foot shadow at 2+
## LOCAL CONTACT_R (m)         10        16        20        --           (reach of the pool)
## LOCAL FIRE_SHADOW_SIZE      0         0.18      0.32      ~0.03 ms     the one fire shadow stays, but hard-edged (High shadows only)
## LOCAL FIRE_HAZE (fog e.)    0         0.14      0.28      ~0.05 ms     camp and hearth fires lit no haze (as before)
## WATER flow normals + streak foam  1 octave  2 oct   2 oct + eddies  ~0.10 ms  rivers standing still, no foam streaks (the pre-24 Nov look)
## WATER caustics (shallow beds)       1 layer   2 layer 2 layer      ~0.04 ms  no light patterns on shallow beds
## WATER shore foam / lapping line     on        on      on          ~0.02 ms  (a depth read the pool already makes; no tier)
## WATER rain rings, wind, storm chop  off rings 1 layer  2 layers     ~0.03 ms  calm water in rain and wind
## WATER bioluminescent glints         off       on      on          ~0.02 ms  no plankton motes in fen and falls' pool
## WATER fall churn (plunge pool)      rings     +foam   +bubbles     ~0.02 ms  the pool is flat water under the foam card
## Water total, High ~0.2 ms, Medium ~0.12 ms (full-screen worst case, expected); river / pool pixels only, nothing per frame
## LOCAL water glint, wet sheen, moon-side rim: shader math, every tier, ~0 ms (no tier: each is a few ALU on pixels that exist)
const SKY_AMBIENT := [0.45, 0.60, 0.60]       ## share of the ambient taken from the sky's baked up/down tint (rest: the flat colour)
const MOON_FOG_ENERGY := [0.0, 0.30, 0.34]    ## the moon's light_volumetric_fog_energy (Atmosphere.MOON_FOG when 0): the beams through canopies
const GROUND_MIST := [1.0, 1.35, 1.5]         ## multiplier on the depth fog's height density (hollows and water)
const EYE_ADAPT := [false, true, true]
const MOON_ATLAS := [1024, 1024, 2048]
const SSAO_HIGH := false                       ## (try: half-resolution, High only; see the row above)
const BOUNCE_N := [0, 2, 4]                ## shadowless bounce omnis kept (the nearest fires and lit windows in reach)
const BOUNCE_REACH := 28.0                 ## m: a source this far from the camera gets none
const CONTACT_N := [2, 12, 24]             ## pooled contact-occlusion decals (the first is always the wanderer's foot shadow)
const CONTACT_CHAR_N := [1, 3, 5]         ## of CONTACT_N, the foot shadows (the wanderer's first, then the nearest folk and foes)
const CONTACT_R := [10.0, 16.0, 20.0]      ## m
const FIRE_SHADOW_SIZE := [0.0, 0.18, 0.32]   ## the fire shadow's light_size: PCSS contact hardening (sharp at the caster, soft far from it)
const FIRE_HAZE := [0.0, 0.14, 0.28]       ## volumetric fog energy of a camp / hearth fire (`fire` meta lights)


const WATER_BIO := [false, true, true]        ## plankton glints in the fen, the mere and the falls' pool


## The water shader's `water_q` (0..2): flow octaves, caustic layers, rain layers, churn detail all read it (realm_water.gdshader).
static func water_q() -> int:
	return tier()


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
