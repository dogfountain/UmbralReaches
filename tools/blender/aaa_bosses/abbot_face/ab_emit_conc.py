"""the Abbot's socket glow: concentrate the baked emission on the embers (out = in * in/max * 0.9), so the orbit's walls stay dark and read as sockets, not two lamps."""
import sys; sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import texio, numpy as np
p = sys.argv[1]; a = texio.load(p).astype(float); m = max(a.max(), 1.0)
b = np.clip(a * (a / m) * 0.9, 0, 255).astype(np.uint8); texio.save_jpg(b, p, q=95)
print("emit conc: max %.0f -> %.0f, lit(>20) %d -> %d" % (m, b.max(), (a.max(2) > 20).sum(), (b.max(2) > 20).sum()))
