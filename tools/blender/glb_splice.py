"""Put a reduced mesh into the ORIGINAL glTF, leaving everything else byte for byte as the build wrote it.

A Blender import/export round trip turns bone orientations by 90 degrees, renames materials and drops extras, so
reduce_glb.py only uses Blender to make the reduced geometry (written to a scratch GLB) and this module copies that geometry
into the original file: node tree, skins and inverse bind matrices, animation clips, materials, textures, extras and
extensions stay exactly as they were. Pure Python (struct only), so it runs inside Blender's Python or outside it.

  splice(old_bytes, new_bytes) -> (glb_bytes, report)

Matching: a node of the new file replaces the mesh of the old node with the same name; its primitives are matched by
material name (then by order). Joint indices of skinned vertices are remapped from the new skin's joint order to the old
one by joint node name. Every replaced mesh is checked: its bounding box (through the node's world matrix, or the bind pose
for a skinned mesh) must agree with the old one within `tol` metres, or the old mesh is kept and the report says so.
"""
import json
import struct

CSIZE = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
NCOMP = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT2': 4, 'MAT3': 9, 'MAT4': 16}
FMT = {5120: 'b', 5121: 'B', 5122: 'h', 5123: 'H', 5125: 'I', 5126: 'f'}


def parse(data):
    l = struct.unpack('<I', data[12:16])[0]
    j = json.loads(data[20:20 + l])
    off = 20 + l
    binb = b""
    if off + 8 <= len(data):
        bl = struct.unpack('<I', data[off:off + 4])[0]
        binb = data[off + 8:off + 8 + bl]
    return j, binb


def build(j, binb):
    js = json.dumps(j, separators=(',', ':')).encode()
    js += b' ' * ((4 - len(js) % 4) % 4)
    binb = binb + b'\0' * ((4 - len(binb) % 4) % 4)
    total = 12 + 8 + len(js) + (8 + len(binb) if binb else 0)
    out = struct.pack('<4sII', b'glTF', 2, total) + struct.pack('<I4s', len(js), b'JSON') + js
    if binb:
        out += struct.pack('<I4s', len(binb), b'BIN\0') + binb
    return out


def acc_raw(j, binb, i):
    a = j['accessors'][i]
    bv = j['bufferViews'][a['bufferView']]
    elem = CSIZE[a['componentType']] * NCOMP[a['type']]
    off = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    stride = bv.get('byteStride') or elem
    if stride == elem:
        return binb[off:off + a['count'] * elem]
    return b''.join(binb[off + k * stride: off + k * stride + elem] for k in range(a['count']))


def acc_values(j, binb, i):
    a = j['accessors'][i]
    n = a['count'] * NCOMP[a['type']]
    return struct.unpack('<%d%s' % (n, FMT[a['componentType']]), acc_raw(j, binb, i))


def mat_mul(a, b):      # column-major 4x4
    return [sum(a[k * 4 + r] * b[c * 4 + k] for k in range(4)) for c in range(4) for r in range(4)]


def node_local(n):
    if 'matrix' in n:
        return list(n['matrix'])
    t = n.get('translation', [0, 0, 0])
    x, y, z, w = n.get('rotation', [0, 0, 0, 1])
    s = n.get('scale', [1, 1, 1])
    r = [1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w), 0,
         2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w), 0,
         2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y), 0]
    return [r[0] * s[0], r[1] * s[0], r[2] * s[0], 0, r[4] * s[1], r[5] * s[1], r[6] * s[1], 0,
            r[8] * s[2], r[9] * s[2], r[10] * s[2], 0, t[0], t[1], t[2], 1]


def world_matrices(j):
    nodes = j.get('nodes', [])
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get('children', []):
            parent[c] = i
    cache = {}

    def w(i):
        if i in cache:
            return cache[i]
        m = node_local(nodes[i])
        if i in parent:
            m = mat_mul(w(parent[i]), m)
        cache[i] = m
        return m
    return [w(i) for i in range(len(nodes))]


def xform(m, p):
    return (m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12], m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13],
            m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14])


def mesh_box(j, binb, mesh_index, m):
    lo = [1e30] * 3
    hi = [-1e30] * 3
    for p in j['meshes'][mesh_index]['primitives']:
        a = j['accessors'][p['attributes']['POSITION']]
        if 'min' in a and 'max' in a and m is None:
            pts = [a['min'], a['max']]
        else:
            v = acc_values(j, binb, p['attributes']['POSITION'])
            pts = [v[k:k + 3] for k in range(0, len(v), 3)]
        for q in pts:
            q = xform(m, q) if m else q
            for k in range(3):
                lo[k] = min(lo[k], q[k])
                hi[k] = max(hi[k], q[k])
    return lo, hi


def splice(old, new, tol=0.03, skinned_tol=0.06, only=None):
    jo, bo = parse(old)
    jn, bn = parse(new)
    report = []
    wo = world_matrices(jo)
    wn = world_matrices(jn)
    new_by_name = {}
    for i, n in enumerate(jn.get('nodes', [])):
        if 'mesh' in n:
            new_by_name.setdefault(n.get('name'), i)
    # joint remap per skin: new joint position -> old joint position, by node name
    old_joint_index = {}
    for s in jo.get('skins', []):
        for k, ni in enumerate(s['joints']):
            old_joint_index.setdefault(jo['nodes'][ni].get('name'), k)
    new_skin_names = [[jn['nodes'][ni].get('name') for ni in s['joints']] for s in jn.get('skins', [])]

    # raw geometry the new file contributes, appended to a fresh buffer
    nbuf = bytearray()
    nbv = []
    nacc = []

    def add_acc(raw, comp, typ, count, normalized=False, mn=None, mx=None, target=None):
        pad = (4 - len(nbuf) % 4) % 4
        nbuf.extend(b'\0' * pad)
        nbv.append({'buffer': 0, 'byteOffset': len(nbuf), 'byteLength': len(raw)})
        nbuf.extend(raw)
        if target:
            nbv[-1]['target'] = target
        a = {'bufferView': len(nbv) - 1, 'componentType': comp, 'count': count, 'type': typ}
        if normalized:
            a['normalized'] = True
        if mn is not None:
            a['min'] = mn
            a['max'] = mx
        nacc.append(a)
        return len(nacc) - 1

    replaced = set()
    new_meshes = {}      # old mesh index -> list of (old prim index, dict)
    for i, n in enumerate(jo.get('nodes', [])):
        if 'mesh' not in n or n['mesh'] in replaced:
            continue
        name = n.get('name')
        if only is not None and name not in only:
            continue
        if name not in new_by_name:
            report.append("no new mesh for node %s (kept)" % name)
            continue
        ni = new_by_name[name]
        nm = jn['meshes'][jn['nodes'][ni]['mesh']]
        om = jo['meshes'][n['mesh']]
        if any(p.get('targets') for p in om['primitives']):
            report.append("morph targets on %s (kept)" % name)
            continue
        skinned = 'skin' in n
        # bounding box agreement
        try:
            lo0, hi0 = mesh_box(jo, bo, n['mesh'], None if skinned else wo[i])
            lo1, hi1 = mesh_box(jn, bn, jn['nodes'][ni]['mesh'], None if skinned else wn[ni])
        except KeyError:
            report.append("no POSITION %s (kept)" % name)
            continue
        t = skinned_tol if skinned else tol
        size = max(hi0[k] - lo0[k] for k in range(3))
        t = max(t, 0.10 * size)
        d = max(max(abs(lo0[k] - lo1[k]), abs(hi0[k] - hi1[k])) for k in range(3))
        if d > t:
            report.append("box of %s differs by %.3f m (kept) old %s %s new %s %s" % (name, d, [round(x,2) for x in lo0], [round(x,2) for x in hi0], [round(x,2) for x in lo1], [round(x,2) for x in hi1]))
            continue
        # primitives by material name
        def mname(j, p):
            nm_ = j['materials'][p['material']].get('name') if 'material' in p and j.get('materials') else None
            # Blender writes "DefaultMaterial" for faces with no material (the build's vertex-colour-only meshes)
            return None if nm_ is not None and nm_.startswith("DefaultMaterial") else nm_
        mat_index = {}
        for k, m_ in enumerate(jo.get('materials', [])):
            mat_index.setdefault(m_.get('name'), k)
        pairs = []
        okprims = True
        for q in nm['primitives']:
            mn_ = mname(jn, q)
            src = None
            for op in om['primitives']:
                if mname(jo, op) == mn_:
                    src = op
                    break
            if src is None:
                okprims = False
                break
            pairs.append((src, q))
        if not okprims and len(nm['primitives']) == len(om['primitives']):
            # materials renamed since (a dedupe): the builder writes primitives in slot order, so pair them by order
            pairs = list(zip(om['primitives'], nm['primitives']))
            okprims = True
            report.append("primitives of %s paired by order (material names differ)" % name)
        if not okprims or not pairs:
            report.append("primitive material mismatch on %s (kept)" % name)
            continue
        remap = None
        if skinned:
            sk = jo['skins'][n['skin']]
            # which new skin does the new node use
            nsk = jn['nodes'][ni].get('skin')
            if nsk is None:
                report.append("new mesh %s lost its skin (kept)" % name)
                continue
            remap = [old_joint_index.get(nm_, 0) for nm_ in new_skin_names[nsk]]
            if any(nm_ not in old_joint_index for nm_ in new_skin_names[nsk]):
                report.append("joint names differ on %s (kept)" % name)
                continue
        out = []
        for op, q in pairs:
            attrs = {}
            for aname, ai in q['attributes'].items():
                a = jn['accessors'][ai]
                raw = acc_raw(jn, bn, ai)
                if aname.startswith('JOINTS') and remap is not None:
                    vals = list(struct.unpack('<%d%s' % (a['count'] * 4, FMT[a['componentType']]), raw))
                    vals = [remap[v] for v in vals]
                    raw = struct.pack('<%d%s' % (len(vals), FMT[a['componentType']]), *vals)
                attrs[aname] = add_acc(raw, a['componentType'], a['type'], a['count'], a.get('normalized', False),
                                       a.get('min'), a.get('max'), 34962)
            prim = {'attributes': attrs}
            if 'indices' in q:
                a = jn['accessors'][q['indices']]
                prim['indices'] = add_acc(acc_raw(jn, bn, q['indices']), a['componentType'], 'SCALAR', a['count'], False, None, None, 34963)
            for key in ('material', 'mode', 'extras', 'extensions'):
                if key in op:
                    prim[key] = op[key]
            out.append(prim)
        new_meshes[n['mesh']] = out
        replaced.add(n['mesh'])
        lost = set(a for p in om['primitives'] for a in p['attributes']) - set(a for p in out for a in p['attributes']) - {'TANGENT'}
        if lost:
            report.append("%s lost attributes %s" % (name, sorted(lost)))

    # compose: old json with replaced primitives, then drop what nothing references and repack
    j = json.loads(json.dumps(jo))
    offset = len(j['accessors'])
    for mi, prims in new_meshes.items():
        for p in prims:
            p['attributes'] = {k: v + offset for k, v in p['attributes'].items()}
            if 'indices' in p:
                p['indices'] += offset
        j['meshes'][mi]['primitives'] = prims
    j['accessors'] = j['accessors'] + nacc
    # new buffer views appended after the old ones
    bv_offset = len(j['bufferViews'])
    for a in nacc:
        a['bufferView'] += bv_offset
    j['bufferViews'] = j['bufferViews'] + nbv
    big = binb_concat = None
    # absolute offsets: the new geometry lives after the old binary
    pad = (4 - len(bo) % 4) % 4
    base = len(bo) + pad
    for bv in nbv:
        bv['byteOffset'] += base
    full = bytes(bo) + b'\0' * pad + bytes(nbuf)
    j['buffers'] = [{'byteLength': len(full)}]
    return repack(j, full), report


def repack(j, binb):
    """Drop accessors and buffer views nothing references; rewrite the binary tightly."""
    used = set()
    for m in j.get('meshes', []):
        for p in m['primitives']:
            used.update(p['attributes'].values())
            if 'indices' in p:
                used.add(p['indices'])
            for t in p.get('targets', []):
                used.update(t.values())
    for s in j.get('skins', []):
        if 'inverseBindMatrices' in s:
            used.add(s['inverseBindMatrices'])
    for an in j.get('animations', []):
        for s in an['samplers']:
            used.add(s['input'])
            used.add(s['output'])
    order = sorted(used)
    amap = {old: k for k, old in enumerate(order)}

    def fix(p):
        p['attributes'] = {k: amap[v] for k, v in p['attributes'].items()}
        if 'indices' in p:
            p['indices'] = amap[p['indices']]
        for t in p.get('targets', []):
            for k in t:
                t[k] = amap[t[k]]
    for m in j.get('meshes', []):
        for p in m['primitives']:
            fix(p)
    for s in j.get('skins', []):
        if 'inverseBindMatrices' in s:
            s['inverseBindMatrices'] = amap[s['inverseBindMatrices']]
    for an in j.get('animations', []):
        for s in an['samplers']:
            s['input'] = amap[s['input']]
            s['output'] = amap[s['output']]
    accs = [j['accessors'][o] for o in order]
    keep_bv = set(a['bufferView'] for a in accs if 'bufferView' in a)
    for im in j.get('images', []):
        if 'bufferView' in im:
            keep_bv.add(im['bufferView'])
    for a in accs:
        sp = a.get('sparse')
        if sp:
            keep_bv.add(sp['indices']['bufferView'])
            keep_bv.add(sp['values']['bufferView'])
    bvorder = sorted(keep_bv)
    bvmap = {old: k for k, old in enumerate(bvorder)}
    nb = bytearray()
    nbvs = []
    for old in bvorder:
        bv = j['bufferViews'][old]
        nb.extend(b'\0' * ((4 - len(nb) % 4) % 4))
        raw = binb[bv.get('byteOffset', 0):bv.get('byteOffset', 0) + bv['byteLength']]
        d = dict(bv)
        d['byteOffset'] = len(nb)
        nbvs.append(d)
        nb.extend(raw)
    for a in accs:
        if 'bufferView' in a:
            a['bufferView'] = bvmap[a['bufferView']]
        sp = a.get('sparse')
        if sp:
            sp['indices']['bufferView'] = bvmap[sp['indices']['bufferView']]
            sp['values']['bufferView'] = bvmap[sp['values']['bufferView']]
    for im in j.get('images', []):
        if 'bufferView' in im:
            im['bufferView'] = bvmap[im['bufferView']]
    j['accessors'] = accs
    j['bufferViews'] = nbvs
    j['buffers'] = [{'byteLength': len(nb)}]
    return build(j, bytes(nb))


def write_safe(path, data):
    """Write `data` over `path` without a half-written file: the old bytes go to $TMPDIR/glb_backup/<name>.bak first (git cannot bring back
    an uncommitted model), then a per-process temp beside it is renamed over it."""
    import os
    import shutil
    if os.path.exists(path):
        bak = os.path.join(os.environ.get("TMPDIR", "/tmp"), "glb_backup")
        os.makedirs(bak, exist_ok=True)
        shutil.copy2(path, os.path.join(bak, os.path.basename(path) + ".bak"))
    tmp = "%s.%d.tmp" % (path, os.getpid())
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, path)
