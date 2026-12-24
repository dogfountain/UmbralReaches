extends Node
## The progression runtime (docs/LIFE_PLAN.md, system "progression"). One per Realm, added by
## progression.gd. It owns nothing of the player's: it reads Travel.system_state("progression"),
## turns it into modifiers (UpgradeDB.mods -> UpgradeDB.live) and applies them from outside:
##   - player exports: gloom_max, gloom_rate_dark/rift, gloom_drain_lit, step_range, step_evade
##   - the SkillBook's slots are swapped for the subclasses under skills/ (same ids, same hotbar)
##     once anything is owned; their cooldown / max_charge are set here
##   - the loadout: slot 0 is Rift Bolt, slots 1..4 hold any known spell (the stock four by
##     default; Rift Tether, Umbral Well and Bound Shade once learned), swapped at a fire
##   - the staff core: the orb's look (orb_core.gd) and every Rift Bolt (MagicBolt.core)
##   - Events.enemy_killed -> a kill's relief mends Wounds (Oath of the Hollow, Lisle's Tally-Bead)
##   - the level's worth in a fight (Wounds, Breath, power) and the Gloom's caps (refresh), and the country's grip on the
##     dark where the wanderer stands (_region_tick)
## It also puts a "Tend the fire" spot on every kindled brazier (fire_spot.gd), lays the one charm that lies in the
## open (charm_pickup.gd; the rest are the hidden places' rewards), and spends ash for the Kindling menu (ui/growth.gd).

const TickPhase := preload("res://core/util/tick_phase.gd")
const DB := preload("res://core/life/progression/upgrade_db.gd")
const PathsDB := preload("res://core/life/progression/paths_db.gd")
const HearthDB := preload("res://core/life/progression/hearth_db.gd")
const FireSpot := preload("res://core/life/progression/fire_spot.gd")
const CharmPickup := preload("res://core/life/progression/charm_pickup.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const SealedSkill := preload("res://core/skills/skill_sealed.gd")
const QuestBookScript := preload("res://core/story/quest_book.gd")
const Hints := preload("res://ui/hints.gd")
const Guide := preload("res://core/story/guide.gd")
const SKILLS := {
	&"bolt": preload("res://core/life/progression/skills/bolt.gd"),
	&"lance": preload("res://core/life/progression/skills/lance.gd"),
	&"nova": preload("res://core/life/progression/skills/nova.gd"),
	&"ward": preload("res://core/life/progression/skills/ward.gd"),
	&"step": preload("res://core/life/progression/skills/step.gd"),
}
## Spells learned at the Kindling (no stock version; always their own script).
const LEARNED := {
	&"tether": preload("res://core/skills/skill_tether.gd"),
	&"well": preload("res://core/skills/skill_well.gd"),
	&"familiar": preload("res://core/skills/skill_familiar.gd"),
	&"peal": preload("res://core/skills/skill_peal.gd"),        # r36 Act II: Brannoc's gift
	&"storm": preload("res://core/skills/skill_storm.gd"),      # chain lightning that leaps foe to foe
	&"knives": preload("res://core/skills/skill_knives.gd"),    # a fan of seeking void blades
}
const OrbCore := preload("res://core/skills/orb_core.gd")
const CorePickup := preload("res://core/life/progression/core_pickup.gd")
const FIRE_REACH := 5.0            ## metres from a lit brazier that count as "at the fire"
const SID := "progression"
## What a level of the Remembrance is worth in a fight. (30 Nov, WAN-1: with +3 Wounds a level and nothing else the
## wanderer died in about four blows at every boss's gate, first night to last. A felled great one now deepens only its
## own country and the ones round it (Tiers), the vestment is armour (gear_db.gd BASE: Wounds), and a level gives Breath.)
const WOUNDS_PER_LEVEL := 4.0      ## 120 Wounds at level 0, 240 at 30 (plus gear, works and charms: wounds_add)
const BREATH_PER_LEVEL := 1.0      ## Stamina.MAX 100 at level 0, 130 at 30 (plus gear: breath_add)
const POWER_PER_LEVEL := 0.015     ## +45 % spell power at 30
## (30 Nov, SYS-4: about a dozen sources stacked Gloom held and slowed the gather until a full bar took ~25 minutes, so
## the dark stopped being the clock. Whatever is bought, Gloom held over the base stops at GLOOM_ADD_CAP and the
## gather never falls below DARK_FLOOR of its base; the Kindling says so where it shows them.)
const GLOOM_ADD_CAP := 100.0
const DARK_FLOOR := 0.6
## What is bought past those two ends still counts (from Act IV on the hearth and the embers alone reach them, and every meal,
## charm, Path step and affix of the kind did nothing): Gloom past the cap is Wounds, this many each, and a gather slowed
## past the floor makes a fire's relief that much stronger. HearthDB.past_height is the line that tells the buyer.
const OVER_WOUNDS := 0.5
## Haste on the held Rift Bolt multiplies the whole of a fight, so it stops here; every other spell's stops at CD_LEAST.
const BOLT_LEAST := 0.8
const CD_LEAST := 0.4
## The Rift Step's haste past its floor (the window must close, SkillStep.OPEN_GAP) is reach: metres for each second it would
## have saved. With the Open Door sworn every other "the Step recovers sooner" line was dead.
const STEP_OVER := 4.0
const WardSkill := preload("res://core/life/progression/skills/ward.gd")
## The country's grip: the dark gathers this much faster for every danger tier where the wanderer stands (tier 6 x1.24),
## so the clock tightens as the night deepens round you (read every half second, _region_tick).
const GATHER_PER_TIER := 0.04
const Tiers := preload("res://core/life/encounters/tiers.gd")
const Stamina := preload("res://core/player/stamina.gd")

var _player: Player
var _base := {}                    ## the player's own numbers, read once per player
var _vanilla := {}                 ## skill id -> {cooldown, max_charge} of the stock skill
var _spots := {}                   ## brazier instance id -> FireSpot
var _scan := 0.0
var _charms_laid := false
var _pending_fx: Node3D = null     ## brazier to flare when the Kindling closes after a purchase
var _orb_core := "?"               ## the core last shown on the orb
var _grip := 1.0                   ## the country's grip on the gather where the wanderer stands (GATHER_PER_TIER)
var _vowed := 1.0                  ## what the vows leave of it (Vows.gather_mult)


func _ready() -> void:
	name = "Progression"
	add_to_group(SID)
	_ensure_state()
	refresh()
	Events.enemy_killed.connect(_on_killed)
	Events.boss_slain.connect(_on_boss)
	Events.seal_broken.connect(func(_id: String) -> void: teach("step"))      # r35: the first seal
	Events.item_gained.connect(_on_item)
	for c: Script in SKILLS.values():
		var stock: Skill = (c.get_base_script() as GDScript).new()
		_vanilla[stock.id] = {"cooldown": stock.cooldown, "max_charge": stock.max_charge}
	for c: Script in LEARNED.values():
		var sk: Skill = (c as GDScript).new()
		_vanilla[sk.id] = {"cooldown": sk.cooldown, "max_charge": sk.max_charge}


func _process(delta: float) -> void:
	_scan -= delta
	# until a player is held, look every frame: a half-second wait left a reloaded hotbar unranked
	if _scan > 0.0 and _player != null and is_instance_valid(_player):
		return
	_scan = TickPhase.next(_scan, 0.5) if _player != null else TickPhase.first(self, 0.5)
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	if p != _player and p != null and p.skills() != null and not p.skills().slots.is_empty():
		_player = p
		_base.clear()
		_orb_core = "?"
		apply()
	_place_spots()
	_region_tick()
	if not _charms_laid and _realm_ready():
		_charms_laid = true
		Phys.at_tick(_lay_charms)                # each on ground found by ray: in the physics window (its own thread)


# --- state ------------------------------------------------------------------------------------

func state() -> Dictionary:
	return Travel.system_state(SID)


func _arrived() -> bool:
	var f: Variant = Travel.story.get("flags", {})
	return f is Dictionary and (f as Dictionary).has("arrived")


func _ensure_state() -> void:
	var st := state()
	if not st.has("taught"):
		# r35: a new game starts with Rift Bolt; a save from before staging keeps all five
		# Only a save read from disk can be from before staging. A new game is fresh even if the opening
		# has already set story flags (it can, when the first frames are slow).
		var fresh := not Travel.from_save or (st.is_empty() and Travel.bosses_slain.is_empty() \
				and Travel.seals_broken.is_empty() and not _arrived())
		st["taught"] = [] if fresh else DB.TAUGHT_LATER.duplicate()
	for k: String in ["ranks", "oaths"]:
		if not (st.get(k) is Dictionary):
			st[k] = {}
	for k: String in ["worn", "known"]:
		if not (st.get(k) is Array):
			st[k] = []
	st["spent"] = int(st.get("spent", 0))
	st["tier"] = DB.tier_of(st)
	if not st.has("gates_told"):
		st["gates_told"] = DB.felled(st).size()      # an older save: nothing to announce for what it already had


## Recompute the live modifiers from the save and push them onto the player.
func refresh() -> void:
	_ensure_state()
	var m := DB.mods(state())
	# the Paths (Remembrances), the Hearthfire, Hild's works, meals and Rested (hearth.gd)
	PathsDB.apply(m, state())
	HearthDB.apply(m, Travel.system_state("hearth"))
	var lv := int(PathsDB.level_of(int(Travel.system_state("progression").get("memory", 0))).level)
	m["power"] = float(m.get("power", 1.0)) + POWER_PER_LEVEL * float(lv)
	m["wounds_add"] = float(m.get("wounds_add", 0.0)) + WOUNDS_PER_LEVEL * float(lv)     # (was "=": gear and works were lost)
	m["breath_add"] = float(m.get("breath_add", 0.0)) + BREATH_PER_LEVEL * float(lv)
	m["gloom_add_raw"] = float(m.get("gloom_add", 0.0))
	m["dark_mult_raw"] = float(m.get("dark_mult", 1.0))
	m["gloom_add"] = minf(float(m.gloom_add_raw), GLOOM_ADD_CAP)
	m["dark_mult"] = maxf(float(m.dark_mult_raw), DARK_FLOOR)
	m["gloom_full"] = float(m.gloom_add_raw) >= GLOOM_ADD_CAP
	m["dark_full"] = float(m.dark_mult_raw) <= DARK_FLOOR
	m["wounds_add"] = float(m.wounds_add) + maxf(0.0, float(m.gloom_add_raw) - GLOOM_ADD_CAP) * OVER_WOUNDS
	m["lit_mult"] = float(m.get("lit_mult", 1.0)) * maxf(1.0, DARK_FLOOR / maxf(float(m.dark_mult_raw), 0.05))
	DB.live = m
	apply()


func ash() -> int:
	return Travel.count("grave_ash")


## Great ones ever felled (UpgradeDB.felled): the Kindling's gates, so the Deeper Night does not re-lock them.
func bosses() -> int:
	return DB.felled(state()).size()


# --- applying ---------------------------------------------------------------------------------

func apply() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var p := _player
	if _base.is_empty():
		for k: String in ["gloom_max", "gloom_rate_dark", "gloom_rate_rift", "gloom_drain_lit", "wounds_mend_lit", "wounds_max", "step_range", "step_evade",
				"walk_speed", "sprint_speed", "jump_velocity"]:
			_base[k] = float(p.get(k))
	var m := DB.live
	p.gloom_max = _base.gloom_max + float(m.get("gloom_add", 0.0))
	_push_gather()
	p.gloom_drain_lit = _base.gloom_drain_lit * float(m.get("lit_mult", 1.0))
	p.wounds_mend_lit = _base.wounds_mend_lit * float(m.get("lit_mult", 1.0))   # r35: a fire's relief mends Wounds too
	p.wounds_max = _base.wounds_max + float(m.get("wounds_add", 0.0))    # the Remembrance, gear, works and charms
	var stam := p.get_node_or_null("Stamina")
	if stam != null and "breath_max" in stam:
		stam.set("breath_max", Stamina.MAX + float(m.get("breath_add", 0.0)))     # the "gear may raise it" hook, written at last
	p.step_range = _base.step_range + (2.0 if int(m.get("step", 0)) >= 1 else 0.0) + float(m.get("step_range", 0.0)) \
			+ step_over(float((_vanilla.get(&"step", {}) as Dictionary).get("cooldown", INF)), int(m.get("step", 0)), m)
	p.step_evade = (0.6 if int(m.get("step", 0)) >= 2 else _base.step_evade) + float(m.get("step_evade_add", 0.0))
	# the Road (paths_db.gd): pace and spring
	p.walk_speed = _base.walk_speed * float(m.get("move_mult", 1.0))
	p.sprint_speed = _base.sprint_speed * float(m.get("move_mult", 1.0))
	p.jump_velocity = _base.jump_velocity * float(m.get("jump_mult", 1.0))
	if p.gloom > p.gloom_max:
		p.gloom = p.gloom_max
	if p.wounds > p.wounds_max - 1.0:                 # a meal or a piece of armour gone: never hollowed by a number shrinking
		p.wounds = maxf(0.0, p.wounds_max - 1.0)
	p.add_gloom(0.0)                                  # the HUD redraws the bar at the new size
	_apply_skills(p.skills())
	var core := String(m.get("core", ""))
	if core != _orb_core:
		_orb_core = core
		OrbCore.apply(p, core)


## Fill the five slots from the loadout (Rift Bolt, then the four chosen spells). A stock spell is
## swapped for its progression subclass once anything is owned (and back if the save is wiped);
## then the numbers that live on the Skill resource are set. An instance whose script is already
## right is kept (its chain, its shades).
func _apply_skills(book: SkillBook) -> void:
	if book == null:
		return
	var st := state()
	# gear, Paths and levels need the tuned skills too (30 Nov, WAN-14: a Path step or a level's power before the first worn
	# piece left the stock skills in, which read neither)
	var owned := int(st.get("tier", 0)) > 0 or not DB.worn(st).is_empty() or DB.core_of(st) != "" or DB.GearStats.any_worn() \
			or not PathsDB.taken(st).is_empty() or int(st.get("memory", 0)) >= PathsDB.need(0)
	var m := DB.live
	var ids: Array = ["bolt"] + DB.loadout(st)
	for i in mini(book.slots.size(), ids.size()):
		if String(ids[i]) == "":
			# r35: nothing taught for this slot yet: it stays sealed (empty, casts nothing)
			if book.slots[i] == null or book.slots[i].id != &"sealed":
				var sealed: Skill = SealedSkill.new()
				book.set_slot(i, sealed)
			continue
		var sid := StringName(String(ids[i]))
		var want := _script_for(sid, owned)
		if want == null:
			continue
		var s := book.slots[i]
		if s == null or s.get_script() != want:
			s = want.new()
			book.set_slot(i, s)
		else:
			s.action = SkillBook.SLOT_ACTIONS[i]
		var tuned: bool = LEARNED.has(sid) or (SKILLS.has(sid) and s.get_script() == SKILLS[sid])
		if not tuned:
			continue
		var v: Dictionary = _vanilla.get(s.id, {})
		var r := int(m.get(String(s.id), 0))
		if s.id == &"lance":
			s.max_charge = lance_charge(float(v.get("max_charge", s.max_charge)), r, m)
		s.cooldown = recovery(s.id, float(v.get("cooldown", s.cooldown)), r, m)
		var sp := DB.spell(String(s.id))
		if r > 0 and not sp.is_empty():
			s.blurb = "%s  [%s: %s]" % [s.blurb.split("  [")[0], ["I", "II", "III"][r - 1], String(sp.ranks[r - 1][0])]


## Seconds spell `id` takes to come back at rank `r` under the modifiers `m` (`stock`: the stock skill's own): the one sum
## behind the hotbar, and for any page that prints it.
static func recovery(id: StringName, stock: float, r: int, m: Dictionary) -> float:
	var cd := _hasted(id, stock, r, m)
	match id:
		&"ward":
			return maxf(cd, WardSkill.floor_s(r, m))
		&"step":
			return maxf(cd, _step_floor(r, m))
	return cd


static func _hasted(id: StringName, stock: float, r: int, m: Dictionary) -> float:
	var cd := stock
	match id:
		&"nova":
			if r >= 2:
				cd = 5.5
		&"ward":
			if r >= 2:
				cd = 17.0
		&"step":
			cd *= float(m.get("step_cd", 1.0)) * (0.5 if bool(m.get("door", false)) else 1.0)
		&"tether":
			if bool(m.get("hook", false)):
				cd -= 2.0
	return cd * maxf(BOLT_LEAST if id == &"bolt" else CD_LEAST, float(m.get("cd", 1.0)))


## The Step's floor in numbers (SkillStep.min_recovery reads the wanderer's own step_evade: the same sum, apply()).
static func _step_floor(r: int, m: Dictionary) -> float:
	return (0.6 if r >= 2 else 0.35) + float(m.get("step_evade_add", 0.0)) + SkillStep.OPEN_GAP


## Metres the Step gains from haste its floor will not let it use (STEP_OVER).
static func step_over(stock: float, r: int, m: Dictionary) -> float:
	return maxf(0.0, _step_floor(r, m) - _hasted(&"step", stock, r, m)) * STEP_OVER


## Seconds the Lance takes to fill (floored as the recoveries are: six sources stacked to a full Lance every 0.6 s).
static func lance_charge(stock: float, r: int, m: Dictionary) -> float:
	return stock * (0.75 if r >= 1 else 1.0) * maxf(0.5, float(m.get("lance_charge", 1.0)))


func _script_for(id: StringName, owned: bool) -> Script:
	if LEARNED.has(id):
		return LEARNED[id]
	if not SKILLS.has(id):
		return null
	var mine: Script = SKILLS[id]
	return mine if owned else mine.get_base_script()


func _on_killed(e: Node) -> void:
	# only a kill near the wanderer teaches: far warm-up / camp deaths during the build must not
	# hand Ember Lance before the first real fight (zz/spell_staging_test)
	if _player != null and is_instance_valid(_player) and e is Node3D \
			and (e as Node3D).global_position.distance_to(_player.global_position) <= 40.0:
		teach("lance")                                # r35: the first kill
	_kill_traits(e)
	var relief := float(DB.live.get("kill_relief", 0.0))
	if relief <= 0.0 or _player == null or not is_instance_valid(_player) or not (e is Node3D):
		return
	if (e as Node3D).global_position.distance_to(_player.global_position) <= 28.0:
		_player.mend(relief)                          # r35: a kill's relief mends Wounds (Gloom is the dark's alone)


func _on_boss(id: String) -> void:
	teach("nova")                                     # r35: the first great one
	var st := state()
	var f := DB.felled(st)                            # (Travel has already counted this kill: the seeding takes it)
	if not f.has(id):
		f.append(id)
	var told := int(st.get("gates_told", 0))
	st["gates_told"] = f.size()
	refresh()
	# (30 Nov: said after every boss; the gates run 1..4, one an act, so the fifth great one and the Deeper Night's second
	# falls open nothing, and stay quiet)
	if f.size() > told and f.size() <= 4:
		get_tree().create_timer(7.0, false).timeout.connect(func() -> void:
			Events.toast.emit("The fires will take more of your ash now. Feed them at the Kindling."))


func _on_item(id: String, amount: int, _total: int) -> void:
	if amount <= 0:
		return                          # (14 Dec: code audit) a spend (Travel.take) is no find: a core taken out went back in the orb
	var st := state()
	if String(ItemDB.def(id).kind) == "core":
		# a found core goes in the orb at once if the orb holds the Hollow Core
		if DB.core_of(st) == "" or String(st.get("core", "")) == id:      # (a forged core is in the orb before it is handed over: forge())
			st["core"] = id
			var verb: String = {"core_prism": "bolts split", "core_lodestar": "bolts chain", "core_cinder": "bolts burn", "core_rime": "bolts chill"}.get(id, "every Rift Bolt is changed")
			Events.toast.emit("%s. It settles into the orb: %s." % [ItemDB.def(id).name, verb])
		else:
			Events.toast.emit("%s. Set it in the orb at a kindled fire: Kindling [%s], Staff." % [ItemDB.def(id).name, InputSetup.live_label("kindling", Settings.using_pad, "K")])
		refresh()
	elif String(ItemDB.def(id).kind) == "charm":
		# a found charm goes on at once if a slot is free
		var w := DB.worn(st)
		if not w.has(id) and w.size() < DB.slots(st):
			w.append(id)
			st["worn"] = w
			Events.toast.emit("%s. You wear it." % ItemDB.def(id).name)
		elif not w.has(id):
			Events.toast.emit("%s. Your cords are full: wear it from the Kindling [%s]." % [ItemDB.def(id).name, InputSetup.live_label("kindling", Settings.using_pad, "K")])
		refresh()
	elif id == "grave_ash" and not st.has("told") and ash() >= 6:
		st["told"] = true
		Events.toast.emit("Grave ash. Feed it to a kindled fire [%s] to grow stronger." % Interactable.prompt_key())


# --- spending ---------------------------------------------------------------------------------

## Why `id` (ember, spell or rite) can't be bought now, or "" if it can.
func why_not(id: String, at_fire: bool) -> String:
	var st := state()
	if DB.TAUGHT_LATER.has(id) and not DB.knows(st, id):
		return "Not yet taught."
	if DB.learnable(id) and not DB.knows(st, id):
		return "Learn %s first." % String(DB.spell(id).name)
	var nx := DB.next_of(st, id)
	if nx.is_empty():
		return "Complete."
	if nx.has("needs") and Travel.count(String(nx.needs)) <= 0:
		return "Needs the %s." % ItemDB.def(String(nx.needs)).name
	if bosses() < int(nx.gate):
		return _gate_text(int(nx.gate), "take")
	if ash() < int(nx.cost):
		return "Needs %d grave ash (you carry %d)." % [nx.cost, ash()]
	if Travel.count("relic_fragment") < int(nx.get("frag", 0)):
		return "Needs %d relic fragments as well (you carry %d)." % [int(nx.frag), Travel.count("relic_fragment")]
	if not at_fire:
		return "Only at a kindled fire."
	return ""


func buy(id: String, at_fire: bool) -> String:
	var why := why_not(id, at_fire)
	if why != "":
		return why
	var st := state()
	var nx := DB.next_of(st, id)
	_spend(int(nx.cost))
	_spend_frag(int(nx.get("frag", 0)))
	(st.ranks as Dictionary)[id] = int(nx.rank)
	var teaches := String(DB.rite(id).get("teach", ""))
	if teaches != "" and not DB.knows(st, teaches):
		var k: Array = st.get("known", [])
		k.append(teaches)
		st["known"] = k
		Events.toast.emit("Learned: %s. Set it on your bar at a kindled fire (Loadout)." % String(DB.spell(teaches).name))
	_commit()
	return ""


func why_not_oath(tier: int, at_fire: bool) -> String:
	var o := DB.oath_tier(tier)
	if o.is_empty():
		return "?"
	if DB.oath(state(), tier) != "":
		return "Sworn."
	if bosses() < int(o.gate):
		return _gate_text(int(o.gate), "hear")
	if ash() < int(o.cost):
		return "Needs %d grave ash (you carry %d)." % [o.cost, ash()]
	if not at_fire:
		return "Only at a kindled fire."
	return ""


func swear(tier: int, pick: String, at_fire: bool) -> String:
	var why := why_not_oath(tier, at_fire)
	if why != "":
		return why
	_spend(int(DB.oath_tier(tier).cost))
	(state().oaths as Dictionary)[str(tier)] = pick
	_commit()
	return ""


## Break a vow: the tier is free to swear again (the ash is not returned).
func forswear(tier: int, at_fire: bool) -> String:
	if not at_fire:
		return "Only at a kindled fire."
	(state().oaths as Dictionary).erase(str(tier))
	_commit()
	Events.toast.emit("The vow is broken. The ash does not come back, and the other vow is offered again.")
	return ""


## Put a charm on or take it off. Allowed anywhere (they hang on a cord, not in the fire).
func toggle_charm(id: String) -> String:
	if Travel.count(id) <= 0:
		return "Not found yet."
	var st := state()
	var w := DB.worn(st)
	if w.has(id):
		w.erase(id)
	elif w.size() >= DB.slots(st):
		return "Every cord is full (%d). Take one off first." % DB.slots(st)
	else:
		w.append(id)
	st["worn"] = w
	_commit(false)
	return ""


# --- learning, the loadout and the staff core -----------------------------------------------

## (30 Nov, SYS-12: said "of the three"; there are five great ones, one an act, and the gates count them 1..5.)
func _gate_text(gate: int, verb: String) -> String:
	return "The fire will %s this once %s of the great ones %s fallen." % [verb, ["", "one", "two", "three", "four", "all five"][clampi(gate, 0, 5)], "has" if gate == 1 else "have"]


func why_not_learn(id: String, at_fire: bool) -> String:
	var sp := DB.spell(id)
	if not sp.has("learn"):
		return "?"
	if DB.knows(state(), id):
		return "Learned."
	var l: Dictionary = sp.learn
	if l.has("rite"):
		var ri := DB.rite(String(l.rite))
		return "Taught by a rite: %s, with the %s (Relics)." % [String(ri.get("name", "?")), String(ItemDB.def(String(ri.get("needs", ""))).name)]
	if l.has("story") and not QuestBookScript.done(String(l.story)):
		return "Brannoc Bellwright teaches it, when the Founder's peal is answered."
	if bosses() < int(l.gate):
		return _gate_text(int(l.gate), "teach")
	if ash() < int(l.cost):
		return "Needs %d grave ash (you carry %d)." % [int(l.cost), ash()]
	if not at_fire:
		return "Only at a kindled fire."
	return ""


func learn(id: String, at_fire: bool) -> String:
	var why := why_not_learn(id, at_fire)
	if why != "":
		return why
	_spend(int((DB.spell(id).learn as Dictionary).cost))
	var st := state()
	var k: Array = st.get("known", [])
	k.append(id)
	st["known"] = k
	_commit()
	return ""


## Put spell `id` in hotbar slot `slot` (1..4); if it sits in another slot the two trade places.
func set_loadout(slot: int, id: String, at_fire: bool) -> String:
	if not at_fire:
		return "Only at a kindled fire."
	if slot < 1 or slot > 4 or id == "bolt":
		return "Rift Bolt keeps the first slot."
	var st := state()
	if not DB.knows(st, id):
		return "Not learned yet."
	var lo := DB.loadout(st)
	var cur := lo.find(id)
	if cur == slot - 1:
		return ""
	if cur >= 0:
		lo[cur] = lo[slot - 1]
	lo[slot - 1] = id
	st["loadout"] = lo
	_commit(false)
	return ""


## The next known spell (not Rift Bolt) for slot `slot`, after the one in it now.
func cycle_slot(slot: int, at_fire: bool) -> String:
	var st := state()
	var k := DB.known(st)
	k.erase("bolt")
	if k.is_empty():
		return "Not yet taught."                      # r35: only Rift Bolt known so far
	var lo := DB.loadout(st)
	var i := k.find(lo[clampi(slot - 1, 0, 3)])
	return set_loadout(slot, String(k[(i + 1) % k.size()]), at_fire)


func why_not_forge(core_id: String, at_fire: bool) -> String:
	var c := DB.core(core_id)
	if c.is_empty() or core_id == "":
		return "?"
	if Travel.count(core_id) > 0:
		return "Forged."
	if not c.has("forge"):
		return "Not forged: it lies in %s." % String(DB.CORE_SPOTS.get(core_id, {}).get("where", "the valley"))
	var f: Dictionary = c.forge
	if Travel.count("relic_fragment") < int(f.frag):
		return "Needs %d relic fragments (you carry %d). The valley's hidden places hold them." % [int(f.frag), Travel.count("relic_fragment")]
	if ash() < int(f.ash):
		return "Needs %d grave ash (you carry %d)." % [int(f.ash), ash()]
	if not at_fire:
		return "Only at a kindled fire."
	return ""


func forge(core_id: String, at_fire: bool) -> String:
	var why := why_not_forge(core_id, at_fire)
	if why != "":
		return why
	var f: Dictionary = DB.core(core_id).forge
	_spend_frag(int(f.frag))
	_spend(int(f.ash))
	state()["core"] = core_id
	Travel.give(core_id, 1, false)
	_commit()
	return ""


## Set an owned core in the orb ("" = the Hollow Core). Only at a fire.
func set_core(core_id: String, at_fire: bool) -> String:
	if not at_fire:
		return "Only at a kindled fire."
	if core_id != "" and Travel.count(core_id) <= 0:
		return "Not yours yet."
	state()["core"] = core_id
	_commit()
	return ""


func _spend(n: int) -> void:
	Travel.take("grave_ash", n, false)              # (14 Dec: Travel.take; _commit saves)
	var st := state()
	st["spent"] = int(st.get("spent", 0)) + n


## Relic fragments spent, told to whatever counts the satchel (30 Nov: written to Travel.items with no item_gained, so
## the Satchel's count went stale).
func _spend_frag(n: int) -> void:
	if n <= 0:
		return
	Travel.take("relic_fragment", n, false)        # (14 Dec: Travel.take; _commit saves)


func _commit(flare := true) -> void:
	refresh()
	Travel.save_next()
	if flare:
		_pending_fx = _nearest_fire()


## The Kindling closed: if something was bought, the fire flares and its embers stream into you.
func celebrate() -> void:
	var b := _pending_fx
	_pending_fx = null
	if b == null or not is_instance_valid(b) or _player == null or not is_instance_valid(_player):
		return
	var from := b.global_position + Vector3.UP * 1.0
	var to := _player.global_position + Vector3.UP * 1.0
	SpellFx.column(b.global_position, 0.6, 3.2, 0.9)
	Vfx.burst(from, Color(2.8, 1.2, 0.35), {"count": 60, "life": 0.9, "speed": Vector2(2.0, 6.0), "size": 0.05, "gravity": -2.0, "trail": 0.1, "dir": Vector3.UP, "spread": 40.0})
	for k in 3:
		Vfx.arc(from, to, Color(2.6, 1.1, 0.4), 0.35 + 0.1 * float(k), 0.35)
	SpellFx.shell(to, 0.2, 1.6, Color(2.4, 1.0, 0.35), 0.4)
	Vfx.burst(to, Color(2.6, 1.3, 0.5), {"count": 40, "life": 0.8, "speed": Vector2(0.3, 1.4), "size": 0.045, "gravity": -1.5, "radius": 0.5, "swirl": 3.0, "turbulence": true})
	Vfx.light(to, Color(1.0, 0.55, 0.25), 3.0, 6.0, 0.6)
	Sfx.chime("fire", to, -2.0, 0.8)     # (WX-16: the fire's chime, not the ward's)


# --- fires ------------------------------------------------------------------------------------

## The kindled brazier within FIRE_REACH of the wanderer, or null.
func _nearest_fire() -> Node3D:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null:
		return null
	var best: Node3D = null
	var best_d := FIRE_REACH
	for n in get_tree().get_nodes_in_group(Groups.BRAZIER):     # (not INTERACTABLE: ~1,000 nodes, _place_spots)
		if n is Brazier and (n as Brazier).lit:
			var d := (n as Node3D).global_position.distance_to(p.global_position)
			if d < best_d:
				best_d = d
				best = n
	return best


func at_fire() -> Node3D:
	return _nearest_fire()


## Every brazier (the Realm's, and the Ossuary's as it streams in) gets a "Tend the fire" spot.
func _place_spots() -> void:
	for id in _spots.keys():
		if not is_instance_valid(_spots[id]) or not is_instance_valid(instance_from_id(id)):
			if is_instance_valid(_spots[id]):
				(_spots[id] as Node).queue_free()
			_spots.erase(id)
	for n in get_tree().get_nodes_in_group(Groups.BRAZIER):     # (every Brazier joins it: the interactables were ~1000 nodes)
		if n is Brazier and not _spots.has(n.get_instance_id()):
			var s := FireSpot.new()
			s.name = "FireSpot_" + String(n.name)
			s.brazier = n
			add_child(s)
			s.global_position = (n as Node3D).global_position
			_spots[n.get_instance_id()] = s           # (30 Nov, SYS-9: "Make camp" is the spot's held action now, not a second seat)


## How fast the dark gathers now: what was bought and the vows sworn, no slower than DARK_FLOOR together, x the country's grip.
func _push_gather() -> void:
	var k := maxf(float(DB.live.get("dark_mult_raw", 1.0)) * _vowed, DARK_FLOOR) * _grip
	_player.gloom_rate_dark = _base.gloom_rate_dark * k
	_player.gloom_rate_rift = _base.gloom_rate_rift * k


## The country's grip on the gather (GATHER_PER_TIER) and the vows' (Vows.gather_mult: some hold only in a saddle, or in
## Perilous country): re-read every half second, pushed only when one of them changes.
func _region_tick() -> void:
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		return
	var g := 1.0 + GATHER_PER_TIER * float(Tiers.tier_at(_player.global_position))
	var v := Vows.gather_mult(_player)
	if (is_equal_approx(g, _grip) and is_equal_approx(v, _vowed)) or _base.is_empty():
		return
	_grip = g
	_vowed = v
	_push_gather()


# --- charms in the world ----------------------------------------------------------------------

func _realm_ready() -> bool:
	var root := get_parent()
	return root != null and root.has_meta("realm_done")


func _lay_charms() -> void:
	var space := Phys.space(self)
	if space == null:
		return
	for id: String in DB.CHARM_SPOTS:
		if Travel.count(id) > 0 or not (DB.CHARM_SPOTS[id] as Dictionary).has("at"):
			continue                             # (a hidden place's reward: core/life/secrets pays it)
		var at := ground_spot(space, DB.CHARM_SPOTS[id].at)
		if at == Vector3.INF:
			push_warning("PROGRESSION: no ground for %s" % id)
			continue
		var c := CharmPickup.new()
		c.item_id = id
		c.name = "Charm_" + id
		add_child(c)
		c.global_position = at
	for id: String in DB.CORE_SPOTS:
		if Travel.count(id) > 0 or not (DB.CORE_SPOTS[id] as Dictionary).has("at"):
			continue
		var at := ground_spot(space, DB.CORE_SPOTS[id].at)
		if at == Vector3.INF:
			push_warning("PROGRESSION: no ground for %s" % id)
			continue
		var cp := CorePickup.new()
		cp.item_id = id
		cp.name = "Core_" + id
		add_child(cp)
		cp.global_position = at


## Open, level, dry ground near `xz` (terrain, not a roof): a spiral of probes, first that fits.
## Fen pools count when the probe lands on a bank or stone above the water line. Registered
## sites (buildings, barrows, graves) and lanes are kept clear, as zz/realm_audit expects.
static func ground_spot(space: PhysicsDirectSpaceState3D, xz: Vector2) -> Vector3:
	for ring in 34:
		var n := 1 if ring == 0 else 6 + ring
		for k in n:
			var a := TAU * float(k) / float(n) + float(ring) * 0.7
			var p := xz + Vector2(cos(a), sin(a)) * float(ring) * 0.9
			var top := RealmLand.height_at(p.x, p.y)
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, top + 12.0, p.y), Vector3(p.x, top - 4.0, p.y), Layers.WORLD | Layers.PROPS)
			var hit := space.intersect_ray(q)
			if hit.is_empty() or (hit.normal as Vector3).y < 0.85:
				continue
			var y := (hit.position as Vector3).y
			if absf(y - top) > 2.5:
				continue                     # a roof, a wall top, a tree: not the ground
			if RealmLand.in_water(p.x, p.y) and y < RealmLand.WATER_Y + 0.25:
				continue                     # under the fen's water
			if WorldLanes.intrudes(space, AABB(Vector3(p.x - 0.4, y, p.y - 0.4), Vector3(0.8, 1.0, 0.8)), 0.4) != "":
				continue                     # keep out of buildings' sites and off the lanes
			return hit.position
	return Vector3.INF


# --- r35: the story teaches the spells -----------------------------------------------------------
## Start with Rift Bolt. The Keep teaches Lantern Ward (dialogue "teach:ward"), the first kill Ember
## Lance, the first seal Rift Step, the first great one Umbral Nova. Each is said once, with its key.
const TEACH_LINES := {
	"ward": "The Keep's fire is yours to set. Lantern Ward: %s plants a fire where you stand; your hand lamp is only a lamp between casts.",
	"lance": "The first of them falls, and the staff drinks its ember. Ember Lance: %s.",
	"step": "The seal breaks, and the Rift pulls at your feet. Rift Step: %s.",
	"nova": "The great one's dark comes apart round you, and you keep some. Umbral Nova: %s.",
}
## A guided save also gets the spell as a lesson with its key on a painted cap (ui/key_cap.gd tokens).
const TEACH_TIPS := {
	"ward": "Lantern Ward: a light where you stand, for a breath of the dark",
	"lance": "Ember Lance: hold to charge, let go to throw",
	"step": "Rift Step: a few strides through anything, untouched",
	"nova": "Umbral Nova: a ring of dark; every Mark in it goes off",
}


## Teach `id` (one of DB.TAUGHT_LATER) if it is not known yet. True if it was taught now.
func teach(id: String) -> bool:
	var st := state()
	if not DB.TAUGHT_LATER.has(id) or DB.knows(st, id):
		return false
	var t: Array = st.get("taught", []) if st.get("taught", []) is Array else []
	t.append(id)
	st["taught"] = t
	refresh()
	Travel.save_soon()
	var slot := DB.loadout(st).find(id) + 1
	var key := DB.slot_key(slot) if slot >= 1 and slot < DB.SLOT_KEYS.size() else "the Loadout"
	var line := String(TEACH_LINES.get(id, "%s")) % key
	if Guide.on() and slot >= 1 and slot < DB.SLOT_ACTIONS.size():
		Hints.once(StringName("tip_spell_" + id), "{%s} %s" % [String(DB.SLOT_ACTIONS[slot]), String(TEACH_TIPS.get(id, id))])
	if id == "ward" or not is_inside_tree():
		Events.toast.emit(line)          # the keep's own line: said at once
	else:
		# a kill's or a seal's banner is still on the screen: the teaching waits until it has left
		get_tree().create_timer(2.6).timeout.connect(func() -> void: Events.toast.emit(line))
	return true



## r36: a spell given by the story (the Founder's Peal from Brannoc): known at once, no ash, no fire.
func gift(id: String) -> bool:
	var st := state()
	if DB.spell(id).is_empty() or DB.knows(st, id):
		return false
	var k: Array = st.get("known", [])
	k.append(id)
	st["known"] = k
	_commit()
	Events.toast.emit("Learned: %s. Set it on your bar at a kindled fire." % String(DB.spell(id).name))
	return true



## What a kill near the wanderer is worth to her charms and gear affixes.
##   kill_spark  one kill in four takes 1 s off every spell's recovery (Varr's Signet)
##   ash_find    that share of a pinch more, rounded by chance (an affix); a summoned add pays none, as rewards.gd
## (30 Nov, SYS-1: the ash_hunger trait, a second pinch every kill, is gone with the gear traits.)
func _kill_traits(e: Node) -> void:
	if _player == null or not is_instance_valid(_player) or not (e is Node3D) or e.has_meta(&"boss_id"):
		return
	if (e as Node3D).global_position.distance_to(_player.global_position) > 28.0:
		return
	if bool(DB.live.get("kill_spark", false)) and randf() < 0.25:
		var book := _player.skills()
		if book:
			for i in book.slots.size():
				book.refund(i, 1.0)
	var extra := 0
	if not e.has_meta(&"summoned_by") and randf() < float(DB.live.get("ash_find", 0.0)):
		extra += 1
	if extra > 0:
		Travel.give("grave_ash", extra, false, false)
