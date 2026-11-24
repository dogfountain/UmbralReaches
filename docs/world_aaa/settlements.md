# Living settlements (Luke, 24 Nov: "make the world triple A; living settlements: crowds with routines, market bustle, chimney smoke, people working, children, animals in pens, carts moving")

The last lit places in a night that does not end. Hearthward and the three reach towns (Reedholm, Fallowmere, Lastlight) must
read as inhabited: people who work, gather, sleep and notice the wanderer, with the smoke, steam and lit windows that say so from
far off. Everything is placed from each settlement's own anchors (the towns moved in the 1.5x spread).

## What the best open worlds do (research)

Sources read (web search, 24 Nov). Where a source gave only press or fan observation and no developer detail, it is said so; no
talk's slides could be read, so nothing below claims more than the sources show.

- **Red Dead Redemption 2.** Fan "follow an NPC for a day" documentation and press (vgr.com "The Mundane Lives of NPCs";
  mein-mmo.de "What the NPCs do when you are not around"; pcgamer.com "NPCs lead interesting lives"; Business Insider's write-up
  of the DefendTheHouse video): each person has a day: to work in the morning, a drink at the saloon after, talk with a fellow,
  then sleep; one falls asleep with his head on the saloon table, another ends the day by his tent fire playing a harmonica.
  Rockstar's own pre-release talk (wccftech.com "Rockstar Talks About RDR2's Evolved NPCs") says the organic activities can be
  discovered by the player; the mechanism is not given. Lesson: a person is a *day* (work, drink, fire, bed), and every stage of
  it is a place the player can walk up to and watch.
- **Kingdom Come: Deliverance (I and II).** Warhorse's GDC talk "Supporting Thousands of NPCs in Kingdom Come: Deliverance and
  Kingdom Come: Deliverance II" (gdcvault.com/play/1035718; its description: thousands of characters follow their own routines
  whether or not the player interacts with them; KCD2 has nearly 2400 NPCs, about half in one city). Its slides were not readable.
  gamedev.net's summary and KCD2 patch notes (dexerto.com, "1.2 patch notes": "improved NPC daily schedules") show the schedules
  are data, and VICE's report of a mass exodus out of Kuttenberg at night shows what a schedule does when nothing checks it
  against the town's shape. Lesson: schedules are data per person, and a night's flow must be read against the place.
- **The Witcher 3.** Kotaku, "A day in the life of a Witcher 3 village"; PC Gamer, the quest designer Philipp Weber on the NPC
  simulation: the team put its effort into the day/night routines and almost none into reactions; villagers then reacted to
  danger without awareness (the "mothers dropping babies" story, otakukart.com / mein-mmo.de). Only some characters had full
  routines; the rest were crowd (Hearts of Stone has its own crowd entity, per modders). Lesson: routines are not enough;
  reactions (hush, shelter, gather) are the other half, and crowd people are cheaper entities than the cast.
- **Smart objects / behaviour objects** (academic: "Using Behavior Objects to Manage Complexity in Virtual Worlds", arxiv 1508.00377,
  and the thesis on open-world city ambience: a smart object carries its own usage behaviour and animation data, so ambient
  behaviours can be added without touching the person's AI). Lesson: put the *activity* on the place (a well, a stall, a fire,
  a shrine), let any person use it.
- **Crowd LOD** (modders' notes on Witcher 3: crowd NPCs are separate, cheaper entities; appearance quality follows LOD settings;
  CDPR's audio lead: crowd sound follows where crowds are). Lesson: full rigs near, cheap far, and sound only where people are.

## The design

### Smart spots (settle_sites.gd)
A settlement's spots are found from its OWN anchors at run time, never as world points. Hearthward: its walking nodes
(village_cast.gd NODES). A reach town: the `Town_*` world_poi host's centre plus the town's pieces within reach
(reach_towns_plan.gd PIECES), each read in its own frame (position, yaw, footprint). A site carries: house doors, chimneys and
window glows; the inn's door; the fire (the registry's nearest lit fire); the well; the shrine; stalls; haul pairs; pens;
strolling places; guard posts; a cart lane. Every spot is made real by the stage (a clear standing place, a clear walk).

| Spot | Where | Who uses it | Act (rig clip) |
|---|---|---|---|
| Market stall | Hearthward: green and Keg street; towns: beside a wain, rack, landing or store | trader, calling in babble, a hand raised to the near | stand + wave overlay |
| Smithy | the town smithies (the stage's smith, existing) | smith | hammer, sparks, **anvil ring now heard** |
| Chopping block | existing woodcutter | woodcutter | chop_wood, chips, **axe bite now heard** |
| Well and tub | Hearthward, Fallowmere, Lastlight | washer kneeling at a tub | mend (kneel, scrubbing) |
| Sack run | stall to a door | porter | sack carry (shuttle) |
| Shrine | Hearthward shrine, Lastlight shrine, Reedholm's heron pole | kneeler | mourn (kneel), rises now and then |
| Fire | each town's fire, Hearthward's green brazier | six logs; everyone at the gather hour | sit_talk (babble) |
| Inn | Hearthward Keg, Lastlight inn | half the settlement at the gather hour: in at the door | walk, hidden indoors |
| Children's ground | Hearthward by the Keg; each town's fire | two children chasing; the tagged one is it; a cheer | run, caught (cheer) |
| Lanes | each settlement's places | strollers, pausing, some in babble, stepping aside for the wanderer | walk, stand |
| Pens | a yard by a house, Fallowmere's fold, the stable front | hens, goats, pigs (stand-in creatures) | graze, wander, alert, flee, roost |
| Cart lane | Hearthward's road | a cart rolling there and back (when its model exists) | none until the model |
| Gate watch | Lastlight's watch house | a guard patrolling, leaning on his staff | shepherd loop |
| Pot | beside each fire | steam while the settlement is up | particles |
| Chimneys | every reach-town house; Hearthward's cottages (existing, now tied to their lamps) | smoke while the house's lamp is lit | particles |

### Routines (settle_clock.gd, read from night_registry `clock`, so the Moon Course and the eclipse move them)
`0 .. 0.55` WORK (the children play till 0.48); `0.55 .. 0.72` GATHER (half to the inn and in, half to a seat at the fire,
talking in babble; the fiddler and dancer play on their marks); `0.72 .. 0.97` SLEEP (to their own door and in; a third of the
workers keep the fire company until 0.90; the watch is up all night; the early risers (porter, water-bearer, net-mender, smith,
woodcutter, washer) wake at 0.93). Each person's hours are shifted by up to +-0.025 of the night by a hash of their id, so a
street empties over minutes, not in a frame. A house's lamp and hearth close at 0.74 .. 0.96 on a hash of the house: its smoke
thins and its window row (far card, pool, lent light) goes out about when its people have gone in. Hearthward's cottages keep the
existing Living Windows; their chimney smoke now follows the lamp. People who are far off at the sleeping hour are put to bed
unseen; they come out at the door they went in by.

### Reactions
- **Look and greet**: the wanderer within 6 m draws the head (existing); a wave now carries a word of babble (voices stay babble,
  `npc_voice.say`); strollers step aside when he comes through at speed.
- **Hush**: a foe within 34 m of a person: they fall silent (no babble, the talk eases off) and look at it.
- **Shelter**: a foe within 13 m: everyone but the watch, the priest, the shepherd and the drunk runs for their door and goes in;
  they come out six seconds after the foe is 30 m off or gone (folk_trades.gd stage_step).
- **Flee (the Gloom tide)**: the existing alarm; town people now run to their own door, not Hearthward's Keg 400 m away.
- **After a boss falls**: `Events.boss_slain` calls everyone not asleep out to the fire, cheering (75 s).
- Animals: hens, goats and pigs go on the alert at the wanderer within 7 m, run at a sprint within 3 m, flee a foe within 24 m or the tide.

### Density and crowd LOD
Hearthward had 17 folk and each town 5 to 9; the crowd adds up to `CAP` = 10 nameless people per settlement (settle_crowd.gd):
traders, a washer, two porters, a kneeler, two children, strollers, a guard where there is a watch. Looks are a fixed palette
(seven new bodies plus the folk's own protos reused), so the rig's mesh is a GenCache hit and one body serves many people.
LOD: a crowd person wakes at 66 m and sleeps at 78 m, inside the rig's 60 m mesh fade (nobody is processed past the fade); awake,
the folk actor already steps its routine every fourth frame beyond 55 m and poses at the villagers' distance rates, easing
between poses (folk_actor.gd), so far folk are low-rate and interpolated, never stepped. Per frame nothing allocates: the
routines read and write the person's own `data`; the animals write their MultiMesh buffers in place; smoke, steam and window
rows are updated twice a second.

## Files

New: `core/life/settle/` settle_clock.gd (the hours), settle_sites.gd (the places), settle_crowd.gd (the nameless folk),
settle_hearths.gd (smoke, windows, seats, steam), settle_stock.gd (animals, cart); `core/life/folk/folk_trades.gd` (routine,
reactions, the new roles). Changed: folk_roles.gd (routine hook, the flee to the person's own door, a greeting), folk_stage.gd
(sites, crowd, clock and foe in the shared context, per-person wake radii, stall and tub props, coming out of doors),
folk_more.gd (the anvil's and the axe's sounds).

## What the art and animation passes still owe (for Blender later)

Clips (the folk rig has none of these; the stand-ins are the acts above):
- `lean_counter` and `hawk_goods` (a trader leaning on the counter, then offering a thing with an open hand; and a beckoning call);
- `scrub_cloth` (washer at a tub: both hands, a wringing turn), `wring`;
- `pray_stand` and `pray_kneel_deep` (shrine: hands together, forehead bowed, with a long hold);
- `warm_hands` (standing at a fire, palms out, a shiver) and `sit_log_listen` / `sit_log_eat` (a bowl and a spoon) for the fire seats;
- `drink_mug` (the inn, in the doorway) and `door_close` / `door_knock` (going in, bolting the door when a foe is near);
- `shelter_crouch` and `shelter_peek` (a person caught outdoors when the foe is close);
- `cheer_arms_up` (the boss is down), `hug_child`, `lift_child`;
- `child_skip`, `child_hopscotch`, `child_clap_game` (the children's second and third games);
- `carry_two_buckets`, `carry_barrel_shoulder`, `push_handcart`, `lead_horse` (haulers and the carter);
- `hang_washing`, `feed_hens` (scatter grain), `milk_goat`, `mend_net_stand`, `sharpen_blade`.

Props and models:
- **Cart and draught horse** (`art/models/settle_cart.glb`, a cart with turning wheels; the draught horse in harness with a pull
  walk clip; settle_stock.gd already looks for the GLB and rolls it along Hearthward's lane; there is no cart until it exists);
- **Livestock**: hen (peck, scratch, roost), goat (graze, head-butt, bleat), pig and sheep, with the creature rig's gait and
  head bones; settle_stock.gd uses the plover, deer and boar meshes at a domestic scale until then;
- **Market stall** with awning and goods (folk_stage.gd `_stall` is a counter and an awning card), **washing tub and board**,
  **cooking pot on a tripod** (settle_hearths.gd `_pot`), **fire logs** (a worn log seat set), **a coop and a pig sty**,
  **a lantern bracket by each door**.
- A chimney in each reach-town model at the position in settle_sites.gd `HOUSES` (the smoke's offsets are estimates from the
  footprints: confirm them against the models when the town models are next opened).

## Tests that reach this

`night_life_test` (the folk stage and everything it builds) is the one the code graph names for folk_roles, folk_stage, folk_more
and folk_actor. `towns_test` and `town_map` exercise the towns' pieces the sites read. Run `tools/run_tests.sh` before a merge.

## What to capture (when Luke runs the game)

1. Hearthward at 0.1, 0.3, 0.6, 0.8 and 0.95 of the night: the green with its strollers and stalls; the gather (half the street
   gone into the Keg, the rest on the logs round the brazier); the sleeping hour (empty, windows going out); the grey (the early
   risers out).
2. Each town the same way, from the road and from inside: smoke from the houses, the pot's steam, the fire's six logs with sitters.
3. A foe walked into a town: the hush, the people running in; leaving: they come out.
4. A boss kill with a settlement in range of the fire: the cheer.
5. The pens (Fallowmere's fold, Lastlight's stable front) and the animals' alert at the wanderer.
6. Frame time at the busiest hour in Hearthward and Fallowmere (vsync off, uncapped, with --loading).
