class_name CineTriggers
extends Node
## When the story's own scenes begin. A child of the story director (added in Story._ready); it only listens:
##   the first fire kindled    the first of the valley's four lit, on foot, the story met   -> "first_fire"
##   the summit entered        Aurel's line there, once                                      -> "aurel_summit"
## (The boss intros are asked by BossArena as the boss rises, the ending's two scenes by the story's own ending beats, and a
## conversation's framing by Story.talk: those moments are theirs.) Each scene is once per save (its `flag`); a scene that cannot
## play now (a fight, a conversation, a horse, the opening) is not owed: the old line (Aurel's quiet-moment queue) says it.

const StoryDirector := preload("res://core/story/story.gd")

var _story: StoryDirector


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_story = get_parent() as StoryDirector
	Events.brazier_kindled.connect(_on_fire)
	Events.region_discovered.connect(_on_region)


func _on_fire(b: Node3D) -> void:
	if not (String(b.name) in ["StairFoot", "Shrine", "Landing", "Threshold"]) or _story == null:
		return
	if _story.kindled() > 0 or not _ready_for("first_fire"):        # (the story counts this fire after us: 0 means it is the first)
		return
	_claim("fire_1", "first_fire", {"fire": b}, 0.7)


func _on_region(id: String, kind: String) -> void:
	if kind == "region" and id == "summit" and _ready_for("aurel_summit"):
		_claim("summit", "aurel_summit", {}, 2.5)


## The scene takes Aurel's line (its flag is set now, so the quiet-moment queue does not say it first); if the scene cannot play
## when its moment comes, the line is given back to the queue.
func _claim(aurel_id: String, scene_id: String, ctx: Dictionary, delay: float) -> void:
	_story.set_flag("aurel_" + aurel_id)
	get_tree().create_timer(delay, true).timeout.connect(func() -> void:
		if _ready_for(scene_id) and Cine.play(self, scene_id, ctx) != null:
			return
		_story.set_flag("aurel_" + aurel_id, false)
		get_tree().call_group(&"aurel_voice", &"poll"))


## True when the scene has not been seen and the night is quiet: on foot, the keep met, no fight, no box, nothing else in shot.
func _ready_for(id: String) -> bool:
	if _story == null or not _story.flag("met_keep") or _story.flag("cine_" + id):
		return false
	var p := get_tree().get_first_node_in_group(Groups.PLAYER)
	if p == null or p.get("riding") != null or Cine.playing():
		return false
	if get_tree().paused or get_tree().get_first_node_in_group(&"boss_title") != null or get_tree().get_first_node_in_group(&"dialogue_open") != null:
		return false
	for e: Node in get_tree().get_nodes_in_group(Groups.ENEMY):
		var foe := e as Enemy
		if foe != null and foe.global_position.distance_to((p as Node3D).global_position) < 18.0 and foe.is_alive():
			return false
	return true
