class_name RealPalette
extends RefCounted
## The element palettes of the real-FX kit, as data (docs/skills_aaa/basis.md rule 1: one visual language per element, applied
## to every ability of that element). A palette is a Dictionary of colours; HDR values (> 1) bloom through the locked glow
## (intensity 0.62, bloom 0.06, threshold 1.15), so only a core, a spark head or a fire's inside goes over 1; the bulk (smoke,
## dust, decals) stays dark and desaturated: it is night (rule 5).
##
##   core      the over-bright centre of a flash or a held orb (near white, tinted)
##   hot       the hot edge of the energy: spark heads, the fireball's skin
##   body      the body colour of energy shapes (rings, fields)
##   spark     a spark's head colour           spark_cool   what it cools to
##   ember     a slow, drifting ember
##   smoke     the LIT smoke's albedo (dark: the moon and the cast light shade it, nothing glows it)
##   inner     the smoke's own light while it is hot (a fireball's inside; black for cold elements)
##   dust      the albedo of dust kicked from the ground
##   decal_glow  a decal's emission (cracks that glow, then cool); its hue also tints the dark painted albedo, as a Decal has
##             one modulate for both
##   light     the cast light's colour (LDR hue, 0..1)       light_e     its authored peak energy
##   debris    the albedo of chips and shards                debris_glow  an edge heat while they are fresh
##   haze      the warm tint on heat haze (almost none)
##   negative  true: the element EATS light (a short negative-light dip under the burst)
##   r_edge, r_mid, r_in   the RAMP of a textured shape (real_layer.gdshaderinc): its colour at the eaten edge, between, and deep
##             inside. Fire dies dark red at its torn edge and is yellow-hot inside; the void has a BLACK, smoky fringe that
##             covers what is behind it and burns violet within (never a bright hairline rim: an outline reads as a cartoon).
##   solid     1: the shape covers what is behind it (matter: the void); 0: it only adds light
##
## Load by class_name: RealPalette.of(&"ember"). `custom(colour)` makes one from a single HDR colour (a staff core's tint).

const UMBRAL := &"umbral"      ## violet-black void: implosion, inward pull, absorbed light
const EMBER := &"ember"        ## gold-orange fire: heat, rising, sparks, smoke
const LANTERN := &"lantern"    ## warm-white radiance: motes, steady, never harsh
const STORM := &"storm"        ## cold blue-white arcs: branching, flicker, ozone
const GRAVE := &"grave"        ## pale ash: dust, shards, bone

const DATA := {
	&"umbral": {
		"core": Color(2.6, 1.9, 4.6), "hot": Color(2.0, 1.0, 4.0), "body": Color(0.55, 0.2, 1.3),
		"spark": Color(2.6, 1.5, 4.4), "spark_cool": Color(0.5, 0.15, 1.2), "ember": Color(1.5, 0.6, 3.2),
		"smoke": Color(0.05, 0.035, 0.075, 0.9), "inner": Color(1.3, 0.5, 3.2), "dust": Color(0.17, 0.15, 0.21, 0.55),
		"decal_glow": Color(1.5, 0.32, 2.3),
		"light": Color("#A98BFF"), "light_e": 5.0,
		"debris": Color(0.07, 0.06, 0.09, 1.0), "debris_glow": Color(1.2, 0.4, 2.6),
		"haze": Color(0.5, 0.3, 1.0), "negative": true,
		"r_edge": Color(0.05, 0.0, 0.14), "r_mid": Color(0.7, 0.16, 1.9), "r_in": Color(1.9, 0.85, 3.6), "solid": 0.75,
	},
	&"ember": {
		"core": Color(4.2, 3.0, 1.6), "hot": Color(3.4, 1.5, 0.4), "body": Color(2.6, 0.85, 0.25),
		"spark": Color(3.6, 2.0, 0.7), "spark_cool": Color(1.2, 0.25, 0.05), "ember": Color(2.8, 0.9, 0.2),
		"smoke": Color(0.06, 0.05, 0.05, 0.9), "inner": Color(3.0, 1.1, 0.3), "dust": Color(0.22, 0.19, 0.16, 0.55),
		"decal_glow": Color(2.4, 0.7, 0.15),
		"light": Color("#FF7A4A"), "light_e": 7.0,
		"debris": Color(0.09, 0.075, 0.065, 1.0), "debris_glow": Color(2.6, 0.8, 0.15),
		"haze": Color(1.0, 0.55, 0.25), "negative": false,
		"r_edge": Color(0.5, 0.04, 0.01), "r_mid": Color(2.3, 0.62, 0.08), "r_in": Color(3.4, 2.1, 0.7), "solid": 0.4,
	},
	&"lantern": {
		"core": Color(4.0, 3.5, 2.4), "hot": Color(3.0, 2.4, 1.4), "body": Color(1.6, 1.2, 0.7),
		"spark": Color(3.4, 2.8, 1.6), "spark_cool": Color(1.0, 0.7, 0.3), "ember": Color(2.4, 1.8, 0.9),
		"smoke": Color(0.22, 0.2, 0.16, 0.7), "inner": Color(2.2, 1.7, 0.9), "dust": Color(0.27, 0.24, 0.19, 0.5),
		"decal_glow": Color(2.0, 1.5, 0.7),
		"light": Color("#FFE2A0"), "light_e": 4.0,
		"debris": Color(0.2, 0.18, 0.14, 1.0), "debris_glow": Color(1.8, 1.4, 0.6),
		"haze": Color(1.0, 0.85, 0.5), "negative": false,
		"r_edge": Color(0.7, 0.3, 0.06), "r_mid": Color(1.9, 1.15, 0.36), "r_in": Color(3.0, 2.3, 1.1), "solid": 0.0,
	},
	&"storm": {
		"core": Color(3.2, 3.8, 5.0), "hot": Color(1.6, 2.6, 4.8), "body": Color(0.5, 1.1, 2.8),
		"spark": Color(2.6, 3.4, 5.0), "spark_cool": Color(0.4, 0.8, 2.0), "ember": Color(1.2, 2.0, 4.0),
		"smoke": Color(0.05, 0.06, 0.085, 0.85), "inner": Color(0.9, 1.8, 4.0), "dust": Color(0.15, 0.17, 0.21, 0.5),
		"decal_glow": Color(0.6, 1.4, 3.6),
		"light": Color("#9CC8FF"), "light_e": 6.0,
		"debris": Color(0.07, 0.08, 0.1, 1.0), "debris_glow": Color(0.7, 1.5, 3.4),
		"haze": Color(0.5, 0.8, 1.0), "negative": false,
		"r_edge": Color(0.25, 0.6, 2.4), "r_mid": Color(1.2, 2.2, 4.6), "r_in": Color(3.6, 4.2, 5.0), "solid": 0.0,
	},
	&"grave": {
		"core": Color(2.4, 2.5, 2.4), "hot": Color(1.6, 1.7, 1.5), "body": Color(0.7, 0.72, 0.66),
		"spark": Color(2.0, 2.1, 1.9), "spark_cool": Color(0.5, 0.5, 0.45), "ember": Color(1.0, 1.05, 0.95),
		"smoke": Color(0.23, 0.23, 0.21, 0.8), "inner": Color(0.8, 0.85, 0.75), "dust": Color(0.3, 0.3, 0.27, 0.6),
		"decal_glow": Color(0.5, 0.52, 0.45),
		"light": Color("#D8DCCB"), "light_e": 3.0,
		"debris": Color(0.34, 0.33, 0.29, 1.0), "debris_glow": Color(0.5, 0.5, 0.45),
		"haze": Color(0.8, 0.85, 0.8), "negative": false,
		"r_edge": Color(0.2, 0.21, 0.18), "r_mid": Color(0.75, 0.8, 0.7), "r_in": Color(2.2, 2.3, 2.0), "solid": 0.4,
	},
}


## The palette of an element (&"umbral", &"ember", &"lantern", &"storm", &"grave"); an unknown one is Umbral.
static func of(element: StringName) -> Dictionary:
	return DATA.get(element, DATA[&"umbral"])


## A palette built round one HDR colour (a staff core's tint): the Umbral shapes (smoke, dust, decals stay dark), every glow
## taken from `c`.
static func custom(c: Color) -> Dictionary:
	var p: Dictionary = (DATA[&"umbral"] as Dictionary).duplicate()
	var m := maxf(c.r, maxf(c.g, maxf(c.b, 0.001)))
	var n := Color(c.r / m, c.g / m, c.b / m)
	p["core"] = Color(minf(c.r * 1.3 + 0.8, 5.0), minf(c.g * 1.3 + 0.8, 5.0), minf(c.b * 1.3 + 0.8, 5.0))
	p["hot"] = c
	p["body"] = c * 0.35
	p["spark"] = c * 1.1
	p["spark_cool"] = c * 0.22
	p["ember"] = c * 0.8
	p["inner"] = c
	p["decal_glow"] = c * 0.8
	p["debris_glow"] = c * 0.6
	p["light"] = n
	p["haze"] = n
	p["negative"] = false
	p["r_edge"] = c * 0.3
	p["r_mid"] = c
	p["r_in"] = p["core"]
	p["solid"] = 0.0
	return p
