"""Night review renders for the wave-2 conversions (tools/blender/props_w2): a glb (or the scene a stage left) under a dark
moonlit sky with warm local lights, Cycles on the CPU, <= 1280 px. One process, one asset.

  tools/blender/run_guarded.sh blender -b -P tools/blender/props_w2/w2_review.py -- --glb art/models/props_w2/x.glb \
      --out /tmp/rev --label x [--turn 4] [--dist 6] [--height 1.5] [--target 0,0,1] [--warm x,y,z;x,y,z] [--size 1280x720]
      [--close x,y,z>tx,ty,tz;...] [--samples 48] [--day]

Frame: the glb is imported as exported (Godot Y up -> Blender Z up); --target/--warm/--close are Blender coordinates
(x, y, z = the game's x, -z, y). Emission in the glb shows as it will (windows, glass, runes).
"""
import bpy
import math
import os
import sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return args[args.index(name) + 1] if name in args else default


def vec(s):
    return Vector(tuple(float(v) for v in s.split(",")))


def night_world(day=False):
    sc = bpy.context.scene
    w = bpy.data.worlds.new("night")
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.55, 0.62, 0.75, 1) if day else (0.012, 0.016, 0.034, 1)
    bg.inputs[1].default_value = 1.0 if day else 1.0
    sc.world = w
    moon_d = bpy.data.lights.new("moon", "SUN")
    moon_d.energy = 3.0 if day else 0.22
    moon_d.color = (1.0, 0.95, 0.9) if day else (0.62, 0.72, 1.0)
    moon_d.angle = 0.02
    moon = bpy.data.objects.new("moon", moon_d)
    sc.collection.objects.link(moon)
    moon.rotation_euler = (math.radians(52), 0.0, math.radians(-38))


def warm(at, energy=60.0, radius=0.12):
    d = bpy.data.lights.new("warm", "POINT")
    d.energy = energy
    d.color = (1.0, 0.58, 0.28)
    d.shadow_soft_size = radius
    o = bpy.data.objects.new("warm", d)
    bpy.context.scene.collection.objects.link(o)
    o.location = at


def setup_render(size, samples):
    sc = bpy.context.scene
    try:
        sc.render.engine = 'CYCLES'
    except TypeError:
        pass
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    try:
        sc.view_settings.view_transform = 'AgX'
        sc.view_settings.look = 'AgX - Medium High Contrast'
    except TypeError:
        try:
            sc.view_settings.look = 'None'
        except TypeError:
            pass
    sc.view_settings.exposure = float(arg("--exposure", "0"))     # (a sheet for people: the game's own tonemap lifts the night)


def shoot(out, label, idx, loc, target, lens=50.0):
    sc = bpy.context.scene
    cam = sc.camera
    if cam is None:
        cd = bpy.data.cameras.new("cam")
        cd.clip_start = 0.05
        cd.clip_end = 800.0
        cam = bpy.data.objects.new("cam", cd)
        sc.collection.objects.link(cam)
        sc.camera = cam
    cam.data.lens = lens
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = os.path.join(out, "%s_%02d.png" % (label, idx))
    bpy.ops.render.render(write_still=True)
    print("REVIEW wrote", sc.render.filepath)


def main():
    glb = arg("--glb")
    out = arg("--out", "/tmp/w2_review")
    label = arg("--label", "asset")
    os.makedirs(out, exist_ok=True)
    if glb:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=glb)
    if arg("--blend"):
        bpy.ops.wm.open_mainfile(filepath=arg("--blend"))
        if "--vcol" in args:            # a high sculpt: draw it in its vertex colour
            m = bpy.data.materials.new("vc")
            m.use_nodes = True
            bs = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            vc = m.node_tree.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            m.node_tree.links.new(vc.outputs[0], bs.inputs["Base Color"])
            bs.inputs["Roughness"].default_value = 0.8
            for o in bpy.data.objects:
                if o.type == 'MESH':
                    o.data.materials.clear()
                    o.data.materials.append(m)
    if "--preview" in args:              # the w2* materials drawn with their real textures (w2_lib)
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import w2_lib
        w2_lib.preview_materials()
    for o in list(bpy.data.objects):
        if "-colonly" in o.name or o.name.endswith("_LOD1") or o.name.endswith("_LOD2") or "_LOD1" in o.name or "_LOD2" in o.name:
            o.hide_render = True
    size = tuple(int(v) for v in arg("--size", "1280x720").split("x"))
    setup_render(size, int(arg("--samples", "48")))
    night_world("--day" in args)
    for w in (arg("--warm", "") or "").split(";"):
        if w:
            parts = w.split("@")
            warm(vec(parts[0]), float(parts[1]) if len(parts) > 1 else 60.0)
    target = vec(arg("--target", "0,0,1"))
    dist = float(arg("--dist", "6"))
    height = float(arg("--height", "1.5"))
    lens = float(arg("--lens", "50"))
    n = int(arg("--turn", "4"))
    idx = 0
    for i in range(n):
        a = math.radians(float(arg("--az0", "-30"))) + math.tau * i / max(n, 1)
        loc = target + Vector((math.sin(a) * dist, -math.cos(a) * dist, height))
        shoot(out, label, idx, loc, target, lens)
        idx += 1
    for c in (arg("--close", "") or "").split(";"):
        if c:
            a, b = c.split(">")
            shoot(out, label, idx, vec(a), vec(b), float(arg("--close_lens", "50")))
            idx += 1


if __name__ == "__main__":
    main()
