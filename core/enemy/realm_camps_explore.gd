extends RefCounted
## Camps the exploration sites guard themselves with (core/world/realm/explore/explore_sites.gd fills this at Realm build; the
## spawner appends it to its table when it plants). Same schema as EnemySpawner.REALM_CAMPS. Cleared at each build.
static var camps: Array[Dictionary] = []


static func reset() -> void:
	camps.clear()
