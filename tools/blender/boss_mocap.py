"""Motion-captured clips written into a shipped boss glb (Quaternius' Universal Animation Library 1 and 2, CC0; see
tools/blender/aaa_foe_mocap.py for the source files), replacing the named clips and nothing else.

    tools/blender/run.sh boss_mocap.py -- --ual DIR --boss bone_abbot [--dry]

The bosses' Blender work files are not kept (tools/blender/aaa_boss.py rebuilds them in hours of bakes), and a Blender
import/export round trip turns the bones, so the glb is not re-exported: Blender only reads the boss's skeleton and the
library, the retarget gives every bone's turn from rest in the armature's space, and that turn is laid on the glb's own
node rest in glTF's axes. The new clips are appended to the binary chunk; the old clips of those names are dropped from
the animation list (their bytes stay, unreferenced). Mesh, skin, materials, extras and the other clips stay byte for byte.
"""
import json
import os
import struct
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import aaa_foe_mocap as M  # noqa: E402
import aaa_folk_clips as F  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
FPS = 30
# Blender's axes (z up, -y forward) into glTF's (y up, +z forward)
C = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))

# per boss: the glb, and {clip: (library, [actions], options)} (options as aaa_foe_mocap.SPEC's: loop, mirror).
# Empty on purpose. The 14 Dec trial (idle, walk and death from UAL1/2 on the Abbot, Anchoress, Crown and Warden) was
# rejected: the robes and props are authored round the keyed motion. The Abbot held his crozier flat like a spear, sitting
# deaths splayed the robes into flat discs, and the knockback was too short for a colossus. Boss clips want heavier,
# robe-aware motion (Mixamo) before this runs again, e.g. "bone_abbot": ("vb_bone_abbot.glb", {"death": ("UAL1", ["Death01"], {})}).
BOSSES = {}


# ---------------------------------------------------------------------------------------------------------------------
# glb
# ---------------------------------------------------------------------------------------------------------------------
def read_glb(path):
    b = open(path, "rb").read()
    jl = struct.unpack_from("<I", b, 12)[0]
    js = json.loads(b[20:20 + jl])
    bl = struct.unpack_from("<I", b, 20 + jl)[0]
    return js, bytearray(b[28 + jl:28 + jl + bl])


def write_glb(path, js, bin_):
    while len(bin_) % 4:
        bin_ += b"\0"
    js["buffers"][0]["byteLength"] = len(bin_)
    j = json.dumps(js, separators=(",", ":")).encode()
    j += b" " * ((4 - len(j) % 4) % 4)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(j) + 8 + len(bin_))
    out += struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(bin_), 0x004E4942) + bytes(bin_)
    with open(path, "wb") as fh:
        fh.write(out)


def add_accessor(js, bin_, floats, typ, n):
    while len(bin_) % 4:
        bin_ += b"\0"
    off = len(bin_)
    bin_ += struct.pack("<%df" % len(floats), *floats)
    js["bufferViews"].append({"buffer": 0, "byteOffset": off, "byteLength": len(floats) * 4})
    acc = {"bufferView": len(js["bufferViews"]) - 1, "componentType": 5126, "count": n, "type": typ}
    if typ == "SCALAR":
        acc["min"], acc["max"] = [min(floats)], [max(floats)]
    js["accessors"].append(acc)
    return len(js["accessors"]) - 1


def node_globals(js):
    """Every node's rest (global 3x3 rotation, global position, parent index), glTF axes."""
    N = js["nodes"]
    par = {}
    for i, n in enumerate(N):
        for c in n.get("children", []):
            par[c] = i
    G = {}

    def glob(i):
        if i in G:
            return G[i]
        n = N[i]
        q = n.get("rotation", [0, 0, 0, 1])
        r = Quaternion((q[3], q[0], q[1], q[2])).to_matrix()
        t = Vector(n.get("translation", [0, 0, 0]))
        if i in par:
            pr, pt = glob(par[i])
            G[i] = (pr @ r, pt + pr @ t)
        else:
            G[i] = (r, t)
        return G[i]
    for i in range(len(N)):
        glob(i)
    return G, par


# ---------------------------------------------------------------------------------------------------------------------
# retarget: per frame, each bone's turn from rest (armature space, Blender axes) and the pelvis position
# ---------------------------------------------------------------------------------------------------------------------
def deltas(arm, src, ref, frames):
    tb = arm.data.bones
    R = {b.name: b.matrix_local.to_3x3() for b in tb}
    k = tb["Hips"].head_local.z / src.data.bones["pelvis"].head_local.z
    p0 = src.data.bones["pelvis"].head_local
    out = []
    for S, pelvis in frames:
        A = {}
        for b in tb:                                    # bones in parent-first order (Blender keeps that)
            n = b.name
            if n in F.MAP:
                A[n] = S[F.MAP[n]] @ ref[n].transposed() @ R[n]
            elif b.parent is not None:
                p = b.parent.name
                A[n] = A[p] @ R[p].transposed() @ R[n]       # rides its parent (props, cloth, eyes: the springs take cloth)
            else:
                A[n] = R[n]
        D = {n: A[n] @ R[n].transposed() for n in A}
        out.append((D, tb["Hips"].head_local + (pelvis - p0) * k))
    return out


def clip_channels(js, bin_, G, par, joints, frames, name):
    """The clip as a glTF animation over the skin's joints: rotation on every joint, translation on the pelvis."""
    N = js["nodes"]
    idx = {N[i]["name"]: i for i in joints}
    n = len(frames)
    times = [f / float(FPS) for f in range(n)]
    t_acc = add_accessor(js, bin_, times, "SCALAR", n)
    chans, samps = [], []
    hips = idx["Hips"]
    for i in joints:
        nm = N[i]["name"]
        gr, _ = G[i]
        pi = par.get(i)
        rot = []
        prev = None
        for D, _ in frames:
            def gpose(j):
                jn = N[j]["name"]
                d = D.get(jn, Matrix.Identity(3))
                return C @ d @ C.transposed() @ G[j][0]
            g = gpose(i)
            pg = gpose(pi) if (pi is not None and pi in joints) else G[pi][0] if pi is not None else Matrix.Identity(3)
            q = (pg.transposed() @ g).to_quaternion()
            if prev is not None and q.dot(prev) < 0.0:
                q.negate()
            prev = q
            rot += [q.x, q.y, q.z, q.w]
        samps.append({"input": t_acc, "output": add_accessor(js, bin_, rot, "VEC4", n), "interpolation": "LINEAR"})
        chans.append({"sampler": len(samps) - 1, "target": {"node": i, "path": "rotation"}})
    # the pelvis travels: its position in the armature (Blender) -> glTF -> its parent's frame
    pr, pt = G[par[hips]]
    tr = []
    for _, P in frames:
        tr += list(pr.transposed() @ (C @ P - pt))
    samps.append({"input": t_acc, "output": add_accessor(js, bin_, tr, "VEC3", n), "interpolation": "LINEAR"})
    chans.append({"sampler": len(samps) - 1, "target": {"node": hips, "path": "translation"}})
    return {"name": name, "channels": chans, "samplers": samps}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    ual = argv[argv.index("--ual") + 1]
    boss = argv[argv.index("--boss") + 1]
    glb_name, spec = BOSSES[boss]
    path = os.path.join(ROOT, "art", "models", "bosses", glb_name)
    js, bin_ = read_glb(path)
    G, par = node_globals(js)
    joints = js["skins"][0]["joints"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    bpy.ops.import_scene.gltf(filepath=path)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    if arm.animation_data:
        arm.animation_data.action = None
    # the pelvis at rest must come back as the glb's own: the axes and the armature's place agree
    hips = next(i for i in joints if js["nodes"][i]["name"] == "Hips")
    pr, pt = G[par[hips]]
    err = (pr.transposed() @ (C @ arm.data.bones["Hips"].head_local - pt) - Vector(js["nodes"][hips]["translation"])).length
    if err > 1e-3:
        raise SystemExit("BOSS_MOCAP %s: the armature does not sit on the glb's node tree (%.4f m)" % (boss, err))
    libs = {k: M.load_lib(os.path.join(ual, k + "_Standard.glb")) for k in ("UAL1", "UAL2")}
    refs = {k: F.reference(v[0], arm) for k, v in libs.items()}
    new = []
    for clip, (lib, acts, o) in spec.items():
        src, A = libs[lib]
        fr = []
        for i, a in enumerate(acts):
            f = M.frames_of(src, A[a])
            fr += f if i == 0 else f[1:]
        if o.get("mirror"):
            fr = M.mirror(src, fr)
        d = deltas(arm, src, refs[lib], fr)
        new.append(clip_channels(js, bin_, G, par, joints, d, clip))
        print("BOSS_MOCAP %s %-8s %3d frames (%.2f s)" % (boss, clip, len(fr), (len(fr) - 1) / float(FPS)))
    names = {a["name"] for a in new}
    js["animations"] = [a for a in js["animations"] if a["name"] not in names] + new
    if "--dry" in argv:
        return
    write_glb(path, js, bin_)
    print("BOSS_MOCAP wrote", os.path.relpath(path, ROOT))


if __name__ == "__main__":
    main()
