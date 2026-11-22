extends RefCounted
## What the night's nodes are (measurement only): the perf tour's `--nodes` prints it once, at its first view.
##   - every node by class (the most first)
##   - each top-level part of the night: its nodes, its geometry (meshes, MultiMeshes, other), the plain Node3D holders,
##     the scripted nodes, those processing (process, physics, internal), collision, lights, and its "still" geometry
##     (no script on it or on any ancestor inside the part: nothing of its own moves it)
##   - the heaviest parts one level down, by child name (digits stripped)
##   - the processing nodes by script (or class: Timer, AnimationPlayer...), and the tweens running
## "NODES" lines.


static func run(main: Node, deep := 12) -> void:
	var tree := main.get_tree()
	var by_class := {}
	var parts: Array = []
	for top: Node in tree.root.get_children():
		if top == main:
			for c in main.get_children():
				parts.append([String(c.name), c])
		else:
			parts.append(["/root/" + String(top.name), top])
	var rows: Array = []
	var procs := {}
	for pr: Array in parts:
		var st := {"n": 0, "mi": 0, "mmi": 0, "geo": 0, "n3d": 0, "scr": 0, "proc": 0, "phys": 0, "intl": 0, "col": 0,
			"light": 0, "still": 0, "still_mi": 0, "still_mmi": 0, "canvas": 0}
		_walk(pr[1] as Node, false, st, by_class, procs)
		rows.append([pr[0], st, pr[1]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1].n) > int(b[1].n))
	var total := 0
	for r: Array in rows:
		total += int(r[1].n)
	print("NODES total %d (tree %d, monitor %d)" % [total, tree.get_node_count(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	var cls := by_class.keys()
	cls.sort_custom(func(a: String, b: String) -> bool: return int(by_class[a]) > int(by_class[b]))
	for k in mini(cls.size(), 30):
		print("NODES class %-28s %6d" % [cls[k], int(by_class[cls[k]])])
	var sums := {}
	for r: Array in rows:
		var st: Dictionary = r[1]
		for key: String in st:
			sums[key] = int(sums.get(key, 0)) + int(st[key])
		if int(st.n) < 40:
			continue
		print("NODES part %-34s %6d | mi %5d mmi %5d other geo %4d | still geo %5d (mi %5d mmi %4d) | n3d %5d | scripted %4d proc %4d phys %4d intl %4d | col %5d light %4d canvas %4d" % [
			String(r[0]).substr(0, 34), st.n, st.mi, st.mmi, st.geo, st.still, st.still_mi, st.still_mmi, st.n3d, st.scr, st.proc, st.phys, st.intl,
			st.col, st.light, st.canvas])
	print("NODES all  %-34s %6d | mi %5d mmi %5d other geo %4d | still geo %5d (mi %5d mmi %4d) | n3d %5d | scripted %4d proc %4d phys %4d intl %4d | col %5d light %4d canvas %4d" % [
		"", sums.n, sums.mi, sums.mmi, sums.geo, sums.still, sums.still_mi, sums.still_mmi, sums.n3d, sums.scr, sums.proc, sums.phys, sums.intl,
		sums.col, sums.light, sums.canvas])
	for k in mini(rows.size(), deep):
		_children(String(rows[k][0]), rows[k][2] as Node)
	var pk := procs.keys()
	pk.sort_custom(func(a: String, b: String) -> bool: return int(procs[a]) > int(procs[b]))
	for k in mini(pk.size(), 60):
		print("NODES processing %-64s %5d" % [pk[k], int(procs[pk[k]])])
	print("NODES tweens running %d" % tree.get_processed_tweens().size())
	# (by script path and duck typing: the same file runs on a build without them, master's for the same-evening reference)
	var holders := main.find_children("Draws*", "Node3D", true, false).filter(func(n: Node) -> bool:
		return n.get_script() != null and (n.get_script() as Script).resource_path.ends_with("static_draws.gd"))
	var drawn := 0
	for h: Node in holders:
		drawn += (h.get("draws") as Array).size()
	print("NODES static draws %d instances without nodes under %d holders" % [drawn, holders.size()])



static func _walk(n: Node, scripted_above: bool, st: Dictionary, by_class: Dictionary, procs: Dictionary) -> void:
	st.n += 1
	var c := n.get_class()
	by_class[c] = int(by_class.get(c, 0)) + 1
	var scr := n.get_script() != null
	if scr:
		st.scr += 1
	if n is MeshInstance3D:
		st.mi += 1
	elif n is MultiMeshInstance3D:
		st.mmi += 1
	elif n is GeometryInstance3D:
		st.geo += 1
	elif n is CollisionObject3D or n is CollisionShape3D:
		st.col += 1
	elif n is Light3D:
		st.light += 1
	elif n is CanvasItem:
		st.canvas += 1
	elif c == "Node3D" and not scr:
		st.n3d += 1
	if (n is MeshInstance3D or n is MultiMeshInstance3D) and not scr and not scripted_above:
		st.still += 1
		if n is MeshInstance3D:
			st.still_mi += 1
		else:
			st.still_mmi += 1
	var live := n.can_process()                       # (a flag set under a disabled or paused branch runs nothing)
	var p := live and n.is_processing()
	var ph := live and n.is_physics_processing()
	var it := live and (n.is_processing_internal() or n.is_physics_processing_internal())
	if p:
		st.proc += 1
	if ph:
		st.phys += 1
	if it:
		st.intl += 1
	if p or ph or it:
		var key := ""
		if scr:
			key = (n.get_script() as Script).resource_path.get_file()
		else:
			key = "[" + c + "]"
		key += " (%s%s%s)" % ["p" if p else "", "f" if ph else "", "i" if it else ""]
		procs[key] = int(procs.get(key, 0)) + 1
	for ch in n.get_children():
		_walk(ch, scripted_above or scr, st, by_class, procs)


## One part's children by name (digits and @ ids stripped), with their subtree sizes.
static func _children(label: String, part: Node) -> void:
	var groups := {}
	for c in part.get_children():
		var nm := String(c.name)
		var key := ""
		for ch in nm:
			if not (ch >= "0" and ch <= "9") and ch != "@":
				key += ch
		key = key.substr(0, 40)
		var cnt := _count(c)
		if not groups.has(key):
			groups[key] = [0, 0, c.get_class()]
		groups[key][0] += 1
		groups[key][1] += cnt
	var keys := groups.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(groups[a][1]) > int(groups[b][1]))
	for k in mini(keys.size(), 14):
		var g: Array = groups[keys[k]]
		if int(g[1]) < 60:
			break
		print("NODES   %-30s %-40s x%4d  %6d nodes  (%s)" % [label.substr(0, 30), keys[k], g[0], g[1], g[2]])


static func _count(n: Node) -> int:
	var k := 1
	for c in n.get_children():
		k += _count(c)
	return k
