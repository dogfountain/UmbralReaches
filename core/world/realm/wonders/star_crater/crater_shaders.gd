extends RefCounted
## The Star-Fall Crater's surfaces, all procedural: the fused glass ground (cracks lit from the star, plates of
## slightly different tint, the star mirrored in it, a ragged edge where it gives out to salt), the quartz (milky and
## lit from within at the root, clear and deep towards the point, every facet its own value, the star and the moon
## caught in the facets), the star itself (a white-gold gem, turning, its facets shimmering), its threads, corona and
## rays, and the halo that makes it a point of light from far off. Everything moves in the shaders: no per-frame
## script.
## Nothing here takes the lights' direct specular (specular_disabled): a lantern or the star's own light on a
## mirror-flat facet near the eye is a blown-out white blob, so every highlight is drawn here, from the star and
## the moon, at a size that stays a glint.
## (30 Nov, the assets audit: each surface is a .gdshader file beside this one now, preloaded: one Shader resource per kind, the
## crystal shared by the shards and the ridge, nameable by path for the pipeline warm-up.)

const GLASS := preload("res://core/world/realm/wonders/star_crater/glass.gdshader")
const CRYSTAL := preload("res://core/world/realm/wonders/star_crater/crystal.gdshader")
const HEART := preload("res://core/world/realm/wonders/star_crater/heart.gdshader")
const THREAD := preload("res://core/world/realm/wonders/star_crater/thread.gdshader")
const CORONA := preload("res://core/world/realm/wonders/star_crater/corona.gdshader")
const RAYS := preload("res://core/world/realm/wonders/star_crater/rays.gdshader")
const HALO := preload("res://core/world/realm/wonders/star_crater/halo.gdshader")
