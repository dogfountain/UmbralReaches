# Skills: the basis (what Path of Exile does, and what we took)

Luke, 9 Dec: "i want you to make the skills actually look good, take inspiration from poe and how detailed they are, not like
these fake particles and nonsense we have now, this is for every skill." Two earlier rounds were refused: the 22-23 Nov one as
cartoon (flat saturated shapes, outlines, uniform glow), the 24 Nov one as "fake particles" (sprays of soft additive dots with no
shape, no matter and no light). This page is the research the third round stands on. `kit.md` is the kit and every skill's recipe.

## What Path of Exile does

1. **Painted greyscale textures, coloured in the shader.** The artists paint flames, wisps, arcs and cracks in grey; one texture
   serves every element because a colour ramp is applied at draw time. Detail comes from the paint, not from particle counts.
2. **Shapes are meshes.** A ring, a dome, a column, a cone, a ribbon: a simple mesh with a texture SCROLLING over it (two layers at
   different speeds, one bending the other), multiplied by a mask. The silhouette is the mesh; the life is the scroll.
3. **Erosion, not fading.** Effects appear and die by an alpha threshold eating the texture (alpha erosion), with a hot colour
   just behind the eaten edge. Nothing fades out as a uniform ghost.
4. **Matter.** Stones and shards are real lit meshes thrown as particles; smoke is a flipbook with normals so the cast's own light
   shades it; frames are blended so a slow flipbook does not stutter.
5. **The ground remembers.** Decals with normal maps (cracks, scorches, sigils) stay after the flash, their emission cooling.
6. **Real lights, few particles.** A cast lights the scene with a short real light. Particles are the accent: a dozen streaks.
7. **Staged timing.** Anticipation (a gather), a one-to-three frame flash, the body, a long quiet tail. Different layers start
   and end at different times so no frame is the same picture twice.
8. **Readability rules** (shared with Riot's): value contrast carries the read, saturation only at the hot edge, the gameplay
   area is told by the brightest, sharpest layer, and the screen is kept clear of noise that carries no information.

## Sources

Read:
- Ivan Leong (GGG), "Creating Game Effects in Path of Exile", ExileCon 2019: youtube.com/watch?v=KxXJn1DOuzw
- Alexander Sannikov (GGG), "Rendering Path of Exile 2", ExileCon 2023: youtube.com/watch?v=TrHHTQqmAaM
- Alexander Sannikov, "The Engine of Path of Exile", ExileCon 2026: youtube.com/watch?v=Qxn7p2Hdqy0
- GGG development posts: pathofexile.com/forum/view-thread/2198905, /2907745, /3406424, /2027497, /2073653
- What the game's files hold (texture and mesh lists per effect): github.com/adamthedash/poe_data_tools, poedb.tw, poe2db.tw
- Riot's rules: vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips
- Techniques: klemenlozar.com/frame-blending-with-motion-vectors/ (flipbook blending),
  vfxdoc.readthedocs.io/en/latest/shaders/alpha-erosion/ (erosion), simonschreibt.de/gat/stylized-vfx-in-rime/ (mesh shapes),
  jangafx.com/insights/diablo-3-vfx-experiments, realtimevfx.com/t/vfx-basics-creating-the-scrolling-texture-with-mask-setup/1966

Not read (say so if they matter later): ArtStation breakdowns (403), Riot's VFX style guide PDF, the GDC talk "The VFX of
Diablo", Sannikov's 2019 talk. Google's image search asked for a CAPTCHA and was left alone. Nothing was downloaded: every texture
and mesh is generated in-house (`tools/gen_vfx_textures.py`, `tools/gen_vfx_meshes.py`).

## What that means here (the rules a recipe is held to)

- A skill is a few TEXTURED SHAPES first, then a mark on the ground, a light, some matter; particles last and few
  (`RealFx.sparks` is scaled to about a dozen streaks).
- Each skill has one silhouette you can name: the Bolt a comet, the Lance a crown of fire, the Nova a wall racing out, the Ward a
  sigil with a curtain on its rim, the Step a torn rift, the Peal a fan of golden flame, the Storm real lightning, the Tether a
  chain and a seal, the Well a whirlpool, the Familiar a column of flame, the Knives a fan of daggers.
- The five palettes in `core/vfx/real/real_palette.gd` are the colour script. A ramp runs dark edge, saturated middle, pale only
  at the hot spot. A ramp that is pale too early whites out every shape (it was lowered for umbral and lantern).
- The owner's glow and camera budget is fixed (glow 0.62, bloom 0.06, HDR threshold 1.15, glow levels 0 and 1, no far depth of
  field, no shadows from the lantern). An effect must read by shape, value and motion. Brightness is not a fix.

## What went wrong on the way (do not do these again)

- A bright hairline rim, or a flat card seen edge-on from the camera behind the wanderer, is a cartoon outline or a white hoop.
- A clean `tear` ring is a gear icon; a patterned dome is a lattice ball; a strongly twisted cone drawn both sides is a lattice.
- The `streak` look on a standing wall is grass bristles, and as a ring on the ground it is hatch dashes. Use `wisp` or `fire`.
- A filled band on the ground is a white box. Use a thin rim, broken rays and a low veil.
- `flash` above about 0.4 m is a white ball. Sparks that are many, long-lived or fast are fireworks.
- A crack decal wider than about 2.4 m is a spider web. Scorch emission at 6 m shows as blue snakes.
- A sliver's flat facets, glowing, are flat triangles in the air: slivers are dark glass with a sheen (`RealFx.debris`).
- Dark smoke at night is a black cut-out.
- A shape that sits on something solid with the default 0.3 m depth fade loses everything in front of that thing: set `soft`
  small where it is meant to touch. And put it where the thing is DRAWN: the staff's orb is the model's `Prop_Orb` bone, not the
  gear's orb node (0.25 m higher), which is why the first orb flame floated.
- Capture in the world, from behind the wanderer, before calling anything done: the bench flatters.
