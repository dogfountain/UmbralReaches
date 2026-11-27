# Reads the glTF JSON chunk of each .glb and lists material alphaMode / doubleSided / alphaCutoff, per mesh use.
import json, struct, sys

files = [l.strip() for l in open(sys.argv[1]) if l.strip()]
root = sys.argv[2]
out = open(sys.argv[3], "w")
for f in files:
    with open(f"{root}/{f}", "rb") as fh:
        data = fh.read()
    try:
        n = struct.unpack("<I", data[12:16])[0]
        j = json.loads(data[20:20 + n])
    except Exception as e:
        out.write(json.dumps({"file": f, "error": str(e)}) + "\n")
        continue
    mats = []
    for m in j.get("materials", []):
        tex = m.get("pbrMetallicRoughness", {}).get("baseColorTexture") is not None
        mats.append({"name": m.get("name", ""), "alphaMode": m.get("alphaMode", "OPAQUE"), "doubleSided": bool(m.get("doubleSided", False)),
                     "alphaCutoff": m.get("alphaCutoff", 0.5), "baseColorTex": tex})
    neg = 0
    for node in j.get("nodes", []):
        s = node.get("scale")
        if s and (s[0] * s[1] * s[2]) < 0:
            neg += 1
    out.write(json.dumps({"file": f, "materials": mats, "negative_scale_nodes": neg}) + "\n")
