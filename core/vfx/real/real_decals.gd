class_name RealDecals
extends RefCounted
## The painted textures of the real-FX kit: made once by tools/gen_vfx_textures.py (numpy, in-house), imported like any other
## art, shared by every effect. All of them are GREY: the element colours them in the shader or on the Decal (PoE's way: one
## painted shape serves every element).
##   NOISE   256, tiling: R soft, G billow, B veins, A crackle (the distortion and erosion of everything)
##   FLOW    512, tiling, running along V: R fire, G wisp, B arc, A streak (what a surface or a strip scrolls)
##   SHAPE   512, painted once: R starburst, G crescent, B torn ring, A splat (what a card shows)
##   BOLT    four lightning strokes side by side along V: R core, G glow
##   FLIP    an 8 x 8 flipbook of one simulated burst of smoke: RG normal, B heat, A density
## Decals, three maps a kind (albedo with coverage in alpha, emission, normal): crack, scorch, frost, lichtenberg (the burn of a
## lightning strike), sigil_lantern and sigil_umbral (engraved circles: a ward's, a well's).

const NOISE := preload("res://art/textures/vfx/noise_pack.png")
const FLOW := preload("res://art/textures/vfx/flow_pack.png")
const SHAPE := preload("res://art/textures/vfx/shape_pack.png")
const BOLT := preload("res://art/textures/vfx/bolt_strip.png")
const FLIP := preload("res://art/textures/vfx/puff_flip.png")
const SETS := {
	&"crack": [preload("res://art/textures/vfx/decal_crack_a.png"), preload("res://art/textures/vfx/decal_crack_e.png"), preload("res://art/textures/vfx/decal_crack_n.png")],
	&"scorch": [preload("res://art/textures/vfx/decal_scorch_a.png"), preload("res://art/textures/vfx/decal_scorch_e.png"), preload("res://art/textures/vfx/decal_scorch_n.png")],
	&"frost": [preload("res://art/textures/vfx/decal_frost_a.png"), preload("res://art/textures/vfx/decal_frost_e.png"), preload("res://art/textures/vfx/decal_frost_n.png")],
	&"lichtenberg": [preload("res://art/textures/vfx/decal_lichtenberg_a.png"), preload("res://art/textures/vfx/decal_lichtenberg_e.png"), preload("res://art/textures/vfx/decal_lichtenberg_n.png")],
	&"sigil_lantern": [preload("res://art/textures/vfx/decal_sigil_lantern_a.png"), preload("res://art/textures/vfx/decal_sigil_lantern_e.png"), preload("res://art/textures/vfx/decal_sigil_lantern_n.png")],
	&"sigil_umbral": [preload("res://art/textures/vfx/decal_sigil_umbral_a.png"), preload("res://art/textures/vfx/decal_sigil_umbral_e.png"), preload("res://art/textures/vfx/decal_sigil_umbral_n.png")],
}


## [albedo, emission, normal] of a decal kind; an unknown kind is a scorch.
static func textures(kind: StringName) -> Array:
	return SETS.get(kind, SETS[&"scorch"])
