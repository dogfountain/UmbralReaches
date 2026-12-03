"""The wanderer's hood made whole and set on his chest, in the shipped glb (W96; Luke, 2 Dec: "close the holes in the wanderer's
hood mesh", "why is the bottom of the hood pointed and not connected directly to the chest").

    tools/blender/run_guarded.sh blender -b --factory-startup -P tools/blender/aaa/wanderer_hoodfix.py -- [--dry] [--force] [--no-collar] [--glb PATH] [--out PATH]

What the hood is (art/models/aaa/wanderer.glb, G_Hood and its _LOD1/_LOD2): four nested walls, each a sheet with its seam down
the middle left unsewn (the cloth's outer wall, its inner wall, the lining's outer and inner walls), a neck ring, two trim
bands and 80 loose quads round the opening's rims. Each cut (K.game's, then the 4.5x) moved the two sides of every seam apart
and the walls' facets through one another: sky showed through the crown (a slit and a 5 x 12 cm hole at the pole), and the
lining's outer wall (teal in the atlas) stood out through the outer wall at the crown's back and the back hem. The bake had
also put the lining's teal on eight of the outer wall's own faces, and the bottom front edge came to a point 7 cm in front of
the mantle's collar, weighted to the Jaw.

What this does, on the hood's meshes only (the outer wall keeps its shape but for the collar):
  * sew: the outer wall's coincident vertices welded (per corner UVs and normals kept), its seam sewn shut over the crown and
    under the chin with new triangles between the vertices that are there (no new vertex, so no new skin weight); the opening
    and the bottom edge stay open. A new triangle takes its UVs from the face it is sewn to (mirrored over their shared edge),
    its weave UV and normals from its own vertices;
  * normals: an outer wall corner whose normal faced into the wall takes its vertex's outward normal (it was lit from inside: a
    dark fleck), and every face faces the way its corners' normals do;
  * recolour: an outer face on the lining's teal texels takes a clean neighbour's texels;
  * collar: the lower front set down on the mantle, its edge inside it, with the mantle's own skin weights there (the edge
    cannot lift off the cloth it sits in, whatever the head does);
  * back (later the same day; Luke: "make the back smooth cloth with no flecks"): the walls under the outer one and the loose
    rim quads taken out (nothing sees them behind the face's black plane; they kept coming through as flecks at the back and
    stood in the opening as black and teal teeth), the outer wall behind his ears cut finer, evened
    and given its own smooth normals, the whole outer wall laid on the wool's clean patch of the atlas, the back's hem given
    the mantle's skin weights (it stays on the shoulders when he bows his head) (back()); the hood's tail (G_Tail, a flat strip
    down the back that read as a faceted fold) is not drawn (core/player/wanderer_layers.gd void_face);
  * under: every vertex of an inner wall that stood outside the outer wall, or nearer under it than GAP, set GAP under it, and
    any inner face still coming through (the facets differ) set deeper; rims and the wall's own pleats are left.
The geometry goes back into the glb through tools/blender/glb_splice.py (as reduce_glb.py does it): skeleton, skin, materials
and every other mesh stay byte for byte. Running it again changes nothing (a sewn, seated hood is left). Run it again after any
export of the wanderer that rewrites G_Hood (wanderer_aaa.py --stage export): the blend's G_Hood still has the open seam.
core/player/wanderer_layers.gd reads this mesh (_face_plane picks the opening's rim per sector above y 1.5 m; _hood_inside
marks the lining by its normals): the opening's lower corner stays above 1.5 m (1.536 at rest) so the face plane reaches it.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
if not os.path.exists(os.path.join(HERE, "..", "glb_splice.py")):      # (a working copy outside the repo)
    ROOT = os.environ.get("UMBRAL_ROOT", "/Users/luke/Developer/UmbralReaches")
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
import glb_splice  # noqa: E402

GLB = os.path.join(ROOT, "art", "models", "aaa", "wanderer.glb")
PARTS = ("G_Hood", "G_Hood_LOD1", "G_Hood_LOD2")
HEAD = Vector((0.0, -0.04, 1.72))      # the head's centre at rest, Blender axes (his front is -Y): WandererLayers.HEAD_C
WELD = 1e-4                            # m: vertices this near are one
CHORD = 0.02                           # m: the seam's two sides are tied where they are this near (and far apart along the edge)
CELL_A = 0.012                         # m2: a gap between two ties is sewn when it is no larger than this (the pole's hole is 0.004-0.005,
CELL_W = 0.04                          # the opening 0.09, the bottom 0.16) and no wider than this on average (2 x area / the way round it)
GAP = 0.004                            # m: an inner wall's vertex lies at least this far under the outer wall
NEAR = 0.05                            # m: how far from the outer wall an inner vertex is looked at
RIM = 0.004                            # m: an inner vertex this near the outer wall's own edge is a rim: left
BAND_A = 0.1                           # m2: a piece that faces out and is smaller than this lies ON the wall (a trim band, 0.035)
MOVE_MOST = 0.025                      # m: no inner vertex is moved further than this in all
PLEAT = 0.03                           # m: the outer wall again this near outside a place on it: a fold of it
STEP = 0.012                           # m: an inner face is looked at this often across it
# the collar: the hood's lower front set down on the mantle (Luke, 2 Dec: "why is the bottom of the hood pointed and not connected
# directly to the chest"). How much of it a vertex takes: all of it in front (y <= FRONT[1]) fading to none at the sides (FRONT[0]),
# all of it at the bottom edge's height (LOW[0]) fading to none above the opening's lower corner (LOW[1])
FRONT = (-0.02, -0.13)
LOW = (1.50, 1.62)
CLEAR = 0.006                          # m: the lower front lies this far over the mantle's cloth
SINK = 0.015                           # m: and its edge ends this far inside it (no edge to see under; deeper nears the body the cloth is pushed off).
                                       # 2 Dec, late: 7 mm, and in a deep bow the hem rose a finger off the mantle's collar at the
                                       # nape (a dark slit): tucked 15 mm, the bow's lift stays inside the collar
CHEST = Vector((0.0, -0.02, 1.30))     # the mantle's faces that face away from here are its outside
FACE_Y = 1.5                           # m up: wanderer_layers.gd _face_plane takes the opening's rim from what faces forward over this line
ROUNDS = 40                            # times the inner faces are looked at again after their corners moved
# the back (Luke, 2 Dec: "make the back smooth cloth with no flecks")
FINE = 0.055                           # m: an edge of the outer wall's back longer than this is halved,
COARSE = 0.12                          # while any there is longer than this (as cut 4.5x: 0.22; cut finer: 0.07)
SEAT = 0.22                            # m: the outer wall's back this near over its bottom edge goes with the mantle it sits on
EVEN_AT = (-0.02, 0.07)                # the outer wall is evened from here (not at all) to here and behind (all of it), by Blender y
EVEN_ROUNDS = 14                       # pairs of evening steps (toward the neighbours' middle and back out)
WOOL = (188, 42, 291, 237)             # the wool's patch in the cloth atlas (texels: x, y, along the cloth, across it) and
WOOL_PXM = 291 / 0.92                  # its texels a metre (tools/blender/aaa/wanderer_skirt.py TILE_CLOTH, CLOTH_PXM)
ATLAS = 2048


def _args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"dry": "--dry" in a, "force": "--force" in a, "no_collar": "--no-collar" in a, "glb": GLB, "out": None}
    for k in ("glb", "out"):
        if "--" + k in a:
            o[k] = os.path.abspath(a[a.index("--" + k) + 1])
    return o


def _out_dir(p):
    """outward at p: from the head's centre above it, from the head's axis below it"""
    d = Vector((p.x - HEAD.x, p.y - HEAD.y, max(p.z - HEAD.z, 0.0)))
    return d.normalized() if d.length > 1e-9 else Vector((0.0, 0.0, 1.0))


def _smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


WEAVE = 0.30                           # m a tile of the weave (wanderer_aaa.WEAVE_TILE): its UV is (x + 0.6 y, z) / WEAVE


class Body:
    """the mantle's outside at rest: the cloth the hood's lower front sits on, and its skin weights"""

    def __init__(self, ob):
        me = ob.data
        names = [g.name for g in ob.vertex_groups]
        self.wts = [{names[g.group]: g.weight for g in v.groups} for v in me.vertices]
        self.co = [v.co.copy() for v in me.vertices]
        self.polys = []
        for p in me.polygons:
            if p.normal.dot((p.center - CHEST).normalized()) > 0.2:
                self.polys.append(tuple(p.vertices))
        self.tree = BVHTree.FromPolygons(self.co, [list(p) for p in self.polys])

    def clear(self, p):
        """(how far p is over the cloth (+) or inside it (-), the nearest place on it, the cloth's normal there, its skin weights there)"""
        q, n, i, _d = self.tree.find_nearest(p)
        tri = self.polys[i]
        a, b, c = (self.co[k] for k in tri[:3])
        # the place's weights: its triangle's corners by their nearness
        bw = [1.0 / ((q - x).length + 1e-4) for x in (a, b, c)]
        tot = sum(bw)
        wts = {}
        for k, w in zip(tri[:3], bw):
            for g, x in self.wts[k].items():
                wts[g] = wts.get(g, 0.0) + x * w / tot
        return (p - q).dot(n), q, n, wts


def _islands(bm, faces=None):
    """face index -> island number, over shared edges"""
    comp = {}
    n = 0
    for f in (faces if faces is not None else bm.faces):
        if f.index in comp:
            continue
        comp[f.index] = n
        st = [f]
        while st:
            g = st.pop()
            for e in g.edges:
                for k in e.link_faces:
                    if k.index not in comp and (faces is None or k in faces):
                        comp[k.index] = n
                        st.append(k)
        n += 1
    return comp, n


def open_edges(me):
    """the mesh's open edges with every vertex within WELD made one (the count W96 was logged with)"""
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    n = sum(1 for e in bm.edges if e.is_boundary)
    bm.free()
    return n


class Hood:
    """one hood mesh open in a bmesh, its corner normals in a layer, its outer wall found"""

    def __init__(self, ob):
        self.ob = ob
        me = ob.data
        self.bm = bm = bmesh.new()
        bm.from_mesh(me)
        self.cn = bm.loops.layers.float_vector.new("_cn")
        self.uv = bm.loops.layers.uv[0]
        self.uv2 = bm.loops.layers.uv[1] if len(bm.loops.layers.uv) > 1 else None
        bm.faces.ensure_lookup_table()
        normals = [Vector(c.vector) for c in me.corner_normals]
        for f in bm.faces:
            for l in f.loops:
                l[self.cn] = normals[l.index]
        self.log = {}

    # ---------------------------------------------------------------------------------------------------- the walls
    def walls(self):
        """The pieces as the glb has them (the import joins a piece's own vertices, never two pieces). self.outer: the faces of the
        outer wall, the largest piece that faces out of the head; self.piece: face -> piece number; self.kind: piece -> 'outer',
        'quad' (a loose rim quad: a few triangles), 'inner' (a wall or the ring under the outer wall) or 'over' (a trim band: it
        lies on the outer wall), found once the outer wall is sewn (layers())."""
        bm = self.bm
        bm.normal_update()
        bm.faces.ensure_lookup_table()
        comp, n = _islands(bm)
        area = [0.0] * n
        out = [0.0] * n
        cnt = [0] * n
        for f in bm.faces:
            c = comp[f.index]
            a = f.calc_area()
            area[c] += a
            cnt[c] += 1
            out[c] += a * f.normal.dot(_out_dir(f.calc_center_median()))
        order = sorted(range(n), key=lambda c: -area[c])
        self.outer_c = next(c for c in order if out[c] > 0.5 * area[c])
        self.piece = {f: comp[f.index] for f in bm.faces}
        self.outer = {f for f in bm.faces if comp[f.index] == self.outer_c}
        # a small piece lying wholly on the outer wall's own vertices is the wall's: a seam patch of an earlier run whose corners the
        # glb split from their neighbours (weld() joins it again, so nothing is sewn twice)
        kd = KDTree(len(self.outer) * 3)
        for f in self.outer:
            for v in f.verts:
                kd.insert(v.co, v.index)
        kd.balance()
        by = {}
        for f in bm.faces:
            if comp[f.index] != self.outer_c and cnt[comp[f.index]] <= 24:
                by.setdefault(comp[f.index], []).append(f)
        for c, fs in by.items():
            if all(kd.find(v.co)[2] <= WELD for f in fs for v in f.verts):
                self.outer.update(fs)
                for f in fs:
                    self.piece[f] = self.outer_c
        self.cnt = cnt
        self.log["pieces"] = [(cnt[c], round(area[c], 4), round(out[c] / max(area[c], 1e-12), 2)) for c in order[:8]]
        self.log["n_pieces"] = n

    def weld(self):
        """the outer wall's own vertices at one place made one (its seam's two sides where the cuts left them together); the one kept
        takes the mean of the two's skin weights"""
        bm = self.bm
        dl = bm.verts.layers.deform.verify()
        vs = list({v for f in self.outer for v in f.verts})
        kd = KDTree(len(vs))
        for i, v in enumerate(vs):
            kd.insert(v.co, i)
        kd.balance()
        target = {}
        for i, v in enumerate(vs):
            if v in target:
                continue
            for (_co, j, _d) in kd.find_range(v.co, WELD):
                u = vs[j]
                if j > i and u not in target and not any(e.other_vert(v) is u for e in v.link_edges):
                    target[u] = v
        worst = 0.0
        for u, v in target.items():
            wu, wv = dict(u[dl].items()), dict(v[dl].items())
            worst = max([worst] + [abs(wu.get(g, 0.0) - wv.get(g, 0.0)) for g in set(wu) | set(wv)])
            mean = {g: 0.5 * (wu.get(g, 0.0) + wv.get(g, 0.0)) for g in set(wu) | set(wv)}
            tot = sum(mean.values()) or 1.0
            v[dl].clear()
            for g, w in mean.items():
                v[dl][g] = w / tot
        self.log["weld_weight_diff"] = round(worst, 4)
        if target:
            bmesh.ops.weld_verts(bm, targetmap=target)
        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()
        bm.faces.index_update()
        self.outer = {f for f in self.outer if f.is_valid}
        self.log["welded"] = len(target)

    def _open(self, e):
        return sum(1 for g in e.link_faces if g in self.outer) == 1

    def outer_edge(self):
        """the outer wall's open edge as closed walks of vertices, the wall on the left of each step where its faces are wound
        outward (round each vertex through the wall's faces from one open edge to the next)"""
        left = {}                                  # an open edge's face
        for f in self.outer:
            for e in f.edges:
                if self._open(e):
                    left[e] = f
        walks = []
        used = set()
        for e0, f0 in left.items():
            if e0 in used:
                continue
            l0 = next(l for l in f0.loops if l.edge is e0)
            v = l0.vert                            # the step runs from v to w as the face is wound
            e, f = e0, f0
            walk = []
            while e not in used:
                used.add(e)
                walk.append(v)
                w = e.other_vert(v)
                while True:                        # round w: the face's other edge at w, and the face across it
                    e = next(x for x in f.edges if x is not e and w in x.verts)
                    if self._open(e):
                        break
                    f = next(g for g in e.link_faces if g in self.outer and g is not f)
                v = w
            walks.append(walk)
        return walks

    # ---------------------------------------------------------------------------------------------------- the seam
    def sew(self):
        """The outer wall's open edge is one closed walk: bottom edge, up the chin's seam, round the opening, back over the crown's
        seam, round the hole at the pole and forward again. Where two places of the walk far apart along it are at one vertex or
        within CHORD of each other, they are tied; the ties cut the walk into gaps, and a gap that is narrow and small (the seam's
        slivers, the pole's hole) is filled with triangles between its own vertices; the opening and the bottom are neither."""
        bm = self.bm
        made = []
        for walk in self.outer_edge():
            n = len(walk)
            if n < 4:
                continue
            V = walk
            P = [v.co for v in V]
            run = [0.0]
            for i in range(n):
                run.append(run[-1] + (P[(i + 1) % n] - P[i]).length)
            ties = []
            for i in range(n):
                for j in range(i + 2, n):
                    if i == 0 and j == n - 1:
                        continue
                    d = (P[i] - P[j]).length
                    along = min(run[j] - run[i], run[n] - run[j] + run[i])
                    if V[i] is V[j] or (d <= CHORD and along >= 3.0 * d):
                        ties.append((0.0 if V[i] is V[j] else d, i, j))
            ties.sort()
            kept = []
            for d, i, j in ties:                         # shortest first, none crossing one already kept
                if all(not ((i < a < j) != (i < b < j) and a not in (i, j) and b not in (i, j)) for _d, a, b in kept):
                    kept.append((d, i, j))
            nb = {i: [(i + 1) % n] for i in range(n)}
            for _d, i, j in kept:
                nb[i].append(j)
                nb[j].append(i)
            seen = set()
            for i in range(n):                           # the gap on the far side of each step of the walk from the wall
                if (i, (i + 1) % n) in seen:
                    continue
                cell = []
                a, b = i, (i + 1) % n
                while (a, b) not in seen:
                    seen.add((a, b))
                    cell.append(a)
                    # at b, the next way round the gap: the neighbour just before a, counting on from b
                    offs = sorted(((c - b) % n, c) for c in nb[b])
                    k = [o for o in offs if o[0] < (a - b) % n]
                    a, b = b, (k[-1][1] if k else offs[-1][1])
                self._fill([V[c] for c in cell], made)
        self.new = [f for f in made if f.is_valid]
        self.outer.update(self.new)
        bm.normal_update()
        self.log["sewn"] = len(self.new)

    def _fill(self, verts, made):
        """one gap filled, if it is a seam's: its vertices (one vertex met twice in a row or at both ends counted once)"""
        bm = self.bm
        vs = []
        for v in verts:
            if not vs or (v is not vs[-1] and v is not vs[0]):
                vs.append(v)
        if len(vs) < 3 or len(set(vs)) != len(vs):
            return
        P = [v.co for v in vs]
        n = len(vs)
        c = sum(P, Vector()) / n
        nrm = Vector()
        for i in range(n):
            nrm += (P[i] - c).cross(P[(i + 1) % n] - c)
        area = nrm.length * 0.5
        area = max(area, 0.5 * sum((P[i] - c).cross(P[(i + 1) % n] - c).length for i in range(n)) * 0.5)   # (a folded gap: by its fan too)
        width = 2.0 * area / max(sum((P[(i + 1) % n] - P[i]).length for i in range(n)), 1e-9)
        self.log.setdefault("gaps", []).append((n, round(area, 5), round(width, 4)))
        if area > CELL_A or width > CELL_W or area < 1e-10:
            return
        if bm.faces.get(vs) is not None:
            return
        f = bm.faces.new(list(reversed(vs)))           # (the wall is on the walk's left: the patch runs the other way round)
        f.smooth = True
        f.material_index = next(iter(self.outer)).material_index
        tris = bmesh.ops.triangulate(bm, faces=[f], quad_method='BEAUTY', ngon_method='BEAUTY')["faces"] if n > 3 else [f]
        flat = [t for t in tris if t.calc_area() < 1e-9]       # (three vertices in a line: the glb would drop it)
        if flat:
            bmesh.ops.delete(bm, geom=flat, context='FACES_ONLY')
        made.extend(t for t in tris if t not in flat)
        self.log.setdefault("filled", []).append((n, round(area, 5), round(width, 4)))

    # ---------------------------------------------------------------------------------------------------- corners
    def normals(self):
        """An outer wall corner whose normal faces into the wall (taken from the wall under it when the cut projected the normals)
        is drawn lit from the inside, a dark fleck: it takes its vertex's own outward normal (the mean of the faces round it, each
        counted facing out of the head). And a face seen from behind is lit from behind: each faces the way its corners' normals do."""
        vn = {}
        for f in self.outer:
            if f in self.new_set:
                continue
            n = f.normal if f.normal.dot(_out_dir(f.calc_center_median())) >= 0.0 else -f.normal
            for v in f.verts:
                vn[v] = vn.get(v, Vector()) + n * f.calc_area()
        fixed = 0
        turn = []
        for f in self.outer:
            if f in self.new_set:
                continue
            for l in f.loops:
                if l[self.cn].dot(vn[l.vert]) < 0.0:
                    l[self.cn] = vn[l.vert].normalized()
                    fixed += 1
            if f.normal.dot(sum((l[self.cn] for l in f.loops), Vector())) < 0.0:
                turn.append(f)
        if turn:
            self.log["turned_at"] = [(tuple(round(x, 3) for x in f.calc_center_median()), round(f.calc_area() * 1e6, 2)) for f in turn]
            bmesh.ops.reverse_faces(self.bm, faces=turn)
            self.bm.normal_update()
        self.log["normals"] = fixed
        self.log["faces_turned"] = len(turn)

    def dress(self):
        """the new triangles' corners: UVs from the face each is sewn to, mirrored over the shared edge (the cloth's own texels go
        on across the seam; no triangle spans two islands of the atlas), the weave's UV and the normal from the vertex's own"""
        old = {}                                   # vertex -> (weave uv, summed normal, the normals) of its corners in the wall as it was
        for f in self.outer:
            if f in self.new_set:
                continue
            for l in f.loops:
                o = old.setdefault(l.vert, [None, Vector(), []])
                if self.uv2 is not None and o[0] is None:
                    o[0] = l[self.uv2].uv.copy()
                o[1] += l[self.cn]
                o[2].append(l[self.cn].copy())
        done = set()
        todo = [f for f in self.new if f.is_valid]
        while todo:
            rest = []
            for t in todo:
                best = None
                for e in t.edges:
                    for g in e.link_faces:
                        if g is not t and g in self.outer and (g not in self.new_set or g in done):
                            if best is None or e.calc_length() > best[0].calc_length():
                                best = (e, g)
                if best is None:
                    rest.append(t)
                    continue
                e, g = best
                uvg = {l.vert: l[self.uv].uv.copy() for l in g.loops}
                third = next(uvg[v] for v in g.verts if v not in e.verts)
                for l in t.loops:
                    l[self.uv].uv = uvg[l.vert] if l.vert in e.verts else third
                done.add(t)
            if len(rest) == len(todo):                 # (none of them touches a dressed face: cannot happen in a sewn gap)
                break
            todo = rest
        turned = []
        for t in self.new:
            for l in t.loops:
                o = old.get(l.vert)
                if o is not None:
                    if self.uv2 is not None and o[0] is not None:
                        l[self.uv2].uv = o[0]
                    # one of the vertex's own corner normals (the nearest to their mean): the corner is then one with it in the glb
                    mean = o[1].normalized() if o[1].length > 1e-9 else t.normal
                    l[self.cn] = max(o[2], key=lambda n: n.dot(mean)).copy()
                else:
                    l[self.cn] = t.normal
            # where the seam's two sides had crossed over each other the gap is inside out: each patch triangle faces the way its
            # corners' normals do (a triangle seen from behind is lit from behind)
            if t.normal.dot(sum((l[self.cn] for l in t.loops), Vector())) < 0.0:
                turned.append(t)
        if turned:
            bmesh.ops.reverse_faces(self.bm, faces=turned)
            self.bm.normal_update()
        self.log["turned"] = len(turned)

    def recolour(self):
        """Eight faces of the outer wall carry the lining's teal in the atlas (the bake's rays met the lining where it stood through
        the wall: a teal blot at the crown's back and one low on the left side, there with the lining gone under). Each takes the
        texels of a clean face beside it, mirrored over their shared edge (as the seam's patches do); nothing else of the UVs moves."""
        img = None
        for m in self.ob.data.materials:
            if m is None or not m.use_nodes:
                continue
            for nd in m.node_tree.nodes:
                if nd.type == 'TEX_IMAGE' and nd.image and any(k.to_socket.name == "Base Color" for k in nd.outputs[0].links):
                    img = nd.image
        self.log["recoloured"] = 0
        if img is None or not img.size[0]:
            return
        import numpy as np
        w, hgt = img.size
        px = np.empty(w * hgt * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(hgt, w, 4)

        def teal(f):
            us = [l[self.uv].uv for l in f.loops]
            k = 8                                  # the face's texels on a grid, its very edge left out
            for i in range(k + 1):
                for j in range(k + 1 - i):
                    a, b, c3 = (i + 0.35) / (k + 1.05), (j + 0.35) / (k + 1.05), (k - i - j + 0.35) / (k + 1.05)
                    u = us[0].x * a + us[1].x * b + us[2].x * c3
                    v = us[0].y * a + us[1].y * b + us[2].y * c3
                    c = px[min(max(int(v * hgt), 0), hgt - 1), min(max(int(u * w), 0), w - 1)]
                    if c[1] > c[0] * 1.05 and c[1] > 0.02:
                        return True
            return False

        todo = [f for f in self.outer if f.is_valid and teal(f)]
        bad = set(todo)
        n = 0
        while todo:
            rest = []
            for t in todo:
                best = None
                for e in t.edges:
                    for g in e.link_faces:
                        if g is not t and g in self.outer and g not in bad:
                            if best is None or e.calc_length() > best[0].calc_length():
                                best = (e, g)
                if best is None:
                    rest.append(t)
                    continue
                e, g = best
                uvg = {l.vert: l[self.uv].uv.copy() for l in g.loops}
                third = next(uvg[v] for v in g.verts if v not in e.verts)
                for l in t.loops:
                    l[self.uv].uv = uvg[l.vert] if l.vert in e.verts else third
                n += 1
            for t in todo:
                if t not in rest:
                    bad.discard(t)
            if len(rest) == len(todo):
                break
            todo = rest
        self.log["recoloured"] = n

    # ---------------------------------------------------------------------------------------------------- the walls under it
    def under(self):
        """Every vertex of a piece under the outer wall (the cloth's inner wall, the lining's two, the neck ring) that stands out of
        the outer wall or lies nearer under it than GAP is set GAP under it; then any face of theirs that still comes within a
        quarter of GAP of it (the two walls' facets differ) has its corners set deeper, a few rounds. Not moved: a vertex whose
        nearest place on the outer wall is its open edge (the walls' rims at the opening and the bottom), and a piece that lies ON
        the wall (the trim bands: most of what is measured of it is outside)."""
        bm = self.bm
        bm.normal_update()
        outer = [f for f in self.outer if f.is_valid]
        index = {}
        co = []
        polys = []
        for f in outer:
            pl = []
            for v in f.verts:
                if v not in index:
                    index[v] = len(co)
                    co.append(v.co.copy())
                pl.append(index[v])
            polys.append(pl)
        tree = BVHTree.FromPolygons(co, polys)
        rim = []                                   # the wall's open edge as points 1 mm apart
        for f in outer:
            for e in f.edges:
                if self._open(e):
                    p0, p1 = e.verts[0].co, e.verts[1].co
                    k = max(1, int(math.ceil((p1 - p0).length / 0.001)))
                    rim.extend(p0.lerp(p1, i / k) for i in range(k + 1))
        rim_kd = KDTree(len(rim))
        for i, p in enumerate(rim):
            rim_kd.insert(p, i)
        rim_kd.balance()

        def at_rim(q):
            return rim_kd.find(q)[2] < RIM

        def depth(p):
            """(how far p is outside the wall (+) or under it (-), the place on the wall, its normal there); None at a rim, far off, or
            in a pleat (the wall folds back over that place: more of it lies outside, and what is in the fold is not seen)"""
            q, _n, i, _d = tree.find_nearest(p, NEAR)
            if q is None or at_rim(q):
                return None
            n = outer[i].normal
            if tree.ray_cast(q + n * 5e-4, n, PLEAT)[0] is not None:
                return None
            return (p - q).dot(n), q, n

        pieces = {}
        for f in bm.faces:
            if f not in self.outer:
                pieces.setdefault(self.piece[f], []).append(f)
        home = {}
        worst = 0.0
        for c, faces in pieces.items():
            area = sum(f.calc_area() for f in faces)
            out = sum(f.calc_area() * f.normal.dot(_out_dir(f.calc_center_median())) for f in faces)
            if len(faces) <= 4 or (out > 0.5 * area and area < BAND_A):      # a loose rim quad; a trim band
                continue
            verts = {v for f in faces for v in f.verts}
            for v in verts:
                d = depth(v.co)
                if d is not None and d[0] > -GAP:
                    home.setdefault(v, v.co.copy())
                    worst = max(worst, d[0])
                    v.co = d[1] - d[2] * GAP
            for _round in range(ROUNDS):
                more = {}
                for f in faces:
                    V = f.verts
                    P = [v.co for v in V]
                    n = max(2, min(10, int(math.ceil(max((P[i] - P[i - 1]).length for i in range(3)) / STEP))))
                    for i in range(n + 1):                 # the face looked at every STEP or so
                        for j in range(n + 1 - i):
                            w = (i / n, j / n, (n - i - j) / n)
                            if max(w) == 1.0:
                                continue                   # (its corners were set above)
                            d = depth(P[0] * w[0] + P[1] * w[1] + P[2] * w[2])
                            if d is not None and d[0] > -GAP * 0.25:
                                # down there by what it lacks: each corner by its share of that place (the near ones most)
                                k = (d[0] + GAP * 0.5) / (w[0] * w[0] + w[1] * w[1] + w[2] * w[2])
                                for t in range(3):
                                    more[V[t]] = max(more.get(V[t], 0.0), k * w[t])
                left = 0
                for v, k in more.items():
                    d = depth(v.co)                        # along the wall's own normal over the vertex; a rim's vertex stays
                    if d is None or k < 1e-5:
                        continue
                    home.setdefault(v, v.co.copy())
                    if (v.co - d[2] * k - home[v]).length <= MOVE_MOST:
                        v.co = v.co - d[2] * k
                        left += 1
                if not left:
                    break
            else:
                self.log["not_settled"] = self.log.get("not_settled", 0) + left
        moved = {v: (v.co - p).length for v, p in home.items() if (v.co - p).length > 1e-6}
        self.log["moved"] = len(moved)
        self.log["moved_most_mm"] = round(max(moved.values()) * 1000, 1) if moved else 0.0
        self.log["stood_out_most_mm"] = round(worst * 1000, 1)

    # ---------------------------------------------------------------------------------------------------- the back
    def back(self, fine=2, body=None):
        """The hood's back as smooth cloth with nothing under it to show (W96, 2 Dec). Three things made it read wrong: the walls
        under the outer one (the cloth's inner wall, the lining's two) kept coming through it as flecks whatever was set under
        (their facets differ, each level of detail's differently); the outer wall itself was 280 triangles for the whole hood
        (the 4.5x cut: edges 8-22 cm long down the back, meeting at up to 80 degrees, and a knot of slivers at the sewn crown):
        flat facets with dents between; and its texels carried what the bake saw there: the tail's shade as a dark oval down the
        middle, the lining's teal in spots. So: (1) every piece under the outer wall is taken out (nothing can see it behind the
        face's black plane: the plane closes the opening, the outer wall the rest, the void fills the cowl); (2) the outer wall behind his ears is cut finer (every edge over FINE halved, twice at most: skin weights and
        corners carried over) and evened (each vertex toward the middle of its neighbours and back out again, so the dome keeps
        its size; its open edge is not moved: the hem stays on the mantle, the rim under its band), and its corners there take the
        wall's own smooth normals; (3) the whole outer wall is laid on the wool's own patch of the atlas (the skirt's and the
        sleeves': clean cloth, no baked shade), its two halves mirrored about the middle of the back. A second run finds none of
        the three and does nothing (the wall is cut only while an edge of its back is over COARSE). `fine`: how often the long edges
        are halved (the full hood twice; its levels of detail not at all: (1) and (3) only: evened as coarse as they are, their
        walls moved off the pieces left under the rim)."""
        bm = self.bm
        outer = {f for f in self.outer if f.is_valid}
        # (and, later still, the pieces under the rim too: the lining's edge and the 80 loose quads stood in the opening in front of
        # the face's plane as black and teal teeth, corner by corner as their vertices were marked. All that is left of the hood is
        # its outer wall and the two trim bands on it; behind the band's inner edge the wall's own inside shows a finger deep,
        # then the plane)
        stat = {}
        for f in bm.faces:
            a = f.calc_area()
            o = stat.setdefault(self.piece.get(f, -1), [0.0, 0.0])
            o[0] += a
            o[1] += a * f.normal.dot(_out_dir(f.calc_center_median()))
        band = {c for c, (a, o) in stat.items() if a < BAND_A and a > 0.02 and o > 0.5 * a}
        dead = [f for f in bm.faces if f not in outer and self.piece.get(f, -1) not in band]
        self.log["back_out"] = len(dead)
        if dead:
            bmesh.ops.delete(bm, geom=dead, context="FACES")
            loose = [v for v in bm.verts if not v.link_faces]
            if loose:
                bmesh.ops.delete(bm, geom=loose, context="VERTS")
            self.walls()                           # (the pieces again: the wall is found as before)
        cuts = 0
        coarse = max([e.calc_length() for f in self.outer for e in f.edges if max(e.verts[0].co.y, e.verts[1].co.y) > EVEN_AT[0]] or [0.0]) > COARSE
        for _pass in range(fine if coarse else 0):
            long = list({e for f in self.outer for e in f.edges if e.calc_length() > FINE and max(e.verts[0].co.y, e.verts[1].co.y) > EVEN_AT[0]})
            if not long:
                break
            cuts += len(long)
            bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
            self.walls()
        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()
        bm.faces.index_update()
        outer = self.outer
        self.log["back_cut"] = cuts
        moved = 0.0
        if cuts:
            nb = {}
            for f in outer:
                for e in f.edges:
                    a, b = e.verts
                    nb.setdefault(a, set()).add(b)
                    nb.setdefault(b, set()).add(a)
            edge = {v for f in outer for e in f.edges if self._open(e) for v in e.verts}
            w = {v: _smooth(EVEN_AT[0], EVEN_AT[1], v.co.y) for v in nb if v not in edge and v.co.y > EVEN_AT[0]}
            was = {v: v.co.copy() for v in w}
            for _round in range(EVEN_ROUNDS):
                for step in (0.5, -0.52):          # (toward the neighbours' middle, then back out: no shrinking)
                    new = {v: v.co + (sum((u.co for u in nb[v]), Vector()) / len(nb[v]) - v.co) * (step * k) for v, k in w.items()}
                    for v, c in new.items():
                        v.co = c
            moved = max((v.co - c).length for v, c in was.items()) if was else 0.0
            bm.normal_update()
            vn = {}
            for f in outer:
                n = f.normal if f.normal.dot(_out_dir(f.calc_center_median())) >= 0.0 else -f.normal
                for v in f.verts:
                    vn[v] = vn.get(v, Vector()) + n * f.calc_area()
            for f in outer:
                for l in f.loops:
                    k = w.get(l.vert, 0.0)
                    if k > 0.0 and vn[l.vert].length > 1e-9:
                        l[self.cn] = Vector(l[self.cn]).lerp(vn[l.vert].normalized(), k).normalized()
            # (a sliver at the crown may have turned over as it was evened: each face faces the way its corners' normals do)
            turn = [f for f in outer if f.normal.dot(sum((Vector(l[self.cn]) for l in f.loops), Vector())) < 0.0]
            if turn:
                bmesh.ops.reverse_faces(bm, faces=turn)
                bm.normal_update()
        self.log["back_moved_mm"] = round(moved * 1000, 1)
        # the wool's patch: up the cloth by height, across it by the way round from the middle of the back (both halves the same)
        x0, y0, tw, th = WOOL
        lo = min(v.co.z for f in outer for v in f.verts)
        on = lambda uv: x0 - 1 <= uv.x * ATLAS <= x0 + tw + 1 and y0 - 1 <= uv.y * ATLAS <= y0 + th + 1
        laid = 0
        if not all(on(l[self.uv].uv) for f in outer for l in f.loops):
            reach = max(math.atan2(abs(v.co.x), v.co.y - HEAD.y) * math.hypot(v.co.x, v.co.y - HEAD.y) for f in outer for v in f.verts)
            ky = min(WOOL_PXM, (th - 8.0) / max(reach, 1e-6))          # (the widest way round fits the patch's width)
            for f in outer:
                for l in f.loops:
                    q = l.vert.co
                    arc = math.atan2(abs(q.x), q.y - HEAD.y) * math.hypot(q.x, q.y - HEAD.y)
                    l[self.uv].uv = ((x0 + 6.0 + (q.z - lo) * WOOL_PXM) / ATLAS, (y0 + 4.0 + arc * ky) / ATLAS)
                laid += 1
        self.log["back_laid"] = laid
        # (4) the back's hem sits on the mantle and stays there: the wall's lowest hand's width behind his ears takes the mantle's own
        # skin weights where it lies on it, more toward the edge (it was the Head's and the Jaw's all the way down: a bowed head lifted
        # the hem 10 cm off the shoulders and one looked up into the cowl from behind). Each vertex: its own head bones' share
        # above, the mantle's below; counted only where that changes it (a second run finds it done)
        seated = 0
        if body is not None:
            dl = bm.verts.layers.deform.verify()
            names = [g.name for g in self.ob.vertex_groups]
            gi = {n: i for i, n in enumerate(names)}
            hem = {}
            sect = lambda q: int((math.atan2(q.x, q.y - HEAD.y) + math.pi) / (2.0 * math.pi) * 24) % 24
            for f in outer:
                for v in f.verts:
                    k = sect(v.co)
                    hem[k] = min(hem.get(k, 9.0), v.co.z)
            for v in {v for f in outer for v in f.verts}:
                sh = _smooth(EVEN_AT[0], EVEN_AT[1], v.co.y) * _smooth(hem[sect(v.co)] + SEAT, hem[sect(v.co)] + 0.01, v.co.z)
                if sh < 0.02:
                    continue
                old = {names[g]: x for g, x in v[dl].items()}
                own = {k: x for k, x in old.items() if k in ("Head", "Jaw", "Neck")}
                tot = sum(own.values())
                own = {k: x / tot for k, x in own.items()} if tot > 1e-6 else dict(old)
                _c, _q, _n, wts = body.clear(v.co)
                mix = {}
                for k in set(own) | set(wts):
                    mix[k] = own.get(k, 0.0) * (1.0 - sh) + wts.get(k, 0.0) * sh
                top = sorted(mix.items(), key=lambda kv: -kv[1])[:4]
                tot = sum(x for _k, x in top) or 1.0
                new = {k: x / tot for k, x in top if x / tot > 1e-4}
                if max(abs(new.get(k, 0.0) - old.get(k, 0.0)) for k in set(new) | set(old)) < 0.08:
                    continue
                v[dl].clear()
                for k, x in new.items():
                    if k not in gi:
                        gi[k] = self.ob.vertex_groups.new(name=k).index
                        names.append(k)
                    v[dl][gi[k]] = x
                seated += 1
            # and its very edge ends inside the mantle's cloth, as the lower front's does (it stood 1-2 cm off it: from above and
            # behind one saw the dark of the cowl between the two): the edge SINK inside, the hand's width over it eased down with it
            rim = [v for v in {v for f in outer for e in f.edges if self._open(e) for v in e.verts} if v.co.y > EVEN_AT[1]]
            off = sorted(body.clear(v.co)[0] for v in rim)
            self.log["back_rim_mm"] = round(1000.0 * off[len(off) // 2], 1) if rim else None
            if rim and off[len(off) // 2] > -(SINK - 0.004):         # (a hem tucked less than SINK, less 4 mm, is tucked again)
                for v in {v for f in outer for v in f.verts}:
                    k = _smooth(EVEN_AT[0], EVEN_AT[1], v.co.y) * _smooth(hem[sect(v.co)] + 0.05, hem[sect(v.co)] + 0.004, v.co.z)
                    if k < 0.01:
                        continue
                    c, q, n, _wts = body.clear(v.co)
                    d = (q - n * SINK - v.co) * k
                    if self.uv2 is not None:
                        du = ((d.x + 0.6 * d.y) / WEAVE, d.z / WEAVE)
                        for l in v.link_loops:
                            l[self.uv2].uv = (l[self.uv2].uv[0] + du[0], l[self.uv2].uv[1] + du[1])
                    v.co = v.co + d
                    seated += 1
        self.log["back_seated"] = seated

    # ---------------------------------------------------------------------------------------------------- the collar
    def collar(self, body):
        """The hood's lower front stood out over the chest as a prow: its bottom edge hung 7 cm in front of the mantle's collar and
        1 cm over it, weighted to the Jaw and Head (so the head's scale and turn lifted it off the mantle: a gap to see under). Each
        vertex of the outer wall there goes toward the nearest place on the mantle's outside, by its share (FRONT, LOW): the lower
        front ends lying CLEAR over the mantle, the bottom edge SINK inside it; the opening's lower corner comes down and back a
        third of the way. The other pieces go with the outer wall's vertices round them. Every moved vertex takes the mantle's own
        skin weights at that place by the same share (the edge moves exactly as the cloth it sits in), four bones at most; the
        weave's UV goes with the vertex. Not done twice: a hood whose bottom front edge is in the mantle already is left."""
        bm = self.bm
        dl = bm.verts.layers.deform.verify()
        names = [g.name for g in self.ob.vertex_groups]
        gi = {n: i for i, n in enumerate(names)}

        def share(p):
            a = _smooth(FRONT[0], FRONT[1], p.y)
            return a * _smooth(LOW[1], LOW[0], p.z)

        walks = self.outer_edge()
        bottom = set(min(walks, key=lambda w: sum(v.co.z for v in w) / len(w))) if walks else set()
        outer_v = list({v for f in self.outer for v in f.verts})
        front = [v for v in bottom if share(v.co) > 0.9]
        if not front:
            self.log["collar"] = 0
            return
        gaps = sorted(body.clear(v.co)[0] for v in front)
        self.log["collar_gap_mm"] = [round(gaps[0] * 1000, 1), round(gaps[len(gaps) // 2] * 1000, 1), round(gaps[-1] * 1000, 1)]
        if gaps[-1] < 0.004:                       # (none of it stands off the mantle: seated already)
            self.log["collar"] = 0
            return
        move = {}
        for v in outer_v:
            w = share(v.co)
            c, q, n, _wts = body.clear(v.co)
            move[v] = (((q + n * (-SINK if v in bottom else CLEAR)) - v.co) * w) if w > 1e-3 else Vector()
        kd = KDTree(len(outer_v))
        for i, v in enumerate(outer_v):
            kd.insert(v.co, i)
        kd.balance()
        for v in bm.verts:
            if v in move or not v.link_faces:
                continue
            near = kd.find_n(v.co, 4)
            tot = sum(1.0 / (d * d + 1e-6) for _c, _i, d in near)
            move[v] = sum((move[outer_v[i]] * (1.0 / (d * d + 1e-6)) for _c, i, d in near), Vector()) / tot
        moved = 0
        most = 0.0
        bm.normal_update()
        was = {v: v.normal.copy() for v, d in move.items() if d.length >= 1e-5}
        for v, d in move.items():
            if d.length < 1e-5:
                continue
            if v.co.z < FACE_Y - 0.0005 and v.co.z + d.z > FACE_Y - 0.003:
                d = Vector((d.x, d.y, FACE_Y - 0.003 - v.co.z))      # (what was under the face plane's line stays under it)
            w = share(v.co)
            _c, _q, _n, wts = body.clear(v.co)
            old = {names[g]: x for g, x in v[dl].items()}
            mix = {}
            for k in set(old) | set(wts):
                mix[k] = old.get(k, 0.0) * (1.0 - w) + wts.get(k, 0.0) * w
            top = sorted(mix.items(), key=lambda kv: -kv[1])[:4]
            tot = sum(x for _k, x in top) or 1.0
            v[dl].clear()
            for k, x in top:
                if x > 1e-4 and k in gi:
                    v[dl][gi[k]] = x / tot
            if self.uv2 is not None:
                du = ((d.x + 0.6 * d.y) / WEAVE, d.z / WEAVE)
                for l in v.link_loops:
                    l[self.uv2].uv = (l[self.uv2].uv[0] + du[0], l[self.uv2].uv[1] + du[1])
            v.co = v.co + d
            moved += 1
            most = max(most, d.length)
        bm.normal_update()
        for v, n0 in was.items():                  # the corners' normals turn as the cloth round the vertex turned
            if n0.length > 1e-6 and v.normal.length > 1e-6:
                rot = n0.rotation_difference(v.normal)
                for l in v.link_loops:
                    l[self.cn] = rot @ Vector(l[self.cn])
        self.log["collar"] = moved
        self.log["collar_most_mm"] = round(most * 1000, 1)

    def save(self):
        me = self.ob.data
        self.bm.to_mesh(me)
        self.bm.free()
        me.validate()                              # (a patch triangle doubled on another in the coarsest level: the glb would drop it)
        cn = me.attributes["_cn"]
        normals = [tuple(d.vector) for d in cn.data]
        me.attributes.remove(cn)
        me.normals_split_custom_set(normals)
        me.update()


def fix(ob, body=None, force=False):
    """one hood mesh; returns what was done. A hood whose seam is already sewn and whose collar is seated is left as it is (the
    walls under it were set then; --force looks at them again)."""
    h = Hood(ob)
    h.walls()
    h.weld()
    h.sew()
    h.new_set = set(h.new)
    h.normals()
    h.dress()
    h.recolour()
    h.log.update(moved=0, moved_most_mm=0.0, stood_out_most_mm=0.0, collar=0, collar_most_mm=0.0)
    if body is not None:
        h.collar(body)
    h.back(fine=0 if "_LOD" in ob.name else 2, body=body)
    if h.new or h.log["collar"] or h.log["back_out"] or h.log["back_cut"] or force:
        h.under()
    h.log["tris"] = len(h.bm.faces)
    h.changed = bool(h.new or h.log["normals"] or h.log["faces_turned"] or h.log["moved"] or h.log["collar"] or h.log["recoloured"]
                     or h.log["back_out"] or h.log["back_cut"] or h.log["back_laid"] or h.log["back_seated"])
    if h.changed:
        h.save()
    else:
        h.bm.free()
    return h.log, h.changed


def load(path):
    """the glb as reduce_glb.py reads it; returns {part: object}"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path, import_shading='NORMALS', bone_heuristic='TEMPERANCE', disable_bone_shape=True,
                              guess_original_bind_pose=False, import_scene_extras=True, merge_vertices=True)
    return {p: bpy.data.objects[p] for p in PARTS if p in bpy.data.objects}


def main():
    o = _args()
    obs = load(o["glb"])
    if len(obs) != len(PARTS):
        raise SystemExit("HOODFIX: %s has no %s" % (o["glb"], [p for p in PARTS if p not in obs]))
    changed = []
    body = None if o["no_collar"] else Body(bpy.data.objects["G_Mantle"])
    for p in PARTS:
        before = open_edges(obs[p].data)
        log, did = fix(obs[p], body, o["force"])
        print("HOODFIX %s collar: %d vertices set down on the mantle (by up to %.1f mm); its bottom front edge was %s mm over the "
              "mantle (least, middle, most); %d outer faces off the lining's teal texels" % (
                  p, log["collar"], log["collar_most_mm"], log.get("collar_gap_mm"), log["recoloured"]))
        print("HOODFIX %s: open edges %d -> %d; %d triangles sewn into the seam (gaps filled %s; %d faced the other way: the sides had "
              "crossed), %d corner normals and %d faces turned out, %d inner vertices set under the outer wall (stood out by up to %.1f mm, "
              "moved by up to %.1f mm; %d not settled); %d triangles" % (
                  p, before, open_edges(obs[p].data), log["sewn"], log.get("filled", []), log["turned"], log["normals"], log["faces_turned"],
                  log["moved"], log["stood_out_most_mm"], log["moved_most_mm"], log.get("not_settled", 0), log["tris"]))
        print("HOODFIX %s back: %d faces of the pieces under the outer wall taken out; %d long edges of the outer "
              "wall's back halved and it evened (a vertex moved by up to %.1f mm); %d outer faces laid on the wool's patch; %d vertices of "
              "the back's hem given the mantle's weights (its edge's middle %s mm off the mantle)" % (p, log["back_out"], log["back_cut"], log["back_moved_mm"], log["back_laid"], log["back_seated"], log.get("back_rim_mm")))
        if log.get("turned_at"):
            print("HOODFIX   faces turned at (centre, mm2):", log["turned_at"])
        if did:
            changed.append(p)
    if not changed:
        print("HOODFIX: nothing to do")
        return
    if o["dry"]:
        print("HOODFIX: dry run, nothing written")
        return
    tmp = os.path.join(os.environ.get("TMPDIR", "/tmp"), "wanderer_hoodfix_%d.glb" % os.getpid())
    arm = next(x for x in bpy.context.scene.objects if x.type == 'ARMATURE')
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for x in [arm] + [obs[p] for p in changed]:
        x.hide_set(False)
        x.select_set(True)
    bpy.context.view_layer.objects.active = arm
    kw = dict(filepath=tmp, export_format='GLB', use_selection=True, export_apply=True, export_yup=True, export_materials='EXPORT',
              export_normals=True, export_texcoords=True, export_tangents=True, export_cameras=False, export_lights=False,
              export_extras=True, export_skins=True, export_animations=False, export_image_format='AUTO')
    bpy.ops.export_scene.gltf(**kw)
    with open(o["glb"], "rb") as f:
        old = f.read()
    with open(tmp, "rb") as f:
        new = f.read()
    os.remove(tmp)
    glb, report = glb_splice.splice(old, new, only=set(changed))
    for r in report:
        print("HOODFIX splice:", r)
    if report:
        raise SystemExit("HOODFIX: the splice kept an old mesh (see above); nothing written")
    dst = o["out"] or o["glb"]
    if dst == o["glb"]:
        glb_splice.write_safe(dst, glb)
    else:
        with open(dst, "wb") as f:
            f.write(glb)
    print("HOODFIX wrote", dst, len(glb) // 1024, "KB; spliced", changed)


if __name__ == "__main__":
    main()
