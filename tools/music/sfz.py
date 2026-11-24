"""An SFZ parser for the sample libraries (VSCO 2 CE, VCSL). Reads the opcodes the renderer uses; unknown ones are kept and ignored.

  inst = load_sfz("art/audio/_libs/vsco2/Strings/Cello.sfz")
  inst.regions               every region with its inherited opcodes resolved (global -> master -> group -> region)
  inst.pick(key, vel, rng)   the region to play (velocity layers, round-robin by seq_* or lorand/hirand), the nearest key when none covers it

Handled: <control> default_path, <global> <master> <group> <region> inheritance, // and /* */ comments, #define $VAR, #include,
sample paths with spaces (a value runs to the next opcode), key= / lokey / hikey / pitch_keycenter (numbers or names like c#4),
lovel / hivel, lorand / hirand, seq_length / seq_position, loop_mode, loop_start / loop_end, offset / end, tune / transpose,
volume, ampeg_attack / ampeg_release, pan."""
import os, re

NOTES = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}


def note_number(v):
    """60, "60" or a name: c4 = 60, "c#4", "db3", "f-1"."""
    s = str(v).strip().lower()
    if re.fullmatch(r"-?\d+", s):
        return int(s)
    m = re.fullmatch(r"([a-g])([#b]?)(-?\d+)", s)
    if not m:
        raise ValueError("bad note: %r" % v)
    n = NOTES[m.group(1)] + (1 if m.group(2) == "#" else -1 if m.group(2) == "b" else 0)
    return (int(m.group(3)) + 1) * 12 + n


FLOAT_OPS = {"tune", "volume", "pan", "ampeg_attack", "ampeg_release", "ampeg_decay", "ampeg_sustain", "lorand", "hirand"}
INT_OPS = {"lovel", "hivel", "seq_length", "seq_position", "transpose", "offset", "end", "loop_start", "loop_end", "group", "off_by"}
KEY_OPS = {"lokey", "hikey", "key", "pitch_keycenter"}


class Region:
    def __init__(self, ops, base_dir):
        o = dict(ops)
        if "key" in o:
            o.setdefault("lokey", o["key"]); o.setdefault("hikey", o["key"]); o.setdefault("pitch_keycenter", o["key"])
        self.ops = o
        self.sample = os.path.normpath(os.path.join(base_dir, o.get("default_path", "").replace("\\", "/"), o["sample"].replace("\\", "/"))) if "sample" in o else None
        self.lokey = o.get("lokey", 0); self.hikey = o.get("hikey", 127)
        self.keycenter = o.get("pitch_keycenter", 60)
        self.lovel = o.get("lovel", 0); self.hivel = o.get("hivel", 127)
        self.lorand = float(o.get("lorand", 0.0)); self.hirand = float(o.get("hirand", 1.0))
        self.seq_length = int(o.get("seq_length", 1)); self.seq_position = int(o.get("seq_position", 1))
        self.loop_mode = o.get("loop_mode", "no_loop")
        self.loop_start = o.get("loop_start"); self.loop_end = o.get("loop_end")
        self.offset = int(o.get("offset", 0)); self.end = o.get("end")
        self.tune = float(o.get("tune", 0)) + 100.0 * float(o.get("transpose", 0))     # cents
        self.volume = float(o.get("volume", 0.0))
        self.attack = float(o.get("ampeg_attack", 0.004)); self.release = float(o.get("ampeg_release", 0.35))
        self.keytrack = float(o.get("pitch_keytrack", 100)) / 100.0       # 0: an unpitched sample (a drum) plays at its own pitch
        self.pan = max(-1.0, min(1.0, float(o.get("pan", 0.0)) / 100.0))
        self.looped = self.loop_mode in ("loop_continuous", "loop_sustain")

    def __repr__(self):
        return "Region(%s keys %d-%d vel %d-%d)" % (os.path.basename(self.sample or "?"), self.lokey, self.hikey, self.lovel, self.hivel)


class Instrument:
    def __init__(self, regions, path=""):
        self.regions = [r for r in regions if r.sample]
        self.path = path
        self._seq = 0

    def pick(self, key, vel, rng):
        """The region for (key, vel): velocity layers, round-robin by seq_* (cycling) or lorand/hirand (random); when no region
        covers the key (a sparse library) the nearest keycenter is borrowed and pitched."""
        hit = [r for r in self.regions if r.lokey <= key <= r.hikey and r.lovel <= vel <= r.hivel]
        if not hit:
            pool = [r for r in self.regions if r.lovel <= vel <= r.hivel] or self.regions
            if not pool:
                return None
            best = min(abs(r.keycenter - key) for r in pool)
            hit = [r for r in pool if abs(r.keycenter - key) == best]
        seq = [r for r in hit if r.seq_length > 1]
        if seq:
            self._seq += 1
            want = (self._seq - 1) % max(r.seq_length for r in seq) + 1
            m = [r for r in seq if r.seq_position == want]
            if m:
                return m[0]
        rnd = [r for r in hit if r.lorand > 0.0 or r.hirand < 1.0]
        if rnd:
            x = float(rng.random())
            m = [r for r in rnd if r.lorand <= x < r.hirand]
            if m:
                return m[0]
        plain = [r for r in hit if r.seq_length <= 1 and r.lorand <= 0.0 and r.hirand >= 1.0] or hit
        return plain[int(rng.integers(len(plain)))] if len(plain) > 1 else plain[0]


def _strip(text):
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return re.sub(r"//[^\n]*", "", text)


def _opcodes(chunk):
    """`a=1 sample=My File.wav b=2` -> {a: 1, sample: "My File.wav", b: 2}: a value runs up to the next `name=`."""
    out = {}
    parts = re.split(r"(?:(?<=\s)|^)([A-Za-z_][A-Za-z0-9_]*)=", chunk)
    for i in range(1, len(parts) - 1, 2):
        k, v = parts[i], parts[i + 1].strip()
        try:
            if k in KEY_OPS:
                v = note_number(v)
            elif k in FLOAT_OPS:
                v = float(v)
            elif k in INT_OPS:
                v = int(float(v))
        except ValueError:
            pass
        out[k] = v
    return out


def parse_sfz(text, base_dir=""):
    defs = {}
    text = _strip(text)
    for m in re.finditer(r"#define\s+(\$\w+)\s+(\S+)", text):
        defs[m.group(1)] = m.group(2)
    text = re.sub(r"#define[^\n]*", "", text)
    for k in sorted(defs, key=len, reverse=True):
        text = text.replace(k, defs[k])

    def inc(m):
        p = os.path.join(base_dir, m.group(1))
        return _strip(open(p, encoding="utf-8", errors="replace").read()) if os.path.exists(p) else ""
    text = re.sub(r'#include\s+"([^"]+)"', inc, text)
    tokens = re.split(r"<(control|global|master|group|region|curve|effect|midi)>", text)
    scope = {"global": {}, "master": {}, "group": {}}
    regions = []
    default_path = ""
    for i in range(1, len(tokens) - 1, 2):
        head, ops = tokens[i], _opcodes(tokens[i + 1])
        if head == "control":
            default_path = ops.get("default_path", default_path)
        elif head == "global":
            scope = {"global": ops, "master": {}, "group": {}}
        elif head == "master":
            scope["master"] = ops; scope["group"] = {}
        elif head == "group":
            scope["group"] = ops
        elif head == "region":
            merged = {}
            for s in ("global", "master", "group"):
                merged.update(scope[s])
            merged.update(ops)
            merged["default_path"] = default_path
            if "sample" in merged:
                regions.append(Region(merged, base_dir))
    return regions


def load_sfz(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        regions = parse_sfz(f.read(), os.path.dirname(os.path.abspath(path)))
    return Instrument(regions, path)
