extends RefCounted
## "Make camp" at every lit fire: the second action on the fire's own prompt (core/life/progression/fire_spot.gd): hold
## [interact] at the fire and the wanderer stands to it, the camp rite (core/world/camp_rite.gd). (30 Nov, SYS-9: it was its
## own seat and prompt 2.4 m from the fire's, so a lit fire showed "Claim the fire", "Make camp" and the Ember Road within
## 2.5 m; the seat is gone, its rules are here.) Load by path (no class_name).

const Days := preload("res://core/story/days.gd")


static func can_camp(b: Node3D) -> bool:
	return b is Brazier and (b as Brazier).lit and b.is_inside_tree() and not CampRite.running(b.get_tree())


static func text() -> String:
	return "Make camp%s" % ("  ·  the night turns" if Days.due() else "")


static func begin(b: Node3D, by: Node) -> void:
	if b is Brazier and by is Player:
		CampRite.begin(b as Brazier, by as Player)
