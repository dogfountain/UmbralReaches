# Spread log: quests, story, UI and markers (1.5x about (0, 33))

Rule (docs/world_aaa/basis.md, tools/spread_coords.py): a world point inside a place's frame moves rigidly with the place, any
other world point spreads about (0, 33); Hearthward (r 30) stays; the endgame is Endgame.O2-relative and already moved; pixel
sizes, screen offsets, prop-local boxes and anything relative to a node stay.

Base: this branch merged worktree-agent-ab215c916b508bee5 first. That agent had already spread the quest data and the map
(its commits f9c5679d quest anchors, 8122f505 map sheet and pins). I verified every literal of every core/story/quest_chains*.gd file
against `tools/spread_coords.py`'s mp() (script: compare master's literal to the branch's; 82 lines unchanged, all inside the
Hearthward frame or `+ Endgame.O2`; the lines that differ from the pure rule are camp-fire-anchored items, spread with the camp's fire
by that agent) and did not spread any of them again.

## Spread or changed here

- core/story/quest_markers.gd: `SALTMARKET` literal replaced by `saltmarket()`, which reads the "saltmarket" region centre from RealmLayout.REGIONS (less to break).
- core/story/first_hour.gd:62: "a long way from home" (horse hint) 160 -> 240 m from the spawn (a distance threshold from the old spacing).
- core/story/trail_route.gd: ON_REACH 120 -> 180, OFF_REACH 150 -> 225 (the trail's entry / exit caps to the ways: the places moved 1.5x off the roads).
- core/story/quest_trail.gd: DETOUR_PAD 80 -> 120 (the "ways are not taken when 2x the straight distance + pad" rule).
- ui/loading_screen.gd: the tour's camera views by frames (henge, Ossuary pit, Count Drum and landing, Pilgrims' Landing, thornwood, west way, chapel, east way, fen, barrows, Singing Stones, hermit's perch). Keg interior, spawn, Endgame views stay (Hearthward / `+ Endgame.O`).
- ui/world_map_ink.gd: the oak reads RealmLayout.OAK_C.
- ui/world_map_landmarks.gd: pins for the chapel, henge, spire, well and oak read RealmLayout.CHAPEL_C / HENGE_C / SPIRE_C / WELL_C / OAK_C (same numbers as before).
- ui/compass_feed.gd RULES: danger, fire, tasker and beacon ranges x1.5 (so as many marks reach the strip as before); fire_idle (60 m, a nearness) and mark (900 m+) stay.

## Already spread by the other agent (checked, not touched)

- core/story/quest_chains*.gd (all): at / near / to / found_at / path / marks / clues / leaves / pickups, carry and lantern_walk `time` x(new/old length) rounded.
- core/story/map_sketch.gd (ORIGIN, W, H, VERSION 2 backfill), quest_world.gd (the Kindlers' Yard name spot), ui/world_map.gd (SHEET, houses, mounds), world_map_frame.gd, world_map_ink.gd (O, derrick, pans, field, quarry, plinth, siege), world_map_labels.gd (INKED), world_map_landmarks.gd (LIST).

## Left alone (and why)

- Everything inside Hearthward's frame (the Keg door 17.6, 22.4, the green's fire, the Stair's foot, Hild's forge, the escort's `to` / `stone`): Hearthward stays.
- `+ Endgame.O2` points in the chains, the map's keep tower, the loading tour's Crossing / Ward Stair / summit: builder-local, O2 is already 464.
- core/story/guide.gd HOME_R 75 (Hearthward's own people: Hearthward did not move), FAR_MAP 80 / MARK_R 14 / BARK_R 6.5 (teaching triggers, harmless either way), quest_markers FAR 70 and NEAR_HIDE (mark render range), escort SPEED / FAR / WP_R, defend STAY / WAVE_R and `time` (wave clocks, not distances), vigil `time`, photo_mode RADIUS, trail NEAR / LOOK / REACH / CORRIDOR (screen-feel ranges), the minimap RANGES / ENEMY_NEAR / MARK_NEAR / AVAIL_NEAR (a dial's reach, not a place), ui/waypoint, codex_map (reads BOUNDS), world_map_travel REACH 9.
- quest_props.gd, bell_mesh, objective_line, opening_shot and the other Vector literals in core/story: prop-local offsets, UI sizes, camera moves.

## Judgement calls I am unsure of

- core/story/first_hour.gd:62 240 m: a hint threshold; 160 would fire after a shorter walk now.
- core/story/trail_route.gd:13-14, quest_trail.gd:45: caps scaled blind; if the trail refuses far places, raise them.
- ui/compass_feed.gd:30-35: scaled four of six rows; "beacon" 570 m at Full density.
- ui/world_map_landmarks.gd:24: the quarry pin sits on the terraces, 20 m from QUARRY_C (as before the spread); the audit will show it as MARKER_OFF (a design offset, not a bug).
- ui/loading_screen.gd:27 henge view (-105, 9.8, -40.5): y 9.8 is the old henge height, rigid with the henge frame.
- core/story/quest_world.gd:67 `names` (the Kindlers' Yard, -118.3, 54.1) and :69 `staff` (-22.4, 52.0): the yard is by the other agent (spread, Hearthward-frame says it stays if within 30 m of the fire, it is 83 m out); verify with the village's chapel yard.

## The audit (zz/placement_audit.gd + zz/placement_audit_quests.gd)

QUEST: every id in Chains.ORDER / QUESTS (chains, dailies, hunts, escorts, defends, bells), every pickup, ESCORT and HOLLOW.
- Givers (the `giver`, every step's `who`): a node answering to the id (villager, keep, Keg patron) must exist (GIVER_MISSING), have ground within 1.5 m under it (GIVER_AIR), lie in BOUNDS, and be within 90 m of a road (GIVER_OFF_ROAD).
- Points: a generic walk of each quest's data takes every Vector2 under at / to / near / found_at / stone and every point of a `path`, in steps, marks, clues, leaves, stands. Each must be in RealmLayout.BOUNDS (OUT_OF_BOUNDS), have a WORLD body under a ray from 300 m (NO_GROUND), not touch a solid with a 0.22 m probe 0.9 m over the ground (INSIDE_SOLID), and not be under more than 1.2 m of water (UNDERWATER).
- Routes: escort / defend / vigil / carry / lantern_walk targets need a NavigationServer3D path from the spawn that ends within 4 m; each leg of an escort's `path` needs one too (NO_ROUTE). The audit waits up to 2 minutes for NavAssist.ready(); if it never comes the route checks are skipped and a NAV_NOT_READY row says so.
- Report: `AUDIT_QUEST <id> <points> points <faults> faults` for every task, plus the rows in the TSV.
MARKER (MARKER_OFF, > 6 m): map pins (the chapel, henge, spire, well, oak, Keg and quarry against their constants; the rest against the nearest SLOTS / REGIONS / brazier anchor, named in the row), the Saltmarket marker against its fire, Guide.KEG_DOOR against the tavern, every camp pickup against its camp's fire, a single-rare bounty step against that rare's RareMarker, the escort's stair against its waystone.
Not run (develop-only brief); expect first-run noise from pins with no exact referent and from point probes beside walls.
