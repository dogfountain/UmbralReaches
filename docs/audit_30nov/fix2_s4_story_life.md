# Fix 2 / S4: story and life (encounters, secrets, progression fx, creature rig)

Fixer S4. Worktree /home/claude/wt_code (fix/round2). Godot and Blender were NOT run; nothing committed. Every .gd I own
passes `gdparse`; each change was also checked by hand for the typed-GDScript traps in the brief. `tools/lint.sh`: no
LINT line in my files (the one LINT line is core/world/roam/roam_events.gd, another fixer's). My files' counts went down
(has_method/string call/private get removed from elite_old_sunk, variants, ember_cinders).

Scope note: the s4 list holds no core/story files (all 33 are core/life/**), so the quest unlock trees were not mine to
change; I checked the encounters and secrets against the acts and the story's canon instead (bells, the Order, the fen rite).

## Files

All 33 read in full, every line:
core/life/encounters: ambush_prep, ambush_sites, bounty_post, danger_watch, elite_answerer, elite_briar_hart,
elite_brine_wife, elite_cinder_cantor, elite_kit, elite_lisle, elite_old_sunk, elite_root_wife, elite_siege_captain,
elite_south_marches, encounters, gear_gap, staging, variants.
core/life/progression/fx: ember_cinders, rift_rend.
core/life/secrets: site_breath, site_company, site_doubled_realm, site_east_marches, site_glade, site_rim, site_sky_chain,
site_star_crater, site_threshold, site_upward_falls, site_west_marches, touch.
core/life/wildlife/creature_rig.gdshaderinc.
Read for context only (not edited): elites.gd 1-105, tiers.gd pools/variants, guardians.scale_summoned, BossKit
zone/summon_spread, CombatState.deal, Enemy.take_hit/special_tell, State.cache, pages.gd TEXTS/VERB_GATE.

## Findings

Fixed: 26. Not fixed: 4.

| # | file:line | Problem | Status |
|---|---|---|---|
| 1 | elite_brine_wife:40, elite_siege_captain:124, elite_old_sunk:157 | Husks wear the clip rig (husk `_fit_aaa`), so `_rig is HunchRig` was false: the Brine Burst and Siege Hammer tells never posed the body; Old Sunk used a has_method/string call | DONE: `special_tell(&"slam", tell)` (typed, any rig) |
| 2 | elite_root_wife:37 | Root Snare: she stood through the 1 s tell with no pose | DONE: `special_tell(&"slam", SNARE_TELL)` |
| 3 | elite_siege_captain:115 | Conscripts never scaled to tier: tier-0 wretches beside a tiered captain | DONE: `Guardians.scale_summoned([a], tier, "wretch")` |
| 4 | elite_answerer:120 | "Calls two drowned" (header and elites.gd trait), but the Well has no regional look: plain wretches rose | DONE: `Variants.pre/dress(m, "drowned")` before scaling |
| 5 | site_rim:132 (bells coffer) | The piece is built round the old chasm then moved Endgame.O east; the opened lid was set by `global_transform` from build-time points, so it flew 464 m west when the coffer was taken | DONE: node-local `transform` |
| 6 | site_rim:164 strike() | Striking a bell mid-swing started from the tilted pose and two tweens fought: the bell crept off its rest | DONE: rest kept in meta, last swing killed |
| 7 | site_rim:337 | The Founder's strongbox looked the same opened as shut (`opened` was `pass`) | DONE: hinged lid, opens on take and on load (sync) |
| 8 | site_doubled_realm:357 | Corvin's lamp-box had no mesh: a prompt in the air; VERB_GATE says it hangs out of reach for the Tether | DONE: iron arm off the lamp-post, box hung over the water 3.1 m out; hides when taken |
| 9 | site_doubled_realm:24 | Ninth Rank unsolvable but by trial: "Old Tam the carter" read as the one who walked furthest; nothing said who waited longest | DONE: "Old Tam, who waited ninety winters", "Ilse, who walked here from the West Gate"; prompt "Light the lamp on the grave of ..." (order unchanged) |
| 10 | site_doubled_realm:5 | Header said a bench 3 m high; the code builds a 6.6 m stack of offcuts in the pit | DONE (comment) |
| 11 | site_west_marches:110 | Aldith's box had no mesh: the prompt hung over bare flags | DONE: box with hinged lid, opens on take/load |
| 12 | site_west_marches:4 | Header "stepping slabs"; it is one sunk ramp | DONE (comment) |
| 13 | site_east_marches:104 | Boat-house oil-chest: `opened` empty, so it showed as taken only after a reload; VERB_GATE says "lashed ... with wet rope" but there was no rope | DONE: two rope lashings, one `look` used for open and sync |
| 14 | site_east_marches:146 | Salt-vault valve wheels built and never moved (`wheels` unused) | DONE: a turned wheel turns a quarter round; a wrong valve springs them all back; sync holds it |
| 15 | site_east_marches:12 | Header "State: open.boathouse? no: ..." and "the boat-keeper's tin" (no tin) | DONE (comment) |
| 16 | site_upward_falls:46 | The lid turned about its own middle and slid along world z: its back edge sank into the case | DONE: hinged at its back bottom edge in the case's frame |
| 17 | site_upward_falls:12,19 | Stale "for the lead (wiring, after merging)" note; empty `release()` no one calls | DONE: removed |
| 18 | site_company:47 | A Timer read three codex entries every second for the rest of the game | DONE: stops once the stone has opened; taking the offering now hides the glint too |
| 19 | site_glade:185 | `_flat()` never called | DONE: removed |
| 20 | site_star_crater:167 | Lid opened via local `transform` though placed by global | DONE: `global_transform` (same frame as Kit.mi) |
| 21 | site_breath:4 | Header "eleven winters"; his slate says nine | DONE (comment) |
| 22 | variants.gd:84 dress() | `get("_rig")`, `get("_flesh")`, `has_method/call("set_flesh")`, `rig.call("socket")` | DONE: typed through Enemy (all 7 callers and the tests pass Enemies); freed flesh entries skipped safely |
| 23 | staging.gd:255, :105 | `dict.get(key) as Enemy` on a freed guardian is a runtime cast error | DONE: `is_instance_valid` first |
| 24 | ember_cinders:89 | Wide Ember hit with a bare string `take_hit`: no crits, Sundered, damage feed, no aggro on the wanderer | DONE: `CombatState.strike(e, dmg, &"ember", player)`; Rift Rend now credits the wanderer too; both stop ticking once spent |
| 25 | ambush_sites:280 line() | Banner lines named foes that never lie in ambush (tollmen, the choir) or that are not there (scarecrows); "cover", the commonest reason, had no line | DONE: bell_track, nave_track, fallow_way reworded; "They were waiting in the undergrowth." |
| 26 | ambush_sites:258 fixed_spot | Ground read from 90 m: a bridge's arch or gate vault counted as the way (plan() reads from just over the ground) | DONE (see Needs: director.gd:445 does the same) |
| 27 | danger_watch:7 | Its 1 s tick did not take its own phase | DONE: `3.0 + TickPhase.first(self, 1.0)` |
| 28 | creature_rig.gdshaderinc:76 | `smoothstep(kn.x + 0.05, kn.x - 0.05, p.y)`: edge0 > edge1 is undefined in GLSL | DONE: `1.0 - smoothstep(lo, hi, p.y)` |
| 29 | elite_siege_captain:9 | Haunt comment disagreed with elites.gd "where" | DONE (comment) |
| 30 | site_east_marches:66 / player | The boat-house may sit 6 m under water and its log 4 m down: "wade in" works only because the wanderer walks the bed (no swimming) | NOT DONE: needs a windowed look to judge |
| 31 | squashed caches (nook, boat-house oil-chest `scale y 0.4`) | A taken chest squashes flat: reads cheap | NOT DONE: wants lid models (art) |
| 32 | site_breath:150 | "The small red light you see from the Crossing": the light fades out at 140 m; could not measure the Crossing's distance without the scene | NOT DONE: needs a windowed check |
| 33 | elites.gd siege_captain note "Do not let him be alone" | Reads opposite to the mechanic (he calls conscripts when alone) | NOT DONE: not my file (see Needs) |

## Needs from others

- core/life/secrets/pages.gd VERB_GATE (owner of pages.gd): `"corvin_sluice"` text -> `"Corvin's lamp-box hangs off the
  lamp-post's arm, out over the water. A thrown chain could fetch it."` (there is no sluice gate; the box now hangs there).
- core/life/encounters/director.gd:445 (encounters owner): `var g := _ground_at(Vector3(c.x, 0, c.y), 90.0)` ->
  `_ground_at(Vector3(c.x, 0, c.y), RealmLand.height_at(c.x, c.y) + 3.0)`, as fixed_spot and plan() now read the way.
- core/life/encounters/elites.gd (encounters owner): siege_captain note "Do not let him be alone." -> "Cut down what he
  calls, or he calls again." ; lisle: region "barrows" and "where" "the fen descent" disagree, check which is meant.
- core/player/robe_skin.gdshader:199 (wanderer owner, optional): the same reversed `smoothstep(hp.y + 0.14, hp.y - 0.02, Q.y)`
  -> `1.0 - smoothstep(hp.y - 0.02, hp.y + 0.14, Q.y)`.

## Tests to run

encounters_test (variants dress, elites), spawns_test and placement_cache_test (ambush_sites), places_r34_test (Ninth Rank
order, Corvin's cache), secrets_test (bells, spill strongbox, bridge), secret_expansion_test, star_crater_test,
upward_falls_quest_test, sky_chain_quest_test, progression_test and skill_compile (ember_cinders, rift_rend),
enemies_r34_test, boss_test, session_state_test, static_draws_test, rebuild_test.
No test asserts the old Ninth Rank labels, the ambush lines, or `SiteUpwardFalls.release` (grepped).

## What to look at in the game

- The Fallen Bells (rift's west rim): open the Founder's coffer, the lid should swing open in place; strike a bell twice fast,
  it should settle back on its rest. The Founder's Spill niche: the strongbox lid opens.
- Corvin's islet (the Mere): the lamp-box hanging off the lamp-post over the water.
- The Ninth Rank (Waiting Field): the three lamp prompts.
- The White Pans: turn the valves, the wheels turn; a wrong valve spins them back.
- Stillwater boat-house: the rope on the oil-chest, gone when taken. Aldith's islet (the Sorrow): her box and lid.
- The Upward Falls' crest: the case's lid on its hinge.
- Fight the Brine-Wife, Old Sunk, Captain Varr, the Root-Wife: each tell now poses the body; Varr's conscripts at his tier;
  the Answerer's two wretches wear the drowned stones.
