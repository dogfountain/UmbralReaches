# Model check, 27 Nov 2026 (Blender 4.5.17, all 453 GLBs)

Made with `tools/blender/check_models.py` (headless Blender: geometry per mesh) and `tools/blender/glb_materials.py` (the glTF
material flags). Rerun:

```sh
find art assets world core -name '*.glb' -not -path '*/.godot/*' | sort > /tmp/glbs.txt
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P tools/blender/check_models.py -- /tmp/geo.jsonl $(sed "s|^|$PWD/|" /tmp/glbs.txt)
python3 tools/blender/glb_materials.py /tmp/glbs.txt $PWD /tmp/mats.jsonl
```

## Summary

- 453 files, 0 import errors, 0 inside-out closed meshes, 0 mirrored (negative-scale) objects, 0 duplicate faces.
- **Open edges in 439 of 453 files** (2,776,618 boundary edges): the models are built from open pieces (walls, panels, kit parts),
  not closed solids. That is fine only while they are drawn double-sided: their materials say so (974 OPAQUE+doubleSided,
  76 OPAQUE single-sided, 70 MASK (alpha clip)+doubleSided, 2 BLEND+doubleSided). Anything that redraws them with back-face culling
  (a replacement material, a merge, an import override) shows every open piece as a see-through hole from behind.
- Real defects to fix in the Blender sources (below): flipped faces (inconsistent winding) in 16 files, zero-area faces in 32.

## Flipped faces (edges between faces wound in opposite directions)

| file | flipped edges |
|---|---|
| `art/blender/wanderer/wanderer_gen_parts.glb` | 544 |
| `art/models/r37e_spire.glb` | 16 |
| `art/models/props/lamp_niche.glb` | 9 |
| `art/models/props_w2/weirford_watch_hut.glb` | 8 |
| `art/models/props_w2/weirford_inn.glb` | 8 |
| `art/models/props_w2/weirford_cot_b.glb` | 8 |
| `art/models/props_w2/weirford_cot_a.glb` | 8 |
| `art/models/props/lamp_hang.glb` | 5 |
| `art/models/props_w2/weirford_stables.glb` | 4 |
| `art/models/props_w2/weirford_smithy.glb` | 4 |
| `art/models/props/lamp_pane.glb` | 4 |
| `art/models/wonder_hollow_king.glb` | 3 |
| `art/models/props/lamp_post.glb` | 3 |
| `art/models/wonder_cave_0.glb` | 2 |
| `art/models/gothic_bay.glb` | 2 |
| `art/models/aaa/quiller.glb` | 1 |

## Zero-area faces

| file | faces |
|---|---|
| `art/models/grunt_gaunt.glb` | 758 |
| `art/models/grunt_ossuant.glb` | 716 |
| `art/models/upward_falls.glb` | 586 |
| `art/models/vista_bell.glb` | 352 |
| `art/models/grunt_bulwark.glb` | 294 |
| `art/models/grunt_cinder_caster.glb` | 142 |
| `art/models/grunt_crawler.glb` | 128 |
| `art/models/grunt_mite.glb` | 120 |
| `art/models/grunt_wretch.glb` | 104 |
| `art/models/grunt_pilgrim.glb` | 92 |
| `art/blender/wanderer/wanderer_gen_parts.glb` | 92 |
| `art/models/grunt_leaper.glb` | 88 |
| `art/models/grunt_burrower.glb` | 88 |
| `art/models/grunt_tollman.glb` | 70 |
| `art/models/grunt_spitter.glb` | 68 |
| `art/models/grunt_chanter.glb` | 68 |
| `art/models/props/lamp_niche.glb` | 51 |
| `art/models/grunt_quiller.glb` | 48 |
| `art/models/grunt_husk.glb` | 48 |
| `art/models/orchard_mother_tree.glb` | 40 |
| `art/models/props/ember_post.glb` | 32 |
| `art/models/props/lamp_post.glb` | 31 |
| `art/models/props/lamp_pane.glb` | 31 |
| `art/models/props/lamp_hang.glb` | 31 |
| `art/models/props/lamp_cresset.glb` | 29 |
| `art/models/props/chandelier.glb` | 16 |
| `art/models/wanderer_parts.glb` | 13 |
| `art/models/reach_s_castellum.glb` | 12 |
| `art/models/staff.glb` | 8 |
| `art/models/reach_s_arches.glb` | 8 |
| `art/models/props/lore_headstone_cross.glb` | 8 |
| `art/models/wonder_cave_2.glb` | 1 |

## Non-manifold edges (more than two faces on an edge)

| file | edges |
|---|---|
| `art/models/wonder_hollow_king.glb` | 122 |
| `art/models/wonder_sleeper.glb` | 67 |
| `art/models/wonder_cave_0.glb` | 23 |
| `art/models/wonder_cave_6.glb` | 18 |
| `art/models/wonder_cave_3.glb` | 17 |
| `art/models/wonder_cave_1.glb` | 15 |
| `art/models/wonder_cave_5.glb` | 12 |
| `art/models/wonder_cave_4.glb` | 12 |
| `art/models/wonder_cave_2.glb` | 8 |
| `art/models/props/ss_oak.glb` | 2 |
| `art/models/r37_statue.glb` | 1 |
| `art/models/r37_plinth.glb` | 1 |
| `art/blender/wanderer/wanderer_gen_parts.glb` | 1 |

## Single-sided materials (OPAQUE, doubleSided false): these cull their back faces

| file | materials |
|---|---|
| `art/blender/wanderer/wanderer_gen_parts.glb` | trim, cloth, lining, tunic, tunic_trim, cloth2 … |
| `art/models/aaa/bulwark.glb` | BW_SkinGame |
| `art/models/aaa/chanter.glb` | CH_SkinGame |
| `art/models/aaa/cinder_caster.glb` | CC_SkinGame |
| `art/models/aaa/gaunt.glb` | GA_SkinGame |
| `art/models/aaa/husk.glb` | HU_SkinGame |
| `art/models/aaa/ossuant.glb` | OS_SkinGame |
| `art/models/aaa/pilgrim.glb` | PI_SkinGame |
| `art/models/aaa/quiller.glb` | QL_SkinGame |
| `art/models/aaa/spitter.glb` | SP_SkinGame |
| `art/models/aaa/tollman.glb` | TL_SkinGame |
| `art/models/aaa/wanderer.glb` | WA_Skin |
| `art/models/aaa/wretch.glb` | Wretch_Skin |
| `art/models/import/stone_step_platform.glb` | limestone, moss |
| `art/models/toad.glb` |  |
| `art/models/wanderer_parts.glb` | cloth, trim, lining, leather, sole, cord … |
