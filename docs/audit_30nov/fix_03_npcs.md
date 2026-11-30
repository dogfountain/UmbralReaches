# Fix log 03: NPCs, town life, wildlife, the horse

Fixer for /home/claude/audit_reports/03_npcs_wildlife.md. 30 Nov 2026. Godot was NOT run (another agent owns it): every "done"
below is by reading, `gdparse` (all edited files parse) and `tools/lint.sh`, not by play. Nothing was seen in the game.
Lint before: `calls=528 has_method=231 private_get=38 round_comments=851`, exit 0. Lint after: `calls=493 has_method=208
private_get=37 round_comments=835`, exit 0, no rise in any of my files (the drops are mostly other fixers'). horse.gd was
pushed over the 1000-line rule by this work and brought back to 991 lines by moving the new code into helpers: horse_care.gd
(tack + shy, 79 lines), horse_arrive.gd (landing spot, 77), horse_call.gd (the whistle run, moved as it was, plus the landing, 94).
Lint re-run after the last edit: exit 0, no LINT lines (horse_care.gd's two tick resets use TickPhase.next).

New files: `core/life/folk/trade_spot.gd`, `core/world/mount/horse_care.gd`, `core/world/mount/horse_arrive.gd`,
`core/world/mount/horse_call.gd` (no .uid files: Godot writes them on its next scan). Removed (moved out, not deleted: the tree
is not a git repo): `core/world/mount/horse_clips.gd` (+ .uid) -> `/home/claude/audit_reports/removed_by_fix03/`.
No Blender runs and no new GLBs: every model used is one already in `art/models/props/` (see NPC-6).

## Status per finding

### NPC-1 the mute street: DONE
- `core/life/village/village_audio.gd`: new synthesised kinds `fiddle` (a 6.4 s D-dorian reel phrase, bowed harmonics over an
  open-D drone; `REEL`, `FIDDLE_LEN`), `bark`, `cluck`, `squawk` (hen's alarm), `bleat`, `grunt` (pig). Same path as the anvil:
  GenCache-cached, prewarmed by `VAudio.prewarm()` in the village build (first run synthesises behind the loading screen),
  played through `Sfx.play_stream`.
- Fiddler: `folk_roles.gd _fiddler` plays a phrase after a phrase while the bow is up (phase > 0.8, not in the last half phrase
  of the 42 s set), within 40 m of the camera, hushed by a foe/fright, each town's fiddler pitched by a hash of its group.
- Talkers: `folk_roles.gd _talker` babbles on the speaker's turn (`Trades.babble`, stress 0.6, -12 dB; babble's own 18 m and
  2.6-6.5 s gaps apply).
- Dogs: `pets.gd` BARK state plays `bark` each 0.6-1.3 s per dog within 45 m (head position, pitch per dog).
- Stock: `settle_stock.gd _voice`: a call every few seconds per beast (hen 5-16 s, goat 12-32, pig 6-18; slower asleep; goats and
  pigs silent asleep), within 26 m; an alarm call (squawk/bleat/grunt) the moment it bolts.
- `art/audio/life/` not touched (no file writes from Godot); the new sounds are in code like the village's own.

### NPC-2 three systems, two clocks, three danger rules, no collision: DONE (one Needs: the clock under the Living Night)
- One clock: `village.gd _process`/`_build` read the night clock (`Reg.clock * CYCLE`) whenever `time_scale == 1.0`; tests that
  set `time_scale`/`clock` (village_test, quest tests) still drive their own. `nights` counts the night clock's turns; the lamps'
  fuel burns over the real night (`dt = delta * CYCLE / NIGHT_LEN`). Phases are village_cast.gd PHASES (0 / 0.12 / 0.55 / 0.66),
  now on the same 0..1 as the folk (GATHER 0.55 matches "midnight").
- Danger per person: `village.gd _danger_now()` (each second): a villager is in danger when an alive, visible foe (FoeIndex:
  awake ones + resting ones within 60 m of the camera) is within `DANGER_R` 30 m of HIM, or a fight was within `FRIGHT_R` 12 m in
  the last 4 s; only those are re-routed and hurried (`routine_for(id, hot)`). The tide still sends everyone (`mode` "danger").
  It was: foes only within 30 m of Hearthward's green, and the hurry 1.9 set on every villager in the Realm.
- Camped casts take cover: `villager.gd setup` gives anyone with `shelter` (and not `fearless`) a flee routine to their own door
  (`{"hide": "@home"}`); `village_reach_towns.gd cast()` keeps `fearless` only for Coyle and Fenn and sets `shelter` for the rest;
  `village_cast_west_marches.gd cast()` keeps Cassel fearless (`WATCH`) and shelters the rest of Weirford.
- One rain rule: `settle_clock.gd wet(rain, was)` (RAIN_IN 0.5 / RAIN_OUT 0.3 on `night_registry.rain`) read by the village (`_mode_now`,
  also takes a test's injected front so quest_test's rain check stands), the folk and crowd (`folk_trades.gd routine`: in at the inn or
  home with tag RAIN, out again when it eases; not at sleep hours; a person in from the rain who is now abed is handed to SLEEP),
  and the wayfarers (`wayfarers.gd _raining`: hurry x1.2, rests halved).
- Collision: `folk_actor.gd` gives every folk/crowd person the villager's capsule (`AnimatableBody3D` on PROPS, radius 0.24/0.18,
  height = head top); `hold(true)` disables it (process_mode DISABLED: removed from physics) so a doorway is not blocked.

### NPC-3 one wardrobe, twins, the shepherd guard: DONE
- `settle_crowd.gd`: `ORDER` (h, reedholm, fallowmere, lastlight, weirford), `index(sid)`, `DRESS` per town (cloth/cloth2/hats/
  hair: Reedholm greens and grey-blues with brims, Fallowmere wheat and ochre with kerchiefs, Lastlight madder and grey with hoods,
  Weirford woad and slate with caps) and `dress(look, sid, salt)`: re-dyes and moves the seed into the settlement's band.
  Every crowd look goes through it; reused folk looks get `+REUSE` (80) so the crowd porter and children are no longer the folk's
  exact twins (seeds 9104/9111/9112 were reused unchanged); the kneeler is no longer the graves' mourner (own seed, sex by town).
- Guard: new `"guard"` look (the Watch's COAT colours, cap, sword, lantern) and role; `folk_more.gd _guard` (a beat between his two
  points, lantern raised at each end); `folk_trades.gd BRAVE` and `settle_clock.gd WATCH` include it.
- Towns' folk: `folk_stage.gd _town_defs` dresses every role with `Crowd.dress(look, tid)` and picks the role set by the town's own
  number (`(Crowd.index(tid) - 1) % 3`), not `abs(hash(tid)) % 3` (the auditor's claim that reedholm and fallowmere collide under
  djb2 was not checked by running; the code no longer depends on it either way).
- Seed bands (documented in settle_crowd.gd): folk 9101-9166 (+1000 per town), crowd 9201-9208 (+1000 per settlement, +80 reuse),
  race riders 9351-9353, road people +5000 (`wayfarer_db.gd SEED_BAND`, applied in `rig_look`): the watchman/patrol-leader 9121 clash
  and the peddler/trader 9201 clash are gone. (First run after this builds those rigs' meshes once; GenCache after.)

### NPC-4 tack that did nothing: DONE (see also "lantern mesh" below)
- `core/world/mount/horse_care.gd tick` (called from `horse.gd drive` while ridden): lantern takes back a third of each tick's Gloom
  rise when the rise is no more than 3x the dark/rift rate (a spell's cost is left alone): "a third slower"; barding mends 0.6
  Wounds/s through `vitals.mend`, paid every 0.3 Wounds. Tack read once a second (TickPhase).
- The lantern mesh: the auditor said none shows it. Checked `tools/blender/horse_tack.py:225-241`: every horse's tack already hangs
  a lantern (`lan_*` parts on the `lantern` bone, merged into each glb's one `horse` mesh) and the emission atlas lights it on every
  horse, bought or not. Not changed (see Needs).

### NPC-5 Living Night empties the towns and stops the clock: DONE in my files; the clock is a Need
- folk_stage.gd, pets.gd, settle_stock.gd, settle_hearths.gd no longer hide or sleep anything on `Reg.enabled`, and all build
  regardless of it. With it off the stage THINS: every other crowd person (hash parity) stays in and people wake at 55 m, not 80
  (`THIN_WAKE`). Cost, not content.
- The clock: it stops because `core/world/night_life/moon_course.gd:73-80` advances `Reg.clock` only while `Reg.enabled`: not my
  file (Needs). Until that changes the routines freeze with the setting off (consistently now, the village included).
- Honest tooltip for the UI fixer (Graphics > Living Night), true once moon_course lets the clock run:
  "The moon's course and the eclipse, lit windows, far landmark lights, moths and drifting mist. Off saves frame time: those go,
  and the towns' crowds thin (fewer passers-by, who appear nearer). The people at their work, the animals and the night's hours stay."
  If moon_course is not changed, add: "The night's clock stops while it is off."

### NPC-6 stand-in livestock, graybox market and smithy, no cart: DONE (models built in code / reused; cart removed); elk and hart: Luke
- Livestock: built, not removed. `core/life/wildlife/life_pet_mesh.gd hen()/goat()/pig()` (lofted like the dog and cat, same part
  ids, so the creature shader walks them), registered in `life_kit.gd` RIG/LOOK, cache keyed on life_pet_mesh.gd. Why code and not a
  Blender GLB: the creature shader animates from part ids in UV2 per vertex (life_kit.gd header); the pets that pass the bar are built
  this way; a GLB would need the same per-vertex ids. No rejected asset is used: `settle_stock.gd` no longer reads plover/deer/boar
  (`MESH` removed, `SCALE` 1). A hen's wings stay folded (custom x = 0) and half spread only as she bolts.
- Stalls: `folk_stage.gd _stall` sets the square's modelled stall (`market_stall_a/b/c.glb`, props_market.py: front on +z, the trader
  between the plank back and the counter), with two `_solid` boxes (counter, back) on PROPS. The net awning is gone from stalls (the net
  stays only over the net-mender's knees).
- Smithy: `_anvil` places works_smithy.glb's Anvil parts crosswise in front of the smith and its Hearth at his back (or the first clear
  side: capsule tests), solid boxes for both, and a forge fire on the hearth (coal bed, two cards of `world/brazier_flame.gdshader`,
  sparks). Logs to sit on: `camp_log.glb` (folk_stage `_log`, settle_hearths `_ring`; seat height 0.4 to match its 0.38 m top).
  Washer's tub: `trough.glb`. Woodcutter: firewood.glb pile beside the block (the block itself stays a bark cylinder: it IS an upright log).
- Cart: the dead branch is removed from settle_stock.gd (`settle_cart.glb` never existed; a cart rolling with nobody at the shafts is
  not one to make). A carter pulling `handcart.glb` is listed under NPC-15 as not done.
- Great Elk and white hart still use the deer body (`life_director.gd:125`, `phenomena.gd:471`): the auditor says ask Luke; not changed.

### NPC-7 pantomime trades: DONE
- Traders sell: `trade_spot.gd` (Interactable child; [E] Trade -> story director `open_shop(who, npc)`; ignores sight over the
  counter; hidden with the person). `village_shop.gd` MERCHANTS/`STALL_GOODS` for `stall_<h|reedholm|fallowmere|lastlight>_<0|1>` and
  `peddler`: food that mends Wounds (`mend`) or eases Gloom (`ease`) at once (`_eat`), and the valley's materials; `goods_of(who)`.
  The crowd's trader keeps calling and waving.
- Peddlers: `wayfarers.gd _person` hangs a TradeSpot on the first person of a peddler party; a peddler who greets the wanderer halts 8 s.
- Lamplighter: `folk_more.gd _lamps` trims LIT lamps (pole raised 5 s) and only holds his lantern up to a dark one for 2.5 s; he never
  lights one (lamps are the wanderer's to kindle, DECISIONS 7 Nov). He gets the lamp nodes (`lamp_nodes`) to read `lit`.
- Forge glow from nothing: the FIRE row now stands on the visible hearth fire and is switched off with it whenever the smith is not
  at work (`_forge_step`: held, away, gather, sleep, tide).

### NPC-8 whistle placement: DONE
- `horse_arrive.gd spot()` + `horse_call.gd land()`: 3.2/4.6 m from her, first only spots outside the camera frustum (beside and
  behind her as the camera looks), then a 12-point ring; ground within 2 m of hers, not water, fore/hind ground within 0.6 m, two
  capsules (r 0.42, h 1.3, x scale) clear of WORLD|PROPS, a clear chest-height line to her; the horse faces her
  (`Horse.face`), interpolation reset. Used by `stables._bring_behind` (far whistle) and the stuck run (`give_up`); a toast when
  nothing fits. Facing comes from the camera (or her Visual), never the Player root.

### NPC-9 NPCs ignore violence: DONE
- Folk/crowd: `folk_stage.gd` listens to `combat_damage` (at the blow), `skill_cast` and `player_hurt` (at the wanderer), `enemy_killed`
  (at the fallen) -> `ctx.fright` for 3 s; `folk_trades.gd _foe_state` answers it as a foe at 20 m (hush, look at it) and 8 m (the
  timid run in at their door; out again 6 s after it is gone).
- Named cast: `village.gd` takes blows, hurts and kills (NOT spells: a spell sent quest givers into the Keg for 40-70 s; that would
  block talk) as 4 s frights within 12 m of a villager -> his flee routine.
- Keg: `keg_scenes.gd _fight_at`: a blow or the wanderer hurt within 18 m of the room stops the scene, the free patrons look toward
  it for 1.6 s, no new scene for 20 s.
- Dogs bark at foes as before (now heard); stock flee as before.

### NPC-10 horse inert / no Lastlight horse: DONE
- Shy: `horse_care.gd` (foe alive and visible within 6 m at trot or slower, 4 Hz; or the tide rising while ridden): head thrown up,
  snort, speed capped at a walk for 1.5 s, 6 s cooldown.
- Lastlight: `stables.gd _lastlight` puts a rail on the first clear spot round `ll_stable` (capsule tests; 1.5 m off every
  Lastlight walk) with a `PostSpot` of breed `ANY` ("Tend your horse": the stable panel for the horse you ride or last rode), and Burl's
  mare (a garron coat, `Horse.kept`: not for sale, not interactable, not in group `horse`; she strolls the rail). The rail is not in
  group `hitching_post` (the map's note there says horses are sold). Burl's two lines that put her "in the stall" now say "at the rail"
  (`village_reach_towns.gd` CONV data).
- Toast: lists every post's `where` from DB.ORDER (Weirford included).

### NPC-11 pop-ins: folk DONE; the lost pilgrim is a Need
- `folk_stage.gd _end_alarm`: those who fled come out of the door they went in by and walk back (`away`) where their mark is in
  view; out of view they are set on their marks. Sleepers and the rain-sheltered stay in (they were all un-held before).
- `core/world/roam/roam_events.gd` (the pilgrim's walk and queue_free): not mine (Needs).

### NPC-12 the inn and the Keg never fill: PARTLY
- `keg_scenes.gd busy` (0..1 of six Hearthward folk in at the Keg's door for the gather): a scene comes up to twice as soon and the
  song is up to 3 dB louder.
- Extra standing patrons at the bar rail need `core/world/tavern.gd` (its PATRONS table): not mine (Needs). Lastlight's inn: no
  interior to fill (not done).

### NPC-13 wayfarers' town table: DONE
- `wayfarers.gd towns()/town_edge()`: the Far Reaches' towns from `reach_towns_plan.gd TOWNS` (centre `c`, reach `r`); the copy is
  gone. Effect on which road node becomes each edge haven was not seen (Godot not run).

### NPC-14 loose threads
- life_census counting the story's `Wayfarer`: `zz/life_census.gd` is an existing zz tool, not a new test: Needs (zz owner).
- `signal finished`: courier.gd removed (no listener, zz included); horse_race.gd removed and replaced by `cheer_until`.
- Mount ward chime: DONE (`Sfx.chime("mount")`, the weather seat's mount_saddle cue).
- Watchmen's chop swordplay (`core/world/watch/watch.gd`): not mine (Needs).
- docs/r39/folk_and_animals.md (fox body, three dogs): docs not mine (Needs). pets.gd header now says four dogs.
- `"guard"` role: now real (NPC-3).

### NPC-15 gaps (Luke's call under pillar 4)
- Far crowd: DONE in part: `folk_stage.gd _far_lamps/_far_step`: every lantern-bearer (watchman, lamplighters, guards) is a warm
  point past the rigs' fade (wayfarer_lamp.gdshader, near 50-66 m, out to 340 m), one MultiMesh, interpolation off, the Realm's box.
- Roads carry people only (carts, led/ridden horses): NOT done: a led pack pony is a skinned horse per party (30 bones posed); a carter
  pulling handcart.glb is a new folk role. Both are content/cost calls for Luke.
- The howl that never pays off (a seen wolf): NOT done: DECISIONS 16 Nov says "No new ground beasts". Luke's call.
- No day in a life (named cast has no SLEEP phase): NOT done: needs schedule authoring for ~85 named people; with the village on the
  night clock their "late" phase (0.66-1.0) now overlaps the folk's sleep (0.72-0.97). Luke's call.

### B0 / B1 the horse (line level)
- B0.1 horse_clips.gd: DONE (removed after `code_graph who`: horse_rig.gd was the only user; GLB, data file and Blender script do not
  exist). horse_rig.gd's preload, `clip` var, setup and four `clip != null` branches removed.
- B1.1 stale `_yaw`: DONE (`mount()` reads it; `Horse.face(yaw)` used by stables `_restore_left`, the landing and the paddock).
- B1.2 teleports with interpolation: DONE (`land`, `_restore_left`, the AIR_MAX set-down reset it).
- horse.gd:121 and ui/horse_panel.gd:189 "sprint 7" (also UI-33): DONE: `Horse.sprint_words(tree)` reads `Player.sprint_speed`
  (7.5, player.gd:18).
- horse.gd AIR_MAX comment vs code: DONE in code (`_air_from` x,y,z kept at take-off/hop/fall; set back there).
- horse.gd:436 stale comment, :652 duplicate comment: DONE. `_trampled` and horse_move `_shoved` pruned: DONE.
- horse.gd:321 boss balk is a toast: NOT changed (no rear clip exists; the shy is the only procedural reaction).
- horse_paddock per-frame owned() and group lookup: DONE (owned once a second, player kept).
- stables "not underground": DONE (refused more than 6 m below `RealmLand.height_at`). Toast: DONE.
- B1.3 the race: DONE: riders (`horse_race_field.gd`, villager rigs seeded 9351-9353, seated by `Horse.seat_rider`, posed astride
  8 Hz while near), watchers (`folk_stage.gd _race_step`: up to 8 Hearthward folk within 120 m walk to a crescent behind the line and
  cheer the finish; then walk back), Fennick at the rail (`village_cast.gd` "race" routine at `reed_garden`, chosen by
  `village.routine_for` while `HorseRace.line_at` is set). Herald/result lines rewritten to what is staged.
- "Edda Marl" and other valley names in the rider pool: DONE (RIDERS_M / RIDERS_F).
- horse_race "level-enough" comment: DONE (says what is tested). horse_panel header: DONE. horse_bond "she": DONE (GELDINGS).
- courier pay vs horse price: economy (noted by the auditor for that seat); not changed.

### B2 folk (line level)
- B2.1 hide-and-seek count never reset: DONE (`g.count = 0` when seek begins; unused `g.found` removed).
- Watchman "stops at the braziers": DONE (comment fixed: the braziers are inside his ring).
- Sweeper always faces south: DONE (`_sweep_face`: out from the nearest door within 6 m; `_sweeper` reads its def's face).
- Romp chaser slower than runner: DONE (chaser 2.9, runner 2.7).
- folk_actor `SLEEP_R` unused: DONE (removed). folk_stage "Twelve": DONE (thirteen).
- Lamplighter start inside a wall: DONE (`_free_spot` by his first lamp).
- Smith hammering all night: DONE (`folk_more.gd _smith`: 6 s heat at the hearth, 16 s blows, a quench with hiss and steam, 9 s rest).
- Dogs sit on the empty green in the tide: DONE (they hide at the Keg in the tide too).
- pets `_watch` over the whole foe group, corpses and unseen foes: DONE (FoeIndex per dog, alive and visible only).
- Cats share two roofs; fixed leap: DONE (three roofs, never a taken one, leap time/arc from the gap, none past 9 m).
- Dogs walk through walls: DONE (a chest-height ray ahead on the physics tick turns the dog along the wall for a moment).
- folk_poses wave envelope 2.6 vs 2.2: DONE (`wave_len`). Full-handed folk greet with no gesture: DONE (a nod). SCALE copy: DONE
  (`Rig.SCALE`). "lamp" pose: now only for lit lamps.

### B3 settle (line level)
- Flee goal ignores the foe: DONE (away from the foe; stands there facing it while scared; no ping-pong).
- No keep-apart: DONE (`_apart`, per pen). Goats and pigs never sleep: DONE (all ROOST at sleep hours; head down).
- No-op add: DONE. Dead cart branch: DONE (removed).
- Chimney "on" only by named lights: DONE (no lights: the house's own bedtime via `Clock.lit`).
- Graybox fire seats and pot: DONE (camp_log seats; no ground pot beside Hearthward's brazier).
- Weirford and Saltmarket have no site: Weirford DONE (`settle_sites.gd weirford()` from its walk nodes: doors, inn, well, square,
  strolls, hauls; no stalls, pens or guard; nearest lit fire as its fire); Saltmarket NOT done (its places are in
  realm_pois_east_marches.gd's hamlet, not mine).

### B4 wayfarers (line level)
- B4.1 lantern box: DONE (RealmLayout.BOUNDS x -80..240 m). Armed patrols flee inside 9 m: DONE (a stand party stands while the foe is
  near). Bare `_rng.randf()`: DONE (removed; departures reshuffle once). Peddlers: DONE. Town table: DONE. Seed overlaps: DONE.
- Greetings carry no rumour or directions: NOT done (NPC voices stay babble by Luke's rule; a subtitle line per party is content).

### B5 wildlife (line level)
- Wet list skips boar/dog/cat: DONE (`WET_KINDS` adds boar, dog, cat, hen, goat, pig; not the crypt's rats, not the bats' orbit shader).
- Absolute bat heights: DONE for the Keg and the two old-valley swarms (`_above`: at least 5-6 m over today's ground). The two
  Ossuary swarms kept absolute (the hall stands in its quarried pit, below the land's height there). Floating not checked in the world.
- Near-enemy list from the whole group: DONE (FoeIndex.around, same set filtered by 130 m).
- life_signs comment 90 vs 200 m: DONE. Carcass lift per breed: DONE (0.34 x the breed's `size`).
- Ravens over camps between respawns: not traced (encounters' slice); not changed.

### From the coordinator / other seats
- UI-33 (horse_panel "sprint of 7"): DONE (above).
- Systems seat (fix_11, SYS-8): `village_shop.gd _restock` now keys on the saved night (`Days.current()`, night_no) and the sold-out text
  says "until the next night (make camp at a fire)"; the Keg's ale and Lastlight's ale cost 4 ash (were 1); the stall foods were priced
  at 3-5 to match. `hearth.shards_supported()` call dropped from village_shop.gd (smelt row always offered).
- Weather/audio seat (fix_09): `life_pond.gd` frogs x `WxState.life("frogs")`: DONE; `life_synth.gd loop_end` from
  `get_length() * mix_rate`: DONE; ward chime in my files: the only one was horse.gd's mount, now `Sfx.chime("mount", ...)`.

## Needs from others

- **night_life owner (core/world/night_life/moon_course.gd:73-80)**: advance `Reg.clock` whether or not `Reg.enabled`, so turning the
  Living Night off does not stop the night's hours (NPC-5). Also check that `weather_life.gd` still publishes `Reg.rain` with it off
  (the one rain rule reads it).
- **UI/settings fixer (ui/settings_menu.gd:228)**: the Living Night tooltip text (NPC-5 above).
- **night_warm owner (core/world/night_life/night_warm.gd)**: show the new creature kinds once behind the loading cover like the dog
  and cat ("hen", "goat", "pig" in its kind list) and folk_stage.gd's `coal_material()` / `flame_material()` (the forge fire).
- **roam owner (core/world/roam/roam_events.gd:270-294)**: the found lost pilgrim walks 40 m straight and is freed 20 s later in view
  (NPC-11): walk her to the nearest wayfarer haven and free her only out of view.
- **tavern owner (core/world/tavern.gd PATRONS)**: two or three standing patrons at the Keg's bar rail that appear at the gather hour
  (keg_scenes.gd `busy` is there to read) (NPC-12).
- **watch owner (core/world/watch/watch.gd:3, 243-244, 304)**: the Kindled Watch fights with the woodcutter's chop and "falls" by
  kneeling (NPC-14).
- **zz owner (zz/life_census.gd:80-81)**: group "wayfarer" is the story's map-trail node (`core/story/wayfarer.gd`, extends Node):
  `(v as Node3D).global_position` is a null access once the story director is up; count `Wayfarers.parties` instead.
- **docs**: `docs/world_aaa/animation_plan.md` still names horse_clips.gd; `docs/r39/folk_and_animals.md` says three dogs on the fox
  body; `docs/DECISIONS.md` could record: village on the night clock (village nights now 1500 s), shelter rule, stock in their own
  meshes, the race staged.
- **art**: the horse lantern's glass glows on every horse (emission atlas). To show the Saddle lantern lit only when bought, the
  lantern needs its own surface or an emission mask.
- **Saltmarket's places** (realm_pois_east_marches.gd hamlet owner): a site in settle_sites.gd's shape so its crowd, washer and
  children exist (B3).
- **Luke**: the Great Elk and the white hart on the cut deer body (NPC-6); a seen wolf against "no new ground beasts" (NPC-15);
  carters, led horses and a sleep phase for the named cast (NPC-15).
- **progression (hearth.gd)**: already moved its night-ward to `Days.current()` (fix_11); `Village.nights` now counts 1500 s nights.

## Tests to run (from code_graph impact)

World-free first: `night_life_test` (folk defs, warm list: folk_stage.gd and pets.gd are in it; trade_spot.gd makes no
material), `interp_audit_test` (the new FarLanterns MultiMesh sets the mode OFF on the next line), `foley_test`, `hearth_test`
(shop rows), `clock_test`, `sound_rework_test`, `staff_sfx_test`, `enemy_audio_test`, `weather_audio_fix_test`.
Then the world tests that reach these files: `village_test` (clock driven by time_scale, routines, flee), `quest_test` (tide
danger, rain mode with the injected front, ale/rumour), `towns_test` (merchants' goods, town casts' shelter), `life_test`,
`living_realm_test` (wayfarers, wildlife), `world_react_test`, `world_sound_test`, `world_weather_test` (life_pond, wet list),
`ride_sync_test`, `horse_course_test`, `horse_walls_test`, `r36_world_test`, `story_test`, `guide_test`, `opening_test`,
`quests_r33_test`, `quests_r34_test`, `quests_r38_test`, `placement_test`, `placement_cache_test`, `nav_test`, `world_poi_test`,
`persist_test`, `session_state_test`, `spawns_test` (stables), `world_map_test` (posts and pins), `talk_frame_test`.
Risks to watch in those runs (by reading, not seen): `towns_test` (the towns' named people now take cover at their own door when a
foe is within 30 m of them or the tide is up); `quest_test` `_life` (the tide still sends Hearthward's people to the Keg; danger is
now also per person); `village_test` routines (the clock follows the night clock whenever `time_scale` is 1).

## What to look at in the game (night clock: 0 = dusk; WORK to 0.55 = 825 s, GATHER to 0.72 = 1080 s, SLEEP to 0.97; children in at 0.48)

- Hearthward, the Keg's step (17.6, 20.0): the fiddler (2.9 m east of it) is heard while he bows; the couple on the logs by the green's
  west (-8, 34) are heard on their turns; the logs are camp logs now; the dogs bark (audibly) at a foe; in the Gloom tide the dogs run
  for the Keg with their people; at the tide's end people come out of the Keg's door and walk back (not pop onto their marks).
- Hearthward green stalls (east of green_e, and south-east of the Keg): modelled stalls; [E] Trade at the counter; bread/broth work.
- Fire a spell or fight on the green: the folk within 20 m fall quiet and look, within 8 m the timid run in; Hild and the others go to
  cover only for blows/hurts/kills within 12 m. Fight at the Keg's door: the song stops and the patrons look.
- Any reach town: no two towns' folk dressed alike; the town sweeper sweeps out from a door; the smith turns to a lit hearth, hammers,
  quenches (hiss), rests; his forge goes dark at the gather and at night; the lamplighter trims only lit lamps.
- Lastlight (483.75, 64.75): the guard on the watch's beat with a lantern (not a shepherd); a rail near the stable door (473, 81) with
  Burl's mare and "Tend your horse"; the town's people take cover at their doors from a foe or the tide; Coyle and Fenn stand.
- Fallowmere fold (about -255, 442): hens, goats and pigs in their own bodies; they keep apart, call, bolt away from a foe and stand
  facing it; at sleep hours all settle.
- Weirford (-303, 86.5): a washer at the well, porters, two children, strollers (new).
- From a road at night, look at a town 100-300 m off: lantern points where the watch and lamplighters are.
- Ride and whistle (H) facing north, south, beside a wall or in trees: the horse comes beside and a little behind, out of view, facing
  you, never inside a trunk; mount at once: no snap of heading. Whistle in the Ossuary's halls: refused.
- Ride at a walk past a foe within 6 m, or when the tide rises: the head goes up, a snort, a second and a half at a walk.
- Buy the Saddle lantern: ride in the dark and watch the Gloom bar fill a third slower; Barding: Wounds close slowly while riding.
- Race at the Hearthward rail (22, 46): three rivals with riders; up to eight folk come to stand behind the line and cheer you home;
  Fennick at the garden by the rail.
- Turn Living Night off: the towns keep their people (fewer passers-by, appearing nearer); the clock stops until moon_course changes.
