extends RefCounted
## (No class_name: const CampThin := preload("res://core/enemy/camp_thin.gd"); EnemySpawner.thinned forwards here.)
## Luke, 22 Nov: "Remove 40% of the enemies in the world, you can't always run into them". Whole camps go (a smaller
## pack is met as often; a missing camp is a stretch of quiet road), picked down the table in its order (the table runs
## region by region) so each region keeps about KEEP of its foes: a camp is kept when keeping it brings the kept share
## nearer KEEP than dropping it. A seal's guard camps always stand (the seal counts their kills), and so do the packs that are
## one kind en masse (_massed: a mite swarm, a field of buried pilgrims), whole: two mites are no swarm. What is built on the
## ground reads the whole table, and a dropped camp stays as an empty camp (EnemySpawner dresses it) with no one at it.
## Each region keeps its roster: a kind only a dropped camp of its region fielded takes the place of a member a kept camp
## there has twice over (or the dropped camp stands after all). Then, while the whole is over KEEP, more camps go whose
## every kind another kept camp of the region fields, and last the biggest packs lose a member (never below two, never a
## region's last of a kind). Foes are counted by weight: a mite dies to one blow, and four of them count as one body.
const KEEP := 0.6
const MASSED := ["mite", "pilgrim"]        ## kinds that only read as many: never swapped singly into another pack
const MITE := 0.25


## [the camps that keep their foes, the ones no one stands at any more].
static func split(camps: Array) -> Array:
	var keep: Array[bool] = []
	var seen := 0.0
	var kept := 0.0
	for c: Dictionary in camps:
		var n := _weight(c)
		seen += n
		var want := KEEP * seen
		var on := _fixed(c) or absf(kept + n - want) <= absf(kept - want)
		keep.append(on)
		if on:
			kept += n
	# the roster: region -> kind -> kept camps fielding it
	var rids: Array[String] = []
	var count := {}
	for i in camps.size():
		var rid := String(RealmLayout.region_at(camps[i].at.x, camps[i].at.z).get("id", "-"))
		rids.append(rid)
		if not count.has(rid):
			count[rid] = {}
		for k: String in _kinds_of(camps[i]):
			if not count[rid].has(k):
				count[rid][k] = 0
			if keep[i]:
				count[rid][k] = int(count[rid][k]) + 1
	# a kind only a dropped camp fielded takes the place of a member a kept camp of its region has twice over in the
	# region (the camps are the caller's copies); with no such member, the dropped camp stands after all
	for i in camps.size():
		if keep[i]:
			continue
		var rid := rids[i]
		for raw: Variant in camps[i].kinds:
			var k := String(raw).get_slice("@", 0)
			if int(count[rid][k]) > 0:
				continue
			var done := false
			for j in camps.size():
				if done or not keep[j] or rids[j] != rid or k in MASSED or _fixed(camps[j]):
					continue
				var ks: Array = camps[j].kinds
				for m in ks.size():
					var other := String(ks[m]).get_slice("@", 0)
					if int(count[rid][other]) >= 2 or (int(count[rid][other]) >= 1 and ks.count(ks[m]) >= 2):
						var had := _kinds_of(camps[j])
						ks[m] = String(raw)
						for h: String in had:
							count[rid][h] = int(count[rid][h]) - 1
						for h: String in _kinds_of(camps[j]):
							count[rid][h] = int(count[rid][h]) + 1
						done = true
						break
			if not done:
				keep[i] = true
				for h: String in _kinds_of(camps[i]):
					count[rid][h] = int(count[rid][h]) + 1
	# the camps that stood after all put the share over KEEP: drop more, each one whose every kind another kept camp of its
	# region fields too, down the table where the running share is over (then anywhere, while the whole still is)
	var total := 0.0
	for i in camps.size():
		if keep[i]:
			total += _weight(camps[i])
	var goal := KEEP * seen
	for spread: bool in [true, false]:
		var run_seen := 0.0
		var run_kept := 0.0
		for i in camps.size():
			var n := _weight(camps[i])
			run_seen += n
			if not keep[i]:
				continue
			run_kept += n
			if total <= goal or _fixed(camps[i]):
				continue
			if spread and run_kept - KEEP * run_seen < n * 0.5:
				continue
			var rid := rids[i]
			var spare := true
			for k: String in _kinds_of(camps[i]):
				if int(count[rid][k]) < 2:
					spare = false
			if not spare:
				continue
			keep[i] = false
			total -= n
			run_kept -= n
			for k: String in _kinds_of(camps[i]):
				count[rid][k] = int(count[rid][k]) - 1
	# still over (no camp left to spare without its region losing a kind): the biggest packs lose a member, one at a time,
	# never below two and never their region's last of a kind
	var guard := 0
	while total > goal and guard < 400:
		guard += 1
		var best := -1
		var best_m := -1
		for i in camps.size():
			if not keep[i] or _fixed(camps[i]):
				continue
			var ks: Array = camps[i].kinds
			if ks.size() < 3 or (best >= 0 and _weight(camps[i]) <= _weight(camps[best])):
				continue
			for m in range(ks.size() - 1, -1, -1):
				var k := String(ks[m]).get_slice("@", 0)
				if k in MASSED:
					continue
				var in_camp := 0
				for o: Variant in ks:
					if String(o).get_slice("@", 0) == k:
						in_camp += 1
				if in_camp >= 2 or int(count[rids[i]][k]) >= 2:
					best = i
					best_m = m
					break
		if best < 0:
			break
		var ks2: Array = camps[best].kinds
		var had := _kinds_of(camps[best])
		ks2.remove_at(best_m)
		for h: String in had:
			count[rids[best]][h] = int(count[rids[best]][h]) - 1
		for h: String in _kinds_of(camps[best]):
			count[rids[best]][h] = int(count[rids[best]][h]) + 1
		total -= 1.0
	var out: Array = [[], []]
	var foes := 0
	for i in camps.size():
		(out[0 if keep[i] else 1] as Array).append(camps[i])
		foes += (camps[i].kinds as Array).size() if keep[i] else 0
	print("SPAWNER camps %d of %d, foes %d (weight %.1f of %.1f, KEEP %.2f)" % [(out[0] as Array).size(), camps.size(), foes, total, seen, KEEP])
	return out


## A camp no thinning touches: a seal's guards, or one kind en masse.
static func _fixed(c: Dictionary) -> bool:
	return String(c.get("seal", "")) != "" or _massed(c)


## Three or more of one of MASSED, and at most one of anything else with them.
static func _massed(c: Dictionary) -> bool:
	for k: String in MASSED:
		var n := (c.kinds as Array).filter(func(o: Variant) -> bool: return String(o).get_slice("@", 0) == k).size()
		if n >= 3 and n >= (c.kinds as Array).size() - 1:
			return true
	return false


static func _weight(c: Dictionary) -> float:
	var w := 0.0
	for k: Variant in c.kinds:
		w += MITE if String(k).get_slice("@", 0) == "mite" else 1.0
	return w


## A camp's kinds without their looks ("bulwark@stonebound" -> "bulwark"), each once.
static func _kinds_of(c: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k: Variant in c.kinds:
		var s := String(k).get_slice("@", 0)
		if not out.has(s):
			out.append(s)
	return out
