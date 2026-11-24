"""The rock library's families and variants (docs/world_aaa/rocks_blender.md). One GLB, one texture atlas and one
.blend per family. dims are Blender (x width, y depth, z height above ground); RockKit (core/world/realm/rock_kit.gd)
picks the variant whose proportions are nearest a request and scales it to the asked extents.

Each entry: name -> (generator, kwargs, LOD0 triangle target, tags)."""

FAMILIES = {
    # small scatter stones and rubble (realm_flora's stones, rubble, site_props stone/stone2, warm-up rocks)
    "stones": {"atlas": 1024, "lod": (0.5, 0.2), "variants": {
        "stone_01": ("stone", dict(dims=(0.55, 0.48, 0.34), style="round"), 340, []),
        "stone_02": ("stone", dict(dims=(0.6, 0.45, 0.36), style="angular"), 380, []),
        "stone_03": ("stone", dict(dims=(0.7, 0.55, 0.22), style="flat"), 320, []),
        "stone_04": ("stone", dict(dims=(0.55, 0.4, 0.38), style="wedge"), 340, []),
        "stone_05": ("stone", dict(dims=(0.9, 0.75, 0.5), style="round"), 420, []),
        "stone_06": ("stone", dict(dims=(0.85, 0.7, 0.5), style="angular"), 440, []),
        "stone_07": ("stone", dict(dims=(0.42, 0.36, 0.2), style="flat"), 260, []),
        "stone_08": ("stone", dict(dims=(0.45, 0.38, 0.32), style="angular"), 300, []),
    }},
    # boulders at places, border spill, shores, the henge's altar stone
    "boulders": {"atlas": 2048, "lod": (0.42, 0.13), "variants": {
        "boulder_01": ("boulder", dict(dims=(2.2, 1.8, 1.4), style="round"), 2800, []),
        "boulder_02": ("boulder", dict(dims=(2.4, 2.0, 1.6), style="block"), 3400, []),
        "boulder_03": ("boulder", dict(dims=(3.6, 1.9, 0.8), style="slab"), 3000, []),
        "boulder_04": ("boulder", dict(dims=(2.0, 1.7, 1.5), style="split"), 3400, []),
        "boulder_05": ("boulder", dict(dims=(1.2, 1.1, 1.8), style="tall"), 2600, []),
        "boulder_06": ("boulder", dict(dims=(1.6, 1.2, 0.55), style="round"), 2000, []),
        "boulder_07": ("boulder", dict(dims=(1.4, 1.2, 0.75), style="block"), 2200, []),
        "boulder_08": ("boulder", dict(dims=(1.0, 0.9, 0.8), style="round"), 1800, []),
        "boulder_09": ("boulder", dict(dims=(2.8, 2.2, 1.9), style="block"), 3800, []),
        "boulder_10": ("boulder", dict(dims=(1.6, 1.2, 0.5), style="slab"), 2000, []),
    }},
    # standing stones, menhirs, trilithon uprights (no tenon: it read as a cap) and lintels, cut blocks, grave and wayside slabs
    "slabs": {"atlas": 2048, "lod": (0.45, 0.15), "variants": {
        "menhir_01": ("slab", dict(dims=(0.9, 0.5, 3.2), taper=0.3, crown="broken"), 2200, ["tapered"]),
        "menhir_02": ("slab", dict(dims=(1.1, 0.6, 2.6), taper=0.35, crown="round"), 2200, ["tapered"]),
        "menhir_03": ("slab", dict(dims=(1.0, 0.55, 2.9), taper=0.25, crown="peak"), 2200, ["tapered"]),
        "upright_01": ("slab", dict(dims=(1.3, 1.0, 5.6), taper=0.1, crown="broken"), 2800, []),
        "upright_02": ("slab", dict(dims=(1.6, 1.3, 7.4), taper=0.12, crown="broken"), 3000, []),
        "leaner_01": ("slab", dict(dims=(2.6, 1.8, 4.0), taper=0.18, crown="broken"), 3000, ["tapered"]),
        "wall_01": ("slab", dict(dims=(5.3, 2.6, 6.0), taper=0.16, crown="broken"), 3400, []),
        "lintel_01": ("slab", dict(dims=(6.0, 1.2, 0.9), lintel=True), 2600, ["lintel"]),
        "lintel_02": ("slab", dict(dims=(5.2, 1.4, 1.1), lintel=True), 2600, ["lintel"]),
        "block_01": ("slab", dict(dims=(1.15, 0.72, 0.6), taper=0.0, crown="broken"), 1600, []),
        "block_02": ("slab", dict(dims=(1.3, 0.8, 0.45), taper=0.0, crown="broken"), 1600, []),
        "head_01": ("slab", dict(dims=(0.55, 0.16, 0.78), taper=0.1, crown="round", flat_front=True), 1200, ["flat_front"]),
        "head_02": ("slab", dict(dims=(0.6, 0.25, 1.2), taper=0.3, crown="broken", flat_front=True), 1400, ["flat_front", "tapered"]),
        "head_03": ("slab", dict(dims=(0.9, 0.32, 1.5), taper=0.2, crown="peak", flat_front=True), 1600, ["flat_front", "tapered"]),
        "plate_01": ("slab", dict(dims=(2.4, 1.4, 0.3), taper=0.0, crown="broken"), 1600, []),
    }},
    # cliff modules: border cliffs, vista walls, scarps (front = Blender -Y = Godot +Z)
    "cliffs": {"atlas": 2048, "lod": (0.38, 0.11), "variants": {
        "cliff_01": ("cliff", dict(dims=(12.0, 4.5, 8.5)), 11000, []),
        "cliff_02": ("cliff", dict(dims=(11.0, 4.5, 6.5)), 10000, []),
        "cliff_03": ("cliff", dict(dims=(12.0, 4.0, 9.5)), 11500, []),
        "cliff_04": ("cliff", dict(dims=(10.0, 4.5, 7.0)), 10000, []),
        "cliff_05": ("cliff", dict(dims=(9.0, 3.4, 6.0)), 9000, []),
        "cliff_06": ("cliff", dict(dims=(8.0, 4.0, 4.5)), 7500, []),
    }},
    # basalt: column clusters, a column wall (the basalt cliff), chunks (basalt boulders)
    "basalt": {"atlas": 2048, "lod": (0.5, 0.2), "variants": {
        "columns_01": ("columns", dict(radius=2.0, height=5.0), 0, ["columns"]),
        "columns_02": ("columns", dict(radius=2.4, height=4.0), 0, ["columns"]),
        "columns_03": ("columns", dict(radius=1.6, height=5.5), 0, ["columns"]),
        "colwall_01": ("columns", dict(radius=0.0, height=6.5, wall=(10.0, 3.0)), 0, ["wall"]),
        "chunk_01": ("chunk", dict(dims=(0.9, 0.8, 0.8)), 1400, []),
        "chunk_02": ("chunk", dict(dims=(1.5, 1.3, 0.85)), 1800, []),
        "chunk_03": ("chunk", dict(dims=(1.6, 1.2, 0.5)), 1600, []),
        "chunk_04": ("chunk", dict(dims=(2.4, 2.0, 1.6)), 2600, []),
    }},
    # cairns (wayside, scatter props)
    "cairns": {"atlas": 1024, "lod": (0.45, 0.15), "variants": {
        "cairn_01": ("cairn", dict(dims=(0.95, 0.9, 1.25)), 1500, []),
        "cairn_02": ("cairn", dict(dims=(1.0, 0.9, 1.05)), 1500, []),
        "cairn_03": ("cairn", dict(dims=(0.8, 0.75, 1.4)), 1500, []),
    }},
}
