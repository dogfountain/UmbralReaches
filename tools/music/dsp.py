"""Small numpy DSP kit for the music renderer: WAV io, cubic resampling, FFT convolution, a synthetic reverb, K-weighting.
No scipy. Stereo buffers are float32 arrays shaped (n, 2). Runs on any numpy (Blender's bundled python has one)."""
import os, subprocess, tempfile, wave
import numpy as np

SR = 48000


def to_stereo(x):
    x = np.asarray(x, dtype=np.float32)
    if x.ndim == 1:
        return np.stack([x, x], axis=1)
    if x.shape[1] == 1:
        return np.repeat(x, 2, axis=1)
    return x[:, :2].copy()


def read_wav(path):
    """-> (float32 array (n, ch), sample rate). PCM 8/16/24/32 through `wave`; anything else (flac, ogg, float) through ffmpeg."""
    try:
        with wave.open(path, "rb") as w:
            ch, sw, sr, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
            raw = w.readframes(n)
        if sw == 2:
            a = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
        elif sw == 3:
            b = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3)
            v = (b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8) | (b[:, 2].astype(np.int32) << 16))
            v = np.where(v >= 1 << 23, v - (1 << 24), v)
            a = v.astype(np.float32) / 8388608.0
        elif sw == 4:
            a = np.frombuffer(raw, dtype="<i4").astype(np.float32) / 2147483648.0
        elif sw == 1:
            a = (np.frombuffer(raw, dtype=np.uint8).astype(np.float32) - 128.0) / 128.0
        else:
            raise ValueError("sample width")
        return a.reshape(-1, ch), sr
    except (wave.Error, ValueError, EOFError):
        return _read_ffmpeg(path)


def _read_ffmpeg(path):
    with tempfile.TemporaryDirectory() as d:
        out = os.path.join(d, "x.f32")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-f", "f32le", "-ar", str(SR), "-ac", "2", out], check=True)
        a = np.fromfile(out, dtype="<f4")
    return a.reshape(-1, 2), SR


def write_wav(path, x, sr=SR, bits=24):
    x = np.clip(np.asarray(x, dtype=np.float64), -1.0, 1.0)
    if x.ndim == 1:
        x = x[:, None]
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(x.shape[1]); w.setframerate(sr)
        if bits == 16:
            w.setsampwidth(2); w.writeframes((x * 32767.0).astype("<i2").tobytes())
        else:
            w.setsampwidth(3)
            v = (x * 8388607.0).astype(np.int32).reshape(-1)
            b = np.stack([v & 255, (v >> 8) & 255, (v >> 16) & 255], axis=1).astype(np.uint8)
            w.writeframes(b.tobytes())


def encode_ogg(wav_path, ogg_path, quality=5):
    """libvorbis through ffmpeg; returns False when ffmpeg or the encoder is missing (the caller keeps the WAV)."""
    try:
        r = subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav_path, "-c:a", "libvorbis", "-q:a", str(quality), ogg_path],
                           capture_output=True)
        if r.returncode == 0 and os.path.exists(ogg_path):
            return True
    except FileNotFoundError:
        pass
    # an ffmpeg built without libvorbis (Homebrew's, Nov 2026): the reference encoder, oggenc (brew install vorbis-tools)
    try:
        r = subprocess.run(["oggenc", "-Q", "-q", str(quality), "-o", ogg_path, wav_path], capture_output=True)
        return r.returncode == 0 and os.path.exists(ogg_path)
    except FileNotFoundError:
        return False


def resample_ratio(x, ratio, n_out=None):
    """Read `x` (n, ch) at `ratio` source frames per output frame with Catmull-Rom interpolation (ratio 2 = an octave up)."""
    n = x.shape[0]
    if n_out is None:
        n_out = int(np.floor((n - 1) / ratio)) + 1
    pos = np.arange(n_out, dtype=np.float64) * ratio
    i = np.floor(pos).astype(np.int64)
    f = (pos - i).astype(np.float32)[:, None]
    p = np.pad(x, ((1, 2), (0, 0)))
    i1 = np.clip(i + 1, 1, p.shape[0] - 3)
    y0, y1, y2, y3 = p[i1 - 1], p[i1], p[i1 + 1], p[i1 + 2]
    return 0.5 * ((2 * y1) + (-y0 + y2) * f + (2 * y0 - 5 * y1 + 4 * y2 - y3) * f * f + (-y0 + 3 * y1 - 3 * y2 + y3) * f * f * f)


def fft_convolve(x, ir):
    """Per channel linear convolution by FFT. x (n, 2), ir (m, 2) -> (n + m - 1, 2)."""
    n = x.shape[0] + ir.shape[0] - 1
    size = 1 << int(np.ceil(np.log2(max(n, 2))))
    out = np.zeros((n, 2), dtype=np.float32)
    for c in range(2):
        out[:, c] = np.fft.irfft(np.fft.rfft(x[:, c], size) * np.fft.rfft(ir[:, c], size), size)[:n]
    return out


def air_shelf(x, db, f_lo=4500.0, f_hi=9000.0):
    """A smooth high shelf: +db from f_hi up, 0 below f_lo (the 6-12 kHz lift that keeps a dark mix from sounding muffled)."""
    n = x.shape[0]
    size = 1 << int(np.ceil(np.log2(max(n, 2))))
    fr = np.fft.rfftfreq(size, 1.0 / SR)
    t = np.clip((fr - f_lo) / (f_hi - f_lo), 0.0, 1.0)
    g = 10.0 ** (db * (t * t * (3.0 - 2.0 * t)) / 20.0)
    out = np.empty_like(x)
    for c in range(x.shape[1]):
        out[:, c] = np.fft.irfft(np.fft.rfft(x[:, c], size) * g, size)[:n]
    return out


def eq_bell(x, f0, octaves, db):
    """A smooth bell in log-frequency (gaussian, `octaves` wide at one sigma) of `db` at f0 Hz: a cut keeps 1-4 kHz light under dialogue, or the
    200-500 Hz mud out of a stack of busy stems."""
    n = x.shape[0]
    size = 1 << int(np.ceil(np.log2(max(n, 2))))
    fr = np.maximum(np.fft.rfftfreq(size, 1.0 / SR), 1.0)
    g = 10.0 ** (db * np.exp(-0.5 * (np.log2(fr / f0) / octaves) ** 2) / 20.0)
    out = np.empty_like(x)
    for c in range(x.shape[1]):
        out[:, c] = np.fft.irfft(np.fft.rfft(x[:, c], size) * g, size)[:n]
    return out


def reverb_ir(rt60=4.0, predelay=0.03, damp=0.5, brightness=0.6, seed=1, sr=SR):
    """A synthetic hall: stereo noise whose three bands decay at their own rates (lows linger, highs go first as `damp` rises)."""
    rng = np.random.default_rng(seed)
    n = int(rt60 * 1.15 * sr)
    t = np.arange(n) / sr
    ir = np.zeros((n, 2), dtype=np.float32)
    freqs = np.fft.rfftfreq(n, 1.0 / sr)
    for c in range(2):
        spec = np.fft.rfft(rng.standard_normal(n))
        for lo, hi, mult, amp in ((0, 300, 1.25, 0.8), (300, 3000, 1.0, 1.0), (3000, 24000, max(0.15, 1.0 - damp), brightness)):
            band = np.fft.irfft(spec * ((freqs >= lo) & (freqs < hi)), n)
            band *= np.exp(-6.9078 * t / (rt60 * mult)) * amp
            ir[:, c] += band.astype(np.float32)
    k = int(predelay * sr)
    ir = np.concatenate([np.zeros((k, 2), np.float32), ir])
    ramp = min(int(0.004 * sr), ir.shape[0] - k)
    ir[k:k + ramp] *= np.linspace(0, 1, ramp, dtype=np.float32)[:, None]      # a soft onset: no click
    ir /= max(float(np.sqrt((ir ** 2).sum() / 2.0)), 1e-9)                    # unit energy per channel: wet level is a plain gain
    return ir


# --- loudness (ITU-R BS.1770) ---------------------------------------------------------------------------------------

def _biquad_response(b, a, w):
    z = np.exp(-1j * w)
    return (b[0] + b[1] * z + b[2] * z ** 2) / (a[0] + a[1] * z + a[2] * z ** 2)


def k_weight(x, sr=SR):
    """BS.1770 K-weighting (high shelf + high-pass) applied in the frequency domain, per channel; (n, ch) -> (n, ch)."""
    f0, q, g = 1681.974450955533, 0.7071752369554196, 3.999843853973347
    k = np.tan(np.pi * f0 / sr); vh = 10 ** (g / 20); vb = vh ** 0.4996667741545416
    a0 = 1 + k / q + k * k
    b1 = [(vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0]
    a1 = [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]
    f0, q = 38.13547087602444, 0.5003270373238773
    k = np.tan(np.pi * f0 / sr); a0 = 1 + k / q + k * k
    b2 = [1, -2, 1]; a2 = [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]
    n = x.shape[0]
    size = 1 << int(np.ceil(np.log2(max(n, 2))))
    w = 2 * np.pi * np.fft.rfftfreq(size)
    h = _biquad_response(b1, a1, w) * _biquad_response(b2, a2, w)
    out = np.zeros_like(x)
    for c in range(x.shape[1]):
        out[:, c] = np.fft.irfft(np.fft.rfft(x[:, c], size) * h, size)[:n]
    return out


def lufs(x, sr=SR):
    """Integrated loudness (LUFS), the standard's two gates: 400 ms blocks at 75% overlap, -70 absolute, -10 relative."""
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 1:
        x = x[:, None]
    y = k_weight(x, sr)
    blk, hop = int(0.4 * sr), int(0.1 * sr)
    if y.shape[0] < blk:
        y = np.pad(y, ((0, blk - y.shape[0]), (0, 0)))
    cs = np.concatenate([np.zeros((1, y.shape[1])), np.cumsum(y * y, axis=0)])
    starts = np.arange(0, y.shape[0] - blk + 1, hop)
    ms = ((cs[starts + blk] - cs[starts]) / blk).sum(axis=1)
    l = -0.691 + 10 * np.log10(np.maximum(ms, 1e-12))
    keep = l > -70.0
    if not keep.any():
        return -120.0
    rel = -0.691 + 10 * np.log10(ms[keep].mean()) - 10.0
    keep &= l > rel
    if not keep.any():
        return -120.0
    return float(-0.691 + 10 * np.log10(ms[keep].mean()))
