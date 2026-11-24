class_name LightingQuality
extends RefCounted
## The lighting system's tiers in ONE table (Luke, 24 Nov: "a fully triple a lighting system, but performance cost
## shouldn't be crazy"). Every lighting feature is a row: its value per tier (0 Low / 1 Medium / 2 High, indexed by
## Settings.detail, which the presets set: Performance = 0, Balanced = 1, Cinematic = 2), its GPU cost on Luke's Mac at 1080p
## (estimates until the one end measurement), and what the night looks like without it.
## Budget of the whole rework: +1.0 ms at High, +0.3 ms at Medium, +0 at Low; the local-light share is ~0.4 ms at High.
## (The environment's rows (sky ambient, volumetrics, exposure, tone) are the other agent's, added to this table by the lead.)
##
##   feature               Low       Medium    High      cost (High)  without it
##   BOUNCE lights         0         2         4         ~0.15 ms     a fire lights a spot, not the people and walls round it
##   CONTACT blobs         2         12        24        ~0.08 ms     props and trunks float; the wanderer has no foot shadow at 2+
##   CONTACT_R (m)         10        16        20        --           (reach of the pool)
##   FIRE_SHADOW_SIZE      0         0.18      0.32      ~0.03 ms     the one fire shadow stays, but hard-edged (High shadows only)
##   FIRE_HAZE (fog e.)    0         0.14      0.28      ~0.05 ms     camp and hearth fires lit no haze (as before)
##   water glint, wet sheen, moon-side rim: shader math, every tier, ~0 ms (no tier: each is a few ALU on pixels that exist)

const BOUNCE_N := [0, 2, 4]                ## shadowless bounce omnis kept (the nearest fires and lit windows in reach)
const BOUNCE_REACH := 28.0                 ## m: a source this far from the camera gets none
const CONTACT_N := [2, 12, 24]             ## pooled contact-occlusion decals (the first is always the wanderer's foot shadow)
const CONTACT_CHAR_N := [1, 3, 5]         ## of CONTACT_N, the foot shadows (the wanderer's first, then the nearest folk and foes)
const CONTACT_R := [10.0, 16.0, 20.0]      ## m
const FIRE_SHADOW_SIZE := [0.0, 0.18, 0.32]   ## the fire shadow's light_size: PCSS contact hardening (sharp at the caster, soft far from it)
const FIRE_HAZE := [0.0, 0.14, 0.28]       ## volumetric fog energy of a camp / hearth fire (`fire` meta lights)


static func tier() -> int:
	return clampi(Settings.detail, 0, 2)
