"""Blender driver (run through tools/blender/run_guarded.sh): the Bone Abbot's face unfolded and its body set baked again.
   --stage high,fc_head : the high rebuilt with the new skull (shallower, wider orbits and nose; the socket glow 0.25), then the SHIPPED game
   body (the glb at --out) taken, its folded face region relaxed (Laplacian, welded) and sunk again with the new skull, baked from the new high
   (the reskin's bake) into --tex and the sandbox; the new vertex positions/normals saved for the numpy glb edit.
Output goes nowhere near the repo: aaa_boss.ROOT is the sandbox."""
import sys, os
REPO = "/Users/luke/Developer/UmbralReaches"; FC = "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC"
sys.path.insert(0, REPO + "/tools/blender"); sys.path.insert(0, REPO + "/tools/blender/aaa_bosses")
os.environ.setdefault("AAA_SCRATCH", FC + "/scratch")
os.environ.setdefault("AAA_CC0", "/private/tmp/claude-501/s/139863617463/scratchpad/cc0")
import numpy as np
sys.path.insert(0, FC)
import bpy
import aaa_boss as AB
AB.ROOT = FC + "/sandbox"
import bone_abbot as spec


def skull_old(P, N, J):
    from aaa import boss_lib as B
    D = np.zeros(len(P))
    eye_l, eye_r = J["l-eye"], J["r-eye"]
    ez = 0.5 * (eye_l[2] + eye_r[2]); ey = 0.5 * (eye_l[1] + eye_r[1])
    head = np.linalg.norm(P - (J["head"] + J["head-2"]) * 0.5, axis=1) < 0.16
    front = B.sm(0.02, -0.04, P[:, 1] - ey)
    for e, s in ((eye_l, 1), (eye_r, -1)):
        d = np.linalg.norm((P - e) * np.array([1.0, 0.8, 1.15]), axis=1)
        D += -0.034 * B.g(d, 0.016) - 0.016 * B.g(d, 0.032)
        D += 0.0035 * B.g(P[:, 2] - (ez + 0.024), 0.007) * B.g(P[:, 0] - s * 0.032, 0.03) * front
        D += -0.013 * B.g(np.linalg.norm(P - (e + np.array([s * 0.014, -0.004, -0.048])), axis=1), 0.022)
        da, _ = B.seg(P, e + np.array([s * 0.03, 0.0, -0.022]), e + np.array([s * 0.068, 0.05, -0.02]))
        D += 0.004 * B.g(da, 0.006)
        D += -0.006 * B.g(np.linalg.norm(P - (e + np.array([s * 0.035, 0.03, 0.03])), axis=1), 0.022)
    nose_xz = np.linalg.norm((P[:, [0, 2]] - np.array([0.0, ez - 0.042])) * np.array([1.3, 0.9]), axis=1)
    D += -0.032 * B.g(nose_xz, 0.018) * (P[:, 1] < ey - 0.012)
    mouth = J["mouth"]
    D += -0.011 * B.g(np.linalg.norm((P - mouth) * np.array([0.6, 1.0, 1.4]), axis=1), 0.022) * front
    return D * head


def _import_game(ctx):
    B = ctx.B
    for o in [o for o in bpy.data.objects if o.name.startswith("G_")]:
        bpy.data.objects.remove(o, do_unlink=True)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=ctx.out)
    g = bpy.data.objects["G_Body"]
    for m in list(g.modifiers):
        g.modifiers.remove(m)
    M = g.matrix_world.copy()
    g.parent = None
    g.matrix_world = M
    for o in [o for o in bpy.data.objects if o not in before and o != g]:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.update()
    g.data.transform(g.matrix_world)
    from mathutils import Matrix
    g.matrix_world = Matrix.Identity(4)
    g.data.update()
    return g


def stage_fc_geom(ctx):
    """No bake: the face region of the shipped game body, relaxed and then slid onto the NEW high (nearest surface point, re-smoothed
    on the surface a few rounds), written as variants for a look in numpy before any bake."""
    from mathutils.bvhtree import BVHTree
    B, K = ctx.B, ctx.K
    g = _import_game(ctx)
    P0 = B.verts(g).copy(); J = K.joints(ctx.P); N0 = B.normals(g)
    D_old = skull_old(P0, N0, J); D_new = spec.skull(P0, N0, J)
    reg = (np.abs(D_old) > 0.0005) | (np.abs(D_new) > 0.0005)
    print("FCGEOM region %d vertices" % int(reg.sum()))
    key = np.round(P0 / 1e-5).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel(); nw = inv.max() + 1
    tris = np.empty(len(g.data.polygons) * 3, np.int64); g.data.polygons.foreach_get("vertices", tris); tris = inv[tris.reshape(-1, 3)]
    e = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]]); e = np.concatenate([e, e[:, ::-1]])
    deg = np.bincount(e[:, 0], minlength=nw).astype(float)
    wreg = np.zeros(nw, bool); wreg[inv[reg]] = True
    for _ in range(3):
        nb = np.zeros(nw, bool); nb[e[wreg[e[:, 0]], 1]] = True; wreg |= nb
    wP = np.zeros((nw, 3)); np.add.at(wP, inv, P0); wP /= np.bincount(inv, minlength=nw)[:, None]
    hi = bpy.data.objects[spec.SOURCE["Body"]]
    bpy.context.view_layer.update()
    tree = BVHTree.FromObject(hi, bpy.context.evaluated_depsgraph_get())
    def proj(X):
        return np.array([tree.find_nearest(v)[0][:] for v in X])
    def lap(X, a_):
        S = np.zeros((nw, 3)); np.add.at(S, e[:, 0], X[e[:, 1]]); avg = S / np.maximum(deg, 1)[:, None]
        return np.where(wreg[:, None], (1 - a_) * X + a_ * avg, X)
    ridx = np.nonzero(wreg)[0]
    def variant(relax_its, slide_its, name):
        X = wP.copy()
        for _ in range(relax_its):
            X = lap(X, 0.65)
        for k in range(slide_its + 1):
            Y = X.copy(); Y[ridx] = proj(X[ridx]); X = Y
            if k < slide_its:
                X = lap(X, 0.5)
        Pn = np.where(wreg[inv][:, None], X[inv], P0)
        d = np.linalg.norm(Pn - P0, axis=1)
        print("FCGEOM %s: moved up to %.1f mm, median (region) %.1f mm" % (name, d.max() * 1e3, float(np.median(d[reg])) * 1e3))
        np.save(FC + "/tmp/abbot_var_%s.npy" % name, Pn)
    if os.environ.get("FC_GEOM2"):
        def nrm_w(X):
            fn = np.cross(X[tris[:, 1]] - X[tris[:, 0]], X[tris[:, 2]] - X[tris[:, 0]])
            acc = np.zeros((nw, 3))
            for k in range(3): np.add.at(acc, tris[:, k], fn)
            return acc / np.maximum(np.linalg.norm(acc, axis=1), 1e-12)[:, None]
        def ray_proj(X, N):
            Y = X.copy(); miss = 0
            for i in ridx:
                o = X[i] + N[i] * 0.10
                from mathutils import Vector
                hit = tree.ray_cast(Vector(o), Vector(-N[i]), 0.3)
                if hit[0] is None:
                    hit = tree.find_nearest(Vector(X[i])); Y[i] = np.array(hit[0][:]); miss += 1
                else:
                    Y[i] = np.array(hit[0][:])
            return Y, miss
        def variant2(relax_its, rounds, name, alpha=0.4):
            X = wP.copy()
            for _ in range(relax_its): X = lap(X, 0.65)
            N = nrm_w(X); X, miss = ray_proj(X, N)
            for r_ in range(rounds):
                X = lap(X, alpha); N = nrm_w(X); X, m2 = ray_proj(X, N)
            Pn = np.where(wreg[inv][:, None], X[inv], P0); d = np.linalg.norm(Pn - P0, axis=1)
            print("FCGEOM %s: moved up to %.1f mm, median (region) %.1f mm, ray misses %d" % (name, d.max() * 1e3, float(np.median(d[reg])) * 1e3, miss))
            np.save(FC + "/tmp/abbot_var_%s.npy" % name, Pn)
        variant2(40, 0, "v4"); variant2(80, 0, "v5"); variant2(80, 4, "v6"); variant2(40, 4, "v7", 0.25)
    else:
        variant(0, 0, "v0")      # P0 straight onto the high
        variant(80, 0, "v1")     # relaxed then onto the high
        variant(80, 6, "v2")     # relaxed, onto the high, re-smoothed on it six rounds
        variant(30, 8, "v3")
    np.save(FC + "/tmp/abbot_reg.npy", reg); np.save(FC + "/tmp/abbot_orig_world.npy", P0)
    print("FCGEOM joints", {k: np.array(v[:]).round(4).tolist() for k, v in J.items() if k in ("l-eye", "r-eye", "head", "head-2", "mouth")})


def stage_fc_bake(ctx):
    B = ctx.B
    g = _import_game(ctx)
    var = os.environ.get("FC_VARIANT", "v2")
    Pn = np.load(FC + "/tmp/abbot_var_%s.npy" % var)
    B.set_verts(g, Pn)
    np.save(FC + "/tmp/abbot_new_world.npy", Pn); np.save(FC + "/tmp/abbot_new_normal.npy", B.normals(g))
    print("FCBAKE variant", var)
    AB.stage_bake(ctx, "body")


def stage_fc_full(ctx):
    """The game face rebuilt as it would have been: every vertex near the head projected onto the anatomy-only high (the base the old skull
    pushed it off along the normals: the nearest point of a normally displaced vertex is its foot, so the base comes back exactly, folds
    or not), then pushed in along that surface's normals by the NEW gentler skull (the very function the new high uses); then the body
    atlas baked from the new high onto it."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    B, K = ctx.B, ctx.K
    g = _import_game(ctx)
    P0 = B.verts(g).copy(); J = K.joints(ctx.P)
    hi0 = K.high(ctx.P, spec.STARVE, spec.SKIN, None)
    bpy.context.view_layer.update()
    tree = BVHTree.FromObject(hi0, bpy.context.evaluated_depsgraph_get())
    hc = (np.array(J["head"][:]) + np.array(J["head-2"][:])) * 0.5
    reg = np.linalg.norm(P0 - hc, axis=1) < 0.17
    idx = np.nonzero(reg)[0]
    locs = np.zeros((len(idx), 3)); nrms = np.zeros((len(idx), 3)); dist = np.zeros(len(idx))
    for k, i in enumerate(idx):
        loc, nrm, _, d = tree.find_nearest(Vector(P0[i]))
        locs[k] = loc[:]; nrms[k] = nrm[:]; dist[k] = d
    Dn = spec.skull(locs, nrms, J)
    np.savez(FC + "/tmp/abbot_proj.npz", idx=idx, locs=locs, nrms=nrms, Dn=Dn, P0=P0)
    if os.environ.get("FC_PROJ_ONLY"):
        print("FCFULL proj saved"); return
    Kf = float(os.environ.get("FC_K", "1.0"))
    Pn = P0.copy()
    Pn[idx] = locs + nrms * (Dn * Kf)[:, None]
    mv = np.linalg.norm(Pn - P0, axis=1)
    print("FCFULL region %d vertices; nearest distance to the anatomy high: median %.1f mm, max %.1f mm; moved: median %.1f mm, max %.1f mm; skull depth max %.1f mm" % (
        len(idx), float(np.median(dist)) * 1e3, float(dist.max()) * 1e3, float(np.median(mv[idx])) * 1e3, float(mv.max()) * 1e3, float(np.abs(Dn).max()) * 1e3))
    np.save(FC + "/tmp/abbot_var_v9.npy", Pn); np.save(FC + "/tmp/abbot_orig_world.npy", P0)
    bpy.data.objects.remove(hi0, do_unlink=True)
    spec.stage_high(ctx)                                  # the new-skull high, the bake source
    B.set_verts(g, Pn)
    np.save(FC + "/tmp/abbot_new_world.npy", Pn); np.save(FC + "/tmp/abbot_new_normal.npy", B.normals(g))
    hi = bpy.data.objects[spec.SOURCE["Body"]]
    bpy.context.view_layer.update()
    tree2 = BVHTree.FromObject(hi, bpy.context.evaluated_depsgraph_get())
    d2 = np.array([tree2.find_nearest(Vector(v))[3] for v in Pn[idx]])
    print("FCFULL game face off the new high: median %.1f mm, 95%% %.1f mm, max %.1f mm" % (float(np.median(d2)) * 1e3, float(np.percentile(d2, 95)) * 1e3, float(d2.max()) * 1e3))
    AB.stage_bake(ctx, "body")


def stage_fc_patch(ctx):
    """The game face region REPLACED: the old triangles with a vertex in the old/new skull region are dropped and a patch cut from the NEW
    high (its faces over the region's footprint on the anatomy high, +10 mm), decimated to about the old budget with its boundary kept, takes
    their place with a fresh conformal UV island in free atlas space; the body atlas is then baked on the joined mesh. Saved: tmp/abp.npz."""
    import bmesh
    from mathutils import kdtree, Vector
    from mathutils.bvhtree import BVHTree
    import uvmap
    B, K = ctx.B, ctx.K
    g = _import_game(ctx)
    me = g.data; nv = len(me.vertices)
    P0 = B.verts(g).copy(); N0 = B.normals(g).copy(); J = K.joints(ctx.P)
    old_tris = np.empty(len(me.polygons) * 3, np.int64); me.polygons.foreach_get("vertices", old_tris); old_tris = old_tris.reshape(-1, 3)
    loops = np.empty(len(me.loops), np.int64); me.loops.foreach_get("vertex_index", loops)
    cuv = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get("uv", cuv); cuv = cuv.reshape(-1, 2)
    uv_g = np.zeros((nv, 2)); uv_g[loops] = np.stack([cuv[:, 0], 1.0 - cuv[:, 1]], 1)        # the glb's convention (v down)
    D_old = skull_old(P0, N0, J); D_new = spec.skull(P0, N0, J)
    reg = (np.abs(D_old) > 0.0005) | (np.abs(D_new) > 0.0005)
    ridx = np.nonzero(reg)[0]
    hi0 = K.high(ctx.P, spec.STARVE, spec.SKIN, None)
    bpy.context.view_layer.update()
    V0 = B.verts(hi0).copy()
    tree = BVHTree.FromObject(hi0, bpy.context.evaluated_depsgraph_get())
    fp = np.array([tree.find_nearest(Vector(P0[i]))[0][:] for i in ridx])
    bpy.data.objects.remove(hi0, do_unlink=True)
    spec.stage_high(ctx)
    hi = bpy.data.objects[spec.SOURCE["Body"]]
    bpy.context.view_layer.update()
    V1 = B.verts(hi).copy()
    assert len(V1) == len(V0), (len(V1), len(V0))
    kd = kdtree.KDTree(len(fp))
    for i, p_ in enumerate(fp):
        kd.insert(Vector(p_), i)
    kd.balance()
    near = np.array([kd.find(Vector(v))[2] for v in V0])
    mark = near < 0.010
    hp = hi.data; npoly = len(hp.polygons)
    polys = [list(p_.vertices) for p_ in hp.polygons]
    # the cage's own eyes: a thin dome shell (front and back layers 3 mm apart) over a 30 mm pit, joined to the skin. Only the dome's front
    # layer is kept (back-facing or deep faces inside 16 mm of an eye axis dropped): a 7000-triangle decimation tore the double shell.
    eyes = [np.array(J["l-eye"][:]), np.array(J["r-eye"][:])]
    def eye_inner(pl):
        if not os.environ.get("FC_EYE_DROP"):
            return False
        c = V0[pl].mean(0)
        if not any(np.hypot(c[0] - e_[0], c[2] - e_[2]) < 0.016 for e_ in eyes):
            return False
        vs = V0[pl]; nrm = np.cross(vs[1] - vs[0], vs[2] - vs[0])
        return (nrm[1] > -0.02 * max(np.linalg.norm(nrm), 1e-12)) or c[1] > -0.112
    keep_p = [pl for pl in polys if all(mark[v] for v in pl) and not eye_inner(pl)]
    print("FCPATCH eye-inner faces dropped:", sum(1 for pl in polys if all(mark[v] for v in pl) and eye_inner(pl)))
    used = np.unique(np.array([v for pl in keep_p for v in pl])); remap = {int(v): i for i, v in enumerate(used)}
    pf = [[remap[int(v)] for v in pl] for pl in keep_p]
    print("FCPATCH region %d verts, footprint %d, patch faces %d, verts %d" % (reg.sum(), len(fp), len(pf), len(used)))
    # boundary verts of the cut (edges used once)
    from collections import Counter
    ec = Counter()
    for pl in pf:
        for i in range(len(pl)):
            a_, b_ = pl[i], pl[(i + 1) % len(pl)]
            ec[(min(a_, b_), max(a_, b_))] += 1
    bnd = sorted({v for e_, c_ in ec.items() if c_ == 1 for v in e_})
    pm = bpy.data.meshes.new("fcpatch"); pm.from_pydata([tuple(V1[u]) for u in used], [], pf); pm.update()
    po = bpy.data.objects.new("fcpatch", pm); bpy.context.scene.collection.objects.link(po)
    vg = po.vertex_groups.new(name="bnd"); vg.add(bnd, 1.0, "REPLACE")
    ntri = sum(len(pl) - 2 for pl in pf); target = int(os.environ.get("FC_PATCH_TRIS", "7000"))
    dm = po.modifiers.new("dec", "DECIMATE"); dm.decimate_type = "COLLAPSE"; dm.ratio = min(1.0, target / ntri); dm.use_collapse_triangulate = True
    dm.vertex_group = "bnd"; dm.vertex_group_factor = 1.0; dm.invert_vertex_group = True
    bpy.context.view_layer.update()
    ev = po.evaluated_get(bpy.context.evaluated_depsgraph_get()); m2 = bpy.data.meshes.new_from_object(ev)
    Q = np.array([tuple(v.co) for v in m2.vertices]); T = np.array([tuple(p_.vertices) for p_ in m2.polygons], np.int64)
    assert T.shape[1] == 3
    # boundary kept? (the cut's own outline vs the decimated mesh's)
    ec2 = Counter()
    for t in T:
        for i in range(3):
            a_, b_ = int(t[i]), int(t[(i + 1) % 3]); ec2[(min(a_, b_), max(a_, b_))] += 1
    bnd2 = sorted({v for e_, c_ in ec2.items() if c_ == 1 for v in e_})
    kb = kdtree.KDTree(len(bnd))
    for i, v in enumerate(bnd):
        kb.insert(Vector(V1[used[v]]), i)
    kb.balance()
    dev = np.array([kb.find(Vector(Q[v]))[2] for v in bnd2])
    print("FCPATCH decimated: %d verts %d tris (target %d), boundary verts %d (was %d), max dev from the cut outline %.2f mm" % (len(Q), len(T), target, len(bnd2), len(bnd), dev.max() * 1e3))
    # normals: welded area-weighted, the boundary blended with the nearest kept old vertex
    fn = np.cross(Q[T[:, 1]] - Q[T[:, 0]], Q[T[:, 2]] - Q[T[:, 0]]); Np = np.zeros_like(Q)
    for k in range(3):
        np.add.at(Np, T[:, k], fn)
    Np /= np.maximum(np.linalg.norm(Np, axis=1), 1e-12)[:, None]
    rm = reg[old_tris].any(1)
    kept_v = np.zeros(nv, bool); kept_v[np.unique(old_tris[~rm])] = True
    kv = np.nonzero(kept_v)[0]
    ko = kdtree.KDTree(len(kv))
    for i, v in enumerate(kv):
        ko.insert(Vector(P0[v]), i)
    ko.balance()
    # nearest cut vertex per decimated vertex: weights source, offset factor
    kc = kdtree.KDTree(len(used))
    for i, u in enumerate(used):
        kc.insert(Vector(V1[u]), i)
    kc.balance()
    kf = kdtree.KDTree(len(fp))
    for i, p_ in enumerate(fp):
        kf.insert(Vector(p_), i)
    kf.balance()
    src_old = np.zeros(len(Q), np.int64); dist_fp = np.zeros(len(Q))
    for i, q in enumerate(Q):
        _, ci, _ = kc.find(Vector(q))
        _, fi, dfp = kf.find(Vector(V0[used[ci]]))
        src_old[i] = ridx[fi]; dist_fp[i] = dfp
    isb = np.zeros(len(Q), bool); isb[bnd2] = True
    for i in np.nonzero(isb)[0]:
        _, oi, _ = ko.find(Vector(Q[i])); n_ = Np[i] + N0[kv[oi]]; Np[i] = n_ / max(np.linalg.norm(n_), 1e-9)
    w = np.clip((dist_fp - 0.006) / 0.004, 0, 1); Q = Q + Np * (0.0005 * w)[:, None]
    # UV: conformal unwrap of the patch alone
    bpy.context.view_layer.objects.active = po
    for o in bpy.context.view_layer.objects:
        o.select_set(o == po)
    po.modifiers.remove(dm)
    pm2 = bpy.data.meshes.new("fcpatch2"); pm2.from_pydata([tuple(q) for q in Q], [], [tuple(int(x) for x in t) for t in T]); pm2.update()
    po.data = pm2
    pm2.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="CONFORMAL", margin=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    lu = np.empty(len(pm2.loops) * 2); pm2.uv_layers[0].data.foreach_get("uv", lu); lu = lu.reshape(-1, 2)
    lv = np.empty(len(pm2.loops), np.int64); pm2.loops.foreach_get("vertex_index", lv)
    uvp = np.zeros((len(Q), 2)); uvp[lv] = np.stack([lu[:, 0], 1.0 - lu[:, 1]], 1)
    SZ = 2048
    kept = old_tris[~rm]
    occ, _ = uvmap.raster_ids(uv_g, kept, SZ, cover=0.5)
    occ = occ >= 0
    # dilate the occupancy 18 px (box) and look for the biggest free rectangle of the patch's aspect
    c = np.zeros((SZ + 1, SZ + 1), np.int64); c[1:, 1:] = np.cumsum(np.cumsum(occ.astype(np.int64), 0), 1)
    ext = uvp.max(0) - uvp.min(0); asp = ext[0] / ext[1]
    pad = 18; best = None
    for hpx in range(1500, 200, -20):
        wpx = int(hpx * asp); hh = hpx + 2 * pad; ww = wpx + 2 * pad
        if ww >= SZ or hh >= SZ: continue
        S = c[hh:, ww:] - c[:SZ + 1 - hh, ww:SZ + 1 - ww + ww - ww] if False else (c[hh:, ww:] - c[:SZ + 1 - hh, ww:] - c[hh:, :SZ + 1 - ww] + c[:SZ + 1 - hh, :SZ + 1 - ww])
        ys, xs = np.nonzero(S == 0)
        if len(ys):
            k = len(ys) // 2; best = (int(xs[k]) + pad, int(ys[k]) + pad, wpx, hpx); break
    print("FCPATCH island aspect %.3f, free rect (x0,y0,w,h) %s px" % (asp, best))
    x0, y0, wpx, hpx = best
    uvp = (uvp - uvp.min(0)) / ext; uvg = np.stack([(x0 + uvp[:, 0] * wpx) / SZ, (y0 + uvp[:, 1] * hpx) / SZ], 1)
    # density: texels per metre of the new island vs. the old region's
    ar3 = 0.5 * np.linalg.norm(np.cross(Q[T[:, 1]] - Q[T[:, 0]], Q[T[:, 2]] - Q[T[:, 0]]), axis=1).sum()
    ar_uv = 0.5 * np.abs(np.cross((uvg[T[:, 1]] - uvg[T[:, 0]]), (uvg[T[:, 2]] - uvg[T[:, 0]]))).sum() * SZ * SZ
    print("FCPATCH new island: %.1f texels/mm^2... density %.0f px/m (surface %.4f m2, uv %.0f px2)" % (ar_uv / ar3 / 1e6, np.sqrt(ar_uv / ar3), ar3, ar_uv))
    ro = old_tris[rm]
    a3 = 0.5 * np.linalg.norm(np.cross(P0[ro[:, 1]] - P0[ro[:, 0]], P0[ro[:, 2]] - P0[ro[:, 0]]), axis=1).sum()
    au = 0.5 * np.abs(np.cross(uv_g[ro[:, 1]] - uv_g[ro[:, 0]], uv_g[ro[:, 2]] - uv_g[ro[:, 0]])).sum() * SZ * SZ
    print("FCPATCH old region: surface %.4f m2, density %.0f px/m" % (a3, np.sqrt(au / a3)))
    # joined mesh for the bake
    allv = np.vstack([P0, Q]); allt = np.vstack([kept, T + nv]); alluv = np.vstack([uv_g, uvg]); alln = np.vstack([N0, Np])
    mj = bpy.data.meshes.new("G_Body_joined"); mj.from_pydata([tuple(v) for v in allv], [], [tuple(int(x) for x in t) for t in allt]); mj.update()
    uvl = mj.uv_layers.new(name="UVMap"); lvj = np.empty(len(mj.loops), np.int64); mj.loops.foreach_get("vertex_index", lvj)
    uvl.data.foreach_set("uv", np.stack([alluv[lvj, 0], 1.0 - alluv[lvj, 1]], 1).ravel())
    for m_ in g.data.materials:
        mj.materials.append(m_)
    mj.shade_smooth()
    mj.normals_split_custom_set_from_vertices([tuple(n_) for n_ in alln])
    old_me = g.data; g.data = mj
    for o in (po,):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.update()
    np.savez(FC + "/tmp/abp.npz", Q=Q, T=T, Np=Np, uvg=uvg, src_old=src_old, rm=rm, dist_fp=dist_fp)
    AB.stage_bake(ctx, "body")


def stage_fc_dump(ctx):
    """Dump the anatomy-only high's head vertices (positions, normals) for a numpy look at the cage's own orbits."""
    B, K = ctx.B, ctx.K
    hi0 = K.high(ctx.P, spec.STARVE, spec.SKIN, None)
    bpy.context.view_layer.update()
    V0 = B.verts(hi0).copy(); N0 = B.normals(hi0).copy(); J = K.joints(ctx.P)
    hc = (np.array(J["head"][:]) + np.array(J["head-2"][:])) * 0.5
    m = np.linalg.norm(V0 - hc, axis=1) < 0.19
    npoly = len(hi0.data.polygons)
    loops = np.empty(len(hi0.data.loops), np.int64); hi0.data.loops.foreach_get("vertex_index", loops)
    ls = np.empty(npoly, np.int64); hi0.data.polygons.foreach_get("loop_start", ls)
    cnt = np.diff(np.append(ls, len(loops)))
    print("FCDUMP poly sizes", np.unique(cnt, return_counts=True))
    a_ = loops; b_ = np.empty_like(loops)
    for k in range(npoly):
        pass
    nxt = np.arange(len(loops)) + 1; last = ls + cnt - 1; nxt[last] = ls
    b_ = loops[nxt]
    lab = np.arange(len(V0))
    for it in range(200):
        ra, rb = lab[a_], lab[b_]; mn = np.minimum(ra, rb)
        new = lab.copy(); np.minimum.at(new, ra, mn); np.minimum.at(new, rb, mn); new = new[new]
        if (new == lab).all(): break
        lab = new
    u, c = np.unique(lab, return_counts=True)
    print("FCDUMP components", len(u), "sizes", sorted(c.tolist())[-12:], "iters", it)
    for lb, cc in zip(u, c):
        if cc < 20000:
            mm = lab == lb; print("FCDUMP small component %d verts bbox %s..%s" % (cc, V0[mm].min(0).round(3), V0[mm].max(0).round(3)))
    np.savez(FC + "/tmp/abbot_hi0.npz", V=V0[m], N=N0[m], idx=np.nonzero(m)[0], lab=lab[m])
    print("FCDUMP head verts", int(m.sum()), "of", len(V0))


spec.stage_fc_geom = stage_fc_geom
spec.stage_fc_bake = stage_fc_bake
spec.stage_fc_full = stage_fc_full
spec.stage_fc_patch = stage_fc_patch
spec.stage_fc_dump = stage_fc_dump
stages = os.environ.get("FC_STAGES", "high,fc_geom")
sys.argv = ["blender", "--", "--boss", "bone_abbot", "--stage", stages, "--blend", os.environ.get("FC_BLEND", FC + "/blend/bone_abbot.blend"),
            "--tex", FC + "/tex/bone_abbot", "--out", FC + "/backup/art_models_bosses/vb_bone_abbot.glb"]
AB.main()
print("FCHEAD done")
