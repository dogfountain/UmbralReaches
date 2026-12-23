extends RefCounted
## The Ossuary quarry's worked face from the Pilgrims' Landing round the west end to the Charnel Abbey's bank: cliff modules of the
## Realm's rock (RockKit) in tiers from the turf's edge down into the pool. The land there falls 30 m within two cells of its grid and
## stood as a row of tall spikes with black slots between them. Built with the land (RealmLand.build), so what is set down after it
## stands beside the rock; its top course is a low rim over the edge, and a lane keeps plants and props off it.
## (No class_name: load by path.)

const RockKit := preload("res://core/world/realm/rock_kit.gd")
## [the front's middle (OssFrame's local xz, so it goes with the pit), where it looks (degrees, local: 90 local +x), width, rock]
const COLUMNS := [
	[Vector2(1.4, -23.8), 90.0, 13.0, 0], [Vector2(0.9, -17.0), 102.0, 13.0, 1], [Vector2(3.0, -13.0), 140.0, 9.0, 2],      # the field's side, the corner
	[Vector2(9.4, -14.0), 176.0, 13.0, 3], [Vector2(17.0, -14.8), 180.0, 13.0, 1], [Vector2(24.8, -14.8), 182.0, 13.0, 0],  # the west end
	[Vector2(29.4, -15.7), 225.0, 9.0, 2], [Vector2(29.7, -19.4), 270.0, 9.0, 1]]                                            # the corner, the bank up to the gate hall
const TALL := 12.1               ## a module's height and depth as RockKit builds them (its size steps)
const DEEP := 4.9
const LAP := 1.6                 ## a tier's head stands this far up behind the one over it
const STEP := 1.3                ## ... and this far further out: the land's face leans
const RIM := 0.6                 ## the top course over the turf


static func build(zone: Node3D, ground: Callable) -> void:
	var host := Node3D.new()
	host.name = "PitFace"
	zone.add_child(host)
	var pool := OssFrame.ORIGIN.y + OssFrame.POOL_Y
	var line: Array[Vector2] = []
	for i in COLUMNS.size():
		var c: Array = COLUMNS[i]
		var at := OssFrame.w2(c[0])
		var yaw := OssFrame.wyaw(deg_to_rad(float(c[1])))
		var out := Vector2(sin(yaw), cos(yaw))
		var side := Vector2(out.y, -out.x) * float(c[2]) * 0.3
		var back := at - out * 3.5
		line.append(back)
		var y := maxf(maxf(ground.call(back.x, back.y), ground.call(back.x + side.x, back.y + side.y)), ground.call(back.x - side.x, back.y - side.y)) + RIM - TALL
		var row := 0
		while y + TALL > pool + LAP:
			var m := at + out * (STEP * float(row) - DEEP * 0.5)
			var turn := yaw + deg_to_rad(4.0 if (row + i) % 2 == 1 else -4.0)
			RockKit.spawn(host, RockKit.cliff(int(c[3]) + row, Vector3(float(c[2]), TALL, DEEP), "granite"), Transform3D(Basis(Vector3.UP, turn), Vector3(m.x, y, m.y)), true, 160.0)
			y -= TALL - LAP
			row += 1
	WorldLanes.register_lane("oss_pit_face", line, 3.0)
