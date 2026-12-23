extends RefCounted
## THE INTENSE WEATHER, ONE TABLE (Luke, 24 Nov: "at least 20 different types of intense weather, with extreme effects and visuals").
## Twenty-three kinds. Each is data: where it lives, how often, how it moves in and out, what it does to the sky, the light, the air, the
## screen, the sound and the play. The director (weather_director.gd) schedules them, the renderer (weather_fx.gd) draws them with SHARED
## systems (one sky shader, four particle pools, one lightning system, one screen overlay, one key light), the play seat (weather_play.gd)
## applies the fair rules. docs/world_aaa/weather.md has the design of each. Static; load by path.
##
## Fields (all optional but name, slot, weight, life):
##   slot      "air" (rain, wind, snow, dust: what falls and blows), "sky" (what the heavens do), "ground" (fog, wisps, tremors): at most one
##             event of each slot at a time, so the night never holds two things fighting for the same channel
##   weight    relative frequency in the scheduler
##   home      region ids (RealmLayout.REGIONS) it lives in; empty = a roaming front that crosses the Realm from a direction. The Far Reaches
##             (realm_reaches.gd) are homes too (30 Nov, WX-8: every home was a core region, so the Lanternwood never had wisps and the
##             Greyfell a fog bank in one night of a hundred): the meres and the Nave keep fog and wisps, the Lanternwood's lamps draw
##             wisps through its fog, the Greyfell, the Bellfall and the Cairns take the cold, the Kings' Barrows the ghost mist, the
##             Long Arches and Fallowmere the dust, the barrow heath and the arches the dry lightning, Fallowmere's fields the locusts
##   r         radius of its body in metres; speed m/s of its travel (roaming) or drift; life = [ease in, hold, ease out] seconds
##   night     [from, to] night-clock window (0..1) it may begin in
##   over      what it asks of the old front machinery (Weather.state: mist, rain, wind): the rain beds, splashes, wet ground, banks follow
##   pre/pn    precipitation profile id (weather_fx.gd PROFILES) and its density 0..1; pre2/pn2 a second
##   sky       cover 0..1 (cloud deck), a / b (underside / lit edge colours), glow (fire sky), aurora, blood, void_k, wall (the storm wall on the
##             horizon while it approaches)
##   light     col, e: the weather key light (one directional light, no shadow) colour and energy at full; and what the kind asks of
##             the LIGHTING (docs/world_aaa/weather_lighting.md, the WxState.light contract; wx_light.gd blends them by weight and eases):
##             key_mul, key_color, cloud_cover, cloud_speed, ambient_mul, ambient_tint, sky_emission, sky_tint, sky_dir, fog_density_add,
##             fog_albedo, fog_emission, fog_aniso, shaft_mul, exposure_bias, fire_mul, lamp_flicker, wet_spec, sparkle (absent = clear night)
##   post      lens (rain on the lens), frost (frost at the screen's edge), tint (rgb + amount), vig (vignette)
##   bolt      rate (strikes a minute at full), col, high (share seeking high ground), dry (no rain), fire (a strike starts a grass fire), scorch
##   shear/gale/wet/ice   the wind shear and gale the foliage reads, the ground's wetness and ice wishes
##   fogd/fogv  depth fog start offset (m, negative = nearer) and volumetric fog density added at full
##   beds      sound beds (weather_synth.gd names; weather_audio.gd plays the recorded bed of the same name when imported) -> level 0..1 at full
##   play      sight, fire (x fire reach), speed, push (m/s along the wind), regen, dim (moon light), pull (a funnel), hit {kind, wound, every}
const KINDS := {
	"thunderstorm": {"name": "Thunderstorm", "slot": "air", "weight": 9.0, "home": [], "r": 280.0, "speed": 6.0, "life": [40.0, 130.0, 40.0],
		"over": {"rain": 0.85, "mist": 0.3, "wind": 0.8}, "pre": "rain", "pn": 0.9,
		"sky": {"cover": 0.95, "a": Color(0.04, 0.05, 0.1), "b": Color(0.34, 0.4, 0.74), "wall": 1.0},
		"light": {"col": Color(0.4, 0.5, 1.0), "e": 0.06, "key_mul": 0.28, "key_color": Color(0.75, 0.82, 1.0), "cloud_cover": 0.95, "cloud_speed": 8.0, "ambient_mul": 1.1, "ambient_tint": Color(0.78, 0.88, 1.2), "fog_density_add": 0.004, "fog_albedo": Color(0.8, 0.85, 0.95), "shaft_mul": 0.6, "fire_mul": 0.85, "lamp_flicker": 1.4, "wet_spec": 1.0, "exposure_bias": 0.25}, "post": {"lens": 0.4, "vig": 0.2},
		"bolt": {"rate": 16.0, "col": Color(0.85, 0.9, 1.4), "high": 0.5},
		"shear": 0.55, "gale": 0.5, "wet": 1.0, "fogd": -30.0, "fogv": 0.003, "beds": {"gale": 0.35, "rumble": 0.5},
		"play": {"sight": 0.8, "fire": 0.75}},
	"torrential_rain": {"name": "Torrential rain", "slot": "air", "weight": 8.0, "home": [], "r": 240.0, "speed": 5.0, "life": [40.0, 110.0, 40.0],
		"over": {"rain": 1.0, "mist": 0.55, "wind": 0.45}, "pre": "downpour", "pn": 1.0, "pre2": "", "pn2": 0.0,
		"sky": {"cover": 1.0, "a": Color(0.035, 0.045, 0.08), "b": Color(0.3, 0.36, 0.56), "wall": 1.0},
		"light": {"col": Color(0.35, 0.5, 0.9), "e": 0.05, "key_mul": 0.25, "cloud_cover": 1.0, "cloud_speed": 5.0, "ambient_mul": 1.7, "ambient_tint": Color(0.82, 0.9, 1.05), "fog_density_add": 0.008, "fog_albedo": Color(0.75, 0.82, 0.95), "shaft_mul": 0.2, "fire_mul": 0.85, "lamp_flicker": 0.8, "wet_spec": 1.0, "exposure_bias": 0.2}, "post": {"lens": 0.85, "vig": 0.15},
		"shear": 0.2, "gale": 0.25, "wet": 1.0, "fogd": -34.0, "fogv": 0.004, "beds": {"rumble": 0.15},
		"play": {"sight": 0.7, "fire": 0.7, "speed": 0.92}},
	"gale": {"name": "Wind shear and gale", "slot": "air", "weight": 8.0, "home": [], "r": 300.0, "speed": 9.0, "life": [30.0, 100.0, 30.0],
		"over": {"wind": 1.0, "mist": 0.05}, "pre": "debris", "pn": 1.0,
		"sky": {"cover": 0.55, "a": Color(0.05, 0.06, 0.1), "b": Color(0.36, 0.42, 0.66), "wall": 0.6},
		"light": {"key_mul": 1.0, "cloud_cover": 0.55, "cloud_speed": 22.0, "ambient_mul": 1.7, "exposure_bias": 0.2, "shaft_mul": 1.3, "fire_mul": 1.35, "lamp_flicker": 2.2},
		"shear": 1.0, "gale": 1.0, "beds": {"gale": 1.0}, "play": {"push": 5.0, "speed": 0.96}},
	"ash_storm": {"name": "Ash storm", "slot": "air", "weight": 6.0, "home": ["rift", "foundry", "orchard"], "r": 150.0, "speed": 0.0, "life": [50.0, 110.0, 40.0],
		"over": {"wind": 0.7, "mist": 0.5}, "pre": "ash", "pn": 1.0, "pre2": "ember_rise", "pn2": 0.3,
		"sky": {"cover": 0.92, "a": Color(0.075, 0.055, 0.045), "b": Color(0.62, 0.36, 0.22), "glow": 0.4, "wall": 1.0},
		"light": {"col": Color(0.85, 0.6, 0.45), "e": 0.3, "key_mul": 0.75, "key_color": Color(0.95, 0.82, 0.74), "cloud_cover": 0.92, "cloud_speed": 6.0, "ambient_mul": 1.4, "ambient_tint": Color(1.04, 0.92, 0.86), "sky_emission": 0.28, "sky_tint": Color(1.0, 0.34, 0.12), "sky_dir": Vector3(0.55, 0.18, 0.35), "fog_density_add": 0.012, "fog_albedo": Color(0.86, 0.78, 0.72), "fog_emission": Color(0.016, 0.008, 0.004), "fire_mul": 1.1, "ember": 0.5}, "post": {"tint": Color(0.36, 0.26, 0.2, 0.14), "vig": 0.3},
		"shear": 0.5, "gale": 0.6, "fogd": -36.0, "fogv": 0.004, "beds": {"ash": 1.0, "gale": 0.3},
		"play": {"sight": 0.55, "push": 2.5}},
	"fire_sky": {"name": "Fire sky", "slot": "sky", "weight": 5.0, "home": ["rift", "foundry"], "r": 240.0, "speed": 0.0, "life": [60.0, 130.0, 50.0],
		"over": {"wind": 0.3}, "pre": "ember_rise", "pn": 0.45,
		"sky": {"cover": 0.8, "a": Color(0.9, 0.16, 0.03), "b": Color(1.0, 0.5, 0.1), "glow": 1.0, "wall": 1.0},
		"light": {"col": Color(1.0, 0.34, 0.1), "e": 0.4, "key_mul": 0.6, "key_color": Color(1.0, 0.55, 0.35), "cloud_cover": 0.8, "cloud_speed": 3.0, "ambient_mul": 1.7, "ambient_tint": Color(1.3, 0.7, 0.5), "sky_emission": 1.0, "sky_tint": Color(1.0, 0.35, 0.1), "sky_dir": Vector3(0.6, 0.12, 0.4), "fog_albedo": Color(1.1, 0.8, 0.65), "fog_emission": Color(0.03, 0.01, 0.003), "fire_mul": 1.25, "exposure_bias": 0.05, "ember": 0.6}, "post": {"tint": Color(1.0, 0.3, 0.1, 0.14), "vig": 0.15},
		"beds": {"fire": 0.7}, "play": {"fire": 1.15}},
	"ember_hail": {"name": "Ember hail", "slot": "air", "weight": 4.0, "home": ["rift", "foundry", "orchard"], "r": 130.0, "speed": 0.0, "life": [40.0, 70.0, 30.0],
		"over": {"wind": 0.5}, "pre": "ember_hail", "pn": 1.0, "pre2": "ash", "pn2": 0.4,
		"sky": {"cover": 0.9, "a": Color(0.5, 0.1, 0.02), "b": Color(1.0, 0.45, 0.1), "glow": 0.7, "wall": 1.0},
		"light": {"col": Color(1.0, 0.4, 0.12), "e": 0.16, "key_mul": 0.3, "cloud_cover": 0.9, "cloud_speed": 5.0, "ambient_mul": 0.9, "ambient_tint": Color(1.15, 0.8, 0.65), "sky_emission": 0.5, "sky_tint": Color(1.0, 0.4, 0.1), "sky_dir": Vector3(0.0, 1.0, 0.0), "fire_mul": 1.1, "lamp_flicker": 1.4, "ember": 1.0}, "post": {"tint": Color(1.0, 0.35, 0.1, 0.12), "vig": 0.2},
		"shear": 0.3, "beds": {"fire": 0.6, "hail": 0.5},
		"play": {"sight": 0.8, "cover": 1.0, "hit": {"kind": "ember", "wound": 3.0, "every": 4.8}}},
	"blizzard": {"name": "Blizzard", "slot": "air", "weight": 6.0, "home": ["crags", "anchorholds", "plinth", "quarry", "summit", "greyfell", "bellfall", "cairns"], "r": 170.0, "speed": 0.0, "life": [45.0, 110.0, 40.0],
		"over": {"wind": 1.0, "mist": 0.6}, "pre": "snow", "pn": 1.0,
		"sky": {"cover": 1.0, "a": Color(0.1, 0.13, 0.19), "b": Color(0.55, 0.65, 0.82), "wall": 1.0},
		"light": {"col": Color(0.6, 0.75, 1.0), "e": 0.12, "key_mul": 0.35, "key_color": Color(0.9, 0.95, 1.05), "cloud_cover": 1.0, "cloud_speed": 12.0, "ambient_mul": 1.6, "ambient_tint": Color(0.92, 0.96, 1.05), "fog_density_add": 0.02, "fog_albedo": Color(1.0, 1.0, 1.05), "fog_emission": Color(0.02, 0.022, 0.028), "shaft_mul": 0.15, "fire_mul": 0.8, "lamp_flicker": 1.5, "sparkle": 0.6, "exposure_bias": 0.35}, "post": {"frost": 0.85, "tint": Color(0.7, 0.8, 1.0, 0.18), "vig": 0.3},
		"shear": 0.8, "gale": 0.9, "ice": 1.0, "fogd": -44.0, "fogv": 0.006, "beds": {"blizzard": 1.0, "gale": 0.4},
		"play": {"sight": 0.45, "speed": 0.86, "push": 3.0, "fire": 0.85}},
	"freezing_sleet": {"name": "Freezing sleet and frost", "slot": "air", "weight": 6.0, "home": ["crags", "moor", "anchorholds", "plinth", "summit", "sorrow", "greyfell", "bellfall", "cairns"], "r": 190.0, "speed": 0.0, "life": [40.0, 100.0, 40.0],
		"over": {"rain": 0.8, "mist": 0.35, "wind": 0.5}, "pre": "sleet", "pn": 0.85,
		"sky": {"cover": 0.9, "a": Color(0.06, 0.09, 0.14), "b": Color(0.45, 0.6, 0.78), "wall": 1.0},
		"light": {"col": Color(0.5, 0.7, 1.0), "e": 0.08, "key_mul": 0.4, "key_color": Color(0.8, 0.9, 1.1), "cloud_cover": 0.85, "cloud_speed": 6.0, "ambient_mul": 0.95, "ambient_tint": Color(0.82, 0.92, 1.12), "fire_mul": 0.85, "wet_spec": 0.8, "sparkle": 1.0}, "post": {"frost": 0.55, "lens": 0.3, "vig": 0.2},
		"shear": 0.3, "wet": 0.7, "ice": 1.0, "fogd": -26.0, "fogv": 0.002, "beds": {"hail": 0.3, "gale": 0.25},
		"play": {"speed": 0.93, "fire": 0.85, "sight": 0.8}},
	"hailstorm": {"name": "Hailstorm", "slot": "air", "weight": 6.0, "home": [], "r": 200.0, "speed": 7.0, "life": [30.0, 80.0, 30.0],
		"over": {"rain": 0.6, "wind": 0.7, "mist": 0.15}, "pre": "hail", "pn": 0.7, "pre2": "downpour", "pn2": 0.4,
		"sky": {"cover": 0.95, "a": Color(0.05, 0.1, 0.09), "b": Color(0.42, 0.62, 0.56), "wall": 1.0},
		"light": {"col": Color(0.55, 0.9, 0.8), "e": 0.07, "key_mul": 0.12, "cloud_cover": 0.95, "cloud_speed": 9.0, "ambient_mul": 0.85, "ambient_tint": Color(0.85, 1.0, 1.0), "lamp_flicker": 1.3, "wet_spec": 0.6, "sparkle": 0.6}, "post": {"lens": 0.35, "vig": 0.2},
		"bolt": {"rate": 4.0, "col": Color(0.8, 1.2, 1.1), "high": 0.3},
		"shear": 0.45, "wet": 0.6, "ice": 0.3, "fogd": -20.0, "beds": {"hail": 1.0, "rumble": 0.3},
		"play": {"sight": 0.8, "fire": 0.85, "cover": 1.0, "hit": {"kind": "hail", "wound": 2.0, "every": 3.0}}},
	"fog_bank": {"name": "Rolling fog bank", "slot": "ground", "weight": 10.0, "home": ["fen", "mere", "downs", "stillwater", "sorrow", "necropolis", "thornwood", "holds", "road", "reedmere", "nave", "lanternwood"], "r": 170.0, "speed": 0.0, "life": [60.0, 140.0, 50.0],
		"over": {"mist": 1.0, "wind": 0.05}, "pre": "", "pn": 0.0,
		"sky": {"cover": 0.45, "a": Color(0.1, 0.12, 0.18), "b": Color(0.4, 0.46, 0.6), "wall": 1.0},
		"light": {"col": Color(0.5, 0.6, 0.85), "e": 0.16, "key_mul": 0.7, "cloud_cover": 0.45, "cloud_speed": 1.0, "ambient_mul": 1.1, "fog_density_add": 0.02, "fog_albedo": Color(0.95, 0.98, 1.05), "fog_aniso": 0.1, "shaft_mul": 1.8, "wet_spec": 0.4, "exposure_bias": 0.1}, "post": {"tint": Color(0.6, 0.7, 0.85, 0.1), "vig": 0.18},
		"wet": 0.4, "fogd": -52.0, "fogv": 0.009, "beds": {"ghost": 0.12}, "play": {"sight": 0.33}},
	"dust_storm": {"name": "Dust storm", "slot": "air", "weight": 5.0, "home": ["saltpans", "downs", "saltmarket", "road", "arches", "fallow"], "r": 200.0, "speed": 0.0, "life": [40.0, 100.0, 40.0],
		"over": {"wind": 0.9}, "pre": "dust", "pn": 1.0, "pre2": "debris", "pn2": 0.5,
		"sky": {"cover": 0.75, "a": Color(0.2, 0.15, 0.1), "b": Color(0.7, 0.55, 0.3), "wall": 1.0},
		"light": {"col": Color(0.9, 0.7, 0.4), "e": 0.18, "key_mul": 0.5, "key_color": Color(1.0, 0.62, 0.35), "cloud_cover": 0.75, "cloud_speed": 14.0, "ambient_mul": 1.4, "ambient_tint": Color(1.15, 0.88, 0.6), "fog_density_add": 0.015, "fog_albedo": Color(1.05, 0.78, 0.5), "fog_emission": Color(0.02, 0.012, 0.005), "shaft_mul": 0.5, "fire_mul": 1.1, "lamp_flicker": 1.6}, "post": {"tint": Color(0.6, 0.45, 0.25, 0.2), "vig": 0.3},
		"shear": 0.85, "gale": 0.75, "fogd": -38.0, "fogv": 0.003, "beds": {"dust": 1.0, "gale": 0.5},
		"play": {"sight": 0.5, "push": 3.5, "speed": 0.94}},
	"blood_moon": {"name": "Blood moon", "slot": "sky", "weight": 3.0, "home": [], "global": true, "r": 0.0, "speed": 0.0, "life": [60.0, 190.0, 60.0], "night": [0.18, 0.8],
		"over": {"wind": 0.15}, "pre": "", "pn": 0.0,
		"sky": {"cover": 0.15, "a": Color(0.4, 0.02, 0.03), "b": Color(1.0, 0.1, 0.1), "blood": 1.0},
		"light": {"col": Color(1.0, 0.1, 0.08), "e": 0.2, "key_mul": 1.6, "key_color": Color(1.0, 0.18, 0.12), "cloud_cover": 0.1, "ambient_mul": 0.9, "ambient_tint": Color(1.2, 0.55, 0.55), "sky_emission": 0.2, "sky_tint": Color(0.8, 0.05, 0.05), "sky_dir": Vector3(0.0, 1.0, 0.0), "shaft_mul": 1.4}, "post": {"tint": Color(0.85, 0.04, 0.04, 0.17), "vig": 0.28},
		"beds": {"blood": 1.0, "blood_beat": 0.8}, "play": {"sight": 1.4, "dim": 0.9, "regen": 0.9}},
	"aurora_storm": {"name": "Aurora storm", "slot": "sky", "weight": 4.0, "home": [], "global": true, "r": 0.0, "speed": 0.0, "life": [50.0, 170.0, 50.0], "night": [0.1, 0.9],
		"over": {"wind": 0.1}, "pre": "", "pn": 0.0,
		"sky": {"cover": 0.0, "a": Color(0.1, 0.9, 0.6), "b": Color(0.6, 0.25, 1.0), "aurora": 1.0},
		"light": {"col": Color(0.3, 1.0, 0.65), "e": 0.1, "key_mul": 1.0, "cloud_cover": 0.0, "ambient_mul": 1.25, "ambient_tint": Color(0.8, 1.25, 1.0), "sky_emission": 0.6, "sky_tint": Color(0.2, 1.0, 0.6), "sky_dir": Vector3(0.0, 1.0, 0.0), "sparkle": 0.3}, "post": {"vig": 0.05},
		"beds": {"aurora": 1.0}, "play": {"regen": 1.35, "sight": 1.0}},
	"void_storm": {"name": "Void storm", "slot": "sky", "weight": 3.0, "home": ["summit", "rift", "henge"], "r": 230.0, "speed": 0.0, "life": [50.0, 110.0, 50.0],
		"over": {"wind": 0.5}, "pre": "void_ash", "pn": 0.8, "pre2": "void_spark", "pn2": 0.35,
		"sky": {"cover": 0.85, "a": Color(0.1, 0.02, 0.2), "b": Color(0.6, 0.2, 1.0), "void_k": 1.0, "wall": 1.0},
		"light": {"col": Color(0.55, 0.22, 1.0), "e": 0.18, "key_mul": 0.95, "key_color": Color(0.65, 0.35, 1.2), "cloud_cover": 0.85, "cloud_speed": 4.0, "ambient_mul": 1.15, "ambient_tint": Color(0.85, 0.6, 1.25), "sky_emission": 0.8, "sky_tint": Color(0.6, 0.2, 1.0), "sky_dir": Vector3(0.0, 1.0, 0.0), "fog_emission": Color(0.025, 0.008, 0.05), "exposure_bias": 0.05}, "post": {"tint": Color(0.45, 0.1, 0.8, 0.18), "vig": 0.35},
		"bolt": {"rate": 9.0, "col": Color(0.8, 0.4, 1.6), "high": 0.2},
		"shear": 0.35, "beds": {"void": 1.0}, "play": {"sight": 0.8, "fire": 0.85, "speed": 1.04}},
	"starfall": {"name": "Starfall", "slot": "sky", "weight": 5.0, "home": [], "global": true, "r": 0.0, "speed": 0.0, "life": [40.0, 100.0, 30.0], "night": [0.22, 0.9],
		"over": {}, "pre": "", "pn": 0.0,
		"sky": {"cover": 0.0, "a": Color(0.5, 0.7, 1.0), "b": Color(1.0, 0.9, 0.7)},
		"light": {"col": Color(0.7, 0.8, 1.0), "e": 0.05, "key_mul": 1.0, "cloud_cover": 0.0, "sparkle": 0.2}, "streaks": 96.0,
		"beds": {"aurora": 0.3}, "play": {"sight": 1.0}},
	"ghost_mist": {"name": "Bone-grey ghost mist", "slot": "ground", "weight": 5.0, "home": ["ossuary", "necropolis", "barrows", "chapel", "kingsbarrows"], "r": 130.0, "speed": 0.0, "life": [50.0, 120.0, 50.0],
		"over": {"mist": 1.0}, "pre": "", "pn": 0.0,
		"sky": {"cover": 0.4, "a": Color(0.06, 0.065, 0.12), "b": Color(0.6, 0.64, 0.95), "wall": 0.7},
		"light": {"col": Color(0.6, 0.66, 1.0), "e": 0.16, "key_mul": 0.6, "key_color": Color(0.82, 0.88, 1.1), "ambient_mul": 1.05, "ambient_tint": Color(0.9, 0.92, 1.1), "fog_density_add": 0.015, "fog_albedo": Color(0.95, 1.0, 1.0), "fog_emission": Color(0.006, 0.0065, 0.013), "fire_mul": 0.8, "lamp_flicker": 1.4, "shaft_mul": 1.3, "exposure_bias": 0.0}, "post": {"tint": Color(0.62, 0.64, 0.95, 0.1), "vig": 0.3},
		"fogd": -46.0, "fogv": 0.007, "beds": {"ghost": 1.0}, "play": {"sight": 0.5}},
	"wisp_swarm": {"name": "Will-o'-wisp swarm", "slot": "ground", "weight": 5.0, "home": ["fen", "mere", "barrows", "stillwater", "reedmere", "nave", "lanternwood"], "r": 140.0, "speed": 0.0, "life": [50.0, 120.0, 50.0],
		"over": {"mist": 0.45}, "pre": "", "pn": 0.0,
		"sky": {"cover": 0.2, "a": Color(0.05, 0.15, 0.1), "b": Color(0.3, 1.0, 0.5), "wall": 0.5},
		"light": {"col": Color(0.3, 1.0, 0.5), "e": 0.12, "key_mul": 0.8, "ambient_mul": 0.95, "ambient_tint": Color(0.9, 1.05, 1.0), "fog_density_add": 0.006, "fog_emission": Color(0.004, 0.01, 0.008), "shaft_mul": 1.1}, "post": {"vig": 0.12},
		"fogd": -18.0, "fogv": 0.002, "beds": {"wisps": 1.0}, "play": {"sight": 0.9}},
	"tornado": {"name": "Tornado", "slot": "air", "weight": 3.0, "home": ["stillwater", "moor", "saltpans", "downs"], "r": 150.0, "speed": 3.0, "life": [50.0, 100.0, 40.0], "funnel": true,
		"over": {"wind": 1.0, "rain": 0.3, "mist": 0.2}, "pre": "debris", "pn": 1.0,
		"sky": {"cover": 0.95, "a": Color(0.035, 0.045, 0.08), "b": Color(0.26, 0.32, 0.56), "wall": 1.0},
		"light": {"col": Color(0.42, 0.52, 0.9), "e": 0.1, "key_mul": 0.3, "key_color": Color(0.72, 0.82, 1.08), "cloud_cover": 1.0, "cloud_speed": 14.0, "ambient_mul": 1.2, "ambient_tint": Color(0.8, 0.9, 1.12), "fog_density_add": 0.004, "fog_albedo": Color(0.7, 0.76, 0.95), "shaft_mul": 0.4, "fire_mul": 1.2, "lamp_flicker": 2.0, "wet_spec": 0.6, "exposure_bias": 0.15}, "post": {"vig": 0.25},
		"bolt": {"rate": 6.0, "col": Color(0.85, 0.9, 1.4), "high": 0.3},
		"shear": 1.0, "gale": 1.0, "wet": 0.6, "beds": {"tornado": 1.0, "gale": 0.5},
		"play": {"sight": 0.6, "pull": 5.0, "fire": 0.8}},
	"dry_lightning": {"name": "Dry lightning", "slot": "air", "weight": 6.0, "home": ["moor", "downs", "road", "holds", "saltmarket", "kingsbarrows", "arches"], "r": 260.0, "speed": 0.0, "life": [40.0, 120.0, 40.0],
		"over": {"wind": 0.6}, "pre": "", "pn": 0.0,
		"sky": {"cover": 0.85, "a": Color(0.045, 0.045, 0.085), "b": Color(0.42, 0.44, 0.72), "wall": 1.0},
		"light": {"col": Color(0.62, 0.66, 1.0), "e": 0.07, "key_mul": 0.85, "cloud_cover": 0.5, "cloud_speed": 4.0, "ambient_mul": 0.95, "ambient_tint": Color(0.88, 0.93, 1.1), "fire_mul": 1.15, "lamp_flicker": 1.3}, "post": {"vig": 0.2},
		"bolt": {"rate": 12.0, "col": Color(1.4, 1.1, 0.8), "high": 0.45, "dry": true, "fire": true},
		"shear": 0.5, "gale": 0.4, "beds": {"rumble": 0.6, "gale": 0.3}, "play": {"sight": 0.9}},
	"eclipse_storm": {"name": "Eclipse storm", "slot": "sky", "weight": 2.0, "home": [], "global": true, "r": 0.0, "speed": 0.0, "life": [50.0, 120.0, 50.0], "night": [0.3, 0.8],
		"over": {"wind": 0.7, "rain": 0.3, "mist": 0.2}, "pre": "", "pn": 0.0,
		"sky": {"cover": 0.8, "a": Color(0.02, 0.01, 0.03), "b": Color(0.9, 0.4, 0.18), "blood": 0.5, "void_k": 0.5, "wall": 1.0},
		"light": {"col": Color(1.0, 0.45, 0.2), "e": 0.1, "key_mul": 0.34, "key_color": Color(1.0, 0.5, 0.2), "cloud_cover": 0.8, "cloud_speed": 6.0, "ambient_mul": 1.7, "ambient_tint": Color(0.78, 0.7, 1.2), "sky_emission": 0.45, "sky_tint": Color(0.9, 0.42, 0.24), "sky_dir": Vector3(0.0, 0.6, 0.0), "fog_albedo": Color(0.45, 0.4, 0.55), "fog_emission": Color(0.012, 0.006, 0.014), "fire_mul": 1.15, "exposure_bias": 0.05}, "post": {"tint": Color(0.12, 0.04, 0.18, 0.1), "vig": 0.32},
		"bolt": {"rate": 12.0, "col": Color(1.2, 0.8, 1.5), "high": 0.4},
		"shear": 0.6, "gale": 0.5, "wet": 0.4, "beds": {"rumble": 0.8, "void": 0.4},
		"play": {"sight": 0.7, "dim": 0.55, "fire": 1.1}},
	"tremors": {"name": "Volcanic tremors", "slot": "ground", "weight": 4.0, "home": ["rift", "foundry", "quarry", "well"], "r": 140.0, "speed": 0.0, "life": [30.0, 70.0, 30.0],
		"over": {}, "pre": "rock_dust", "pn": 0.6, "pre2": "", "pn2": 0.0,
		"sky": {"cover": 0.4, "a": Color(0.15, 0.08, 0.05), "b": Color(0.6, 0.3, 0.15), "glow": 0.3, "wall": 0.6},
		"light": {"col": Color(1.0, 0.45, 0.18), "e": 0.2, "key_mul": 0.9, "ambient_mul": 0.95, "fog_density_add": 0.004, "fog_albedo": Color(1.0, 0.88, 0.75), "fire_mul": 1.1, "lamp_flicker": 1.8}, "post": {"vig": 0.2},
		"beds": {"quake": 1.0, "fire": 0.3}, "play": {"sight": 0.8, "cover": 0.7, "hit": {"kind": "rock", "wound": 7.0, "every": 5.5}}},
	"locust_swarm": {"name": "Locust swarm", "slot": "ground", "weight": 4.0, "home": ["orchard", "downs", "road", "saltmarket", "fallow"], "r": 120.0, "speed": 0.0, "life": [40.0, 90.0, 40.0],
		"over": {"wind": 0.2}, "pre": "locust", "pn": 1.0,
		"sky": {"cover": 0.3, "a": Color(0.1, 0.09, 0.04), "b": Color(0.5, 0.45, 0.2), "wall": 0.7},
		"light": {"col": Color(0.9, 0.8, 0.4), "e": 0.14, "key_mul": 0.8, "cloud_cover": 0.9, "cloud_speed": 16.0, "ambient_mul": 1.7, "ambient_tint": Color(1.0, 0.95, 0.75), "exposure_bias": 0.2}, "post": {"vig": 0.2},
		"beds": {"locust": 1.0}, "play": {"sight": 0.7, "fire": 0.9, "regen": 0.85}},
	"monsoon": {"name": "Monsoon", "slot": "air", "weight": 6.0, "home": [], "r": 300.0, "speed": 4.0, "life": [110.0, 80.0, 60.0], "ramp": true,
		"over": {"rain": 1.0, "mist": 0.7, "wind": 0.6}, "pre": "downpour", "pn": 1.0, "pre2": "", "pn2": 0.0,
		"sky": {"cover": 1.0, "a": Color(0.03, 0.045, 0.07), "b": Color(0.18, 0.28, 0.36), "wall": 1.0},
		"light": {"col": Color(0.3, 0.5, 0.8), "e": 0.05, "key_mul": 0.3, "key_color": Color(0.75, 0.85, 1.1), "cloud_cover": 1.0, "cloud_speed": 5.0, "ambient_mul": 1.8, "ambient_tint": Color(0.8, 0.9, 1.1), "fog_density_add": 0.01, "fog_albedo": Color(0.75, 0.82, 0.95), "shaft_mul": 0.15, "fire_mul": 0.65, "lamp_flicker": 0.8, "wet_spec": 1.0, "exposure_bias": 0.5}, "post": {"lens": 1.0, "vig": 0.2},
		"bolt": {"rate": 5.0, "col": Color(0.85, 0.95, 1.3), "high": 0.4},
		"shear": 0.35, "gale": 0.35, "wet": 1.0, "fogd": -38.0, "fogv": 0.005, "beds": {"rumble": 0.2},
		"play": {"sight": 0.62, "fire": 0.6, "speed": 0.9}},
}

## WHAT EACH KIND LEAVES ON THE WORLD (Luke, 24 Nov: "with a blizzard, snow should be covering everywhere ... ash burning the ground ... rain
## flooding allowing for footsteps in the puddles"; "add other things for the other effects"). Read by the cover simulation
## (core/weather/cover_sim.gd), which builds each channel toward these targets under the kind's body while it holds and lets them melt, dry,
## wash and grow back after (docs/world_aaa/weather_world.md has the table and the timings). Channels (0..1 at the kind's peak):
##   snow   depth of lying snow (hail lies as a thin white scatter)       water  damp .. puddles in hollows .. flooding on low ground and banks
##   ash    grey ash fall                                                ice    frost and ice glaze (dark rime when `drain` rides with it)
##   char   burnt ground (0.3 browned, 1 black)                          heat   fresh embers and smouldering spots (cools in seconds)
##   dust   sand and dust in lees and hollows                            litter blown leaves, twigs, shredded leaves, rubble grit
##   blood  crimson dew, bloodied moss, red puddles                      void   violet corruption veins and dead grey patches
##   glow   luminous rime, spores, star dust (colour: `hue`)             strip  vegetation eaten or scoured away (grows back over nights)
##   cracks fresh cracks in the ground                                   drain  colour drained out of the land (the eclipse)
##   flat   grass laid flat in streaks along the wind
##   hue    the glow's colour: 0.1 aurora (green to violet), 0.3 ghost teal, 0.5 wisp green, 0.7 starlight
##   spread water's reach onto open flats (a monsoon floods the fields, a shower only fills the hollows)
##   core   {r, ...channels}: a narrow body at the centre too (the tornado's track)
##   spots  {kind: per minute}: marks laid at random inside the body near the wanderer ("burn" ember holes, "fire" grass fires, "cinder")
const COVER := {
	"thunderstorm": {"water": 0.85, "litter": 0.35, "flat": 0.25, "spread": 0.25},
	"torrential_rain": {"water": 1.0, "litter": 0.15, "flat": 0.15, "spread": 0.5},
	"gale": {"litter": 0.85, "flat": 0.95, "dust": 0.15},
	"ash_storm": {"ash": 1.0, "dust": 0.1, "char": 0.12},
	"fire_sky": {"char": 0.36, "heat": 0.25, "cracks": 0.55, "spots": {"cinder": 10.0}},
	"ember_hail": {"char": 0.5, "heat": 0.3, "ash": 0.3, "spots": {"burn": 14.0, "fire": 1.6}},
	"blizzard": {"snow": 1.0, "ice": 0.55},
	"freezing_sleet": {"ice": 1.0, "water": 0.5, "snow": 0.12},
	"hailstorm": {"snow": 0.3, "water": 0.55, "litter": 0.6, "strip": 0.12},
	"fog_bank": {"water": 0.36},
	"dust_storm": {"dust": 1.0, "flat": 0.3, "strip": 0.08},
	"blood_moon": {"blood": 1.0},
	"aurora_storm": {"glow": 0.7, "hue": 0.1, "ice": 0.18},
	"void_storm": {"void": 1.0, "drain": 0.22},
	"starfall": {"glow": 0.35, "hue": 0.7},
	"ghost_mist": {"glow": 0.6, "hue": 0.3, "ice": 0.25},
	"wisp_swarm": {"glow": 0.75, "hue": 0.5, "water": 0.25},
	"tornado": {"flat": 0.55, "litter": 0.5, "water": 0.3, "core": {"r": 24.0, "strip": 1.0, "flat": 1.0, "litter": 1.0, "dust": 0.6, "cracks": 0.35}},
	"dry_lightning": {"dust": 0.25, "char": 0.08, "spots": {"fire": 0.6}},
	"eclipse_storm": {"drain": 1.0, "ice": 0.5, "water": 0.3},
	"tremors": {"dust": 0.5, "cracks": 0.75, "litter": 0.25},
	"locust_swarm": {"strip": 1.0, "litter": 0.3},
	"monsoon": {"water": 1.0, "litter": 0.2, "spread": 1.0},
}

const IDS := ["thunderstorm", "torrential_rain", "gale", "ash_storm", "fire_sky", "ember_hail", "blizzard", "freezing_sleet", "hailstorm", "fog_bank", "dust_storm", "blood_moon", "aurora_storm", "void_storm", "starfall", "ghost_mist", "wisp_swarm", "tornado", "dry_lightning", "eclipse_storm", "tremors", "locust_swarm", "monsoon"]

static var _centres := {}


## The centre of a named region (xz), found once; Vector2.INF if no such region.
static func home_centre(id: String) -> Vector2:
	if _centres.has(id):
		return _centres[id]
	var out := Vector2.INF
	for r: Dictionary in RealmLayout.REGIONS:
		if String(r.get("id", "")) == id:
			out = (r.rect as Rect2).get_center() if r.has("rect") else (r.c as Vector2)
			break
	_centres[id] = out
	return out


## A kind's field, with a default.
static func f(id: String, key: String, dflt: Variant) -> Variant:
	return (KINDS[id] as Dictionary).get(key, dflt)
