extends RefCounted
## (No class_name: const LifeThin := preload("res://core/life/wildlife/life_thin.gd").)
## Luke, 22 Nov: "Reduce the life in the world by 20%". Each kind keeps about KEEP of its animals: down the build order a group is
## dropped when keeping it would put the kind's kept share further from KEEP than dropping it (a kind's first group always stands,
## so nothing one of a kind goes). LifeDirector._add_group asks keep(); a dropped group is still made a child (a caller may hold it,
## a sign may follow it) but never joins the director's groups: it is never shown or ticked.

const KEEP := 0.8

var _seen := {}
var _kept := {}


## Whether a group of `n` animals of `kind` is kept (and counts it either way).
func keep(kind: String, n: int) -> bool:
	var seen := int(_seen.get(kind, 0)) + n
	_seen[kind] = seen
	var kept := int(_kept.get(kind, 0))
	var want := KEEP * float(seen)
	if kept > 0 and absf(float(kept + n) - want) > absf(float(kept) - want):
		return false
	_kept[kind] = kept + n
	return true
