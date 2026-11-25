"""Every piece of the score, by id. `ALL[id]()` builds the Piece (note data); nothing renders here."""
from compose.suites import SUITES, build_suite
from compose.regions import SPECS as REGION_SPECS, build_region
from compose.bosses import SPECS as BOSS_SPECS, build_boss
from compose.stingers import STINGERS, build_stinger

ALL = {}
for _s in SUITES:
    ALL[_s] = (lambda s=_s: build_suite(s))
for _r in REGION_SPECS:
    ALL["region_" + _r] = (lambda r=_r: build_region(r))
for _b in BOSS_SPECS:
    ALL["boss_" + _b] = (lambda b=_b: build_boss(b))
for _t in STINGERS:
    ALL[_t] = (lambda t=_t: build_stinger(t))
from compose.interiors import INTERIORS, build_interior
for _i in INTERIORS:
    ALL[_i] = (lambda i=_i: build_interior(i))

from compose import v8
for _k in list(ALL):                                       # score v8: the articulation and organ pass after every builder
    ALL[_k] = (lambda f=ALL[_k]: v8.finish(f()))
