extends Skill
## r35: a hotbar slot the story has not filled yet (docs/critique/r35_full.md: start with Rift Bolt;
## the Keep, the first kill, the first seal and the first great one teach the other four). It casts
## nothing, draws as an empty slot with no name, and says why if you press it.
## Load by path (no class_name).
const Aim := preload("res://core/skills/aim.gd")


func _init() -> void:
	id = &"sealed"
	title = ""
	blurb = "Not yet taught."
	cooldown = 0.0
	glyph = &""
	color = Color(0.32, 0.3, 0.38)
	Events.skill_failed.connect(_on_failed)


func can_cast(_book: SkillBook) -> String:      # the hotbar polls this every draw: no effect here
	return "Not yet taught."


## A press on the slot (SkillBook._refuse emits skill_failed): the seal does not open (core/vfx/real/skills/sealed_fx.gd).
func _on_failed(sid: StringName, _why: String) -> void:
	if sid != id:
		return
	var tree := Engine.get_main_loop() as SceneTree
	var p := tree.get_first_node_in_group(Groups.PLAYER) as Player if tree != null else null
	if p != null and p.is_inside_tree():
		SealedFx.refuse(Aim.muzzle(p), p.global_position)


func cast(_book: SkillBook, _charge: float) -> bool:
	return false
