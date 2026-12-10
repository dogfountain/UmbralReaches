#!/usr/bin/env python3
"""Runs the local text-to-audio model (Stable Audio Open 1.0 through diffusers) over sfx_list.json: one clip per layer per take.
Ready to run once the model is installed; it NEVER downloads (local_files_only) unless --allow-download is given.

  pip install torch diffusers transformers accelerate soundfile numpy     # in a venv, not Blender's python
  generate.py --model ~/models/stable-audio-open-1.0 --out /scratch/sao_raw [--only enemy/hollow] [--group creature] [--steps 100]
              [--device mps|cuda|cpu] [--resume] [--dry-run]
  then   post.py --raw /scratch/sao_raw --out art/audio_ai   (trim, layer, normalise, loop-crossfade)

Licence: Stable Audio Open's own licence has commercial terms. Read it before a sound made here is sold with the game, and list
each one in assets/provenance.csv with ai_generated = yes (docs/PROBLEMS.md H2). Nothing made here is in art/ yet.

Memory guard (the Mac crashed on a wired Blender, see the project notes): one clip at a time, float16 on cuda / float32 on mps and cpu,
the clip length capped at the model's 47 s, the cache emptied between clips. Output: <out>/<id with / as _>/take<N>/<role>.wav
(44.1 kHz stereo). Seeds are crc32(id, take, role): the same list renders the same sounds."""
import argparse, json, os, sys, time, zlib

HERE = os.path.dirname(os.path.abspath(__file__))


def seed_of(sid, take, role):
    return zlib.crc32(("%s|%d|%s" % (sid, take, role)).encode())


def jobs(spec, args):
    for s in spec["sounds"]:
        if args.only and not s["id"].startswith(args.only):
            continue
        if args.group and s["group"] != args.group:
            continue
        for take in range(s["takes"]):
            for lay in s["layers"]:
                path = os.path.join(args.out, s["id"].replace("/", "_"), "take%d" % take, lay["role"] + ".wav")
                if args.resume and os.path.exists(path):
                    continue
                yield s, take, lay, path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", default=os.environ.get("UMBRAL_SAO_MODEL", ""))
    ap.add_argument("--out", required=True)
    ap.add_argument("--list", default=os.path.join(HERE, "sfx_list.json"))
    ap.add_argument("--only", default="")
    ap.add_argument("--group", default="")
    ap.add_argument("--steps", type=int, default=100)
    ap.add_argument("--device", default="")
    ap.add_argument("--resume", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--allow-download", action="store_true", help="let diffusers fetch the model (Hugging Face login needed): off by default")
    args = ap.parse_args()
    spec = json.load(open(args.list))
    todo = list(jobs(spec, args))
    secs = sum(min(l["seconds"], 47.0) for _, _, l, _ in todo)
    print("%d clips, %.0f s of audio to generate" % (len(todo), secs))
    if args.dry_run:
        for s, take, lay, path in todo[:12]:
            print(" ", s["id"], take, lay["role"], "%.1fs" % lay["seconds"], "|", lay["prompt"][:90])
        return
    if not args.model:
        sys.exit("no model: pass --model PATH (a local stable-audio-open-1.0 folder) or set UMBRAL_SAO_MODEL")
    import numpy as np
    import soundfile as sf
    import torch
    from diffusers import StableAudioPipeline
    device = args.device or ("cuda" if torch.cuda.is_available() else "mps" if torch.backends.mps.is_available() else "cpu")
    dtype = torch.float16 if device == "cuda" else torch.float32
    pipe = StableAudioPipeline.from_pretrained(args.model, torch_dtype=dtype, local_files_only=not args.allow_download).to(device)
    sr = pipe.vae.sampling_rate
    t0 = time.time()
    for i, (s, take, lay, path) in enumerate(todo):
        gen = torch.Generator(device="cpu" if device == "mps" else device).manual_seed(seed_of(s["id"], take, lay["role"]))
        audio = pipe(lay["prompt"], negative_prompt=s["negative_prompt"], num_inference_steps=args.steps,
                     audio_end_in_s=min(float(lay["seconds"]), 47.0), num_waveforms_per_prompt=1, generator=gen).audios[0]
        os.makedirs(os.path.dirname(path), exist_ok=True)
        sf.write(path, audio.T.float().cpu().numpy() if hasattr(audio, "cpu") else np.asarray(audio).T, sr, subtype="PCM_16")
        if device == "mps":
            torch.mps.empty_cache()
        elif device == "cuda":
            torch.cuda.empty_cache()
        if i % 10 == 0:
            print("%d/%d  %s take%d %s  (%.0f s elapsed)" % (i + 1, len(todo), s["id"], take, lay["role"], time.time() - t0), flush=True)


if __name__ == "__main__":
    main()
