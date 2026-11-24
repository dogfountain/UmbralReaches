"""Review of baked clips (anim_lib.Clip.bake fills clip.world with root-space points per frame): the numbers the lead
judges (foot slip during contact, accelerations and isolated kinks, the loop seam, the feet and knees clearing each other,
the staff's butt clearing the ground) and contact sheets of every frame (side and front, Workbench, <= 1280 px).

    from aaa import anim_review as R
    m = R.measure(clip, travel=(0, -speed))        # travel: the root's velocity in Blender's ground plane (x left, y back)
    R.sheet(rig, clip, path, "side", travel=...)
"""
import math
import os

import bpy
from mathutils import Vector

from . import anim_lib as L

FPS = L.FPS
REST_H = {"heel": 0.0, "ball": 0.02, "toe": 0.02}
CONTACT = 0.012            # a point this close to its rest height is on the ground
# accelerations (m/s^2) above which a point is flagged, and the size of an isolated kink (one frame off its neighbours)
ACC_MAX = {"hips": 22.0, "head": 30.0, "handL": 90.0, "handR": 90.0, "orb": 160.0, "ankleL": 120.0, "ankleR": 120.0,
           "lantern": 90.0}
KINK = {"hips": 6.0, "head": 9.0, "handL": 30.0, "handR": 30.0, "orb": 55.0, "ankleL": 45.0, "ankleR": 45.0, "lantern": 40.0}


def _world(clip, f, name, travel):
    p = clip.world[f][name]
    t = f / FPS
    return Vector((p.x + travel[0] * t, p.y + travel[1] * t, p.z))


def measure(clip, travel=(0.0, 0.0)):
    """A dict of the clip's numbers. `travel` is the root's ground velocity (Blender x, y) the clip is played at."""
    n = len(clip.world)
    loop = clip.loop
    last = n - 1                       # a loop's last frame repeats its first
    dt = 1.0 / FPS
    out = {"frames": n - 1 if loop else n, "slip": {}, "acc": {}, "kink": {}, "flags": []}

    def idx(i):
        if loop:
            return i % last
        return min(max(i, 0), last)

    traj = getattr(clip, "traj", None)

    def W(i, name):
        # a loop wraps: frame i + last is frame i one cycle on (the travel keeps going); a clip with its own root path
        # (a start, a pivot, a turn) is put on it: traj(t) = (left, forward, yaw degrees) of the root in the world
        k = idx(i)
        p = clip.world[k][name]
        t = i / FPS
        if traj is not None:
            X, F, yaw = traj(t)
            a = math.radians(yaw)
            lx, lf = p.x, -p.y
            wx, wf = lx * math.cos(a) + lf * math.sin(a), -lx * math.sin(a) + lf * math.cos(a)
            return Vector((X + wx, -(F + wf), p.z))
        return Vector((p.x + travel[0] * t, p.y + travel[1] * t, p.z))

    rng = range(last) if loop else range(n)
    # feet: slip of whichever point is on the ground, through the contact
    for sd in ("L", "R") if not clip.meta.get("air") else ():
        worst = 0.0
        worst_f = -1
        tot = 0.0
        cnt = 0
        for pt in ("heel", "ball", "toe"):
            nm = pt + sd
            for i in rng:
                hs = [clip.world[idx(j)][nm].z for j in (i - 1, i, i + 1)]
                if not loop and (i == 0 or i == last):
                    continue
                if max(hs) > REST_H[pt] + CONTACT:
                    continue
                v = (W(i + 1, nm) - W(i - 1, nm)) / (2 * dt)
                hv = math.hypot(v.x, v.y)
                tot += hv
                cnt += 1
                if hv > worst:
                    worst, worst_f = hv, i
        out["slip"][sd] = (round(worst, 3), worst_f, round(tot / max(cnt, 1), 3), cnt)
        if worst > 0.05:
            out["flags"].append("slip %s %.3f m/s at f%d" % (sd, worst, worst_f))
    # accelerations and kinks
    names = [k for k in ACC_MAX if k in clip.world[0]]
    for nm in names:
        acc = []
        for i in rng:
            if not loop and (i == 0 or i == last):
                acc.append(Vector())
                continue
            acc.append((W(i + 1, nm) + W(i - 1, nm) - 2.0 * W(i, nm)) / (dt * dt))
        mags = [a.length for a in acc]
        m = max(mags) if mags else 0.0
        fm = mags.index(m) if mags else -1
        k_worst, k_f = 0.0, -1
        na = len(acc)
        for i in range(na):
            if not loop and (i < 2 or i > na - 3):
                continue
            a0, a1, a2 = acc[(i - 1) % na], acc[i], acc[(i + 1) % na]
            kink = (a1 - (a0 + a2) * 0.5).length
            if kink > k_worst:
                k_worst, k_f = kink, i
        out["acc"][nm] = (round(m, 1), fm)
        out["kink"][nm] = (round(k_worst, 1), k_f)
        if m > ACC_MAX[nm]:
            out["flags"].append("acc %s %.0f at f%d" % (nm, m, fm))
        if k_worst > KINK[nm]:
            out["flags"].append("kink %s %.0f at f%d" % (nm, k_worst, k_f))
    # clearance: ankles and knees apart, the staff's butt above the ground
    gap_a = min((clip.world[i]["ankleL"] - clip.world[i]["ankleR"]).length for i in range(n))
    gap_k = min((clip.world[i]["kneeL"] - clip.world[i]["kneeR"]).length for i in range(n))
    out["gap"] = (round(gap_a, 3), round(gap_k, 3))
    if gap_a < 0.11:
        out["flags"].append("ankles %.3f apart" % gap_a)
    if gap_k < 0.13:
        out["flags"].append("knees %.3f apart" % gap_k)
    if "butt" in clip.world[0]:
        lo = min(clip.world[i]["butt"].z for i in range(n))
        out["butt"] = round(lo, 3)
        if lo < 0.02 and not clip.meta.get("butt_ground"):
            out["flags"].append("staff butt %.3f under the ground" % lo)
    # a loop's seam: the last frame is the first (the bake makes it so); the speed across it is in the kinks above
    return out


def fmt(name, m):
    sl = m["slip"]
    acc = m["acc"]
    s = "%-16s f%-3d slip L %.3f R %.3f | acc hips %.0f handR %.0f orb %.0f ankles %.0f/%.0f | kink hips %.1f orb %.0f | gap %.2f/%.2f" % (
        name, m["frames"], sl.get("L", (0,))[0], sl.get("R", (0,))[0], acc.get("hips", (0,))[0], acc.get("handR", (0,))[0],
        acc.get("orb", (0,))[0], acc.get("ankleL", (0,))[0], acc.get("ankleR", (0,))[0], m["kink"].get("hips", (0,))[0],
        m["kink"].get("orb", (0,))[0], m["gap"][0], m["gap"][1])
    if m["flags"]:
        s += "\n    FLAGS: " + "; ".join(m["flags"])
    return s


# ---------------------------------------------------------------------------------------------------------------------
# contact sheets
# ---------------------------------------------------------------------------------------------------------------------
def _box(name, size, loc, col):
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(loc)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = col
    me.materials.append(mat)
    return ob


def props(arm):
    """A staff (shaft, butt to orb) and a lantern for the sheets, skinned to the prop bones."""
    import bmesh
    out = []
    b = arm.data.bones.get("Prop_Staff")
    if b:
        g = b.head_local
        me = bpy.data.meshes.new("Staff")
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.016, radius2=0.022, depth=L.STAFF_BUTT + 1.27)
        for v in bm.verts:
            v.co = Vector((v.co.x, v.co.y, v.co.z + (1.27 - L.STAFF_BUTT) * 0.5)) + g
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=8, radius=0.07,
                                  matrix=__import__("mathutils").Matrix.Translation(g + Vector((0, 0, L.STAFF_ORB))))
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("Staff", me)
        bpy.context.scene.collection.objects.link(ob)
        mat = bpy.data.materials.new("staff")
        mat.diffuse_color = (0.75, 0.45, 0.15, 1.0)
        me.materials.append(mat)
        vg = ob.vertex_groups.new(name="Prop_Staff")
        vg.add([v.index for v in me.vertices], 1.0, "REPLACE")
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
        ob.parent = arm
        out.append(ob)
    b = arm.data.bones.get("Prop_Lantern")
    if b:
        h = b.head_local
        ob = _box("Lantern", (0.05, 0.05, 0.08), h + Vector((0, 0, -L.LANTERN_CHAIN)), (0.95, 0.8, 0.3, 1.0))
        vg = ob.vertex_groups.new(name="Prop_Lantern")
        vg.add([v.index for v in ob.data.vertices], 1.0, "REPLACE")
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
        ob.parent = arm
        out.append(ob)
    return out


def floor():
    """Stripes across the ground every 0.25 m (they slide under a loop at its ground speed: a planted foot stays on one)."""
    obs = []
    for k in range(-16, 17):
        obs.append(_box("Stripe%d" % k, (0.012, 0.012, 0.002), (0, k * 0.25, -0.004), (0.1, 0.1, 0.1, 1.0)))
        obs[-1].scale = (300.0, 1.0, 1.0)
    for k in range(-16, 17):
        o = _box("StripeX%d" % k, (0.012, 0.012, 0.002), (k * 0.25, 0, -0.004), (0.1, 0.1, 0.1, 1.0))
        o.scale = (1.0, 300.0, 1.0)
        obs.append(o)
    ground = _box("Ground", (3.0, 3.0, 0.002), (0, 0, -0.008), (0.42, 0.42, 0.4, 1.0))
    obs.append(ground)
    return obs


def sheet(rig, clip, path, view, frames=None, travel=(0.0, 0.0), tile=(120, 180), cols=10, floor_obs=None):
    """Every frame (or `frames`) of the clip on a grid of tiles (left to right, top to bottom), one view."""
    import numpy as np
    arm = rig.arm
    if arm.animation_data:
        arm.animation_data.use_nla = False
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_WORKBENCH"
    scn.render.resolution_x, scn.render.resolution_y = tile
    scn.render.resolution_percentage = 100
    scn.display.shading.light = "STUDIO"
    scn.display.shading.color_type = "MATERIAL"
    scn.display.shading.show_shadows = False
    scn.display.shading.show_cavity = False
    scn.display.shading.background_type = "VIEWPORT"
    scn.display.shading.background_color = (0.16, 0.18, 0.22)
    scn.render.image_settings.file_format = "PNG"
    cam = scn.camera
    if cam is None:
        cd = bpy.data.cameras.new("cam")
        cam = bpy.data.objects.new("cam", cd)
        scn.collection.objects.link(cam)
        scn.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.9
    el = math.radians(10.0)                      # a little from above: the ground's stripes show
    yaw = {"side": 90.0, "front": 0.0, "three": 40.0, "back": 180.0}[view]
    a = math.radians(yaw)
    cam.location = (7.0 * math.cos(el) * math.sin(a), -7.0 * math.cos(el) * math.cos(a), 1.15 + 7.0 * math.sin(el))
    cam.rotation_euler = (math.radians(90) - el, 0, a)
    n = clip.nframes + (0 if clip.loop else 1)
    frames = list(range(n)) if frames is None else frames
    tiles = []
    tmp = (path or "/tmp/aaa_review_%d" % os.getpid()) + ".tile.png"
    base = {o.name: o.location.copy() for o in (floor_obs or [])}
    for f in frames:
        L.apply_frame(rig, clip, f)
        t = f / FPS
        ox, oy = math.fmod(-travel[0] * t, 0.25), math.fmod(-travel[1] * t, 0.25)
        for o in floor_obs or []:
            if o.name.startswith("StripeX"):
                o.location = base[o.name] + Vector((ox, 0, 0))
            elif o.name.startswith("Stripe"):
                o.location = base[o.name] + Vector((0, oy, 0))
        scn.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp, check_existing=False)
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(h, w, 4)
        # a frame marker: a tick per frame along the tile's bottom edge, every fifth tall
        px[0:2, :, :3] = 0.05
        k = f % 10
        x0 = 4 + k * 10
        px[2:(10 if f % 5 == 0 else 6), x0:x0 + 3, :3] = (0.9, 0.9, 0.2)
        px[:, 0, :3] = 0.05
        tiles.append(px)
        bpy.data.images.remove(img)
    if os.path.exists(tmp):
        os.remove(tmp)
    rows = []
    for r in range(0, len(tiles), cols):
        row = tiles[r:r + cols]
        while len(row) < cols:
            row.append(np.zeros_like(tiles[0]))
        rows.append(np.concatenate(row, axis=1))
    grid = np.concatenate(rows[::-1], axis=0)          # Blender images start at the bottom: the first row on top
    if path is None:
        return grid
    save(grid, path)


def save(grid, path):
    import numpy as np
    h, w = grid.shape[:2]
    out = bpy.data.images.new("sheet", w, h, alpha=True)
    out.pixels.foreach_set(np.ascontiguousarray(grid, dtype=np.float32).ravel())
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)


def sheet_both(rig, clip, path, frames, travel=(0.0, 0.0), floor_obs=None, tile=(80, 120), cols=15):
    """Side over front in one PNG (a band between): the compact sheet the lead reads for every clip."""
    import numpy as np
    side = sheet(rig, clip, None, "side", frames, travel, tile, cols, floor_obs)
    front = sheet(rig, clip, None, "front", frames, travel, tile, cols, floor_obs)
    band = np.zeros((4, side.shape[1], 4), dtype=np.float32)
    band[:, :, 0] = 0.9
    band[:, :, 3] = 1.0
    save(np.concatenate([front, band, side], axis=0), path)        # bottom-up: the side view on top
