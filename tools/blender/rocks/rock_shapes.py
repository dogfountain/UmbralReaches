"""Rock shapes for the Realm's rock library (docs/world_aaa/rocks_blender.md). Pure bmesh/bpy, deterministic per seed.

Every variant is built as a BASE (the blocked-out form: masses, fracture planes, strata, joints) remeshed to an even
voxel mesh, plus a live modifier stack that sculpts the HIGH (softened edges, erosion, crack network, pits, grain).
The stack stays live in art/blender/rocks/<family>.blend so an artist can open a variant and push it further; the bake
stage evaluates it. Blender is Z up, 1 BU = 1 m, ground at z = 0 (the part below is the buried skirt), centred in x/y.
A front (cliffs, flat-fronted slabs) looks along Blender -Y, which is Godot +Z.
"""
import bpy
import bmesh
import math
import random
import numpy as np
from mathutils import Vector, Matrix, noise

NB = "PERLIN_ORIGINAL"


def fbm(p, octaves=3, seed=Vector((0, 0, 0))):
    a, f, s, n = 1.0, 1.0, 0.0, 0.0
    for _ in range(octaves):
        s += a * noise.noise((Vector(p) + seed) * f, noise_basis=NB)
        n += a
        a *= 0.5
        f *= 2.07
    return s / n


def rdir(rng, min_z=-1.0, max_z=1.0):
    for _ in range(64):
        d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if 0.05 < d.length_squared <= 1.0:
            d.normalize()
            if min_z <= d.z <= max_z:
                return d
    return Vector((1, 0, 0.3)).normalized()


# --- base forms (bmesh) --------------------------------------------------------------------------------------------

def superblob(dims, q, sub=5):
    """Icosphere mapped onto a superquadric (q 2 = ellipsoid, large = box) of full extents `dims`, centred."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    h = Vector(dims) * 0.5
    for v in bm.verts:
        d = v.co.normalized()
        r = (abs(d.x) ** q + abs(d.y) ** q + abs(d.z) ** q) ** (-1.0 / q)
        v.co = Vector((d.x * r * h.x, d.y * r * h.y, d.z * r * h.z))
    return bm


def boxgrid(dims, step):
    """A closed box of full extents `dims` gridded at about `step` metres (for slabs and strata layers)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    cuts = max(int(max(dims) / step), 2)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        v.co = Vector((v.co.x * dims[0], v.co.y * dims[1], v.co.z * dims[2]))
    return bm


def project_cut(bm, n, frac, origin=Vector((0, 0, 0))):
    """Flatten every vertex beyond a plane (normal n, at `frac` of the support distance along n): a fracture facet."""
    n = Vector(n).normalized()
    sup = max((v.co - origin).dot(n) for v in bm.verts)
    d = sup * frac
    for v in bm.verts:
        s = (v.co - origin).dot(n) - d
        if s > 0.0:
            v.co -= n * s


def lumps(bm, amp, freq, seed, octaves=3):
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * fbm(v.co * freq, octaves, seed) * amp


def taper_lean(bm, h, taper, lean):
    zs = [v.co.z for v in bm.verts]
    z0, z1 = min(zs), max(zs)
    for v in bm.verts:
        t = (v.co.z - z0) / max(z1 - z0, 1e-4)
        k = 1.0 - taper * t
        v.co.x = v.co.x * k + lean.x * t * h
        v.co.y = v.co.y * k + lean.y * t * h


def seat(bm, sink):
    """Centre in x/y, bottom at -sink (the buried skirt), flatten the underside."""
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    zs = [v.co.z for v in bm.verts]
    c = Vector(((min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, min(zs)))
    for v in bm.verts:
        v.co -= c
        v.co.z -= sink
    floor = -sink * 0.55
    for v in bm.verts:
        if v.co.z < floor:
            v.co.z = floor + (v.co.z - floor) * 0.2


def to_object(name, bm, coll):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    return ob


def apply_mod(ob, mod):
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def remesh(ob, voxel):
    m = ob.modifiers.new("Remesh", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    m.use_smooth_shade = True
    apply_mod(ob, m)


def vpass(ob, fn):
    """Run fn(co (n,3), normals (n,3)) -> new co (n,3) over all the mesh's vertices at once (numpy; after a remesh)."""
    me = ob.data
    me.update()
    n = len(me.vertices)
    co = np.empty(n * 3, np.float64)
    me.vertices.foreach_get("co", co)
    nr = np.empty(n * 3, np.float64)
    me.vertex_normals.foreach_get("vector", nr)
    out = fn(co.reshape(n, 3), nr.reshape(n, 3))
    me.vertices.foreach_set("co", np.ascontiguousarray(out, np.float64).ravel())
    me.update()
    return n


def _hash01(ix, iy, iz, s):
    h = (ix * 374761393 + iy * 668265263 + iz * 1440662683 + s * 2246822519) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF).astype(np.float64) / 65535.0


def vnoise(P, s=0):
    """Value noise over points P (n,3), about [-1, 1], vectorised."""
    i = np.floor(P).astype(np.int64)
    f = P - i
    u = f * f * (3.0 - 2.0 * f)
    acc = np.zeros(len(P))
    for dx in (0, 1):
        wx = u[:, 0] if dx else 1.0 - u[:, 0]
        for dy in (0, 1):
            wy = u[:, 1] if dy else 1.0 - u[:, 1]
            for dz in (0, 1):
                wz = u[:, 2] if dz else 1.0 - u[:, 2]
                acc += wx * wy * wz * _hash01(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, s)
    return acc * 2.0 - 1.0


def fbm_np(P, octaves, seed):
    """Fractal value noise in about [-0.5, 0.5] (the scale of fbm() above)."""
    off = np.array([seed.x, seed.y, seed.z]) if hasattr(seed, "x") else np.asarray(seed, np.float64)
    a, f, tot, nrm = 1.0, 1.0, 0.0, 0.0
    for o in range(octaves):
        tot = tot + a * vnoise((P + off) * f, o)
        nrm += a
        a *= 0.5
        f *= 2.07
    return tot / nrm * 0.5


def smooth_np(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# --- the high: a live sculpt stack ------------------------------------------------------------------------------

def _tex(name, kind, **kw):
    t = bpy.data.textures.get(name) or bpy.data.textures.new(name, kind)
    for k, v in kw.items():
        setattr(t, k, v)
    return t


def _coords_empty(name, coll, scale=(1, 1, 1), rot=(0, 0, 0), loc=(0, 0, 0)):
    e = bpy.data.objects.get(name)
    if e is None:
        e = bpy.data.objects.new(name, None)
        coll.objects.link(e)
    e.scale = scale
    e.rotation_euler = rot
    e.location = loc
    e.hide_render = True
    e.hide_viewport = True
    return e


def displace(ob, name, tex, strength, mid=0.5, coords=None, vgroup=""):
    m = ob.modifiers.new(name, "DISPLACE")
    m.texture = tex
    m.strength = strength
    m.mid_level = mid
    m.direction = "NORMAL"
    if coords is not None:
        m.texture_coords = "OBJECT"
        m.texture_coords_object = coords
    else:
        m.texture_coords = "LOCAL"
    if vgroup:
        m.vertex_group = vgroup
    return m


def sculpt_stack(ob, key, size, coll, rng, kind="granite", front_group=""):
    """The high's modifiers. `size` sets the scale of the features (the variant's smallest extent, roughly)."""
    s = size
    sm = ob.modifiers.new("Soften", "SMOOTH")          # voxel facets -> worn, slightly rounded arrises
    sm.factor = 0.5
    sm.iterations = 2 if kind != "basalt" else 1
    sub = ob.modifiers.new("Detail", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    sub.subdivision_type = "SIMPLE"
    sub.show_viewport = False        # render (bake) only: the build decimates the game mesh from the cheaper evaluation
    off = Vector((rng.uniform(-50, 50), rng.uniform(-50, 50), rng.uniform(-50, 50)))
    ce = _coords_empty("CO_" + key, coll, scale=(s, s, s), loc=off)   # features scale with the rock
    # weathering: broad erosion of the faces
    t1 = _tex("RT_erode_" + kind, "CLOUDS", noise_scale=0.55, noise_depth=3, noise_basis="BLENDER_ORIGINAL")
    displace(ob, "Erode", t1, 0.03 * s, coords=ce, vgroup=front_group)
    # a crack network: Voronoi F2-F1 (zero on the cell walls) pushed in
    t2 = _tex("RT_crack_" + kind, "VORONOI", noise_scale=0.42 if kind != "basalt" else 0.3, distance_metric="DISTANCE",
              weight_1=-1.0, weight_2=1.0, weight_3=0.0, weight_4=0.0, noise_intensity=1.0, color_mode="INTENSITY")
    m = displace(ob, "Cracks", t2, 0.03 * s, mid=0.15, coords=ce, vgroup=front_group)
    m.strength = 0.04 * s
    # pits and spalls: F1 cells, shallow
    t3 = _tex("RT_pits_" + kind, "VORONOI", noise_scale=0.09, distance_metric="DISTANCE", weight_1=1.0, weight_2=0.0,
              weight_3=0.0, weight_4=0.0, noise_intensity=1.0, color_mode="INTENSITY")
    displace(ob, "Pits", t3, 0.006 * s, mid=0.6, coords=ce, vgroup=front_group)
    # grain
    t4 = _tex("RT_grain_" + kind, "STUCCI", noise_scale=0.035, turbulence=4.0, stucci_type="PLASTIC",
              noise_basis="BLENDER_ORIGINAL")
    displace(ob, "Grain", t4, 0.004 * s, coords=ce)
    return ob


# --- strata and joints (python passes over the remeshed base) ----------------------------------------------------

def strata(ob, axis, spacing, depth, seed, centre=Vector((0, 0, 0))):
    """Bedding ledges: each bed recedes gently towards its top, then steps out over a broad lip; every bed its own depth
    (some none), and the ledge comes and goes along its length. Pushed along the normal (a horizontal push folded the
    surface into beads); the caller remeshes after, so no fold survives."""
    ax = np.array(Vector(axis).normalized())

    def fn(co, nrm):
        t = co @ ax / spacing + fbm_np(co * 0.6, 2, seed) * 0.6
        b = np.floor(t)
        f = t - b
        bed = np.mod(np.sin(b * 12.9898 + seed.x) * 43758.5453, 1.0)       # this bed's own depth, 0..1
        bed = np.where(bed < 0.3, 0.0, bed)
        along = 0.5 + 0.5 * fbm_np(co * 1.1 + b[:, None] * np.array([1.0, 0.0, 0.0]), 2, seed)
        sh = smooth_np(0.0, 0.65, f) - smooth_np(0.65, 1.0, f)
        side = 1.0 - np.abs(nrm[:, 2])
        k = sh * depth * side * bed * smooth_np(0.25, 0.6, along)
        return co - nrm * k[:, None]
    vpass(ob, fn)


def smooth(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def joints(ob, xs, width, depth, seed, front_only=True):
    """Vertical joint clefts at x = xs (wavering), cut into the front faces (normal facing -Y)."""
    def fn(co, nrm):
        best = np.full(len(co), 1e9)
        zz = np.zeros((len(co), 3))
        zz[:, 2] = co[:, 2] * 0.35
        for x0 in xs:
            xw = x0 + fbm_np(zz, 2, seed + Vector((x0, 0, 0))) * 0.9
            best = np.minimum(best, np.abs(co[:, 0] - xw))
        k = 1.0 - smooth_np(0.0, width, best)
        if front_only:
            k = np.where(nrm[:, 1] > -0.2, 0.0, k)
        return co - nrm * (k * k * depth)[:, None]
    vpass(ob, fn)


# --- generators: each returns the base object (remeshed, passes done, stack added) --------------------------------

def gen_boulder(name, coll, seed, dims, style="round", res=70):
    """Granite-type boulder. style: round (glacial, few big facets), block (fractured, many facets, strata),
    slab (tabular, flat bedding top), split (broken through, the halves wedged apart), tall (an upright fang)."""
    rng = random.Random(seed)
    sd = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
    dx, dy, dz = dims
    mn = min(dims)
    sink = dz * 0.18
    q = {"round": 2.1, "block": 3.2, "slab": 3.6, "split": 2.6, "tall": 2.4}[style]
    bm = superblob((dx, dy, dz + sink), q, sub=5)
    taper_lean(bm, dz, rng.uniform(0.15, 0.38), Vector((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12))))
    lumps(bm, 0.09 * mn, 1.6 / max(dims), sd, 3)
    ncut = {"round": (6, 8), "block": (10, 14), "slab": (7, 9), "split": (7, 9), "tall": (8, 11)}[style]
    lo_f = {"round": 0.74, "block": 0.62, "slab": 0.66, "split": 0.68, "tall": 0.64}[style]
    for _ in range(rng.randint(*ncut)):
        n = rdir(rng, -0.25, 0.8)
        project_cut(bm, n, rng.uniform(lo_f, 0.9))
    if style in ("slab", "block"):
        project_cut(bm, Vector((rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 1.0)), rng.uniform(0.86, 0.94))
    for _ in range(rng.randint(5, 9)):                        # chips on the edges the big cuts left
        project_cut(bm, rdir(rng, -0.1, 1.0), rng.uniform(0.89, 0.96))
    if style == "split":
        # frost-split: the stone broken through its middle, the halves wedged apart at the top and leaning out
        a = rng.uniform(0, math.pi)
        nx = Vector((math.cos(a), math.sin(a), rng.uniform(-0.15, 0.15))).normalized()
        other = bm.copy()
        project_cut(bm, nx, 0.0)
        project_cut(other, -nx, 0.0)
        gap = 0.05 * mn
        zb = min(v.co.z for v in bm.verts)
        for half, sgn in ((bm, -1.0), (other, 1.0)):
            ax = nx.cross(Vector((0, 0, 1))).normalized()
            rot = Matrix.Rotation(sgn * -rng.uniform(0.05, 0.1), 4, ax)
            for v in half.verts:
                v.co = Vector((0, 0, zb)) + (rot @ (v.co - Vector((0, 0, zb)))) + nx * sgn * gap
        me = bpy.data.meshes.new("tmp")
        other.to_mesh(me)
        other.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    seat(bm, sink)
    ob = to_object(name, bm, coll)
    remesh(ob, max(mn / res, max(dims) / 110, 0.006))     # flat boulders: the voxel follows the longest side too
    if style in ("block", "slab", "split"):
        ax = Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 1.0))
        strata(ob, ax, max(dz * rng.uniform(0.2, 0.34), 0.14), mn * 0.035, sd)
    if style in ("block", "slab", "split"):
        remesh(ob, max(mn / res, max(dims) / 110, 0.006))     # resolve any fold the passes made
    sculpt_stack(ob, name, mn, coll, rng)
    return ob


def gen_stone(name, coll, seed, dims, style="round"):
    """Small scatter stone / rubble: fewer, bolder facets; the same stack, finer."""
    rng = random.Random(seed)
    sd = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
    dx, dy, dz = dims
    mn = min(dims)
    sink = dz * 0.3
    q = {"round": 2.2, "angular": 3.0, "flat": 3.0, "wedge": 2.6}[style]
    bm = superblob((dx, dy, dz + sink), q, sub=4)
    lumps(bm, 0.08 * mn, 2.0 / max(dims), sd, 2)
    ncut = {"round": (4, 6), "angular": (8, 11), "flat": (5, 7), "wedge": (6, 8)}[style]
    lo_f = {"round": 0.74, "angular": 0.62, "flat": 0.66, "wedge": 0.64}[style]
    for _ in range(rng.randint(*ncut)):
        project_cut(bm, rdir(rng, -0.3, 0.9), rng.uniform(lo_f, 0.9))
    for _ in range(rng.randint(3, 5)):
        project_cut(bm, rdir(rng, -0.1, 1.0), rng.uniform(0.9, 0.96))
    if style == "wedge":
        project_cut(bm, Vector((rng.uniform(0.5, 1.0), 0.0, 0.8)), 0.55)
    seat(bm, sink)
    ob = to_object(name, bm, coll)
    remesh(ob, max(mn / 55, 0.004))
    sculpt_stack(ob, name, mn, coll, rng)
    return ob


def gen_slab(name, coll, seed, dims, taper=0.25, flat_front=False, crown="broken", tenon=False, lintel=False):
    """Dressed / standing stone: tapered, chamfered, chipped, vertical weathering runnels, broken or rounded crown.
    flat_front: the -Y face stays a clean plane (for inscriptions). tenon: a knob on the crown (trilithon upright).
    lintel: a long horizontal block (x the length) with a sagging belly and broken ends."""
    rng = random.Random(seed)
    sd = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
    dx, dy, dz = dims
    mn = min(dims)
    sink = dz * (0.1 if not lintel else 0.05)
    bm = boxgrid((dx, dy, dz + sink), max(mn / 6, 0.04))
    # round the box a little (superquadric pull towards a pillow)
    h = Vector((dx, dy, dz + sink)) * 0.5
    for v in bm.verts:
        p = Vector((v.co.x / h.x, v.co.y / h.y, v.co.z / h.z))
        r = (abs(p.x) ** 6 + abs(p.y) ** 6 + abs(p.z) ** 6) ** (1 / 6)
        p = p / max(r, 1e-4)
        v.co = Vector((p.x * h.x, p.y * h.y, p.z * h.z))
    if lintel:
        for v in bm.verts:
            t = v.co.x / h.x
            v.co.z -= (1.0 - t * t) * 0.05 * dz                    # a slight sag
    else:
        for v in bm.verts:
            t = (v.co.z + h.z) / (2 * h.z)
            k = t ** 1.4
            v.co.x *= 1.0 - taper * k
            v.co.y *= 1.0 - taper * 0.45 * k
            v.co.x += rng.uniform(-1, 1) * 0.0 + 0.03 * t * dz * (seed % 3 - 1) * 0.3
    lumps(bm, 0.12 * mn, 0.8 / max(dims), sd, 3)              # broad swells: no two faces flat or parallel
    lumps(bm, 0.04 * mn, 2.6 / max(dims), sd + Vector((7, 3, 1)), 2)
    if not lintel:
        tw = rng.uniform(-0.12, 0.12)                          # a slight twist up the stone
        for v in bm.verts:
            t = (v.co.z + h.z) / (2 * h.z)
            v.co = Matrix.Rotation(tw * t, 3, "Z") @ v.co
    # crown
    if not lintel:
        if crown == "broken":
            for _ in range(rng.randint(2, 3)):
                project_cut(bm, Vector((rng.uniform(-0.9, 0.9), rng.uniform(-0.4, 0.4), 1.0)), rng.uniform(0.84, 0.95))
        elif crown == "round":
            for v in bm.verts:
                t = max(v.co.z - (h.z - dx * 0.5), 0.0)
                if t > 0:
                    x = v.co.x / (dx * 0.5)
                    v.co.z -= t * (abs(x) ** 2) * 0.9
        elif crown == "peak":
            project_cut(bm, Vector((0.9, 0.0, 1.0)), 0.9)
            project_cut(bm, Vector((-0.9, 0.0, 1.0)), 0.9)
    else:
        for sx in (-1, 1):                                       # broken, spalled ends
            project_cut(bm, Vector((sx, rng.uniform(-0.4, 0.4), rng.uniform(-0.3, 0.5))), rng.uniform(0.9, 0.97))
    # chamfered long edges, chips
    for sx in (-1, 1):
        for sy in (-1, 1):
            if rng.random() < 0.8:
                project_cut(bm, Vector((sx * (0.3 if lintel else 1.0), sy * dx / max(dy, 0.05) * 0.6, rng.uniform(-0.15, 0.25))),
                            rng.uniform(0.88, 0.95))
    for _ in range(rng.randint(3, 6)):
        project_cut(bm, rdir(rng, -0.1, 1.0), rng.uniform(0.9, 0.965))
    if flat_front:
        project_cut(bm, Vector((0, -1, 0)), 0.97)
    seat(bm, sink)
    ob = to_object(name, bm, coll)
    if tenon:
        tb = superblob((dx * 0.32, dy * 0.42, dz * 0.07), 3.0, sub=3)
        top = max(v.co.z for v in ob.data.vertices)
        for v in tb.verts:
            v.co.z += top - dz * 0.01
        tm = bpy.data.meshes.new(name + "_tenon")
        tb.to_mesh(tm)
        tb.free()
        bm2 = bmesh.new()
        bm2.from_mesh(ob.data)
        bm2.from_mesh(tm)
        bm2.to_mesh(ob.data)
        bm2.free()
        bpy.data.meshes.remove(tm)
    remesh(ob, max(mn / 45, 0.006))
    # vertical weathering: runnels down the sides (stretched noise), not on a flat front
    def runnels(co, nrm):
        side = 1.0 - np.abs(nrm[:, 2])
        w = fbm_np(co * np.array([7.0, 7.0, 0.5]) / max(dx, 0.3), 2, sd) * 0.045 * side
        w = w + fbm_np(co * 1.4 / max(mn, 0.2), 2, sd) * 0.03
        if flat_front:
            w = np.where(nrm[:, 1] < -0.7, 0.0, w)
        return co + nrm * (w * mn)[:, None]
    if not lintel:
        vpass(ob, runnels)
    vg = "Rough" if flat_front else ""
    if lintel or rng.random() < 0.5:
        strata(ob, Vector((0, rng.uniform(-0.1, 0.1), 1.0)) if lintel else Vector((1.0, 0.0, rng.uniform(-0.2, 0.2))),
               max(mn * 0.35, 0.12), mn * 0.03, sd)
    remesh(ob, max(mn / 45, 0.006))                         # resolve any fold the passes made
    if flat_front:
        g = ob.vertex_groups.new(name="Rough")
        g.add([v.index for v in ob.data.vertices if v.normal.y > -0.7], 1.0, "REPLACE")
        g.add([v.index for v in ob.data.vertices if v.normal.y <= -0.7], 0.12, "REPLACE")
    sculpt_stack(ob, name, mn, coll, rng, front_group=vg)
    return ob


def gen_cliff(name, coll, seed, dims, kind="granite"):
    """A stratified cliff module: stacked beds, each its own thickness, outline and inset (hard beds proud, soft beds
    weathered back), vertical joints splitting some beds, the stack dipping a few degrees, ragged receding ends so
    neighbouring modules overlap without a seam. Front = -Y. dims: width, depth, height above ground."""
    rng = random.Random(seed)
    sd = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
    W, D, H = dims
    sink = max(H * 0.1, 0.4)
    total = H + sink
    nl = max(min(round(total / rng.uniform(0.9, 1.4)), 9), 3)
    hs = [rng.uniform(0.35, 1.6) for _ in range(nl)]
    ssum = sum(hs)
    dip = Matrix.Rotation(rng.uniform(-0.05, 0.03), 4, "X") @ Matrix.Rotation(rng.uniform(-0.08, 0.08), 4, "Y")
    bm = bmesh.new()
    z = -sink
    for i in range(nl):
        h = hs[i] / ssum * total
        tf = i / max(nl - 1, 1)
        w = W * rng.uniform(0.86, 1.0) * (1.0 - tf * 0.14)
        # hard beds stand proud, soft beds weather back; the face steps back as it rises (a cliff, not a wall)
        inset = (rng.uniform(0.0, 0.06) if i % 2 == 0 else rng.uniform(0.08, 0.18)) * D + tf * rng.uniform(0.2, 0.32) * D
        d = D * rng.uniform(0.75, 0.95) - inset * 0.3
        yc = -D * 0.5 + inset + d * 0.5
        xs = rng.uniform(-0.06, 0.06) * W
        nb = 1 if rng.random() < 0.75 else 2              # a bed runs whole; the joint pass cuts the vertical cracks
        cuts = [0.0] + sorted(min(max((k + 1) / nb + rng.uniform(-0.12, 0.12), 0.15), 0.85) for k in range(nb - 1)) + [1.0]
        for k in range(nb):
            x0 = -w * 0.5 + w * cuts[k]
            x1 = -w * 0.5 + w * cuts[k + 1]
            bw = x1 - x0 + 0.06
            blk = bmesh.new()
            bd = (bw, d + rng.uniform(-0.05, 0.05) * D, h + 0.08)
            src = boxgrid(bd, max(min(bd) / 5, 0.12))
            # rounded, lumpy block with broken arrises
            hh = Vector(bd) * 0.5
            for v in src.verts:
                p = Vector((v.co.x / hh.x, v.co.y / hh.y, v.co.z / hh.z))
                r = (abs(p.x) ** 8 + abs(p.y) ** 8 + abs(p.z) ** 8) ** (1 / 8)
                p = p / max(r, 1e-4)
                v.co = Vector((p.x * hh.x, p.y * hh.y, p.z * hh.z))
            lumps(src, min(bd) * 0.08, 0.7, sd + Vector((i * 3.1, k * 1.7, 0)), 3)
            # the bed's front edge bulges and recedes along its length; its bedding planes wave
            bsd = sd + Vector((i * 5.3, k * 2.9, 1.0))
            for v in src.verts:
                fx = Vector((v.co.x * 0.22, i * 3.7, 0.0))
                if v.co.y < 0.0:
                    v.co.y += fbm(fx, 3, bsd) * 0.55 * bd[1] * (-v.co.y / hh.y)
                v.co.z += fbm(Vector((v.co.x * 0.35, v.co.y * 0.35, i * 1.3)), 2, bsd) * 0.25 * bd[2]
            for _ in range(rng.randint(3, 6)):
                n = Vector((rng.uniform(-1, 1), rng.uniform(-1.0, 0.2), rng.uniform(-0.5, 0.7))).normalized()
                project_cut(src, n, rng.uniform(0.8, 0.95))
            yaw = rng.uniform(-0.04, 0.04)
            tilt = rng.uniform(-0.02, 0.02)
            xf = dip @ Matrix.Translation(Vector((xs + (x0 + x1) * 0.5, yc + rng.uniform(-0.05, 0.05) * D, z + h * 0.5))) \
                @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
            for v in src.verts:
                v.co = xf @ v.co
            me = bpy.data.meshes.new("tmp")
            src.to_mesh(me)
            src.free()
            bm.from_mesh(me)
            bpy.data.meshes.remove(me)
            blk.free()
        z += h
    # ragged, receding ends
    for sx in (-1, 1):
        for _ in range(2):
            project_cut(bm, Vector((sx, rng.uniform(-0.6, 0.2), rng.uniform(-0.4, 0.6))), rng.uniform(0.86, 0.96))
    xs_ = [v.co.x for v in bm.verts]
    ys_ = [v.co.y for v in bm.verts]
    c = Vector(((min(xs_) + max(xs_)) * 0.5, (min(ys_) + max(ys_)) * 0.5, 0.0))
    for v in bm.verts:
        v.co -= c
    ob = to_object(name, bm, coll)
    remesh(ob, max(min(H, D) / 70, 0.05))
    js = [rng.uniform(-0.42, 0.42) * W for _ in range(rng.randint(2, 4))]
    joints(ob, js, 0.3, 0.2, sd)
    remesh(ob, max(min(H, D) / 70, 0.05))                    # resolve any fold the joints made
    sculpt_stack(ob, name, min(H, D) * 0.9, coll, rng, kind=kind)
    return ob


def _hex_column(bm, rng, foot, r, h, rot, chamfer=0.05):
    """One irregular hex column (closed prism: buried foot, 0-2 joint notches, tilted chamfered top)."""
    radj = [rng.uniform(0.9, 1.1) for _ in range(6)]
    lean = Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 1.0)).normalized()
    top_n = Vector((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 1.0)).normalized()
    rings = [(-0.6, 1.0)]
    if h > 1.2:
        js = sorted(rng.uniform(0.25, 0.85) * h for _ in range(rng.randint(0, 2)))
        for jy in js:
            rings += [(jy - 0.04, 1.0), (jy, 0.92), (jy + 0.04, 1.0)]
    pts = []
    for zz, sc in rings:
        ring = []
        for k in range(6):
            a = rot + math.tau * k / 6
            o = Vector((math.cos(a), math.sin(a), 0)) * r * radj[k] * sc
            ring.append(bm.verts.new(foot + o + lean * zz))
        pts.append(ring)
    top_c = foot + lean * h
    edge, cham = [], []
    bev = min(chamfer, r * 0.18)
    for k in range(6):
        a = rot + math.tau * k / 6
        o = Vector((math.cos(a), math.sin(a), 0)) * r * radj[k]
        pxy = foot + o
        dz = -(top_n.x * (pxy.x - top_c.x) + top_n.y * (pxy.y - top_c.y)) / top_n.z
        edge.append(bm.verts.new(pxy + lean * (h + dz - bev)))
        cham.append(bm.verts.new(top_c + o * (1.0 - bev / r * 1.4) + Vector((0, 0, dz * (1.0 - bev / r)))))
    pts.append(edge)
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        for k in range(6):
            k1 = (k + 1) % 6
            bm.faces.new((a[k], a[k1], b[k1], b[k]))
    for k in range(6):
        k1 = (k + 1) % 6
        bm.faces.new((edge[k], edge[k1], cham[k1], cham[k]))
    bm.faces.new(cham)
    bm.faces.new(list(reversed(pts[0])))


def gen_columns(name, coll, seed, radius, height, wall=None):
    """Basalt hex column cluster (wall=(W, D): two staggered rows stepping down at the ends instead).
    Returns (low_object, high_object): the prisms ARE the game mesh's form; the high is them bevelled, fused and crumbled."""
    rng = random.Random(seed)
    bm = bmesh.new()
    if wall is None:
        r = min(max(radius * 0.14, 0.26), 0.48)
        step = r * 1.74
        rings = int(radius / step) + 1
        for qi in range(-rings, rings + 1):
            for ri in range(-rings, rings + 1):
                x = step * (qi + ri * 0.5)
                y = step * ri * 0.866
                d = math.hypot(x, y)
                if d > radius - r * 0.4:
                    continue
                k = d / radius
                h = height * min(max((1.0 - k * k * 0.75) * rng.uniform(0.62, 1.0), 0.12), 1.0)
                if rng.random() < 0.12:
                    h *= rng.uniform(0.25, 0.5)
                _hex_column(bm, rng, Vector((x, y, 0)), r * rng.uniform(0.92, 1.06), h, rng.uniform(-0.2, 0.2))
    else:
        W, D = wall
        r = min(max(D * 0.22, 0.28), 0.5)
        step = r * 1.72
        n = max(int(W / step), 1)
        for row in range(2):
            for i in range(n):
                x = -W * 0.5 + (i + 0.5 + 0.5 * row) * step
                if x > W * 0.5:
                    continue
                edge = 1.0 - (abs(x) / (W * 0.5)) ** 3
                h = height * min(max(edge * rng.uniform(0.78, 1.0) - row * 0.08, 0.25), 1.0)
                y = -D * 0.5 + r + row * step * 0.86
                _hex_column(bm, rng, Vector((x, y, 0)), r * rng.uniform(0.9, 1.08), h, rng.uniform(-0.2, 0.2))
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    low = to_object(name + "_prisms", bm, coll)
    hi = low.copy()
    hi.data = low.data.copy()
    hi.name = name
    coll.objects.link(hi)
    bv = hi.modifiers.new("Bevel", "BEVEL")
    bv.width = 0.03
    bv.segments = 2
    bv.limit_method = "ANGLE"
    apply_mod(hi, bv)
    remesh(hi, 0.03)
    sculpt_stack(hi, name, 0.55, coll, rng, kind="basalt")
    return low, hi


def gen_basalt_chunk(name, coll, seed, dims):
    """A broken basalt column segment / blocky chunk: hexagonal flanks, fractured ends."""
    rng = random.Random(seed)
    dx, dy, dz = dims
    bm = superblob((dx, dy, dz * 1.2), 6.0, sub=5)
    rot = rng.uniform(0, math.tau)
    for k in range(6):
        a = rot + math.tau * k / 6 + rng.uniform(-0.08, 0.08)
        project_cut(bm, Vector((math.cos(a), math.sin(a), rng.uniform(-0.06, 0.06))), rng.uniform(0.7, 0.8))
    project_cut(bm, Vector((rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), 1.0)), rng.uniform(0.78, 0.9))
    for _ in range(rng.randint(3, 5)):
        project_cut(bm, rdir(rng, 0.0, 1.0), rng.uniform(0.86, 0.95))
    seat(bm, dz * 0.18)
    ob = to_object(name, bm, coll)
    remesh(ob, max(min(dims) / 60, 0.008))
    sculpt_stack(ob, name, min(dims) * 0.7, coll, rng, kind="basalt")
    return ob


def gen_cairn(name, coll, seed, dims):
    """A footing stone and three to five smaller ones stacked on it, each seated into the one below."""
    rng = random.Random(seed)
    dx, dy, dz = dims
    n = rng.randint(4, 6)
    ws = [1.0 - 0.6 * k / (n - 1) for k in range(n)]
    hs = [(1.0 - 0.45 * k / (n - 1)) * rng.uniform(0.85, 1.15) for k in range(n)]
    tot = sum(hs)
    bm = bmesh.new()
    z = -dz * 0.08
    for k in range(n):
        hk = hs[k] / tot * dz * 1.2
        wk = ws[k]
        sdk = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
        s = superblob((dx * wk, dy * wk * rng.uniform(0.8, 1.0), hk), rng.uniform(2.2, 2.8), sub=4)
        lumps(s, 0.1 * hk, 2.0 / max(dx * wk, 0.2), sdk, 2)
        for _ in range(rng.randint(3, 5)):
            project_cut(s, rdir(rng, -0.4, 0.6), rng.uniform(0.75, 0.9))
        project_cut(s, Vector((0, 0, -1)), 0.75)
        rot = Matrix.Rotation(rng.uniform(0, math.tau), 4, "Z") @ Matrix.Rotation(rng.uniform(-0.12, 0.12), 4, "X")
        off = Vector((rng.uniform(-0.06, 0.06) * dx, rng.uniform(-0.06, 0.06) * dy, z + hk * 0.5))
        for v in s.verts:
            v.co = Matrix.Translation(off) @ rot @ v.co
        me = bpy.data.meshes.new("tmp")
        s.to_mesh(me)
        s.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        z += hk * 0.8
    ob = to_object(name, bm, coll)
    remesh(ob, max(dx / 90, 0.008))
    sculpt_stack(ob, name, dz * 0.25, coll, rng)
    return ob
