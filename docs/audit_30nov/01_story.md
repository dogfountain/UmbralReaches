# Audit 01: story, acts, quests, lore, dialogue, cutscenes

Auditor: story seat. Read-only. Godot was not run. Every claim below comes from a file I read; file:line is given.
Scratch tools (a GDScript-dict parser, used to list all 161 quests and their step positions from the data) were in
/tmp/audit/st and are deleted at the end. Quest counts, queues and distances below were computed from the code's own
data with that parser, not from the docs.

## 1. Verdict

The writing is the best thing in the game: the keep, Maud's door, the Tally, the Founder's bells and the five long
tasks read like a shipped game's. The story as code is not whole. Its finale epilogue (The Long Walk, the verdict and
the credits) is hidden behind six unrelated Hearthward chores by the quest window; the one choice that changes Aurel's
last fight is placed on the Warden's own dais behind the summit ward; the climax gate's waypoint sends the player to
the wrong bell; a main-line side task points 360 m from the Ossuary. Moving the endgame 464 m east left the lore
saying the Stair stands north of Hearthward. Aurel's name, meant as the phase-III reveal, is printed on the first fire.
There are three endings stacked on each other, and between boss 2 and boss 5 the spine says only "grow".

## 2. Findings, most severe first

### ST-1 (blocker for the epilogue) The Long Walk, the verdict and the credits are never offered on a normal run
- Player: after THE DOOR IS SHUT, the keep has no new task. The epilogue (five scenes, six verdicts, nine credit lines)
  does not appear unless the player has also finished up to six unrelated Hearthward favours.
- Evidence: `long_walk` is zone "hearth", avail `flag:ending_told` (core/story/quest_chains_ending.gd:11). Tasks are shown
  WINDOW = 2 per zone (core/story/acts.gd:28) in ORDER (core/story/quest_giver.gd:71-92); `long_walk` is not in
  UNWINDOWED (acts.gd:43-44). The hearth queue in ORDER is: edda_tongs > names_yard > coal_shrine > three_knocks > col_boots >
  wenna_candle > pell_stitches > grisel_weights > long_walk > bet_letter. Simulated after the ending with only the main line
  done: coal_shrine and three_knocks fill the window, long_walk is not offered. The keep's credits node only opens on
  `qd:long_walk` (dialogue_db.gd:33).
- Why: the best-written ending text in the project is unreachable for the player who plays the story.
- Fix (S): add `long_walk` to UNWINDOWED (acts.gd:43). Better (M): window per giver, not per zone tag (see section 4).

### ST-2 (major) The story's own long tasks are hidden behind older side tasks by the same window
- Player: Perrin, Odile, Iorweth and Ione stand at their fires with no mark. The docs tell the player where to find them
  (docs/r39/story_quests_npcs.md "How to reach everything": "Walk the road west of the Chapel for Perrin and east of the green
  for Odile"; docs/r39/story_depth.md B6 "kindle one fire, walk east ... he is a hooded man with a rope").
- Evidence: zone "road" queue: forty_first > alms_loaf > long_round > aurel_edicts > lamp_road > last_ringer > tansy_stone >
  marra_count. Perrin's The Third Edict needs forty_first, alms_loaf and long_round done first; Odile's and Iorweth's need those
  plus the one ahead. Ione's name_on_roll (zone "thornwood", quest_chains_story.gd ORDER) waits behind thorn_door, smoke_oaks,
  ring_heart, unpaid_toll, forty_days. Marra Quill walks the east road at x 323..447 (village_cast_travellers.gd:11-14) but her
  task is in the "road" queue, eighth: she shows no mark until seven Hearthward-area tasks are done.
  Same for dorrit_ledger / gwyn_cob (7th, 8th of "weirford"), gorse_eels (9th of "westreach"), wystan_page (12th of "deepsouth").
- Why: the tasks read by the ending (end_4s/end_4t, dialogue_db.gd:215-233) and the Warden's lines (aurel_lines.gd) are the
  ones the window buries deepest, because quest_chains_added.gd appends them to the end of ORDER (quest_chains.gd:109).
- Fix (S): add aurel_edicts, lamp_road, name_on_roll, horn_end, vow_cell, last_ringer to UNWINDOWED. (M): key the window on
  the giver (`Chains.giver(id)`) instead of the zone, so each person offers one thing at a time.

### ST-3 (major) The Third Edict's decisive steps are on the Warden's dais, behind the summit ward
- Player: Perrin's task is offered after the first boss (avail `bosses:1`, quest_chains_story.gd:20). Steps 3-6 (the scribe's
  desk, the three edict stones in order, a 60 s vigil, the choice) send the player to (460..471, -115..-122)
  (quest_chains_story.gd:41-61). That is the centre of the Ascended Warden's deck: DAIS_C (-5,-34.5) on the summit holder at
  (0,-83.5)+Endgame.O = world (459,-118) (summit_dress.gd:209, realm_layout.gd:207). The arena's radius is DAIS_R*DAIS_SX-0.5 =
  44.3 m (summit_dress.gd:121, 210, 213). The summit ward, a solid StaticBody (ward_seal.gd:70-73), stands across the only way up
  at z -70.9 (realm_layout.gd:209; ARCHITECTURE.md calls the Cinder Way "the one route from the south rim to the summit ward")
  and opens only after both keepers and a bell (summit_dress.gd:116-118).
- Consequences: (a) the task cannot be finished until the door is open, though it is offered at boss 1; (b) once the ward is
  open, a wanderer of level 18 / item level 23 (acts.gd:53) who walks to the stones wakes the Warden (boss_arena.gd:214-241) before
  the choice can be made; only an under-levelled player can make the choice first; (c) the choice exists to change Aurel's phase
  III and last words (aurel_lines.gd:31-49), so for most players it changes nothing in the fight.
- Second defect in the same step: the clues step's circle is AURELS_RIM (464,-67.6), r 12 (quest_chains_story.gd:17, 40), whose
  own comment says "short of the ward", but its three clue spots are 47-54 m away on the dais (quest_chains_story.gd:43-45).
  The map circle and the glints do not overlap (QUEST_VERBS.md: "the waypoint ... vanishes at the circle's edge").
- Fix (M): move the desk, the three stones, the vigil and the `leaves` props to AURELS_RIM, as the constant's comment intends
  (the stair's head, short of the ward). The tracks' last mark (477.45,-81.0, quest_chains_story.gd:38) is also past the ward
  line z -70.9: move it south of it.

### ST-4 (major) The climax gate's waypoint goes to the far bell, not the one the objective names
- Player: after both keepers the objective reads "answer one of the Founder's bells (Gammer Ruan's, at the Rooted Holds, is
  nearest and asks nothing first)" (quest_db.gd:42). Brannoc says "I'll not make you cross the Lines for my mother's sake"
  (dialogue_db.gd:385). The waypoint, compass and trail instead go to the Shut-Out Bell in the Marches, or to its prerequisite
  (Ardel's spire_coal at Saltmarket): guide.gd:185-189 ("the Marches' first") calls QuestMarkers.next_bell, which returns
  BELL_SHUT_OUT or its unlock first (quest_markers.gd:313-320), only then the nearest.
- Also: "nearest" is false. From Hearthward (0,33): bell_necropolis (-41,187) 159 m, bell_orchard 199 m, bell_mere 235 m,
  bell_moor 234 m, bell_holds (-254,9) 255 m (step `at`s in quest_chains_bells.gd). From the Ossuary, where the player stands
  after boss 2, the Passing Bell is ~45 m away and Ruan's ~340 m. Ruan's is only the one with no prerequisite.
- Fix (S): next_bell returns bell_holds first (or the nearest bell whose task is offered); reword quest_db.gd:42 to "asks
  nothing first".

### ST-5 (major) The Count Below points 360 m from the Ossuary
- Player: Abel's task "break the gallery seal, stop the Abbot" puts its pin, trail and compass mark at (51,-115.5) and
  (25.5,-136.5) (quest_chains.gd:228, 230), between the fen and the Barrow Field in the north.
- Evidence: the Ossuary is south under the Waiting Field: OssFrame ORIGIN (-111,210) yaw -90 deg (world/areas/ossuary/oss_frame.gd:15-16),
  the gallery seal at local (21,-66.7) (ossuary.gd:792) = world about (-44,231); RealmLayout.OSSUARY x -100..8, z 205..251
  (realm_layout.gd:205). (51,-115.5) looks like the Ossuary's own local frame (PIT_Z0 = -116, oss_frame.gd:23), not world.
  A task's own `at` wins over the real seal position (quest_track.gd:136-144, quest_markers.gd:226).
- Fix (S): replace both `at` with the Landing (RealmLayout.OSSUARY_GATE, realm_layout.gd:569) or delete them so quest_track
  falls through to the seal and the arena (quest_track.gd:177-192).

### ST-6 (major) Where is the Stair? The endgame moved 464 m east; the words did not
- Evidence: the Rift, the Crossing and the summit are at Endgame.O = (464,0,0) (core/world/realm/endgame.gd:16-17), "beyond
  Lastlight, where the pilgrims' road turned to the mountain" (lore_db.gd:526); Lastlight is "the last lamp the pilgrims saw
  before the road turned to the mountain" (lore_db.gd:590). Yet:
  - Hearthward is "The road's last village before the Stair" (lore_db.gd:509) and the opening says "Past Hearthward there is
    only the dark, and the sky it opened" (dialogue_db.gd:685), with Saltmarket, Weirford and Lastlight standing past it.
  - "The Stair's foot" is a post north of Hearthward at (-1.5,17) (quest_chains_ending.gd:43; also rim_three, quarry_step,
    bet_letter, lamp_road steps end there), and the meadow brazier is still named StairFoot (realm_bosses.gd:17). The Long Walk
    says "Stand at the Stair's foot and look up ... at its top there is no vortex" (quest_chains_ending.gd:21-26): the Stair is
    470 m east of that post.
  - The vortex is a sky direction, due north at about 50 deg up (world/zones/ascension/environment.tres:11, vortex_dir (0,1.2,-1)).
    The first-fire scene's tilt "up the sparks to where the Stair stands" aims at a point 30 m over the Warden's arena
    (cine_lib_story.gd:45, 59-61): from the meadow fire that is about 78 deg east of north and about 7 deg up, so by the numbers
    the vortex is not in that shot (not rendered: see Not checked).
  - The Ossuary: the keep says "The Abbot under the abbey, down the fen" (dialogue_db.gd:163; "under the abbey" also :46, :162),
    Wenna's last page, which sends her into the crypt ("The door under the abbey stands open", lore_db.gd:134), is laid at the end
    of the fen descent in the north-east (core/world/realm/lore/barrows.gd:55-75), while the objective and the guide say "the
    Ossuary, south down the Waiting Field's road" (quest_db.gd:36, guide_lines.gd:29) and it is there (ST-5).
- Why: the premise ("the road's last stop", the Stair in sight) and the Long Walk's opening image are about a place that moved.
- Fix (M): one geography pass. Call Hearthward's post "the forty-first stone" or "the old stair-foot" (the waystones there are the
  forty-first: quest_chains.gd:801); make lore_db.gd:509 "the road's last village before the long east road"; move jn_9 and the
  Tally's last posts to the Waiting Field's lych way; change "down the fen" to "south, under the Waiting Field".

### ST-7 (major) Aurel's name, meant as the phase-III reveal, is on screen from the first fire
- LORE.md "Staged reveal": the keep and Brannoc know what holds the door, not who, until a boss is down; the bar renames itself
  in phase III. STORY.md:2 says the same.
- Code: the first Aurel line comes with the first fire (aurel_voice.gd:43 `fire_1: kindled:1`; the first-fire scene,
  cine_triggers.gd:23-27), printed as `Aurel: "..."` (aurel_voice.gd:125) and with who "Aurel" in the scene
  (cine_lib_story.gd:34). The first_fire objective is the guided first step after the keep (quest_db.gd:25-26), so the name lands
  in the first ten minutes. After that the keep's "whatever stands at the top of the Stair" (dialogue_db.gd:47), Brannoc's "If
  that's him up there" (dialogue_db.gd:392) and the bar's "Aurel, Hierarch" (summit_dress.gd:141) are reveals of something the
  player was told hours before. The keep also names "their Hierarch" in his first answer (dialogue_db.gd:44).
- Fix (S): label the line "A voice from the sky" (or no speaker) until `bosses:1` or the third edict is read; switch to "Aurel"
  after. One condition in aurel_voice.gd:125 and cine_lib_story.gd:34.

### ST-8 (major) The bell canon still contradicts itself (the r39 docs say it was fixed)
- docs/r39/story_quests_npcs.md section 1: "'four of the eight' no longer exists anywhere"; docs/r39/story_depth.md fifth wave:
  "eight road bells everywhere". Code:
  - "Four woke the door. Eight is what she cast." (quest_chains.gd:615, full_peal). The door wants one (quest_chains.gd:654).
  - Two different "eighth bells": the Shut-Out Bell at the Lamplighters' Spire (quest_chains_bells.gd:4-5, dialogue_db.gd:382),
    and the Bellfall's cracked bell in the East Reach: "The Founder cast seven bells for the Stair. The eighth was cast in the sky
    on the Night, and the sky let it fall" (lore_db.gd:586; realm_reaches.gd:45 and land_q/reaches_q.gd:49 say the same;
    wayside_texts.gd:84 "seven lines ... for the seven bells of the Stair").
  - "Seven bells for the Stair" (above) vs "seven for the far countries" (dialogue_db.gd:382) vs Brannoc's "forty small ones for
    the Stair" (dialogue_db.gd:361) vs "Hope, Patience, Homecoming: the Stair's three bells, carried up on the backs of the faithful"
    (core/life/secrets/pages.gd:55) vs "the Order's three, cast first" hanging on the rim (quest_chains_regions2.gd:12).
  - "Mother hung that door" (quest_chains.gd:579, the_latch): LORE.md has Aurel opening it and the Founder casting bells.
- Fix (S-M): pick one sentence per bell family and grep-replace: the rim's three (Order's, cast by the Founder), Brannoc's forty
  (the Stair), the Founder's eight (the roads; the eighth is the Shut-Out Bell), the Hierarch's great bell. Make the Bellfall
  bell "the Hierarch's great bell, which the sky let fall" (it fits "cast in the sky" and Brannoc's line "Whatever's up there
  holding the door never rang it", dialogue_db.gd:362). Change quest_chains.gd:615 to "One woke the door."

### ST-9 (major) Between boss 2 and boss 5 the spine has no story, only a level number
- acts.gd:49-53: Thornwarden level 5, Abbot 9, Anchoress 13, Crown 15, Warden 18 (item level 23). After the peal the spine reads
  "Shut the door: face what holds it at the summit (he wakes for the eighteenth level and item level 23)" (quest_db.gd:46).
  Nothing on the spine names the Anchoress or the Speaking Crown, whose levels fill the gap; the keep's only mention discourages
  them: "I'd not go looking for either" (dialogue_db.gd:89). (PROBLEMS.md D2, line 43, covers the gate skipping bosses 3-4;
  this is the narrative half: the player is told to grind nine levels with no direction.) The user's own model is five acts,
  one per boss.
- Fix (M): put the two Marches bosses on the spine after the peal (objective lines between `peal` and `summit_seal`, avail by
  bells), and have the keep send the player there ("the sky's leftovers hold the door too").

### ST-10 (major) Three endings stacked, each claiming to be the last word
- (1) THE DOOR IS SHUT, then 9 s later the Count's credits (story.gd:373-399; ui/night_panel.gd:177-207, ending "Hearthward keeps
  its fire."). (2) Brannoc's Shut Is Not Latched (avail `boss:ascended_warden,flag:ending_told`, quest_chains.gd:577-590) ->
  Those Still Climbing -> Names Under the Door -> the keep's epilogue and a second card, THE DOOR IS LATCHED / GONE / ON THE LATCH
  (story.gd:381-389; dialogue_db.gd:243-268: "That's the whole of it"). (3) The Long Walk -> six verdicts -> nine credit lines
  (quest_chains_ending.gd:76-97; dialogue_db.gd:79-88), again ending "Hearthward keeps its fire."
- Contradictions: "Shut is not latched" reopens an ending the keep just closed ("Nobody else is coming through it",
  dialogue_db.gd:189). After "THE DOOR IS GONE ... there are only stars" (dialogue_db.gd:416) the default verdict still says "The door
  is shut" (quest_chains_ending.gd:85) and a New Game opens with "The door you shut has a latch" (dialogue_db.gd:692).
- Fix (M): one finale order: the keep's last talk -> The Long Walk (which includes the latch as its last stop) -> verdict ->
  one credits screen. Fold the_latch into the walk; drop the second card or make it the only one.

### ST-11 (major, design) The template problem QUEST_DEPTH set out to fix was reintroduced by the r39 waves
- QUEST_DEPTH.md (17 Nov) named one-beat templates as the main fault. Step skeletons in the code now (161 tasks):
  10 tasks are the identical 8-step clues+tracks+find+lantern_walk+clues+vigil+place+turnin (lanternwood_debt, cairn_count,
  oak_memory, brine_road, arches_keeper, rim_three, quarry_step, foundry_tenor, rim_watch, last_mile: quest_chains_regions*.gd);
  7 identical find+visit+clues+place+turnin (quest_chains_favours2.gd: bet_letter ... wystan_page); 5 visit+clues+vigil+place+
  turnin (the four doors + wr_relief); 4 vigil+place+turnin (the door payoffs); 14 slay+turnin; 10 slay+find+turnin (the 8 bells,
  mere_ferryman, wf_wheel); 7 gather+turnin; 6 collect+turnin. 64 of 161 tasks have three steps or fewer.
- Fix (L, ongoing): vary the regional eight-steppers (they differ only in data); cut the four door payoffs into their door tasks.

### ST-12 (major) Two tasks for each Marches boss, and one waits on a boss it cannot reach
- anchor_vow (Teasel) and vow_cell (Tamsin) both end "cond boss:r37_anchoress"; wf_crown (Tolliver) and horn_end (Lowe) both end
  "cond boss:r37_hierarch" (quest data; quest_chains.gd:627 and quest_chains_story.gd ORDER). Doing one silently completes the
  other's fight step; vow_cell's and horn_end's pre-fight choices only matter if theirs comes first.
- wf_crown is zone "weirford" (stage 4, acts.gd:36) but the Crown only wakes after the Anchoress (acts.gd:52), whose country is
  stage 5 (acts.gd:38). Its text never says so.
- Fix (S): merge each pair (Tolliver's into Lowe's as a clue; Teasel's into Tamsin's) or make one the other's prerequisite.

### ST-13 (minor-major) Lantern walks of 390-516 m
- verb_lantern.gd:5-11: the flame dies on a sprint, a roll, any hit, deep water; the task falls back a step (back to the far end).
  Walk speed is 4.5 m/s (player.gd:17). Distances computed from the step data: lamp_road 454 m and 516 m (steps 5 and 8:
  chapel -> Saltmarket, Lastlight tower -> Hearthward), oak_memory 474 m (Southwood -> Fallowmere), cairn_count 412 m,
  lanternwood_debt 391 m (through tier-3 West Reach), quarry_step 286 m, brine_road 267 m, rim_three 261 m, foundry_tenor 257 m.
  docs/r39/story_quests_npcs.md check 4 says "the longest ~360 m": that was before the 1.5x spread.
- Fix (S): cap at ~200 m or add a relight post (`relight`, verb_lantern.gd:13) at the midpoint.

### ST-14 (minor-major) Tasks offered in Act I that send the player into Act IV-V country
- last_ringer (Iorweth; zone road, stage 1, avail kindled:1, quest_chains_wanderer.gd:13) goes to the Lamplighters' Spire
  (363,0), Stillwater (stage 4) and the Crossing's foot (458,-57), inside the Rift region, tier 4 (realm_layout.gd:260).
- lamp_road (Odile; zone road, kindled:1) goes to Lastlight (512,70) (stage 5).
- aurel_edicts (zone road, bosses:1): the summit (ST-3).
- spire_lamps is zone "summit" (quest_chains_verbs.gd:82) but the Watchers' Spire is at (-78,-166), near the quarry: the tag delays
  Fennick's task to stage 4 and files it under "The Summit of Ascension" in the ledger (quest_chains.gd:38 ZONES).
- Found tasks ignore the acts: quest_world.gd:414-424 checks only met_keep, so wr_tansys_boat (West Reach, tier 3) and
  pans_hauler, drover_tally, plinth_lamp start in Act I if walked into.
- Fix (S): give each task the zone of its farthest step, or an `avail` stage term (`stage:N`, quest_db.gd:115-116 supports it).

### ST-15 (minor) "Doors, either order" in the docs and the guide; the code forces Thornwarden first
- STORY.md section 3 ("break the thorn seal ... break the gallery seal ... out-of-order play just counts") and story_depth.md fifth wave
  ("Doors, either order"). Code: the Abbot waits for the Thornwarden (acts.gd:50); the oss_seal objective appears only after him
  (quest_db.gd:36). Dead text left: guide_lines.gd has a "doors" step in SHORT/WHERE/BARKS/ANSWER ("Thorns west, bones south ...
  You'll take one") but quest_db.gd:20-51 has no "doors" objective, so it is never shown; the keep's "The heart, then" branch for
  an Abbot-first player (dialogue_db.gd:99) is unreachable while gates are on.
- Fix (S): delete the dead lines or restore either-order (Luke's call; PROBLEMS.md D2 is the gate question).

### ST-16 (minor) One night or many?
- The fiction is one night ("This night has a shape", dialogue_db.gd:38; PILLARS.md "the Realm is a path through one night"; the
  keep at the end: "The fire went straight up the chimney an hour ago", dialogue_db.gd:181). The code counts nights by camping
  (days.gd:2-5), the credits list "Night %d." entries (night_panel.gd:185), and nine dailies come back each night.
- Fix (S): call the camp's count "watches" or "turns of the night" in the UI, or own the multi-night frame in the keep's lines.

### ST-17 (minor) The opening's drain is labelled as a mechanic
- drain_beat.gd:23 raises the real Gloom tide signal. ui/unit_frames.gd:158 and :469 then put a "Gloom Tide" debuff icon in the aura
  row, and cue_router.gd:244-249 plays the combat "tell_heavy" cue and ducks ambience. On the guided path (no opening shot) the HUD
  is up (story.gd:516). docs/r39/story_quests_npcs.md check 5 asks that "the HUD's tide bar does not appear"; the aura icon does.
- Fix (S): a `story` argument on gloom_tide, or a separate `Events.drain_beat`, that the aura row and cue router ignore.

### ST-18 (minor) Objective lines speak UI, against pillar 3
- quest_db.gd:31 "hand in three of its people's tasks (the gold marks) ... or grow to the fourth level"; :35 "(he wakes for the fifth
  level)"; :39 "(he wakes for the ninth level and item level 12)"; :46 "(... eighteenth level and item level 23)".
- Fix (S): keep the numbers in the boss note (acts.gd:179-184 already says them on the map) and give the spine plain words.

### ST-19 (polish) Smaller contradictions and line bugs
- Pell: village_talk_db.gd:239 is a three-element say_if pair `["", "...", "met:pell"]`; text_of reads only [0] and [1]
  (dialogue_db.gd:719-722), so `met:pell` is never set and :238 ("She does not look up.") can never show.
- The Bone Abbot opens with 1,090 / 1,089 by the Tally pick (bone_abbot.gd:126-131) but always dies on "One thousand and ninety-one"
  (bone_abbot.gd:223): after "strike" his last count skips one.
- names_under: "Get me a name from six of the far fires, nine keep one" (quest_chains.gd:604): garbled.
- Maud after the ending, no three_knocks: the keep's news says the candle "went out last night. She put it out herself"
  (dialogue_db.gd:116); The Long Walk's Maud stop says "Maud's candle is still in the window" (quest_chains_ending.gd:62); end_4m
  says the same (dialogue_db.gd:202) right after end_4 said "Maud can put out her candle and sleep" (dialogue_db.gd:190).
- Hobb: let in, he is a grown man in his own coat (dialogue_db.gd:520); on the Long Walk he is "a very small shape asleep by her
  fire" (quest_chains_ending.gd:58).
- Credits line 6 (quest_chains_ending.gd:93) asserts a baker, a cantor and "a woman writes a name on a post" whatever was done.
- OPENING line 1 (dialogue_db.gd:685) "a long time ago" against the canon "nine winters" (LORE.md timeline).

### ST-20 (minor) Names that collide in the player's ear
- Two Spires: Fennick's "A Lamp on the Spire" is the Watchers' Spire under the Crowns (quest_chains_verbs.gd:82); the Lamplighters'
  Spire with the Shut-Out Bell is in the Marches (quest_chains_bells.gd:5); the keep's news says only "a lamp burning on the Spire"
  (dialogue_db.gd:125). Two tasks named "Light for the Sunk" (mere_light, Cadoc) and "Lights for the Sunk" (wf_lights, Ennis).
  Three Wats (Burl's id `wat`, quest_chains.gd:132; the drover Wat in drover_tally; "Wat, Dunny" in quarry_marks, quest_chains.gd:318).
  Cobb Lark of Fallowmere and Hearthward's burned Cobb barn (LORE.md names list). The id `hobb` is both Hodge Wade
  (quest_chains_reach_towns.gd:22) and Maud's son's elite (elite_hobb.gd:6).
- Fix (S): rename the player-facing ones (Wat the drover, wf_lights).

### ST-21 (polish) The world does not ease after the ending
- reach_state.gd:97-103: pressure is 1.2 after the Warden (act 4), above Act I's 1.0, until Names Under the Door is done. It drives
  roam events and watch assaults (roam_events.gd:301, watch.gd:191). The ending says "It no longer pulls" (dialogue_db.gd:698).
- Fix (S): 0.8 for act 4.

### ST-22 (minor) The first-fire scene can be lost for good
- cine_triggers.gd:23-27 plays it only if this is the first of the four fires (`_story.kindled() > 0` returns), and `_ready_for`
  needs met_keep (cine_triggers.gd:45) and no live foe within 18 m (:50-53). A player who lights a valley fire before speaking to the
  keep, or with a foe nearby, never sees it: "a scene that cannot play now ... is not owed" (cine_triggers.gd:6-7).
- Fix (S): play it on the first fire kindled after met_keep, and retry when the foes are gone.

## 3. Quests: inventory and verdict (from code)

161 tasks: 156 one-time, 9 daily (hearth_ash, road_clear, quarry_due, moor_wind, orchard_ash, mere_oil, keg_tab, rare_head,
keeper_again). Every task has a reward and an `outcome` text (checked over all 161). Five are started in conversation (`qs:`):
edda_tongs (village_talk_db.gd:44), forty_first (:124), names_yard (:288), keg_thief (dialogue_db.gd:137), slow_way
(dialogue_db.gd:324); four are found in the world (pans_hauler, drover_tally, plinth_lamp, wr_tansys_boat; quest_world.gd:414-424);
the rest are offered on the accept screen.

Unfinishable or misdirected: The Third Edict before the summit opens (ST-3); The Count Below's pins (ST-5); The Long Walk not
offered (ST-1). Duplicates: ST-12. Fetch filler (gather/collect/slay + hand-in, no turn): quarry_marks, moor_cairns, founder_moulds,
orchard_buds, abbot_roll, mere_lamps, anchor_names, keeper_heart, abbot_cords, quarry_picks, moor_stumbled, founder_slag, salt_sweep,
still_climbing, and the 9 dailies.
Good (worth protecting): keg_thief (clues with a real accusation, dialogue_db.gd:147-160), three_knocks (Maud's door,
dialogue_db.gd:510-525), slow_way, bead_count (Lisle's count changes the Abbot's opening line), forty_days, ring_heart, the five
long tasks (when fixed per ST-2/3), last_ringer, wr_stand_down, er_inn_slate.

## 4. Quest flow and fit (Luke's extra brief)

### 4.1 How a task becomes available (every path in code)
1. Nothing before the keep: quest_giver.gd:57 (`flag:met_keep`); found tasks too (quest_world.gd:415).
2. The task's own `avail` condition: quest_giver.gd:59-62 (VillageState terms, village_state.gd:124-141, plus QuestDB/QuestBook terms).
3. The act gate: the task's zone tag opens at a stage (acts.gd:32-40, quest_open :147-148). Stage is computed from facts (acts.gd:111-125):
   1 keep met; 2 three errands handed in plus a valley fire, or level 4, or a seal broken; 3 a keeper down; 4 both; 5 a bell
   answered; 6 the Warden down.
4. The window: at most 2 tasks per zone tag, offered or under way, in ORDER (acts.gd:28, :152-156; quest_giver.gd:71-92).
   Exempt: dailies, found tasks, bells, and UNWINDOWED (acts.gd:43-44). Conversation offers are held the same way (quest_giver.gd:98-112).
5. The giver must be in the world: cast `when` (village.gd:410 `_present`; e.g. Wenna after the Abbot, village_cast.gd:399; Pell and
   Bet likewise; Iorweth's five entries by task step, village_cast_wanderer.gd).
6. Found tasks: walking within `found_r` (default 7 m) after the keep (quest_world.gd:414-424), no act check (ST-14).
7. No task opens on entering a region: Events.region_discovered drives only narration, the Chronicle, the guide and the hearth
   (code_graph: aurel_voice.gd:70, cine_triggers.gd:19, chronicle.gd:64, first_hour.gd:21, guide.gd:69, hearth.gd:70, vows.gd:111,
   tally.gd:70). Map pins for offers come from the giver's mark (quest_markers.gd, map_kind "quest_available").

### 4.2 What floods in, and when (simulated from the data; assumes every giver met and present, nothing else done)
| Moment | Stage | Offered (windowed) | Would be offered with no window | New zones opening |
|---|---|---|---|---|
| keep met | 1 | 8 (5 Hearthward incl. 2 dailies, 3 road incl. 1 daily) + the keep's keg_thief | 12 | hearth, road |
| 3 errands + a fire | 2 | 15 | 23 | thornwood, fen, holds, moor, glade, chapel, henge (7 at once) |
| Thornwarden down | 3 | 22 | 36 | ossuary, necropolis, downs, oak, well, orchard, mere, barrows (8) |
| both keepers down | 4 | 37 | 58 | quarry, foundry, crags, summit, weirford, sorrow, plinth, stillwater, saltmarket, saltpans (10) |
| one bell answered | 5 | 53 | 81 | siege, anchorholds, rift, reedholm, fallowmere, lastlight, westreach, deepsouth, eastreach (9) |
The two floods are stage 4 (+15 offers in one kill) and stage 5 (+16 offers in one bell). The window caps each zone at 2 but
not the number of zones that open at once, and it blocks the wrong tasks (ST-1, ST-2).

### 4.3 Chains that already work (avail `qd:`)
holds (holds_turf -> bounds_beaten; keeper_wards -> keeper_heart -> keeper_leave), quarry (marks -> picks -> last/chisel/stone;
cutters_pledge -> quarry_step), moor (cairns -> stumbled -> shrine/hennet; cairns -> fires), foundry (slag -> clapper/pour -> tenor;
moulds -> peal), orchard (buds -> press -> graft/pippin -> stand), necropolis (ranks -> last/round; roll -> cords -> names), mere
(lamps -> chapel -> light -> ferryman -> well_answer -> ferry), weirford (wf_wheel -> wf_crown/wf_upward), deep south (water_road ->
charcoal/door_castellum -> payoff/arches_keeper; witchs_price -> door_witch -> payoff/oak_memory), west reach (stand_down ->
relief/gorse; kings_lamp -> door_kings -> payoff; cold_light -> lanternwood_debt), east reach (ringers_candle -> nave_fire/rope/door_nave
-> payoff; halter_bell -> cairn_count), Act III (the_latch -> still_climbing -> names_under; the_latch -> full_peal).

### 4.4 Parallel roots (everything open at once in a place)
Hearthward+road: 7 unconditioned roots (edda_tongs, names_yard, keg_thief, coal_shrine, forty_first, alms_loaf, tansy_stone) plus
long_round, lamp_road, last_ringer at one fire. Weirford: 7 (wf_wheel, wf_watch, wf_lights, bryn_iron, wren_gran, dorrit_ledger,
gwyn_cob). West Reach: 5 (stand_down, kings_lamp, cold_light, fourth_stone, tansys_boat). Deep South: 5 (water_road, unmade,
witchs_price, clapper, wystan_page). East Reach: 3 roots + 2 Lastlight town tasks.

### 4.5 Proposed gating plan (existing systems: `avail: "qd:..."`, UNWINDOWED, one window per giver)
Rule: each place has one entry task (unwindowed, offered by the person you meet first); each task done opens the next one or two.
- Hearthward: keg_thief (keep, entry) -> edda_tongs (Hild), names_yard (Abel). edda_tongs -> three_knocks (Nan). names_yard ->
  bead_count (Abel, fen). keg_thief -> coal_shrine (Fennick) -> long_round, spire_lamps (rezone "thornwood"). three_knocks -> col_boots,
  bet_letter (after bosses:1). wenna_candle stays on boss:bone_abbot; pell_stitches and long_walk unwindowed after the ending.
- The road: forty_first (Joram, entry) -> alms_loaf (Nan) and threshold_chapel (later, stage 5). lamp_road (Odile) after coal_shrine
  (same act of carrying fire). aurel_edicts (Perrin) after bosses:1, unwindowed. last_ringer after rim_three or stage 4 (its steps
  are in stage 4-5 country). tansy_stone after forty_first (same road). marra_count rezoned to "lastlight" (where she walks).
- Thornwood: thorn_door (Wyck, entry) -> smoke_oaks, ring_heart. ring_heart -> forty_days -> name_on_roll (Ione; the Ninth
  Company thread). unpaid_toll (Hesk) after boss:thornwarden.
- Fen and barrows: slow_way (Harrow, entry) -> drowned_bell (Brannoc). bead_count -> count_below (pins fixed, ST-5).
- Holds: holds_turf (entry) -> keeper_wards, bounds_beaten; keeper_wards -> keeper_heart -> keeper_leave -> oak_song.
- Waiting Field: field_ranks (entry) -> abbot_roll, field_last; abbot_roll -> abbot_cords -> abbot_names; landing_staves after
  field_ranks.
- Weirford: wf_wheel (Osk, entry) -> wf_watch, wf_lights; wf_watch -> bryn_iron, wren_gran; wf_lights -> dorrit_ledger, gwyn_cob;
  wf_wheel -> wf_crown (merged into horn_end, ST-12) and wf_upward.
- West Reach: wr_stand_down (Corle, entry) -> wr_kings_lamp, wr_cold_light, wr_relief; wr_kings_lamp -> wr_fourth_stone, door_kings;
  wr_cold_light -> lanternwood_debt; gorse_eels after wr_fourth_stone.
- Deep South: ds_water_road (Penn, entry) -> ds_unmade, ds_clapper, ds_charcoal; ds_unmade -> ds_witchs_price -> door_witch ->
  oak_memory; ds_clapper -> door_castellum -> arches_keeper; wystan_page after fm_tithe.
- East Reach: er_ringers_candle (Maudlin, entry) -> er_halter_bell, er_inn_slate, er_nave_fire; er_halter_bell -> cairn_count;
  er_ringers_candle -> er_rope -> er_door_nave.
- Saltmarket and the Pans: salt_sweep (Marl, entry; already unwindowed) -> salt_widow, star_lamp, salt_barrel; spire_coal (Ardel)
  after salt_sweep -> bell_spire, brine_road; pans_pan, bitter_mother after salt_widow.
Also: open the stage-4 and stage-5 countries one at a time (by the bell answered and the region first walked: a `stage` per
zone and an `seen:<region>` term from realm_discovery), not ten at once.

### 4.6 Fit misfits (task, giver, place, distance)
- ST-3, ST-5, ST-13, ST-14 above (dais, wrong pins, long walks, early tasks in late country).
- salt_barrel: carry from Saltmarket (327,130) to Weirford (-286,86), 615 m in 130 s = 4.7 m/s, above walking speed (player.gd:17-18):
  needs a sprint or horse the whole way (docs/QUESTS_r38.md says 85 s and "horse").
- plinth_lamp: 411 m in 90 s = 4.6 m/s (same). er_halter_bell: 401 m in 225 s (1.8 m/s, fine; the text suggests a horse).
- ds_witchs_price: Hesper at Fallowmere (-242,434) sends you to the witch's door in the Southwood (335,523), 584 m east, for one nail.
- ll_gate (Coyle, Lastlight): its slay step is in the Rift region (450,-31), tier 4 (realm_layout.gd:260) for a stage-5 town task.
- rim_watch find at (477,-163): outside every region, north of the dais' far edge (deck to z about -146); last_mile's clues and find at
  (474,-86)/(473,-84) and The Third Edict's tracks mark (477,-81): past the ward line z -70.9. Reachability not checked (Not checked).
- founder_peal (Elspeth, Founder's Pits, stage 4) needs the rim bells by Lastlight (426,-27), stage 5 country.
- Everything else sits where its giver is: the town tasks, the countries' chains and Hearthward's favours are local and sensible.

## 5. Docs against code
| Doc says | Code does |
|---|---|
| STORY.md 1: "The road ends here. Past the last village there is only the Stair" | dialogue_db.gd:685 different line; still false (ST-6) |
| STORY.md 2, LORE.md: staged reveal of Aurel | named at the first fire (ST-7) |
| STORY.md 3, story_depth.md: doors in either order | Thornwarden first (ST-15) |
| STORY.md 4: "Eleven villagers talk" | village_talk_db.gd has 20 conversations (lines 21-478) plus the towns |
| story_quests_npcs.md: "'four of the eight' no longer exists anywhere" | quest_chains.gd:615 "Four woke the door" (ST-8) |
| story_depth.md: "eight road bells everywhere" | the Bellfall's eighth bell (ST-8) |
| story_quests_npcs.md / story_depth.md: where to find Perrin, Odile, Ione, Iorweth; "take The Long Walk" | windowed away (ST-1, ST-2) |
| story_quests_npcs.md check 4: longest lantern walk ~360 m | 516 m (ST-13) |
| QUESTS_r38.md: Orrin's Barrel 85 s | 130 s (quest data) |
| QUESTS_far_reaches.md hook coordinates ((-345,167), (300,154) ...) | pre-spread; the code's are 1.5x (e.g. kings_barrow (-517,226)) |
| STORY.md Known gaps: summit ward has no sockets; no bell over the dais; no Ossuant says "...Wenna?" | still true (summit_dress.gd:116-118 checks bosses and bells; no Wenna line in core/enemy) |
| STORY.md 5: ending | matches, plus two more endings (ST-10) |

## 6. Dialogue and writing
- Quality: high. The keep (dialogue_db.gd:36-269), Harrow, Brannoc, Maud's door, the bells' place-scenes (dialogue_db.gd:545-664)
  and the Long Walk hold one voice: terse, concrete, sad, funny in the right places. Aurel's lines (aurel_voice.gd:25-44) are a
  kind man being wrong, as intended.
- Weak spots: objective lines (ST-18); boss emotes that teach mechanics in the narrator's voice ("The Choir wards him while they sing.
  Silence them.", bone_abbot.gd:577; "Cantors answer ... the stone takes a third less from you", hierarch_voice.gd:248; "Four pylons
  burn. He falls, blinded.", ascended_warden.gd:646; "Its song is up: your blows are halved.", thornwarden.gd:239) beside the
  rewritten death lines.
- NPCs who say nothing meaningful: Pell (by design, but see ST-19); six of nine Keg patrons have no talk_id (tavern.gd:396-404; known
  in STORY.md gaps). Col's hub has one line and one question (village_talk_db.gd:194-205).
- Removed things: no player-facing "Oswin" or "Stair of Ascension" left (grepped core/ ui/ world/). Stale geography: ST-6.

## 7. Cutscenes

### 7.1 What exists
| Scene | File | Length | Trigger |
|---|---|---|---|
| The Last Lantern (opening) | core/story/opening_shot.gd (LEN 46 s, :15; second night 1.5x) | 46 s | new game, story.gd:507-510 |
| The drain (gameplay view, no camera) | core/story/drain_beat.gd | 11 s + 2 lines | after opening line 2 |
| First fire | cine_lib_story.gd:45-63 | 12 s | cine_triggers.gd:23 |
| Aurel at the summit | cine_lib_story.gd:67-84 | 9 s | summit region first walked, cine_triggers.gd:30 |
| Five boss rises | core/cine/cine_lib.gd:84-153 | ~7 s each | boss_arena.gd:435, first time per save |
| The bells ring in (emotes + bell strokes) | core/enemy/warden_peal.gd | ~ per bell | the Warden wakes |
| The sky stops (ending) | cine_lib_story.gd:88-112 | 15 s | story.gd:606 |
| The keep's last night | cine_lib_story.gd:116-131 | 12 s | story.gd:375 |
| Conversation framing | core/cine/talk_frame.gd | per talk | story.gd:263 |
| Keg scenes (song, dice, argue, round) | core/npc/keg_scenes.gd | ~1 min cadence | near the Keg |
Tools that exist: CineScene tables (shots with pos/look/fov/dof/path/shake), anchors by ctx node, group, boss arena, raid record,
fixed point, or "above" (cine_rig.gd:30-55), cues silence/stinger/music/bell/aurel/light/emit (cine.gd:530-580), subtitles,
CineTriggers' once-per-save flags and quiet check (cine_triggers.gd:41-54), BellVoice, the Settings cinematics switch (cine.gd:101-106).

### 7.2 Story beats with no scene that need one (each buildable as a CineLib table and a CineTriggers hook)
1. A keeper falls (Thornwarden, Abbot; 8-10 s): the body settling, the trophy rising, a crane up to the sky; the death line
   (thornwarden.gd:635, bone_abbot.gd:223) as the subtitle and Aurel's line (aurel_voice.gd:30-31) over the last shot. Anchor: ctx boss
   + arena. Trigger: Events.boss_slain. Today both are only emote text.
2. The Anchoress and the Crown fall (8 s each): "I can stop" (anchoress.gd:483) on her face; for the Crown, the empty stool in the
   horn (hierarch_voice.gd:416) is a shot, not a sentence. Anchor: boss; a `point` for the stool.
3. Brannoc's reveal, both keepers down (15-20 s): the act turn ("the door is hung to a bell"), at the Keg, his face and the chimney
   tongue. Anchors: group `keg` patron / ctx npc. Today it is objective text (quest_db.gd:42).
4. The first bell answered (8 s): the bell in its country, the stroke, a cut to the summit sky reacting, Aurel's "A bell, rung the right
   way up" (aurel_voice.gd:34). Anchor: ctx pickup node; `raid`/summit arena for the sky. Trigger: QuestBook.bells() 0 -> 1.
5. The summit ward answers (6 s): the veil lifting (ward_seal release tween exists), looking up the Ward Stair. Anchor: group
   ward_seal. Trigger: Events.seal_broken("summit"); Chronicle already writes "The summit ward answered." (chronicle.gd:18).
6. First sight of the Rift from the Crossing's Lip (10 s): lava, the Watchers, the summit, the vortex. Anchor: `point`
   (Lip, crossing.gd). Trigger: region_discovered "rift" (Aurel's "rift" line, aurel_voice.gd:35, already fires there).
7. The latch (10 s): the door in the sky over the dais and what the choice does ("the line of the door fades out of the sky",
   dialogue_db.gd:416). Anchor: boss_arena ascended_warden + "above". Trigger: the door_latch choice.
8. Arriving at each Reach town (Reedholm, Fallowmere, Lastlight; 8 s): the lit town from its gate, the giver at the fire. Anchor:
   `point`. Trigger: region_discovered.
9. Hobb at Maud's door (three_knocks, 8 s) and Iorweth walking home (last_ringer's end, 10 s): the two best character payoffs are
   text only. Anchor: ctx npc / group villager.
10. Being hollowed the first time (5 s): the fall and the walk back from the fire, Aurel's "You came back from that"
   (aurel_voice.gd:28). Trigger: Events.hollowed (already listened to, aurel_voice.gd:71).
11. The three wonders first seen (Sky Chain, Upward Falls, Star Crater; 6 s each). Anchor: group world_poi with meta wonder
   (docs/r39/story_depth.md B8 says the hosts carry it).

## 8. Reason to play
Goal: clear (find the keep, shut the door). Stakes: shown in the first minute (the drain beat) and felt (the gloom). Mystery: Aurel's
voice is a real pull, but ST-7 spends it early. Pull to the next act: strong to boss 2 (keep, Hesk, Harrow, Brannoc all react), weak
after it (ST-4, ST-9). The ending is good but split three ways (ST-10).

## 9. What is good
- The prose and the house style; the keep's ending conversation reads the player's picks (dialogue_db.gd:181-241).
- Choices that are remembered: `qp:` picks change later lines, boss openings (bone_abbot.gd:126-131, anchoress.gd:206-208) and
  props (`leaves`).
- The village comes back as you play (village_cast.gd:391-403 RESTORE: the Wrights home, the well, Bet, Wenna, Pell).
- The ending's silence and one bell (cine_lib_story.gd:106-110; story.gd:636-646).
- QuestDB / DialogueDB audits exist and the condition language is small and readable (quest_db.gd:77-138).

## 10. Line-level findings (appended file by file; Luke's line-by-line brief)

### core/story/quest_book.gd (627 lines, read in full)
- :42-43 comment: `day_override` "'' = today's date on this machine"; :260-265 say the day is the saved night count, "never the
  machine's date". Stale comment.
- :153 `term(cond[0], cond[1])` returns null for QuestDB terms (seal:, flag:, kindled:, stage:), so a `cond` step with `past` is
  auto-passed on announce only for boss:/q*/secret:/bells terms. A seal or kindled `cond` that is already true is toasted as a new
  step, then advanced later by the runner. Minor.
- :431-436 NAMES (for "X will remember that.", :442-443) lists only Hearthward, the Keg and the r34 givers: attitude changes of 2+
  for the towns, the Marches and the story's five (perrin, odile, ione, lowe, tamsin) give no toast. Inconsistent feedback.
- :461-463 the doc comment of `grant()` sits above `xp()`; `grant()` (:478) has none. Misplaced comment.
- :549 `pay:` writes Travel.items directly (already PROBLEMS.md line 254: not re-reported).
- Otherwise clean: start/advance/complete/turn_in/bump guard `active()`; dailies by night count; bells() counts a pick before
  the hand-in, as documented (:190-192).

### core/world/realm/realm_discovery.gd (335 lines, read in full)
- :41 subzone "fen_door", "The Fen Door", line "the Abbot's back stair", at (54,-115.5): the old Ossuary site (same stale
  coordinates as The Count Below, ST-5). The Abbot is 360 m south; a player is told his back stair is in the fen.
- :43 subzone "stair_foot", "The Stair-foot", at (-3,0)+Endgame.O2 = (461,0): the real Stair's foot is at the endgame, while the
  quests' "Stair's foot" is a post at Hearthward (-1.5,17) (quest_chains_ending.gd:43). Two places with one name (ST-6).
- :108-109 the Ossuary's pit hall is renamed to the point (-8,168) "in its region"; that point is outside the Ossuary region
  (realm_layout.gd:262: rect x -107..7, z 206..249; blobs at x -82..-93) and inside the Waiting Field's rect (realm_layout.gd:286).
  Walking the Abbot's hall names the Waiting Field. Fix: use a point inside the rect, e.g. (-50,228).
- (Not my file, seen while checking:) realm_layout.gd:205-206 comments give the Ossuary's old extents ("x -63..45 ... z 146..192",
  "x -39..51 ... z 181..271") that disagree with the AABBs on the same lines.
- Otherwise clean: hysteresis, revisit gap, the text director's lanes.

### ui/dialogue.gd (681 lines, read in full)
- :3-8 doc says "up to four choices" and "1-4: pick a choice"; the code takes keys 1-9 (:484) and the hint shows "[1-n]" (:422).
  The keep's hub alone has 10 choices before task offers and "Which way?" are merged in (dialogue_db.gd:67-78; story.gd:287-290):
  choice 10 and beyond has no number key. Stale doc; long menus need a scroll or fewer lines.
- :60 SOLEMN and :612-618 `_is_solemn`: `t.contains(w)` matches inside words. "sin" is in "since", "missing", "rising", "closing",
  "using", "passing"; "dead" in "deadly"; "hollow" in "hollowed" (the game's commonest noun); "the night" and "mother"/"father"
  are everywhere. Two hits make any line grave and slow the babble 1.7x (:602, :608). Fix: match whole words (split on
  non-letters) and drop "hollow", "the night", "mother", "father" from the list.
- :211 `load("res://ui/fonts/Cinzel.ttf")` inside `_draw()` of every choice row, every redraw: cached by Godot, but should be a
  const like :74.
- :528 sets `_sub.visible = true` every idle frame (harmless).
- Otherwise clean: pause ownership (:307-313, :326-330), the subtitle lane waits for the text director (:668-669).

### core/story/story.gd (646 lines, read in full)
- :565-586 with opening_shot.gd:130-132 and :212-225: beats are emitted only when the shot's clock reaches them; a skip (allowed
  after 1.5 s + a 0.8 s hold, opening_shot.gd:16-17) ends the shot without emitting the rest. Line 2 and the DrainBeat are only
  started on beat 2 at 9 s (story.gd:573-575), and the skip path (:584-585) says only line 3. A player who skips the opening never
  sees the drain, the one scene that shows the premise. Fix: on skip, play DrainBeat if it has not played.
- :373-379 and :392-399: THE DOOR IS SHUT, then NightPanel credits 9 s later (once, `credits_seen`); the Long Walk has its own
  credits (ST-10).
- :381-389 the epilogue card is a second ending card (ST-10).
- :289 "Which way?" is added to every hub except the keep's and Brannoc's: fine, but it adds a choice to already long hubs
  (see ui/dialogue.gd :3-8 above).
- :592-593 the ending waits a fixed 9.5 s "after the 9 s spin tween": a magic number tied to reactivity.gd's tween; if that changes
  the line lands early.

### core/story/acts.gd (203 lines, read in full)
- :16 comment "each great one waits for the one before it" vs :53 (PROBLEMS.md D2: not re-reported).
- :9 comment "ERRANDS tasks done" means any one-time task (:82-92 counts every non-daily done task, found tasks included); the keep says
  "the yard" (dialogue_db.gd:49). A found task 500 m away counts as earning Hearthward's trust.
- :43-44 UNWINDOWED lacks long_walk and the story's long tasks (ST-1, ST-2).
- :36 "summit": 4 holds spire_lamps and last_mile, neither at the summit (ST-14).

### core/story/quest_db.gd (138 lines, read in full)
- :25-26 first_fire objective "Kindle the brazier in the meadow north of Hearthward" (fine); :31, :35, :39, :46 UI words (ST-18);
  :36 "south down the Waiting Field's road" vs dialogue_db.gd:163 "down the fen" (ST-6); :42 "is nearest" (ST-4).
- :43 summit_seal "Carry heart and crown to the summit ward": the ward checks bosses and bells, not the items
  (summit_dress.gd:116-118; ward_seal.gd:168-171). Known in STORY.md gaps; the words promise an act the player never performs.

### core/story/dialogue_db.gd (774 lines, read in full)
- :49, :53, :54 each set `flag:met_keep,teach:ward`: start_2 -> "I'll go" -> meet_end runs `teach:ward` twice.
- :94, :384 "Ruan's ... is the nearest" (ST-4). :99 dead branch (ST-15). :116 vs :202 Maud's candle (ST-19). :125 "the Spire" (ST-20).
- :361 "Mother cast the three on the rim" agrees with quest_chains_regions2.gd:12; the conflict is pages.gd:55 (ST-8).
- :685-698 OPENING / OPENING_AGAIN / ENDING (ST-6, ST-10, ST-19).
- Otherwise: every node says something, every say_if ends in a fallback (the audit at :742-774 enforces it).

### core/story/aurel_voice.gd (157), aurel_lines.gd (43), wanderer_voice.gd (45), kindle_bells.gd (39), vow_voice.gd (37), spoken.gd (36), drain_beat.gd (31): read in full
- aurel_voice.gd:34 and wanderer_voice.gd:10: "Her mother's order". The peal is the Founder's (Brannoc's mother's) order, "Mother's
  order" in Brannoc's mouth (village_talk_db.gd:398). "Her mother's" makes it the Founder's mother's. Write "Mother's order" or
  "the Founder's order".
- aurel_voice.gd:35 "Come up the way you came. I will not call it again." then :36 calls again at the summit. Intended or not, it
  reads as a broken promise; cut "I will not call it again".
- aurel_voice.gd:125 the speaker label (ST-7).
- wanderer_voice.gd:3 says "Never during a conversation or a fight's first seconds"; :41 checks the conversation and a 20 s gap
  only, no fight check.
- kindle_bells.gd:13 `_rung` is per session, not saved: harmless (the count is the world's).
- drain_beat.gd:23 the real gloom tide signal (ST-17).

### core/story/quest_giver.gd (236 lines, read in full)
- :71-92 window by zone tag in ORDER (ST-1, ST-2). :57 nothing before met_keep (good). :98-112 conversation offers held the same way.

### core/story/guide_lines.gd (94 lines, read in full)
- "doors" entries in SHORT/WHERE/BARKS/ANSWER are unreachable (no "doors" objective in quest_db.gd) and say "either" (ST-15).
- No entries for summit_seal, warden, return: the guide lets go after Brannoc (guide.gd:119-120), by design.

### core/story/quest_chains_ending.gd (95), quest_chains_added.gd (62): read in full
- quest_chains_ending.gd:11 windowed (ST-1); :21-27 "Stair's foot" (ST-6); :58 Hobb small (ST-19); :85 "The door is shut" after a
  broken latch (ST-10); :93 unconditional (ST-19).
- quest_chains_added.gd:57 reads each file's consts by `get_script_constant_map()` (PROBLEMS.md A5: not re-reported).

### core/cine/cine_triggers.gd (59), cine_lib.gd (135), cine_lib_story.gd (125): read in full
- cine_triggers.gd:23 repeats the four brazier names instead of QuestDB.BRAZIERS (quest_db.gd:12).
- cine_triggers.gd:25-27, :45, :50-53 the first-fire scene is forfeited, not deferred (ST-22).
- cine_lib_story.gd:34 `who: "Aurel"` (ST-7); :45, :59-61 the first-fire tilt aims ENE while the vortex is north (ST-6).
- cine_lib.gd: five intros, one grammar, offsets in boss heights: clean.

### Quest data files (all 31 quest_chains*.gd): every task parsed by script (names, givers, zones, avail, steps, positions, rewards,
outcomes, pickups); not read line by line except quest_chains.gd 1-330 and 577-660, quest_chains_story.gd 1-75,
quest_chains_bells.gd 1-40, quest_chains_wanderer.gd 1-30, quest_chains_ending.gd (all).
- Data checks run over all 161: every `alt` step index is in range; every find/gather/place step has a pickup; every talk/turnin has a
  `who`; every task has a reward and an outcome. Turn-ins to someone other than the giver: founder_peal (Elspeth -> Brannoc),
  salt_barrel (Orrin -> Dorrit), er_nave_fire (Fenn -> Maudlin), last_ringer (Iorweth's stations): all intended by their text.
- quest_chains.gd:228, :230 stale Ossuary coordinates (ST-5). :579 "Mother hung that door", :615 "Four woke the door" (ST-8).
  :604 garbled (ST-19).
- quest_chains_story.gd:17, :38, :40-61 (ST-3).
- core/life/village/village_reach_towns.gd:282 "The book has a line in it it never had before": doubled "it" reads as a typo.
- A crude scan of every string over 25 characters in core/story, core/life/village and the lore for doubled words, missing spaces after
  a full stop and double spaces found only that one (the rest were code).

### core/life/village/village_talk_db.gd (lines 194-242 read; rest not)
- :239 malformed say_if (ST-19).

## 11. Coverage table
"Full" = read line by line. "Part" = the lines named were read. "Data" = every task/pickup in it parsed and checked by script, not
read line by line. "No" = not read: another agent should sweep it.

| File | Lines | Read | Verdict |
|---|---|---|---|
| core/story/story.gd | 646 | Full | Sound; skip loses the drain; ending cards stacked (ST-10) |
| core/story/acts.gd | 203 | Full | Works; window/zone design is the problem (ST-1, ST-2, ST-14) |
| core/story/quest_db.gd | 138 | Full | Clean code; spine text issues (ST-4, ST-18) |
| core/story/dialogue_db.gd | 774 | Full | Best writing in the game; contradictions listed |
| core/story/quest_giver.gd | 236 | Full | Window per zone, not per giver (ST-1, ST-2) |
| core/story/quest_book.gd | 627 | Full | Solid; stale comment, toast names incomplete |
| core/story/aurel_voice.gd | 157 | Full | Good lines; spoils the reveal (ST-7) |
| core/story/aurel_lines.gd | 43 | Full | Good; reads the edict pick that ST-3 makes hard to set |
| core/story/drain_beat.gd | 31 | Full | Good idea; mechanic label (ST-17) |
| core/story/kindle_bells.gd | 39 | Full | Clean |
| core/story/wanderer_voice.gd | 45 | Full | Good; "Her mother's"; comment vs code |
| core/story/vow_voice.gd | 37 | Full | Clean |
| core/story/spoken.gd | 36 | Full | Clean |
| core/story/guide_lines.gd | 94 | Full | Dead "doors" step |
| core/story/quest_chains_ending.gd | 95 | Full | Strong text; unreachable (ST-1); contradictions |
| core/story/quest_chains_added.gd | 62 | Full | Clean |
| core/story/quest_chains.gd | 968 | Part (1-330, 577-660, 729-750, 798-836) + Data | Stale coords, stale bell lines |
| core/story/quest_chains_story.gd | 351 | Part (1-75) + Data | The Third Edict misplaced (ST-3) |
| core/story/quest_chains_bells.gd | 144 | Part (1-40) + Data | Consistent with "eight" |
| core/story/quest_chains_wanderer.gd | 72 | Part (1-30) + Data | Early task in late country (ST-14) |
| core/story/quest_chains_{deepen_a,deepen_b,deepen_c,door_payoffs,doors,east_marches,far_reaches_east,far_reaches_south,far_reaches_west,favours,favours2,r38_east,r38_south,r38_west,reach_towns,regions,regions2,regions3,signature,sky_chain,south_marches,star_crater,threshold,upward_falls,verbs,west_marches}.gd | 3,972 | Data only | Template skeletons (ST-11), long walks (ST-13); text not proof-read line by line |
| core/story/opening_shot.gd | 226 | Part (1-60, 130-132, 212-225) | Skip drops beats |
| core/story/guide.gd | 390 | Part (86-237) | Peal waypoint to the Marches (ST-4) |
| core/story/quest_track.gd | 255 | Part (100-230) | Task `at` beats real seal position (ST-5) |
| core/story/quest_markers.gd | 396 | Part (1-60, 215-240, 313-338) | next_bell prefers the Marches (ST-4) |
| core/story/quest_world.gd | 559 | Part (405-425) | Found tasks ignore acts (ST-14) |
| core/story/first_hour.gd | 69 | Part (40-69) | Clean in the part read |
| core/story/days.gd | 50 | Part (1-25) | Multi-night frame (ST-16) |
| core/story/chronicle.gd | 97 | Part (1-30) | - |
| core/story/verb_lantern.gd | 117 | Part (1-40) | Rules fine; distances not (ST-13) |
| core/story/{bell_mesh,bell_voice,defend,ember_trace,encounter_kit,escort,feature_tips,ledger_voice,long_ledger,long_ledger_data,map_sketch,objective_line,photo_mode,quest_pickup,quest_props,quest_runner,quest_trail,tally,trail_route,verb_kit,verb_world,ward_target,wayfarer}.gd | 3,893 | No | Sweep needed |
| core/cine/cine_triggers.gd | 59 | Full | Scene forfeited, not deferred (ST-22) |
| core/cine/cine_lib.gd | 135 | Full | Clean |
| core/cine/cine_lib_story.gd | 125 | Full | Aurel label; first-fire aim (ST-6, ST-7) |
| core/cine/cine_rig.gd | 125 | Part (30-60) | Anchor kinds listed in 7.1 |
| core/cine/{cine,cine_actor,cine_listen,cine_scene,cine_stage,cine_warm,talk_frame}.gd | 1,391 | No (cine.gd cue names grepped) | Sweep needed |
| core/world/realm/realm_discovery.gd | 335 | Full | Stale Ossuary subzone; hall named as the Waiting Field |
| core/world/realm/lore_db.gd | 655 | Part (lines 130-136, 240-275, 505-530, 580-592 + greps) | Bell and Stair contradictions (ST-6, ST-8) |
| ui/dialogue.gd | 681 | Full | Substring "solemn" bug; >9 choices |
| ui/codex.gd | 1,012 | No (player strings grepped) | Sweep needed |
| core/life/village/village_talk_db.gd | 521 | Part (194-242, greps) | Pell bug |
| core/life/village/village_cast_story.gd | 172 | Part (1-21) | Camps listed |
| core/life/village/village_cast_wanderer.gd | 132 | Part (1-40) | Iorweth presence by step |
| core/life/village/village_cast_travellers.gd | 85 | Part (1-20) | Marra/Tansy walk routes |
| core/life/village/village_cast.gd | (not counted) | Part (164-210 greps, 390-403) | RESTORE is good |
| core/life/village/{village_bark_db,village_reach_towns,village_east_marches,village_talk_west_marches,village_barks,village_talk}.gd | 1,490 | No (greps only) | Sweep needed |
Line totals in this slice: about 21,900. Read in full: about 4,600. Part: about 3,300. Data-checked: the 31 quest files (5,616 lines
by PROBLEMS.md's count). Not read: about 8,000.

## 12. Not checked
- Anything that needs the running game: how any scene looks, whether the first-fire and ending shots show the vortex (ST-6 gives the
  numbers: vortex_dir due north at ~50 deg, environment.tres:11; the ending crane looks at a point 90 m over the dais,
  cine_lib_story.gd:92, 97-101), whether the ending_door camera fits inside the Keg, the pacing of conversations.
- Whether (474,-86), (473,-84) (last_mile), (477,-81) (The Third Edict's tracks) and (477,-163) (rim_watch) are walkable without
  passing the summit ward: they are past the ward's z or outside every region by the numbers; the summit's geometry was not read.
- Whether riding a horse keeps a lantern-walk flame lit (verb_lantern.gd lists sprint, evade, hurt, water: riding not read).
- The player's actual level at boss 2 (progression is another seat's): ST-9 rests on the gates' numbers only.
- The simulation in 4.2 assumes every giver met and present and nothing else done; real counts at a moment depend on what the player
  has finished and which cast entries are present.
- The text of the 26 quest data files read only as data, the 23 core/story code files and 7 cine files marked "No", ui/codex.gd and
  the town/bark dialogue files: not proof-read line by line (see the coverage table).
- docs/THE_NIGHT.md (11,877 lines): only the parts the brief named were relevant; PROBLEMS.md says it was never merged.
- Memory note (from the user's memory, /areas/umbral-reaches.md): Luke thinks of the game as five acts, one per boss; the code's
  acts (acts.gd:25, seven stages; reach_state.gd:85-94, five acts) do not map one act to each boss (ST-9; PROBLEMS.md D1).
