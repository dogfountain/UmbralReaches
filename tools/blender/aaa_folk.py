"""The folk kit: Hearthward's people as authored models (villagers, wayfarers, the tavern's dwarves), one glb per body with every piece it can wear.

Bodies are MakeHuman's, shaped by macros through MPFB (the Blender extension, GPL code, CC0 base mesh); skin, eyes, brows,
lashes, teeth, hair, beards and clothes are MakeHuman community assets under CC0 (asset packs from
https://static.makehumancommunity.org/assets/assetpacks.html: makehuman_system_assets, suits02, bodyparts05, hair01,
skins01, skins02, shoes01, dress01, skirts01, pants01, shirts01), fitted to each body by MPFB. The rig is MakeHuman's
"game_engine" rig with its own painted weights, its bones renamed to Godot's SkeletonProfileHumanoid names (so the glb
imports through tools/aaa_import.gd like every UmbralHumanoid model), plus a Jaw and two eyelids weighted from MakeHuman's
default rig. Nothing here is built from primitives.

    blender -b --factory-startup -P tools/blender/aaa_folk.py -- --body man|woman|oldman|oldwoman|child|man_b|woman_b|oldman_b|oldwoman_b|dwarf|dwarf_b [--blend FILE]

Writes art/models/aaa/folk_<body>.gltf + .bin, its pictures into art/models/aaa/folk_tex/ (the armature "UmbralHumanoid" and one skinned mesh per piece, named
G_<Slot>_<name>, the skin as G_Skin_<Region>; the game shows what a villager wears and the skin that leaves bare), the
body's entry in core/life/village/folk_data.gd (joints and pieces, read by folk_model.gd) and, for the man,
art/blender/folk_rig.blend (the bare rig: the skeleton tools/blender/aaa_folk_clips.py keys the folk's clips on). The
asset packs are read from MPFB's own data folder and are not committed.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import mathutils
import mathutils.kdtree
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.environ.get("UMBRAL_FOLK_OUT") or os.path.join(ROOT, "art", "models", "aaa")      # (a test build: UMBRAL_FOLK_OUT=<dir> writes there, the repository untouched)
RIG_BLEND = os.path.join(ROOT, "art", "blender", "folk_rig.blend") if not os.environ.get("UMBRAL_FOLK_OUT") else os.path.join(OUT, "folk_rig.blend")

# MakeHuman's game_engine rig -> SkeletonProfileHumanoid
BONES = {"Root": "Root", "pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest", "spine_03": "UpperChest",
         "neck_01": "Neck", "head": "Head", "jaw": "Jaw"}
for _s, _S in (("l", "Left"), ("r", "Right")):
    BONES.update({"clavicle_" + _s: _S + "Shoulder", "upperarm_" + _s: _S + "UpperArm", "lowerarm_" + _s: _S + "LowerArm",
                  "hand_" + _s: _S + "Hand", "thigh_" + _s: _S + "UpperLeg", "calf_" + _s: _S + "LowerLeg",
                  "foot_" + _s: _S + "Foot", "ball_" + _s: _S + "Toes", "thumb_01_" + _s: _S + "ThumbMetacarpal",
                  "thumb_02_" + _s: _S + "ThumbProximal", "thumb_03_" + _s: _S + "ThumbDistal", "lid_" + _s: "Lid" + _S})
    for _f, _F in (("index", "Index"), ("middle", "Middle"), ("ring", "Ring"), ("pinky", "Little")):
        for _n, _P in (("01", "Proximal"), ("02", "Intermediate"), ("03", "Distal")):
            BONES["%s_%s_%s" % (_f, _n, _s)] = _S + _F + _P

# piece: (slot, name, asset folder under MPFB's data, asset, triangles kept, tint, the skin regions it covers, flags)
# tint: the villager's colour the piece takes in the game ("cloth", "cloth2", "leather", "hair"; "" = its own colours):
# a tinted piece's picture is made a light grey here (its weave and folds), the game multiplies the colour in.
ARMS = ("Torso", "UpperArms", "Forearms")
LEGS = ("Thighs", "Shins")
HOODS = [("Hood", "up", "clothes", "donitz_monk_robe_hood", 1.0, "cloth", (), "head"),
         ("Hood", "off", "clothes", "donitz_monk_robe_hood_off", 0.6, "cloth", (), "")]
# (a robe or a long skirt leaves the shins drawn: the hem lifts off them at a stride, and a shoe must hang on a leg)
ROBE = ("Top", "robe", "clothes", "donitz_monk_robe", 0.6, "cloth", ARMS + ("Thighs",), "skirt")
MAN = HOODS + [
    ("Hair", "short", "hair", "short01", 1.0, "hair", (), ""), ("Hair", "crop", "hair", "short02", 1.0, "hair", (), ""),
    ("Hair", "long", "hair", "long01", 1.0, "hair", (), ""), ("Hair", "tail", "hair", "ponytail01", 1.0, "hair", (), ""),
    ("Beard", "long", "clothes", "rehmanpolanski_beard_viking", 0.6, "hair", (), ""),
    ("Beard", "tash", "clothes", "rehmanpolanski_moustache_viking", 0.7, "hair", (), ""),
    ROBE, ("Top", "smock", "clothes", "wdg_mycenaean_tunic", 1.0, "cloth", ("Torso",), "over"),
    ("Top", "wool", "clothes", "toigo_fisherman_sweater", 1.0, "cloth", ARMS, "tuck"),
    ("Top", "mail", "clothes", "rehmanpolanski_viking_tunic", 1.0, "", ARMS, ""),
    ("Legs", "trews", "clothes", "rehmanpolanski_viking_pants", 1.0, "cloth2", LEGS, ""),
    ("Legs", "wool", "clothes", "toigo_wool_pants", 1.0, "cloth2", LEGS, ""),
    ("Feet", "boots", "clothes", "rehmanpolanski_viking_boots", 0.6, "leather", ("Feet",), ""),
    ("Feet", "shoes", "clothes", "toigo_ankle_boots_male", 0.6, "leather", ("Feet",), ""),
]
WOMAN = HOODS + [
    ("Hair", "bun", "hair", "rehmanpolanski_hair_bun_brown", 1.0, "hair", (), ""), ("Hair", "braids", "hair", "braid01", 1.0, "hair", (), ""),
    ("Hair", "long", "hair", "long01", 1.0, "hair", (), ""), ("Hair", "short", "hair", "ponytail01", 1.0, "hair", (), ""),
    ROBE, ("Top", "smock", "clothes", "wdg_mycenaean_tunic", 1.0, "cloth", ("Torso",), "over"),
    ("Top", "wool", "clothes", "toigo_fisherman_sweater", 1.0, "cloth", ARMS, "tuck"),
    ("Legs", "skirt", "clothes", "toigo_long_full_skirt", 1.0, "cloth2", ("Thighs",), "skirt flat"),
    ("Legs", "wool", "clothes", "toigo_wool_pants", 1.0, "cloth2", LEGS, ""),
    ("Feet", "shoes", "clothes", "toigo_ankle_boots_female", 0.6, "leather", ("Feet",), ""),
]
# the tavern's dwarves: the man's wardrobe without the robe, and three beards grown from the one fitted beard that is
# thick from every side (tufts, not one sheet): grow(). "seat": they sit all night (seat_weights())
DWARF = [p[:7] + (p[7] + " seat",) if p[0] in ("Top", "Legs") else p for p in MAN if p is not ROBE and p[:2] != ("Beard", "long")] + [
    ("Beard", n, "clothes", "wdg_scruffy_beard", 1.0, "hair", (), "grow") for n in ("big", "long", "fork")]
# a grown beard's layers: (its own length added at the tip, how much broader there, how forked: 1 = the middle not grown)
GROW = {"big": [(1.3, 0.5, 0.0), (0.7, 0.55, 0.0), (0.2, 0.4, 0.0)], "long": [(2.3, 0.15, 0.0), (1.2, 0.3, 0.0), (0.4, 0.4, 0.0)],
        "fork": [(1.7, 0.3, 1.0), (0.6, 0.4, 0.0)]}
CHILD = [p for p in MAN if p[0] not in ("Beard",) and p[1] not in ("mail", "tail", "crop")] + [
    ("Hair", "braids", "hair", "braid01", 1.0, "hair", (), ""),
    ("Legs", "skirt", "clothes", "toigo_long_full_skirt", 1.0, "cloth2", ("Thighs",), "skirt flat")]
# a dwarf's build (a weight past 1 carries the target further than MakeHuman's own slider)
DWARF_BUILD = {"legs/upperlegs-height-decr": 1.0, "legs/lowerlegs-height-decr": 1.0, "head/head-scale-horiz-incr": 1.4, "head/head-scale-vert-incr": 1.4,
               "head/head-scale-depth-incr": 1.4, "torso/measure-shoulder-dist-incr": 0.9, "torso/torso-scale-horiz-incr": 0.9, "torso/torso-vshape-incr": 0.5,
               "hands/l-hand-scale-incr": 1.0, "hands/r-hand-scale-incr": 1.0, "neck/measure-neck-circ-incr": 1.0, "neck/neck-scale-vert-decr": 1.0,
               "stomach/stomach-pregnant-incr": 0.25, "feet/l-foot-scale-incr": 0.8, "feet/r-foot-scale-incr": 0.8}
BODIES = {
    "man": {"macro": {"gender": 1.0, "age": 0.58, "muscle": 0.58, "weight": 0.56}, "skin": "middleage_caucasian_male", "pieces": MAN,
            "skins": {"beard": "jartur69_middleage_slavic_male_with_genitals_and_beard"}},
    "woman": {"macro": {"gender": 0.0, "age": 0.55, "muscle": 0.45, "weight": 0.54}, "skin": "middleage_caucasian_female", "pieces": WOMAN},
    "oldman": {"macro": {"gender": 1.0, "age": 0.9, "muscle": 0.4, "weight": 0.5}, "skin": "old_caucasian_male", "pieces": MAN,
               "skins": {"beard": "jartur69_old_slavic_male_with_genitals_and_beard"}},
    "oldwoman": {"macro": {"gender": 0.0, "age": 0.9, "muscle": 0.35, "weight": 0.55}, "skin": "old_caucasian_female", "pieces": WOMAN},
    "child": {"macro": {"gender": 0.5, "age": 0.19, "muscle": 0.4, "weight": 0.45}, "skin": "young_caucasian_male", "pieces": CHILD},
    # (9 Dec) a second face and build of each grown body, so a street is not one face: other proportions, other features
    # (MakeHuman's detail targets), another photographed skin. folk_model.gd body_of() gives it to every other villager (by seed).
    "man_b": {"macro": {"gender": 1.0, "age": 0.46, "muscle": 0.7, "weight": 0.72}, "skin": "young_caucasian_male2", "pieces": MAN,
              "skins": {"beard": "jartur69_middleage_slavic_male_with_genitals_and_beard"},
              "targets": {"head/head-scale-horiz-incr": 0.5, "chin/chin-width-incr": 0.7, "chin/chin-jaw-drop-incr": 0.3, "head/head-fat-incr": 0.4,
                          "nose/nose-flaring-incr": 0.5, "nose/nose-compression-compress": 0.4, "eyebrows/eyebrows-trans-down": 0.5}},
    "woman_b": {"macro": {"gender": 0.0, "age": 0.4, "muscle": 0.5, "weight": 0.66}, "skin": "young_caucasian_female2", "pieces": WOMAN,
                "targets": {"head/head-scale-horiz-incr": 0.35, "chin/chin-width-incr": 0.35, "head/head-fat-incr": 0.3, "nose/nose-flaring-incr": 0.3,
                            "cheek/l-cheek-volume-incr": 0.5, "cheek/r-cheek-volume-incr": 0.5}},
    "oldman_b": {"macro": {"gender": 1.0, "age": 0.82, "muscle": 0.5, "weight": 0.66}, "skin": "onlytheghosts_old_eurasian_male", "pieces": MAN,
                 "skins": {"beard": "jartur69_old_slavic_male_with_genitals_and_beard"},
                 "targets": {"head/head-fat-incr": 0.5, "chin/chin-width-incr": 0.5, "nose/nose-flaring-incr": 0.6, "eyebrows/eyebrows-trans-down": 0.6,
                             "eyes/l-eye-bag-incr": 0.8, "eyes/r-eye-bag-incr": 0.8}},
    "oldwoman_b": {"macro": {"gender": 0.0, "age": 0.86, "muscle": 0.3, "weight": 0.38}, "skin": "onlytheghosts_old_eurasian_female", "pieces": WOMAN,
                   "targets": {"head/head-fat-decr": 0.5, "cheek/l-cheek-volume-decr": 0.6, "cheek/r-cheek-volume-decr": 0.6, "chin/chin-width-decr": 0.4,
                               "nose/nose-compression-compress": 0.3, "mouth/mouth-angles-down": 0.6}},
    # (9 Dec) and a third (_c) of each: a lean, long-faced build for the men, a slight and a soft one for the women; folk_model.gd
    # body_of() deals the three faces by seed, so one in three neighbours, not one in two, wears the same face.
    "man_c": {"macro": {"gender": 1.0, "age": 0.52, "muscle": 0.3, "weight": 0.34}, "skin": "toigo_light_skin_male_freckles", "pieces": MAN,
              "skins": {"beard": "jartur69_middleage_slavic_male_with_genitals_and_beard"},
              "targets": {"head/head-oval": 0.6, "head/head-scale-vert-incr": 0.3, "chin/chin-prominent-incr": 0.6, "chin/chin-height-incr": 0.4,
                          "nose/nose-hump-incr": 0.5, "nose/nose-scale-vert-incr": 0.4, "nose/nose-point-down": 0.3,
                          "cheek/l-cheek-bones-incr": 0.4, "cheek/r-cheek-bones-incr": 0.4, "mouth/mouth-scale-horiz-decr": 0.3,
                          "ears/l-ear-scale-incr": 0.4, "ears/r-ear-scale-incr": 0.4}},
    "woman_c": {"macro": {"gender": 0.0, "age": 0.62, "muscle": 0.3, "weight": 0.4}, "skin": "darthfurby_caucasian_female", "pieces": WOMAN,
                "targets": {"head/head-oval": 0.5, "nose/nose-point-up": 0.5, "nose/nose-scale-horiz-decr": 0.4, "eyes/l-eye-scale-incr": 0.4,
                            "eyes/r-eye-scale-incr": 0.4, "mouth/mouth-lowerlip-volume-incr": 0.5, "mouth/mouth-scale-horiz-incr": 0.3,
                            "cheek/l-cheek-bones-incr": 0.5, "cheek/r-cheek-bones-incr": 0.5, "chin/chin-height-decr": 0.3}},
    "oldman_c": {"macro": {"gender": 1.0, "age": 0.95, "muscle": 0.45, "weight": 0.3}, "skin": "old_asian_male", "pieces": MAN,
                 "skins": {"beard": "jartur69_old_slavic_male_with_genitals_and_beard"},
                 "targets": {"head/head-invertedtriangular": 0.4, "cheek/l-cheek-volume-decr": 0.7, "cheek/r-cheek-volume-decr": 0.7,
                             "nose/nose-hump-incr": 0.7, "nose/nose-scale-vert-incr": 0.5, "chin/chin-prominent-incr": 0.5,
                             "ears/l-ear-scale-incr": 0.7, "ears/r-ear-scale-incr": 0.7, "eyes/l-eye-bag-incr": 0.5, "eyes/r-eye-bag-incr": 0.5}},
    "oldwoman_c": {"macro": {"gender": 0.0, "age": 0.92, "muscle": 0.3, "weight": 0.62}, "skin": "old_asian_female", "pieces": WOMAN,
                   "targets": {"head/head-round": 0.5, "head/head-fat-incr": 0.4, "cheek/l-cheek-volume-incr": 0.4, "cheek/r-cheek-volume-incr": 0.4,
                               "nose/nose-flaring-incr": 0.3, "chin/chin-width-incr": 0.3, "mouth/mouth-angles-down": 0.3,
                               "eyes/l-eye-bag-incr": 0.5, "eyes/r-eye-bag-incr": 0.5}},
    # (9 Dec) the tavern's dwarves (core/npc/dwarf_rig.gd): a broad man with a large head and hands, the legs shortened past what
    # MakeHuman's own targets reach ("legs": the thigh and shin left, m: short_legs()); two faces, heavy brows the beard's
    # colour ("brows"), no lashes ("skip"), the hair lifted clear of the large head ("scalp", m: clear_scalp()).
    "dwarf": {"macro": {"gender": 1.0, "age": 0.62, "muscle": 0.9, "weight": 0.85, "proportions": 0.3}, "skin": "middleage_caucasian_male", "pieces": DWARF,
              "skins": {"beard": "jartur69_middleage_slavic_male_with_genitals_and_beard"}, "legs": (0.225, 0.2), "brows": "eyebrow009", "skip": ("Lashes",), "scalp": 0.006,
              "made": ("helm", "cap", "apron", "nape"),
              "targets": dict(DWARF_BUILD, **{"nose/nose-volume-incr": 1.0, "nose/nose-scale-horiz-incr": 0.8, "nose/nose-flaring-incr": 0.6, "nose/nose-scale-vert-incr": 0.3,
                                              "eyebrows/eyebrows-trans-down": 1.0, "eyebrows/eyebrows-trans-forward": 0.8, "eyes/l-eye-scale-decr": 0.6, "eyes/r-eye-scale-decr": 0.6,
                                              "eyes/l-eye-height2-decr": 0.5, "eyes/r-eye-height2-decr": 0.5, "cheek/l-cheek-bones-incr": 0.6, "cheek/r-cheek-bones-incr": 0.6,
                                              "chin/chin-width-incr": 0.8, "chin/chin-bones-incr": 0.7, "head/head-square": 0.6, "head/head-age-incr": 0.5,
                                              "forehead/forehead-scale-vert-decr": 0.5})},
    "dwarf_b": {"macro": {"gender": 1.0, "age": 0.84, "muscle": 0.8, "weight": 0.95, "proportions": 0.3}, "skin": "old_caucasian_male", "pieces": DWARF,
                "skins": {"beard": "jartur69_old_slavic_male_with_genitals_and_beard"}, "legs": (0.225, 0.2), "brows": "eyebrow009", "skip": ("Lashes",), "scalp": 0.006,
                "made": ("helm", "cap", "apron", "nape"),
                "targets": dict(DWARF_BUILD, **{"nose/nose-volume-incr": 1.0, "nose/nose-hump-incr": 0.6, "nose/nose-point-down": 0.5, "nose/nose-width2-incr": 0.6,
                                                "eyebrows/eyebrows-trans-down": 1.0, "eyebrows/eyebrows-trans-forward": 0.6, "head/head-fat-incr": 0.6, "head/head-round": 0.4,
                                                "eyes/l-eye-bag-incr": 0.7, "eyes/r-eye-bag-incr": 0.7, "eyes/l-eye-scale-decr": 0.5, "eyes/r-eye-scale-decr": 0.5,
                                                "ears/l-ear-scale-incr": 0.6, "ears/r-ear-scale-incr": 0.6, "stomach/stomach-pregnant-incr": 0.45})},
}
# the pieces made in the script, by name: (piece, picture, tint, alpha cut, flags). "nape": the long hair's lower part, under a hat.
MADE = {"helm": ("Hat_helm", "iron_helm", "", False, ""), "cap": ("Hat_cap", "wool_cap", "cloth2", False, ""),
        "apron": ("Top_apron", "linen_apron", "linen", False, "skirt"), "nape": ("Hair_nape", "long01", "hair", True, "")}
EYES = "grey"                 # MakeHuman's eye picture (eyes/materials/<EYES>_eye.png)
BODY_RATIO = 0.5              # the body's triangles kept (head and hands hold theirs: BODY_KEEP)
BODY_KEEP = ("head", "jaw", "lid_l", "lid_r", "hand_l", "hand_r")
# the skin, cut where clothes end: the game draws the regions an outfit leaves bare (nothing pokes through cloth)
REGION = {"head": "Head", "jaw": "Head", "lid_l": "Head", "lid_r": "Head", "neck_01": "Head", "spine_01": "Torso",
          "spine_02": "Torso", "spine_03": "Torso", "clavicle": "Torso", "upperarm": "UpperArms", "lowerarm": "Forearms",
          "hand": "Hands", "thumb": "Hands", "index": "Hands", "middle": "Hands", "ring": "Hands", "pinky": "Hands",
          "pelvis": "Thighs", "Root": "Thighs", "thigh": "Thighs", "calf": "Shins", "foot": "Feet", "ball": "Feet"}
DATA = os.path.join(os.environ["UMBRAL_FOLK_OUT"], "folk_data.gd") if os.environ.get("UMBRAL_FOLK_OUT") else os.path.join(ROOT, "core", "life", "village", "folk_data.gd")
TEX = "folk_tex"              # the pictures' folder beside the models: one file per asset, shared by every body
WRIST_UNDER = 0.035           # the hand's skin starts this far up the forearm (m): two centimetres under the shortest wool cuff
YOKE_IN = 0.006               # the yoke's lowest part pressed into the body (m)


def mpfb():
    bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")
    from bl_ext.blender_org.mpfb.services.humanservice import HumanService
    from bl_ext.blender_org.mpfb.services.locationservice import LocationService
    from bl_ext.blender_org.mpfb.services.targetservice import TargetService
    return HumanService, TargetService, LocationService


def asset(user, folder, name, ext=".mhclo"):
    d = os.path.join(user, folder, name)
    return os.path.join(d, next(f for f in sorted(os.listdir(d)) if f.endswith(ext)))


def cube(h, group):
    """The middle of one of the base mesh's joint cubes."""
    g = h.vertex_groups[group].index
    pts = [v.co for v in h.data.vertices if any(x.group == g and x.weight > 0.5 for x in v.groups)]
    return sum(pts, Vector()) / len(pts)


def face_bones(h, arm, data_dir):
    """A jaw and two upper eyelids on the game rig, weighted as MakeHuman's default rig weights them (the game rig's
    whole face rides the head). Done before any asset is fitted, so a beard and the lower teeth take the jaw with them."""
    std = os.path.join(data_dir, "rigs", "standard")
    rig = json.load(open(os.path.join(std, "rig.default.json")))
    wts = json.load(open(os.path.join(std, "weights.default.json")))["weights"]

    def under(top):
        out = []
        for b in rig:
            p = b
            while p:
                if p == top:
                    out.append(b)
                    break
                p = rig[p].get("parent")
        return out
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    made = {"jaw": (cube(h, "joint-mouth"), h.data.vertices[991].co.copy(), under("jaw"))}
    for s, S in (("l", "L"), ("r", "R")):
        made["lid_" + s] = (cube(h, "joint-%s-eye" % s), cube(h, "joint-%s-upperlid" % s), ["orbicularis03." + S])
    for name, (head, tail, _src) in made.items():
        b = eb.new(name)
        b.head, b.tail, b.parent = head, tail, eb["head"]
    bpy.ops.object.mode_set(mode="OBJECT")
    hg = h.vertex_groups["head"]
    for name, (_h, _t, src) in made.items():
        tot = {}
        for b in src:
            for vi, w in wts.get(b, []):
                tot[vi] = tot.get(vi, 0.0) + w
        g = h.vertex_groups.new(name=name)
        for vi, w in tot.items():
            w = min(w, 1.0)
            g.add([vi], w, "REPLACE")
            hg.add([vi], w, "SUBTRACT")


def short_legs(h, thigh, shin):
    """A dwarf's legs: the base mesh (its joint cubes and helpers with it, so the rig and every fitted piece follow) pressed
    down below the crotch until the thigh and the shin are that long (m, joint to joint), eased where the scale changes; the
    feet stay as they are, the soles on the ground. MakeHuman's leg-height targets stop at about three quarters and fold
    the knee when pushed further."""
    g = h.vertex_groups["body"].index
    body = [v for v in h.data.vertices if any(x.group == g and x.weight > 0.5 for x in v.groups)]
    z0 = min(v.co.z for v in body)
    hip, knee, ank = (cube(h, "joint-l-" + n).z for n in ("upper-leg", "knee", "ankle"))
    crotch = min(v.co.z for v in body if abs(v.co.x) < 0.012 and v.co.z > knee)
    up = (thigh - (hip - crotch)) / (crotch - knee)
    low = shin / (knee - ank)
    zs = np.arange(z0, crotch + 0.2, 0.001)

    def step(at, w=0.025):
        t = np.clip((zs - (at - w)) / (2.0 * w), 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)
    scale = 1.0 + (low - 1.0) * step(ank + 0.035) + (up - low) * step(knee) + (1.0 - up) * step(crotch - 0.01)
    to = np.concatenate(([0.0], np.cumsum(scale[:-1]) * 0.001))
    for v in h.data.vertices:
        z = v.co.z
        v.co.z = float(np.interp(z, zs, to)) if z < zs[-1] else to[-1] + (z - zs[-1])


def bvh_of(objs):
    vs, fs = [], []
    for u in objs:
        n = len(vs)
        vs += [v.co.copy() for v in u.data.vertices]
        fs += [[n + i for i in p.vertices] for p in u.data.polygons]
    return BVHTree.FromPolygons(vs, fs)


def lay_back(o, bvh, top, gap=0.012):
    """Long hair lies on the back: below `top` (the nape) every vertex that stands off what is under it (the skin and the
    tops worn) is drawn back onto it, eased in over six centimetres (the dwarves' broad backs left a fan of hair standing off)."""
    for v in o.data.vertices:
        e = min(1.0, max(0.0, (top - v.co.z) / 0.06))
        hit = bvh.ray_cast(Vector((v.co.x, 1.0, v.co.z)), Vector((0, -1, 0)))[0] if e > 0.0 else None
        if hit is not None and v.co.y > hit.y + gap:
            v.co.y += (hit.y + gap - v.co.y) * e * e * (3.0 - 2.0 * e)


def grow(o, under, root, layers, chest, lip, ear_top, head_y):
    """A dwarf's beard from a fitted one: below `root` (the lip line) its lower edge is drawn down all the way round the
    jaw, deepest under the chin (a bib from ear to ear, not a tongue off the chin), broadened toward the tip, once a
    layer (GROW; the layers lie one over the other, the longest outermost), laid back onto what is worn under it, and
    its lower part given to the chest's bone, so the tip stays on the chest when the head turns."""
    bvh = bvh_of(under)
    bm = bmesh.new()
    src = o.data.copy()
    xm = max(abs(v.co.x) for v in src.vertices)
    edge = np.zeros(int(xm / 0.01) + 2)                         # how deep the beard's edge hangs, by |x| (1 cm bins)
    for v in src.vertices:
        b = int(abs(v.co.x) / 0.01)
        edge[b] = max(edge[b], root - v.co.z)
    edge = np.maximum(np.maximum(edge, np.roll(edge, 1)), 0.02)
    ceil = {}                                                   # the fitted beard's top by |x| (1 cm bins): its upper edge is ruled across the cheeks
    for v in src.vertices:
        b = int(abs(v.co.x) / 0.01)
        ceil[b] = max(ceil.get(b, -9.0), v.co.z)
    for i, (g, wide, fork) in enumerate(layers):
        me = src.copy()
        for v in me.vertices:
            d = root - v.co.z
            if d <= 0.0:
                continue
            x = abs(v.co.x)
            own = float(edge[int(x / 0.01)])
            tip = edge[0] * (1.0 + g) * (1.0 - 0.5 * (x / xm) ** 1.5) * (1.0 - 0.45 * fork * max(0.0, 1.0 - x / 0.04))
            t = min(1.0, d / own)
            t = t * t * (3.0 - 2.0 * t)
            d += t * max(0.0, tip - own)
            v.co.z = root - d
            v.co.x *= 1.0 + wide * min(1.0, d / tip)
            hit = bvh.ray_cast(Vector((v.co.x, -1.0, v.co.z)), Vector((0, 1, 0)))[0]
            if hit is not None:
                lie = hit.y - 0.008 - 0.007 * (len(layers) - 1 - i)
                fall = min(1.0, max(0.0, (d - 0.04) / 0.14))
                v.co.y = min(v.co.y + (lie - v.co.y) * fall * fall * (3.0 - 2.0 * fall), lie)
        for v in me.vertices:                                   # (the top centimetre of each lock drops by an amount of its own: a ragged edge, not a ruled one)
            t = (v.co.z - (ceil.get(int(abs(v.co.x) / 0.01), 9.0) - 0.012)) / 0.012
            if t > 0.0:
                v.co.z -= 0.014 * smooth(t) * ((int(v.co.x * 997) * 73856093 ^ int(v.co.y * 991) * 19349663 ^ int(v.co.z * 983) * 83492791) % 1000) / 1000.0
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    n0 = len(bm.verts)
    chin_patch(bm, bvh, o.data.uv_layers.active.name, lip)
    n1 = len(bm.verts)
    side_patch(bm, bvh, o.data.uv_layers.active.name, root, ear_top, head_y)
    n2 = len(bm.verts)
    core_mass(bm, bvh, o.data.uv_layers.active.name, min(root, min(v.co.z for v in lip.data.vertices) - 0.02))
    yc = -0.05                                                 # (the head's axis, front to back)

    def out(co):
        return (Vector((co.x, co.y - yc, 0.0)).normalized() + Vector((0.0, 0.0, -0.35))).normalized()
    # every card wound to face out: Godot lights a two-sided card's back with its normal turned, so an inward-wound one (the
    # chin patch, ~8 % of the locks: measured in the glTF, 9 Dec) was lit from behind, by the portrait's blue rim light
    bm.normal_update()
    for f in bm.faces:
        if f.normal.dot(out(f.calc_center_median())) < 0.0:
            f.normal_flip()
    bm.to_mesh(o.data)
    bm.free()
    jaw = o.vertex_groups.get("jaw") or o.vertex_groups.new(name="jaw")
    jaw.add(list(range(n0, n1)) + list(range(n2, len(o.data.vertices))), 1.0, "REPLACE")
    (o.vertex_groups.get("head") or o.vertex_groups.new(name="head")).add(list(range(n1, n2)), 1.0, "REPLACE")      # (the sideburns stay with the skull when the jaw opens)
    bpy.data.meshes.remove(src)
    cg = o.vertex_groups.get(chest) or o.vertex_groups.new(name=chest)
    for v in o.data.vertices:
        w = min(0.85, max(0.0, (root - v.co.z - 0.09) / 0.12))
        if w > 0.0:
            for gr in v.groups:
                gr.weight *= 1.0 - w
            cg.add([v.index], w, "ADD")
    # ...and given a back of its own, its normal out too (the game draws the beard one-sided: folk_model.gd), so a lock seen
    # from behind at the jaw's sides is lit as the mass it lies in, not from the far side
    n = len(o.data.vertices)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    back = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:])["geom"]
    bmesh.ops.reverse_faces(bm, faces=[g for g in back if isinstance(g, bmesh.types.BMFace)])
    bm.to_mesh(o.data)
    bm.free()
    for m in o.data.materials:
        m.use_backface_culling = True                          # (glTF doubleSided false)
    o.data.normals_split_custom_set_from_vertices([         # (shaded as one soft mass: every lock lit as its own read as a heap of leaves)
        (v.normal * (0.4 if v.index < n else -0.4) + out(v.co) * 0.6).normalized() for v in o.data.vertices])


def chin_patch(bm, bvh, uv, tash):
    """The grown beard's chin: the fitted beard stops at the chin's underside and leaves a bare strip between the moustache
    and its first tuft (the critic, 10 Dec: the chin shows bald). A patch is laid on the face from the moustache's lowest point to
    there (one tuft's depth off the skin, the picture's dense middle for its UVs, the jaw's weights from the face under it),
    joined to the beard."""
    top = min(v.co.z for v in tash.data.vertices) + 0.004          # (the moustache's own tufts hang over the patch's first row)
    nu, nv = 16, 8
    fl = {}
    for j in range(nv + 1):
        for i in range(nu + 1):
            f, g = i / nu * 2.0 - 1.0, j / nv
            z = top - 0.062 * g - 0.009 * abs(math.sin(5.1 * i + 0.7)) * (1.0 - g)      # (a ragged upper edge: no ruled line under the lip)
            x = f * (0.040 + 0.032 * g)
            hit = bvh.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)))[0]
            fl[(i, j)] = Vector((x, (hit.y - 0.008) if hit is not None else -0.17, z))
    vs = {k: bm.verts.new(c) for k, c in fl.items()}
    layer = bm.loops.layers.uv[uv]
    for j in range(nv):
        for i in range(nu):
            f = bm.faces.new((vs[(i, j)], vs[(i + 1, j)], vs[(i + 1, j + 1)], vs[(i, j + 1)]))
            for lp in f.loops:                                      # (the strands' region: the picture's dense part, the strands running down)
                k = next(c for c, v in vs.items() if v is lp.vert)
                lp[layer].uv = (0.03 + 0.5 * k[0] / nu, 0.93 - 0.43 * k[1] / nv)


def core_mass(bm, bvh, uv, z_top, rows=12, cols=10, inner=0.007):
    """The beard's under-layer (the critic, 10 Dec: a light patch through the helm dwarf's beard, a ragged hole at its foot, mail
    and skin showing between locks): one card of strands from `z_top` (under the moustache) down to 80 % of the locks' own depth at
    each width, as wide as the locks are at each depth, laid on what is under the beard (`inner` off it, nearer than every lock),
    its picture's soft sides, top and tips for its edges, so where the locks part there is hair behind them."""
    deep, wide = {}, {}
    for v in bm.verts:
        d = z_top - v.co.z
        if d > 0.01:
            bx, bd = int(abs(v.co.x) / 0.015), int(d / 0.02)
            deep[bx] = max(deep.get(bx, 0.0), d)
            wide[bd] = max(wide.get(bd, 0.0), abs(v.co.x))
    if not deep:
        return
    w_all = 0.92 * max(wide.values())

    def depth_at(x):
        b = int(x / 0.015)
        return 0.80 * max(deep.get(k, 0.0) for k in (b - 1, b, b + 1))

    def width_at(d):
        b = int(d / 0.02)
        return 0.92 * max(wide.get(k, 0.0) for k in (b - 1, b, b + 1))
    xs, zs = [], []
    for i in range(-cols, cols + 1):
        u = i / cols
        dc = max(0.03, depth_at(abs(u) * w_all))
        xs.append([u * width_at(0.01 + j / rows * (dc - 0.01)) for j in range(rows + 1)])
        top = z_top - 0.012 * abs(math.sin(2.7 * i + 1.3))      # (its top edge undulates: no ruled line across the cheeks)
        zs.append([top - 0.01 - j / rows * (dc - 0.01) for j in range(rows + 1)])
    ys = [[None] * (rows + 1) for _ in xs]
    for i in range(len(xs)):
        for j in range(rows + 1):
            hit = bvh.ray_cast(Vector((xs[i][j], -1.0, zs[i][j])), Vector((0, 1, 0)))[0]
            ys[i][j] = None if hit is None else hit.y - inner
    for j in range(rows + 1):                                   # (a ray that found nothing takes its neighbour's depth in the row, or the row above's)
        have = [i for i in range(len(xs)) if ys[i][j] is not None]
        for i in range(len(xs)):
            if ys[i][j] is None:
                ys[i][j] = ys[min(have, key=lambda k: abs(k - i))][j] if have else (ys[i][j - 1] if j else -0.17)
    layer = bm.loops.layers.uv[uv]
    vs = {(i, j): bm.verts.new(Vector((xs[i][j], ys[i][j], zs[i][j]))) for i in range(len(xs)) for j in range(rows + 1)}
    for i in range(len(xs) - 1):
        for j in range(rows):
            f = bm.faces.new((vs[(i, j)], vs[(i + 1, j)], vs[(i + 1, j + 1)], vs[(i, j + 1)]))
            for lp in f.loops:
                k = next(c for c, v in vs.items() if v is lp.vert)
                lp[layer].uv = (0.03 + 0.5 * k[0] / (len(xs) - 1), 1.0 - 0.9 * k[1] / rows)      # (down to the picture's tips: a ragged end, not a cut across the strands)


def ear_front(bvh, z, s, y0, y1, step=0.004):
    """The y of the ear's front edge at height z on side s: walking back from y0, the first place the head's side steps out."""
    prev, y = None, y0
    while y < y1:
        hit = bvh.ray_cast(Vector((s * 0.6, y, z)), Vector((-s, 0.0, 0.0)))[0]
        if hit is not None:
            if prev is not None and abs(hit.x) - prev > 0.007:
                return y
            prev = abs(hit.x)
        y += step
    return None


def side_patch(bm, bvh, uv, root, top, head_y):
    """Sideburns (the critic, 10 Dec: the beard ends at the cheek in a vertical cut, a strip of skin before the ear): a strip each
    side from the ear's top down along the ear's front edge to the lip line, where the beard's cheek begins, laid on the skin."""
    layer = bm.loops.layers.uv[uv]
    nv, nu = 8, 3
    for s in (1.0, -1.0):
        vs = {}
        for j in range(nv + 1):
            g = j / nv
            z = top + (root + 0.02 - top) * g
            ye = ear_front(bvh, z, s, head_y - 0.10, head_y + 0.04)
            ye = head_y - 0.025 if ye is None else ye
            for i in range(nu + 1):
                y = ye + 0.004 - (0.016 + 0.020 * g) * i / nu
                hit = bvh.ray_cast(Vector((s * 0.6, y, z)), Vector((-s, 0.0, 0.0)))[0]
                vs[(i, j)] = bm.verts.new(Vector((hit.x + s * 0.005 if hit is not None else s * 0.09, y, z)))
        for j in range(nv):
            for i in range(nu):
                f = bm.faces.new((vs[(i, j)], vs[(i + 1, j)], vs[(i + 1, j + 1)], vs[(i, j + 1)]))
                for lp in f.loops:
                    k = next(c for c, v in vs.items() if v is lp.vert)
                    lp[layer].uv = (0.03 + 0.5 * k[0] / nu, 1.0 - 0.55 * k[1] / nv)


def blur(a, sigma):
    """A gaussian blur by the Fourier transform (it wraps at the edges: a tile stays a tile)."""
    f = np.fft.fftfreq(a.shape[0])[:, None] ** 2 + np.fft.fftfreq(a.shape[1])[None, :] ** 2
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2.0 * (math.pi * sigma) ** 2 * f)).real


def beard_picture(path, seed=7, size=1024):
    """The dwarf beard's picture. The fitted beard is a pile of cards, each a lock (2-3 cm wide, one picture to a card: UVs 0..0.558
    across, 0..1 down) and the picture it came with draws each lock as a teardrop, so a beard read as a heap of leaves. This is a
    card full of fine strands instead (each a thin wavy line down, its length and shade its own, a few strands wide a shade
    lighter or darker, darker at the root, thinning to nothing at the tip, soft at the sides), so overlapping cards read as one
    mass of hair with a ragged edge. Solid inside (alpha cut: a thin strand alone would vanish with the mip levels). PNG; the
    grey is tinted by the dwarf's hair colour in the game."""
    rng = np.random.default_rng(seed)
    h = w = size
    cw = int(round(0.558 * w))                                   # the card's width in the picture
    n = 1500
    side = np.minimum(np.arange(cw), cw - 1 - np.arange(cw)) / (0.14 * cw)
    keep = np.clip(side, 0.0, 1.0) ** 1.5                        # strands start less often toward the card's sides
    x0 = rng.choice(cw, n, p=keep / keep.sum()).astype(np.float32)
    y0 = rng.uniform(-0.2, 0.25, n).astype(np.float32) * h
    end = (0.4 + 0.6 * rng.random(n).astype(np.float32)) * h * (0.9 + 0.1 * np.minimum(1.0, 1.4 * np.sin(np.pi * np.clip(x0 / cw, 0, 1))))     # (the tips: from 40 % down to the card's end, a few at it)
    length = end - y0
    steps = np.arange(0, h + 200, dtype=np.float32)[None, :]
    ph = rng.uniform(0, 6.28, n).astype(np.float32)[:, None]
    amp = rng.uniform(1.5, 7.0, n).astype(np.float32)[:, None]
    yy = y0[:, None] + steps
    xx = x0[:, None] + steps * ((x0 - cw / 2)[:, None] / 1500.0) + amp * np.sin(yy / rng.uniform(60, 220, n).astype(np.float32)[:, None] + ph)
    live = (steps < length[:, None]) & (yy >= 0) & (yy < h) & (xx >= 0) & (xx < cw)
    ix, iy = xx.round().astype(np.int32), np.clip(yy.round().astype(np.int32), 0, h - 1)
    lock = blur(rng.random((1, cw)).astype(np.float32), 4.0)[0]          # (a few strands wide: a lock a shade lighter or darker)
    lock = 0.88 + 0.16 * (lock - lock.mean()) / max(float(lock.std()), 1e-4)
    tone = (lock[np.clip(x0.astype(np.int32), 0, cw - 1)] * rng.uniform(0.4, 1.0, n).astype(np.float32))[:, None] * (0.78 + 0.22 * np.clip(yy / (0.3 * h), 0, 1))
    acc, col = np.zeros((h, w), np.float32), np.zeros((h, w), np.float32)
    for dx in (0, 1, 2):                                               # (a strand three pixels wide)
        k = (iy * w + np.clip(ix + dx, 0, w - 1))[live]
        np.add.at(acc.reshape(-1), k, 1.0)
        np.add.at(col.reshape(-1), k, np.broadcast_to(tone, live.shape)[live])
    cover = blur((acc > 0).astype(np.float32), 2.2) > 0.22            # (the strands' own tips stay ragged; gaps under 4 px close)
    soft = blur(col, 1.5) / np.maximum(blur(acc, 1.5), 1e-3)
    grey = np.where(acc > 0, col / np.maximum(acc, 1e-3), soft)
    out = np.empty((h, w, 4), np.float32)
    out[..., :3] = np.clip(np.where(cover, grey, 0.5), 0.0, 1.0)[..., None]
    out[..., 3] = cover.astype(np.float32)
    out = out[::-1]                                                  # (the picture's row 0 is its bottom)
    big = bpy.data.images.new("beard_dwarf", w, h, alpha=True)
    big.pixels.foreach_set(np.ascontiguousarray(out).ravel())
    big.filepath_raw = path
    big.file_format = "PNG"
    big.save()
    bpy.data.images.remove(big)


def clear_scalp(o, bvh, by):
    """The hair lifted clear of the head it is fitted to: where a strand lies in the skin or within `by` of it, it is
    moved out to that (a head shaped far from MakeHuman's own showed through its hair in patches)."""
    for v in o.data.vertices:
        at, n, _i, dist = bvh.find_nearest(v.co, 0.05)
        if at is not None and (v.co - at).dot(n) < by:
            v.co = at + n * by


def keep_body(o):
    """The base mesh without MakeHuman's helper geometry (joint cubes, the hair and skirt cages)."""
    g = o.vertex_groups["body"].index
    keep = {v.index for v in o.data.vertices if any(x.group == g and x.weight > 0.5 for x in v.groups)}
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def strip(o, bones):
    """Only the armature modifier and the bones' vertex groups stay."""
    for m in list(o.modifiers):
        if m.type != "ARMATURE":
            o.modifiers.remove(m)
    for g in list(o.vertex_groups):
        if g.name not in bones:
            o.vertex_groups.remove(g)


def decimate(o, ratio, keep=(), hold=1.0):
    """Fewer triangles where nobody looks; `keep` names bone groups whose vertices hold theirs (the face, the hands), `hold`
    how firmly (1: all of them, so a low ratio is paid by the trunk and legs alone: at 0.32 a foe's feet were gone)."""
    if ratio >= 0.999:
        return
    m = o.modifiers.new("dec", "DECIMATE")
    m.ratio = ratio
    if keep:
        g = o.vertex_groups.new(name="_dec")
        ks = {o.vertex_groups[k].index for k in keep if k in o.vertex_groups}
        for v in o.data.vertices:
            held = sum(x.weight for x in v.groups if x.group in ks)
            g.add([v.index], max(0.0, 1.0 - 2.0 * held * hold), "REPLACE")
        m.vertex_group = "_dec"
        m.vertex_group_factor = 4.0
    bpy.context.view_layer.objects.active = o
    while o.modifiers[0].name != "dec":
        bpy.ops.object.modifier_move_up(modifier="dec")
    bpy.ops.object.modifier_apply(modifier="dec")
    if "_dec" in o.vertex_groups:
        o.vertex_groups.remove(o.vertex_groups["_dec"])


def fill_pinholes(o, limit=8):
    """A garment's small holes closed: the sweater and the wool trousers come with a 4- or 5-edge hole (the centre of the chest,
    the fly: two pale specks in the game, the skin behind showing). Every boundary loop of at most `limit` edges is filled, the
    new faces' UVs the mean of the faces round the hole. Returns the number filled."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    uv = bm.loops.layers.uv.active
    seen, filled, comps = set(), 0, []
    for e0 in [e for e in bm.edges if e.is_boundary]:
        if e0.index in seen:
            continue
        comp, stack = [], [e0]
        seen.add(e0.index)
        while stack:
            e = stack.pop()
            comp.append(e)
            for v in e.verts:
                for e2 in v.link_edges:
                    if e2.is_boundary and e2.index not in seen:
                        seen.add(e2.index)
                        stack.append(e2)
        if len(comp) <= limit:
            comps.append(comp)
    for comp in comps:
        if not all(e.is_valid for e in comp):
            continue
        vs = list({v for e in comp for v in e.verts})
        near = [(a, b) for i, a in enumerate(vs) for b in vs[i + 1:] if (a.co - b.co).length < 0.003 and not any(set(e.verts) == {a, b} for e in comp)]
        if near:                                       # (a slit: two seam vertices a millimetre apart, the loop between them 3 cm long; a face filled in it
            bmesh.ops.weld_verts(bm, targetmap={near[0][0]: near[0][1]})      # lay its sliver's normal across both, a dark spot on the chest: the two are one vertex)
            filled += 1
            continue
        bm.faces.index_update()
        before = {f.index for f in bm.faces}
        made = bmesh.ops.holes_fill(bm, edges=comp, sides=limit)["faces"]
        if not made:
            continue
        bmesh.ops.recalc_face_normals(bm, faces=made)
        for f in made:
            f.smooth = True
            for lp in f.loops if uv is not None else ():
                us = [l2[uv].uv.copy() for l2 in lp.vert.link_loops if l2.face.index in before]
                if us:
                    lp[uv].uv = sum(us, mathutils.Vector((0.0, 0.0))) / len(us)
        bm.faces.index_update()
        filled += 1
    bm.to_mesh(o.data)
    bm.free()
    return filled


def skirt_weights(o, hip_z, half=0.10, calf=0.35):
    """A robe or long skirt hangs as one cloth: below the hips each vertex follows both legs by where it hangs between
    them (so the front does not split into two trouser legs), and the thighs more than the shins (the hem does not fly
    up behind a bent knee)."""
    def grp(n):
        return o.vertex_groups.get(n) or o.vertex_groups.new(name=n)
    side = {"l": [grp(n + "_l") for n in ("thigh", "calf", "foot", "ball")], "r": [grp(n + "_r") for n in ("thigh", "calf", "foot", "ball")]}
    ids = {k: [g.index for g in v] for k, v in side.items()}
    for v in o.data.vertices:
        if v.co.z > hip_z:
            continue
        w = {g.group: g.weight for g in v.groups}
        up = sum(w.get(ids[k][0], 0.0) for k in "lr")
        low = sum(w.get(i, 0.0) for k in "lr" for i in ids[k][1:])
        tot = up + low
        if tot < 1e-4:
            continue
        t = min(1.0, max(0.0, (v.co.x + half) / (2.0 * half)))
        t = t * t * (3.0 - 2.0 * t)                    # 1 = the left leg's (MakeHuman's left is +x)
        lo = low / tot * calf
        for k in "lr":
            for g in side[k]:
                g.remove([v.index])
        for k, share in (("l", t), ("r", 1.0 - t)):
            if share > 1e-4:
                side[k][0].add([v.index], tot * share * (1.0 - lo), "REPLACE")
                if lo > 1e-4:
                    side[k][1].add([v.index], tot * share * lo, "REPLACE")


SIT = math.radians(60.0)      # a seated dwarf's thighs from straight down (core/npc/dwarf_rig.gd SIT_PITCH: 30 degrees below the level: with his
                              # legs' real length the soles reach the floor only so, the toes turned down: FOOT_TOES)
SEAT_DROP = 0.078             # the bench's top under his hips' joints (0.077 m in the game, at 1.048 of the model), a little into its plank
OVER = 0.014                  # the plane the tops lie on, above the trousers' (m)
BENCH = (0.07, 0.17)          # the bench plank's depth ahead of the hips' joints (model m): the cloth lies flat to the first, free past the second


def hem_bones(arm):
    """A bone on each thigh whose length is "up" once that thigh is turned to sit, its head on the seat's plane: the game
    flattens it for a seated one (folk_model.gd build()), so the cloth under him lies on the bench (seat_weights()).
    A second pair a finger higher (OVER) is for what is worn over the trousers: both flattened onto one plane
    they crossed in a ragged line along the hip (the trousers' flaps over the tunic's hem). Standing they are the thigh.
    Returns ({thigh: (bone, head, up)} for what is next to the skin, the same for the tops)."""
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    out = ({}, {})
    for s in ("l", "r"):
        hip, knee = eb["thigh_" + s].head.copy(), eb["calf_" + s].head
        turn = SIT - math.atan2(hip.y - knee.y, hip.z - knee.z)          # (the front is -y)
        up = Vector((0.0, -math.sin(turn), math.cos(turn)))
        for tier, (name, drop) in enumerate((("%sHem" % ("Left" if s == "l" else "Right"), SEAT_DROP),
                                             ("%sHemTop" % ("Left" if s == "l" else "Right"), SEAT_DROP - OVER))):
            b = eb.new(name)
            b.head = hip - up * drop
            b.tail = b.head + up * 0.1
            b.parent = eb["thigh_" + s]
            out[tier]["thigh_" + s] = (name, b.head.copy(), up)
    bpy.ops.object.mode_set(mode="OBJECT")
    return out


def seat_weights(o, hems):
    """What a thigh carries below the seat's plane (a tunic's back hem, a trouser's seat) is its hem bone's: turned
    forward with a seated one's thighs it went down through the bench. Only over the plank (BENCH): past its front edge the
    thigh hangs free, the cloth eased from flat to free between the two depths."""
    for leg, (name, head, up) in hems.items():
        src = o.vertex_groups.get(leg)
        if src is None:
            continue
        move = []
        for v in o.data.vertices:
            if (v.co - head).dot(up) >= 0.0:
                continue
            t = min(1.0, max(0.0, (BENCH[1] - (head.y - v.co.y)) / (BENCH[1] - BENCH[0])))      # (the front is -y)
            move += [(v.index, g.weight, t * t * (3.0 - 2.0 * t)) for g in v.groups if g.group == src.index]
        dst = o.vertex_groups.new(name=name)
        for vi, w, t in move:
            if t > 1e-3:
                dst.add([vi], w * t, "REPLACE")
            if t < 0.999:
                src.add([vi], w * (1.0 - t), "REPLACE")
            else:
                src.remove([vi])


def girth(o, z0, z1, yc, by):
    """Move the cloth in (by < 0) or out from the body's axis between two heights, eased at both ends. A short top is
    tucked into the trousers or skirt (both lay at the same depth and crossed in a ragged line); a long one stands
    off what is worn under it. The skin under either is not drawn, so nothing shows through."""
    for v in o.data.vertices:
        t = min(1.0, max(0.0, (v.co.z - z0) / 0.04)) * min(1.0, max(0.0, (z1 - v.co.z) / 0.04))
        r = Vector((v.co.x, v.co.y - yc, 0.0))
        if t > 0.0 and r.length > 1e-4:
            v.co += r.normalized() * by * t * t * (3.0 - 2.0 * t)


def flare(o, z_hi, z_lo, yc, by):
    """A hem stood out from the body: nothing at `z_hi`, `by` (m) from `z_lo` down, along the way a smooth ease."""
    for v in o.data.vertices:
        t = min(1.0, max(0.0, (z_hi - v.co.z) / (z_hi - z_lo)))
        r = Vector((v.co.x, v.co.y - yc, 0.0))
        if t > 0.0 and r.length > 1e-4:
            v.co += r.normalized() * by * t * t * (3.0 - 2.0 * t)


def slim(o, arm, z0, z1, by):
    """The trousers' gather above the boots drawn in toward each leg's axis by `by` (eased at both ends): the dwarf's
    short tunic hangs to the knee, and the gathered cloth stood out through its hem as ragged flaps."""
    b = arm.data.bones
    for v in o.data.vertices:
        t = min(1.0, max(0.0, (v.co.z - z0) / 0.04)) * min(1.0, max(0.0, (z1 - v.co.z) / 0.04))
        if t <= 0.0:
            continue
        s = "l" if v.co.x > 0.0 else "r"
        hip, knee = b["thigh_" + s].head_local, b["calf_" + s].head_local
        k = min(1.0, max(0.0, (hip.z - v.co.z) / (hip.z - knee.z)))
        r = v.co - (hip + (knee - hip) * k)
        r.z = 0.0
        if r.length > 1e-4:
            v.co -= r.normalized() * by * t * t * (3.0 - 2.0 * t)


def tuck_under(o, skirt, yc, gap=0.004, cut=0.06):
    """A top worn with a skirt ends under it (the critic, 10 Dec: the tunic's hem showed through the skirt's folds in ragged
    drips, every woman): below the skirt's top every vertex of the top is drawn in to the skirt's inner face (a finger's width
    inside it, `gap`), eased in over a couple of centimetres, and the faces more than `cut` under the skirt's top are removed:
    what is left of the hem is inside the skirt, where no fold of it can reach."""
    me = skirt.data
    tree = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [list(p.vertices) for p in me.polygons])
    zk = max(v.co.z for v in me.vertices)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for dz in (0.012, 0.004, -0.004, -0.014):          # (rings of vertices at the skirt's rim: a long triangle between a vertex above it and one tucked below stuck out a tooth under the rim)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0.0, 0.0, zk + dz), plane_no=(0.0, 0.0, 1.0))
    bm.to_mesh(o.data)
    bm.free()
    arm = forearm_carried(o, "l") | forearm_carried(o, "r")        # (a long sleeve's cuff hangs at the hip's height in the A-pose: it is not the hem, 10 Dec F3: sleeves drawn in and cut off)
    for v in o.data.vertices:
        z = v.co.z
        t = smooth((zk + 0.012 - z) / 0.02)
        if t <= 0.0 or v.index in arm or abs(v.co.x) > 0.25:
            continue
        axis = Vector((0.0, yc, min(z, zk - 0.004)))
        d = Vector((v.co.x, v.co.y - yc, 0.0))
        r = d.length
        if r < 1e-4:
            continue
        d /= r
        hit = tree.ray_cast(axis, d, 1.0)[0]
        if hit is None:
            continue
        rk = (hit - axis).dot(d)
        to = max(min(r, rk - gap), 0.04)
        v.co = Vector((0.0, yc, z)) + d * (r + (to - r) * t)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if max(v.co.z for v in f.verts) < zk - cut
                               and not any(v.index in arm or abs(v.co.x) > 0.25 for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def clear_legs(o, legs, yc, z_hi, z_lo, gap=0.006):
    """A tunic over trousers stands off the legs (the critic, 10 Dec: a thigh and a knee came through the front of the hem):
    below `z_hi` each vertex of the top is moved out to at least the legs' reach in its direction (the support of both
    legs' slice at its height, plus `gap`: the hem hangs over both thighs like a drape, not between them), the effect
    coming in over the 8 cm under `z_hi`. `z_lo`: nothing below it is looked at (the hem's lowest part)."""
    P = np.array([(v.co.x, v.co.y - yc, v.co.z) for v in legs.data.vertices], np.float64)
    moved = 0
    for v in o.data.vertices:
        z = v.co.z
        w = smooth((z_hi - z) / 0.08)
        if w <= 0.0 or z < z_lo:
            continue
        near = P[np.abs(P[:, 2] - z) < 0.025]
        d = np.array([v.co.x, v.co.y - yc])
        r = float(np.hypot(*d))
        if len(near) == 0 or r < 1e-4:
            continue
        d /= r
        need = float((near[:, :2] @ d).max()) + gap
        if r < need:
            v.co.x += d[0] * (need - r) * w
            v.co.y += d[1] * (need - r) * w
            moved += 1
    return moved


def tuck_shoe(o, legs, rise=0.16, gap=0.004):
    """A shoe's heel tab and collar stand inside the trouser leg over them (the critic, 10 Dec: the heel came through the hem as a
    spike): a shoe vertex above the hem that lies outside the cloth's near face, seen from the leg's axis (the middle of the leg's ring
    at that height), is drawn in under it. Returns how many moved."""
    tree = bvh_of([legs])
    pts = [v.co for v in legs.data.vertices]
    moved = 0
    for side in (1.0, -1.0):
        ring = [q for q in pts if q.x * side > 0.01]
        if not ring:
            continue
        z0 = min(q.z for q in ring)
        for v in o.data.vertices:
            p = v.co
            if p.x * side <= 0.0 or not z0 + 0.003 < p.z < z0 + rise:
                continue
            near = [q for q in ring if abs(q.z - p.z) < 0.012]
            if not near:
                continue
            c = sum(near, Vector()) / len(near)
            d = Vector((p.x - c.x, p.y - c.y, 0.0))
            r = d.length
            if r < 1e-4:
                continue
            d /= r
            hit = tree.ray_cast(Vector((c.x, c.y, p.z)), d, 1.0)[0]
            if hit is not None and r > (hit - Vector((c.x, c.y, p.z))).length - gap:
                to = (hit - Vector((c.x, c.y, p.z))).length - gap
                v.co.x, v.co.y = c.x + d.x * to, c.y + d.y * to
                moved += 1
    return moved


def open_hood(o, eye, top, lift=0.62, back=0.0, skin=None, head_z=0.0, cap=0.03):
    """The cowl hangs to the eyes as it is cut: its rim is lifted to an arch over the brow (higher at the middle), so a
    hooded face is still a face. `lift`: how far up the brow the arch's middle stands (a foe's hangs lower); `back`: the lifted rim drawn back by that much of
    its rise (lifted straight up it stood out over the brow as a peak). `skin` (the body, and `head_z` its head bone's
    height): the lifted cowl's front is brought in to `cap` off the brow (the foes, aaa_foe.py; the folk's pass none)."""
    for v in o.data.vertices:
        x = abs(v.co.x) / 0.1
        if x >= 1.0 or v.co.y > eye.y + 0.05:
            continue
        rim = eye.z + (top - eye.z) * (lift - 0.5 * x * x)             # the arch: the rim's height across the face
        if v.co.z < rim and v.co.z > eye.z - 0.09 * (1.0 - x):
            v.co.y += (rim - v.co.z) * 0.85 * back
            v.co.z = rim + (v.co.z - rim) * 0.15
    if skin is not None:
        _ease_brow(o, skin, head_z, cap)


def _ease_brow(hood, body, head_z, cap, keep=0.0):
    """The arch leaves a cowl's front standing as a beak 6-11 cm off the forehead where the cowl above and below it stands
    1-5 (9 Dec): in the arch's band (the head bone's 0.04 to 0.2 m, across the face) what stands further out than `cap`
    keeps `keep` of the rest (0.04 and 0.25 left a 2 cm stub), eased in and out so the cowl does not crease."""
    def ease(a, b, x):
        t = min(1.0, max(0.0, (x - a) / (b - a)))
        return t * t * (3.0 - 2.0 * t)
    sk = np.array([v.co[:] for v in body.data.vertices])
    sk = sk[(sk[:, 2] > head_z) & (np.abs(sk[:, 0]) < 0.1)]
    for v in hood.data.vertices:
        t = v.co.z - head_z
        w = ease(0.03, 0.07, t) * (1.0 - ease(0.15, 0.2, t)) * (1.0 - ease(0.09, 0.13, abs(v.co.x)))
        near = sk[np.abs(sk[:, 2] - v.co.z) < 0.02] if w > 0.0 else sk[:0]
        if len(near):
            stand = float(near[:, 1].min() - v.co.y)
            if stand > cap:
                v.co.y += w * (stand - cap) * (1.0 - keep)


def hood_collar(o, arm, under, yc, rows=3, reach=0.05, drop=0.14, n=48):
    """A raised hood ends in a collar that lies on the shoulders (the critic, 10 Dec: the neck showed, a white band, between the hood's
    hem and the tunic's collar): from the hood's lowest ring at each bearing a skirt of cloth `reach` wide, laid on the topmost
    garment under it (a finger off it: a ray down at each row) and made a shell; its top lies inside the hood, its UVs the hood's own; its weights go from the
    hood's to the upper chest's, so the collar rides the shoulders when the head turns."""
    cloth = bvh_of(under)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    dl = bm.verts.layers.deform.verify()
    uvl = bm.loops.layers.uv.active
    chest = (o.vertex_groups.get("spine_03") or o.vertex_groups.new(name="spine_03")).index
    bm.verts.ensure_lookup_table()
    uvs = {}
    for f in bm.faces:
        for lp in f.loops:
            uvs[lp.vert.index] = lp[uvl].uv.copy()
    polar = [(math.atan2(v.co.x, -(v.co.y - yc)), v) for v in bm.verts]
    step = 2.0 * math.pi / n
    ring_at, src, raw = [], [], []
    for k in range(n):
        th = step * k - math.pi
        sel = [v for a, v in polar if abs((a - th + math.pi) % (2.0 * math.pi) - math.pi) < step * 0.75]
        if not sel:
            bm.free()
            return 0
        z_low = min(v.co.z for v in sel)
        ring = [v for v in sel if v.co.z < z_low + 0.012]
        r_out = max(math.hypot(v.co.x, v.co.y - yc) for v in ring) - 0.0008
        d = Vector((math.sin(th), -math.cos(th), 0.0))
        off = 0.002 + 0.008 * smooth((abs(th) - 0.7 * math.pi / 2) / (0.5 * math.pi))      # (a finger off the cloth at the sides and back; in front 2 mm, the beard hangs over it)
        far = cloth.ray_cast(Vector((0.0, yc, z_low + 0.12)) + d * (r_out + reach), Vector((0.0, 0.0, -1.0)), 0.4)[0]
        wide = reach if far is None else max(0.012, reach * min(1.0, max(0.0, (z_low - far.z - 0.002) / 0.02)))      # (where the cloth stands as high as the hood's rim, the collar is no flange: it lies in it)
        zs = []
        for r_ in range(rows + 1):
            rad = r_out + wide * smooth(r_ / rows)
            at_top = cloth.ray_cast(Vector((0.0, yc, z_low + 0.12)) + d * rad, Vector((0.0, 0.0, -1.0)), 0.4)[0]
            zs.append(z_low + 0.008 if r_ == 0 else max(z_low + 0.008 - (drop if at_top is not None else 0.055),      # (down to the cloth where there is some under it: a flange held up over a sloping shoulder showed its dark underside, 10 Dec, the sip still)
                                                         min(z_low + 0.008 - 0.004 * r_, at_top.z + (off if r_ < rows else 0.002) if at_top is not None else -9.0)))      # (the lowest row lies on the cloth, a gap under it showed the shell's black underside)
        raw.append(zs)
        ring_at.append((r_out, d, wide))
        src.append(min(ring, key=lambda v: v.co.z))
    for _ in range(2):                                          # (a lower edge without teeth: each row's height eased with its neighbours')
        raw = [[0.25 * raw[(k - 1) % n][r_] + 0.5 * raw[k][r_] + 0.25 * raw[(k + 1) % n][r_] if r_ else raw[k][0] for r_ in range(rows + 1)] for k in range(n)]
    grid, at = [], {}
    for k in range(n):
        r_out, d, wide = ring_at[k]
        col = []
        for r_ in range(rows + 1):
            v = bm.verts.new(Vector((0.0, yc, raw[k][r_])) + d * (r_out + wide * smooth(r_ / rows)))
            at[v] = (k, r_)
            col.append(v)
        grid.append(col)
    made = []
    for k in range(n):
        k2 = (k + 1) % n
        for r_ in range(rows):
            f = bm.faces.new((grid[k][r_], grid[k][r_ + 1], grid[k2][r_ + 1], grid[k2][r_]))
            made.append(f)
            for lp in f.loops:
                c, rr = at[lp.vert]
                lp[uvl].uv = uvs[src[c].index] + Vector((0.0, -0.01 * rr))
    for k in range(n):
        old = {g.group: g.weight for g in o.data.vertices[src[k].index].groups}
        for r_ in range(rows + 1):
            u = smooth(r_ / rows)
            v = grid[k][r_]
            for gi, w in old.items():
                v[dl][gi] = w * (1.0 - u)
            v[dl][chest] = old.get(chest, 0.0) * (1.0 - u) + u
    res = bmesh.ops.solidify(bm, geom=made, thickness=0.003)
    shell = made + [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.recalc_face_normals(bm, faces=shell)
    bm.to_mesh(o.data)
    bm.free()
    for p in o.data.polygons:
        p.use_smooth = True
    return n * rows


def drape_hood(o, under, lim=0.012, k=0.3):
    """A lowered hood lies on the back (F3, 10 Dec: it stood off behind the head as a stiff flap): what stands more than `lim` off the
    outermost cloth behind it (a ray from the back, as lay_back) keeps `k` of the rest, and the head's weights go to the neck's, so it
    does not swing with the head."""
    bvh = bvh_of(under)
    for v in o.data.vertices:
        hit = bvh.ray_cast(Vector((v.co.x, 1.0, v.co.z)), Vector((0, -1, 0)))[0]
        if hit is not None and v.co.y - hit.y > lim:
            v.co.y = hit.y + lim + (v.co.y - hit.y - lim) * k
    head, neck = o.vertex_groups.get("head"), o.vertex_groups.get("neck_01")
    if head is None:
        return
    neck = neck or o.vertex_groups.new(name="neck_01")
    for v in o.data.vertices:
        w = next((g.weight for g in v.groups if g.group == head.index), 0.0)
        if w > 0.0:
            neck.add([v.index], w + next((g.weight for g in v.groups if g.group == neck.index), 0.0), "REPLACE")
            head.remove([v.index])


def follow_head(o, arm):
    """A raised hood turns with the head: above the neck every vertex is the head's alone (weighted from the body under
    it, its rim stayed with the shoulders and crossed the face when the head turned)."""
    z0, z1 = arm.data.bones["neck_01"].head_local.z, arm.data.bones["head"].head_local.z
    head = o.vertex_groups.get("head") or o.vertex_groups.new(name="head")
    for v in o.data.vertices:
        t = min(1.0, max(0.0, (v.co.z - z0) / (z1 - z0)))
        if t <= 0.0:
            continue
        t = t * t * (3.0 - 2.0 * t)
        rest = 0.0
        for g in v.groups:
            if g.group != head.index:
                g.weight *= 1.0 - t
                rest += g.weight
        head.add([v.index], max(0.0, 1.0 - rest), "REPLACE")


# ---------------------------------------------------------------------------------------------------------------------
# Pieces no asset pack has (a helm, a cap, an apron, hair that hangs from under a hat): made here on the body they are
# fitted to, from its own skin and tops (ray casts onto them), their pictures drawn tileable. Each is a closed shell
# (solidified), weighted from the nearest skin vertex, then goes through the same steps as a fitted asset.
# ---------------------------------------------------------------------------------------------------------------------

def smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


def noise(size, rng, sx, sy):
    """Tileable noise, smoothed by sx across and sy down (pixels), zero mean and unit spread."""
    f = np.fft.fft2(rng.random((size, size)).astype(np.float32))
    g = np.exp(-2.0 * math.pi ** 2 * ((sx * np.fft.fftfreq(size)[None, :]) ** 2 + (sy * np.fft.fftfreq(size)[:, None]) ** 2))
    a = np.fft.ifft2(f * g).real
    return (a - a.mean()) / max(float(a.std()), 1e-6)


def made_picture(kind, name, tmp, size=512, seed=3):
    """A tileable picture (a bpy image, saved and loaded back: a generated image loses its pixels when copied): "iron" hammered
    and brushed steel, "wool" a twill, "linen" a plain weave."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    if kind == "iron":
        v = 0.46 + 0.022 * noise(size, rng, 30.0, 1.2) + 0.03 * noise(size, rng, 6.0, 6.0) + 0.01 * noise(size, rng, 0.3, 0.3)
        rgb = np.stack([v * 0.94, v * 0.98, v * 1.06], -1)
    elif kind == "wool":
        p = 10.0
        v = 0.72 + 0.10 * np.cos(2.0 * math.pi * (x + y) / p) * (0.6 + 0.4 * np.cos(2.0 * math.pi * (x - y) / (4.0 * p))) + 0.035 * noise(size, rng, 1.0, 1.0) + 0.02 * noise(size, rng, 8.0, 8.0)
        rgb = np.stack([v, v, v], -1)
    else:
        p = 8.0
        over = ((np.floor(x / (p / 2)) + np.floor(y / (p / 2))) % 2) > 0
        v = 0.74 + 0.11 * np.where(over, 0.5 + 0.5 * np.cos(2.0 * math.pi * x / p), 0.5 + 0.5 * np.cos(2.0 * math.pi * y / p)) + 0.03 * noise(size, rng, 40.0, 0.8) + 0.02 * noise(size, rng, 0.8, 40.0)
        rgb = np.stack([v, v, v], -1)
    px = np.concatenate([np.clip(rgb, 0.0, 1.0), np.ones((size, size, 1), np.float32)], -1).astype(np.float32)
    img = bpy.data.images.new(name, size, size, alpha=True)
    img.pixels.foreach_set(px.ravel())
    path = os.path.join(tmp, name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    return bpy.data.images.load(path)


def made_object(name, bm, img):
    """A mesh object from a bmesh (smooth, solidified a few millimetres: no edge is a paper-thin sheet), its one material
    holding `img` for plain_material() to take."""
    bm.normal_update()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    for p in me.polygons:
        p.use_smooth = True
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"])
    me.materials.append(mat)
    return o


def solidify(o, thick, offset=-1.0):
    m = o.modifiers.new("sol", "SOLIDIFY")
    m.thickness = thick
    m.offset = offset
    m.use_rim = True
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="sol")


def inherit(o, src, skip=(), only=None):
    """Weights from the nearest vertex of `src` (the skin, with every bone's group); `skip`: bone-name prefixes whose
    vertices are not looked at (a belt at the waist took the arms' weights from the skin beside it and rode out with them);
    `only`: the vertex indices of `o` to do again (their old weights dropped), else all."""
    names = {g.index: g.name for g in src.vertex_groups}
    keep = [v for v in src.data.vertices if not (v.groups and names[max(v.groups, key=lambda g: g.weight).group].startswith(skip))] if skip else list(src.data.vertices)
    kd = mathutils.kdtree.KDTree(len(keep))
    for k, v in enumerate(keep):
        kd.insert(v.co, k)
    kd.balance()
    todo = set(only) if only is not None else None
    groups = {}
    for v in o.data.vertices:
        if todo is not None and v.index not in todo:
            continue
        if todo is not None:
            for gi in [g.group for g in v.groups]:
                o.vertex_groups[gi].remove([v.index])
        _co, k, _d = kd.find(v.co)
        for g in keep[k].groups:
            if g.weight > 1e-4:
                groups.setdefault(names[g.group], []).append((v.index, g.weight))
    for n, lst in groups.items():
        vg = o.vertex_groups.get(n) or o.vertex_groups.new(name=n)
        for i, w in lst:
            vg.add([i], w, "REPLACE")


def head_gear(kind, h, arm, bvh, tmp):
    """A helm or a cap over the head: a shell on the skull (each point a ray from the head's middle out to the skin, so it follows
    a large head as it is), from a rim (high at the brow, lower at the nape) to the crown. The helm: an iron dome with a brow
    band, four ribs, a nasal bar and rivets. The cap: a knitted cap with a turned-up cuff, its crown slumped back."""
    b = arm.data.bones
    eye = b["lid_l"].head_local
    cen = Vector((0.0, b["head"].head_local.y, eye.z))
    helm = kind == "helm"
    segs = 80
    rings = [0.0, 0.012, 0.025, 0.04, 0.06, 0.09, 0.13, 0.18, 0.25, 0.33, 0.42, 0.52, 0.62, 0.72, 0.80, 0.87, 0.93, 0.97, 1.0]
    brow = eye.z + 0.026

    def rim(th):                                                   # the rim's height round the head: th 0 = the front
        back = ((1.0 - math.cos(th)) / 2.0) ** 1.2
        return brow - (0.050 if helm else 0.062) * back - (0.0 if helm else 0.01 * math.sin(th) ** 2)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows = []
    for t in rings:
        row = []
        for j in range(segs):
            th = 2.0 * math.pi * j / segs
            d0 = Vector((math.sin(th), -math.cos(th), 0.0))
            rz = rim(th)
            o0 = Vector((cen.x, cen.y, rz))
            hit = bvh.ray_cast(o0, d0)[0]
            rho = (hit - o0).length if hit is not None else 0.1
            phi0 = math.atan2(rz - cen.z, rho)
            phi = phi0 + (math.pi / 2.0 - phi0) * t
            d = Vector((math.sin(th) * math.cos(phi), -math.cos(th) * math.cos(phi), math.sin(phi)))
            hit = bvh.ray_cast(cen, d)[0]
            r = (hit - cen).length if hit is not None else 0.12
            hh = (cen.z + d.z * r) - rz                                # (height above the rim)
            if helm:
                off = 0.016 + 0.014 * smooth((0.034 - hh) / 0.010)       # the brow band stands out round the rim
                arc = r * math.cos(phi) * min(abs(math.sin(2.0 * th)), 1.0) / 2.0     # across the ribs' lines
                off += 0.0045 * math.exp(-(arc / 0.012) ** 2) * (1.0 - 0.6 * smooth((hh - 0.03) / 0.02) * 0.0)
                off += 0.014 * t ** 4                                    # the crown drawn up to a low point
            else:
                off = 0.016 + 0.020 * smooth((0.046 - hh) / 0.008) - 0.004 * math.exp(-((hh - 0.054) / 0.005) ** 2)      # the cuff, a rolled band, a crease above it
                off += 0.018 * smooth((t - 0.45) / 0.55) ** 1.5          # the crown fuller than the skull
            pt = cen + d * (r + off)
            if not helm:
                s = smooth((t - 0.5) / 0.5)
                pt += Vector((0.0, 0.07 * s ** 2.5, -0.045 * s ** 2.5))   # the tip slumped back and down
            row.append(bm.verts.new(pt))
        rows.append(row)
    turns = 5.0 if helm else 7.0
    for k in range(len(rows) - 1):
        for j in range(segs):
            j1 = (j + 1) % segs
            f = bm.faces.new((rows[k][j], rows[k][j1], rows[k + 1][j1], rows[k + 1][j]))
            for lp, jj, kk in zip(f.loops, (j, j + 1, j + 1, j), (k, k, k + 1, k + 1)):
                lp[uv].uv = (jj / segs * turns, rings[kk] * 2.0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if helm:
        bm.normal_update()
        rivets(bm, uv, rows[4])
        nasal_bar(bm, uv, bvh, brow)
    img = made_picture("iron" if helm else "wool", "gen_" + ("iron_helm" if helm else "wool_cap"), tmp)
    o = made_object("Hat_" + kind, bm, img)
    solidify(o, 0.004 if helm else 0.007)
    o.vertex_groups.new(name="head").add(list(range(len(o.data.vertices))), 1.0, "REPLACE")       # (a helm or a cap is the head's alone: the nearest skin's weights let the nape ride the neck)
    return o


def nasal_bar(bm, uv, bvh, top):
    """The helm's bar down the nose (the critic, 10 Dec: it stood 3-4 cm off the face as a hook): a tapering strip of iron that
    leaves the brow band's lower rim (the band stands 3 cm off the skin there) and lies a few millimetres off the bridge of the
    nose (each vertex its own ray onto the face, so it follows the bridge across and down), ending above the tip of the nose."""
    tip_z, tip_y = top, 1e9
    for k in range(0, 150):                                       # (the nose's tip: the most forward point of the face on the middle line below the brow)
        hit = bvh.ray_cast(Vector((0.0, -1.0, top - 0.001 * k)), Vector((0, 1, 0)))[0]
        if hit is not None and hit.y < tip_y:
            tip_y, tip_z = hit.y, top - 0.001 * k
    z_end = max(tip_z + 0.016, top - 0.075)
    n = 12
    rowsv = []
    for i in range(n + 1):
        f = i / n
        z = top + 0.006 - (top + 0.006 - z_end) * f
        w = 0.0085 - 0.0025 * f
        off = 0.004 + 0.026 * (1.0 - smooth(f * 2.2))              # 3 cm at the band's rim, 4 mm down the bridge
        row = []
        for sx in (-1.0, 0.0, 1.0):
            hit = bvh.ray_cast(Vector((sx * w, -1.0, z)), Vector((0, 1, 0)))[0]
            row.append(bm.verts.new(Vector((sx * w, (hit.y if hit is not None else -0.17) - off, z))))
        rowsv.append(row)
    for i in range(n):
        for j in range(2):
            f = bm.faces.new((rowsv[i][j], rowsv[i][j + 1], rowsv[i + 1][j + 1], rowsv[i + 1][j]))
            for lp in f.loops:                                     # (the dome's iron at its own scale: one swatch read as a flat bar)
                lp[uv].uv = (0.2 + lp.vert.co.x / 0.14, 0.2 + (top - lp.vert.co.z) / 0.075)


def rivets(bm, uv, ring):
    """A rivet head (a small low dome) between every few verts of one ring round the dome."""
    for j in range(0, len(ring), 4):
        if abs(math.sin(j * 2.0 * math.pi / len(ring) / 2.0)) < 0.04:
            continue                                               # (not on the nasal bar)
        c = ring[j].co
        n = ring[j].normal
        if n.length < 1e-4:
            n = Vector((c.x, c.y + 0.03, 0.0)).normalized()
        sph = bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=4, radius=0.0042)
        for v in sph["verts"]:
            v.co = c + n * 0.002 + v.co
        for f in {f for v in sph["verts"] for f in v.link_faces}:
            for lp in f.loops:
                lp[uv].uv = (0.4, 0.4)


def apron_piece(h, arm, objs, tmp):
    """An apron over a tunic: a bib and a skirt panel laid on the front of the body (each point a ray from the front onto
    the skin and the cloth worn (`objs`), a finger off it), a rope belt round the waist with its knot and two tails behind, a cord
    from the bib's corners round the neck. Hangs from the waist: below it the panel keeps to the thighs' front."""
    bvh = bvh_of(objs)
    b = arm.data.bones
    S = abs(b["upperarm_l"].head_local.x)
    z_top = b["upperarm_l"].head_local.z - 0.065
    z_w = b["spine_01"].head_local.z
    z_hem = b["calf_l"].head_local.z + 0.07
    z_cr = b["thigh_l"].head_local.z - 0.03
    yc = b["pelvis"].head_local.y
    xs = [v.co.x for v in h.data.vertices if abs(v.co.z - z_w) < 0.015 and abs(v.co.x) < S * 1.45]
    hw = max(xs) if xs else S
    bib, ww = 0.5 * S, 0.86 * hw
    nu, nv = 17, 22
    vw = (z_top - z_w) / (z_top - z_hem)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    grid = []
    for j in range(nv + 1):
        v = j / nv
        z = z_top + (z_hem - z_top) * v
        w = bib + (ww - bib) * smooth(v / vw) if v < vw else ww * (1.0 + 0.2 * (v - vw) / (1.0 - vw))
        hits = []
        for i in range(nu + 1):
            x = (i / nu * 2.0 - 1.0) * w
            r = bvh.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)))[0]
            hits.append(r.y if r is not None else None)
        got = [y for y in hits if y is not None]
        front = min(got) if got else -0.15
        grid.append((z, w, hits, front))
    ys = []
    for j, (z, w, hits, front) in enumerate(grid):
        low = smooth((z_cr + 0.05 - z) / 0.10)                        # below the crotch: one flat panel in front of both thighs
        row = []
        for i, y in enumerate(hits):
            y = front if y is None else y
            row.append((y + (front - y) * low) - 0.011 - 0.0045 * math.sin((i / nu * 2.0 - 1.0) * 9.0) * (j / nv) ** 1.4)
        ys.append(row)
    for _ in range(2):                                                # (the skin's lumps eased out: it is cloth)
        ys = [[(row[max(i - 1, 0)] + 2.0 * row[i] + row[min(i + 1, nu)]) / 4.0 for i in range(nu + 1)] for row in ys]
    verts = [[bm.verts.new(Vector(((i / nu * 2.0 - 1.0) * grid[j][1], ys[j][i], grid[j][0]))) for i in range(nu + 1)] for j in range(nv + 1)]
    for j in range(nv):
        for i in range(nu):
            f = bm.faces.new((verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i]))
            for lp in f.loops:
                lp[uv].uv = (lp.vert.co.x / 0.12, lp.vert.co.z / 0.12)
    # the rope belt round the waist, tails behind. At each bearing it lies on the outermost cloth worn there (the apron's panel in
    # front, the tunic at the sides and back; never hair: `cloth` holds the garments only): a ray from outside in, onto the cloth and
    # the panel only, the first hit within a hand of the trunk's skin (past that: a sleeve). It sinks 2 mm into that cloth and
    # only bridges a dip a hand wide.
    n_r = 120
    rope = 0.0085
    mid = Vector((0.0, yc, z_w))
    skin = bvh_of([h])
    cloth = [bvh_of(objs[1:])] if len(objs) > 1 else []
    cloth.append(BVHTree.FromBMesh(bm))
    raw = []
    for k in range(n_r):
        th = 2.0 * math.pi * k / n_r
        d = Vector((math.sin(th), -math.cos(th), 0.0))
        hit0 = skin.ray_cast(mid, d)[0]
        r0 = (hit0 - mid).dot(d) if hit0 is not None else hw
        r, proud = r0, 0.0
        for ti, t in enumerate(cloth):
            at = mid + d * (r0 + 0.07)
            for _ in range(6):
                hit = t.ray_cast(at, -d)[0]
                if hit is None:
                    break
                rh = (hit - mid).dot(d)
                if rh < r0 - 0.005:
                    break
                if rh <= r0 + 0.07:
                    if rh > r:
                        r, proud = rh, (0.0015 if ti == len(cloth) - 1 else 0.0)
                    break
                at = hit - d * 1e-4
        raw.append(r + proud + rope - 0.002)                         # (the rope sinks 2 mm into the cloth it lies on, the panel's own shell counted: it sat 2 mm proud, a hoop standing off the waist)
    rad = list(raw)
    for _ in range(2):                                              # (a dip narrower than a hand is bridged, no more: four passes lifted the rope off the sides)
        rad = [max(raw[k], (rad[k - 1] + 2.0 * rad[k] + rad[(k + 1) % n_r]) / 4.0) for k in range(n_r)]
    print("APRON belt radius front/side/back/side", [round(rad[k], 3) for k in (0, n_r // 4, n_r // 2, 3 * n_r // 4)], "waist half-width", round(hw, 3))
    ring = []
    for k in range(n_r):
        th = 2.0 * math.pi * k / n_r
        ring.append(Vector((math.sin(th) * rad[k], yc - math.cos(th) * rad[k], z_w)))
    n_belt = len(bm.verts)
    tube(bm, uv, ring + ring[:1], rope, 14)
    kn = ring[n_r // 2]
    tube(bm, uv, catmull([kn, kn + Vector((0.02, 0.012, -0.05)), kn + Vector((0.03, 0.01, -0.12)), kn + Vector((0.025, 0.02, -0.2))], 5), 0.0068, 10)
    tube(bm, uv, catmull([kn, kn + Vector((-0.02, 0.012, -0.04)), kn + Vector((-0.035, 0.015, -0.1)), kn + Vector((-0.03, 0.01, -0.17))], 5), 0.0068, 10)
    belt = list(range(n_belt, len(bm.verts)))
    # the cord: from each top corner up the chest to the neck's side and round behind it
    nk = b["neck_01"].head_local
    nw = max([v.co.x for v in h.data.vertices if abs(v.co.z - nk.z - 0.02) < 0.01 and abs(v.co.x) < 0.2] or [0.08]) + 0.01
    path = [Vector((-bib * 0.95, ys[0][0], z_top)), Vector((-nw * 1.15, nk.y - 0.03, nk.z - 0.015)), Vector((-nw, nk.y + 0.0, nk.z + 0.014)),
            Vector((0.0, nk.y + nw * 0.9, nk.z + 0.018)), Vector((nw, nk.y + 0.0, nk.z + 0.014)), Vector((nw * 1.15, nk.y - 0.03, nk.z - 0.015)),
            Vector((bib * 0.95, ys[0][nu], z_top))]
    tube(bm, uv, [pt for pt in catmull(path, 6)], 0.0055, 6, hug=bvh, away=0.0065)
    img = made_picture("linen", "gen_linen_apron", tmp)
    o = made_object("Top_apron", bm, img)
    o.vertex_groups.new(name="belt").add(belt, 1.0, "REPLACE")             # (marked before solidify: it copies the groups to the shell)
    solidify(o, 0.003, 0.0)
    gi = o.vertex_groups["belt"].index
    belt = [v.index for v in o.data.vertices if any(g.group == gi for g in v.groups)]
    arms = ("upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")
    inherit(o, h, arms)
    inherit(o, h, arms + ("thigh", "calf", "foot", "ball"), belt)            # (the belt and its tails: the trunk's alone, not a thigh's, that turns them out behind a sitter)
    return o


def catmull(pts, n):
    """A smooth path through the points (Catmull-Rom), n samples a span."""
    out = []
    p = [pts[0]] + pts + [pts[-1]]
    for i in range(1, len(p) - 2):
        for s in range(n):
            t = s / n
            out.append(0.5 * ((2 * p[i]) + (-p[i - 1] + p[i + 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t + (-p[i - 1] + 3 * p[i] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    out.append(pts[-1])
    return out


def tube(bm, uv, pts, radius, sides, hug=None, away=0.0):
    """A round cord along the points (a ring of `sides` round each), closed at the ends; `hug`: each point first laid onto that
    surface `away` off it."""
    if hug is not None:
        pts = [(lambda r: (r[0] + r[1] * away) if r[0] is not None else p)(hug.find_nearest(p)) for p in pts]
    rings, prev = [], None
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
        if t.length < 1e-6:
            t = Vector((0, 0, -1))
        t.normalize()
        ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        n = (prev if prev is not None else ref)
        n = (n - t * n.dot(t))
        if n.length < 1e-5:
            n = ref.cross(t)
        n.normalize()
        prev = n
        m = t.cross(n)
        rings.append([bm.verts.new(p + (n * math.cos(2 * math.pi * s / sides) + m * math.sin(2 * math.pi * s / sides)) * radius) for s in range(sides)])
    # the cloth's picture laid along the cord at the panel's own scale (12 cm a tile), continuous: a step per ring read as facets
    along = [0.0]
    for i in range(1, len(pts)):
        along.append(along[-1] + (pts[i] - pts[i - 1]).length)
    girth = 2.0 * math.pi * radius
    for i in range(len(rings) - 1):
        for s in range(sides):
            f = bm.faces.new((rings[i][s], rings[i][(s + 1) % sides], rings[i + 1][(s + 1) % sides], rings[i + 1][s]))
            for lp, (ii, ss) in zip(f.loops, ((i, s), (i, s + 1), (i + 1, s + 1), (i + 1, s))):
                lp[uv].uv = (along[ii] / 0.12, girth * ss / sides / 0.12)
    for r in (rings[0], rings[-1]):
        try:
            f = bm.faces.new(r if r is rings[-1] else r[::-1])
            for lp in f.loops:
                lp[uv].uv = (0.3, 0.3)
        except ValueError:
            pass


def nape_hair(src, cut, ear):
    """The long hair's lower part alone: what hangs below a hat (the faces above `cut` removed, the hat covers the edge; and
    the faces ahead of `ear`: the locks that fall in front of the ears lay across a drinker's cheek as a flat sheet)."""
    o = src.copy()
    o.data = src.data.copy()
    bpy.context.scene.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z > cut or f.calc_center_median().y < ear], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.data.materials.clear()
    o.data.materials.append(src.data.materials[0].copy())
    return o


def unprint_bird(img, box=(0.162, 0.236, 0.262, 0.342)):
    """The tunic asset prints a pale bird on the left chest of the mail: under a dwarf's beard it read as a light patch through the strands
    (critique S2-9, 10 Dec). The block (box: x0, y0, x1, y1 as fractions of the picture, from the top) is painted over with the mail
    just below it, shifted by a whole number of the ring pattern's rows so the links line up, its edge feathered."""
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)                                   # (row 0 is the bottom)
    x0, x1 = int(box[0] * w), int(box[2] * w)
    y1, y0 = h - int(box[1] * h), h - int(box[3] * h)          # the block's rows, bottom up
    lum = px[..., :3].mean(-1)
    strip = lum[h - int(0.455 * h):h - int(0.36 * h), int(0.27 * w):int(0.345 * w)].mean(1)      # (clean mail right of the bird: its rows' light and dark)
    a = strip - strip.mean()
    ac = np.correlate(a, a, "full")[len(a) - 1:]
    lags = [i for i in range(4, min(40, len(ac) - 1)) if ac[i] > ac[i - 1] and ac[i] >= ac[i + 1]]
    p = max(lags, key=lambda i: ac[i]) if lags else 12         # (the pattern's row period, in pixels)
    s = p * int(math.ceil((y1 - y0) / p))
    if y0 - s - 4 < 0:
        return
    src = px[y0 - s:y1 - s, x0:x1].copy()
    m = np.ones((y1 - y0, x1 - x0), np.float32)
    f = 7
    for i in range(f):
        k = (i + 1) / (f + 1)
        m[i, :] = np.minimum(m[i, :], k); m[-1 - i, :] = np.minimum(m[-1 - i, :], k)
        m[:, i] = np.minimum(m[:, i], k); m[:, -1 - i] = np.minimum(m[:, -1 - i], k)
    px[y0:y1, x0:x1] = px[y0:y1, x0:x1] * (1.0 - m[..., None]) + src * m[..., None]
    img.pixels.foreach_set(px.ravel())
    print("FOLK mail picture: the printed bird painted over (row period %d px, shifted %d)" % (p, s))


def picture(img, size, grey, tmp, keep=1.0, dense=1.0):
    """The piece's picture at the game's size; `grey`: its colours made a light grey (the game tints it), `keep` of its
    light and dark kept (a printed skirt or streaked hair would read as two colours under one tint), its alpha times
    `dense` (the game cuts hair at one alpha: a brow drawn in faint strokes was cut down to a thin bar)."""
    w, h = img.size
    if w > size:
        img.scale(size, size * h // w)
        w, h = img.size
    if "viking_tunic" in img.name:
        unprint_bird(img)
    if grey:
        px = np.empty(w * h * 4, np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(-1, 4)
        lum = px[:, :3] @ np.array((0.2126, 0.7152, 0.0722), np.float32)
        solid = px[:, 3] > 0.5
        ref = float(np.percentile(lum[solid], 90)) if solid.any() else 1.0
        px[:, :3] = (0.8 + (np.clip(lum / max(ref, 1e-3) * 0.85, 0.0, 1.0) - 0.8) * keep)[:, None]
        px[:, 3] = np.clip(px[:, 3] * dense, 0.0, 1.0)
        img.pixels.foreach_set(px.ravel())
    img.filepath_raw = os.path.join(tmp, bpy.path.clean_name(img.name) + ".png")
    img.file_format = "PNG"
    img.save()
    img.pack()                                         # (a saved .blend keeps it: the folder goes when Blender quits)


def plain_material(o, name, cut, size, grey, tmp, picture_name, swap=None, keep=1.0, dense=1.0):
    """The asset's own picture straight into a Principled BSDF (what glTF carries). `cut`: hair, brows, lashes: alpha."""
    for mat in o.data.materials:
        nt = mat.node_tree
        imgs = [n for n in nt.nodes if n.type == "TEX_IMAGE" and n.image]
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        nrm = next((n for n in imgs if "norm" in n.image.name.lower() or n.image.colorspace_settings.name == "Non-Color"), None)
        dif = next(n for n in imgs if n is not nrm)
        for n in list(nt.nodes):
            if n not in (bsdf, dif) and n.type != "OUTPUT_MATERIAL":
                nt.nodes.remove(n)
        if swap:
            dif.image = bpy.data.images.load(swap)
        have = bpy.data.images.get("folk_" + picture_name)
        dif.image = have or dif.image.copy()           # (a second piece cut from the same asset: the one picture)
        if not have:
            dif.image.name = "folk_" + picture_name    # one file per asset in folk_tex/: every body's glTF shares it
            picture(dif.image, size, grey, tmp, keep, dense)
        nt.links.new(dif.outputs["Color"], bsdf.inputs["Base Color"])
        if cut:
            nt.links.new(dif.outputs["Alpha"], bsdf.inputs["Alpha"])
        bsdf.inputs["Roughness"].default_value = 0.82
        bsdf.inputs["Metallic"].default_value = 0.0
        mat.name = "M_" + name


def forearm_carried(o, s):
    """The vertices of a mesh whose heaviest weight is the forearm or the hand (side s): a sleeve, never the hem or skirt hanging
    beside the hand (10 Dec, F3: the hem verts were pulled onto the hand as spikes and ribbons)."""
    names = {g.index: g.name for g in o.vertex_groups}
    ok = {"lowerarm_" + s, "hand_" + s}
    return {v.index for v in o.data.vertices if v.groups and names[max(v.groups, key=lambda g: g.weight).group] in ok}


def sleeve_end(top, la, u, sign, mine):
    """How far along the forearm (from the elbow, la, along its unit direction u) a garment's sleeve reaches on one side: 0 if it has none.
    `mine`: the vertices the forearm carries (forearm_carried)."""
    return max(((v.co - la).dot(u) for v in top.data.vertices if v.index in mine and v.co.x * sign > 0.15 and (v.co - la).length < 0.4), default=0.0)


def hug_cuffs(h, arm, tops, span=0.05, gap=0.003):
    """A cuff that stands off the wrist shows its inside from the side (the critic, 10 Dec: the skin ends in a hard flat cut at the
    cuff, a sawtooth seen through the gap): the last `span` of a long sleeve is eased in to `gap` off the wrist's skin."""
    skin = bvh_of([h])
    b = arm.data.bones
    for top in tops:
        for s, sign in (("l", 1.0), ("r", -1.0)):
            la, ha = b["lowerarm_" + s].head_local, b["hand_" + s].head_local
            u, ln = (ha - la).normalized(), (ha - la).length
            mine = forearm_carried(top, s)
            end = sleeve_end(top, la, u, sign, mine)
            if end < 0.75 * ln:
                continue
            for v in top.data.vertices:
                t = (v.co - la).dot(u)
                if v.index not in mine or v.co.x * sign <= 0.15 or not end - span < t < end + 0.002 or (v.co - la).length > 0.5:
                    continue
                a = la + u * max(0.0, min(t, ln * 1.6))
                d = v.co - a
                r = d.length
                hit = skin.ray_cast(a, d / r, 1.0)[0] if 1e-4 < r < 0.12 else None      # (a sleeve is under 12 cm from the arm's axis: anything farther is cloth beside the arm)
                if hit is not None and r > (hit - a).length + gap:
                    w = smooth((t - (end - span)) / span)
                    v.co = a + d / r * (r - (r - (hit - a).length - gap) * w)


def regions(h, arm, coll, tops=()):
    """The skin as one mesh per region (REGION; the yoke round the neck goes with the head: necklines show it). Two seams are
    kept out of sight (10 Dec, the critic's round 2): the hand's region starts WRIST_UNDER up the forearm, so the cut of a flat
    ring lies a centimetre inside a sleeve's cuff, not at its edge, and the wrist's skin there is drawn in under the cuff (`tops`: the
    garments with sleeves) where it stood out; and the yoke below the neck's base is pressed YOKE_IN into the body, so
    a tip of it no longer comes through a sweater's back as two pale pinholes."""
    me = h.data
    b = arm.data.bones
    shoulder = b["upperarm_l"].head_local
    base = b["neck_01"].head_local.z
    names = {g.index: g.name for g in h.vertex_groups}
    nrm = [v.normal.copy() for v in me.vertices]
    of, press = [], {}
    for v in me.vertices:
        top = max(v.groups, key=lambda g: g.weight, default=None)
        n = names[top.group] if top else "Root"
        r = REGION.get(n) or REGION[n.split("_")[0]]
        if r == "Torso" and v.co.z > shoulder.z - 0.035 and abs(v.co.x) < abs(shoulder.x) * 0.72:
            r = "Head"
            t = smooth((base - v.co.z) / 0.05)
            if t > 0.0:
                press[v.index] = t
        elif r == "Forearms":
            s = "l" if v.co.x > 0.0 else "r"
            la, ha = b["lowerarm_" + s].head_local, b["hand_" + s].head_local
            if (v.co - la).dot(ha - la) / (ha - la).length >= (ha - la).length - WRIST_UNDER:
                r = "Hands"
        of.append(r)
    for i, t in press.items():
        me.vertices[i].co -= nrm[i] * YOKE_IN * t
    for top in tops:                                           # (the wrist under each long sleeve's cuff stays inside the cloth)
        tree = bvh_of([top])
        for s, sign in (("l", 1.0), ("r", -1.0)):
            la, ha = b["lowerarm_" + s].head_local, b["hand_" + s].head_local
            u, ln = (ha - la).normalized(), (ha - la).length
            end = sleeve_end(top, la, u, sign, forearm_carried(top, s))
            if end < 0.75 * ln:
                continue
            for v in me.vertices:
                t = (v.co - la).dot(u)
                if of[v.index] not in ("Forearms", "Hands") or v.co.x * sign <= 0.0 or not end - 0.06 < t < end - 0.002 or (v.co - la).length > 0.5:
                    continue
                a = la + u * max(0.0, min(t, ln * 1.6))
                d = v.co - a
                r = d.length
                hit = tree.ray_cast(a, d / r, 1.0)[0] if 1e-4 < r < 0.12 else None
                if hit is not None and r > (hit - a).length - 0.0015:
                    v.co = a + d / r * ((hit - a).length - 0.0015)
    me.normals_split_custom_set_from_vertices(nrm)      # no shading seam where it is cut
    out = []
    for r in sorted(set(REGION.values())):
        c = h.copy()
        c.data = me.copy()
        coll.objects.link(c)
        bm = bmesh.new()
        bm.from_mesh(c.data)
        was = bm.verts.layers.int.new("was")
        for v in bm.verts:
            v[was] = v.index
        gone = [f for f in bm.faces if sum(of[v.index] == r for v in f.verts) * 2 <= len(f.verts)
                and not (sum(of[v.index] == r for v in f.verts) * 2 == len(f.verts) and of[f.verts[0].index] == r)]
        bmesh.ops.delete(bm, geom=gone, context="FACES")
        keep = [nrm[v[was]] for v in bm.verts]
        bm.to_mesh(c.data)
        bm.free()
        c.data.attributes.remove(c.data.attributes["was"])
        c.data.normals_split_custom_set_from_vertices(keep)     # (the cut lost the smoothing: each piece's border normals came from its own faces, and a seam of another tone showed at the wrist, 10 Dec, H3)
        out.append((r, c))
    bpy.data.objects.remove(h)
    return out


def rig_space(v):
    """Blender (x right of the viewer, -y front, z up) to the villager rig's space (the rig's right +x, front -z, y up)."""
    return (-v.x, v.z, v.y)


def joints(arm, h, top):
    """What the game's rig is laid out from (core/life/village/folk_model.gd): joints of the right side, in rig space."""
    b = arm.data.bones
    j = {"Hips": b["pelvis"].head_local, "UpperChest": b["spine_03"].head_local, "Neck": b["neck_01"].head_local,
         "Head": b["head"].head_local, "Jaw": b["jaw"].head_local, "Eye": b["lid_r"].head_local,
         "UpperArm": b["upperarm_r"].head_local, "LowerArm": b["lowerarm_r"].head_local, "Hand": b["hand_r"].head_local,
         "Palm": b["middle_01_r"].head_local, "UpperLeg": b["thigh_r"].head_local, "LowerLeg": b["calf_r"].head_local,
         "Foot": b["foot_r"].head_local}
    mz = j["Jaw"].z
    lips = min((v.co for v in h.data.vertices if abs(v.co.x) < 0.006 and abs(v.co.z - mz) < 0.012), key=lambda c: c.y,
               default=j["Jaw"])
    j["Mouth"] = Vector((0.0, lips.y, mz))
    j["Top"] = Vector((0.0, 0.0, top))
    return {k: rig_space(Vector(v)) for k, v in j.items()}


def build(body, tmp):
    spec = BODIES[body]
    HumanService, TargetService, LocationService = mpfb()
    user = LocationService.get_user_data()
    md = TargetService.get_default_macro_info_dict()
    md.update(spec["macro"])
    h = HumanService.create_human(macro_detail_dict=md, scale=0.1)
    tdir = LocationService.get_mpfb_data("targets")
    for k, v in spec.get("targets", {}).items():
        assert os.path.exists(os.path.join(tdir, k + ".target.gz")), "no such MakeHuman target: " + k
        kb = TargetService.load_target(h, os.path.join(tdir, k + ".target.gz"), weight=min(v, 1.0))
        if v > 1.0:
            kb.slider_max = v
            kb.value = v
    TargetService.bake_targets(h)                # the shape is final from here: joints, fits and the thinning read it
    if "legs" in spec:
        short_legs(h, *spec["legs"])
    HumanService.set_character_skin(asset(user, "skins", spec["skin"], ".mhmat"), h, skin_type="GAMEENGINE")
    HumanService.add_builtin_rig(h, "game_engine", import_weights=True)
    arm = h.parent
    face_bones(h, arm, LocationService.get_mpfb_data(""))
    hems = hem_bones(arm) if any("seat" in p[7] for p in spec["pieces"]) else ({}, {})
    # (name, object, alpha cut, triangles kept, picture size, tint, covers, flags)
    parts = []
    fixed = (("Eyes", "Eyes", "eyes", "low-poly", False, 1.0, 256), ("Brows", "Eyebrows", "eyebrows", spec.get("brows", "eyebrow006"), True, 1.0, 512),
             ("Lashes", "Eyelashes", "eyelashes", "eyelashes02", True, 1.0, 512), ("Teeth", "Teeth", "teeth", "teeth_base", False, 0.25, 256))
    for name, kind, folder, a, cut, ratio, size in fixed:
        if name in spec.get("skip", ()):
            continue
        o = HumanService.add_mhclo_asset(asset(user, folder, a), h, asset_type=kind, subdiv_levels=0)
        parts.append((name, o, cut, ratio, size, "hair" if name == "Brows" and "brows" in spec else "", (), "", EYES + "_eye" if name == "Eyes" else a))
    for slot, name, folder, a, ratio, tint, covers, flags in spec["pieces"]:
        o = HumanService.add_mhclo_asset(asset(user, folder, a), h, asset_type="Hair" if slot == "Hair" else "Clothes",
                                         subdiv_levels=0)
        parts.append(("%s_%s" % (slot, name), o, slot in ("Hair", "Beard"), ratio, 1024, tint, covers, flags, "dwarf_beard" if "grow" in flags else a))
    keep_body(h)
    bones = {b.name for b in arm.data.bones}
    hip_z = arm.data.bones["thigh_l"].head_local.z
    yc = arm.data.bones["pelvis"].head_local.y
    eye = arm.data.bones["lid_l"].head_local
    band = max([v.co.z for p in parts if p[0].startswith("Legs_") for v in p[1].data.vertices], default=hip_z + 0.1) - 0.01
    info = {}
    beard_png = os.path.join(tmp, "dwarf_beard.png")
    if any("grow" in p[7] for p in parts):
        beard_picture(beard_png)
    skin_bvh = BVHTree.FromPolygons([v.co.copy() for v in h.data.vertices], [list(f.vertices) for f in h.data.polygons])
    def dress(name, o, cut, ratio, size, tint, covers, flags, pic):
        strip(o, bones)
        if "scalp" in spec and name.startswith("Hair_"):
            clear_scalp(o, skin_bvh, spec["scalp"])
        if "skirt" in flags:
            skirt_weights(o, hip_z)
        if "seat" in flags:
            seat_weights(o, hems[1 if name.startswith("Top_") else 0])
        if "head" in flags:
            follow_head(o, arm)
            open_hood(o, eye, max(v.co.z for v in h.data.vertices))
        if "tuck" in flags:
            girth(o, 0.0, band, yc, -0.025)
        if "over" in flags:
            girth(o, hip_z - 0.3, band + 0.06, yc, 0.014)
            if "seat" in flags:                                    # (a dwarf's tunic ends at the knee: its hem flared, the trousers' gather under it drawn in)
                flare(o, hip_z - 0.06, hip_z - 0.22, yc, 0.016)
        if "seat" in flags and name.startswith("Legs_"):
            slim(o, arm, hip_z - 0.31, hip_z - 0.1, 0.012)
        decimate(o, ratio)
        if name.split("_")[0] in ("Top", "Legs", "Feet", "Hood") and fill_pinholes(o):         # (after the thinning: it leaves its own)
            print("FOLK %s: a pinhole closed in %s" % (body, name))
        swap = os.path.join(user, "eyes", "materials", EYES + "_eye.png") if name == "Eyes" else (beard_png if "grow" in flags else None)
        brow = name == "Brows" and tint != ""                # (a dwarf's: every stroke kept, and its dark and light)
        plain_material(o, name, cut, size, tint != "", tmp, pic, swap, 0.2 if "flat" in flags else (0.5 if tint == "hair" and not brow else 1.0),
                       3.0 if brow else 1.0)
        o.name = "G_" + name
        o.data.name = "G_" + name
        info[name] = {"cut": cut, "tint": tint, "covers": list(covers), "tris": sum(len(p.vertices) - 2 for p in o.data.polygons)}
    for part in parts:
        dress(*part)
    ob = {q[0]: q[1] for q in parts}
    if spec["pieces"] is WOMAN:                                # (a woman's tops end under her skirt)
        for nm in ("Top_smock", "Top_wool"):
            tuck_under(ob[nm], ob["Legs_skirt"], yc)
    if "Top_smock" in ob and "Legs_trews" in ob:               # (a tunic over trousers hangs clear of the thighs)
        print("FOLK %s: the tunic's hem moved off %d thighs' points" % (body, clear_legs(ob["Top_smock"], ob["Legs_trews"], yc, hip_z, hip_z - 0.45)))
    if "Feet_shoes" in ob:                                     # (a shoe's heel stays inside the trouser leg over it)
        print("FOLK %s: %d shoe points drawn in under the trousers" % (body, sum(tuck_shoe(ob["Feet_shoes"], ob[n]) for n in ("Legs_trews", "Legs_wool") if n in ob)))
    if "Hood_up" in ob:                                        # (a raised hood's collar lies on the shoulders, over the tops it is worn with)
        print("FOLK %s: the hood's collar %d faces" % (body, hood_collar(ob["Hood_up"], arm, [h] + [ob[n] for n in ("Top_wool", "Top_smock") if n in ob], yc)))
    if "Hood_off" in ob:                                        # (a lowered hood lies on the back, not standing off it)
        drape_hood(ob["Hood_off"], [h] + [q[1] for q in parts if q[0].startswith("Top_")])
    for q in parts:                                            # (what was cut or added since the dressing: the count is the file's)
        info[q[0]]["tris"] = sum(len(f.vertices) - 2 for f in q[1].data.polygons)
    for p in parts:                                            # (after the loop: the tops stand where they will)
        if "grow" in p[7]:
            grow(p[1], [h] + [q[1] for q in parts if q[0].startswith("Top_")], arm.data.bones["jaw"].head_local.z - 0.02,
                 GROW[p[0][6:]], "spine_03", next(q[1] for q in parts if q[0] == "Beard_tash"), eye.z + 0.012, arm.data.bones["head"].head_local.y)
            info[p[0]]["tris"] = sum(len(f.vertices) - 2 for f in p[1].data.polygons)
    tops = bvh_of([h] + [q[1] for q in parts if q[0].startswith("Top_")])
    for p in parts:
        if p[0] in ("Hair_long", "Hair_tail"):
            lay_back(p[1], tops, arm.data.bones["neck_01"].head_local.z + 0.04)
    for name in spec.get("made", ()):                         # (what no asset pack has: MADE)
        pname, pic, tint, cut, flags = MADE[name]
        if name == "nape":
            o = nape_hair(next(q[1] for q in parts if q[0] == "Hair_long"), arm.data.bones["lid_l"].head_local.z - 0.008,
                          arm.data.bones["head"].head_local.y - 0.015)
        elif name == "apron":
            o = apron_piece(h, arm, [h] + [q[1] for q in parts if q[0] in ("Top_smock", "Legs_trews")], tmp)
        else:
            o = head_gear(name, h, arm, skin_bvh, tmp)
        parts.append((pname, o, cut, 1.0, 512, tint, (), flags, pic))
        dress(*parts[-1])
        if not o.modifiers:                                    # (a made piece has no armature of its own: without one it exports unskinned and stays where the body stood at rest)
            o.parent, o.matrix_parent_inverse = arm, h.matrix_parent_inverse.copy()
            o.modifiers.new("Armature", "ARMATURE").object = arm
    strip(h, bones)
    decimate(h, BODY_RATIO, BODY_KEEP)
    plain_material(h, "Skin", False, 2048, False, tmp, "skin_" + spec["skin"])
    top = max(v.co.z for v in h.data.vertices)
    data = {"height": top, "joints": joints(arm, h, top), "pieces": info,
            "skins": {k: "folk_skin_%s.webp" % v for k, v in spec.get("skins", {}).items()}}
    for key, name in spec.get("skins", {}).items():            # another face for the same body: the skin's picture alone
        d = os.path.join(user, "skins", name)
        mh = open(asset(user, "skins", name, ".mhmat")).read().split("diffuseTexture")[1].split()[0]
        img = bpy.data.images.load(os.path.join(d, mh))
        picture(img, 2048, False, tmp)
        os.makedirs(os.path.join(OUT, TEX), exist_ok=True)
        img.filepath_raw = os.path.join(OUT, TEX, data["skins"][key])
        img.file_format = "WEBP"
        bpy.context.scene.render.image_settings.quality = 85
        img.save()
    skin = []
    hug_cuffs(h, arm, [q[1] for q in parts if q[0].startswith("Top_")])
    for r, o in regions(h, arm, arm.users_collection[0], [q[1] for q in parts if q[0].startswith("Top_")]):
        o.name = "G_Skin_" + r
        o.data.name = "G_Skin_" + r
        skin.append(o)
        info["Skin_" + r] = {"cut": False, "tint": "", "covers": [], "tris": sum(len(p.vertices) - 2 for p in o.data.polygons)}
    for b in arm.data.bones:
        b.name = BONES.get(b.name, b.name)  # the vertex groups follow their bones' names (a hem bone keeps its own)
    arm.name = "UmbralHumanoid"
    arm.data.name = "UmbralHumanoid"
    print("FOLK %s %.3f m: %s" % (body, top, ", ".join("%s %d" % (k, v["tris"]) for k, v in info.items())))
    return arm, [p[1] for p in parts] + skin, data


def export(body, arm, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in [arm] + objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    path = os.path.join(OUT, "folk_%s.gltf" % body)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLTF_SEPARATE", export_texture_dir=TEX, use_selection=True, export_skins=True,
                              export_animations=False, export_morph=False, export_apply=False, export_yup=True,
                              export_tangents=False, export_image_format="WEBP", export_image_quality=82)
    print("FOLK exported %s %d KB" % (os.path.relpath(path, ROOT), os.path.getsize(path[:-4] + "bin") // 1024))


def write_data(body, data):
    """This body's entry in core/life/village/folk_data.gd (the other bodies' entries are kept)."""
    mark = "\t&\"%s\": " % body
    lines = open(DATA).read().splitlines() if os.path.exists(DATA) else [
        "extends RefCounted", "## GENERATED by tools/blender/aaa_folk.py: do not edit. The folk's authored bodies: where their joints are",
        "## (the rig's space: its right +x, front -z, metres at the model's own size) and the pieces each can wear.",
        "", "const BODIES := {", "}"]
    lines = [ln for ln in lines if not ln.startswith(mark)]
    j = ", ".join('&"%s": Vector3(%.4f, %.4f, %.4f)' % ((k,) + v) for k, v in data["joints"].items())
    pc = ", ".join('&"%s": {"cut": %s, "tint": &"%s", "covers": [%s]}' % (
        k, "true" if v["cut"] else "false", v["tint"], ", ".join('&"%s"' % c for c in v["covers"])) for k, v in data["pieces"].items())
    lines.insert(lines.index("}"), '%s{"height": %.4f, "skins": {%s}, "joints": {%s}, "pieces": {%s}},' % (
        mark, data["height"], ", ".join('&"%s": "%s"' % kv for kv in data["skins"].items()), j, pc))
    open(DATA, "w").write("\n".join(lines) + "\n")


def save_rig(arm):
    """The bare rig for the clip retarget: a copy, so the built scene is left as it is."""
    c = arm.copy()
    c.data = arm.data.copy()
    c.name = "FolkRig"
    os.makedirs(os.path.dirname(RIG_BLEND), exist_ok=True)
    bpy.data.libraries.write(RIG_BLEND, {c, c.data}, fake_user=True)
    bpy.data.objects.remove(c)


def main():
    """--body NAME[,NAME...]: every body in one Blender process (the guard queue is shared: one run, not one per body);
    --blend FILE (one body only) saves the scene to look at."""
    a = sys.argv[sys.argv.index("--") + 1:]
    for body in (a[a.index("--body") + 1] if "--body" in a else "man").split(","):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        tmp = os.path.join(bpy.app.tempdir, "folk_" + body)
        os.makedirs(tmp, exist_ok=True)
        arm, objs, data = build(body, tmp)
        if body == "man":
            save_rig(arm)
        if "--blend" in a:
            bpy.ops.wm.save_as_mainfile(filepath=a[a.index("--blend") + 1])
        export(body, arm, objs)
        write_data(body, data)


if __name__ == "__main__":
    main()
