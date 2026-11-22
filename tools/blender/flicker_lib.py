import collections
from mathutils import Vector
def _clip(subj, clip):
    def inside(p,a,b): return (b[0]-a[0])*(p[1]-a[1])-(b[1]-a[1])*(p[0]-a[0])>=-1e-12
    def inter(p,q,a,b):
        x1,y1=p;x2,y2=q;x3,y3=a;x4,y4=b
        den=(x1-x2)*(y3-y4)-(y1-y2)*(x3-x4)
        if abs(den)<1e-15: return q
        t=((x1-x3)*(y3-y4)-(y1-y3)*(x3-x4))/den
        return (x1+t*(x2-x1),y1+t*(y2-y1))
    out=subj
    for i in range(len(clip)):
        a,b=clip[i],clip[(i+1)%len(clip)]
        inp=out; out=[]
        if not inp: break
        s=inp[-1]
        for e in inp:
            if inside(e,a,b):
                if not inside(s,a,b): out.append(inter(s,e,a,b))
                out.append(e)
            elif inside(s,a,b): out.append(inter(s,e,a,b))
            s=e
    return out
def _area(p):
    return abs(sum(p[i][0]*p[(i+1)%len(p)][1]-p[(i+1)%len(p)][0]*p[i][1] for i in range(len(p))))*0.5
def _ccw(p):
    s=sum(p[i][0]*p[(i+1)%3][1]-p[(i+1)%3][0]*p[i][1] for i in range(3))
    return p if s>=0 else p[::-1]
def overlaps(tris, d_eps=0.008, area_min=0.03, ov_min=0.004):
    """tris: list of (n(Vector), d, [Vector]*3). Returns [(i, j, overlap_area, same_facing)] for triangles in one plane that overlap
    (faces of a two-sided material shimmer facing either way, so a face and its back-to-back neighbour count too)."""
    canon = []
    bins = collections.defaultdict(list)
    for idx, (n, d, vs) in enumerate(tris):
        a = ((vs[1] - vs[0]).cross(vs[2] - vs[0])).length * 0.5
        if a < area_min:
            canon.append(None)
            continue
        flip = 1.0
        for c in (n.x, n.y, n.z):
            if abs(c) > 1e-4:
                flip = 1.0 if c > 0 else -1.0
                break
        cn = n * flip
        cd = d * flip
        canon.append((cn, cd, flip))
        bins[(round(cn.x * 24), round(cn.y * 24), round(cn.z * 24), int(cd // 0.008))].append(idx)
    out = []
    seen = set()
    for (qx, qy, qz, qd), l in bins.items():
        cand = list(l)
        for dd in (-1, 1):
            cand += bins.get((qx, qy, qz, qd + dd), [])
        for i in l:
            ni, di, fi = canon[i]
            vi = tris[i][2]
            ax = ni.orthogonal().normalized()
            ay = ni.cross(ax)
            pi = _ccw([(v.dot(ax), v.dot(ay)) for v in vi])
            for j in cand:
                if j <= i or (i, j) in seen:
                    continue
                nj, dj, fj = canon[j]
                if ni.dot(nj) < 0.9991 or abs(di - dj) > d_eps:
                    continue
                vj = tris[j][2]
                pj = _ccw([(v.dot(ax), v.dot(ay)) for v in vj])
                if max(p[0] for p in pi) < min(p[0] for p in pj) or max(p[0] for p in pj) < min(p[0] for p in pi) or max(p[1] for p in pi) < min(p[1] for p in pj) or max(p[1] for p in pj) < min(p[1] for p in pi):
                    continue
                seen.add((i, j))
                c = _clip(pi, pj)
                if len(c) >= 3:
                    ar = _area(c)
                    if ar > ov_min:
                        out.append((i, j, ar, fi == fj))
    return out


def fix_objects(objs, offset=0.010, label=""):
    """Flicker (z-fighting) fix for a model about to be exported: faces that lie in one plane, face one way and overlap.
    A face covered (90 %) by another is removed; a partly covered one is rebuilt on its own vertices 10 mm proud (the scan's
    tolerance is 8 mm), up to four rounds for stacks of three. Returns (area before, area after) in m2 (model space)."""
    import bmesh
    tot0 = tot1 = 0.0
    for ob in objs:
        if ob.type != 'MESH' or 'colonly' in ob.name or ob.name.endswith("-col"):
            continue
        if len(ob.data.polygons) > 90000:
            print("FLICKER skipped (too many faces):", ob.name)
            continue
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        orig = bm.copy()
        t_before, t_after = 0.0, 0.0
        for rnd in range(5):
            bm.faces.ensure_lookup_table()
            tris = [(f.normal.copy(), f.normal.dot(f.verts[0].co), [v.co.copy() for v in f.verts]) for f in bm.faces]
            ov = overlaps(tris)
            tot = sum(o[2] for o in ov)
            if rnd == 0:
                tot0 += tot
                t_before = tot
            if not ov or rnd == 4:
                tot1 += tot
                t_after = tot
                break
            area = [f.calc_area() for f in bm.faces]
            kill, lift = set(), set()
            for i, j, a, same in sorted(ov, key=lambda t: -t[2]):
                if i in kill or j in kill:
                    continue
                small, big = (i, j) if area[i] <= area[j] else (j, i)
                if not same:                    # back to back (inside a solid): each moves into the other's body
                    lift.add(i)
                    lift.add(j)
                elif a >= 0.9 * area[small]:
                    kill.add(small)
                elif i not in lift and j not in lift:
                    lift.add(j)
            faces = list(bm.faces)
            for j in lift:
                if j in kill:
                    continue
                f = faces[j]
                nrm = f.normal.copy()
                nv = [bm.verts.new(v.co + nrm * offset) for v in f.verts]
                try:
                    nf = bm.faces.new(nv)
                    nf.material_index = f.material_index
                    nf.smooth = f.smooth
                    for lo, ln in zip(f.loops, nf.loops):
                        for lay in bm.loops.layers.uv.values():
                            ln[lay].uv = lo[lay].uv
                        for lay in bm.loops.layers.color.values():
                            ln[lay] = lo[lay]
                except ValueError:
                    continue
                kill.add(j)
            bmesh.ops.delete(bm, geom=[faces[k] for k in kill], context='FACES')
        if t_after > t_before:              # the fix made it worse (a dense stack): keep the model as it was
            tot1 += t_before - t_after
            orig.to_mesh(ob.data)
        else:
            bm.to_mesh(ob.data)
        orig.free()
        bm.free()
    print("FLICKER %s: overlap %.1f -> %.1f m2 (model space)" % (label, tot0, tot1))
    return tot0, tot1
