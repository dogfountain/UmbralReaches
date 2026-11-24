class_name Wretch
extends Enemy
## Fast grey-flesh flanker. Works round to your side while it waits for an opening; a third of
## its windups open a chain of up to three rakes (each with its own, shorter cone), and about one
## in five starts with a feint: the rear-up without any red on the ground, cut short.


func _init() -> void:
	max_hp = 6
	hp = 3.0
	walk_speed = 3.6
	chase_range = 12.0
	hunt_leash = 15.0
	strike_range = 1.45
	strike_gloom = 25.0
	windup_time = 0.42
	lunge = 5.0
	light_averse = true
	role = &"flanker"
	combo_max = 2
	combo_chance = 0.35
	combo_windup = 0.35
	feint_chance = 0.22


const AaaClipRig := preload("res://core/enemy/clip_rig.gd")
const AaaModels := preload("res://core/enemy/grunt_model.gd")
## The shared humanoid's joints for the sockets the fight asks for (the head, the chest, the claws).
const AAA_SOCKETS := {"pelvis": "Hips", "body": "Spine", "chest": "UpperChest", "front": "UpperChest", "head": "Head",
	"muzzle": "Jaw", "hand_l": "LeftHand", "hand_r": "RightHand"}


func _build() -> void:
	name = "Wretch"
	var model := AaaModels.aaa_model(&"wretch")
	if model != "":
		# the shared skeleton and its shambler clips (the strike's contact is keyed at STRIKE_AT, the tell at windup_time)
		AaaClipRig.fit(self, model, _kind(&"wretch"), AAA_SOCKETS,
				{"archetype": AaaModels.aaa_archetype(&"wretch"), "keep_look": true})
		return
	attach_rig()
	posture({"hunch": 0.55, "crouch": 0.35, "arm_reach": 0.45, "head_jut": 0.8, "sway": 0.6, "twitch": 0.85, "splay": 0.15})
	set_flesh(EnemyBody.dress(_rig, _kind(&"wretch")))
