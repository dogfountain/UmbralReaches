extends RefCounted
## SECRETS (docs/LIFE_PLAN.md): exploration rewards and a world that remembers. Built by
## Realm.build after progression, village and life. Owns core/life/secrets/* only.
##   site_rim.gd      the Fallen Bells (bell puzzle), the Founder's Spill (ledge behind a lava
##                    curtain), the Rim Bridge (rope-bridge shortcut)          - the rift's west rim
##   site_fen.gd      the Upturned Barrow (opens after the bells; elite), Corvin's Drowned Crypt
##                    (lamp rite puzzle; elite), the Lay Brothers' Stair (postern gate shortcut)
##   site_wood.gd     the Hollow Oak (opens when the Thornwarden dies; elite), Ansel's Cist
##                    (kneeling-stone sequence), Pell's Den, Hobb's Cairn
##   site_glade.gd    (r28) the Singing Stones: sing back the small stone's phrase; wisps wake
##   site_breath.gd   (r28) the Ash-Hermit's Perch: jump into the rift's breath (breath_vent.gd)
##   site_company.gd  (r28) the Ninth Company's offering: shows once its three letters are read
##   site_doubled_realm.gd      (r34) the Cutters' Nook (climb-only), the Ninth Rank (lamp order), Corvin's
##                    Sluice (lever raises a sunk walk) in the new ground
##   site_threshold.gd the Pilgrims' Chapel: at the foot of the pilgrims' stair, cut into the west wall (the Cinder Way's branch)
##   (r28) the Lower Count under the Ossuary lives in world/areas/ossuary/oss_deep.gd and registers
##         its places here when it is built; beam.gd is its caught light
##   reactivity.gd    after each boss: brambles wither + moonlight (Thornwarden), the fen clears and
##                    its drowned graves get candles (Bone Abbot), the vortex sky calms in stages;
##                    marks where seals broke
##   director.gd      discovery, elite guardians, live reactions to boss kills and seal breaks
## State: Travel.system_state("secrets") (state.gd). Texts: pages.gd. Tests: zz/secrets_test.

const State := preload("res://core/life/secrets/state.gd")
const Kit := preload("res://core/life/secrets/kit.gd")
const SiteRim := preload("res://core/life/secrets/site_rim.gd")
const SiteFen := preload("res://core/life/secrets/site_fen.gd")
const SiteWood := preload("res://core/life/secrets/site_wood.gd")
const SiteGlade := preload("res://core/life/secrets/site_glade.gd")
const SiteBreath := preload("res://core/life/secrets/site_breath.gd")
const SiteCompany := preload("res://core/life/secrets/site_company.gd")
const SiteWest := preload("res://core/life/secrets/site_west_marches.gd")      # --- west marches --- the Sorrow's hidden walk
const SiteDoubled := preload("res://core/life/secrets/site_doubled_realm.gd")      # r34 places: the new ground's secrets
const SiteThreshold := preload("res://core/life/secrets/site_threshold.gd")   # the Pilgrims' Chapel at the stair's foot
const SiteUpwardFalls := preload("res://core/life/secrets/site_upward_falls.gd")   # the Upward Falls' crest (a wonder)
const SiteStarCrater := preload("res://core/life/secrets/site_star_crater.gd")   # the Fallen Star's platform (a wonder)
const SiteSkyChain := preload("res://core/life/secrets/site_sky_chain.gd")   # the Wardens' Tally at the Sky Chain's bitter end (a wonder)
# --- south marches ---
const SiteSouth := preload("res://core/life/secrets/site_south_marches.gd")
const Reactivity := preload("res://core/life/secrets/reactivity.gd")
const Director := preload("res://core/life/secrets/director.gd")
const SecretsPanel := preload("res://core/life/secrets/panel.gd")

static var build_ms := {}


static func build(root: Node) -> void:
	if root.get_node_or_null("Secrets") != null:
		return
	State.sites.clear()
	State.elites.clear()
	State.st()
	var host := Node3D.new()
	host.name = "Secrets"
	host.set_meta("site", "secrets")
	root.add_child(host)
	State.host = host
	await root.get_tree().physics_frame
	build_ms.clear()
	var t := Time.get_ticks_usec()
	SiteRim.build(root, host)
	build_ms["rim"] = (Time.get_ticks_usec() - t) / 1000
	t = Time.get_ticks_usec()
	SiteFen.build(root, host)
	build_ms["fen"] = (Time.get_ticks_usec() - t) / 1000
	t = Time.get_ticks_usec()
	SiteWood.build(root, host)
	build_ms["wood"] = (Time.get_ticks_usec() - t) / 1000
	t = Time.get_ticks_usec()
	if not "--no-r28-secrets" in OS.get_cmdline_user_args():     # A/B switch for perf measurements
		SiteGlade.build(root, host)
		SiteBreath.build(root, host)
		SiteCompany.build(root, host)
	build_ms["r28"] = (Time.get_ticks_usec() - t) / 1000
	t = Time.get_ticks_usec()
	if not "--no-r34-secrets" in OS.get_cmdline_user_args():
		SiteDoubled.build(root, host)
	build_ms["r34"] = (Time.get_ticks_usec() - t) / 1000
	SiteThreshold.build(root, host)
	SiteUpwardFalls.build(root, host)
	SiteStarCrater.build(root, host)
	SiteSkyChain.build(root, host)
	# --- south marches ---
	SiteSouth.build(root, host)
	# --- west marches ---
	if not "--no-r37-west" in OS.get_cmdline_user_args():
		SiteWest.build(root, host)
	# --- the east marches ---
	if not "--no-r37-east" in OS.get_cmdline_user_args():
		var east_site: Variant = load("res://core/life/secrets/site_east_marches.gd")    # no preload: it reads this file
		east_site.build(root, host)
	t = Time.get_ticks_usec()
	Kit.prewarm()
	build_ms["snd"] = (Time.get_ticks_usec() - t) / 1000
	t = Time.get_ticks_usec()
	_clear_walks(root)
	var cleared := Kit.flush_flora(root)
	build_ms["flora"] = (Time.get_ticks_usec() - t) / 1000
	t = Time.get_ticks_usec()
	Reactivity.build(root, host)
	build_ms["react"] = (Time.get_ticks_usec() - t) / 1000
	State.refresh(false)
	var d: Node = Director.new()
	d.name = "SecretsDirector"
	host.add_child(d)
	if root.get_tree().get_first_node_in_group("secrets_panel") == null:
		var p: Node = SecretsPanel.new()
		p.name = "SecretsPanel"
		host.add_child(p)
	print("SECRETS %d places, %d elites, %d plants cleared, build %s ms" % [State.sites.size(), State.elites.size(), cleared, build_ms])


## Tests and renders: put the puzzles and gates in a solved/open state in `st` (in memory).
## list: "all", or ids: bells, cist, rite, bridge, postern.
static func debug_solve(st: Dictionary, list: Array) -> void:
	for g: String in State.GROUPS:
		if not (st.get(g) is Dictionary):
			st[g] = {}
	var all := "all" in list
	for p: String in ["bells", "cist", "rite"]:
		if all or p in list:
			(st.solved as Dictionary)[p] = true
	for o: String in ["bridge", "postern"]:
		if all or o in list:
			(st.open as Dictionary)[o] = true
	# the Lower Count (world/areas/ossuary/oss_deep.gd): "deep" opens all of it, "deep_slab" only
	# the way down
	if all or "deep" in list or "deep_slab" in list:
		(st.open as Dictionary)["deep_slab"] = true
	if all or "deep" in list:
		for o: String in ["deep_lift", "deep_hoard_door", "count_ended"]:
			(st.open as Dictionary)[o] = true
		for p: String in ["deep_dials", "deep_beam"]:
			(st.solved as Dictionary)[p] = true
		(st.elites as Dictionary)["sexton"] = true
		st["deep"] = {"drum": 3, "mirror_e": 4, "mirror_w": 2, "dials": [4, 2, 5]}
	for p: String in ["singing", "breath", "company"]:
		if all or p in list:
			(st.solved as Dictionary)[p] = true
	# r34 places: the Ninth Rank's lamps (puzzle), Corvin's Sluice (lever)
	if all or "ninth" in list:
		(st.solved as Dictionary)["ninth"] = true
	if all or "sluice" in list:
		(st.open as Dictionary)["sluice"] = true


## r34 layout: the secrets' walks (route, the kneeling stones, the postern's crest and stair) are ways
## a player takes, so no trunk or log stands on them. The doubled Realm's flora draws its trees afresh
## everywhere (one seeded sequence over twice the ground), and a trunk landed on the kneeling stones' line.
static func _clear_walks(root: Node) -> void:
	var discs: Array = []
	var legs: Array = []                      # [from, to] of every leg walked (xz)
	for s: Dictionary in State.sites:
		var lines: Array = []
		if s.has("route"):
			var r: Dictionary = s.route
			var pl: Array = [r.from]
			pl.append_array(r.pts)
			lines.append(pl)
		for key: String in ["kneel", "crest", "stair"]:
			if s.has(key) and s[key] is Array:
				lines.append(s[key])
		if s.has("kneel") and (s.kneel as Array).size() >= 5:
			lines.append([s.kneel[0], s.kneel[2], s.kneel[4]])       # Ansel's mark: twelve, seven, three
		for pl: Array in lines:
			var prev: Variant = null
			for v: Variant in pl:
				var q := Vector2.INF
				if v is Vector3:
					q = Vector2((v as Vector3).x, (v as Vector3).z)
				elif v is Vector2:
					q = v
				elif v is Array and not (v as Array).is_empty() and (v as Array)[-1] is Vector2:
					q = (v as Array)[-1]
				if q == Vector2.INF:
					continue
				if prev != null:
					var a: Vector2 = prev
					legs.append([a, q])
					var n := maxi(1, ceili(a.distance_to(q) / 1.5))
					for k in n + 1:
						var c := a.lerp(q, float(k) / n)
						discs.append(Vector3(c.x, c.y, 1.2))
				prev = q
		# the ridge's south nose, where the walk from Hearthward steps onto the crest: open ground round it, not
		# only the line (19 Nov: a reshuffled trunk stood 6 m short of it, across the way in from the village)
		if s.has("crest") and s.crest is Array and not (s.crest as Array).is_empty() and s.crest[0] is Vector3:
			var nose: Vector3 = s.crest[0]
			discs.append(Vector3(nose.x, nose.z, 8.0))
	discs.append_array(_wide_trunks(legs))
	discs.append_array(_wide_stones(root.get_node_or_null("RealmFlora"), legs))
	Kit.clear_flora(null, discs)


## A disc on the foot of each tree that stands off a leg's own strip but closes it with its wood: the old trunks are up to 2.6 m
## through and their roots flare to 4.4 m, and only a tree whose middle was on the line went.
const BODY := 0.45                            ## the wanderer's half width, and a little
static func _wide_trunks(legs: Array) -> Array:
	const CELL := 12.0                        # (legs by cell, so each tree is measured against its neighbours only)
	const FAR := 5.0
	var near := {}
	for l: Array in legs:
		var box := Rect2(l[0], Vector2.ZERO).expand(l[1]).grow(FAR)
		for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for cz in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				var c := Vector2i(cx, cz)
				if not near.has(c):
					near[c] = []
				(near[c] as Array).append(l)
	var out: Array = []
	for t: Array in Kit.Flora.trees:
		var b: Vector3 = t[0]
		var p := Vector2(b.x, b.z)
		var by: Array = near.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), [])
		if by.is_empty():
			continue
		var d := INF
		for l: Array in by:
			d = minf(d, Geometry2D.get_closest_point_to_segment(p, l[0], l[1]).distance_to(p))
		if d < FAR and d < Kit.FloraClear.wood_reach(String(t[1]), float(t[2])) + BODY:
			out.append(Vector3(p.x, p.y, 0.1))
	return out


## The same for a log, a boulder or a cut block beside a leg that reaches over it (24 Dec: one lay with its end across the way to the
## hollow oak, its middle off the strip): a disc on its foot, where its own solid shuts the leg.
static func _wide_stones(host: Node, legs: Array) -> Array:
	const FAR := 4.5
	const CELL := 12.0
	var out: Array = []
	if host == null:
		return out
	var near := {}
	for l: Array in legs:
		var box := Rect2(l[0], Vector2.ZERO).expand(l[1]).grow(FAR)
		for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for cz in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				var c := Vector2i(cx, cz)
				if not near.has(c):
					near[c] = []
				(near[c] as Array).append(l)
	for body: Node in host.find_children("FloraBody", "StaticBody3D", true, false):
		if String(body.get_parent().name).begins_with("Trees_"):
			continue
		for cs: Node in body.get_children():
			var c3 := cs as CollisionShape3D
			if c3 == null or c3.disabled or not (c3.shape is ConvexPolygonShape3D or c3.shape is BoxShape3D):
				continue
			var foot := Vector2(c3.global_position.x, c3.global_position.z)
			var by: Array = near.get(Vector2i(floori(foot.x / CELL), floori(foot.y / CELL)), [])
			if by.is_empty():
				continue
			var pts := PackedVector2Array()
			var xf := c3.global_transform
			if c3.shape is BoxShape3D:
				var h := (c3.shape as BoxShape3D).size * 0.5
				for k in 8:
					var v := xf * Vector3(h.x if k & 1 else -h.x, h.y if k & 2 else -h.y, h.z if k & 4 else -h.z)
					pts.append(Vector2(v.x, v.z))
			else:
				for q: Vector3 in (c3.shape as ConvexPolygonShape3D).points:
					var v := xf * q
					pts.append(Vector2(v.x, v.z))
			var hull := Geometry2D.convex_hull(pts)
			for l: Array in by:
				if _shuts(hull, l[0], l[1]):
					out.append(Vector3(foot.x, foot.y, 0.3))
					break
	# a lying log is four lengths of bent stem (TreeBody.add), the outer ones up to 3 m from its foot: each length against the leg
	for mmi: Node in host.find_children("Flora_log_*_s", "MultiMeshInstance3D", true, false):
		var mm := (mmi as MultiMeshInstance3D).multimesh
		var cols: Array = Kit.FloraClear.TreeGen.kind(String(mmi.name).trim_prefix("Flora_").trim_suffix("_s")).get("col", [])
		if mm == null or cols.is_empty() or not mm.has_meta("cpu_buffer"):
			continue
		var buf: PackedFloat32Array = mm.get_meta("cpu_buffer")
		var stride := 16 if mm.use_colors else 12
		var at := (mmi as Node3D).global_transform
		for i in mm.instance_count:
			var o := i * stride
			var xf := at * Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10])),
				Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
			var by: Array = near.get(Vector2i(floori(xf.origin.x / CELL), floori(xf.origin.z / CELL)), [])
			for l: Array in by:
				if _log_shuts(xf, cols, l[0], l[1]):
					out.append(Vector3(xf.origin.x, xf.origin.z, 0.1))
					break
	return out


static func _log_shuts(xf: Transform3D, cols: Array, a: Vector2, b: Vector2) -> bool:
	for c: Array in cols:
		var p := xf * (c[0] as Vector3)
		var q := xf * (c[1] as Vector3)
		var e := Geometry2D.get_closest_points_between_segments(a, b, Vector2(p.x, p.z), Vector2(q.x, q.z))
		if e[0].distance_to(e[1]) < BODY + float(c[2]) * xf.basis.y.length():
			return true
	return false


## Does the outline `hull` come nearer the leg a-b than the wanderer is wide?
static func _shuts(hull: PackedVector2Array, a: Vector2, b: Vector2) -> bool:
	if Geometry2D.is_point_in_polygon(a, hull) or Geometry2D.is_point_in_polygon(b, hull):
		return true
	for i in hull.size() - 1:
		var c := Geometry2D.get_closest_points_between_segments(a, b, hull[i], hull[i + 1])
		if c[0].distance_to(c[1]) < BODY:
			return true
	return false
