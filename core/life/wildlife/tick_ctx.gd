extends RefCounted
## The context the wildlife director hands each group's tick, refilled into one Dictionary a frame (nine keys were
## built into a new one every frame). Load by path (no class_name).


static func fill(ctx: Dictionary, cam: Vector3, player: Vector3, speed: float, enemies: Array[Vector3], time: float,
		dt: float, weather: Variant, quiet: bool, tide: bool) -> Dictionary:
	ctx["cam"] = cam
	ctx["player"] = player
	ctx["player_speed"] = speed
	ctx["enemies"] = enemies
	ctx["time"] = time
	ctx["dt"] = dt
	ctx["weather"] = weather
	ctx["quiet"] = quiet
	ctx["tide"] = tide
	return ctx
