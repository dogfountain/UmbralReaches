extends Node3D
## A horse's body (art pass): the skinned glTF built by tools/blender/horse_build.py, its one baked
## atlas as a StandardMaterial3D (its tail, hair cards of their own: tools/blender/horse_tail.py and
## horse_tail.gdshader), and a procedural gait on its Skeleton3D, driven from a stride phase.
## Walk, trot and gallop are blended by speed; each hoof follows a path (a stance that slides back, a
## swing that lifts and reaches), a two-bone solve bends knee and hock, the back drops to keep the
## hooves on the ground, the head nods, the mane and tail trail, the lantern swings.
## Load by path (no class_name):  const HorseRig := preload("res://core/world/mount/horse_rig.gd")
##   rig = HorseRig.new(); rig.setup("palfrey", DB.BREEDS["palfrey"]); add_child(rig)
##   rig.pose(phase, speed, graze, dt)      (phase in radians, one stride per TAU)
##   rig.freq(speed)                         (strides per second at a speed: advance the phase by TAU * it)
## (30 Nov: the authored-clip animator horse_clips.gd is gone, and its five `clip != null` branches with it: it needed
## art/models/horse_clips.glb, core/world/mount/horse_clip_data.gd and tools/blender/horse_anim.py, none of which ever
## existed, so it could never switch on. The file is kept outside the project in audit_reports/removed_by_fix03/.)

const LEGS := ["fl", "fr", "hl", "hr"]
## leg phase offsets (fraction of a stride) in LEGS order (a leg plants at cycle -off), lift (m), `hz` the strides a
## second at the gait's own speed (a palfrey's; a bigger horse steps slower by 1/sqrt(size)) and `sweep` the ground a
## planted hoof covers (m). The stride is speed / hz and the duty sweep / stride, so the planted hoof is still at any speed
## (1 Dec: the old fixed strides ran a 8 m/s trot at 2.8 strides/s and a gallop at 3.7, twice a real horse's cadence).
## Walk: lateral four-beat (RH RF LH LF; it was diagonal); trot: diagonal pairs; canter: three-beat, left lead (RH,
## LH+RF, LF, then the suspension); gallop: transverse four-beat, left lead (RH LH RF LF, then one suspension: until 2 Dec
## its fore pair came 0.36 of a stride after the hind, the pairs half a stride apart with the air twice between them, a
## bound). Neighbours are a small phase shift apart, so the blend between them never scrambles the legs.
## `rise`, `rock` and `sway` are how far the body answers its legs' support (_support): the height (x the height a body
## of that cadence would bounce at 1 g), the pitch (rad for each metre the forehand stands over the quarters) and the roll
## (the left over the right). Negative at the walk: a walking horse vaults over a stiff leg, highest at midstance; from the
## trot up the leg gives, lowest at midstance and up into the air between the beats.
const GAITS := {
	"walk": {"off": [0.125, 0.625, 0.375, 0.875], "lift": 0.085, "hz": 1.55, "sweep": 0.95, "rise": -1.5, "rock": -2.0, "sway": -0.3},
	"trot": {"off": [0.0, 0.5, 0.5, 0.0], "lift": 0.15, "hz": 1.75, "sweep": 1.05, "rise": 0.75, "rock": 0.6, "sway": 0.2},
	"canter": {"off": [0.6, 0.85, 0.85, 0.1], "lift": 0.18, "hz": 2.0, "sweep": 1.1, "rise": 0.8, "rock": 1.0, "sway": 0.18},
	"gallop": {"off": [0.62, 0.74, 0.0, 0.1], "lift": 0.2, "hz": 2.35, "sweep": 1.15, "rise": 1.2, "rock": 0.75, "sway": 0.5},
}
const TAIL_LIFT := [-0.3, -0.35, -0.2, 0.05]      ## rad at the gallop, each tail joint on the one before it (- back and up): a bend shared down the tail, not a fold at the dock
const HARMONICS := 4                   ## of each leg's stance pulse the body's motion is summed from (the walk's four beats are the fourth)
const FORE_SHARE := 0.58               ## of a horse's weight on its forehand: the forehand's beats move the body more than the quarters'
const HIPS_AT := 0.46                  ## m (a palfrey's) from the hips' joint, where the spine's turns are made, forward to the saddle's bone: the stride's rock and flex are taken off the root by it, so they turn about the saddle and its height is the footfalls' alone
const BONES := ["root", "hips", "barrel", "chest", "neck1", "neck2", "neck3", "head", "ear_r", "ear_l", "tail0", "tail1", "tail2", "tail3",
	"lantern", "mane1", "mane2", "mane3", "fl_up", "fl_low", "fl_fet", "fr_up", "fr_low", "fr_fet", "hl_up", "hl_low", "hl_fet", "hr_up", "hr_low", "hr_fet"]

const TAIL_SHADER := preload("res://core/world/mount/horse_tail.gdshader")
const TAIL_STRANDS := "res://art/textures/horse_tail_strands.png"

static var _mats := {}
static var _tail_mats := {}

var breed := ""
var ik_on := false                     ## hoof IK probes the ground: set by horse.gd while ridden
## Each hoof on its own ground (ik_on): `hoof_at` is where the gait asks each fetlock to be (LEGS order, in the world as
## this frame is drawn: a planted hoof's does not move), written by pose(); `hoof_dy` how far the ground under that hoof
## stands over (+) or under the rig's own ground plane (m),
## `hoof_vy` how fast that is changing (m/s: a swinging hoof over a plane that is tilted to its ground) and `hoof_gy` that
## ground's height in the world (NAN: none for a hoof there), read on the tick by horse_ground.gd (hooves). The leg is lifted
## or let down to it, followed (HOOF_W; the pace taken as it is, so a steady one is not trailed), so a hoof stands on a
## ledge's top or its foot and not on the plane between them (the body's two supports are that plane). A planted hoof keeps
## its height in the WORLD: the plane's own move over it is taken out each frame, so it neither lags the body nor steps at
## the tick's rate.
var hoof_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var hoof_dy: Array[float] = [0.0, 0.0, 0.0, 0.0]
var hoof_vy: Array[float] = [0.0, 0.0, 0.0, 0.0]
var hoof_gy: Array[float] = [NAN, NAN, NAN, NAN]
var hoof_rem: Array[float] = [0.0, 0.0, 0.0, 0.0]          ## s of its swing a hoof has left (0 planted): Ground.hooves looks that far ahead
var _hd: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _py: Array[float] = [NAN, NAN, NAN, NAN]              ## the plane's height in the world under each planted hoof, a frame ago
const LEG_ACC := 45.0                  ## m/s^2: the most the legs' speed changes (pose(): a wall's stop, a hop's push-off)
var _leg_v := 0.0                      ## the speed the legs are posed at
const SWING_UP := 3.0                  ## a swinging hoof under its ground (a step ahead) follows it up this many times faster
const PLANT_DOWN := 3.0                ## a planted hoof over its ground follows it down this many times faster
const HOOF_W := 30.0                   ## /s: a hoof's follow of its own ground
var _ground_env := 0.0                 ## the back's sink for the hooves' own ground and for a leap's legs, held (DROP_RELEASE)
## West marches: a breed that wears another breed's textures (the Weir Cob: the garron's, dyed dun in material())
const TEX_ALIAS := {"weir_cob": "garron"}
var skel: Skeleton3D
var mesh_inst: MeshInstance3D
var tail_inst: MeshInstance3D           ## the tail's hair cards ("horse_tail"), a mesh and a material of their own
var last_dy := 0.0                     ## the back's drop this frame (m)
var walk_s := 2.4
var trot_s := 6.0
var gallop_s := 10.0
var size := 1.0                        ## withers height over the palfrey's: strides, lifts
var heft := 1.0                        ## how heavy it moves (horse_db): cadence, nod, how lazily tail and mane follow
var turn := 0.0                        ## the horse's yaw rate (rad/s, + left), set by horse.gd: the bank and the head's lead
var _bank := 0.0
var _flow := -1.0                      ## the tail's `flow` as last set (0 standing .. 1 at the gallop)
var _turn_s := 0.0
var _acc_s := 0.0
var _tail_a: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _tail_v: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _mane_a: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _mane_v: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _bi := {}                          ## bone name -> index
var _rest_g := {}                      ## bone name -> rest global basis (skeleton space)
var _rest_p := {}                      ## bone name -> rest global origin
var _rest_l := {}                      ## bone name -> rest local position
var _par := {}                         ## bone name -> parent name ("" none)
var _wrot := {}                        ## bone name -> its world rotation this pose (scratch)
## The leap, set by horse.gd before each pose: `air` 1 while off the ground, `vy` its vertical speed
## (+ climbing), `gather` 0..1 the crouch before the push-off, `land` 0..1 the squat after touchdown.
var air := 0.0
var vy := 0.0
var gather := 0.0
var land := 0.0
var _fold_f := 0.0                     ## extra pastern fold on the forelegs in the leap
var _fold_h := 0.0
## The leap's inputs come stepped (set on the tick; the crouch and the squat begin whole, the vertical speed drops to nothing
## at touchdown) and the back's sink is needed in a frame or two as a hoof nears the end of its reach. Each is followed through
## a critically damped spring (x its value, y its speed), so the body, and the rider bound to its saddle, is never moved a
## hand's breadth in one drawn frame (2 Dec: 5 cm a stride at the gallop, 13 cm at a landing).
const LEAP_W := 45.0                   ## /s: the crouch, the squat and the leap's rise and fall
const AIR_W := 36.0                    ## /s: into and out of the leap pose
const SINK_W := 40.0                   ## /s: the back's sink to what the legs need
var _air_f := Vector2.ZERO             ## air 0..1 (the legs blend into and out of the leap pose)
var _gather_f := Vector2.ZERO
var _land_f := Vector2.ZERO
var _sv_f := Vector2.ZERO
var _sink := Vector2.ZERO              ## the back's sink (m): the held drop and the hips' extra, followed
var _t := 0.0
var _flick := 0.0
var _flick_t := 3.0
var _lan := Vector2.ZERO               ## lantern angle (x fore-aft, z side) and velocity
var _lan_v := Vector2.ZERO
var _prev_dy := 0.0
var _extra_env := 0.0                  ## the back's sink for the stride's planted hooves over what the stance's ends ask, held (HOLD_RELEASE)
var _drop_env := 0.0                   ## the back's drop for a leap's legs, held (DROP_RELEASE)
const DROP_RELEASE := 0.35             ## m/s: how fast the back rises again from a leap's reach, or from a reach down to low ground
const HOLD_RELEASE := 0.05             ## m/s: the stride's own sink is held through the stride (let up at 0.35 it rose 5 cm between two reaches at the trot, a motion against the footfalls' bounce)
## m a hoof may fall short at the very ends of its stance (the heel lifting into the step, the toe pushing off) before the
## back sinks to reach it: with none the back held the deepest reach of the stride, a 20-30 cm crouch at the trot and gallop
const REACH_SLACK := 0.07
const REACH_KNEE := 0.06               ## of the leg's length: how soon before it is straight the heel begins to lift (_leg)
var _seed := 0.0
var _legs := {}                        ## leg -> {up, low, fet, hip, knee, fet_p, toe, l1, l2, sign}
var _saddle_bone := -1                 ## the barrel bone: the saddle is skinned to it whole (tools/blender/horse_build.py)
var _skel_at := Transform3D.IDENTITY   ## the skeleton's place under this rig (the glTF's own nodes)
var _saddle_rest := Transform3D.IDENTITY   ## this rig's space -> the barrel bone's own, at rest


func setup(b: String, d: Dictionary) -> void:
	breed = b
	walk_s = float(d.walk)
	trot_s = float(d.trot)
	gallop_s = float(d.gallop)
	size = float(d.get("size", 1.0))
	heft = float(d.get("heft", 1.0))
	_seed = float(hash(b) % 1000) * 0.01
	var ps := load(String(d.model)) as PackedScene
	var root := ps.instantiate()
	add_child(root)
	skel = _find(root, "Skeleton3D") as Skeleton3D
	tail_inst = root.find_child("horse_tail", true, false) as MeshInstance3D
	mesh_inst = root.find_child("horse", true, false) as MeshInstance3D
	if mesh_inst == null:
		mesh_inst = _find(root, "MeshInstance3D") as MeshInstance3D
	if mesh_inst:
		mesh_inst.material_override = material(b)
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mesh_inst.extra_cull_margin = 1.5
		_range(mesh_inst)
	if tail_inst:
		tail_inst.material_override = tail_material(b)
		tail_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		tail_inst.extra_cull_margin = 1.5
		tail_inst.lod_bias = 4.0                    # (cards: the importer's own LODs would close them up)
		_range(tail_inst)                           # (the body's own range: a horse seen running in from afar has its tail)
	if skel == null:
		return
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		_bi[n] = i
	_saddle_bone = int(_bi.get("barrel", -1))
	var at: Node = skel
	while at != null and at != self:
		_skel_at = (at as Node3D).transform * _skel_at
		at = at.get_parent()
	if _saddle_bone >= 0:
		_saddle_rest = (_skel_at * skel.get_bone_global_rest(_saddle_bone)).affine_inverse()
	for n: String in _bi:
		var i: int = _bi[n]
		var gp := skel.get_bone_global_rest(i)
		_rest_g[n] = gp.basis
		_rest_p[n] = gp.origin
		_rest_l[n] = skel.get_bone_rest(i).origin
		var p := skel.get_bone_parent(i)
		_par[n] = skel.get_bone_name(p) if p >= 0 else ""
	for l: String in LEGS:
		var up := l + "_up"
		var low := l + "_low"
		var fet := l + "_fet"
		if not (_bi.has(up) and _bi.has(low) and _bi.has(fet)):
			continue
		var hip: Vector3 = _rest_p[up]
		var knee: Vector3 = _rest_p[low]
		var fp: Vector3 = _rest_p[fet]
		# which side of the hip->fetlock line the knee sits (front: forward, hind: behind)
		var line := fp - hip
		var side := signf((knee - hip).z * line.y - (knee - hip).y * line.z)
		_legs[l] = {"up": up, "low": low, "fet": fet, "hip": hip, "knee": knee, "fet_p": fp, "l1": (knee - hip).length(), "l2": (fp - knee).length(), "side": side}


## The horse is drawn this far, and dissolves over the last of it: body and tail alike.
const DRAWN := 120.0


static func _range(m: MeshInstance3D, end := DRAWN) -> void:
	m.visibility_range_end = end
	m.visibility_range_end_margin = end * 0.1
	m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## A caller's shorter range, for the whole horse (a carcass in the wild: life_signs.gd).
func draw_to(end: float) -> void:
	for m: MeshInstance3D in [mesh_inst, tail_inst]:
		if m != null:
			_range(m, end)


## How far off the horse is still seen (the fade guard pushes the range out by the quality tier): it is posed that far.
func drawn_to() -> float:
	return mesh_inst.visibility_range_end if mesh_inst != null else DRAWN


static func material(b: String) -> StandardMaterial3D:
	if _mats.has(b):
		return _mats[b]
	var m := StandardMaterial3D.new()
	var pre := "res://art/textures/horse_%s_" % String(TEX_ALIAS.get(b, b))
	m.albedo_texture = load(pre + "albedo.png")
	m.normal_enabled = true
	m.normal_texture = load(pre + "normal.png")
	m.normal_scale = 1.0
	var orm := load(pre + "orm.png") as Texture2D
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.metallic = 1.0
	m.roughness = 1.0
	m.emission_enabled = true
	m.emission_texture = load(pre + "emit.png")
	m.emission_energy_multiplier = 1.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED          # hair locks are one-sided ribbons
	m.rim_enabled = true
	m.rim = 0.2
	m.rim_tint = 0.4
	# no clearcoat: surface_detail.gd notes it doubles lighting samples on coats
	if b == "weir_cob":                                    # --- west marches --- a warm dun over the garron's coat
		m.albedo_color = Color(1.14, 0.98, 0.8)
	_mats[b] = m
	return m


## The tail's hair: the breed's own atlas (the strip its mane is drawn from: the same colours) cut into strands.
static func tail_material(b: String) -> ShaderMaterial:
	if _tail_mats.has(b):
		return _tail_mats[b]
	var m := ShaderMaterial.new()
	var pre := "res://art/textures/horse_%s_" % String(TEX_ALIAS.get(b, b))
	m.shader = TAIL_SHADER
	m.set_shader_parameter("albedo_tex", load(pre + "albedo.png"))
	m.set_shader_parameter("emit_tex", load(pre + "emit.png"))
	m.set_shader_parameter("strand_tex", load(TAIL_STRANDS))
	m.set_shader_parameter("tint", material(b).albedo_color)
	_tail_mats[b] = m
	return m


static func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null


## Where the saddle is as posed, in this rig's space: the move of the bone that carries it from where it rests (the identity
## on a standing horse). Read after pose(): the rider is bound to it (horse.gd _place_rider), so the two are one body.
func saddle() -> Transform3D:
	if skel == null or _saddle_bone < 0:
		return Transform3D.IDENTITY
	return _skel_at * skel.get_bone_global_pose(_saddle_bone) * _saddle_rest


## The croup's place against the saddle as posed: the hips bone's joint moved by the gait, less where the saddle's own move puts
## it, in the saddle's rest frame (this rig's space; zero on a standing horse). The hips pitch and roll on their own (0.6 of the
## body's pitch to the barrel's 0.3, the leap's crouch): at a gallop's beat the croup drops a hand under the saddle, and the
## rider's cloth (bound to the saddle) has to know it (horse.gd hands it to the rig: CharacterRig.croup).
func croup() -> Vector3:
	var hi := int(_bi.get("hips", -1))
	if skel == null or _saddle_bone < 0 or hi < 0:
		return Vector3.ZERO
	var rest := (_skel_at * skel.get_bone_global_rest(hi)).origin
	return saddle().affine_inverse() * (_skel_at * skel.get_bone_global_pose(hi)).origin - rest


## Strides per second at `speed` (the gait's stride length grows with speed; at a standstill nothing).
func freq(speed: float) -> float:
	var g := _blend(speed)
	return speed / maxf(float(g.stride) * size, 0.05)


## The legs (indices into LEGS) whose hoof plants as the stride phase goes from `ph0` to `ph1` at `speed`:
## the instant each leg's stance begins in pose(). Four beats at the walk, two at the trot, the gallop's
## hind-hind-fore-fore with the suspension as the silence between strides. horse.gd times the hoofbeats off it.
func footfalls(ph0: float, ph1: float, speed: float) -> Array[int]:
	var out: Array[int] = []
	if speed < 0.6 or ph1 <= ph0:
		return out
	var off: Array = _blend(speed).off
	for i in 4:
		var o: float = off[i]
		if floorf(ph1 / TAU + o) > floorf(ph0 / TAU + o):
			out.append(i)
	return out


## The gait parameters at a speed: walk below `walk_s`, blending to trot, to canter (halfway to `gallop_s`), to gallop.
func _blend(speed: float) -> Dictionary:
	var c_s := (trot_s + gallop_s) * 0.5
	var a: Dictionary = GAITS.walk
	var b: Dictionary = GAITS.walk
	var t := 0.0
	if speed > c_s:
		a = GAITS.canter
		b = GAITS.gallop
		t = smoothstep(c_s, gallop_s, speed)
	elif speed > trot_s:
		a = GAITS.trot
		b = GAITS.canter
		t = smoothstep(trot_s, c_s, speed)
	elif speed > walk_s:
		b = GAITS.trot
		t = smoothstep(walk_s, walk_s + (trot_s - walk_s) * 0.55, speed)
	var slow := clampf(speed / walk_s, 0.0, 1.0)                  # a slow walk: shorter, slower steps
	var hz := lerpf(float(a.hz), float(b.hz), t) * lerpf(0.65, 1.0, slow) / sqrt(size)
	var stride := maxf(speed, 0.05) / (hz * size)
	var duty := clampf(lerpf(float(a.sweep), float(b.sweep), t) / stride, 0.18, 0.72)
	var lift := lerpf(float(a.lift), float(b.lift), t) * clampf(slow, 0.25, 1.0)
	var off := []
	for i in 4:
		var oa: float = a.off[i]
		var ob: float = b.off[i]
		var dlt := fposmod(ob - oa + 0.5, 1.0) - 0.5
		off.append(fposmod(oa + dlt * t, 1.0))
	return {"off": off, "duty": duty, "lift": lift, "stride": stride, "hz": lerpf(float(a.hz), float(b.hz), t) / sqrt(size),
		"rise": lerpf(float(a.rise), float(b.rise), t), "rock": lerpf(float(a.rock), float(b.rock), t), "sway": lerpf(float(a.sway), float(b.sway), t)}


## The body's motion from its footfalls, read from the same offsets and duty the hooves are placed by, so it cannot drift
## out of step with them (2 Dec: the bounce, the rock and the roll were sines of the stride phase with constants of their
## own, the trot's bounce four beats a stride). Each leg bears weight through its stance as a sin^2 pulse (nothing at the
## plant and at the lift, most at midstance); the body's height is that load integrated twice, done exactly on the pulse's
## first harmonics (the n-th: sin(pi n d) / (pi n (1 - n^2 d^2)), over n^2), so it has no corner anywhere. Summed over the
## legs, the harmonics that are not the gait's cancel by themselves: diagonal pairs half a stride apart (the trot) leave
## the even ones, two beats a stride; the lateral walk only the fourth, four small beats, while its forehand and its
## quarters each keep two a quarter stride apart (the rock) and its sides one (the sway); the canter and the gallop keep
## the first, one fall through the beats and one rise into the suspension.
## -> x the whole body, lowest at midstance; y the forehand less the quarters; z the left less the right (metres, at 1 g
## on `hz` strides a second); w where the legs' midstances stand in the stride (+ the reach between the hind beats and the
## fore, - the gather in the air).
func _support(cyc: float, off: Array, duty: float, hz: float) -> Vector4:
	var out := Vector4.ZERO
	for n in range(1, HARMONICS + 1):
		var x := float(n) * duty
		var den := 1.0 - x * x
		var a := (sin(PI * x) / (PI * float(n) * den) if absf(den) > 0.001 else duty * 0.5) / float(n * n)
		for i in 4:
			var c := cos(TAU * float(n) * (cyc + float(off[i]) - duty * 0.5))
			var h := -a * c * 2.0 * (FORE_SHARE if i < 2 else 1.0 - FORE_SHARE)
			out += Vector4(h, h if i < 2 else -h, h if i % 2 == 0 else -h, 0.25 * c if n == 1 else 0.0)
	var k := 9.81 / (2.0 * duty * pow(TAU * hz, 2.0))
	return Vector4(out.x * k, out.y * k, out.z * k, out.w)


## 0 standing .. 4 gallop, the gait as a number (the rider's seat clips blend by it).
func gait_index(speed: float) -> float:
	if speed < 0.3:
		return 0.0
	if speed <= walk_s:
		return 1.0
	if speed <= trot_s:
		return 1.0 + (speed - walk_s) / maxf(trot_s - walk_s, 0.1)
	return minf(2.0 + 2.0 * (speed - trot_s) / maxf(gallop_s - trot_s, 0.1), 4.0)


## Pose the skeleton: stride phase `ph` (radians), the horse's `speed`, head `graze` (0 up .. 0.7 down), `dt`.
func pose(ph: float, speed: float, graze: float, dt: float, accel := Vector2.ZERO) -> void:
	if skel == null:
		return
	_t += dt
	# the legs take a change of speed at no more than LEG_ACC (2 Dec): a wall's stop (a gallop to nothing in a tick) and a hop's
	# push-off (its speed given at once) changed the stride's sweep in one frame, and whichever hoof was planted then was thrown
	# (7-15 cm at the wall, 6-10 at a hop, by the hoof). A horse's own pace changes far slower than this, so a ride is as it was
	_leg_v = move_toward(_leg_v, speed, LEG_ACC * maxf(dt, 0.0)) if dt < 0.25 else speed
	speed = _leg_v
	var k := clampf(speed / gallop_s, 0.0, 1.0)
	var g := _blend(speed)
	var moving := speed > 0.15
	var dtf := maxf(dt, 0.0)
	_air_f = _follow(_air_f, air, AIR_W, dtf)
	_gather_f = _follow(_gather_f, gather, LEAP_W, dtf)
	_land_f = _follow(_land_f, land, LEAP_W, dtf)
	_sv_f = _follow(_sv_f, clampf(vy / 7.0, -1.0, 1.0), LEAP_W, dtf)
	var aw := clampf(_air_f.x, 0.0, 1.0)
	var gth := clampf(_gather_f.x, 0.0, 1.0)
	var lnd := clampf(_land_f.x, 0.0, 1.0)
	var sv := clampf(_sv_f.x, -1.0, 1.0)                    # +1 leaving the ground .. 0 apex .. -1 arriving
	var rise_w := maxf(sv, 0.0)
	var fall_w := clampf(-sv * 1.4, 0.0, 1.0)                # reaching for the ground
	var tuck := clampf(1.0 - absf(sv - 0.15) * 1.3, 0.0, 1.0)
	_fold_f = tuck * aw * 1.5
	_fold_h = (rise_w * 0.5 + tuck * 0.3) * aw
	var cyc := ph / TAU
	var sz := size
	# on a slope horse.gd pitches the whole rig to the ground: the legs are stood back up toward the world's vertical
	# (most of the way; a horse leans into a hill a little), so they do not rake back on a climb and forward going down
	var lu := global_basis.inverse() * Vector3.UP if is_inside_tree() else Vector3.UP
	var rake := clampf(lu.z / maxf(lu.y, 0.5), -0.6, 0.6) * 0.8
	# --- legs: foot targets, then how far the back must drop to reach them
	var late := (1.0 - Engine.get_physics_interpolation_fraction()) / float(Engine.physics_ticks_per_second)     # s this frame is drawn before the tick the hooves' ground was read on
	var here := global_transform if is_inside_tree() else transform
	var tgt := {}
	var swing := {}
	var need := 0.0                    # the back's drop for the stride (its stance's ends), and for a leap's legs
	var leap := 0.0
	for i in 4:
		var l: String = LEGS[i]
		if not _legs.has(l):
			continue
		var L: Dictionary = _legs[l]
		var fp: Vector3 = L.fet_p
		var dz := 0.0
		var dy := 0.0
		var sw := 0.0
		hoof_rem[i] = 0.0
		if moving:
			var u := fposmod(cyc + float(g.off[i]), 1.0)
			var duty: float = g.duty
			var s_reach: float = float(g.stride) * float(g.duty) * 0.5 * sz      # half the sweep = half the ground the stance covers: the planted hoof is still
			if u < duty:
				dz = -s_reach * (1.0 - 2.0 * u / duty)                   # stance: the planted hoof travels from the front of its sweep to the back (+z is aft)
			else:
				sw = (u - duty) / (1.0 - duty)
				hoof_rem[i] = (1.0 - u) * float(g.stride) * sz / maxf(speed, 0.3)      # (strides a second: speed / (stride x size))
				# swing: it comes forward, leaving and meeting the ground at the stance's own pace (a Hermite, its end slopes the
				# stance's, capped): the old smoothstep stopped the hoof dead at lift-off, a 10 cm one-frame pop at the gallop
				var tn := minf(2.0 * s_reach * (1.0 - duty) / duty, 4.0 * s_reach)
				dz = s_reach * (4.0 * sw * sw * sw - 6.0 * sw * sw + 1.0) + tn * (2.0 * sw * sw * sw - 3.0 * sw * sw + sw)
				dy = sin(sw * PI) * float(g.lift) * sz * (1.0 + 0.4 * sin(sw * PI))
			var amp_l := clampf(speed / 1.2, 0.0, 1.0)
			dz *= amp_l
			dy *= amp_l
			# the reach the two ends of the stance need: the back is held at the deepest of them the whole stride through. (It
			# sank to each leg's reach as it came, the trailing hoof's first reach back in its swing deepest of all, and rose
			# between them: a motion of its own against the footfalls' bounce, 5 cm twice a stride at the trot, more than the bounce.)
			for e: float in [-1.0, 1.0]:
				var ep := fp + Vector3(0, 0, e * s_reach * amp_l - ((L.hip as Vector3).y - fp.y) * rake)
				need = maxf(need, (ep - L.hip).length() - (float(L.l1) + float(L.l2)) * 0.985 - REACH_SLACK * sz)
		swing[l] = sw
		if aw > 0.001:
			var front := l.begins_with("f")
			var ay: float
			var az: float
			if front:
				ay = (0.5 * tuck + 0.1 * fall_w) * sz                  # knees up, cannons folded back under the chest
				az = (0.24 * tuck - 0.42 * fall_w) * sz                 # then reaching forward to land
			else:
				ay = (0.14 * rise_w + 0.12 * tuck) * sz
				az = (0.75 * rise_w + 0.1 * tuck - 0.22 * fall_w) * sz   # trailing on the push, forward on the way down
			dy = lerpf(dy, ay, aw)
			dz = lerpf(dz, az, aw)
		var tp := fp + Vector3(0, dy, dz - ((L.hip as Vector3).y - fp.y) * rake)
		var at := _skel_at * tp
		hoof_at[i] = here * at
		var own := 0.0                  # the hoof's own ground, over the plane, and the pace it changes at
		var pace := 0.0
		var py := NAN
		if ik_on and sw <= 0.0 and aw < 0.001:
			py = (here * Vector3(at.x, 0.0, at.z)).y
			if not is_nan(_py[i]):
				_hd[i].x -= py - _py[i]
			own = hoof_gy[i] - py if not is_nan(hoof_gy[i]) else 0.0
		elif ik_on:
			pace = hoof_vy[i] * (1.0 - aw)
			own = hoof_dy[i] * (1.0 - aw) - pace * late
		_py[i] = py
		# (a planted hoof drawn over its ground comes down to it three times as fast: set down at a slope's crease it was drawn
		# 5-6 cm over the ground for the first third of its stance, the swing's ground still in its follow)
		var hw := HOOF_W * (PLANT_DOWN if not is_nan(py) and _hd[i].x > own else 1.0)
		if sw > 0.0 and own > _hd[i].x:          # (a swinging hoof rises to a step's top fast: lifted at a ledge's foot it cut the corner)
			hw = HOOF_W * SWING_UP
		_hd[i] = _follow(Vector2(_hd[i].x + pace * dtf, _hd[i].y), own, hw, dtf)
		_hd[i].x = clampf(_hd[i].x, -0.5 * sz, 0.8 * sz)
		tp.y += _hd[i].x
		tgt[l] = tp
		leap = maxf(leap, ((tp - L.hip).length() - (float(L.l1) + float(L.l2)) * 0.985 - REACH_SLACK * sz) * aw)       # (a swinging hoof out of reach only lifts)
	# the back keeps the deepest reach of the stride (the stance's ends, above: the same the whole stride through, so it has
	# no motion of its own against the footfalls); what a leap's legs ask over that is held and let up again
	_drop_env = maxf(leap, _drop_env - DROP_RELEASE * maxf(dt, 0.0)) if moving else 0.0
	var drop := clampf(maxf(need, _drop_env), 0.0, 0.38) if moving else 0.0
	# --- gait weights and the stride's own timing
	var ww := 1.0 - smoothstep(walk_s, walk_s + (trot_s - walk_s) * 0.55, speed)
	var gw := smoothstep(trot_s, trot_s + (gallop_s - trot_s) * 0.7, speed)
	var tw := maxf(1.0 - ww - gw, 0.0)
	var amp := smoothstep(0.15, 1.35, speed)                     # (from nothing at the speed the legs start at: it began at an eighth)
	var hs := 1.0 / sqrt(heft)                                   # heavy horses move the body less, and later
	var dtc := clampf(dt, 0.0, 0.033)
	if dt > 0.0005:
		_acc_s = lerpf(_acc_s, accel.x, 1.0 - exp(-6.0 * dt))
		_turn_s = lerpf(_turn_s, turn, 1.0 - exp(-9.0 * dt))
	var acc := clampf(_acc_s / 6.0, -1.0, 1.0)
	# --- body motion, from the legs' own support (_support): four small beats and a rock at the walk, a two-beat bounce at
	# the trot, the canter's three beats rocking from the quarters to the leading fore, the gallop's fall through its four
	# and its rise into the suspension. In a leap nothing bears it.
	var sup := _support(cyc, g.off, float(g.duty), float(g.hz)) if moving else Vector4.ZERO
	var live := amp * hs * (1.0 - aw)
	var bounce := live * float(g.rise) * sup.x
	var rock := live * float(g.rock) * sup.y / sz
	var pitch := rock
	var roll := live * float(g.sway) * sup.z / sz
	var flex := 2.0 * sup.w                                      # the gallop's reach (+) and gather (-) round the suspension
	# starts and stops: the haunches coil under a start, sit down into a halt
	pitch += 0.07 * maxf(acc, 0.0) + 0.09 * maxf(-acc, 0.0)
	# turns: the body banks into it (the horse leans left into a left turn)
	var bank_want := clampf(atan(speed * turn / 9.8) * 0.9, -0.2, 0.2)
	_bank = lerpf(_bank, bank_want, 1.0 - exp(-5.0 * maxf(dt, 0.001)))
	roll -= _bank
	# the leap: haunches drop and the forehand lifts in the gather, the hindquarters push through the climb,
	# the nose tips down over the top, the forehand reaches for the ground and takes the landing
	pitch += 0.28 * gth + (0.5 * rise_w - 0.25 * tuck) * aw - 0.42 * fall_w * aw - 0.09 * lnd
	var fx := gw * flex * live
	var squat := (0.13 * gth + 0.1 * lnd) * sz + HIPS_AT * sz * (0.6 * rock + 0.07 * fx)      # (and the stride's turns of the hips, about the saddle)
	last_dy = bounce - drop - squat
	# --- the bones (world-aligned rotations about X, accumulated down the chains)
	_wrot.clear()
	var root_off := Vector3(0, last_dy, 0)
	_pose_bone("root", 0.0, 0.0, root_off)
	_pose_bone("hips", pitch * 0.6 + 0.07 * fx, roll * 0.8)
	_pose_bone("barrel", pitch * 0.3 - 0.1 * fx, roll * 0.2)
	_pose_bone("chest", -pitch * 0.4 - 0.05 * fx, 0.0)
	var br := sin(_t * 1.9 + _seed) * 0.01                      # breathing
	# the head: a nod at each forefoot's landing (lowest a tenth of a stride after it plants at the walk, deep; two tenths
	# at the trot, light), down with the forehand as the canter's and the gallop's fore beats take the weight, up over the
	# quarters' (the rock's own height, so it is the feet's too); carried out with speed
	var nx := lerpf(0.1, 0.2, 1.0 - ww)
	var fore2 := 0.5 * (cos(2.0 * TAU * (cyc + float(g.off[0]) - nx)) + cos(2.0 * TAU * (cyc + float(g.off[1]) - nx)))
	var nod := amp * (-(ww * 0.1 * heft + tw * 0.05) * fore2 + gw * 3.5 * sup.y / sz)
	var head_run := -0.1 * k + nod
	head_run += -0.22 * tuck * aw - 0.1 * gth - 0.14 * lnd       # the neck stretched out over the jump, tucked in the gather
	head_run += 0.2 * maxf(-acc, 0.0) - 0.05 * maxf(acc, 0.0)    # up and bracing into a halt
	var gz := graze
	var lead := _turn_s * 0.28                                     # the head leads into the turn
	_pose_bone("neck1", -gz * 0.5 + head_run * 0.35 + br, 0.0, Vector3.ZERO, false, lead * 0.2)
	_pose_bone("neck2", -gz * 0.62 + head_run * 0.3, 0.0, Vector3.ZERO, false, lead * 0.3)
	_pose_bone("neck3", -gz * 0.45 + head_run * 0.25, 0.0, Vector3.ZERO, false, lead * 0.3)
	_pose_bone("head", -gz * 0.25 + head_run * 0.1 + 0.05 * k, -_bank * 0.25, Vector3.ZERO, false, lead * 0.2)
	# ears: a flick now and then, laid back at the gallop
	_flick_t -= dt
	if _flick_t <= 0.0:
		_flick_t = randf_range(2.0, 6.0)
		_flick = 1.0
	_flick = maxf(0.0, _flick - dt * 3.0)
	_pose_bone("ear_r", -0.15 * k + sin(_flick * 9.0) * 0.18 * _flick, 0.0)
	_pose_bone("ear_l", -0.15 * k + sin(_flick * 7.0) * 0.1 * _flick, 0.0)
	# tail and mane: chains of springs, each joint softer and later than the last, shaken by the body's own
	# vertical and sideways motion, streaming out and up with speed
	var vyb := clampf((last_dy - _prev_dy) / maxf(dt, 0.001), -4.0, 4.0) if dt > 0.0005 else 0.0
	if dt > 0.0005:
		_prev_dy = last_dy
	# (its swing is the body's own: the fall and rise of the back, the stride's roll and the turn; they were sines of the phase)
	var drive := Vector2(-vyb * 0.09 + acc * -0.12 - rock * 0.5, -accel.y * 0.012 + sin(_t * 1.3 + _seed) * 0.1 - roll * 1.1 - _turn_s * 0.12 * k)
	for j in 4:
		var kj := (70.0 - 11.0 * float(j)) / heft
		var cj := 2.0 * sqrt(kj) * 0.32
		# carried with speed: the dock lifts and the hair streams out behind it and falls away again, an arch (every joint
		# was lifted alike: at the gallop a straight board level behind the horse)
		var tgt_j := Vector2(TAIL_LIFT[j] * k - (0.1 * gw if j == 0 else 0.0), 0.0) + drive * (0.7 + 0.35 * float(j)) + Vector2(sin(_t * 1.7 + float(j)) * 0.03, sin(_t * (1.7 + 0.2 * float(j)) + 1.0 + float(j)) * 0.07)
		if dtc > 0.0:
			_tail_v[j] += ((tgt_j - _tail_a[j]) * kj - _tail_v[j] * cj) * dtc
			_tail_a[j] = (_tail_a[j] + _tail_v[j] * dtc).clamp(Vector2(-0.9, -0.7), Vector2(0.9, 0.7))
		_pose_bone("tail%d" % j, _tail_a[j].x, _tail_a[j].y)
	for j in 3:
		var km := (46.0 - 8.0 * float(j)) / heft
		var cm := 2.0 * sqrt(km) * 0.3
		var tgt_m := Vector2(-0.26 * k, 0.0) + Vector2(drive.x * 0.8 - nod * 0.4, drive.y * 0.5) + Vector2(sin(_t * 1.5 + float(j)) * 0.04, sin(_t * 1.1 + float(j) * 1.3) * 0.05)
		if dtc > 0.0:
			_mane_v[j] += ((tgt_m - _mane_a[j]) * km - _mane_v[j] * cm) * dtc
			_mane_a[j] = (_mane_a[j] + _mane_v[j] * dtc).clamp(Vector2(-0.9, -0.6), Vector2(0.9, 0.6))
		_pose_bone("mane%d" % (j + 1), _mane_a[j].x, _mane_a[j].y)
	if tail_inst != null and absf(k - _flow) > 0.02:
		_flow = k
		tail_inst.set_instance_shader_parameter(&"flow", k)
	# lantern: a damped pendulum shaken by the stride and the horse's acceleration
	var shake := Vector2(sin(ph * 2.0 + 0.4) * 0.5 * k, sin(ph + 1.2) * 0.4 * k)
	var force := Vector2(-accel.x * 0.05, -accel.y * 0.05) + shake * 3.0
	_lan_v += (force - _lan * 38.0 - _lan_v * 3.2) * dt
	_lan += _lan_v * dt
	_lan = _lan.clamp(Vector2(-0.8, -0.8), Vector2(0.8, 0.8))
	_pose_bone("lantern", _lan.x, _lan.y)
	# legs
	var hips := {}
	var extra := 0.0
	var extra_g := 0.0
	for i in 4:
		var l: String = LEGS[i]
		if not _legs.has(l):
			continue
		var L: Dictionary = _legs[l]
		hips[l] = skel.get_bone_global_pose(_bi[L.up]).origin
		if float(swing[l]) <= 0.0 or aw > 0.001:               # (a planted hoof, or a leap's)
			var at: Vector3 = (tgt[l] as Vector3) - (hips[l] as Vector3)
			var most := (float(L.l1) + float(L.l2)) * 0.985 + REACH_SLACK * sz
			if aw <= 0.001:
				extra = maxf(extra, (at - Vector3(0, _hd[i].x, 0)).length() - most)   # the stride's own reach
			extra_g = maxf(extra_g, at.length() - most)                             # and to the ground the hoof stands on, or a leap's
	# the hip joints ride the pitching, rolling spine: solve from where they are now, and sink the back a little
	# further if a hoof would be left short of its place on the ground. The stride's share is held through the stride (as the
	# drop is); a reach down to low ground under one hoof, or a leap's, is let up again as soon as it is past
	_extra_env = maxf(minf(extra, 0.4), _extra_env - HOLD_RELEASE * maxf(dt, 0.0)) if moving else 0.0
	_ground_env = maxf(minf(extra_g, 0.4), _ground_env - DROP_RELEASE * maxf(dt, 0.0))
	# the back comes down to the two held drops through its follow; while it is on the way the hoof at the end of its reach
	# lifts its heel instead (_leg), as a horse's does, and at a halt the back rises, it is not put back up
	_sink = _follow(_sink, drop + maxf(_extra_env, _ground_env), SINK_W, dtf)
	if _sink.x != drop:
		var rise := drop - _sink.x
		last_dy = bounce - _sink.x - squat
		_pose_bone("root", 0.0, 0.0, Vector3(0, last_dy, 0))
		for l: String in hips:
			hips[l] = (hips[l] as Vector3) + Vector3(0, rise, 0)
	for i in 4:
		var l: String = LEGS[i]
		if not _legs.has(l):
			continue
		_leg(_legs[l], tgt[l], float(swing[l]), k, l.begins_with("f"), hips[l])


## `s` (x a value, y its speed) a step of `dt` nearer `to` on a critically damped spring of rate `w` (exact at any dt): it
## starts and arrives without a step in the value or in its speed.
static func _follow(s: Vector2, to: float, w: float, dt: float) -> Vector2:
	var e := exp(-w * dt)
	var x := s.x - to
	var j := s.y + w * x
	return Vector2(to + (x + j * dt) * e, (s.y - w * j * dt) * e)


## Two-bone solve in the sagittal plane (y up, z fore-aft) to put the fetlock on `target`.
func _leg(L: Dictionary, target: Vector3, sw: float, k: float, front: bool, hip: Vector3) -> void:
	var rel := target - hip
	var l1: float = L.l1
	var l2: float = L.l2
	var reach := (l1 + l2) * 0.999
	# near the end of its reach and past it (REACH_SLACK) the heel lifts straight up, it never slides. The lift begins a knee's
	# width before the leg is straight and eases in (it began when the leg was straight, at the planted hoof's whole pace: the
	# fetlock was thrown up 4-7 cm in a frame as it left the ground); no knee under the hip, where a standing leg is straight
	var away := absf(rel.z - ((L.fet_p as Vector3).z - (L.hip as Vector3).z)) / (l1 + l2)
	var knee := (l1 + l2) * REACH_KNEE * smoothstep(0.15, 0.4, away)
	var far := Vector2(rel.y, rel.z).length()
	var up := rel.y
	if far > reach - knee:
		var de := reach - knee * exp(-(far - (reach - knee)) / knee) if knee > 0.0001 else reach
		if absf(rel.z) < de:
			rel.y = -sqrt(de * de - rel.z * rel.z)
	up = rel.y - up                                        # how far the fetlock was lifted: the hoof turns onto its toe by as much
	var d := minf(maxf(Vector2(rel.y, rel.z).length(), 0.001), reach)
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var dir := Vector2(rel.y, rel.z).normalized()                    # (y, z)
	var perp := Vector2(-dir.y, dir.x)
	# the side the knee bends to (kept from the rest pose)
	var sgn: float = L.side
	var knee2 := dir * a + perp * h * sgn
	# rest directions (y, z) of the two segments
	var r1 := Vector2((L.knee as Vector3).y - (L.hip as Vector3).y, (L.knee as Vector3).z - (L.hip as Vector3).z)
	var r2 := Vector2((L.fet_p as Vector3).y - (L.knee as Vector3).y, (L.fet_p as Vector3).z - (L.knee as Vector3).z)
	var n1 := knee2
	var n2 := dir * d - knee2
	# rotation about +X taking a (y, z) direction to another: angle from atan2(z, y)
	var a1 := atan2(n1.y, n1.x) - atan2(r1.y, r1.x)
	var a2 := atan2(n2.y, n2.x) - atan2(r2.y, r2.x)
	# the pastern and hoof: kept level on the ground, folded back and up in the swing
	var fold := -sin(sw * PI) * (0.5 + 0.5 * k) * (0.9 if front else 0.55) - (_fold_f if front else _fold_h) - asin(clampf(up / (0.2 * (l1 + l2)), 0.0, 0.85))
	_pose_bone(L.up, a1, 0.0, Vector3.ZERO, true)
	_pose_bone(L.low, a2, 0.0, Vector3.ZERO, true)
	_pose_bone(L.fet, fold, 0.0, Vector3.ZERO, true)


## Pose `bone` with a rotation about X (and Z): accumulated onto its parent's, or absolute (the legs,
## solved in world space). Parents are posed first.
func _pose_bone(bone: String, ax: float, az := 0.0, off := Vector3.ZERO, absolute := false, ay := 0.0) -> void:
	if not _bi.has(bone):
		return
	var par: String = _par[bone]
	var pw: Basis = _wrot[par] if par != "" and _wrot.has(par) else Basis.IDENTITY
	var r := Basis(Vector3.UP, ay) * Basis(Vector3.RIGHT, ax) * Basis(Vector3.FORWARD, az)
	var w: Basis = r if absolute else pw * r
	_wrot[bone] = w
	var pg: Basis = pw * (_rest_g[par] as Basis) if par != "" else Basis.IDENTITY
	var local: Basis = pg.inverse() * (w * (_rest_g[bone] as Basis))
	var i: int = _bi[bone]
	skel.set_bone_pose_rotation(i, local.get_rotation_quaternion())
	if bone == "root":
		skel.set_bone_pose_position(i, (_rest_l[bone] as Vector3) + off)
