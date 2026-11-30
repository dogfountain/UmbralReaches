# Audit 03: NPCs, town life, wildlife and animals, the horse

Structure: Part A (big picture: verdict, findings NPC-1..15, inventory, what is good, not checked), Part B (line-level
pass, B0-B5), then the coverage table.

Auditor slice: who lives in the world, what they do, how they react; villages, camps, the horse, creatures, ambient life.
Method: read-only. Code read and grepped; `tools/code_graph.py` run from a copy in /tmp (its cache written to /tmp, not the repo).
Godot was not run. Every claim below is from the file and line named. Things I could not settle by reading are under "Not checked".
`docs/PROBLEMS.md` has almost nothing on this slice (only lines 397-398: wildlife signs seated on the designed ground at sites);
nothing below repeats it.

## 1. Verdict

The wildlife is the best-built system in the slice: per-species state machines, owls that hunt mice, foxes that stalk and pounce,
birds that lift by approach speed, and the whole wild answering spells, kills, thunder and the Gloom tide. The people are not at
that level. Three NPC systems that do not talk to each other fill the same towns (the named cast, the folk and their crowd, and the
wayfarers). They run on two different night clocks, react to danger and rain by different rules, and only some of them have collision.
The street scenes that sell "inhabited" are mostly mime. The fiddler makes no sound, the couple talking on the logs say nothing, the dogs
bark in silence, the traders sell nothing and the lamplighter never lights a lamp. Every settlement reuses one set of costumes. The horse rides well (the r39 work is real), but
two pieces of tack it sells do nothing, and the whistle drops it at a fixed spot south of the wanderer, whichever way she faces.

## 2. Findings (most severe first)

### NPC-1 (major): The street is mute: the fiddler, the talkers, the dogs and the stock make no sound
- **What the player gets:** In front of the Keg (and in every reach town) a fiddler bows for 42 of every 54 seconds and a girl dances
  to it, in silence. The couple on the logs gesture and nod with no voice. Dogs throw their heads up to bark at a foe with no sound. Hens, goats and pigs
  make none either.
- **Evidence:** `core/life/folk/folk_roles.gd:186-193`. The fiddler only writes `ctx["music_<group>"]`, and the only reader of that key is
  the dancer (`folk_roles.gd:199`); a repo-wide grep for `music_` finds nothing else. The talkers' `_talker` (`folk_roles.gd:223-240`) has no voice
  call: `folk_trades.gd babble()` is called only at `:160` (the fire), `:225` (the greeting), `:261` (the trader) and `:290` (the stroller). Dogs:
  `pets.gd:375-380` enter BARK, and pets.gd has no audio call at all (grep Sfx/play/stream: none). Livestock: `settle_stock.gd` has no audio.
  `art/audio/life/` holds crow, owl, frogs, heron, snort, squeak, flap, plop, crickets, wind, rain and thunder, but no dog, hen, goat or pig.
- **Why it matters:** These are the "film this" set pieces in `docs/r39/folk_and_animals.md`. A silent fiddler is a prop pretending
  to be alive, and the first one the player meets stands at Hearthward's door.
- **Fix:** Use the Keg's own song machinery (`core/npc/keg_scenes.gd SONG`, voiced syllables at pitch) or `synth_kit` for a looped
  fiddle reel, played at the fiddler's position and gated by `ctx.music_<group>`. Give the talkers `babble()` on the speaker's turn
  (stress 0.6, -12 dB). Synthesise bark, cluck, bleat and grunt in `life_synth.gd`, which already makes snort and squeak. **S-M.**

### NPC-2 (major): Three NPC systems in the same towns, on two clocks, with three rules for danger
- **What the player gets:** In Fallowmere or Lastlight the named people (Mother Vell, Old Isolde, ...) carry on while the
  crowd next to them runs indoors from a foe. In rain, Hearthward's named villagers go inside while the fiddler, the dancer and the children's
  tag game go on. Hearthward's named cast reaches "midnight" two and a half times in each night that the folk, the windows and the smoke keep.
- **Evidence:**
  - Clocks: `village.gd:41` sets `CYCLE := 600.0` and `:499-501` advances its own clock, which reads nothing of `night_registry`.
    `night_registry.gd:10` sets `NIGHT_LEN := 1500.0`, read by `settle_clock.gd` (folk and crowd), `living_windows.gd:98` and
    `settle_hearths`. The shop restocks on the 600 s count (`village_shop.gd:81-89`) and lamp fuel burns on it (`village.gd:538`).
  - Danger: the named cast's `danger` mode looks for foes only within 30 m of Hearthward's green (`village.gd:644-651`), yet it sets
    `hurry 1.9` on every named villager in the Realm (`village.gd:510-516`), Lastlight's 480 m away included. The default flee is
    "hide in the Keg" (`villager.gd:136-138`) unless a villager is `camp` or `fearless`, and the reach-town casts are camped
    (`village_reach_towns.gd:4-5`), so they never take cover, not from foes in their own street and not in the Gloom tide. The folk and crowd use per-person
    hush within 34 m and shelter within 13 m (`folk_trades.gd:25-26, 91-110`).
  - Weather: the named cast has a `rain` mode (`village.gd:655-658`, `routine_for :635`). A grep of `core/life/folk`, `core/life/settle` and
    `core/life/wayfarers` for rain/weather/snow finds nothing.
  - Collision: villagers have a body (`villager.gd:166-172`, AnimatableBody on PROPS). FolkActor is a bare `Node3D`
    (`folk_actor.gd:1`, `setup :70-85`), so the wanderer and the horse go through about 70 folk and crowd people (the horse's rays mask
    WORLD|PROPS, `horse_move.gd:64`).
- **Why it matters:** For RDR2 and KCD-style crowds the bar is one schedule, one rule for reactions and one clock. Here the rule depends on
  which file built the person. It also costs three times as much to tune.
- **Fix:** Run the village on `Reg.clock`, mapping its four phases onto the same 0-1. Measure `danger` per settlement and set it on that settlement's people only.
  Give camped casts the folk's SHELTER rule (their own door). Add a rain shift to `settle_clock.shift` (WORK becomes GATHER at the inn when `rain > 0.5`).
  Give FolkActor the villager's capsule body. **M.**

### NPC-3 (major): One wardrobe for every settlement; exact twins in Hearthward
- **What the player gets:** Every reach town has the same old sweeper in the same kerchief and colours, the same fiddler, and the same
  couple on a log as Hearthward. Only the face seed changes. Inside Hearthward the crowd's two romping children are exact twins of two of the folk children, and a
  second porter is the exact twin of the first. The hooded old mourner at the graves also kneels at Hearthward's shrine, at Lastlight's shrine and at
  Reedholm's heron pole. Lastlight's "guard of the watch" is Hearthward's shepherd, crook included.
- **Evidence:** `folk_stage.gd:341-374` copies the Hearthward def's look and only bumps `seed` by `1000*variant`. Clothes, hats and colours
  are copied unchanged, and the seed varies the face and body only (`villager_rig.gd:86,102,171`). `settle_crowd.gd:86` reuses
  `base["porter"].look` (seed 9104) unchanged. `:99,104` reuse `base["kid0/1"].look` (seeds 9111/9112) unchanged, and Hearthward is one
  of the sites (`folk_stage.gd:556-557`). `:94` uses `base["mourner"].look` for every kneeler, and `:113-118` makes the guard a role
  `"shepherd"` with the shepherd's look. The `"guard"` entry in `settle_clock.gd:22 WATCH` is never a role anywhere (grep). The town
  variant is `abs(hash(tid)) % 3` (`folk_stage.gd:341`): by Godot's djb2 `String.hash`, reedholm and fallowmere both come out as 2, so
  their folk are identical to each other, faces included (not run; see Not checked). Seeds also collide across systems: the
  wayfarers use 9101-9192 (`wayfarer_db.gd:30-50`) over the folk's 9101-9166, so the Hearthward watchman and the Lastlight patrol leader
  share seed 9121, same sex and age.
- **Why it matters:** Clones are what make an RPG town read as fake. Two pairs of twins in one village is the worst case.
- **Fix:** A per-settlement palette table (cloth, cloth2, hat, hair by town) applied in `_town_defs`. Add the settlement index to
  every reused crowd seed and swap the hats. Give the guard its own look (sword, cap, the watch's COAT colours from `wayfarer_db.gd:23-24`)
  and a `guard` role. **S.**

### NPC-4 (major): Tack sold for materials that does nothing
- **What the player gets:** The stable panel sells the Saddle lantern (5 ember shards and 2 grave iron, "the Gloom gathers a third slower
  while you ride") and Barding ("tires half as fast, and its warmth closes your Wounds a little while you ride"). The lantern does
  nothing, and the barding does only the first half.
- **Evidence:** The texts are at `horse_bond.gd:56-58`. Every call of `has_tack` is `horse_bond.gd:47` (shoes), `:92/:94` (buy checks),
  `:135` (bags), `:186` (barding tiring) and `ui/horse_panel.gd:223` (the "on" label). Nothing ever tests `"lamp"`, and nothing reads
  tack for Wounds or Gloom: `player_vitals.gd:140` takes the Gloom rate from `gloom_rate_dark/rift` only. No mesh shows the lantern
  either (`horse_rig.gd`'s "lantern" bone is the old rig lantern, not tack).
- **Why it matters:** The player pays real materials for nothing. It also breaks pillar 3: the UI promises an effect the world never shows.
- **Fix:** In `PlayerVitals`, when `player.riding` and `HorseBond.has_tack(ride, "lamp")`, multiply the dark rate by 0.67; for barding,
  bleed off a little Wounds per second while riding. Or take both rows out of `TACK`. **S.**

### NPC-5 (major): The "Living Night" graphics toggle empties every town and stops the clock
- **What the player gets:** Graphics > Living Night, described as "moon course and eclipse, windows ..., far landmark lights, moths and drifting
  mist" (`ui/settings_menu.gd:228`). Turned off, for frame rate, it also removes every folk and crowd person, the dogs, the cats, the
  livestock and the chimney smoke, and freezes the routines.
- **Evidence:** `folk_stage.gd:129-133` (hides and sleeps all folk), `pets.gd:66`, `settle_stock.gd:155`, `settle_hearths.gd:38`. The night
  clock only advances while `Reg.enabled` (`moon_course.gd:73-80`), so the WORK/GATHER/SLEEP shifts stop. The named cast and the
  wayfarers stay, because they are not gated.
- **Why it matters:** A performance switch should not change the content, and the tooltip does not say it does. Testers on low settings
  will report empty towns.
- **Fix:** Gate the folk, crowd, pets and stock on their own flag, or on nothing (their cost is already distance-gated). Keep `Reg.enabled`
  for the light rows only, and let the clock run regardless. **S.**

### NPC-6 (major): Stand-in livestock, graybox market and smithy, no cart; the deer that DECISIONS cut are back
- **What the player gets:** In the pens, the hens are a wading plover at twice its size, the goats are the cut deer at half size,
  and the pigs are the boar. Market stalls are a bark-textured box with a fishing-net card for an awning. The town smith's anvil is a box on a log,
  the chopping block and the seats are bare cylinders. The promised cart on Hearthward's lane never exists.
- **Evidence:** `settle_stock.gd:26-27` (`MESH := {"hen": "plover", "goat": "deer", "pig": "boar"}`, scales 2.0 / 0.5 / 0.62).
  `docs/DECISIONS.md:34` (adopted 16 Nov) says "No new ground beasts: the deer were cut for their look (14 Nov) and the unused boar
  is no better up close". `folk_stage.gd:685-711`: `_stall` is a BoxMesh, and the awning's `material_override = net_material()` at `:704`
  is the net-mender's woven net. `_anvil` is at `:283-314`, `_block` at `:264`, `_log` at `:419`. The cart is `settle_stock.gd:23,143`
  (`ResourceLoader.exists("res://art/models/settle_cart.glb")`), and the file does not exist (`ls art/models/`). The deer body also
  lives on unconditionally as the Great Elk (`life_director.gd:125`, `life_kit.gd:259`) and as the white hart (`phenomena.gd:471`,
  `life_kit.gd:258`). Only the herds are gated by `--deer` (`life_director.gd:432-437`).
- **Why it matters:** The settlements' doc asked for "carts moving, animals in pens". What ships is a rejected asset at a new scale and
  primitives under a net. Pillar 4: small and finished.
- **Fix:** Until the Blender livestock and stall exist, drop the goat and pig pens and keep hens only (a dedicated hen mesh in
  `life_kit`, like the dog and cat in `life_pet_mesh.gd`). Use a cloth awning material, not the net. Ask Luke about the elk and the hart
  under the deer decision. Delete the cart branch, or make the model. **M-L.**

### NPC-7 (major): Pantomime trades: NPCs that promise a service and have none
- **What the player gets:**
  - Crowd **traders** stand behind stalls on Hearthward's green and in the towns. They call out within 22 m and wave the wanderer over
    within 11 m, but they have no prompt, nothing to buy and no collision. In Hearthward they stand beside Grisel, who does trade.
  - **Peddlers** walk the roads and cannot be traded with.
  - The towns' **lamplighter** walks the wanderer's own kindled lamps, raises his pole to each dark lamp for 5 s and moves on. He never lights one.
  - Each town's **smith** gets a registry FIRE row: a far glow card, a 9 m ground pool and possibly a lent OmniLight, 2 m behind a box anvil,
    with no hearth or flame mesh. It stays lit all night, even while he sleeps.
- **Evidence:** traders: `folk_trades.gd:254-264`, `settle_crowd.gd:62-70`, FolkActor is not an Interactable (`folk_actor.gd:1`).
  Peddlers: `wayfarer_db.gd:11, 44-45`, made uninteractable at `wayfarers.gd:259`. Lamplighter: `folk_more.gd:62-88` has no lit check and
  no call into the lamp; its lamps are group `"lamp"` (`folk_stage.gd:349-353`), which is the wanderer's kindled lamps
  (`lamps/lamp.gd:20,127-129`). Forge glow: `folk_stage.gd:312-314`, `Reg.put(..., Kind.FIRE, ..., false, true)`; FIRE rows draw a card and
  pool (`light_signatures.gd:256-268`) and get a 2.6-energy, 10 m lent light (`fixture_pool.gd:124,137`).
- **Why it matters:** Pillar 3 ("the world teaches") gets turned around: the world teaches the player that traders sell, then they don't. Pillar 2
  ("nothing glows for free") is broken by the forge glow from nothing.
- **Fix:** Make crowd traders into `village_shop` merchants with a 2-3 item list (the shop code is generic, `village_shop.gd:93-130`),
  or drop the wave and the calling. Let a peddler open a small `GOODS` list. Point the lamplighter at `lamp_places` *kept* lamps,
  or have him walk only lit ones. Spawn a flame card and ember mesh at the forge row, and switch the row off at the smith's SLEEP shift. **S-M.**

### NPC-8 (major): The horse whistle drops the horse at a fixed spot south of the wanderer, facing north, inside whatever stands there
- **What the player gets:** Whistling for a horse more than 320 m off ("Hooves in the dark"), or one that gets stuck for 1.6 s
  on its run, puts it 3 m to the world's +Z of the wanderer, facing yaw 0. It is not behind her: when she faces south it pops in
  straight ahead, in view. Only the ground under that spot is tested, so it can stand inside a trunk, a wall or a rock.
- **Evidence:** `stables.gd:118-126` (`back := -p.global_basis.z`, `h.rotation.y = p.rotation.y`) and `horse.gd:980-985`
  (`_arrive_beside`). The Player root never rotates: `world/main.tscn:743` has an identity basis, and the turn is applied to `_rig` and `_visual`
  (`player.gd:262-265`). A grep finds no write to the root's rotation. Only `intersect_ray` down is tested (`stables.gd:121`, `horse.gd:882`).
  `call_to` gives up after `_stuck_t > 1.6` (`horse.gd:940`).
- **Why it matters:** The whistle is the horse's most-used verb, and a visible pop fails Luke's "smooth as butter" bar. Several non-horse
  systems read the same root basis (`aim.gd:16`, `wanderer_life.gd:118`, `weather_life.gd:169`, `gear_runtime.gd:113`, `codex.gd:687`):
  that belongs to another auditor, but it is the same root cause.
- **Fix:** Take the facing from `player._visual.global_basis` (or the camera's yaw). Pick the arrival spot behind the camera and out of
  the frustum, test it with a capsule `intersect_shape` before placing, and fall back to a ring of candidates. Face the horse toward the
  wanderer. **S.**

### NPC-9 (major): NPCs ignore the wanderer's violence
- **What the player gets:** A nova cast on Hearthward's green, a staff fight in the Keg's doorway, or the wanderer bleeding: the
  fiddler plays on, the dwarves drink, and wayfarers walk past. Only foes move them (NPC-2). The wildlife, by contrast, scatters at every spell.
- **Evidence:** A grep for `skill_cast|combat_damage|player_hurt|enemy_killed` in `core/life/village`, `core/life/folk`, `core/life/settle`,
  `core/life/wayfarers` and `core/npc` finds nothing. The wildlife connects all of them (`life_director.gd:137-139, 1073-1093`).
- **Why it matters:** NPCs that cower and stare at combat are the cheapest "inhabited" signal in Witcher 3 and RDR2, and the hooks
  already exist (`_foe_state` hush and shelter).
- **Fix:** In `folk_stage._refresh`, when `Events.skill_cast` or `player_hurt` fired within 3 s, set `ctx["fright"]` to the wanderer's position.
  Route it through `_foe_state` (hush within 20 m, shelter for the non-brave within 8 m). Add the same as a short `danger` pulse in `village.gd`
  and a 1 s look in `keg_scenes`. **M.**

### NPC-10 (minor): The horse is inert to danger, and the world's horse talk does not match it
- **What the player gets:** The horse never shies, rears, panics or takes a blow, not from foes, the Gloom tide, the eclipse or thunder.
  At Lastlight's stable, Burl the ostler soothes a mare ("Easy. Not you. Her."), counts "two horses, one of them lame", and
  says "When she stamps, I wake Coyle". There is no horse at Lastlight. None of the 11 Far Reaches regions has a hitching post,
  so they have no stable panel either (feed, saddlebags, courier). The "no horse to call" toast lists four stables and leaves out Weirford's.
- **Evidence:** In `horse.gd` the only enemy-facing code is `_mv.shoulder` (`:496-497`) and the draught's `_trample` (`:862-873`); a grep
  for spook/fear/hurt/tide/eclipse finds nothing. Burl is at `village_reach_towns.gd:520-527`. Horses are created only at
  `stables.gd:39` (the `DB.ORDER` posts, `horse_db.gd:10-26`, all in the old Realm and Weirford), `horse_race_field.gd:13` (race rivals)
  and `life_signs.gd:153` (dead packhorses). Lastlight's stable piece becomes a hen and goat pen (`settle_sites.gd:107-108`). The toast is
  `stables.gd:84`.
- **Fix:** Put a horse in Lastlight's stable (an unowned stock horse via `horse_paddock`) and a hitching post with a stable panel. Add a
  spook: speed capped and a head-toss clip when a foe comes within 6 m at the walk, or when the tide starts. Fix the toast. **M.**

### NPC-11 (minor): Pop-ins at the end of the tide and of the lost-pilgrim event
- **What the player gets:** Six seconds after the Gloom tide breaks, every folk and crowd person, sleepers included, appears at once on
  their mark, in view. The lost pilgrim, once found, walks 40 m in a straight line away from the summit and is deleted 20 s later, wherever the camera is.
- **Evidence:** `folk_stage.gd:538-547` (`_end_alarm` sets everyone's position and `hold(false)`; it skips the door logic
  `place_at` / `Trades.stage_step` has). `roam_events.gd:270-277` (`home` is a direction, `_t = LAST - 20.0`), then `:81-82` and
  `:293-294` (`_who.queue_free()`).
- **Fix:** On tide end, let `stage_step` bring people out of their doors (it already does for SHELTER). Walk the pilgrim to the nearest
  wayfarer haven and free her only out of view. **S.**

### NPC-12 (minor): The inn and the Keg never fill
- **What the player gets:** In the gather hour, half of each settlement walks to the inn door and vanishes. In the Gloom tide, Hearthward runs
  for the Keg. Inside the Keg there are always the same nine seated dwarves and the keep.
- **Evidence:** `folk_trades.gd:131-134` (`_go_in` to the inn, then `hold(true)` hides them), `villager.gd:356-360` (`hide` is `_set_hidden`),
  `tavern.gd:394-405` (a fixed `PATRONS` table).
- **Fix:** At GATHER, unhide two or three standing patrons from a pool at the Keg's bar rail and in Lastlight's inn, and add the crowd's
  hidden count to a "busy room" level that `keg_scenes` reads (louder room, a song sooner). **M.**

### NPC-13 (minor): The wayfarers' town table disagrees with the towns
- **Evidence:** `wayfarers.gd:31-35` puts Reedholm at (-486, 430.5) with a 16 m edge; the town is at (-469, 415.5), r 30
  (`reach_towns_plan.gd:22`), 22.7 m away. Lastlight is `RealmReaches.TOWN_E` (483, 49.5) against the plan's (483.75, 64.75), 15 m off, and
  Fallowmere is 8 m off. A town haven is the first road node at least `edge_r` from that point (`wayfarers.gd:138-148`), so Reedholm's
  "edge" can fall inside the town's own disc. Effect not seen.
- **Fix:** Read the centres from `reach_towns_plan.TOWNS` and `RealmLayout.REGIONS` and drop the copy. **S.**

### NPC-14 (polish): Loose threads
- `zz/life_census.gd:80-81` counts group `"wayfarer"` as road people, but the only adder is the map-trail `Wayfarer`
  (`core/story/wayfarer.gd:2,107-110`, `extends Node`). `(v as Node3D).global_position` is then a null access, so the census tool
  errors as soon as the story director is up (by reading).
- `signal finished` in `courier.gd:32` (emitted at `:249`) and in `horse_race.gd:28` (emitted at `:453`) has no listener anywhere, tests included.
- Mounting plays the ward chime (`horse.gd:178`) instead of tack or leather foley.
- Watchmen fight with the woodcutter's chop cycle and "fall" by kneeling (`watch.gd:3, 243-244, 304`).
- `docs/r39/folk_and_animals.md` says the dogs and cats wear the fox body and that there are three dogs. They now have their own meshes (`life_kit.gd:261-262`,
  `life_pet_mesh.gd`) and four owners (`pets.gd:24`).
- `settle_clock.gd:22` lists a `"guard"` role that nothing creates (see NPC-3).

### NPC-15 (gaps against Witcher 3 / RDR2 at night; for Luke's call under pillar 4)
- **No far crowd.** The crowd wakes at 66 m and the rig fades at 60 m (`settle_crowd.gd:11-12, 17-18`), so a town seen from the road shows
  windows and smoke but no figures. The wayfarers do have a far lantern LOD; the towns have none.
- **The roads carry people only.** There are no carts, no led or ridden horses and no pack animals (NPC-6, NPC-10). Peddlers walk with a staff.
- **Wildlife is pure ambience.** There is no hunting, tracking or loot, which fits "not a survival-crafter". But the signs without a referent
  are the most-heard ones: howls answered from the fells and eyeshine at the wood edges (`life_signs.gd`), with no wolf anywhere (grep:
  "wolf" appears only in enemy and synth files). One rare, seen, fleeing wolf would pay off the howl, as the white hart does for the woods.
- **No day in a life.** Named villagers have no SLEEP phase (`village_cast.gd:20 PHASES`: dusk/work/midnight/late), while the folk around them
  go to bed. Nobody is seen going home, lighting a window or bolting a door. People vanish at doors.

## 3. Inventory

| Who / what | Where | What it does | Reacts to | Verdict |
|---|---|---|---|---|
| Named cast (~85, `village.gd:517`) | Hearthward 19 + story 10, Weirford 8, Saltmarket 6, reach towns 16, road walkers 4, Late Ringer islands | schedules over 4 phases on a 600 s clock, nav-graph walks, routines (forge, chop, garden, pray), talk trees, shops, quests, barks | foes within 30 m of Hearthward only (global), rain, Gloom tide (Keg), restorations | Alive and authored. Wrong clock; danger rule is Hearthward-only (NPC-2) |
| Folk (13 Hearthward + drunk, shepherd, priest) | Keg street, green, well, graves, reeds, chapel | sweep, fiddle, dance, porter/water shuttles, tag and hide-and-seek, watch round, mourn, mend, log talk | wave and nod, eclipse, tide (run to Keg), foes (hush/shelter), boss cheer | Strong animation; mute fiddler and talkers (NPC-1); no collision (NPC-2) |
| Town folk (5-7 per reach town) | within 18 m of each town's centre | the same roles; smith, woodcutter, lamplighter | as folk; own door in the tide | Costume clones (NPC-3); forge glow and dark-lamp mime (NPC-7) |
| Crowd (up to 10 per settlement) | stalls, well, shrine, porter runs, romp spot, strolls, Lastlight watch | trader, washer, porters, kneeler, 2 children, strollers, guard | as folk; strollers step aside | Traders sell nothing (NPC-7); twins and a shepherd-guard (NPC-3) |
| Wayfarers (21 parties x 0.8 kept, 9 kinds) | the road graph between town edges, fires, watch posts | file walking, rest at lit fires, kneel at dark ones, go "indoors", far lantern LOD | hollowed within 20 m (turn back; patrols halt), tide (hurry), greet with babble | Good system; no rain reaction; peddlers do not trade (NPC-7) |
| Keg dwarves (9 patrons + keep) | inside the Kindled Keg | drink, talk in pairs, song / dice / argue scenes, refills at the bar, the keep serves | the wanderer near (look), the tide (silence) | Best-staged NPCs; the room never fills (NPC-12) |
| Kindled Watch (3 per post, 4 posts) | road posts | hold the post against assault waves, pay ash and gear | foes (fight), downed by blows | Works; chop-loop swordplay (NPC-14) |
| Roam events: lost pilgrim | 35-70 m from the wanderer | kneels; found, walks "home" | the wanderer within 3.5 m | Deleted in view (NPC-11) |
| Dogs (up to 4), cats (2) | Hearthward | follow their owner, sit, sniff, greet; cats watch from roofs, groom, leap | foes (silent bark), eclipse (run), the wanderer near | Good motion; silent (NPC-1); Hearthward only |
| Livestock (hens, goats, pigs) | Hearthward, Fallowmere fold, Lastlight stable, Reedholm smokehouse | graze, wander, roost | the wanderer within 7/3 m, foe 24 m, tide | Stand-in meshes, cut deer (NPC-6) |
| Horses (5 breeds, 4 models) | posts at Hearthward, the moor, the pits, the mere, Weirford; 3 race rivals | stroll the paddock, sale, ride, leap, whistle, bond, spirit, tack, race, courier | nothing hostile (shoulder and trample only) | Ride feel well worked; tack partly fake (NPC-4); whistle placement (NPC-8); inert (NPC-10) |
| Dead packhorses with ravens and a fox | 7 far tracks | carrion scene, ravens lift and settle | the wanderer near | Good sign |
| Crows / ravens | roosts on places, walls, crowns, stones; kettles over the dead and the landmarks | perch, take off by approach (x1.6 when fast), wheel | approach, spells, kills, hurt, boss, thunder, heavy rain | Believable |
| Owls + field mice | big trunks in woods and fen | perch facing the paths; hunt and mantle mice | as birds | Best behaviour in the slice |
| Herons, frog choruses, fish rings | pool banks | stand, fish; chorus hushes near foes; drizzle rings | foes 22 m, rain, thunder | Good |
| Hares, foxes | verges, open ground, 52-60 m off camps | graze, bolt; fox stalks and pounces (at nothing in particular) | approach, foes, thunder | Good; fox prey is imaginary |
| Lapwing flocks | open heath | ground flock, lift and circle | approach, thunder | Good |
| Great Elk (1), white hart (rare event) | highest open rise; wood edge or glade | stands and bellows; watches and leaves | approach, thunder | The deer body Luke cut (NPC-6) |
| Bats, moths, fireflies | over ways, fires, braziers, wet edges | shader-only flocks; moths arrive at a newly kindled brazier | tide stills; kindling | Cheap and right |
| Eyes, howls, cold lights | wood edges, high ground, meres and barrows | blink and go; answered howls; lights seen only from afar | the wanderer within 13-15 m, foes, tide | Good signs; the howl never pays off (NPC-15) |
| Rats (Ossuary) | crypt floor | scurry | approach | Not read in depth |

## 4. What is good
- **The wildlife director** (`life_director.gd`) is AAA-minded. Every group is ticked by distance and view with eased interpolation; the
  shader-only flocks cost no script time. One alarm path serves spells, kills, hurt, boss, thunder and the tide (`:1073-1184`). Birds roost in
  heavy rain (`life_birds.gd:318`), and the frog chorus hushes for foes and dims in rain (`life_pond.gd:140-165`). Owls really hunt mice (`life_birds.gd:344-400`).
- **Signs in the dark** (carrion with ravens and a fox, raven kettles over the dead and the landmarks, cold lights that vanish up close)
  are pillar 3 done right.
- **Wayfarers:** a real road graph that keeps off camp ground, a lantern LOD that makes lit roads read across the valley, and parties that
  rest at fires the wanderer kindled (pillar 2 answered by the world).
- **The named cast and its writing:** schedules, routines, barks that react to the wanderer's Wounds, Gloom and deeds. Every `q:`/`qd:` reference in
  the villagers' talk, barks, rumours and dialogue resolves to a defined quest (checked by script over 125 ordered ids and 255 definitions),
  and all 60 quest givers exist as cast ids.
- **The Keg's scenes** (song in voiced syllables, dice, argument, the keep's shout) are the best-staged NPC moment in the game.
- **Folk animation discipline:** exp-eased speeds and yaws, 0.28 s act crossfades, wake one person per frame, rigs from GenCache. Dead code is
  low: a scan of the slice found only five test-only helpers.
- **The horse's ride:** the r39 rounds (camera pivot, slope tilt, eased deflection, thin-trunk pass) are measured, not guessed.

## 5. Not checked
- Nothing was run (Godot belongs to another auditor). Counts actually placed (`LIFE placed ...`, `REALM yards`, `CAMP_DRESS`), frame costs, and
  how any of it looks are unverified.
- The town-variant collision in NPC-3 assumes Godot 4.7's `String.hash()` is still djb2 (it is in the 4.x source I know). Not confirmed on 4.7.2.
- Whether gathered folk overlap on the fire's 12 seat spots (`folk_trades.gd:35-45` picks by hash modulo 6).
- The horse in deep water: `in_water` only caps speed (`horse.gd:362-364`), and the ground ray follows the bed. The deepest water's depth
  was not measured.
- The whistle from the Ossuary (the call compares horizontal distance; whether that matters there was not traced).
- Chimney smoke offsets (`settle_sites.gd HOUSES`, marked "estimates" in the doc), yard placements, and camp dressing were not looked at.
- `core/npc/dwarf_*` and `npc_face.gd` (faces, lip sync), `villager_rig.gd` mesh quality, `village_talk.gd` conversations, `weather.gd`, `scape_*` soundscapes, and the Ossuary rats were read only at the level needed above.
- Camps (`camp_dress.gd`) are covered by `docs/r39/camps_villages_look.md`; I did not re-audit their props.
- From Part B: the distance between the two cat roofs (`pets.gd:172-193`, found at run time from `living_windows` centres); how many
  Hearthward chimneys have no `WindowTrail_`/`WinTrail_` light (`settle_hearths.gd:79-83`); whether the five absolute-height bat swarms
  (`life_director.gd:668-675`) sit on today's ground; whether the wayfarer lantern box (B4.1) is culled in practice. All need a run.
- Everything marked "partial" or "no" in the coverage table.


---------------------------------------------------------------------------------------------------------------------------
# PART B: line-level pass (Luke: "critique it on a line by line level")
Appended as files are read. Line numbers are the file's own. Each entry: `file:line`, severity, what is wrong, fix.

## B0. Whole-slice scans (every line of every slice file, by script)
- No TODO, FIXME, HACK or XXX anywhere in core/life, core/npc, core/world/mount, core/world/watch, core/world/roam or ui/horse_panel.gd.
- Missing `res://` targets referenced in the slice: `art/models/horse_clips.glb` and `art/models/settle_cart.glb` (NPC-6).
  The texture refs (`art/textures/horse_*`, `art/textures/people/people_*`) are format strings, and those folders exist.
- **B0.1 (major, half-finished system):** `core/world/mount/horse_clips.gd` (470 lines) is a whole authored-clip horse animator that
  can never switch on. `available()` (`:88-91`) needs `res://art/models/horse_clips.glb`, which does not exist. The header (`:2-3, :19`)
  names `core/world/mount/horse_clip_data.gd` and `tools/blender/horse_anim.py` as its source; neither exists. `horse_rig.gd:28,124-127`
  keeps `clip` null, so all five `if clip != null` branches (`horse_rig.gd:175, 185, 224, 239`) are dead in the shipping game.
  Fix: make the Blender library, or move the file out of `core/` into a branch until it exists. Pillar 4.
- Doubled-word scan of the slice (the the, a a, ...): none.

## B1. core/world/mount (the horse): line-level
- **B1.1 (major): the horse's heading `_yaw` goes stale, so it snaps round on the first ridden tick.**
  `horse.gd:107` reads `_yaw` once in `_ready`. Every write after that is internal: `:355` (`+=` in drive), `:523` (slide) and `:957` (whistle run).
  Three outside code paths turn the node and leave `_yaw` alone: `stables.gd:144` (`_restore_left`: `h.rotation.y = v[2]`, a horse left
  where it was in a saved game), `stables.gd:126` (`_bring_behind`: `h.rotation.y = p.rotation.y`), and `horse_paddock.gd:48,65`
  (strolling unowned stock, and the horse just bought from it). `mount()` (`horse.gd:163-174`) does not resync, and `drive()`
  writes `global_basis = Basis(UP, _yaw)` every tick from the mount on (`:385`). So mounting a bought, restored or whistled horse
  swings it to its old heading in one tick (16 ms). Fix: `_yaw = global_rotation.y` in `mount()` and in a `face(y)` helper used by
  stables and the paddock. **S.**
- **B1.2 (minor): the whistled horse teleports with interpolation on.** `stables.gd:124-126` sets `global_position` and rotation with no
  `reset_physics_interpolation()` (the paddock does it at `horse_paddock.gd:23`; the visual release at `horse.gd:599`). The rig is drawn from
  `get_global_transform_interpolated()` (`horse.gd:693`), so for one tick it is drawn between where it was (up to 320+ m away) and
  where it lands. The same applies to `_arrive_beside` (`horse.gd:984-985`). **S.**
- `horse.gd:121` (polish, player-facing number): the buy prompt says "you sprint 7", but the wanderer's sprint is 7.5
  (`player.gd:18`). Use `roundi(player.sprint_speed)` or say 7.5.
- `horse.gd:178` (polish): mounting plays `ward_chime.wav` (NPC-14).
- `horse.gd:283` + `:34` (minor, comment vs code): `AIR_MAX` says "a leap that never finds ground is set down where it began", but only the
  height is restored (`_air_y0`). x and z stay where it flew to, so it is set down at the take-off height over whatever is there.
- `horse.gd:436-437` (polish, stale comment): "the player node itself turns with the camera". It no longer does (the camera rig is
  top-level, `player.gd:259`; the Player root's basis is identity, `world/main.tscn:743`). This is the belief behind NPC-8.
- `horse.gd:652-655` (polish): the same comment ("the seat rides the whole back ... its quick ripples taken out") is written twice
  with two endings. A copy-paste leftover.
- `horse.gd:871-873` (polish): `_trampled` (enemy instance id -> msec) is never pruned. It is small (draught only), but it grows for the session.
- `horse.gd:321` + `:317-327`: riding into a boss fight gives a toast and a forced dismount. That is fine, but it is a UI sentence
  where the world could show it (pillar 3): a balk animation exists in the clip contract (`horse_clips.gd:16`, `rear`) and is dead (B0.1).
- `horse_paddock.gd:17` (polish, cost): `h.owned()` reads `Travel.system_state("stable")` every frame per horse, and `:39` does a
  `get_first_node_in_group(PLAYER)` every frame per horse. Cache both.
- `stables.gd:84` (polish, text): the "no horse to call" toast lists four stables and leaves out Weirford's (`horse_db.gd:21-23`, in `ORDER`).
- `stables.gd:3-4` (minor, comment vs code): "not in a boss's fight, not underground". There is no underground check. `_unhandled_input`
  only tests `boss_fight_active` (`:86`); the far call refuses ground more than 2.5 m off (`:121`), but the near call (`call_to`, up to 320 m)
  has no such test.
- **B1.3 (major): the Hearthward race is narrated as a public event the world never stages.** The rivals are three bare horses
  with no riders: `horse_race_field.gd:11-24` builds plain `Horse` nodes, `rider` is set only by `mount(p: Player)` (`horse.gd:163-174`),
  and `horse_race_rival.gd` has no rider. Yet the panel says "Three riders and you" (`ui/horse_panel.gd:312`), the results name "Edda Marl
  on Candle" (`horse_race.gd:255`), and the herald and result toasts read "The Keg has emptied onto the green", "A child sits on the pump
  handle", "Hild has come out of the forge to watch", "The riders tighten girths", "the whole green on its feet", "The other riders walk their
  horses in a ring" (`horse_race_data.gd:32-52`). No crowd is gathered: no villager, folk or race file moves anyone to the green
  (grep: `horse_race.gd` names Fennick only in text). Only a `crowd_murmur` / `crowd_cheer` cue plays (`race_voice.gd:27,37`). Fennick
  "calls the start" as a subtitle (`race_voice.gd:20-21`) while the named Fennick goes on with his own routine wherever he is.
  Pillar 3 inverted: the words describe a scene the world does not show. Fix: seat a villager rig on each rival (the villager
  rig already rides, see the wayfarers' follow mode), and on `begin()` send Fennick and five or six folk to the line with a `race`
  routine (the folk GATHER code is the model). Or cut the narration down to what is there. **M.**
- `horse_race_data.gd:25` (polish, names): the rider pool has "Edda Marl". Edda is Hild's dead grandmother, the subject of the
  `edda_tongs` quest (`quest_chains.gd:148`, Keg argument "Edda never wore boots", `keg_scenes.gd:27`). "Marl" is Dorrit Marl's surname in
  Weirford and the `marl` giver in Saltmarket. A dead woman's name on a race card reads as a bug.
- `horse_race.gd:200-201,220` (minor, comment vs code): gates are laid on "dry, level-enough ground (... no cliff)", but the test is
  `absf(gv.y - s.y) < 22.0`, which allows 22 m above or below the line. There is no obstacle test either (houses, trunks): only ground and water.
- `ui/horse_panel.gd:2-8` (polish, comment): "Three pages", then four are listed; and the header orders Race before Courier, while
  `PAGES` (`:28`) is Care, Saddlebags, Courier, Race.
- `ui/horse_panel.gd:189` (polish, player-facing number): "against your sprint of 7". The sprint is 7.5 (`player.gd:18`).
- `ui/horse_panel.gd:229`: shows the Saddle-lantern and Barding effect texts that are not implemented (NPC-4).
- `courier.gd`: read in full, clean. The one loose end is `signal finished` (NPC-14). The reward (`:216`, ash = distance x 0.25, x1.6 for gold)
  pays more than a horse costs on one long run (Weirford run ~330 m pays ~132 ash against horses at 40-80, `horse_db.gd`). That is an
  economy call; noted for the economy auditor.
- `horse_move.gd`, `horse_late.gd`: read in full. `horse_move.gd:31` `_shoved` is never pruned (like `_trampled`). Otherwise clean.
- `horse_bond.gd:12-17` (polish, text): every horse is "she" ("lifts her head"), including the black pit draught. Intended or not, the
  saying is shared by all breeds.

## B2. core/life/folk: line-level
- **B2.1 (minor bug): after the first round, hide-and-seek never counts.** `folk_roles.gd:348` adds up `g["count"]` and `:358` moves on
  when it passes 9 s, but nothing resets it. `game()` sets `t`, `stage` and `spot` when it switches to seek (`:260-264`), not `count`, and
  the stage clears `_game` only at the end of a tide (`folk_stage.gd:547`). From the second round on, the seeker goes straight
  from "count" to "search" while the hiders are still running to their braziers. `g["found"]` (`:362`) is written and never read.
  Fix: `g["count"] = 0.0` at `:263`. **S.**
- `folk_roles.gd:10,168` (polish, comment vs code): the watchman "stops at the braziers to raise the lantern". `_watchman` (`:162-183`) stops
  on a 14-19 s timer wherever he is on the ring, not at a brazier.
- `folk_roles.gd:127` (minor): `_sweeper` forces `a.face = PI` whatever her def says. In the towns she stands at a free spot from a
  spiral search (`folk_stage.gd:359`), not at a doorstep, and sweeps open ground facing world south.
- `folk_roles.gd:299-302` vs `folk_trades.gd:324` (minor, inconsistent tuning): Hearthward's tag chaser runs 3.0 against runners at 2.7, but the
  settlements' `romp` chaser runs 2.7 against a runner at 2.9. The chaser is slower than the child it chases and only tags when the
  runner is pinned at the 4.6 m ring edge (`:339-340`).
- `folk_actor.gd:22` (polish): `SLEEP_R` is declared and never read. The stage's own `SLEEP_R` (`folk_stage.gd:27`) decides.
- `folk_stage.gd:2-3` (polish, comment): "Twelve people are built". `_definitions` (`:79-118`) makes thirteen, and the doc says thirteen.
- `folk_stage.gd:383-385` (minor): the town lamplighter starts at `lamp_at[0] + (1.2, 0)` with no free-space test (every other town spot goes
  through `_free_spot`), so he can start inside a wall or a post.
- `folk_more.gd:225-263` (minor, AAA): the town smith hammers a blow every 0.95 s for the whole WORK shift (sparks plus the anvil ring)
  with no heat, quench or rest. Hild's routine (`village_cast.gd` "forge": heat, hammer, quench, grind) shows how it should go.
- `pets.gd:2-10, 358-369` (minor): dogs hide only for the eclipse (`_hidden_all`, `:211`). In the Gloom tide their owners vanish into
  the Keg (`folk_roles.gd:82-93`, `hold`), `_folk_pos` returns INF for a held owner (`pets.gd:230-233`), and `_dog_target` falls back to the
  dog's own spot (`:330-331`). The dogs sit on the empty green through the tide while every person has fled.
- `pets.gd:197-210` (polish, cost): `_watch` loops over the whole `Groups.ENEMY` group (every foe in the Realm) twice a second for each dog,
  where every other system uses `FoeIndex.around`. It does not test `is_alive()` or visibility either, so a corpse or a resting camp foe
  within 28 m sets them barking.
- `pets.gd:430-436, 441-444` (polish): both cats share the same two roof spots (`_spots`). A leap swaps a cat's roof, so two cats can sit
  on one point after either leaps. The leap is a fixed 1.1 s parabola with a 1.6 m arc between the two cottages nearest the green,
  whatever the distance between them (not measured; see Not checked).
- `pets.gd:24` vs `docs/r39/folk_and_animals.md` "Dogs (three)": four owners are listed (watchman, porter, talk_b, shepherd).
- `pets.gd:304-306`: dogs steer straight at their target with no obstacle ray. A dog following its owner round a house walks through the wall.

## B3. core/life/settle: line-level
- `settle_stock.gd:9,217-223` (minor bug, comment vs code): "flee a foe within 24 m ... to the far side". The flee goal is
  `c + (c - here).normalized() * r * 0.7`: the side of the pen opposite the *animal*, whatever side the foe is on. With the foe beyond that
  side, the animal runs toward it. On arrival it drops to GRAZE (`:274-276`) and, still scared, picks the other side again, so the stock
  ping-pongs across the pen while a foe is near. Fix: the goal is `c + (c - foe2d).normalized() * r * 0.8`. **S.**
- `settle_stock.gd:206-292` (polish): no keep-apart between animals (life_beasts has `_keep_apart`). Fallowmere's fold (r 3.4 m,
  `settle_sites.gd:117-121`) holds 4 hens, 3 goats and 2 pigs (`PER_PEN`, `:28`), and they walk through each other.
- `settle_stock.gd:228-234`: only hens roost. Goats and pigs graze through the sleeping hours.
- `settle_stock.gd:187` (polish): `_pos[i] + Vector3(0.0, 0.0, 0.0)`, a no-op add.
- `settle_stock.gd:23,143-152,300-346`: the whole cart branch (about 50 lines) is dead until `settle_cart.glb` exists (NPC-6).
- `settle_hearths.gd:79-83,169-173` (minor risk): a Hearthward chimney's smoke is "on" only while one of its host's `WindowTrail_` / `WinTrail_`
  lights is visible. A chimney whose parent has no such light gets an empty list and is switched off on the first pass, for good.
  Not counted (see Not checked).
- `settle_hearths.gd:114-130, 134-158`: the fire seats are six bare `CylinderMesh` logs and the pot is a `CylinderMesh` in iron
  (NPC-6, graybox). At Hearthward the "fire" is the spawn brazier on the green (`settle_sites.gd:42`, `fire (0, 33)`), so the ring of logs
  and a steaming ground pot sit round a waist-high iron brazier, inside the children's tag ring (`folk_roles.gd:23`, RING 4.3).
- `settle_crowd.gd`, `settle_sites.gd`, `settle_clock.gd`: read in full. Findings are in NPC-2, NPC-3 and the dead `"guard"` role. Also
  `settle_sites.gd:66-121`: only the three reach towns' piece kinds (RH_, FM_, LL_) are known. Weirford and Saltmarket get no site,
  so no crowd, stalls, pens, smoke or fire seats; their only people are the named casts (8 and 6).

## B4. core/life/wayfarers: line-level (wayfarers.gd and wayfarer_db.gd read in full; road_graph.gd not read)
- **B4.1 (major, by reading): the road lanterns' MultiMesh box is the old Realm's, so the far lanterns of the Far Reaches can be culled.**
  `wayfarers.gd:720` sets `mm.custom_aabb = AABB(Vector3(-400, -60, -200), Vector3(800, 160, 640))`, which covers x -400..400 and z -200..440.
  The Realm is `RealmLayout.BOUNDS = Rect2(-555, -241.5, 1110, 822)` (`realm_layout.gd:14`): x -555..555, z -241.5..580.5. Parties homed at Lastlight
  (x ~483), Reedholm (~-486), Kings' Barrows (-477), the Greyfell (-465), the Cairns (450), and partly the Long Arches (z 460)
  (`wayfarer_db.gd` homes, `wayfarers.gd:31-37`) walk outside the box. The engine culls the whole MultiMesh by that box, so standing in
  Lastlight looking east, every road lantern there goes out. The far lantern is the system's whole far-LOD
  (`docs/living_realm.md`, "a lit road reads across the valley"). Fix: build the box from `RealmLayout.BOUNDS` plus height. **S.** Not seen.
- `wayfarers.gd:644-657` (minor): a `stand` party (the Watch's patrols, armed with swords, `wayfarer_db.gd:37-40, 63-64, 74-75`) halts and faces
  a foe only while it is more than 9 m away. Closer, it falls through to the flight code and runs. The Kindled Watch with the same rig and the same swords fights
  (`watch.gd:243-244`). Armed patrols that always flee read as cowardice, not caution.
- `wayfarers.gd:292` (polish): a bare `_rng.randf()` whose result is thrown away. If it keeps the stream in step, say so; otherwise delete it.
- `wayfarers.gd:259` (minor): every traveller is made uninteractable, peddlers included (NPC-7).
- `wayfarers.gd:31-37` (minor): town centres differ from the towns' own tables (NPC-13).
- `wayfarers.gd:612-619`: a greeting is two or three babble syllables and a 2.4 s halt. Nothing else can be had from anyone on the road
  (no rumour, no directions). The guide's "Which way?" exists for Hearthward's villagers only (`ARCHITECTURE.md:84`).
- `wayfarer_db.gd` seeds 9101-9192 overlap the folk's 9101-9166 (NPC-3), and 9201 overlaps the crowd trader's seed (`settle_crowd.gd:28`).

### B2 (continued): folk_poses.gd (read in full)
- `folk_poses.gd:101-104` (polish, magic number): the wave envelope assumes a 2.6 s wave (`var total := 2.6`), but the trader's wave is
  2.2 s (`folk_trades.gd:263 start_wave(2.2)`). At its first frame `total - wave_t` is 0.4 s, so the in-ramp starts at ~90% and the arm
  is nearly up at once. The 0.28 s act crossfade (`folk_actor.gd:154,187` keys `+w`) softens it, but the envelope should read the
  wave's own length: store `wave_len` in `start_wave` and use it here.
- `folk_poses.gd:423-425` (polish): `_wave` does nothing when both hands hold something. The watchman (staff and lantern,
  `folk_stage.gd:100-101`) and every town lamplighter (pole and lantern, `:227-228`) still get `start_wave` and `Trades.greet` from
  `folk_roles.gd:110-113`: a greeting in babble with no gesture at all. A nod (`start_nod`) would fit a full-handed person.
- `folk_poses.gd:12` (polish): `SCALE := 1.1 ## VillagerRig.SCALE` is a copy of `villager_rig.gd:23`. Read `Rig.SCALE` instead, so a
  change to the rig cannot float or sink every seated, kneeling or crouching folk pose (`_crouch :176`, `_kneel :185`, `_sit :195`).
- `folk_poses.gd:94-95`: `"lamp"` is routed to `More.pose`. It is the lamplighter's raised pole, posed at a dark lamp (NPC-7).
- Otherwise clean: every act is a pure function of time with eased weights; no allocation; `_hide`'s `hash(a.id) % 7` is non-negative
  (GDScript `hash` is unsigned 32-bit).

## B5. core/life/wildlife: line-level (life_director, life_group, life_signs, wildlife.gd read in full)
- `life_director.gd:1016-1017` (polish): rain wets `crow, owl, heron, deer, stag, fox, elk, frog, plover, mouse, hare`, but not `boar`, `dog`,
  `cat`, `rat` or `bat`. In a downpour the goats (deer material) and hens (plover) glisten while the pigs (boar), dogs and cats in the
  same street stay dry.
- `life_director.gd:668, 670, 675` (minor risk): five bat swarms keep absolute heights from older layouts: (18, 9.5, 30) by the Keg,
  (-118, 9, 61.5), (119, 5, -77.5), the Ossuary's (-80, 13.6, 234) and (-8, 6.6, 226). Every swarm added since r34 is placed at
  `RL.height_at(...) + offset` (`:672-676`). After the 1.5x spread and the terrain stamp these can sit under ground or float off a roof. Not
  checked in the world.
- `life_director.gd:785-788`: the near-enemy list is rebuilt twice a second from the whole `Groups.ENEMY` group, with no alive or visible test.
  Resting (hidden) camp foes count, which is what keeps foxes and hares near camps on watch "for good" (`:441-444`). That is intended,
  but it is the same uncached scan as pets.gd (B2).
- `life_signs.gd:465-466` vs `:478-480` (polish, comment vs code): "only those within 90 m of the camera are looked at". That holds for the eyes;
  the light fields are checked out to 200 m (`40000.0`).
- `life_signs.gd:164` (polish): every carcass is lifted a fixed 0.34 m whatever the breed (the fen pony is 0.865 of a palfrey, the
  draught 1.14, `horse_db.gd` `size`). The draught's barrel will sink and the pony's float by a few cm.
- `life_signs.gd:268-287`: ravens wheel over every tier 2-3 camp from the build on and never leave, even while the camp stands
  empty between respawns. Whether a camp ever stays cleared was not traced (encounters' slice).
- `life_group.gd`: clean. `put_yaw` (`:244-263`) writes the rows of Basis(UP, yaw) correctly; `commit` sends only changed buffers.

---------------------------------------------------------------------------------------------------------------------------
# COVERAGE TABLE
"Full" means every line was read. "Partial" names the ranges read; the rest needs a sweep by another agent. "No" means opened only
by grep for a specific claim, or not at all. Line counts are from `wc -l`.

| File | Lines | Read in full | One-line verdict |
|---|---|---|---|
| **core/world/mount** | | | |
| horse.gd | 984 | yes | Ride is well engineered. `_yaw` desync snaps on first ride (B1.1); teleports without interp reset (B1.2); fixed +Z whistle spot (NPC-8); stale and duplicated comments |
| horse_bond.gd | 193 | yes | Saddle lantern and barding wound-heal sold, not implemented (NPC-4); every horse "she" |
| horse_db.gd | 27 | yes | Clean data; weir_cob reuses the garron model |
| horse_late.gd | 66 | yes | Clean |
| horse_move.gd | 184 | yes | Clean; `_shoved` never pruned |
| horse_paddock.gd | 109 | yes | Turns the node without `_yaw` (B1.1); per-frame `owned()` and group lookup |
| post_spot.gd | 34 | yes | Clean |
| stables.gd | 145 | yes | Whistle placement (NPC-8), `_restore_left` desync (B1.1), toast omits Weirford, "underground" comment not true |
| courier.gd | 249 | yes | Clean; `finished` signal unused; generous pay (economy) |
| horse_race.gd | 550 | partial: 1-290 | Riderless rivals narrated as a public event (B1.3); "level-enough" is 22 m. Lines 290-550 (gates, finish, purse) not read |
| horse_race_data.gd | 96 | partial: 1-60 | Herald text describes an unstaged crowd; "Edda Marl" rider name |
| horse_race_field.gd | 40 | yes | Rivals are bare horses |
| horse_race_rival.gd | 95 | partial: 1-20 | Header only |
| horse_rig.gd | 466 | no (grep: `clip` branches 124-240) | Five dead `clip != null` branches (B0.1) |
| horse_clips.gd | 470 | partial: 1-40, 88-91 | Whole file dormant: GLB, data file and Blender script missing (B0.1) |
| **ui** | | | |
| horse_panel.gd | 356 | yes | Works; "sprint of 7" wrong; header says three pages, has four |
| **core/world/watch, roam** | | | |
| watch.gd | 403 | partial: 1-60, 143-150, 240-246, 300-306 | Chop-loop swordplay, kneel for death |
| watch_posts.gd | 49 | no | not read |
| roam_events.gd | 334 | partial: 1-130, 263-303 | Lost pilgrim deleted in view (NPC-11) |
| **core/life/folk** | | | |
| folk_stage.gd | 730 | yes | Graybox props, net awning, forge glow from nothing, clone wardrobes, tide-end teleport, comment says twelve |
| folk_actor.gd | 300 | yes | Clean motion; no collision body (NPC-2); unused `SLEEP_R` |
| folk_roles.gd | 393 | yes | Hide-and-seek count never reset (B2.1); mute fiddler and talkers (NPC-1); watchman comment |
| folk_trades.gd | 341 | yes | Hush and shelter work; traders sell nothing; romp chaser slower than runner |
| folk_more.gd | 320 | yes | Lamplighter mimes at dark lamps; endless hammer loop |
| folk_poses.gd | 432 | yes | Clean poses; wave envelope 2.6 vs 2.2; full-handed folk "greet" with no gesture; SCALE copied |
| pets.gd | 461 | yes | Silent barks; dogs ignore the tide; whole-enemy-group scan; cats share roofs; no obstacle ray |
| **core/life/settle** | | | |
| settle_clock.gd | 74 | yes | Clean; its own 1500 s clock vs the village's 600 s (NPC-2); dead `"guard"` |
| settle_crowd.gd | 141 | yes | Exact-twin looks; shepherd as guard (NPC-3) |
| settle_sites.gd | 123 | yes | Only RH_/FM_/LL_ pieces: Weirford and Saltmarket get no crowd |
| settle_hearths.gd | 182 | yes | Graybox logs and pot; chimney "on" tied to named lights |
| settle_stock.gd | 346 | yes | Stand-in meshes (cut deer, boar, 2x plover); flee goal ignores the foe; dead cart branch |
| **core/life/wayfarers** | | | |
| wayfarers.gd | 765 | yes | Good system; lantern AABB is the old Realm's (B4.1); armed patrols flee; unused rng draw |
| wayfarer_db.gd | 111 | yes | Seed overlaps with folk and crowd |
| road_graph.gd | 271 | no | not read |
| **core/life/wildlife** | | | |
| wildlife.gd | 25 | yes | Clean |
| life_director.gd | 1195 | yes | Strong; wet list skips boar, dog, cat; absolute bat heights; elk unconditional on the cut deer body |
| life_group.gd | 314 | yes | Clean |
| life_signs.gd | 588 | yes | Good signs; comment 90 vs 200 m; fixed carcass lift |
| life_beasts.gd | 880 | partial: 1-60 (grep), 600-666 | Stalk and pounce read; rest not read |
| life_birds.gd | 850 | partial (grep only: 64-150, 318, 344-400) | Owl hunt confirmed; rest not read |
| life_reaches.gd | 897 | partial: 28-68 (rosters) | Rosters fit the biomes; rest not read |
| life_kit.gd | 486 | partial: 45-120 (grep), 222-270 | Deer body reused for elk, stag, goat |
| life_beast_mesh.gd | 347 | no (grep: deer() 84-90) | not read |
| life_pet_mesh.gd | 77 | partial: 1-30 | Header |
| life_flock.gd | 353 | no | not read |
| life_pond.gd | 309 | partial (grep: 140-165) | Rain and foe hush confirmed |
| life_place.gd | 401 | no | not read |
| life_marches.gd | 150 | no | not read |
| life_settle.gd | 64 | no | not read |
| life_synth.gd | 392 | partial (function list) | No dog, livestock or fiddle sounds exist |
| life_thin.gd | 23 | no | not read |
| tick_ctx.gd | 17 | no | not read |
| tracks.gd | 120 | no | not read |
| phenomena.gd | 645 | partial (grep: hart 14, 38-98, 468-478) | White hart is the deer body |
| weather.gd | 1139 | no | not read (weather auditor) |
| scape_synth.gd | 917 | no | not read (audio auditor) |
| scape_music.gd | 301 | no | not read (audio auditor) |
| boss_themes.gd | 671 | no | not read (audio auditor) |
| bolt_mesh.gd | 52 | no | not read |
| **core/life/village** | | | |
| village.gd | 820 | partial: 1-80, 455-560, 628-680 | 600 s clock; Hearthward-only danger with global hurry (NPC-2) |
| villager.gd | 1431 | partial: 120-150, 350-380 (+ grep) | Default flee to the Keg; has collision |
| village_cast.gd | 476 | partial: 1-200 | Rich schedules; no sleep phase |
| village_reach_towns.gd | 576 | partial: 1-60, 518-530 | Camped casts never shelter; Burl's absent mare |
| village_shop.gd | 291 | partial: 1-130 | Restock on the 600 s village night |
| village_barks.gd | 167 | partial: 1-40 | Barks react to Wounds and Gloom |
| village_audio.gd | 100 | partial: 1-30 | Anvil, quench, chop, dig, knock; no fiddle |
| village_cast_story.gd, village_cast_travellers.gd, village_cast_wanderer.gd, village_cast_west_marches.gd, village_east_marches.gd, village_bark_db.gd, village_nav.gd, village_props.gd, village_state.gd, village_talk.gd, village_talk_db.gd, village_talk_west_marches.gd | 172 / 85 / 132 / 202 / 209 / 130 / 378 / 778 / 197 / 288 / 521 / 120 | no (quest refs checked by script) | All `q:`/`qd:` refs resolve to defined quests; givers all exist. Otherwise not read |
| villager_rig.gd | 1000 | partial: 23, 84-130 | Seed varies face only (NPC-3) |
| villager_fidgets.gd, villager_forge.gd, villager_idle.gd, villager_mesh.gd, villager_near.gd, villager_point.gd, villager_shadow.gd, villager_tools_extra.gd, villager_wear.gd | 145 / 67 / 143 / 74 / 68 / 49 / 121 / 75 / 50 | no | not read |
| **core/npc** | | | |
| keg_scenes.gd | 469 | partial: 1-40 | Song, dice, argue scenes |
| dwarf_npc.gd | 695 | partial: 1-30 | Header |
| bartender.gd, dwarf_look.gd, dwarf_mesh.gd, dwarf_rig.gd, npc_face.gd, npc_life.gd, npc_voice.gd | 371 / 258 / 537 / 908 / 447 / 594 / 389 | no | not read |
| **core/life secrets, encounters, progression** | 5663 / 5058 / 4421 (77 files) | no | Outside this slice's topic (secrets, combat and progression auditors) |

Totals: read in full about 9,200 lines (29 files); partly read about 4,000 more; about 26,000 lines in core/life and core/npc left for
another sweep. The biggest unread files in the NPC/wildlife topic are villager.gd (1431), weather.gd (1139), villager_rig.gd (1000),
dwarf_rig.gd (908), life_reaches.gd (897), life_beasts.gd (880), life_birds.gd (850), village.gd (rest), village_props.gd (778).

## Memory note
One fact used from the user's memory: Luke's rule "if you say probably it means you haven't looked" (applied throughout).
