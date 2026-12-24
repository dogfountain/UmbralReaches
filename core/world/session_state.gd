extends RefCounted
## The one list of process-lifetime `static var`s that hold *night* state, and the one place that
## resets them when a night is torn down (world/main.gd `_exit_tree`: quit, or the Deeper Night
## rebuilding the night in the same process). Load by path (no class_name):
##   const SessionState := preload("res://core/world/session_state.gd")
##
## Why: statics outlive the scene. A static that keeps a Node or a Callable dangles after the night
## is freed; a static registry that keeps the last build's entries makes the next build skip them
## (the Deeper Night lost a third of the Realm that way, see Realm.reset_registries). Every reset
## below is a typed call or a typed field write, so a rename fails at parse time instead of
## silently bringing the leak back.
##
## Rules (enforced by tools/run_tests.sh's static lint):
##   - No new `static var` typed Node / Node3D / Callable. The few that exist are listed in
##     NODE_REFS and are cleared here; prefer an instance node owned by the Zone.
##   - A new static that holds per-night state gets a line in `reset_night()` (or a `release()` in
##     its own file called from here). Pure caches of immutable Resources may stay static.
##
## Kept across a rebuild ON PURPOSE (not reset here; changing that changes gameplay):
##   UpgradeDB.live (core/life/progression/upgrade_db.gd)  recomputed by the Kindling runtime
##   Combo.feed / count / chain (core/skills/combo.gd)      the build sheet reads the run's totals (dropped on the way back to
##                                                          the title: the next slot played read the last one's)
##   CodexStore.* (core/world/realm/lore/codex_store.gd)   the Journal; persistence owns it
##   EnemySpawner._seal_camps / _seal_kills                seal bookkeeping: a seeding starts its own seals again (_seed)
##   ThornHenge.C / FOOT / STAIR_R / realm / stair_pts     set by use_realm() / build() every build
## Test-only hooks (tests set and clear them themselves; never touched by a night teardown):
##   VillageState.sandbox / kindled_override, SecretsState.quiet

const HudPrefs := preload("res://ui/hud_prefs.gd")
const SecretsState := preload("res://core/life/secrets/state.gd")
const Reactivity := preload("res://core/life/secrets/reactivity.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
const Footing := preload("res://core/world/footing.gd")
const LitGlass := preload("res://core/world/lit_glass.gd")
const FogBanks := preload("res://core/world/night_life/fog_banks.gd")
const VfxLibrary := preload("res://core/world/night_life/vfx_library.gd")
const MergeShader := preload("res://core/util/merge_shader.gd")
const NightReg := preload("res://core/world/night_life/night_registry.gd")
const Combo := preload("res://core/skills/combo.gd")
const SettleClock := preload("res://core/life/settle/settle_clock.gd")

## "file: var" for every static that holds a Node or a Callable. tools/run_tests.sh fails when a
## Node- or Callable-typed static appears that is not in this list.
const NODE_REFS := [
	"core/life/secrets/state.gd: host",
	"core/life/secrets/reactivity.gd: _host",
	"core/skills/afflict.gd: _inst",
	"core/enemy/enemy_spawner.gd: kind_hook",
	"core/enemy/enemy_spawner.gd: dress_hook",
	"core/world/realm/realm_pois_west_marches.gd: arena",
	"core/world/realm/realm_pois_east_marches.gd: lamp_node",
	# root-parented services that outlive a night on purpose (valid after it; each re-checks is_instance_valid)
	"core/util/time_slow.gd: _ticker",
	# the pooled Shade model hangs under the night: dropped below. CoverSim.live clears itself in _exit_tree
	"core/enemy/shade.gd: _spare",
	"core/weather/cover_sim.gd: live",
	# the reactive world's: footprints.gd clears its own in _exit_tree, Realm.release_caches() drops the one that floats the boards
	"core/world/reactive/footprints.gd: live",
	"core/world/reactive/breakables.gd: _float",
]


## Drop everything the night that is leaving registered. Idempotent; children have already run
## their own `_exit_tree` by the time the night root calls this.
static func reset_night() -> void:
	PlacementLog.reset()
	# the Realm's site / lane / portal registries and its build profile (only a Realm build fills them)
	Realm.reset_registries()
	# engine resources the world builders cache in statics (meshes, materials, shapes)
	Realm.release_caches()
	# Node refs: the secrets director releases these itself; again here so no night can leak them
	SecretsState.release()
	Reactivity.release()
	# the Marches' places keep their boss arena and the Spire's lamp for tests and quests
	for path: String in ["res://core/world/realm/realm_pois_west_marches.gd", "res://core/world/realm/realm_pois_east_marches.gd"]:
		var marches: Variant = load(path)
		marches.release()
	# the Encounters director installs these spawner hooks on _ready and only clears hold_for_rest
	# on exit; Callables bound to the freed director must not reach the next night's spawner
	# (a fresh boot has them unset, so this makes a rebuild match a fresh boot)
	EnemySpawner.kind_hook = Callable()
	EnemySpawner.dress_hook = Callable()
	EnemySpawner.hold_for_rest = false
	Shade._spare = null              # the parked model was freed with the night
	LightGrid.clear()                # braziers, mirrors and bells registered by the night that left
	HudPrefs.forget()                # the HUD toggles live in the slot's file: read them again
	# (30 Nov: engine objects these files made lazily and kept in statics past the night: the footing table held every
	# seated prop's Mesh, the lit-glass materials, the mist's cloud and the level column's beam textures. Made again on use.)
	Footing._cache.clear()
	LitGlass._mats.clear()
	FogBanks._tex = null
	FogBanks._shader = null
	VfxLibrary._col_tex = null
	MergeShader._flat_cache.clear()  # every shader the merges read, kept for the process
	StaticDraws.forget()             # its shader answers are keyed by instance id, which a later night's shader may reuse
	# (14 Dec: code audit) the rooms and the folk list were kept past the night: Travel's scene change cleared the rooms,
	# a Deeper Night rebuild in place did not; the folk list held the freed folk until a new stage replaced it
	Interiors.clear()
	NightReg.breathers = []
	SettleClock.cheer_until = 0      # a great one's fall is cheered for 75 s: the next night's folk opened with it
	if Travel.forced_title:          # the run ends here, not only the night
		Combo.reset()


## Names of NODE_REFS statics that still hold something live (for tests: empty after reset_night).
static func dangling() -> Array[String]:
	var out: Array[String] = []
	if SecretsState.host != null:
		out.append("secrets/state.gd: host")
	if Reactivity._host != null:
		out.append("secrets/reactivity.gd: _host")
	if EnemySpawner.kind_hook.is_valid():
		out.append("enemy_spawner.gd: kind_hook")
	if EnemySpawner.dress_hook.is_valid():
		out.append("enemy_spawner.gd: dress_hook")
	return out
