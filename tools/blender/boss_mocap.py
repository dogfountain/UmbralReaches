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
# 14 Dec: idle and walk only. The first trial (idle, walk and death on all four) was rejected: the Abbot held his crozier
# flat like a spear, sitting deaths splayed the robes into flat discs, the knockback was too short for a colossus. Now the
# Abbot keeps his own upper body (keep_upper: the stoop and the crozier) over the mocap legs; the Warden is left out (he
# glides over his lit pillar, and a man's stride tore his hem open); deaths and blows stay keyed until heavier,
# robe-aware motion (Mixamo, Luke's sign-in). Run per boss, then set its script's walk_stride to the stride printed:
#   tools/blender/run.sh boss_mocap.py -- --ual <dir with UAL1/UAL2 _Standard and _Standard_RM glbs> --boss bone_abbot
BOSSES = {
    b: (g, {"idle": ("UAL1", ["Idle_Loop"], {"loop": True, "keep_upper": up}),
            "walk": ("UAL1", ["Walk_Loop"], {"loop": True, "speed": True, "keep_upper": up})})
    for b, g, up in (("bone_abbot", "vb_bone_abbot.glb", True), ("anchoress", "vb_anchoress.glb", False),
                     ("hierarch", "vb_speaking_crown.glb", False))
}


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


def read_acc(js, bin_, a):
    """An accessor's floats (tightly packed, as Blender and this file write them)."""
    acc = js["accessors"][a]
    bv = js["bufferViews"][acc["bufferView"]]
    w = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[acc["type"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return list(struct.unpack_from("<%df" % (acc["count"] * w), bin_, off)), w


def keep_upper(js, bin_, old, new, par):
    """The boss's own keyed upper body over the mocap legs: every joint from the Spine up (and what it carries) takes the
    old clip's rotations, its times scaled onto the new loop. The design lives in the arms and the lean (the Warden's
    open arms, the Abbot's stoop): the free walks are a man's, and gave both a stranger's bearing (14 Dec)."""
    N = js["nodes"]
    def upper(i):
        while i is not None:
            if N[i]["name"] == "Spine":
                return True
            i = par.get(i)
        return False
    olds = {}
    for c in old["channels"]:
        if c["target"]["path"] == "rotation" and upper(c["target"]["node"]):
            olds[c["target"]["node"]] = old["samplers"][c["sampler"]]
    t_new = max(read_acc(js, bin_, new["samplers"][0]["input"])[0])
    t_old = max(max(read_acc(js, bin_, smp["input"])[0]) for smp in olds.values()) if olds else 1.0
    k = t_new / t_old
    kept = 0
    for c in new["channels"]:
        i = c["target"]["node"]
        if c["target"]["path"] != "rotation" or not upper(i):
            continue
        if i in olds:
            o = olds[i]
            ts, _ = read_acc(js, bin_, o["input"])
            new["samplers"][c["sampler"]] = {"input": add_accessor(js, bin_, [t * k for t in ts], "SCALAR", len(ts)),
                                             "output": o["output"], "interpolation": o.get("interpolation", "LINEAR")}
        else:                                               # not keyed in the old clip: held at the node's own rest turn
            q = N[i].get("rotation", [0.0, 0.0, 0.0, 1.0])
            new["samplers"][c["sampler"]] = {"input": add_accessor(js, bin_, [0.0], "SCALAR", 1),
                                             "output": add_accessor(js, bin_, list(q), "VEC4", 1), "interpolation": "LINEAR"}
        kept += 1
    return kept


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
    rms = {k: M.load_lib(os.path.join(ual, k + "_Standard_RM.glb")) for k in ("UAL1", "UAL2")}
    refs = {k: F.reference(v[0], arm) for k, v in libs.items()}
    k_hips = (arm.matrix_world @ arm.data.bones["Hips"].head_local).z / libs["UAL1"][0].data.bones["pelvis"].head_local.z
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
        a = clip_channels(js, bin_, G, par, joints, d, clip)
        if o.get("keep_upper"):
            old = next(x for x in js["animations"] if x["name"] == clip)
            print("BOSS_MOCAP %s %-8s keeps its own upper body (%d joints)" % (boss, clip, keep_upper(js, bin_, old, a, par)))
        new.append(a)
        stride = ""
        if o.get("speed"):                             # metres a loop covers on this boss: its script's walk_stride must say the same
            stride = ", stride %.3f m" % (M.ground_speed(rms[lib], acts[0]) * k_hips * (len(fr) - 1) / float(FPS))
        print("BOSS_MOCAP %s %-8s %3d frames (%.2f s)%s" % (boss, clip, len(fr), (len(fr) - 1) / float(FPS), stride))
    names = {a["name"] for a in new}
    js["animations"] = [a for a in js["animations"] if a["name"] not in names] + new
    if "--dry" in argv:
        return
    out = argv[argv.index("--out") + 1] if "--out" in argv else path
    write_glb(out, js, bin_)
    print("BOSS_MOCAP wrote", out)


if __name__ == "__main__":
    main()
