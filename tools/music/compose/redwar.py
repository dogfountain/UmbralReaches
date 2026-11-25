"""The martial backbone (Red War build style, never its tunes): snare and field-drum cadences, big timpani, driving low-string ostinatos (spiccato and marcato),
heroic horn and trombone themes in unison and octaves, trumpet calls, mournful solo strings, grand swelling climaxes. One builder, but EVERY piece hands it its own
configuration (cfg): its own meter and rhythm cells, its own theme and fanfare, its own lead instruments, and its own FORM (the section plan that says which
layers sound in which bars: through-composed, ostinato-built, theme and variations, call and response), so no two pieces share a recipe.

cfg keys (all optional but `form`, `theme`):
  step      grid step in beats (0.25: sixteenths in 4/4; 0.5 for a bar of 7 eighth-note beats)
  ost       [A, A', B] ostinato grids; fill  the grid of the last bar of a section; cyc  scale steps the ostinato cycles through
  bass, timp, snare, field, stab   lists of grids (chosen by the chunk's variant and the bar)
  art       "stac" (spiccato) or "sus"; ost_inst  the ostinato's strings; arp  the arpeggio instruments (or None)
  theme     degree tokens; vars  a transform per statement ("plain","aug","inv","lift","fast"); brass  instruments for the unison (horn, trombone, ...)
  call      a trumpet fanfare's tokens; answer  tokens the strings answer with; lament  a slow solo line for loss
  form      [(bars, "layer layer ...")] covering the piece: layers ost bass timp snare field stab arp theme call answer mourn climax fill"""
from compose.dsl import invert, stretch, lift
from compose.cine import N, fit, grid, line, subnote, riser
from compose import motion as M


def _bar_layers(q, form):
    out, bar = {}, 0
    sec_start = {}
    for n, layers in form:
        names = set(layers.split())
        for k in range(n):
            if bar + k < q.p.bars:
                out[bar + k] = names
        sec_start[bar] = (n, names)
        bar += n
    return out, sec_start


def _vary(tokens, kind):
    if kind == "aug":
        return stretch(tokens, 1.8)
    if kind == "inv":
        return invert(tokens, 3)
    if kind == "lift":
        return lift(tokens, 2)
    if kind == "fast":
        return stretch(tokens, 0.6)
    return tokens


def _fit_tokens(tokens, beats):
    out, t = [], 0.0
    for tok in tokens:
        if t + tok[1] > beats:
            break
        out.append(tok)
        t += tok[1]
    return out


def combat(q, cfg, hs, st_lo, st_hi, name=""):
    """Write the martial layers of one piece into stems st_lo (the floor: ostinato, bass, drums, stabs) and st_hi (the heat: arpeggios, snare, themes, calls)."""
    bpb = q.bpb
    step = cfg.get("step", 0.25)
    art = cfg.get("art", "stac")
    bl, starts = _bar_layers(q, cfg["form"])
    hmap = {}
    for h in hs:
        for k in range(h["n"]):
            hmap[h["b"] + k] = (h, k)

    def tr(n, inst, stem, **kw):
        kw.setdefault("sends", {"hall": 0.25})
        return q.track(name + n, inst, stem, **kw)
    co = tr("cello_ostinato", cfg.get("ost_inst", "cello_ens"), st_lo, art=art, gain_db=-1.0, humanize={"ms": 3.0, "vel": 5})
    bo = tr("bass_ostinato", "bass_ens", st_lo, art=art, gain_db=5.0, humanize={"ms": 3.0, "vel": 5})
    tp = tr("timpani", "timpani", st_lo, art="hit", gain_db=3.0, sends={"hall": 0.4}, humanize={"ms": 4.0, "vel": 5})
    fd = tr("field_drum", "field_drum", st_lo, art="hit", gain_db=1.0, sends={"hall": 0.4}, humanize={"ms": 4.0, "vel": 5})
    sn = tr("march_snare", "march_snare", st_hi, art="hit", gain_db=1.0, sends={"hall": 0.3}, humanize={"ms": 3.0, "vel": 5})
    sb = tr("stabs", "trombone", st_lo, gain_db=-1.0, sends={"hall": 0.4})
    arps = [tr("arp_" + i, i, st_hi, art="stac", gain_db=-1.0 - 2 * k, humanize={"ms": 3.0, "vel": 5}) for k, i in enumerate(cfg.get("arp", ("violin_ens", "viola_ens")) or ())]
    brass = [tr("theme_" + i, i, st_hi if k else st_hi, legato=True, gain_db=0.0 - 2 * k, sends={"hall": 0.45}) for k, i in enumerate(cfg.get("brass", ("horn_ens", "trombone")))]
    tru = tr("trumpet_call", "trumpet", st_hi, legato=True, gain_db=-1.0, sends={"hall": 0.5})
    lam = tr("lament_strings", "violin_solo", st_hi, legato=True, gain_db=0.0, sends={"hall": 0.8})
    lam2 = tr("lament_cello", "cello_solo", st_hi, legato=True, gain_db=0.0, sends={"hall": 0.8})
    ans = tr("answer_strings", cfg.get("answer_inst", "violin_ens"), st_hi, legato=True, gain_db=-1.0, sends={"hall": 0.6})
    nst = 0
    for b in range(q.p.bars):
        L = bl.get(b, set())
        h, k = hmap.get(b, (hs[-1], 0))
        v, r = h["v"], h["root"]
        sec_n, sec_names = None, None
        fill = "fill" in L and (b + 1 not in bl or bl[b + 1] != L)
        cyc_steps = cfg.get("cyc", (0, 0, 1, 0, 0, 0, 2, 1))
        cyc = [M.step(q, r, s_, cfg.get("ost_oct", 2)) for s_ in cyc_steps]
        lo = subnote(q, r)
        lo = lo if lo >= 33 else lo + 12
        if "ost" in L:
            pat = cfg["fill"] if fill else cfg["ost"][(v + k) % len(cfg["ost"])]
            if fill:
                run = [M.step(q, r, s_, 2) for s_ in range(0, 8)]
                grid(q, co, b, pat, run, 96, step, art=art)
            else:
                grid(q, co, b, pat, cyc, 88 + (6 if "marc" in cfg.get("feel", "") else 0), step, art=art)
        if "bass" in L:
            grid(q, bo, b, cfg["bass"][(v + k) % len(cfg["bass"])], lo, 90, step, art=art)
        if "timp" in L:
            grid(q, tp, b, cfg["timp"][(v + k) % len(cfg["timp"])], fit(N(q, r, 2), 38, 50), 100, step, art="hit")
        if "field" in L:
            grid(q, fd, b, cfg["field"][(v + k) % len(cfg["field"])], 60, 100, step, art="hit")
        if "snare" in L:
            grid(q, sn, b, cfg["snare"][(v + k) % len(cfg["snare"])], 60, 94, step, art="hit")
        if "stab" in L:
            grid(q, sb, b, cfg["stab"][(v + k) % len(cfg["stab"])], [N(q, r, 2), N(q, r + 7, 2)], 80, step, art="")
        if "arp" in L and arps:
            tones = [M.step(q, r, s_, 4) for s_ in (0, 2, 4, 7)]
            order = {0: tones + tones[::-1][1:3], 1: tones[::-1] + tones[1:3], 2: [tones[0], tones[2], tones[1], tones[3]] * 2, 3: tones + [tones[3], tones[2]]}[v]
            n_per = int(bpb / cfg.get("arp_step", 0.5))
            for j, a_ in enumerate(arps):
                a_.notes.extend([[q.beat(b) + t_ * cfg.get("arp_step", 0.5), 0.4, order[(t_ + j) % len(order)] + (0 if j == 0 else -12), 62 - 6 * j, "stac"] for t_ in range(n_per)])
    # statements: the theme in unison and octaves at the start of each section that has it, varied by the form's order; calls and answers; mourning; climaxes
    for sb_, (n, names) in sorted(starts.items()):
        beats = n * bpb
        if "theme" in names:
            kind = cfg.get("vars", ("plain",))[nst % len(cfg.get("vars", ("plain",)))]
            nst += 1
            toks = _fit_tokens(_vary(cfg["theme"], kind), beats - 1.0)
            for i, br in enumerate(brass):
                line(q, br, sb_, toks, vel=100 - 4 * i, art="sus", oct_=-1 - i, scale=cfg.get("theme_scale", 1.0))
            if cfg.get("theme_trumpet", True):
                line(q, tru, sb_, toks, vel=86, art="sus", oct_=0, scale=cfg.get("theme_scale", 1.0))
        if "call" in names and cfg.get("call"):
            line(q, tru, sb_ + max(0, n - 3), _fit_tokens(cfg["call"], 3 * bpb - 0.5), vel=100, art="sus", oct_=0)
        if "answer" in names and cfg.get("answer"):
            line(q, ans, sb_ + max(0, n // 2), _fit_tokens(cfg["answer"], (n - n // 2) * bpb - 0.5), vel=70, art="sus", oct_=0)
        if "mourn" in names and cfg.get("lament"):
            toks = _fit_tokens(stretch(cfg["lament"], 1.6), beats - 0.5)
            line(q, lam, sb_, toks, vel=56, art="sus", oct_=0)
            line(q, lam2, sb_, toks, vel=50, art="sus", oct_=-1)
        if "climax" in names and n >= 3:
            riser(q, sb_ + n - 2, 0.0, 2, st_hi, gain=-4.0)
            tr_ = tr("climax_roll_%d" % sb_, "timpani", st_lo, art="roll", gain_db=2.0, sends={"hall": 0.6})
            tr_.add(q.beat(sb_ + n - 3), 3 * bpb, fit(N(q, 0, 2), 38, 50), 80, "roll+swell")
    return co, bo
