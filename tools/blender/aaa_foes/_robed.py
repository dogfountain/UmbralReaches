"""What the hooded kinds' own hooks share (chanter, tollman, quiller: their specs' cut, skin and gear, see aaa_foe.py). Not a
kind. The skin a robe and a raised hood cover is left out and the rest decimated where it is seen least; a carried piece
that was shaped on the old body and its old cloth is stood clear of the new ones, or hung from a new hem."""
import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

TRUNK = ("pelvis", "Root", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r",
         "thigh_l", "thigh_r")                 # what a whole robe covers (MakeHuman's names: a spec's cut works before the rename)
FINGERS = tuple("%s_%s_%s" % (f, n, s) for f in ("thumb", "index", "middle", "ring", "pinky") for n in ("01", "02", "03") for s in "lr")
FACE = ("head", "jaw", "lid_l", "lid_r", "neck_01")
HANDS = ("hand_l", "hand_r") + FINGERS
FEET = ("foot_l", "foot_r", "ball_l", "ball_r")


def named(objs, name):
    return next(o for o in objs if o.name == name)


def one_sleeve(o):
    """A robe's two sleeves share one place in its picture, and the painter takes each texel from the last face drawn there:
    left as they come, that place is painted from both sleeves by turns (a patchwork of triangles). As triangles with the
    right sleeve's last, it is painted from one."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.faces.sort(key=lambda f: f.calc_center_median().x < -0.12)
    bm.to_mesh(o.data)
    bm.free()


def _drop(body, gone, bones):
    """The faces led by `bones` whose every vertex is `gone` are not drawn."""
    ids = {body.vertex_groups[g].index for g in bones if g in body.vertex_groups}
    top = {v.index: max(v.groups, key=lambda g: g.weight).group for v in body.data.vertices if v.groups}
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(gone(v.co) and top.get(v.index) in ids for v in f.verts)], context="FACES")
    bm.to_mesh(body.data)
    bm.free()


def bare(body, bones, z0, z1):
    """The skin a whole cloth covers (the builder's hide_under, for the trunk and upper arms too): between two heights."""
    _drop(body, lambda c: z0 < c.z < z1, bones)


def behind(body, y, z0, bones=("head", "neck_01", "jaw")):
    """The head behind a raised hood's opening (the ears, the scalp, the nape): behind y, over z0."""
    _drop(body, lambda c: c.y > y and c.z > z0, bones)


def thin(body, parts):
    """The body decimated part by part, each to its own share (the builder holds the whole head's triangles and lets the
    rest pay: under a hood only the face shows, and the fingers and feet were left a handful). `parts`: [(bone groups, the
    share of its triangles kept)], the last with None for all the rest. The spec's "body" is then 1 (the builder's own
    pass leaves it be). Inside a part the collapse goes by shape alone; the other parts are held meanwhile."""
    done, said = set(), []
    for bones, keep in parts:
        ids = {g.index for g in body.vertex_groups if (g.name in bones if bones else g.name not in done)}
        done |= set(bones or ())
        lead = [bool(v.groups) and max(v.groups, key=lambda x: x.weight).group in ids for v in body.data.vertices]
        body.data.calc_loop_triangles()
        total = len(body.data.loop_triangles)
        n = sum(1 for t in body.data.loop_triangles if sum(lead[i] for i in t.vertices) >= 2)
        g = body.vertex_groups.new(name="_dec")
        g.add([i for i, on in enumerate(lead) if on], 1.0, "REPLACE")
        g.add([i for i, on in enumerate(lead) if not on], 0.0, "REPLACE")
        m = body.modifiers.new("dec", "DECIMATE")
        m.ratio, m.vertex_group, m.vertex_group_factor = (total - n * (1.0 - keep)) / total, "_dec", 4.0
        bpy.context.view_layer.objects.active = body
        while body.modifiers[0].name != "dec":
            bpy.ops.object.modifier_move_up(modifier="dec")
        bpy.ops.object.modifier_apply(modifier="dec")
        body.vertex_groups.remove(body.vertex_groups["_dec"])
        said.append("%s %d > %d" % ((bones or ("rest",))[0], n, round(n * keep)))
    print("FOE skin by part: " + ", ".join(said))


def face(c):
    """The face's landmarks read off the skin's own texels down its middle line (no bone marks them; the jaw bone's head is
    its hinge): the nose's tip (x, y, z) and the height of the chin's underside. A spec sets its lips' line from the chin
    (a hooked nose hangs over the lip: nothing in the profile marks the mouth for every face)."""
    p, P = c["p"], c["P"]
    eye = (np.array(P["lid_l"], np.float32) + np.array(P["lid_r"], np.float32)) * 0.5
    q = p[(np.abs(p[:, 0]) < 0.005) & (p[:, 2] > eye[2] - 0.17) & (p[:, 2] < eye[2] - 0.01) & (p[:, 1] < eye[1] + 0.05)]
    step = 0.002
    zs = eye[2] - 0.17 + step * np.arange(80)
    front = np.full(80, np.inf, np.float32)
    np.minimum.at(front, np.clip(((q[:, 2] - zs[0]) / step).astype(int), 0, 79), q[:, 1])       # the profile: the frontmost y at each height
    ok = np.isfinite(front)
    front = np.interp(zs, zs[ok], front[ok])
    it = int(np.argmin(np.where(zs > eye[2] - 0.085, front, np.inf)))
    low = zs < zs[it] - 0.03
    chin = float(zs[np.nonzero(low & (front < float(np.min(front[low])) + 0.018))[0][0]])       # the lowest height still on the chin
    return {"tip": np.array((0.0, front[it], zs[it]), np.float32), "chin": chin}


def tree(objs, above=None):
    """One tree over the surfaces of several meshes at rest. `above`: {a mesh's name: a height}, only its faces wholly over
    that height count (a torn cloth's solid part)."""
    verts, polys = [], []
    for o in objs:
        n, z0 = len(verts), (above or {}).get(o.name, -1.0)
        verts += [v.co.copy() for v in o.data.vertices]
        polys += [[n + i for i in p.vertices] for p in o.data.polygons if all(o.data.vertices[i].co.z > z0 for i in p.vertices)]
    return BVHTree.FromPolygons(verts, polys)


def lift(o, bvh, margin=0.004, reach=0.02, far=0.06, rigid=False, hug=False):
    """A piece that hugged the old body stands clear of this one: each vertex moves out along the surface under it by what
    the deepest vertex near it lacks (so a strap keeps its thickness). Vertices further than `far` under a surface are
    behind it (a quiver's far side), not sunk in it. `rigid`: the whole piece moves as one (a plate keeps its shape).
    `hug`: what stands off this thinner body is drawn in to it as well (a strap lies on the chest, it does not float)."""
    vs = o.data.vertices
    near = [bvh.find_nearest(v.co) for v in vs]
    need = []
    for v, (loc, nrm, _i, _dist) in zip(vs, near):
        d = (v.co - loc).dot(nrm) if loc is not None else margin
        need.append(margin - d if -far < d < (far if hug else margin) else 0.0)
    if rigid:
        deep = max(range(len(vs)), key=lambda i: need[i])
        if need[deep] > 0.0:
            move = near[deep][1] * need[deep]
            for v in vs:
                v.co += move
        return
    kd = KDTree(len(vs))
    for v in vs:
        kd.insert(v.co, v.index)
    kd.balance()
    push = [max(need[i] for _c, i, _d in kd.find_range(v.co, reach)) for v in vs]
    for v, (loc, nrm, _i, _d), by in zip(vs, near, push):
        if by != 0.0 and loc is not None:
            v.co += nrm * by


def islands(o):
    """The loose parts of a mesh, as lists of vertex indices."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    seen, out = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        part, stack = [], [v]
        seen.add(v.index)
        while stack:
            a = stack.pop()
            part.append(a.index)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b.index not in seen:
                    seen.add(b.index)
                    stack.append(b)
        out.append(part)
    bm.free()
    return out


def hang(o, cloth, z0, front_y, out=0.004):
    """Each loose part of `o` (a small bell on its thread) hangs from the hem of the cloth's flap over it (a cape: the
    largest loose part of the cloth that lies wholly above z0; its hem is a fold, not a free edge), in front of `front_y`,
    and is weighted as the hem is there: it swings with the cloth it is sewn to."""
    flap = max((q for q in islands(cloth) if min(cloth.data.vertices[i].co.z for i in q) > z0), key=len)
    hem = [cloth.data.vertices[i] for i in flap if cloth.data.vertices[i].co.y < front_y]
    names = {g.index: g.name for g in cloth.vertex_groups}
    for part in islands(o):
        top = max((o.data.vertices[i].co for i in part), key=lambda c: c.z).copy()
        x = sum(o.data.vertices[i].co.x for i in part) / len(part)
        at = min((v for v in hem if abs(v.co.x - x) < 0.025), key=lambda v: v.co.z)
        move = Vector((x, at.co.y - out, at.co.z + 0.003)) - Vector((x, top.y, top.z))
        for g in o.vertex_groups:
            g.remove(part)
        for i in part:
            o.data.vertices[i].co += move
        for g in at.groups:
            (o.vertex_groups.get(names[g.group]) or o.vertex_groups.new(name=names[g.group])).add(part, g.weight, "REPLACE")


def repaint(o, name, colour, grain=0.7, wear=0.9, rough=0.58, seed=3.0, size=256):
    """A carried piece whose picture did not survive (a strap with one scrap of the old atlas a face: it glittered at any
    distance; a bone plate blotched like a map) is welded, unwrapped as a few bands and painted with the builder's own
    tools: `colour` broken by a fine `grain`, and by `wear` (scuffed pale where leather rubs; under 0, bone stained dark)."""
    import os
    import aaa_foe as B
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0004)
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.03)
    bpy.ops.object.mode_set(mode="OBJECT")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for e in bm.edges:                                          # smooth along a band, sharp at its square edges
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle() < 0.7
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(o.data)
    bm.free()
    pos, hit = B.posmap(o, size)
    p = pos[hit]
    fine, worn = B.fbm(p, 90.0, seed), B.smooth(0.5, 0.72, B.fbm(p, 18.0, seed + 6.0))
    alb = np.tile(np.array(colour, np.float32), (size, size, 1))
    alb[hit] = np.array(colour, np.float32) * ((1.0 - 0.5 * grain + grain * fine) * (1.0 + wear * worn))[:, None]
    high = np.full((size, size), 0.5, np.float32)
    high[hit] = fine - 0.3 * worn
    orm = np.tile(np.array((1.0, rough, 0.0), np.float32), (size, size, 1))
    orm[hit] = np.stack([0.6 + 0.4 * fine, rough + 0.25 * worn * (1.0 if wear > 0.0 else -1.0), np.zeros(len(p), np.float32)], 1)
    tmp = os.path.join(bpy.app.tempdir, "foe_" + name.lower())
    os.makedirs(tmp, exist_ok=True)
    B.material(o, name, tmp, alb, B.normal(B.blur(high), 2.0), orm, None, False, True)


def seat_flat(o, bvh, gap=0.004, drop=0.25):
    """A long flat piece carried on the back (the Husk's spade, built for a thinner back: it stood 7 cm off this one at its
    lower end) lies along it: turned about the horizontal axis across it, from its upper end, until both its ends stand the
    same height off what is under it, then drawn in to `gap`. Height: how far a vertex is behind (the back is +y) the first
    surface under it (a ray along -y from `drop` behind it; negative: sunk in it). Returns (degrees turned, metres moved
    along y: negative is toward the body)."""
    vs = o.data.vertices
    co = np.array([v.co[:] for v in vs], np.float64)
    c = co.mean(0)
    axis = np.linalg.svd(co - c, full_matrices=False)[2][0]
    axis = axis if axis[2] > 0.0 else -axis
    t = (co - c) @ axis
    low, high = t < np.percentile(t, 20), t > np.percentile(t, 80)
    pivot = co[high].mean(0)
    across = np.cross(axis, (0.0, 1.0, 0.0))
    across /= np.linalg.norm(across)

    def turned(a):
        K = np.array(((0.0, -across[2], across[1]), (across[2], 0.0, -across[0]), (-across[1], across[0], 0.0)))
        return pivot + (co - pivot) @ (np.eye(3) + np.sin(a) * K + (1.0 - np.cos(a)) * K @ K).T

    def height(p):
        out = np.empty(len(p))
        for i, q in enumerate(p):
            at = Vector((q[0], q[1] + drop, q[2]))
            h = bvh.ray_cast(at, Vector((0.0, -1.0, 0.0)), 2.0)[0]
            out[i] = 1.0 if h is None else (at - h).length - drop             # (how far behind the surface it is: clear when > 0)
        return out
    best = None
    for a in np.linspace(-0.7, 0.7, 141):
        q = turned(a)
        f = abs(float(np.percentile(height(q[low]), 10) - np.percentile(height(q[high]), 10)))
        if best is None or f < best[0]:
            best = (f, a)
    q = turned(best[1])
    dy = gap - float(height(q).min())
    for v, x in zip(vs, q):
        v.co = Vector((x[0], x[1] + dy, x[2]))
    return float(np.degrees(best[1])), dy


def band(arm, name, bvh, zs, width=0.045, thick=0.006, gap=0.001, n=48, xmax=0.22, reach=0.7):
    """Closed leather bands round the trunk at the heights `zs`, each lying on the outermost surface of `bvh` at `n` angles round
    (from straight behind; its two edges each by their own height, so it follows a taper), over whatever is carried on the
    back. Hits further out than `xmax` sideways (an arm) are looked through. One object on the arm's rig, not yet on any bone."""
    bm = bmesh.new()
    for z in zs:
        ring = []
        for dz in (-0.5 * width, 0.5 * width):
            rs = []
            for k in range(n):
                a = 2.0 * np.pi * k / n
                way = Vector((np.sin(a), np.cos(a), 0.0))
                origin, r = Vector((0.0, 0.0, z + dz)) + way * reach, None
                for _ in range(8):
                    h = bvh.ray_cast(origin, -way, reach + 0.1)
                    if h[0] is None:
                        break
                    if abs(h[0].x) <= xmax:
                        r = Vector((h[0].x, h[0].y, 0.0)).dot(way)
                        break
                    origin = h[0] - way * 0.002                          # (an arm: look through it, onward)
                rs.append(r)
            known = [r for r in rs if r is not None]
            mean = sum(known) / len(known)
            rs = [mean if r is None else r for r in rs]
            for _ in range(2):
                rs = [(rs[k - 1] + 2.0 * rs[k] + rs[(k + 1) % n]) * 0.25 for k in range(n)]
            ring.append(rs)
        rows = []
        for k in range(n):
            a = 2.0 * np.pi * k / n
            way = Vector((np.sin(a), np.cos(a), 0.0))
            zz = (z - 0.5 * width, z + 0.5 * width)
            rows.append([bm.verts.new(way * (ring[i][k] + off) + Vector((0.0, 0.0, zz[i])))
                         for i, off in ((0, gap), (1, gap), (1, gap + thick), (0, gap + thick))])
        for k in range(n):
            a, b = rows[k], rows[(k + 1) % n]
            for i in range(4):
                bm.faces.new((a[i], b[i], b[(i + 1) % 4], a[(i + 1) % 4]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.parent = arm
    o.modifiers.new("Armature", "ARMATURE").object = arm
    return o
