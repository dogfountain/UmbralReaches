extends RefCounted
## (No class_name: const CampThin := preload("res://core/enemy/camp_thin.gd"); EnemySpawner.thinned forwards here.)
## Luke, 22 Nov: "Remove 40% of the enemies in the world, you can't always run into them". Whole camps go (a smaller
## pack is met as often; a missing camp is a stretch of quiet road), picked down the table in its order (the table runs
## region by region) so each region keeps about KEEP of its foes: a camp is kept when keeping it brings the kept share
## nearer KEEP than dropping it. A seal's guard camps always stand (the seal counts their kills). The table itself is
## untouched: the dressing, the sites and the placement cache still read every camp, so a dropped camp stays as an
## empty camp (its fire, its bedrolls) with no one at it.
## Each region keeps its roster: a kind only a dropped camp of its region fielded takes the place of a member a kept camp
## there has twice over (or the dropped camp stands after all). Then, while the whole is over KEEP, more camps go whose
## every kind another kept camp of the region fields, and last the biggest packs lose a member (never below two, never a
## region's last of a kind). 22 Nov: 190 of 317 camp foes kept, 69 of 105 camps, every region's roster whole.
const KEEP := 0.6
static func thinned(camps: Array) -> Array:
	var keep: Array[bool] = []
	var seen := 0
	var kept := 0
	for c: Dictionary in camps:
		var n := (c.kinds as Array).size()
		seen += n
		var want := KEEP * float(seen)
		var on := String(c.get("seal", "")) != "" or absf(float(kept + n) - want) <= absf(float(kept) - want)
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
				if done or not keep[j] or rids[j] != rid or String(camps[j].get("seal", "")) != "":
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
	var total := 0
	for i in camps.size():
		if keep[i]:
			total += (camps[i].kinds as Array).size()
	var goal := roundi(KEEP * float(seen))
	for spread: bool in [true, false]:
		var run_seen := 0
		var run_kept := 0
		for i in camps.size():
			var n := (camps[i].kinds as Array).size()
			run_seen += n
			if not keep[i]:
				continue
			run_kept += n
			if total <= goal or String(camps[i].get("seal", "")) != "":
				continue
			if spread and float(run_kept) - KEEP * float(run_seen) < float(n) * 0.5:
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
			if not keep[i] or String(camps[i].get("seal", "")) != "":
				continue
			var ks: Array = camps[i].kinds
			if ks.size() < 3 or (best >= 0 and ks.size() <= (camps[best].kinds as Array).size()):
				continue
			for m in range(ks.size() - 1, -1, -1):
				var k := String(ks[m]).get_slice("@", 0)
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
		total -= 1
	var out: Array = []
	kept = 0
	for i in camps.size():
		if keep[i]:
			out.append(camps[i])
			kept += (camps[i].kinds as Array).size()
	print("SPAWNER camps %d of %d, foes %d of %d (KEEP %.2f)" % [out.size(), camps.size(), kept, seen, KEEP])
	return out


## A camp's kinds without their looks ("bulwark@stonebound" -> "bulwark"), each once.
static func _kinds_of(c: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k: Variant in c.kinds:
		var s := String(k).get_slice("@", 0)
		if not out.has(s):
			out.append(s)
	return out


## (30 Nov: audit EN-16) Where the camps thinned() leaves out stand, for the camp dressing to lay them cold (no fire, no
## light: an abandoned camp, not a lit one no one sits at). Works on its own copy (thinned edits the camps it is given; the
## table is a const), and gives the same answer as the spawner's own call (thinned is deterministic).
static func dropped_ats(camps: Array) -> Array[Vector3]:
	var kept := {}
	for c: Dictionary in thinned(camps.duplicate(true)):
		kept[c.at] = true
	var out: Array[Vector3] = []
	for c: Dictionary in camps:
		if not kept.has(c.at):
			out.append(c.at as Vector3)
	return out
