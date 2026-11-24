# Skills, complete redesign: realistic, Destiny 2 standard

Luke, 24 Nov: "skills need to look like destiny, they look way too cartoonish, they need to be far more realistic. like 5x more
realistic with effects and so on. complete redesign". The 22-23 Nov rework (shaped energy, crescents, shockwaves, flat skill
circles) still reads as cartoon: flat saturated shapes, outlines, uniform glow, no light, no matter, no air.

## What makes AAA ability VFX read real (research)

Sources: Bungie, "Destiny 2: Forsaken - Visual Effects" and "Visual Effects and Animation: Destiny 2 Edition" (bungie.net);
"A Day on the Destiny 2 VFX Team" (ArtStation Magazine, 2023); B. Whitley, "The Destiny particle architecture" (SIGGRAPH, via 80.lv);
"Destiny 2 VFX production tips" (80.lv); Ubisoft, "Making of VFX for Ghost Recon Breakpoint" (80.lv: lightmapped smoke);
Unity, "Real-time fluid simulation in Ignitement" (fire and smoke from a temperature field); UE campfire and spell breakdowns
(80.lv: ~14 layered emitters for one fire; heat distortion from a normal map and a soft mask); Godot Shaders (screen-texture
refraction with hint_screen_texture).

1. **A VFX palette per element.** Bungie defines each element's visual language (shape, colour, motion, sound) and applies it
   to every ability of that element. Ours: Umbral (violet-black void: implosion, inward pull, absorbed light), Ember (gold-orange
   fire: heat, rising, sparks, smoke), Ward/Lantern (warm white light: radiance, motes, steady), Storm (cold blue-white arcs:
   branching, flicker, ozone), Bone and Grave (pale ash: dust, shards).
2. **Layers, not one shape.** A real effect is a stack: an HDR core (a tiny over-bright centre that blooms), a body (flipbook
   flame, smoke or energy with soft edges), secondaries (embers and sparks with stretched, motion-blurred streaks and gravity),
   tertiaries (smoke that lingers and drifts, dust kicked up from the ground), DISTORTION (heat haze, shock refraction through the
   screen texture), LIGHT (a real light that pulses with the effect and lights the ground, the wanderer and the foes), DECALS
   (scorch, frost and cracks that stay and fade), DEBRIS (stones, sparks bouncing on the floor), and camera and audio weight.
3. **Matter and air.** Smoke is lit (lightmapped or normal-mapped flipbooks shaded by the moon and the effect's own light), not
   additive. Fire has temperature (white core, yellow, orange, red tips, dark smoke). Energy has falloff and noise, never a
   flat fill or an outline.
4. **Timing like physics.** Anticipation (gathering, air pulled in), a fast impact (a 1 to 3 frame flash, then the shock), and a
   long tail (smoke, embers, heat shimmer fading over seconds). Ease curves, not linear fades.
5. **Restraint in colour.** Saturated colour only at the hot edge and the core's bloom; the bulk desaturated and dark (it is
   night). The grade must not wash it out.
6. **Readable gameplay.** The danger area is told by the matter itself (ground cracks, a ring of embers, heat shimmer),
   not a flat painted circle.

## How it maps to Godot 4 here

- GPUParticles3D with flipbook textures (smoke, flame, sparks), baked in Blender (tools/blender) as atlases: simulated
  smoke and fire (Mantaflow) rendered to flipbooks with normals for lit smoke. All in-house.
- Spatial shaders: HDR emission cores, soft particles (depth fade), screen-texture refraction (`hint_screen_texture`) for heat
  haze and shockwaves, dissolve and noise erosion, velocity-stretched spark billboards.
- Real OmniLight3D per cast, pooled (core/vfx/shot_light.gd), pulsing with the effect, inside the LightDirector's rules.
- Decals (Decal nodes) for scorch, frost and cracks, pooled and faded.
- Camera shake and hit-stop already exist (player_camera): tie them to each impact; audio layered from core/vfx/sfx.gd.
- PERF (stutter is Luke's top complaint): pool every emitter, light and decal; warm every shader and particle material behind
  the loading screen (pipeline_warm / world_warm); cap concurrent heavy effects; no per-cast instancing of new materials.

## The work

Every skill in core/skills (bolt, lance, nova, storm, well, ward, step, tether, knives, familiar, peal, sealed, the shade knife,
the orb, afflict) and the staff's arts get a full redesign on these rules, judged frame by frame at full size (captures of each
cast's anticipation, impact and tail) against Destiny 2 references, then in motion. Shared building blocks in core/vfx first (a
lit-smoke emitter, sparks, a heat-haze quad, a shock refraction ring, a scorch decal, a pooled cast light), then each skill on them.
