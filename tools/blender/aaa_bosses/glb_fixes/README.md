# Post-build fixes to shipped boss glbs and textures (10 Dec, critic round 3)

Plain python 3.13 with numpy (Blender's bundled one), each a one-shot edit of an INSTALLED file from the author's scratchpad (paths inside still point there:
`FC` = /private/tmp/claude-501/.../agents/FC, `R` = art/models/bosses). None of them is wired into `aaa_boss.py`: a rebuild from the specs brings the old
state back, like the Abbot's face (`../abbot_face/README.md`, docs/PROBLEMS.md BM2).

| script | what | file it makes |
|---|---|---|
| `tw_eyes_fix.py in out` | Thornwarden F-09: the two eye spheres (G_Gear, 252 tris at x +-0.083) pressed in to flat lenses 2 mm proud of the head's tube (half of each stood outside the skull) | vb_thornwarden.glb |
| `tw_forelegs_fix.py in out` | Thornwarden (23 Dec): the elbows flicked over the shoulders and back in "mend" and "thornstorm"; both clips' forelegs re-solved. Plain and self-contained (no scratchpad): run it on any glb that carries the old clips; it stops if a joint of any clip still jumps on its own. The cause is fixed in `../../aaa/quad_rig.py` for the next bake | vb_thornwarden.glb |
| `wa_toes_rm.py in out` | Warden F-15/BM9: the gold "comb" at the cone's edge was a foot: the toes and ankle bits (G_Body, 2906 tris, y 0.2-0.25) poking out of the slit | vb_ascended_warden.glb |
| `wa_gloss.py out.jpg` | Warden F-16: hands/forearms were metal 0.99 / roughness 0.28 (a mirror): roughness floored at 0.47 on their body-atlas texels | ascended_warden_body_orm.jpg |
| `wa_cone_dither.py out_albedo out_emit` | Warden F-14: luminance noise (sigma 2.2) on the light cone's texels breaks the 8-bit banding rings (only the emission file is installed: the albedo is flat) | ascended_warden_gear_emit.jpg |
| `an_face_fix.py out.jpg` | Anchoress F-12: face/neck texels scaled from grey (129,120,117) to the hands' tan (124,98,86), 0.9 blend, detail kept | anchoress_body_albedo.jpg |

The Abbot's three (`f04_flip.py`, `f03_fold.py`, `f03_matte.py`) are in `../abbot_face/`.
| `an_lantern_fix.py out_emit.jpg` | Anchoress F-13: the lantern glass (12 tris, Cloth_lantern_0) had emission 603 (rgb sum) over its whole face, a white octagon: x0.5 | anchoress_gear_emit.jpg |
