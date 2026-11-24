#!/usr/bin/env python3
"""The full SFX list: every sound the game plays, with a prompt and a layering recipe each, as sfx_list.json (and docs/sound_aaa/sfx_list.md).

  sfx_list.py            write tools/sfx_ai/sfx_list.json and docs/sound_aaa/sfx_list.md
  sfx_list.py --check    fail when the game plays a sound that has no prompt (cue ids, voice sets, kit files, beds and spots)

Sources of truth read from the game: core/audio/cue_bank.gd (RECIPES ids), core/vfx/enemy_bank.gd (voice sets, steps),
art/audio/{kit,player,life}/ (file stems), core/world/ambience.gd (BEDS, SPOTS). The NPC family babble (core/audio/family_voices.gd) is
Luke's rule ("keep babble") and stays synthesised: it is not on this list. UI/label art needs no sound.
Plain python 3, no numpy."""
import glob, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import sfx_prompts as P  # noqa: E402


def read(rel):
    return open(os.path.join(ROOT, rel), encoding="utf-8").read()


def game_cue_ids():
    return re.findall(r'^\t"([a-z0-9_]+)": \{"len"', read("core/audio/cue_bank.gd"), re.M)


def game_voice_sets():
    txt = read("core/vfx/enemy_bank.gd")
    sets = re.search(r"const SETS := \{(.*?)\n\}", txt, re.S).group(1)
    out = {}
    for m in re.finditer(r'"(\w+)": \{([^}]*)\}', sets):
        out[m.group(1)] = {a: int(n) for a, n in re.findall(r'"(\w+)": (\d+)', m.group(2))}
    return out


def kit_names():
    names = set()
    for d in ("kit", "player", "life"):
        for f in glob.glob(os.path.join(ROOT, "art", "audio", d, "*.wav")):
            names.add(re.sub(r"_\d+$", "", os.path.splitext(os.path.basename(f))[0]))
    return names


def game_beds_spots():
    txt = read("core/world/ambience.gd")
    beds = re.search(r"const BEDS := \{(.*?)\n\}", txt, re.S).group(1)
    spots = set(re.findall(r'\["([a-z_0-9:]+)", [0-9.]+, (?:[0-9.]+|"lava")\]', txt))
    return set(re.findall(r'^\t"(\w+)":', beds, re.M)), {s.split(":")[-1] for s in spots}


def layers_for(kind, desc):
    out = []
    for role, secs, hp, lp, gain, delay, prefix in P.LAYERS[kind]:
        out.append({"role": role, "prompt": "%s%s, %s" % (prefix, desc, P.HOUSE), "seconds": secs, "highpass_hz": hp, "lowpass_hz": lp,
                    "gain_db": gain, "delay_ms": delay})
    return out


def entry(sid, group, kind, secs, desc, takes=3, loop=False, **extra):
    e = {"id": sid, "group": group, "kind": kind, "final_seconds": secs, "takes": takes, "loop": loop, "negative_prompt": P.NEG,
         "layers": layers_for(kind, desc), "target_lufs": -20.0 if kind not in ("ambient_loop",) else -34.0}
    e.update(extra)
    return e


def build():
    items = []
    for sid, (kind, secs, desc) in P.CUES.items():
        grp = "ui" if sid.startswith("ui_") else "boss" if sid.startswith("boss_") else "stinger" if sid.startswith("stinger_") else \
            "race" if sid.startswith(("race_", "crowd_")) else "combat" if sid.startswith(("hurt_", "parry_", "block_", "crit_", "school_", "kill_", "tell_", "gloom_")) else "world"
        items.append(entry(sid, grp, kind, secs, desc, takes=1 if grp in ("boss", "stinger") else 3, cue_bank=True))
    sets = game_voice_sets()
    for fam, acts in sets.items():
        for act, n in acts.items():
            items.append(entry("enemy/%s/%s" % (fam, act), "creature", "voice", 1.5 if act not in ("die", "phase") else 3.0,
                               "%s, %s" % (P.FAMILIES[fam], P.ACTS[act]), takes=n))
    for body, bdesc in P.BODIES.items():
        for surf, sdesc in P.SURFACES.items():
            items.append(entry("enemy/step/%s_%s" % (body, surf), "step", "step", 0.4, "footstep of %s %s" % (bdesc, sdesc), takes=4))
    for name, (kind, secs, desc) in P.KIT.items():
        items.append(entry("kit/" + name, "kit", kind, secs, desc, takes=3, loop=kind == "ambient_loop"))
    for name, desc in P.BEDS.items():
        items.append(entry("bed/" + name, "ambience_bed", "ambient_loop", 30.0, desc, takes=1, loop=True, loop_crossfade_s=4.0))
    for name, desc in P.SPOTS.items():
        items.append(entry("spot/" + name, "ambience_spot", "spot", 4.0, desc, takes=4))
    return items


def check():
    items = {i["id"] for i in build()}
    bad = []
    for c in game_cue_ids():
        if c not in P.CUES:
            bad.append("cue_bank id without a prompt: " + c)
    for fam, acts in game_voice_sets().items():
        if fam not in P.FAMILIES:
            bad.append("voice set without a description: " + fam)
        for a in acts:
            if a not in P.ACTS:
                bad.append("voice act without a description: " + a)
    known = set(P.KIT)
    skip = {"step"}
    for k in kit_names():
        if k not in known and k not in P.FAMILIES and k not in skip and not re.match(r"(step|amb|alert|attack|die|flee|hurt|idle|stagger|windup)", k):
            bad.append("art/audio file family without a prompt: " + k)
    beds, spots = game_beds_spots()
    for b in beds:
        if b not in P.BEDS:
            bad.append("ambience bed without a prompt: " + b)
    for s in spots:
        if s not in P.SPOTS and not s.startswith(("life", "foley")) and s not in P.KIT:
            bad.append("ambience spot without a prompt: " + s)
    for b in bad:
        print("MISSING", b)
    print("%d sounds on the list; %d problems" % (len(items), len(bad)))
    return 1 if bad else 0


def markdown(items):
    by = {}
    for i in items:
        by.setdefault(i["group"], []).append(i)
    lines = ["# SFX list: every sound the game plays that the local model makes", "",
             "Generated by `tools/sfx_ai/sfx_list.py` from the game's banks (do not edit). %d sounds, %d takes in all, %d layers to generate." % (
                 len(items), sum(i["takes"] for i in items), sum(i["takes"] * len(i["layers"]) for i in items)), "",
             "Layering: each sound is generated per layer (transient + body + sub + tail as its kind says), aligned on the onset and summed "
             "by `tools/sfx_ai/post.py`. See `docs/sound_aaa/basis.md` for the recipe.", ""]
    for g, rows in by.items():
        lines += ["## %s (%d)" % (g, len(rows)), "", "| id | kind | final s | takes | layers | prompt |", "|---|---|---|---|---|---|"]
        for i in rows:
            desc = i["layers"][-1 if i["layers"][0]["role"] == "transient" and len(i["layers"]) == 2 else min(1, len(i["layers"]) - 1)]["prompt"]
            desc = desc.replace(", " + P.HOUSE, "")
            lines.append("| `%s` | %s | %.1f | %d | %s | %s |" % (i["id"], i["kind"], i["final_seconds"], i["takes"], "+".join(l["role"] for l in i["layers"]), desc))
        lines.append("")
    return "\n".join(lines)


def main():
    if "--check" in sys.argv:
        sys.exit(check())
    items = build()
    json.dump({"house": P.HOUSE, "negative": P.NEG, "rooms": P.ROOMS, "sounds": items}, open(os.path.join(HERE, "sfx_list.json"), "w"), indent=1)
    open(os.path.join(ROOT, "docs", "sound_aaa", "sfx_list.md"), "w").write(markdown(items))
    print("%d sounds, %d takes, %d layer generations" % (len(items), sum(i["takes"] for i in items), sum(i["takes"] * len(i["layers"]) for i in items)))


if __name__ == "__main__":
    main()
