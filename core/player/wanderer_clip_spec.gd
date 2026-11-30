extends RefCounted
## The contract between the wanderer's animation library (tools/blender/aaa_anim.py, archetype "wanderer", exported into
## art/models/aaa/anim_humanoid.glb with its table in core/enemy/aaa_clip_data.gd) and the runtime (wanderer_clips.gd).
## Every name here is a clip the runtime plays when it exists and does without when it does not: the whole set is not
## needed before the first clip lands (see REQUIRED and the fallbacks), and until the model itself is in
## (art/models/aaa/wanderer.glb) CharacterRig keeps posing the old procedural body. docs/world_aaa/animation_plan.md
## explains each clip.
##
## Authoring rules the runtime relies on (the Blender side keeps them; Phase 2 checks them in strips):
##   * every locomotion loop (walk, jog, run, sprint and their _b/_l/_r strafes, ride loops) is keyed so that
##     cycle phase 0 = the LEFT foot touching down, 0.5 = the right: they blend by one shared phase;
##   * a loop's table row carries `stride` (metres of ground one cycle covers on the 1.8 m rig) and `speed`
##     (stride / cycle length): the runtime advances the phase by distance / stride, so the feet do not skate;
##   * clips are in place (no root motion): the Player moves the body, the clip poses it;
##   * one-shots end on a pose the idle or locomotion can take over from (the runtime also inertializes the switch);
##   * rows may carry `exit` (s: the clip may be cut for movement after this), `contact` (s: the blow lands),
##     `phase_out` (a start's loop phase at its end), `degrees` (a turn loop's rotation per cycle).
## No class_name (project rule): const Spec := preload("res://core/player/wanderer_clip_spec.gd")

## His own clips: the library's set baked onto the model's skeleton (tools/blender/aaa_wanderer_clips.py,
## art/models/aaa/anim_wanderer.glb): his legs reach the library's footsteps, his fists its grips. LIB_ARCH (the library's
## set on its own rig, retargeted by the engine) is played only when his own are missing.
const ARCH := &"wanderer_refit"
const LIB_ARCH := &"wanderer"
const MODEL := "res://art/models/aaa/wanderer.glb"
## The runtime takes the body over only with these (a body that walks, runs and falls); the rest degrade.
const REQUIRED: Array[StringName] = [&"idle", &"walk", &"run", &"air_fall"]

## Locomotion cycles, slowest first; each may have &"<name>_b" (backing), "_l" and "_r" (side-steps) for the lock-on.
const GAITS: Array[StringName] = [&"walk", &"jog", &"run", &"sprint"]
const DIR_SUFFIX: Array[String] = ["", "_b", "_l", "_r"]
## What the loops stand in for when absent (the nearest that exists is used).
const STAND_IN := {
	&"jog": [&"run", &"walk"], &"sprint": [&"run"], &"idle_tired": [&"idle"], &"air_rise": [&"air_fall"], &"air_apex": [&"air_fall"],
	&"air_fall_far": [&"air_fall"], &"jump_up": [&"air_rise"], &"hit_heavy_f": [&"hit_f"], &"hit_heavy_b": [&"hit_b"],
	&"hit_heavy_l": [&"hit_l"], &"hit_heavy_r": [&"hit_r"], &"hit_l": [&"hit_f"], &"hit_r": [&"hit_f"], &"hit_b": [&"hit_f"],
	# (30 Nov, WAN-9) the three learned spells with no clip of their own yet: each has its own name, and the nearest
	# authored clip stands in until cast_peal / cast_storm / cast_knives are authored (core/enemy/aaa_clip_data_own.gd),
	# when they are picked up by name with no change here. The Peal's stroke from the chest, the Storm's throw, the sweep.
	&"cast_peal": [&"cast_nova"], &"cast_storm": [&"cast_lance"], &"cast_knives": [&"strike_a"],
}

## The upper-body one-shots by the name the game gives them (CharacterRig.cast_pose kinds, staff arts, interactions).
## Value: the clip, and whether the legs belong to it too when he stands still ("planted": a lunge, a stamp).
const CASTS := {
	&"bolt": [&"cast_bolt", false], &"lance": [&"cast_lance", true], &"nova": [&"cast_nova", true], &"ward": [&"cast_ward", true],
	&"step": [&"cast_step", true], &"greet": [&"greet", false], &"reach": [&"reach", false], &"tether": [&"cast_tether", false],
	&"well": [&"cast_well", true], &"familiar": [&"cast_familiar", false],
	&"peal": [&"cast_peal", true], &"storm": [&"cast_storm", false], &"knives": [&"cast_knives", true],
	&"strike_a": [&"strike_a", true], &"strike_b": [&"strike_b", true], &"strike_c": [&"strike_c", true],
	&"heavy": [&"heavy", true], &"parry": [&"parry", true],
}
## Held loops on the upper body, weighted by the rig's own 0..1 (the staff arts feed them).
const HOLD_GUARD := &"guard"
const HOLD_WIND := &"heavy_wind"
const HOLD_CHARGE := &"charge_hold"           ## the Ember Lance drawn back to throw (CharacterRig.charge 0..1)

## Traversal and dodge moves (CharacterRig.play_move kinds): the clip is stretched over the move's gameplay length.
## "_l"/"_r" is picked by the move's side when the clip exists.
const MOVES := {
	&"roll": &"move_roll", &"hop": &"move_hop", &"vault": &"move_vault", &"climb": &"move_climb", &"mantle": &"move_mantle",
	&"wallkick": &"move_wallkick", &"land_hard": &"land_hard",
}
## Weighted poses that overlay the base by the rig's own 0..1 (Player eases or snaps them; the runtime damps them).
const OVERLAYS := {&"hang": &"hang_idle", &"steep": &"steep_slide", &"slide": &"slide_crouch", &"beam": &"beam_idle", &"glide": &"glide"}

## The ten idle acts (wanderer_idles.gd order) as clips.
const IDLE_ACTS: Array[StringName] = [&"idle_look", &"idle_lantern", &"idle_staff", &"idle_glance", &"idle_warm", &"idle_shiver",
	&"idle_shake", &"idle_breath", &"idle_landmark", &"idle_stretch"]

## Socket nodes of the rig (CharacterRig.socket) and the bones that place them in clip mode.
const SOCKET_BONES := {
	"pelvis": "Hips", "chest": "UpperChest", "head": "Head", "hand_l": "LeftHand", "hand_r": "RightHand",
	"foot_l": "LeftFoot", "foot_r": "RightFoot",
}
## The prop bones the gear rides (skinned into the model; Phase 2 adds them to the skeleton after the profile's).
const BONE_STAFF := "Prop_Staff"
const BONE_ORB := "Prop_Orb"
const BONE_LANTERN := "Prop_Lantern"


## The first clip of `names` the library has (a clip, else its stand-ins), or null.
static func pick(clips: Dictionary, nm: StringName) -> Animation:
	if clips.has(nm):
		return clips[nm]
	for alt: StringName in STAND_IN.get(nm, []):
		if clips.has(alt):
			return clips[alt]
	return null


## Names of REQUIRED clips the library lacks.
static func missing(clips: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for nm in REQUIRED:
		if not clips.has(nm):
			out.append(nm)
	return out
