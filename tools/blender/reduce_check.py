#!/usr/bin/env python3
"""Compare a GLB before and after tools/blender/reduce_glb.py (pure Python, no Blender):
node names and transforms, skins (joint names, inverse bind matrices), animation names, material names, extras, the
attribute set of every mesh, and triangle totals. Prints one line per pair and a PROBLEM line for each difference.

  tools/blender/reduce_check.py OLD.glb NEW.glb [OLD2 NEW2 ...]
  tools/blender/reduce_check.py --git-old NEW.glb ...      (OLD is read from git HEAD at the same path)
"""
import json
import struct
import subprocess
import sys


def parse(data):
    l = struct.unpack('<I', data[12:16])[0]
    j = json.loads(data[20:20 + l])
    off = 20 + l
    binb = b""
    if off + 8 <= len(data):
        bl = struct.unpack('<I', data[off:off + 4])[0]
        binb = data[off + 8:off + 8 + bl]
    return j, binb


def acc_floats(j, binb, i):
    a = j['accessors'][i]
    bv = j['bufferViews'][a['bufferView']]
    n = a['count'] * {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]
    o = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    return struct.unpack('<%df' % n, binb[o:o + 4 * n])


def tris(j):
    t = {}
    for k, m in enumerate(j.get('meshes', [])):
        n = 0
        for p in m['primitives']:
            if p.get('mode', 4) != 4:
                continue
            n += j['accessors'][p['indices']]['count'] // 3 if 'indices' in p else j['accessors'][p['attributes']['POSITION']]['count'] // 3
        t[k] = n
    return sum(t[n['mesh']] for n in j.get('nodes', []) if 'mesh' in n)


def compare(old, new):
    jo, bo = parse(old)
    jn, bn = parse(new)
    bad = []
    no = {n.get('name'): n for n in jo.get('nodes', [])}
    nn = {n.get('name'): n for n in jn.get('nodes', [])}
    miss = set(no) - set(nn)
    extra = set(nn) - set(no)
    if miss:
        bad.append("nodes missing: %s" % sorted(miss)[:8])
    if extra:
        bad.append("nodes added: %s" % sorted(extra)[:8])
    dflt = {'translation': [0, 0, 0], 'rotation': [0, 0, 0, 1], 'scale': [1, 1, 1]}
    for k in set(no) & set(nn):
        for f in ('translation', 'rotation', 'scale'):
            a = no[k].get(f, dflt[f])
            b = nn[k].get(f, dflt[f])
            d = max(abs(x - y) for x, y in zip(a, b))
            if f == 'rotation':
                d = min(d, max(abs(x + y) for x, y in zip(a, b)))
            if d > 2e-3:
                bad.append("node %s %s differs %.4f" % (k, f, d))
                break
        if no[k].get('extras') != nn[k].get('extras'):
            bad.append("node %s extras %s -> %s" % (k, no[k].get('extras'), nn[k].get('extras')))
    so, sn = jo.get('skins', []), jn.get('skins', [])
    if len(so) != len(sn):
        bad.append("skins %d -> %d" % (len(so), len(sn)))
    for a, b in zip(so, sn):
        ja = [jo['nodes'][i].get('name') for i in a['joints']]
        jb = [jn['nodes'][i].get('name') for i in b['joints']]
        if sorted(ja) != sorted(jb):
            bad.append("skin joints differ: %d vs %d (%s)" % (len(ja), len(jb), sorted(set(ja) ^ set(jb))[:6]))
        elif 'inverseBindMatrices' in a and 'inverseBindMatrices' in b:
            ma = acc_floats(jo, bo, a['inverseBindMatrices'])
            mb = acc_floats(jn, bn, b['inverseBindMatrices'])
            ia = {n: ma[16 * i:16 * i + 16] for i, n in enumerate(ja)}
            ib = {n: mb[16 * i:16 * i + 16] for i, n in enumerate(jb)}
            worst = max(max(abs(x - y) for x, y in zip(ia[n], ib[n])) for n in ia)
            if worst > 5e-3:
                bad.append("inverse bind matrices differ by %.4f" % worst)
    ao = sorted(a.get('name') for a in jo.get('animations', []))
    an = sorted(a.get('name') for a in jn.get('animations', []))
    if ao != an:
        bad.append("animations %s -> %s" % (ao, an))
    for a in jo.get('animations', []):
        for b in jn.get('animations', []):
            if a.get('name') == b.get('name') and len(a['channels']) != len(b['channels']):
                bad.append("anim %s channels %d -> %d" % (a.get('name'), len(a['channels']), len(b['channels'])))
    mo = sorted(m.get('name') for m in jo.get('materials', []))
    mn = sorted(m.get('name') for m in jn.get('materials', []))
    if mo != mn:
        bad.append("materials %s -> %s" % (sorted(set(mo) - set(mn))[:5], sorted(set(mn) - set(mo))[:5]))
    ato = set(a for m in jo.get('meshes', []) for p in m['primitives'] for a in p['attributes'])
    atn = set(a for m in jn.get('meshes', []) for p in m['primitives'] for a in p['attributes'])
    lost = ato - atn - {'TANGENT'}
    if lost:
        bad.append("attributes lost: %s" % sorted(lost))
    # LODn <= LOD(n-1) (30 Nov, the assets audit: 11 files grew with distance after the 10x pass)
    for name, t, prev, tp in lod_growth(jn):
        bad.append("LOD grows: %s %d > %s %d" % (name, t, prev, tp))
    return bad, tris(jo), tris(jn)


def lod_growth(j):
    """[(name, tris, previous LOD's name, its tris)] for every `<base>_LODn` node with more triangles than LOD(n-1)."""
    import re
    per = {}
    for n in j.get('nodes', []):
        if 'mesh' not in n:
            continue
        m = j['meshes'][n['mesh']]
        t = 0
        for p in m['primitives']:
            if p.get('mode', 4) == 4:
                t += j['accessors'][p['indices']]['count'] // 3 if 'indices' in p else j['accessors'][p['attributes']['POSITION']]['count'] // 3
        per[n.get('name', '')] = t
    out = []
    for name, t in per.items():
        mm = re.match(r"(.*)_LOD(\d)$", name)
        if not mm or int(mm.group(2)) == 0:
            continue
        base, k = mm.group(1), int(mm.group(2))
        prev = base if k == 1 and base in per else "%s_LOD%d" % (base, k - 1)
        if prev in per and t > per[prev]:
            out.append((name, t, prev, per[prev]))
    return out


def main():
    a = sys.argv[1:]
    git = bool(a) and a[0] == '--git-old'
    if git:
        a = a[1:]
    pairs = [(x, x) for x in a] if git else list(zip(a[0::2], a[1::2]))
    to = tn = 0
    for o, n in pairs:
        old = subprocess.check_output(['git', 'show', 'HEAD:' + o]) if git else open(o, 'rb').read()
        if old.startswith(b'version https://git-lfs'):
            sys.stderr.write("old is an LFS pointer: %s\n" % o)
            continue
        bad, t0, t1 = compare(old, open(n, 'rb').read())
        to += t0
        tn += t1
        print("%-52s %8d -> %-8d %s" % (n[-52:], t0, t1, "OK" if not bad else ""))
        for b in bad:
            print("    PROBLEM", b)
    print("TOTAL", to, "->", tn)


main()
