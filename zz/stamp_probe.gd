extends "res://zz/free_shots.gd"
## How far TerrainStamp moved the terrain from the land's designed heights (sites, mounds, settled floors), and whether
## RealmLand.height_at (what the reactive world, the weather and the wildlife ask for the ground) is the terrain once the Realm
## is built (core/world/land_as_built.gd, called by TerrainStamp.release). Prints the count
## of 2 m grid vertices moved by more than 0.1, 0.4, 0.9 and 2.5 m, the twenty largest by 24 m cluster, and, with --ways, the
## way samples standing on moved ground.
##   godot --headless --path . res://zz/stamp_probe.tscn [-- --realm-modules=land,wonders]
const RL := preload("res://core/world/realm/realm_land.gd")
const Built := preload("res://core/world/land_as_built.gd")
var probed := false


func _ready() -> void:
	get_tree().create_timer(1500.0, true, false, true).timeout.connect(func() -> void:
		push_error("stamp_probe: timed out")
		get_tree().quit(1))
	super._ready()


func _frame_step(_d: float) -> void:
	t += 1
	if probed or main == null or not main.has_meta("realm_done") or t < 60:
		return
	probed = true
	var g = TerrainStamp._dh_grid
	if g == null:
		print("STAMP no grid")
		get_tree().quit(0)
		return
	var dh: Dictionary = TerrainStamp._dh
	var n := [0, 0, 0, 0]
	var th := [0.1, 0.4, 0.9, 2.5]
	var clusters := {}
	for k: int in dh:
		var d := absf(float(dh[k]))
		for i in 4:
			if d > th[i]:
				n[i] += 1
		if d > 0.4:
			var x: float = g.x0 + float(k % g.nx) * g.step
			var z: float = g.z0 + float(k / g.nx) * g.step
			var ck := Vector2i(floori(x / 24.0), floori(z / 24.0))
			var c: Array = clusters.get(ck, [0, 0.0, x, z])
			c[0] += 1
			if d > absf(float(c[1])):
				c[1] = float(dh[k])
				c[2] = x
				c[3] = z
			clusters[ck] = c
	print("STAMP grid %d x %d step %.1f; vertices moved: >0.1 m %d, >0.4 m %d, >0.9 m %d, >2.5 m %d (of %d written)" % [g.nx, g.nz, g.step, n[0], n[1], n[2], n[3], dh.size()])
	var rows: Array = clusters.values()
	rows.sort_custom(func(a: Array, b: Array) -> bool: return absf(float(a[1])) > absf(float(b[1])))
	print("STAMP %d clusters (24 m) with ground moved over 0.4 m" % rows.size())
	for i in mini(rows.size(), 24):
		var r: Array = rows[i]
		print("STAMP   %+.2f m at (%.0f, %.0f)  %d vertices in its cluster  region %s" % [float(r[1]), float(r[2]), float(r[3]), int(r[0]), str(RealmLayout.region_at(float(r[2]), float(r[3])).get("id", "-"))])
	# what a ray finds against height_at + delta_at, on the moved vertices (is the delta the whole story?)
	var space := (main as Node3D).get_world_3d().direct_space_state
	var worst := 0.0
	var worst_at := Vector2.ZERO
	var checked := 0
	var off := 0
	var was_off := 0
	for k: int in dh:
		if absf(float(dh[k])) < 0.4 or checked >= 4000:
			continue
		var x2: float = g.x0 + float(k % g.nx) * g.step + 0.31
		var z2: float = g.z0 + float(k / g.nx) * g.step + 0.47
		var ty := Footing.terrain_y(space, x2, z2, NAN)
		if is_nan(ty):
			continue
		checked += 1
		var e := absf(ty - RL.height_at(x2, z2))                          # (the land's heights took the stamps when the build ended)
		var was := absf(ty - Built.design_height_at(x2, z2))
		if was > 0.4:
			was_off += 1
		if e > 0.15:
			off += 1
		if e > worst:
			worst = e
			worst_at = Vector2(x2, z2)
	print("STAMP height_at against the terrain's collider on %d moved spots: %d differ by over 0.15 m, worst %.2f m at (%.1f, %.1f); the designed ground was over 0.4 m off on %d of them" % [checked, off, worst, worst_at.x, worst_at.y, was_off])
	print("STAMP PROBE %s" % ("PASS" if checked > 0 and off * 50 < checked and worst < 0.8 else "FAIL"))
	print("STAMP_DONE")
	get_tree().quit(0)
