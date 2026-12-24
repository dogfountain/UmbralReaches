extends Node
## THE LIVING NIGHT, one node that holds every system of the night's light and life (Luke: "brighter landmarks with
## fire lights, mysteries etc, with a darker moon"; "a living night where lights change across the hours and react to
## the player"). The moon is darker; the land is dark; the places that matter carry their own light and are walked toward.
##   light_signatures  far cards and ground pools for every fire, window, tower and mystery (night_registry rows)
##   mystery_lights    a cold light on every unfound secret, a flare when it is found
##   fixture_pool      ten real lights lent to the nearest rows without one
##   living_windows    cottages that light at dusk, gutter out late, stir as the wanderer passes
##   moon_course       the moon's slow course, its cloud veils, and the one eclipse of the run
##   kindling_surge    a kindled brazier's ring of heat, its far surge, the cold fires that glint in answer
##   light_moths       moths at every fire, a scatter when he runs, moths to his own lantern when he stands
##   fog_banks         drifting mist stained warm and cold by what burns in it
##   air_motes         pollen, spores, damp, ash and dust adrift round him, seen only where the moon or a lamp finds them
##   hit_reads         rings, starbursts, a death's rising motes, tinted by damage school
##   telegraph_glow    the caster lit amber as it winds up, the interruptible one cold; the snap of a broken cast
##   folk              twelve ambient people (core/life/folk): sweeping, fiddling, dancing, tag, a watchman's round, graves
##   wanderer_life     warming his hands at a fire, a hand to the moths, his lantern swelling in the eclipse
## Villagers' new gestures and their de-synced gait live in core/life/village (villager_fidgets.gd).
## Settings.night_life (Settings > Effects > Living Night) switches the lot off at once: cards and pools hide, lent
## lights go dark, the moon returns to its fixed place, effects stop. Attached by world/main.gd after the atmosphere.
## Cost (measured by reading, not yet timed in the engine): three MultiMesh draws, about twenty lights' worth of
## uniform writes a second, ten unshadowed lights, no shaders compiled at runtime but the stock material.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Signatures := preload("res://core/world/night_life/light_signatures.gd")
const Pool := preload("res://core/world/night_life/fixture_pool.gd")
const Windows := preload("res://core/world/night_life/living_windows.gd")
const Mysteries := preload("res://core/world/night_life/mystery_lights.gd")
const Course := preload("res://core/world/night_life/moon_course.gd")
const Surge := preload("res://core/world/night_life/kindling_surge.gd")
const Moths := preload("res://core/world/night_life/light_moths.gd")
const Banks := preload("res://core/world/night_life/fog_banks.gd")
const Motes := preload("res://core/world/night_life/air_motes.gd")
const Hits := preload("res://core/world/night_life/hit_reads.gd")
const Tells := preload("res://core/world/night_life/telegraph_glow.gd")
const Wanderer := preload("res://core/world/night_life/wanderer_life.gd")
const Folk := preload("res://core/life/folk/folk_stage.gd")
const SkyLife := preload("res://core/world/night_life/sky_life.gd")
const Wx := preload("res://core/world/night_life/weather_life.gd")
const Vfxl := preload("res://core/world/night_life/vfx_library.gd")
const Arena := preload("res://core/world/night_life/arena_light.gd")
const Rooms := preload("res://core/world/night_life/interior_light.gd")
const Grade := preload("res://core/world/night_life/region_grade.gd")
const Bats := preload("res://core/world/night_life/fire_bats.gd")

var _poll := 0.0


## Attach to the night's root (once).
static func attach(root: Node) -> void:
	if root.get_node_or_null("NightLife") != null:
		return
	var n := (load("res://core/world/night_life/night_life.gd") as GDScript).new() as Node
	n.name = "NightLife"
	root.add_child(n)


func _ready() -> void:
	_poll = TickPhase.first(self, 0.5)
	Reg.clear()
	# the hour the save was left at, and whether this run has had its eclipse: a night played in short sittings goes on
	var at: Variant = Travel.story.get("night_clock")
	if at is float:
		Reg.clock = clampf(at, 0.0, 0.999)
	Course.eclipse_done = bool(Travel.story.get("eclipse_done", false))
	Reg.enabled = Settings.night_life
	var root := get_parent()
	var moon := root.get_node_or_null("Moon") as DirectionalLight3D
	var we := root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_add(Signatures.new(), "LightSignatures")
	_add(Pool.new(), "FixturePool")
	_add(Windows.new(), "LivingWindows")
	_add(Mysteries.new(), "MysteryLights")
	var course := Course.new()
	course.moon = moon
	course.env = we.environment if we != null else null
	course.fill = moon.get_parent().get_node_or_null("NightFill") as DirectionalLight3D if moon != null else null
	_add(course, "MoonCourse")
	var sky := SkyLife.new()
	sky.env = course.env
	_add(sky, "SkyLife")
	var wx := Wx.new()
	wx.env = course.env
	_add(wx, "WeatherLife")
	_add(Vfxl.new(), "VfxLibrary")
	var al := Arena.new()
	al.env = course.env
	_add(al, "ArenaLight")
	_add(Rooms.new(), "InteriorLight")
	_add(Grade.new(), "RegionGrade")
	_add(Bats.new(), "FireBats")
	_add(Surge.new(), "KindlingSurge")
	_add(Moths.new(), "LightMoths")
	_add(Banks.new(), "FogBanks")
	_add(Motes.new(), "AirMotes")
	_add(Hits.new(), "HitReads")
	_add(Tells.new(), "TelegraphGlow")
	_add(Wanderer.new(), "WandererLife")
	_add(Folk.new(), "Folk")


func _add(n: Node, nm: String) -> void:
	n.name = nm
	add_child(n)


func _process(delta: float) -> void:
	_poll -= delta
	if _poll <= 0.0:
		_poll = TickPhase.next(_poll, 0.5)
		Reg.enabled = Settings.night_life
		Travel.story["night_clock"] = Reg.clock          # (written out with the next save, as the night's age is: days.gd)
		Travel.story["eclipse_done"] = Course.eclipse_done
