"""The Wretch: a hollowed person, starved to the ribs, ember eyes, claws, a torn kilt, rope belt, wraps.
The reference spec for tools/blender/aaa_char.py (built live first: art/blender/aaa_wretch_live.blend)."""
import aaa_wretch_live as W

PREFIX = "WR"
MACRO = dict(W.MACRO)
TARGETS = dict(W.TARGETS)
STARVE = 1.0
SKIN = 1.0
extra = None
GLOW = (1.0, 0.42, 0.1)
BODY_TEX = 2048
GEAR_TEX = 1024
MATERIALS = {"Kilt": "cloth", "Belt": "rope", "Wraps": "wrap", "Claws": "claw"}
RATIOS = {"Body": 0.47, "Kilt": 0.55, "Wraps": 0.34, "Belt": 0.18, "Claws": 0.58, "Eyes": 0.45}


def gear(K, P):
    K.eyes(P)
    K.claws(P)
    K.garment_tube(P + "_Kilt", P, 0.99, 0.56)
    K.wraps(P + "_Wraps", P)
    kz = max(v.co.z for v in __import__("bpy").data.objects[P + "_Kilt"].data.vertices)
    K.rope_belt(P + "_Belt", P, kz - 0.018)
    return [P + "_Kilt", P + "_Belt", P + "_Wraps"], {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P)}
