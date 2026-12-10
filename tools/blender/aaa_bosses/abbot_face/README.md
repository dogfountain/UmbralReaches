# The Bone Abbot's shipped face (10 Dec) is NOT built by bone_abbot.py alone

`aaa_boss.py --boss bone_abbot` rebuilds the old folded face. The shipped `art/models/bosses/vb_bone_abbot.glb` is that glb with its face region
replaced by a patch cut from the new high (`skull()` in `../bone_abbot.py`). These scripts are copied unchanged from the author's scratchpad
(FC = /private/tmp/claude-501/.../agents/FC): every path in them (`FC`, `REPO`, the sandbox `tmp/`, `tex/`, `cand/`, `backup/`) still points there.
Point them at a work dir before running; `backup/art_models_bosses/` there held the glb and textures as they were before the patch.

Order (1 needs Blender through `rv.sh`/`run_guarded.sh`; 2-5 are `assemble.sh abbot`, plain python 3.13 with numpy):
1. `FC_STAGES=fc_patch FC_PATCH_TRIS=14000 rv.sh <log> fc_abbot_head.py` : patch cut from the new high, decimated, UV island, body atlas baked -> `tmp/abp.npz`, `tex/bone_abbot/*`
2. `ab_patch_merge.py` : old face triangles out, patch in, `ab_seal.py` zippers the seam (610 tris) and plugs the patch's 7 holes, atlas composited
3. `fb_fill.py bone_abbot body ...` (FB_DIL=12) : dilates the unpainted atlas texels
4. `fb_plug.py in out 0.5 100 0.20 6118` : cones under the robe where the legs are culled (rise 0.20; 0.55 poked out as white slivers)
5. `ab_emit_conc.py body_emit.jpg` : socket glow squared (the bake was SOCKET_GLOW 0.25; the constant is now 0.15)

Produced (10 Dec, installed): vb_bone_abbot.glb 11265968 B, md5 fe543aa64dae0226c1500c7b7b22594e; bone_abbot_body_emit.jpg md5 a9200f9fe8e0ac35c6630dc88b6727fe.
Not yet wired into the build: until it is, a rebuild from `bone_abbot.py` alone brings the old face back (docs/PROBLEMS.md BM2).

## Critic round 3 (10 Dec): three more steps on the installed glb, in this order (plain python, after step 5)
6. `f04_flip.py in out` : 785 head triangles whose face normal opposes their vertices' normals (inverted patch triangles: a two-sided shader flips the normal of a back-facing triangle, so they were lit from inside: the chin shards) get their winding swapped
7. `f03_fold.py in out` : the patch's folded-over triangles (normal z < -0.02, front of the head, 4623 tris: the goggle rings round the orbits and the pouch's inside-out walls) deleted
8. `f03_matte.py glb orm_in orm_out` : orm roughness >= 0.91, metal 0 on the orbit texels (6071 tris within 26 mm of the eyes): the hot spots of the glossy "lenses"
Still open (BM7/BM8 stay open): behind the deleted rings the orbit is layered chessboard-shaded patch walls and the ember ball; the old 44-vertex nose/mouth window and its 208-triangle pouch are still there. The real fix is a rebuilt orbit/nose in `skull()` and a re-cut patch.
