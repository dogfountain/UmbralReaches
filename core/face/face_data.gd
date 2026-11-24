extends RefCounted
## The tables of the face and hand runtime (core/face): the blend shape channels a face model may carry, the emotion presets and
## the hand poses. No node, no state but the tables, built once. Load by path (no class_name):
##   const FaceData := preload("res://core/face/face_data.gd")
## The authoring spec for the names is docs/world_aaa/faces_hands.md: a model carries any subset (a missing channel is skipped).

## Blend shape channels, ARKit-style names (a face asset from any tool already speaks these), plus the seven visemes.
const NAMES: Array[String] = [
	"eyeBlinkLeft", "eyeBlinkRight", "eyeSquintLeft", "eyeSquintRight", "eyeWideLeft", "eyeWideRight",
	"browDownLeft", "browDownRight", "browInnerUp", "browOuterUpLeft", "browOuterUpRight",
	"cheekSquintLeft", "cheekSquintRight", "mouthSmileLeft", "mouthSmileRight", "mouthFrownLeft", "mouthFrownRight",
	"mouthPressLeft", "mouthPressRight", "mouthStretchLeft", "mouthStretchRight", "mouthPucker", "mouthFunnel", "mouthClose",
	"noseSneerLeft", "noseSneerRight", "jawOpen",
	"viseme_aa", "viseme_E", "viseme_I", "viseme_O", "viseme_U", "viseme_FV", "viseme_MBP",
]
const BLINK_L := 0
const BLINK_R := 1
const SQUINT_L := 2
const SQUINT_R := 3
const WIDE_L := 4
const WIDE_R := 5
const BROW_DOWN_L := 6
const BROW_DOWN_R := 7
const BROW_INNER_UP := 8
const BROW_OUT_UP_L := 9
const BROW_OUT_UP_R := 10
const CHEEK_L := 11
const CHEEK_R := 12
const SMILE_L := 13
const SMILE_R := 14
const FROWN_L := 15
const FROWN_R := 16
const PRESS_L := 17
const PRESS_R := 18
const STRETCH_L := 19
const STRETCH_R := 20
const PUCKER := 21
const FUNNEL := 22
const MOUTH_CLOSE := 23
const SNEER_L := 24
const SNEER_R := 25
const JAW_OPEN := 26
const V_AA := 27          ## the vowel visemes are consecutive: V_AA, V_E, V_I, V_O, V_U (then V_FV, V_MBP)
const V_E := 28
const V_I := 29
const V_O := 30
const V_U := 31
const V_FV := 32
const V_MBP := 33
const CH := 34            ## channel count
## Extra scalars blended with an emotion, after the channels: deltas from the calm value
const X_BLINK := 34       ## blink rate multiplier minus 1
const X_JITTER := 35      ## gaze jitter multiplier minus 1
const X_PITCH := 36       ## resting gaze pitch bias, radians (grief looks down)
const X_DROOP := 37       ## upper lids' resting closure, 0..1
const X_SPEED := 38       ## how fast the face moves into it (per second), added to 4
const EMO_N := 39

## Emotion presets: channel weights, plus blink / jitter / pitch / droop / speed. Calm is near zero.
const EMOTIONS := {
	"calm": {"browInnerUp": 0.03},
	"joy": {"mouthSmileLeft": 0.7, "mouthSmileRight": 0.7, "cheekSquintLeft": 0.45, "cheekSquintRight": 0.45, "browOuterUpLeft": 0.15,
		"browOuterUpRight": 0.15, "eyeSquintLeft": 0.2, "eyeSquintRight": 0.2, "x_speed": 2.0},
	"fear": {"eyeWideLeft": 0.75, "eyeWideRight": 0.75, "browInnerUp": 0.85, "browOuterUpLeft": 0.4, "browOuterUpRight": 0.4,
		"mouthStretchLeft": 0.35, "mouthStretchRight": 0.35, "mouthFrownLeft": 0.15, "mouthFrownRight": 0.15, "jawOpen": 0.1,
		"x_blink": 0.8, "x_jitter": 1.4, "x_speed": 5.0},
	"anger": {"browDownLeft": 0.85, "browDownRight": 0.85, "eyeSquintLeft": 0.5, "eyeSquintRight": 0.5, "noseSneerLeft": 0.5,
		"noseSneerRight": 0.5, "mouthPressLeft": 0.5, "mouthPressRight": 0.5, "cheekSquintLeft": 0.2, "cheekSquintRight": 0.2,
		"x_blink": -0.4, "x_jitter": -0.6, "x_speed": 3.0},
	"grief": {"browInnerUp": 0.75, "browDownLeft": 0.2, "browDownRight": 0.2, "mouthFrownLeft": 0.6, "mouthFrownRight": 0.6,
		"mouthPucker": 0.1, "x_blink": -0.3, "x_jitter": -0.4, "x_pitch": -0.22, "x_droop": 0.25, "x_speed": -2.0},
	"hollow": {"browDownLeft": 0.12, "browDownRight": 0.12, "mouthFrownLeft": 0.1, "mouthFrownRight": 0.1, "jawOpen": 0.07,
		"x_blink": -0.65, "x_jitter": -0.9, "x_pitch": -0.05, "x_droop": 0.35, "x_speed": -2.5},
	"wary": {"browDownLeft": 0.3, "browDownRight": 0.3, "eyeSquintLeft": 0.25, "eyeSquintRight": 0.25, "mouthPressLeft": 0.2,
		"mouthPressRight": 0.2, "x_jitter": 0.6, "x_blink": 0.2},
}
const EXTRA := {"x_blink": X_BLINK, "x_jitter": X_JITTER, "x_pitch": X_PITCH, "x_droop": X_DROOP, "x_speed": X_SPEED}

## Viseme pick weights for babble (aa, E, I, O, U, FV): the open vowels lead, as in running speech.
const VISEME_W := [0.30, 0.22, 0.14, 0.18, 0.10, 0.06]

# --- hands ----------------------------------------------------------------------------------------
## Digit order in a pose: Thumb, Index, Middle, Ring, Little; four numbers each: three joints' flexion (radians, positive toward the
## palm; thumb: metacarpal, proximal, distal) and the digit's spread (positive away from the middle finger).
const DIGITS := ["Thumb", "Index", "Middle", "Ring", "Little"]
const POSE_N := 20
const HAND_POSES := {
	"relaxed": [0.10, 0.15, 0.10, 0.04, 0.20, 0.30, 0.15, 0.03, 0.30, 0.40, 0.20, 0.0, 0.38, 0.45, 0.22, -0.03, 0.45, 0.50, 0.25, -0.06],
	"fist": [0.50, 0.50, 0.60, 0.0, 1.30, 1.50, 1.0, 0.0, 1.30, 1.50, 1.0, 0.0, 1.30, 1.50, 1.0, 0.0, 1.30, 1.50, 1.0, 0.0],
	"grip_staff": [0.60, 0.70, 0.50, 0.0, 1.0, 1.1, 0.70, 0.0, 1.05, 1.15, 0.72, 0.0, 1.10, 1.2, 0.75, 0.0, 1.15, 1.25, 0.8, 0.0],
	"grip_lantern": [0.40, 0.50, 0.40, 0.05, 0.80, 1.1, 0.70, 0.0, 0.95, 1.25, 0.8, 0.0, 1.0, 1.3, 0.85, 0.0, 1.05, 1.3, 0.85, 0.0],
	"grip_tool": [0.70, 0.40, 0.50, 0.0, 1.10, 1.3, 0.85, 0.04, 1.15, 1.3, 0.85, 0.0, 1.2, 1.35, 0.9, 0.0, 1.2, 1.35, 0.9, 0.0],
	"point": [0.30, 0.20, 0.20, 0.0, 0.0, 0.0, 0.0, 0.0, 1.30, 1.5, 1.0, 0.0, 1.30, 1.5, 1.0, 0.0, 1.30, 1.5, 1.0, 0.0],
	"open_speech": [-0.05, 0.0, 0.0, 0.2, 0.12, 0.20, 0.10, 0.12, 0.15, 0.25, 0.12, 0.04, 0.20, 0.30, 0.15, -0.08, 0.28, 0.35, 0.18, -0.16],
	"open_palm": [-0.10, 0.0, 0.0, 0.25, 0.06, 0.10, 0.06, 0.08, 0.08, 0.12, 0.06, 0.02, 0.10, 0.14, 0.08, -0.05, 0.14, 0.18, 0.10, -0.10],
	"claw": [0.20, 0.30, 0.30, 0.1, 0.60, 0.90, 0.80, 0.15, 0.65, 0.95, 0.85, 0.05, 0.70, 1.0, 0.85, -0.05, 0.70, 1.0, 0.8, -0.15],
	"tense": [0.30, 0.30, 0.30, 0.0, 0.60, 0.80, 0.50, 0.0, 0.65, 0.85, 0.5, 0.0, 0.7, 0.9, 0.55, 0.0, 0.7, 0.9, 0.55, 0.0],
}
## A held prop's grip
const PROP_POSE := {"staff": "grip_staff", "lantern": "grip_lantern", "tool": "grip_tool", "weapon": "grip_tool", "none": "", "": ""}
## What a free hand does in an animation state (anything else: relaxed)
const STATE_POSE := {"attack": "fist", "windup": "fist", "hurt": "tense", "stagger": "tense", "block": "fist", "flee": "tense",
	"point": "point", "talk": "open_speech", "offer": "open_palm", "claw": "claw"}

static var _emo := {}
static var _poses := {}


## The preset as one vector of EMO_N floats (cached; do not write to it).
static func emotion(name: String) -> PackedFloat32Array:
	if _emo.is_empty():
		for k: String in EMOTIONS:
			var v := PackedFloat32Array()
			v.resize(EMO_N)
			var d: Dictionary = EMOTIONS[k]
			for key: String in d:
				var i: int = int(EXTRA[key]) if EXTRA.has(key) else NAMES.find(key)
				if i >= 0:
					v[i] = float(d[key])
			_emo[k] = v
	return _emo.get(name, _emo["calm"])


static func has_emotion(name: String) -> bool:
	emotion("calm")
	return _emo.has(name)


## The named hand pose as POSE_N floats (cached; do not write to it).
static func hand_pose(name: String) -> PackedFloat32Array:
	if _poses.is_empty():
		for k: String in HAND_POSES:
			_poses[k] = PackedFloat32Array(HAND_POSES[k])
	return _poses.get(name, _poses["relaxed"])


## Drop the cached tables (the night's teardown).
static func release() -> void:
	_emo.clear()
	_poses.clear()
