extends RefCounted
## The villagers' arms and hands (the sculpted-bodies pass, 1 Dec), out of villager_rig.gd (a mesh builder at its line cap):
## sleeves with a deltoid, biceps and triceps under them, the elbow's crease and the cloth bunched round it, forearms that
## swell under the elbow and narrow to the wrist (VMesh.limb), the hands with their fingers (open, or a fist round a tool).
## Same points, bones and weights as before; the rig calls arms() from _body_v. No class_name: preload by path.
const DwarfMesh := preload("res://core/npc/dwarf_mesh.gd")


static func pf(a: Array, m: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for v: float in a:
		out.append(v * m)
	return out


static func hand(r: Node, mb: Variant, side: int, skin: Color, fist: bool) -> void:
	var s := 1.0 if side == 0 else -1.0
	var ba: int = r.B_ARM_R if side == 0 else r.B_ARM_L
	var w: Vector3 = r.rests[ba + 2]
	var fo: Vector3 = (w - r.rests[ba + 1]).normalized()
	var pn := Vector3(-s, 0, 0).slide(fo).normalized()
	var ax: Vector3 = r.grip_ax[side]
	var K: float = r.k
	var knuckle := skin.darkened(0.06)
	mb.bind(ba + 2)
	mb.blob(w + fo * 0.045 * K, Vector3(0.036, 0.046, 0.018) * K, Basis(ax, fo, ax.cross(fo)).orthonormalized(), skin, DwarfMesh.MAT_SKIN, {"lumps": 0.04, "rings": 8, "segs": 12})
	var g: Vector3 = r.grip[side]
	var rp := 0.017 * K
	for i in 4:
		var o := (float(i) - 1.5) * 0.019 * K
		var fr := (0.0095 - 0.0007 * float(i)) * K
		var kn := w + fo * 0.088 * K + ax * o
		var pts := PackedVector3Array([kn - fo * 0.01 * K])
		if fist:
			for th: float in [0.25, 1.2, 2.2, 2.9]:
				pts.append(g + ax * o + (fo * cos(th) + pn * sin(th)) * (rp + fr * 1.1))
		else:
			pts.append(kn + fo * 0.025 * K + pn * 0.004 * K)
			pts.append(kn + fo * 0.048 * K + pn * 0.014 * K)
			pts.append(kn + fo * 0.062 * K + pn * 0.03 * K)
		var radii := PackedFloat32Array()
		for j in pts.size():
			radii.append(fr * (1.1 - 0.25 * float(j) / float(pts.size())))
		mb.tube(pts, radii, 6, skin if i % 2 == 0 else knuckle, DwarfMesh.MAT_SKIN, {"lumps": 0.03})
	# thumb (on the forward side of the palm)
	var tb := w + fo * 0.025 * K + ax * 0.026 * K + pn * 0.012 * K
	if fist:
		mb.tube(PackedVector3Array([tb, g + ax * 0.034 * K - fo * 0.012 * K + pn * 0.004 * K, g + ax * 0.03 * K + fo * 0.012 * K + pn * 0.022 * K]), pf([0.012, 0.01, 0.0085], K), 6, skin, DwarfMesh.MAT_SKIN, {"lumps": 0.03})
	else:
		mb.tube(PackedVector3Array([tb, tb + fo * 0.03 * K + ax * 0.012 * K + pn * 0.01 * K, tb + fo * 0.05 * K + ax * 0.008 * K + pn * 0.022 * K]), pf([0.012, 0.01, 0.0085], K), 6, skin, DwarfMesh.MAT_SKIN, {"lumps": 0.03})


static func s_of(side: int) -> float:
	return 1.0 if side == 0 else -1.0


static func arms(r: Node, mb: Variant, cloth: Color, skin: Color, leather: Color, garment: String) -> void:
	var rolled := garment == "shirt" and String(r.cfg.get("apron", "")) == "leather"
	var sleeve: Color = cloth if garment != "shirt" else r.LINEN.lerp(cloth, 0.55)
	var mat: int = DwarfMesh.MAT_CLOTH if garment != "shirt" else DwarfMesh.MAT_LINEN
	var pale := bool(r.cfg.get("pale", false))
	if pale:
		skin = skin.lerp(Color(0.78, 0.8, 0.86), 0.55)
	var wide := 1.25 if garment == "robe" else 1.0
	for side in 2:
		var ba: int = r.B_ARM_R if side == 0 else r.B_ARM_L
		var sh: Vector3 = r.rests[ba]
		var el: Vector3 = r.rests[ba + 1]
		var wr: Vector3 = r.rests[ba + 2]
		var up := (el - sh).normalized()
		var fo := (wr - el).normalized()
		# (1 Dec, the sculpted-bodies pass: a deltoid, biceps and triceps under the sleeve, the elbow's crease and the cloth bunched
		# above and below it; the forearm swells under the elbow and narrows to the wrist. Same points, bones and weights as the tube)
		var L := Vector3(s_of(side), 0.0, 0.0)
		mb.bind_blend(ba, ba + 1, el - up * 0.05 * r.k, el + fo * 0.05 * r.k)
		mb.limb(PackedVector3Array([sh + up * 0.01 * r.k, sh.lerp(el, 0.25), sh.lerp(el, 0.5), sh.lerp(el, 0.75), el, el + fo * 0.05 * r.k]),
			pf([0.044, 0.05, 0.048, 0.044, 0.041, 0.043], r.k * wide), 20, sleeve, mat, [
				[0.2, 0.14, L + Vector3(0, -0.2, -0.1), 0.16, 1.4], [0.14, 0.13, L * 0.4 + Vector3(0, 0, 0.9), 0.12, 2.0],
				[0.5, 0.16, Vector3(0, 0, -1), 0.15, 2.0], [0.44, 0.2, L * 0.3 + Vector3(0, 0, 1), 0.13, 2.0],
				[0.86, 0.05, Vector3(0, 0, -1), -0.1, 2.0], [0.74, 0.035, Vector3.ZERO, 0.05, 1.0], [0.94, 0.035, Vector3.ZERO, 0.045, 1.0]],
			{"folds": Vector2(0.03, 5.0), "lumps": 0.025, "squash": Vector2(1.0, 1.14), "ref": Vector3.BACK})
		mb.bind(ba + 1)
		if rolled:
			mb.tube(PackedVector3Array([el + fo * 0.02 * r.k, el + fo * 0.07 * r.k]), pf([0.05, 0.048], r.k), 14, sleeve.lightened(0.06), mat, {"lumps": 0.08})
			mb.limb(PackedVector3Array([el + fo * 0.06 * r.k, el.lerp(wr, 0.3), el.lerp(wr, 0.5), el.lerp(wr, 0.75), wr - fo * 0.01 * r.k]),
				pf([0.039, 0.04, 0.036, 0.031, 0.028], r.k), 16, skin, DwarfMesh.MAT_SKIN, [
					[0.18, 0.2, L * 0.7 + Vector3(0, 0, -0.7), 0.22, 1.5], [0.28, 0.22, -L * 0.6 + Vector3(0, 0, -0.5), 0.14, 1.5],
					[0.3, 0.25, L * 0.3 + Vector3(0, 0, 0.8), 0.06, 1.5]], {"lumps": 0.012})
		else:
			var cuff := 1.35 if garment == "robe" else 1.0
			mb.limb(PackedVector3Array([el + fo * 0.03 * r.k, el.lerp(wr, 0.25), el.lerp(wr, 0.5), el.lerp(wr, 0.75), wr - fo * 0.02 * r.k]),
				pf([0.046 * wide, 0.047 * wide, 0.043 * wide, 0.04 * wide, 0.038 * cuff], r.k), 18, sleeve.darkened(0.03), mat, [
					[0.2, 0.2, L * 0.7 + Vector3(0, 0, -0.7), 0.15, 1.5], [0.3, 0.22, -L * 0.6 + Vector3(0, 0, -0.5), 0.1, 1.5],
					[0.1, 0.035, Vector3.ZERO, 0.05, 1.0], [0.82, 0.04, Vector3.ZERO, 0.04, 1.0]], {"folds": Vector2(0.03, 6.0), "lumps": 0.025})
			mb.tube(PackedVector3Array([wr - fo * 0.04 * r.k, wr - fo * 0.005 * r.k]), pf([0.04 * cuff, 0.041 * cuff], r.k), 14, sleeve.lightened(0.05), mat, {"lumps": 0.05})
		mb.tube(PackedVector3Array([wr - fo * 0.02 * r.k, wr + fo * 0.02 * r.k]), pf([0.027, 0.028], r.k), 10, skin, DwarfMesh.MAT_SKIN, {"caps": false})
		var fist := String(r.cfg.get("r" if side == 0 else "l", "")) != ""
		hand(r, mb, side, skin, fist)
