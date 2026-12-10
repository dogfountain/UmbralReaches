"""The village's dog and cat (core/life/folk/pets.gd), modelled (1 Dec, the model check's family 9: they were lofted in code,
core/life/wildlife/life_pet_mesh.gd). They are drawn as MultiMeshes under the wildlife's creature shader, which animates every limb
from the mesh's own channels, so the models carry them exactly as CreatureMesh wrote them:
    UV2.x  part id: 0 body, 1 head (+neck, ears, eyes), 4 leg front +x, 5 leg front -x, 6 leg back +x, 7 leg back -x, 8 tail
    UV2.y  1 = an eye (eyeshine / blink)        COLOR.rgb the coat        COLOR.a 1 (0 would be horn / hoof)
    UV     the fur detail's lie (v along the body, the legs and the tail)
In the fox's frame (life_kit.gd dog / cat: head pivot (0, 0.36, -0.2), front hips (y 0.3, z -0.18), back hips (0.32, 0.17)),
facing -Z, +Y up, the paws on y = 0. ~2.5k triangles each.

  art/models/life/dog.glb   a tan farm dog: a deep chest and tucked belly, a darker saddle, a pale muzzle, chest and socks, a broad
                            blunt muzzle with a black nose, floppy ears, a brushy tail carried in a curl
  art/models/life/cat.glb   a grey tabby: slimmer, a round head, upright ears, a long tail carried up, white socks and chest

  UMBRAL_REDUCE=0 tools/blender/run.sh pets.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
from mathutils import Vector as V, noise
import prop_lib as P  # noqa: E402

OUT = os.path.join(P.MODELS, "life")


def G(x, y, z):
    return V((x, -z, y))


class Beast:
    def __init__(self, seed):
        self.items = []                      # [Part, part id, eye, colour fn, uv mode]
        self.seed = seed

    def add(self, part_id, colfn, eye=0.0, horn=False):
        p = P.Part(self.seed + len(self.items))
        self.items.append([p, part_id, eye, colfn, horn])
        return p

    def build(self, name):
        bm = bmesh.new()
        uv = bm.loops.layers.uv.new("UVMap")
        uv2 = bm.loops.layers.uv.new("UV2")
        col = bm.loops.layers.color.new("Col")
        for p, pid, eye, colfn, horn in self.items:
            for st, sub in p.sets.items():
                bmesh.ops.remove_doubles(sub, verts=sub.verts[:], dist=1e-5)
                bmesh.ops.recalc_face_normals(sub, faces=sub.faces[:])
                me = bpy.data.meshes.new("_t")
                sub.to_mesh(me)
                sub.free()
                n0 = len(bm.faces)
                bm.from_mesh(me)
                nm_ = me.name
                me = None
                P.drop_mesh(nm_)
                bm.faces.ensure_lookup_table()
                bm.normal_update()
                for f in bm.faces[n0:]:
                    f.smooth = True
                    for lp in f.loops:
                        co = lp.vert.co
                        g = V((co.x, co.z, -co.y))                           # back to the game's frame for the colour
                        c = colfn(g, V((lp.vert.normal.x, lp.vert.normal.z, -lp.vert.normal.y)))
                        lp[col] = (c[0], c[1], c[2], 0.0 if horn else 1.0)       # (COLOR.a 0: horn / hoof, the shader's own)
                        lp[uv2].uv = (float(pid), 1.0 - eye)                    # (glTF turns V over on export: the shader reads UV2.y 1 = eye)
                        lp[uv].uv = (g.x * 5.0 + g.y * 2.0, g.z * 5.0 - g.y * 3.0)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_area() < 1e-10], context='FACES_ONLY')
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        P._active_col(me)
        me.materials.append(bpy.data.materials.get("creature") or bpy.data.materials.new("creature"))
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def ring_loft(p, st, keys, sides, lump=0.0):
    """keys [(x, y, z, rx, ry)] in the game's frame along the body (z) or a limb: rings centred at (x, y, z)."""
    p.tube(st, [(G(k[0], k[1], k[2]), k[3], k[4]) for k in keys], sides, lump=lump)


def animal(dog):
    b = Beast(7 if dog else 11)
    w = 1.0 if dog else 0.84
    coat = (0.55, 0.4, 0.24) if dog else (0.42, 0.4, 0.38)
    dark = (0.26, 0.18, 0.11) if dog else (0.2, 0.19, 0.19)
    pale = (0.84, 0.74, 0.58) if dog else (0.88, 0.86, 0.82)
    black = (0.04, 0.035, 0.03)
    off = 3.1 if dog else 5.7

    def coat_fn(g, n):
        # the back darker (a saddle on the dog, tabby stripes on the cat), the belly and chest pale
        up = n.y
        c = coat
        if dog:
            c = mix(c, dark, smooth(0.45, 0.9, up) * smooth(-0.22, -0.05, g.z) * (1.0 - smooth(0.22, 0.3, g.z)))
        else:
            stripe = 0.5 + 0.5 * math.sin(g.z * 55.0 + noise.noise(V((g.x * 9, g.y * 9, g.z * 9 + off))) * 3.0)
            c = mix(c, dark, smooth(0.0, 0.9, up + 0.3) * smooth(0.55, 0.9, stripe))
        c = mix(c, pale, smooth(-0.35, -0.75, up))
        if g.z < -0.12:
            c = mix(c, pale, smooth(-0.1, -0.6, up) * smooth(-0.12, -0.22, g.z))       # the chest
        k = 0.92 + 0.12 * noise.noise(V((g.x * 13 + off, g.y * 13, g.z * 13)))
        return (c[0] * k, c[1] * k, c[2] * k)

    # --- the trunk: chest deep and forward, the belly tucked, the rump round
    body = b.add(0, coat_fn)
    ring_loft(body, "cloth", [
        (0, 0.345, -0.255, 0.03 * w, 0.04 * w), (0, 0.35, -0.235, 0.07 * w, 0.085 * w), (0, 0.34, -0.19, 0.088 * w, 0.115 * w),
        (0, 0.345, -0.11, 0.09 * w, 0.118 * w), (0, 0.355, -0.02, 0.084 * w, 0.1 * w), (0, 0.362, 0.07, 0.074 * w, 0.082 * w),
        (0, 0.36, 0.15, 0.082 * w, 0.088 * w), (0, 0.352, 0.23, 0.08 * w, 0.088 * w), (0, 0.345, 0.29, 0.06 * w, 0.07 * w),
        (0, 0.338, 0.322, 0.03 * w, 0.038 * w), (0, 0.335, 0.33, 0.0, 0.0)], 16, lump=0.01)

    # --- the neck and head (part 1, about the head pivot (0, 0.36, -0.2))
    def head_fn(g, n):
        c = coat_fn(g, n)
        if dog and g.z < -0.35:
            c = mix(c, pale, 0.7)                                                       # the pale muzzle
        if not dog and g.z < -0.33 and n.y < 0.3:
            c = mix(c, pale, 0.8)
        return c

    head = b.add(1, head_fn)
    if dog:
        ring_loft(head, "cloth", [
            (0, 0.37, -0.2, 0.06, 0.075), (0, 0.41, -0.25, 0.055, 0.065), (0, 0.45, -0.29, 0.06, 0.065), (0, 0.47, -0.32, 0.068, 0.07),
            (0, 0.47, -0.35, 0.064, 0.065), (0, 0.455, -0.38, 0.045, 0.045), (0, 0.45, -0.42, 0.04, 0.038), (0, 0.448, -0.455, 0.036, 0.032),
            (0, 0.448, -0.468, 0.02, 0.018), (0, 0.448, -0.472, 0.0, 0.0)], 14, lump=0.008)
    else:
        ring_loft(head, "cloth", [
            (0, 0.37, -0.2, 0.05, 0.06), (0, 0.41, -0.24, 0.045, 0.052), (0, 0.45, -0.275, 0.052, 0.055), (0, 0.465, -0.3, 0.058, 0.058),
            (0, 0.465, -0.33, 0.055, 0.054), (0, 0.455, -0.355, 0.04, 0.04), (0, 0.448, -0.372, 0.025, 0.022), (0, 0.447, -0.378, 0.0, 0.0)],
            14, lump=0.006)
    nose = b.add(1, lambda g, n: black)
    nose.blob("cloth", G(0, 0.452, -0.47 if dog else -0.377), (0.018 if dog else 0.01, 0.014 if dog else 0.008, 0.013 if dog else 0.008),
              sub=1, rough=0.0)
    eyes = b.add(1, lambda g, n: (0.05, 0.04, 0.02), eye=1.0)
    for s in (-1, 1):
        ex, ey, ez = (0.04, 0.478, -0.355) if dog else (0.034, 0.474, -0.338)
        eyes.blob("cloth", G(s * ex, ey, ez), (0.011, 0.011, 0.01), sub=1, rough=0.0)
    ears = b.add(1, lambda g, n: mix(coat, dark, 0.55) if dog else mix(coat, dark, 0.3))
    for s in (-1, 1):
        # (1 Dec: the dog's rings had width and thickness swapped, a 3 cm stick out sideways; the cat's were 1 cm deep, a spike from the side)
        # tube rings: rx across the run's side axis (front-back here), ry its thickness
        if dog:                                                                         # floppy: over the skull's edge, hanging on the cheek
            # (2 Dec: the flaps hung 2.5 cm off the cheek, handles from the front: now they fall onto the skull's side as it narrows)
            ears.tube("cloth", [(G(s * 0.038, 0.512, -0.305), 0.026, 0.011), (G(s * 0.062, 0.512, -0.308), 0.034, 0.01),
                                (G(s * 0.073, 0.486, -0.312), 0.038, 0.009), (G(s * 0.071, 0.45, -0.318), 0.034, 0.008),
                                (G(s * 0.062, 0.42, -0.322), 0.02, 0.006), (G(s * 0.057, 0.409, -0.323), 0.0, 0.0)], 8)
        else:                                                                           # upright, a rounded triangle leaning out
            ears.tube("cloth", [(G(s * 0.032, 0.495, -0.3), 0.03, 0.022), (G(s * 0.038, 0.525, -0.302), 0.022, 0.015),
                                (G(s * 0.045, 0.55, -0.305), 0.011, 0.008), (G(s * 0.05, 0.566, -0.307), 0.0, 0.0)], 8)

    # --- the legs (parts 4-7): shoulder / hip at the frame's hips, a carpus / hock, paws on y 0
    def leg_fn(g, n):
        c = coat_fn(g, n)
        if g.y < (0.1 if dog else 0.12):
            c = mix(c, pale if not dog else mix(coat, pale, 0.6), smooth(0.12, 0.05, g.y) if not dog else smooth(0.1, 0.03, g.y))
        return c

    for pid, sx, front in ((4, 1, True), (5, -1, True), (6, 1, False), (7, -1, False)):
        leg = b.add(pid, leg_fn)
        x = sx * (0.052 if dog else 0.044) * w
        if front:
            z0 = -0.18
            ring_loft(leg, "cloth", [(x, 0.36, z0 + 0.01, 0.042 * w, 0.065 * w), (x * 1.05, 0.28, z0, 0.034 * w, 0.046 * w),
                                     (x * 1.08, 0.18, z0 + 0.005, 0.021 * w, 0.025 * w), (x * 1.08, 0.08, z0 + 0.01, 0.017 * w, 0.019 * w),
                                     (x * 1.08, 0.03, z0 - 0.005, 0.019 * w, 0.02 * w), (x * 1.08, 0.012, z0 - 0.02, 0.022 * w, 0.017 * w),
                                     (x * 1.08, 0.004, z0 - 0.04, 0.016 * w, 0.01 * w), (x * 1.08, 0.004, z0 - 0.045, 0.0, 0.0)], 9)
        else:
            z0 = 0.17
            ring_loft(leg, "cloth", [(x, 0.37, z0 - 0.01, 0.055 * w, 0.08 * w), (x * 1.05, 0.28, z0 + 0.025, 0.048 * w, 0.064 * w),
                                     (x * 1.08, 0.2, z0 + 0.045, 0.024 * w, 0.03 * w), (x * 1.08, 0.13, z0 + 0.05, 0.018 * w, 0.02 * w),
                                     (x * 1.08, 0.06, z0 + 0.02, 0.017 * w, 0.019 * w), (x * 1.08, 0.025, z0 + 0.005, 0.019 * w, 0.02 * w),
                                     (x * 1.08, 0.01, z0 - 0.02, 0.022 * w, 0.016 * w), (x * 1.08, 0.004, z0 - 0.04, 0.0, 0.0)], 9)

    # --- the tail (part 8): the dog's brush curled over, the cat's long and carried up
    tail = b.add(8, lambda g, n: mix(coat_fn(g, n), dark if not dog else pale, smooth(0.0, 1.0, (g.y - 0.5) * 6.0) * 0.6))
    pts = []
    n_t = 9
    for i in range(n_t + 1):
        t = i / n_t
        if dog:
            ang = t * 2.4
            y = 0.37 + 0.18 * math.sin(ang)
            z = 0.31 + 0.11 * math.sin(ang * 0.5) - 0.06 * t * t
            r = 0.028 * (1.0 + 0.3 * math.sin(math.pi * t)) * (1.0 - 0.6 * t * t)
        else:
            y = 0.36 + 0.32 * t - 0.06 * t * t
            z = 0.31 + 0.12 * t - 0.09 * t * t
            r = 0.019 * (1.0 - 0.45 * t)
        pts.append((G(0, y, z), max(r, 0.004), max(r, 0.004)))
    pts.append((pts[-1][0] + (pts[-1][0] - pts[-2][0]) * 0.4, 0.0, 0.0))
    tail.tube("cloth", pts, 8)
    return b


def main():
    sc = P.scene("Pets")
    os.makedirs(OUT, exist_ok=True)
    out = {}
    for nm, dog in (("dog", True), ("cat", False)):
        P.clear_objects(sc)
        with bpy.context.temp_override(scene=sc):
            ob = animal(dog).build(nm.capitalize())
            for o in sc.objects:
                o.select_set(o is ob)
            o = None
            bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, nm + ".glb"), export_format='GLB', use_selection=True, use_active_scene=True,
                                      export_apply=True, export_yup=True, export_materials='EXPORT', export_image_format='NONE',
                                      export_normals=True, export_texcoords=True, export_vertex_color='ACTIVE')
        tris = len(ob.data.polygons)
        out[nm] = tris
        print("PETS %s %d tris" % (nm, tris))
        ob = None
    return out


if __name__ == "__main__":
    result = main()
