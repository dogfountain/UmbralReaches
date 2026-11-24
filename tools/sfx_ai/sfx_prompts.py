"""The prompt book: every sound the game plays that the open text-to-audio model (Stable Audio Open) will make, with a prompt and a layering
recipe each. Data only; sfx_list.py joins it with the game's own banks (cue_bank.gd, enemy_bank.gd, the ambience beds and spots) and
refuses to run when a sound the game plays has no prompt, so the list can never fall behind the game.

Prompt style that works for the model (Stable Audio Open, 47.6 s max, 44.1 kHz stereo): a noun phrase for the sound, its material, its
space, its mood; a negative prompt for what to keep out. The game is DARK FANTASY at night: stone, iron, bone, old wood, fire, wind, a
ruined realm. Always end with the house suffix.

KINDS name the layering recipe (LAYERS below): each layer is generated on its own, then post.py aligns them on the onset and sums them:
  transient  the first 20-80 ms: the click, the strike, the snap (high-passed, dry)
  body       the sound itself, its weight (the mid of the spectrum)
  sub        a low thump under big things (low-passed under ~140 Hz)
  tail       the room it happened in: a decaying ring or reverb wash, delayed under the body, quiet
"""

HOUSE = "dark fantasy video game sound effect, close-mic, clean, no music, no speech"
NEG = "music, melody, speech, vocals, drums loop, low quality, distortion, noise floor, hiss, clipping"

# kind -> list of layers: role, seconds to generate, high-pass Hz, low-pass Hz, gain dB, delay ms, prompt prefix
LAYERS = {
    "ui": [("body", 2.0, 150, 12000, 0.0, 0, "")],
    "ui_deep": [("transient", 1.0, 1500, 16000, -3.0, 0, "sharp click of "), ("body", 3.0, 100, 12000, 0.0, 0, ""), ("tail", 3.0, 300, 9000, -14.0, 40, "soft reverb tail of ")],
    "foley": [("transient", 1.0, 1200, 16000, -2.0, 0, "sharp contact transient of "), ("body", 3.0, 80, 12000, 0.0, 0, "")],
    "impact": [("transient", 1.0, 1800, 16000, -2.0, 0, "sharp impact transient of "), ("body", 3.0, 90, 10000, 0.0, 6, ""),
               ("sub", 2.0, 30, 140, -4.0, 0, "deep sub thump under "), ("tail", 4.0, 250, 8000, -16.0, 50, "decaying stone-hall echo of ")],
    "magic": [("body", 4.0, 120, 14000, 0.0, 0, ""), ("shimmer", 4.0, 2500, 18000, -9.0, 20, "airy high shimmer of "), ("tail", 5.0, 300, 9000, -14.0, 80, "long cavernous tail of ")],
    "bell": [("transient", 1.0, 2500, 18000, -4.0, 0, "metal strike transient of "), ("body", 8.0, 120, 16000, 0.0, 0, ""), ("tail", 8.0, 200, 8000, -12.0, 120, "long ringing decay of ")],
    "voice": [("body", 3.0, 70, 9000, 0.0, 0, ""), ("breath", 3.0, 1500, 12000, -12.0, 0, "breath and rasp of "), ("tail", 3.0, 250, 6000, -16.0, 60, "small cave reverb of ")],
    "boss": [("sub", 4.0, 25, 120, -3.0, 0, "huge sub boom under "), ("body", 8.0, 60, 12000, 0.0, 0, ""), ("tail", 10.0, 200, 7000, -10.0, 150, "vast hall reverb tail of ")],
    "stinger": [("body", 12.0, 60, 14000, 0.0, 0, ""), ("tail", 8.0, 200, 8000, -12.0, 200, "huge reverb tail of ")],
    "ambient_loop": [("body", 30.0, 30, 16000, 0.0, 0, "")],
    "spot": [("body", 4.0, 100, 14000, 0.0, 0, "")],
    "step": [("transient", 1.0, 900, 14000, -2.0, 0, ""), ("body", 1.5, 60, 9000, 0.0, 0, "")],
}

# ---------------------------------------------------------------------------------------------------------------------------------
# the cue bank (core/audio/cue_bank.gd): id -> (kind, seconds of the final sound, prompt)
CUES = {
    # the interface
    "ui_open": ("ui", 0.4, "two soft glassy chime notes rising, a menu opening, gentle"),
    "ui_close": ("ui", 0.4, "two soft glassy chime notes falling, a menu closing, gentle"),
    "ui_page": ("ui", 0.45, "a parchment page turning twice, dry paper rustle"),
    "ui_map_open": ("ui_deep", 0.9, "a large old map unrolled on a wooden table, parchment unfurling, a soft leather thud"),
    "ui_map_close": ("ui_deep", 0.7, "an old map rolled up quickly, parchment and leather"),
    "ui_map_pin": ("ui", 0.3, "a pin pressed into thick parchment, a tiny bright ping"),
    "ui_deny": ("ui", 0.45, "two low dull descending wooden tones, a refusal, muted"),
    "ui_buy": ("ui_deep", 0.8, "coins dropped into a hand and a bright small bell, a purchase"),
    "ui_equip": ("foley", 0.5, "leather strap and buckle fastening, a short leather and metal clink"),
    "ui_unequip": ("foley", 0.4, "leather strap loosening, a soft leather and metal rustle"),
    "ui_toast": ("ui", 0.7, "a single soft bell note, a gentle notification"),
    "ui_count_open": ("ui_deep", 1.6, "a deep bronze bell stroke with a choir breath behind it, solemn, a ledger opened"),
    "ui_chronicle": ("ui_deep", 1.3, "a brush of quill on paper and a small bell, a chronicle written"),
    "ui_shutter": ("foley", 0.35, "a mechanical camera shutter, two crisp clicks with a wooden thunk"),
    "ui_slider": ("ui", 0.08, "a tiny soft tick"),
    # the world
    "door_open": ("foley", 1.0, "a heavy old wooden door creaking open slowly on iron hinges, a stone room"),
    "door_close": ("impact", 0.7, "a heavy wooden door closing with a thud and an iron latch click"),
    "chest_open": ("foley", 1.4, "an old iron-bound wooden chest lid creaking open, a latch, a hollow thunk"),
    "pickup": ("ui", 0.6, "two quick plucked harp notes rising, an item picked up"),
    "pickup_rare": ("bell", 1.4, "three bright ascending bell notes with a shimmer, a rare find"),
    "ash_gain": ("ui", 0.6, "ash embers crackling softly with a tiny bell, warm"),
    "kindle_breath": ("magic", 2.0, "a slow breath igniting into a warm flame, a soft fire swell"),
    "beacon_light": ("boss", 3.2, "a great beacon fire lighting, a deep horn swell and a bronze bell, a rush of flame"),
    "camp_begin": ("magic", 4.0, "a calm choir hum swelling over a crackling campfire catching light, peaceful"),
    "camp_end": ("bell", 3.0, "two soft bell notes and a closing choir sigh, a camp breaking, wistful"),
    "horse_bond": ("foley", 1.8, "a horse nuzzling and a soft snort, then one gentle bell"),
    "horse_nicker": ("voice", 0.7, "a horse nicker, a soft low whinny"),
    "landmark_hum": ("magic", 4.0, "a low sustained stone hum with distant choir, an ancient monument"),
    # the living night
    "eclipse_warn": ("boss", 7.0, "a rising dread drone with two beating low tones, an omen, the sky darkening"),
    "eclipse_total": ("boss", 8.0, "a vast low choir and a single huge toll, a total eclipse, a cold hush"),
    "eclipse_return": ("bell", 5.0, "three bells ringing the light back, a rising peal and an airy exhale"),
    "moth_flutter": ("foley", 0.5, "soft moth wings fluttering fast, tiny dry flutter"),
    "fog_breath": ("ambient_loop", 3.2, "a slow cold breath of fog rolling over wet ground, low airy exhale"),
    # blows and casts
    "hurt_body": ("impact", 0.5, "a blunt hit to the body, a dull thud with a grunt of breath, armour creak"),
    "parry_ring": ("impact", 0.7, "a sword strike deflected by a blade, a bright steel ring with a metallic spark"),
    "block_thud": ("impact", 0.5, "a blow absorbed by a heavy wooden shield, a deep thud"),
    "crit_shimmer": ("magic", 0.7, "a sharp critical hit, a metallic crack with a quick bright shimmer"),
    "school_ember": ("magic", 0.8, "a burst of fire magic, a sharp flame whoosh and crackling embers"),
    "school_umbral": ("magic", 0.8, "dark shadow magic, a hollow whispering rush and a low pulse"),
    "school_light": ("magic", 0.8, "holy light magic, a bright rising chime swell and airy shimmer"),
    "kill_flourish": ("impact", 0.6, "a killing blow, a final slash and a short heavy thud with a low ring"),
    "tell_windup": ("foley", 0.6, "a fast rising whoosh of a weapon winding up, a warning swish"),
    "tell_heavy": ("impact", 0.9, "a heavy slow wind-up, a huge weapon dragging and a low growling rise"),
    "tell_break": ("impact", 0.8, "a guard breaking, wood and metal splintering with a hard crack"),
    "gloom_heart": ("impact", 1.2, "a slow deep heartbeat thud under dark pressure, a low pulse"),
    # nature spots
    "bird_a": ("spot", 1.0, "a small night bird call, two soft whistled notes, far away"),
    "bird_b": ("spot", 1.0, "a small night bird chirping a short trill"),
    "bird_c": ("spot", 1.0, "a lone bird calling a rising whistle at night"),
    "owl_far": ("spot", 2.0, "a distant owl hooting twice at night, forest air"),
    "shutter_creak": ("spot", 1.5, "a wooden shutter creaking in the wind, distant, old hinges"),
    "chime_far": ("spot", 3.0, "distant wind chimes of bone and metal, faint, eerie"),
    "rockfall_far": ("spot", 3.0, "a few rocks tumbling down a distant slope, small rockfall"),
    "bone_settle": ("spot", 1.2, "dry bones shifting and clicking in a pile, a settling rattle"),
    "stone_tick": ("spot", 0.6, "a small stone ticking and cracking in cold air"),
    "wind_gust": ("spot", 3.0, "a gust of cold wind through ruins, a hollow whistle"),
    # the body
    "hurt_light": ("impact", 0.4, "a light hit, a short sharp slap of leather and a grunt"),
    "hurt_heavy": ("impact", 0.7, "a heavy hit, a crunching blow and a deep exhale"),
    "dodge_cloth": ("foley", 0.35, "a quick cloth swish of a cloak, a roll, a soft rustle"),
    "land_soft": ("foley", 0.35, "a soft landing on dirt, boots and a cloak settling"),
    "parry_spark": ("impact", 0.4, "a quick steel clash with a spark, a short bright scrape"),
    "whistle": ("spot", 0.8, "a person whistling two short notes to call a horse"),
    "gear_clink": ("foley", 0.4, "buckles and small metal gear clinking together"),
    "grab_clink": ("foley", 0.35, "a grappling hook catching with a short iron clink"),
    "vault_whoosh": ("foley", 0.4, "a fast whoosh of a body vaulting over a wall, cloth and air"),
    "mantle_grunt": ("voice", 0.5, "a short effort grunt of a person hauling themselves up a ledge"),
    "wade_splash": ("foley", 0.7, "wading through shallow water, boots splashing"),
    "respawn_breath": ("magic", 1.5, "a sharp gasp of breath coming back to life, a faint echo"),
    "seal_break": ("impact", 1.2, "an ancient stone seal cracking and breaking, a magic burst"),
    "seal_tick": ("foley", 0.3, "a stone seal ticking, a small hard click of rock"),
    "fire_whoosh": ("magic", 0.9, "a sudden whoosh of a fire flaring up, flames igniting"),
    "toll_grains": ("bell", 2.0, "a bell tolling with sand grains hissing, a ledger sound, eerie"),
    "status_buff": ("magic", 0.7, "a warm rising chime and a soft breath, a blessing applied"),
    "status_debuff": ("magic", 0.7, "a dark falling tone and a rasp, a curse applied"),
    "night_turn": ("bell", 3.0, "one great bell tolling across a dark land, the night turning"),
    "event_warn": ("bell", 2.0, "an urgent warning horn blast and a bell, danger approaching"),
    # the horse race
    "race_bell": ("bell", 1.5, "a starting bell ringing sharply, a bright bronze ring"),
    "race_tick": ("ui", 0.2, "a wooden tick, a countdown beat"),
    "race_go": ("boss", 1.5, "a starting horn blast and a rush of hooves, go"),
    "race_gate": ("foley", 0.8, "a wooden gate flung open, a crack of timber"),
    "race_false": ("foley", 0.7, "a short sharp wooden clack and a buzz, a false start"),
    "race_finish": ("bell", 2.0, "a finish bell and a cheer swell, a crowd at the line"),
    "race_first": ("stinger", 3.0, "a bright triumphant horn and cheering crowd, a victory"),
    "race_place": ("bell", 1.5, "a bell and polite applause, second place"),
    "race_cup": ("stinger", 4.0, "a long fanfare of horns and a roaring crowd, a cup won"),
    "crowd_murmur": ("ambient_loop", 8.0, "a distant crowd murmuring at a night fair, low voices, no words"),
    "crowd_cheer": ("spot", 3.0, "a crowd cheering at a horse race, shouts and applause, no words"),
    "crowd_groan": ("spot", 2.0, "a crowd groaning in disappointment, low murmur"),
    # the ledger, vows, quests
    "ledger_post": ("foley", 0.8, "a quill scratching on thick paper and a small wooden stamp"),
    "ledger_pay": ("ui_deep", 1.0, "coins counted into a leather pouch and a soft bell"),
    "ledger_rank": ("bell", 1.5, "a rising three-note bell figure, a rank gained"),
    "charcoal": ("foley", 0.8, "charcoal scratching a line on rough paper"),
    "landmark_inked": ("foley", 1.0, "a pen inking a mark on a map, a scratch and a soft stamp"),
    "gear_gap": ("foley", 0.5, "a hollow metal clunk, a gear gap, a loose latch"),
    "vow_sworn": ("bell", 2.5, "a solemn oath, a low bell toll and a deep choir breath, a vow sworn"),
    "quest_step": ("ui", 0.8, "a soft two-note wooden chime, a quest step noted"),
    # stingers (also composed in tools/music; these are the synth/AI fallbacks)
    "stinger_victory": ("stinger", 3.2, "a warm low horn swell and a bronze bell, a small hard-won victory"),
    "stinger_credits": ("stinger", 6.0, "a slow bell and a long hall choir fade, an ending"),
    "stinger_defeat": ("stinger", 3.0, "a falling low drone, a dull toll and a choir dying away, defeat"),
    "stinger_act": ("stinger", 5.0, "a great bell peal rising, a new act of the story begins, vast hall"),
}
# the five bosses: intro (a roar and a toll), phase (the change), death (the fall and the silence)
BOSSES = {
    "thornwarden": "a colossal tangled thorn-armoured guardian of living briar and iron, wood and bramble groaning",
    "bone_abbot": "a towering skeletal abbot, bone and old bronze bells, a chanting crypt choir",
    "ascended_warden": "a fallen warden risen into a column of cold light, gold and iron, a rising wrong choir",
    "r37_anchoress": "a vast hanging anchoress bound in chains and bells, iron links and a tolling bell",
    "r37_hierarch": "a colossal hollow hierarch of stone and organ pipes, a deep organ drone and a drowned choir",
}
for _bid, _desc in BOSSES.items():
    CUES["boss_%s_intro" % _bid] = ("boss", 5.0, "%s, a huge roar and a bell toll as it wakes, vast hall reverb" % _desc)
    CUES["boss_%s_phase" % _bid] = ("boss", 3.0, "%s, an enraged change of phase, a roar and a shattering crack" % _desc)
    CUES["boss_%s_death" % _bid] = ("boss", 6.0, "%s, its death, a long collapse, a final toll and a fading choir" % _desc)

# ---------------------------------------------------------------------------------------------------------------------------------
# creature voices (core/vfx/enemy_bank.gd: SETS): family -> description; ACTS -> what the creature does
FAMILIES = {
    "hollow": "a hollowed human husk, dry rasping throat, whispery",
    "gaunt": "a starved gaunt wraith, long thin wail, brittle breath",
    "husk": "a shambling plant-choked husk, wet rattling groan, creaking wood",
    "bulwark": "a huge armoured brute, deep chest growl, heavy plate rattle",
    "gurgle": "a drowned swamp creature, gurgling bubbling throat, wet",
    "leaper": "a lean predatory leaping beast, hissing, quick snarls",
    "chanter": "a robed cultist chanter, low droning hum, ritual murmur",
    "tollman": "a bell-bearing guardian, hollow metal clang voice, slow groan",
    "quiller": "a spined quill beast, dry rattling quills, clicking hiss",
    "ossuant": "a walking skeleton of loose bones, clacking jaw, dry bone rattle",
    "crawler": "a many-legged crawling horror, chitin clicking, skittering",
    "burrower": "a burrowing worm beast, grinding earth, low rumbling hiss",
    "shade": "a wailing shade, whispering reverse-echo voice, cold air",
    "cinder": "an ember-burning spirit, crackling fire voice, hot rasp",
    "thorn": "the Thornwarden, a colossal tangle of briar, deep wooden groan and roar",
    "abbot": "the Bone Abbot, a vast skeletal voice, deep chant and bronze rattle",
    "warden": "the Ascended Warden, a booming metallic voice, a rising wrong choir",
    "brood": "a brood mother, a huge insectoid shriek, wet clicking",
    "reliquary": "a walking reliquary, resonant bronze hum, metal scrape",
    "anchoress": "the Anchoress, chains dragging and a tolling wail",
    "hierarch": "the Hierarch, a colossal organ-pipe voice, deep drone and drowned choir",
}
ACTS = {
    "idle": "idle ambient breathing and low murmur, a quiet loop of life",
    "alert": "noticing an intruder, a startled rising growl",
    "windup": "winding up to attack, a building threatening growl",
    "attack": "attacking, a sharp aggressive burst and a strike",
    "hurt": "hurt by a blow, a short pained cry",
    "stagger": "staggering and reeling, a stunned groan",
    "die": "dying, a long fading death cry and a collapse",
    "flee": "fleeing in fear, a quick panicked cry fading away",
    "phase": "enraged boss phase change, a huge roaring surge",
}
BOSS_FAMILIES = ["thorn", "abbot", "warden", "brood", "reliquary", "anchoress", "hierarch"]

# footsteps (enemy/step): body type x surface
BODIES = {"bare": "bare feet", "bony": "bony feet clicking", "chitin": "chitinous insect legs", "heavy": "heavy armoured boots", "shuffling": "dragging shuffling feet", "skittering": "fast skittering claws"}
SURFACES = {"grass": "on damp grass", "stone": "on stone flags", "water": "splashing in shallow water", "wood": "on wooden planks"}

# kit hits and material one-shots (art/audio/kit, player, life): name -> (kind, seconds, prompt)
KIT = {
    "bell": ("bell", 3.0, "a single deep bronze bell strike, long ring"),
    "block": ("impact", 0.5, "a sword blocked by a shield, a wooden thud and a metal scrape"),
    "bone": ("impact", 0.5, "a bone cracking and snapping, a dry crack"),
    "burrow": ("foley", 1.2, "earth and gravel grinding as something bursts out of the ground"),
    "chant": ("magic", 2.5, "a short low ritual chant phrase from a robed choir, no words"),
    "flesh": ("impact", 0.5, "a wet fleshy blow, a squelching thud"),
    "hit_bone": ("impact", 0.4, "a weapon hitting bone, a dry hard crack"),
    "hit_bone_heavy": ("impact", 0.6, "a heavy weapon smashing bone, a crunch"),
    "hit_chitin": ("impact", 0.4, "a weapon hitting chitin armour, a hard crackling snap"),
    "hit_chitin_heavy": ("impact", 0.6, "a heavy weapon cracking a chitin shell, a loud crunch"),
    "hit_ether": ("impact", 0.5, "a weapon hitting a ghost, a hollow airy thump with a whisper"),
    "hit_ether_heavy": ("impact", 0.7, "a heavy weapon striking a ghost, a deep hollow boom"),
    "hit_flesh": ("impact", 0.4, "a weapon hitting flesh, a wet thud"),
    "hit_flesh_heavy": ("impact", 0.6, "a heavy weapon hitting flesh, a deep wet crunch"),
    "hit_stone": ("impact", 0.4, "a weapon striking stone, a sharp chip and clang"),
    "hit_stone_heavy": ("impact", 0.7, "a heavy weapon smashing stone, a deep crack and rumble"),
    "hit_wood": ("impact", 0.4, "a weapon hitting wood, a dull crack"),
    "hit_wood_heavy": ("impact", 0.7, "a heavy weapon splintering wood, a loud crack"),
    "stagger": ("impact", 0.8, "a creature reeling from a blow, a heavy stumbling shuffle"),
    "thwack": ("impact", 0.3, "a quick staff thwack against a body"),
    "spit": ("foley", 0.5, "a creature spitting a wet projectile, a hiss and splat"),
    "spike": ("foley", 0.6, "a spike erupting from the ground, a sharp stab and a crack"),
    "roar": ("voice", 1.8, "a huge beast roar, deep and ragged"),
    "snort": ("voice", 0.6, "a heavy animal snort, nostrils flaring"),
    "squeak": ("voice", 0.3, "a tiny animal squeak"),
    "flap": ("foley", 0.8, "large wings flapping heavily, leathery"),
    "plop": ("spot", 0.4, "a single drop plop into a still pond"),
    "hurt": ("impact", 0.5, "a person hurt, a short pained grunt"),
    "dodge": ("foley", 0.4, "a fast dodge roll, cloth and a quick scrape"),
    "parry": ("impact", 0.5, "a parry, steel on steel ring"),
    "owl": ("spot", 2.0, "a tawny owl hooting at night, forest"),
    "owl2": ("spot", 2.0, "a barn owl screech at night, far away"),
    "crow": ("spot", 1.5, "a single crow cawing on a cold evening"),
    "heron": ("spot", 1.8, "a heron's rough croak over a marsh"),
    "frogs": ("ambient_loop", 12.0, "marsh frogs croaking at night, a chorus, no insects"),
    "crickets": ("ambient_loop", 12.0, "crickets chirping in a night meadow, steady, no other sounds"),
    "rain": ("ambient_loop", 20.0, "steady rain on leaves and wet ground, soft, no thunder"),
    "thunder": ("spot", 6.0, "distant rolling thunder, long low rumble"),
    "wind": ("ambient_loop", 20.0, "steady cold wind over open moorland, no words, no tones"),
}

# ambience: beds (loops) the Ambience node mixes, and the spot sounds it scatters (core/world/ambience.gd BEDS / SPOTS)
BEDS = {
    "night": "a deep night in an empty countryside, faint wind, sparse insects, huge quiet, no music",
    "ossuary": "inside a vast crypt of bones, a low cave drone, distant drips, a faint hollow draught, no music",
    "crickets": "crickets and small night insects in a warm meadow, steady",
    "meadow": "a night meadow, tall grass moving, soft breeze, a few insects",
    "leaves": "wind in a dense dark forest canopy, leaves rustling, creaking boughs, no birds",
    "fen": "a marsh at night, still black water, frogs, reeds rustling, distant bubbling",
    "chasm": "a vast chasm, a deep low rumble and wind rising from below, distant stones falling, an abyssal drone",
    "high_wind": "strong cold wind on a high mountain ridge, howling gusts, thin air",
    "hearth": "a warm fireplace crackling in a quiet tavern, wood popping, a soft low murmur",
    "river": "a river flowing over stones at night, steady, clear water",
    "murmur": "a distant village at night, faint muffled voices, no words, dogs far away",
}
SPOTS = {
    "bell_far": "a single distant church bell tolling across a valley at night",
    "vixen": "a vixen's scream at night, far away, in a field",
    "twig": "a twig snapping in a dark forest, close",
    "creak": "an old wooden beam creaking in the wind",
    "nightjar": "a nightjar churring on a heath at night, far away",
    "peewit": "a lapwing peewit call over a moor at night",
    "bellow": "a distant deer bellow in a forest at night",
    "bittern": "a bittern's deep booming call over a marsh",
    "blurp": "a thick blurp of bubbling lava, deep and slow",
    "pebbles": "a few pebbles rolling down rock and settling",
    "howl": "a lone wolf howl far across a mountain at night",
    "drip": "a single water drip in a cave, echoing",
    "bones": "bones shifting and clicking in a dry pile",
    "whisper": "a faint breathy whisper in an empty stone chamber, no words",
    "chime": "cold wind chimes of glass and bone, a few notes, eerie",
}

# reverb zones by place (core/world/ambience.gd ROOMS / PLACES, core/audio/acoustic_zones.gd): impulse responses to generate
# or to chain from the model's tails, and what each place sounds like. The mix uses the engine's own reverb until IRs are baked.
ROOMS = {
    "open": "an open field at night: almost no reverb, a faint far echo off a treeline",
    "wood": "dense forest: short soft diffuse reverb, absorbed highs",
    "tavern": "a small low-roofed timber tavern: short warm reverb",
    "hall": "a roofed stone hall: medium long bright reverb with distinct early reflections",
    "cave": "a rock cave: long dark reverb with slap echoes",
    "crypt": "a narrow stone vault: medium reverb, strong low resonance",
    "ossuary": "a vast crypt: very long dark reverb, bones deadening the highs",
    "rift": "a huge chasm: enormous slow reverb, a late echo of 1 to 2 seconds",
    "heights": "a mountain ridge: no reverb but a single distant echo off far rock",
    "fen": "a marsh: damp, flat, a short dull reverb with reed absorption",
}
