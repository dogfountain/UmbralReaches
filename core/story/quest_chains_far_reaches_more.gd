extends RefCounted
## The Far Reaches' second turn (14 Dec, the content audit; data only, no class_name; quest_chains_added.gd merges it):
##   - the four deep halls (deep_halls.gd, the wonders): each thread that ended at a dungeon's door (the files' HOOKS)
##     now goes down it once that thread is handed in: the stair's head (the hall's `threshold_at`), then the end room (`reward_at`);
##     the pins are the halls' metadata as built, and zz/quests_reaches_test checks them against the `deep_hall` group
##   - the Drowned Tower and the Moonbridge (realm_layout.gd's signature landmarks) had no task: one tale each, found in the world
##   - the Bellfall and the Greyfell had a clause of a thread each: one task more apiece
## Existing step kinds and verbs only (docs/QUEST_VERBS.md). House style (docs/LORE.md): terse, concrete, dark.
##   wr_undercroft     The Second Stair (Siany)           the King's Undercroft: the stair's head, the end room
##   ds_cisterns       What the Bailiff Kept (Penn)       the Castellum Cisterns
##   ds_witch_cellar   The Root-Cellar (Hesper Lark)      the Witch's Cellar
##   er_nave_crypt     Below the Flood-Line (Maudlin)     the Nave's Crypt
##   st_tower_lamp     Who Trims the Lamp (Orrin Vail)    FOUND at the causeway's shore: the door, the night on the island
##   dn_moon_key       The Moon's Key (Dunstan Pike)      FOUND at the ring under the arch: three stones in the moon's order, the beam
##   er_ringers_round  The Ringers' Last Round (Coyle)    the ringers' boot-nails round the crater's lip, the night at the apron
##   wr_morning_count  The Morning Count (Gorse)          the keep's west bailey: the garrison's last count read off its wall

const FRW := preload("res://core/story/quest_chains_far_reaches_west.gd")
const FRS := preload("res://core/story/quest_chains_far_reaches_south.gd")
const FRE := preload("res://core/story/quest_chains_far_reaches_east.gd")

const ORDER := ["wr_undercroft", "ds_cisterns", "ds_witch_cellar", "er_nave_crypt", "st_tower_lamp", "dn_moon_key", "er_ringers_round",
	"wr_morning_count"]

## hall id -> [task, the HOOKS entry it follows]; the deep_hall group's `hall_id`s (zz/quests_reaches_test reads both)
const HALLS := {"kings_undercroft": ["wr_undercroft", FRW.HOOKS.kings_barrow], "castellum_cisterns": ["ds_cisterns", FRS.HOOKS.castellum],
	"witchs_cellar": ["ds_witch_cellar", FRS.HOOKS.witchs_hollow], "nave_crypt": ["er_nave_crypt", FRE.HOOKS.drowned_nave]}

const QUESTS := {
	"wr_undercroft": {"name": "The Second Stair", "giver": "siany", "zone": "westreach", "offer": true, "avail": FRW.HOOKS.kings_barrow.done,
		"where": "Siany, at the jetty's lamps in Reedholm",
		"text": "The kings' lamp shows ten feet of passage, and Siany has had the lamp-book's oldest page read to her again: the barrow has a second stair, north along the ridge from the door, cut for the ones who carried the lamps up. Nobody has gone down it since the Order took the duty. She wants to know what the carriers were carrying it to.",
		"steps": [
			{"kind": "visit", "at": Vector2(-528.0, 166.5), "r": 8.0, "label": "The King's Undercroft", "text": "Find the second stair's head on the kings' ridge, sixty paces north of the open door"},
			{"kind": "visit", "at": Vector2(-528.0, 97.5), "r": 6.0, "label": "The Undercroft's end room", "text": "Go down the second stair to the end room, under the ridge"},
			{"kind": "turnin", "who": "siany", "text": "Tell Siany where the second stair goes"},
		],
		"reward": {"ash": 30, "items": {"relic_fragment": 1, "ember_shard": 1}},
		"choose": [{"set": "ferryman", "slot": "lantern", "rarity": 2}, {"slot": "girdle", "rarity": 2}],
		"outcome": {"": "Siany listened with the book shut. 'A room of lamp-feet,' she said. 'Three hundred years of carriers, and each one set the old lamp down there and took a new one up.' She opened the book at the back, where the pages are blank, and ruled one line. 'Then that is where they go. Somebody should have told us.'"}},
	"ds_cisterns": {"name": "What the Bailiff Kept", "giver": "penn", "zone": "deepsouth", "offer": true, "avail": FRS.HOOKS.castellum.done,
		"where": "Reeve Penn, in the tithe barn's porch at Fallowmere",
		"text": "The water-keeper's page is in the tithe barn under a stone, and Penn has read it to the end now, the part in smaller hand: the cellars under the castellum, still wet, where the bailiff kept the Arches' tally of every barrel the water filled. Penn wants the tally. A reeve's sums do not come out with nine winters missing.",
		"steps": [
			{"kind": "visit", "at": Vector2(-168.0, 541.5), "r": 8.0, "label": "The Castellum Cisterns", "text": "Find the cisterns' stair in the fields west of the castellum, past the Arches' end"},
			{"kind": "visit", "at": Vector2(-99.0, 541.5), "r": 6.0, "label": "The bailiff's cellar", "text": "Wade the cisterns to the bailiff's cellar at their far end"},
			{"kind": "turnin", "who": "penn", "text": "Tell Penn what the bailiff's tally says"},
		],
		"reward": {"ash": 30, "items": {"relic_fragment": 1, "ember_shard": 1}},
		"choose": [{"set": "tally", "slot": "focus", "rarity": 2}, {"slot": "vestment", "rarity": 2}],
		"outcome": {"": "The tally ran to the night itself, a barrel a line, and then a line with no barrel: WATER STILL COMING. NOBODY TO FILL. Penn copied it into the barn's book in his own figures and added the column twice. 'It balances,' he said, as if that were a mercy. 'The water was owed nothing. We were.'"}},
	"ds_witch_cellar": {"name": "The Root-Cellar", "giver": "hesper", "zone": "deepsouth", "offer": true, "avail": FRS.HOOKS.witchs_hollow.done,
		"where": "Hesper Lark, at the farmhouse door in Fallowmere",
		"text": "The nail is in the witch's door and the price is paid, or is being. Hesper has not slept for the cellar: her grandmother said the hollow had a root-cellar under it where the burners left what they could not carry, and that what is left in a cellar is still owed for. She will not go. She wants to know what she owes.",
		"steps": [
			{"kind": "visit", "at": Vector2(339.0, 460.5), "r": 8.0, "label": "The Witch's Cellar", "text": "Find the root-cellar's door, north of the Hollow-Witch's door in the Southwood"},
			{"kind": "visit", "at": Vector2(339.0, 529.5), "r": 6.0, "label": "The cellar's end room", "text": "Go down through the roots to the cellar's end room"},
			{"kind": "turnin", "who": "hesper", "text": "Tell Hesper what the cellar keeps"},
		],
		"reward": {"ash": 30, "items": {"relic_fragment": 1, "ember_shard": 1}},
		"choose": [{"set": "kindler", "slot": "girdle", "rarity": 2}, {"slot": "lantern", "rarity": 2}],
		"outcome": {"": "Seed, you told her. Sacks of it, dry, every one marked with a farm's name, and a Lark's among them. Hesper laughed, once, badly. 'They left it for the spring,' she said. 'The burners. They knew the strips would want sowing and nobody would have any.' 'Then I owe a harvest. That I can pay.'"}},
	"er_nave_crypt": {"name": "Below the Flood-Line", "giver": "maudlin", "zone": "eastreach", "offer": true, "avail": FRE.HOOKS.drowned_nave.done,
		"where": "Sister Maudlin, at the shrine in Lastlight",
		"text": "The candle stands on the Nave's step, and in its light Maudlin's ringers saw a second door: the crypt the flood did not reach, cut into the rise behind the apse. The Precentor's people went down to it the night the water came, with the choir-books. Maudlin wants them found, or the place where they stopped.",
		"steps": [
			{"kind": "visit", "at": Vector2(481.0, 159.5), "r": 8.0, "label": "The Nave's Crypt", "text": "Find the crypt's stair on the rise north of the Drowned Nave"},
			{"kind": "visit", "at": Vector2(412.0, 159.5), "r": 6.0, "label": "The crypt's end room", "text": "Go down the crypt to its end room, knee-deep"},
			{"kind": "turnin", "who": "maudlin", "text": "Tell Maudlin where the choir stopped"},
		],
		"reward": {"ash": 30, "items": {"relic_fragment": 1, "ember_shard": 1}},
		"choose": [{"set": "bell", "slot": "girdle", "rarity": 2}, {"slot": "focus", "rarity": 2}],
		"outcome": {"": "The books were on the end room's daises, shut, dry, a lamp-stub on each. The choir had sung the office to the end and gone back up into the water. Maudlin heard it with her eyes closed. 'Compline,' she said. 'They finished compline.' She rang the shrine's bell once that night, at the hour, for the first time in nine winters."}},
	"st_tower_lamp": {"name": "Who Trims the Lamp", "giver": "orrin", "zone": "stillwater", "offer": true,
		"where": "the stepping stones' shore, south of the Drowned Tower",
		"found_at": Vector2(318.0, 44.0), "found_r": 9.0, "found_prop": "page",
		"found_say": "A punt's painter is tied off on the first stepping stone, the knot fresh. Out on the island the tower's window is lit, and the lamp in it is trimmed. Somebody crossed tonight.",
		"text": "The Drowned Tower's lamp has burned every night of the nine winters, and Orrin Vail in Saltmarket has sold oil to nobody who rows out. Somebody trims it. The stones are a jump apart, never a swim, and somebody has been jumping them in the dark with a full can.",
		"steps": [
			{"kind": "visit", "at": Vector2(322.0, 4.5), "r": 7.0, "label": "The Drowned Tower", "text": "Jump the stepping stones out to the tower's door"},
			{"kind": "vigil", "at": Vector2(322.0, 4.5), "r": 8.0, "time": 45.0, "gloom": 0.5, "label": "The tower's door", "noun": "island", "prop": "lantern_lit",
				"waves": [{"at": 12.0, "kinds": ["wretch"], "n": 2, "say": "Things come up out of the lake onto the island's rock, to the light."},
					{"at": 30.0, "kinds": ["husk"], "n": 1, "say": "A long shape stands up in the shallows and walks for the door."}],
				"held": "Near dawn the window gutters and is trimmed again from inside. Nobody came up the stones, and the stair was empty when you looked.", "away": "Back to the door. Whoever trims it comes when someone is there to see.",
				"text": "Wait at the door through the night for whoever trims the lamp ({t} s)"},
			{"kind": "turnin", "who": "orrin", "text": "Tell Orrin who trims the lamp"},
		],
		"reward": {"ash": 24, "items": {"relic_fragment": 1}},
		"choose": [{"slot": "lantern", "rarity": 2}, {"slot": "vestment", "rarity": 2}],
		"outcome": {"": "'Nobody,' Orrin said. 'You sat there all night and nobody.' He weighed it like oil. 'Then it is not the lamp's keeper that wants watching. It is the lamp.' He has put a can of the good oil on the shore stone every week since, and every week it is gone, and he has stopped writing it down."}},
	"dn_moon_key": {"name": "The Moon's Key", "giver": "dunstan", "zone": "downs", "offer": true,
		"where": "the ring of standing stones under the Moonbridge",
		"found_at": Vector2(0.0, 338.9), "found_r": 9.0, "found_prop": "page",
		"found_say": "A drover's tally-stick lies on the ring's slab, notched in threes. Dunstan Pike's mark is burned in the end. The beam stands on the slab and the stick is dry under it.",
		"text": "Dunstan Pike drove sheep over the downs' crest every autumn and stopped at the ring for the beam, as his father did. The fifth stone is carved, and the drovers had a rhyme for the three it faces, to be touched in the moon's order when the beam lands. He has not been back since the Night. He left his tally on the slab.",
		"steps": [
			{"kind": "order", "at": Vector2(0.0, 338.9), "label": "The ring's stones",
				"text": "Touch the three stones the carved one faces, in the moon's order: rising, high, setting",
				"things": [
					{"key": "rise", "at": Vector2(-3.9, 336.6), "prop": "headstone", "name": "the east-facing stone", "text": "A crescent cut low on the stone, horns up. Rising. The stone is warmer than the night."},
					{"key": "high", "at": Vector2(0.0, 334.4), "prop": "headstone", "name": "the north stone", "text": "A full ring, worn nearly smooth by hands. The beam slides an inch along the slab toward you."},
					{"key": "set", "at": Vector2(3.9, 336.6), "prop": "headstone", "name": "the west-facing stone", "text": "A crescent cut high, horns down. Setting. Under the arch the hum drops a tone and holds."},
				],
				"order": ["rise", "high", "set"],
				"wrong": "The stone under your hand is only a stone. The beam stays where it is. Begin with the moon rising.",
				"wrong_spawns": {"kind": "wretch", "n": 1},
				"done": "Rising, high, setting. The beam settles on the slab like a hand laid flat."},
			{"kind": "vigil", "at": Vector2(0.0, 338.9), "r": 7.0, "time": 40.0, "gloom": 0.4, "label": "The beam", "noun": "ring", "prop": "mark",
				"waves": [{"at": 15.0, "kinds": ["gaunt"], "n": 2, "say": "Things come up the crest out of the downs' dark, to the silver."}],
				"held": "The beam slides off the slab and down the far side of the ring, and the key is turned, whatever it opens.", "away": "Back into the ring. The beam wants someone standing in it.",
				"text": "Stand in the beam on the slab until the moon moves it off ({t} s)"},
			{"kind": "turnin", "who": "dunstan", "text": "Give Dunstan his tally back, and tell him the key was turned"},
		],
		"reward": {"ash": 24, "items": {"relic_fragment": 1}},
		"choose": [{"slot": "focus", "rarity": 2}, {"slot": "girdle", "rarity": 2}],
		"outcome": {"": "Dunstan turned the stick over and counted the notches with his thumb. 'Thirty-one autumns,' he said. 'My father's thirty before that.' He did not ask what the key opened. 'Nothing, likely. You turn it so it is turned.' He cut one more notch, a small one, and put the stick in his coat."}},
	"er_ringers_round": {"name": "The Ringers' Last Round", "giver": "coyle", "zone": "eastreach", "offer": true, "avail": "qd:er_ringers_candle",
		"where": "Serjeant Coyle, at the East Gate in Lastlight",
		"text": "The eighth bell came down in the Bellfall and the ringers went out to it in the first week, six of them, in nailed boots, to ring it where it lay. Coyle let them through the gate. Nobody let them back. He has heard the boot-nails are still in the lip's stone, and he wants their round walked to its end.",
		"steps": [
			{"kind": "tracks", "r": 10.0, "label": "The ringers' boot-nails",
				"text": "Follow the ringers' boot-nails from the fire at the crater's west lip round to its south side ({n}/{of})",
				"marks": [
					{"at": RealmReaches.CRATER_C + Vector2(-26.0, -3.5), "text": "Nail-marks in the lip's stone, six men in step. They walked as a team walks to a tower, in their order, without talking."},
					{"prop": "rope", "at": RealmReaches.CRATER_C + Vector2(-20.0, 8.0), "text": "A bell-rope's tail, burned through, coiled the way a ringer coils it when the peal is over. The marks go on round."},
					{"at": RealmReaches.CRATER_C + Vector2(-14.0, 15.5), "text": "The six become five, and the fifth set drags a heel. Someone was carried from here."},
					{"prop": "cairn_up", "at": RealmReaches.CRATER_C + Vector2(-4.0, 21.0), "text": "The marks stop on the apron, facing the bell. Six cairn stones in a row, one for each, and the fourth fallen over."},
				]},
			{"kind": "vigil", "at": RealmReaches.CRATER_C + Vector2(-5.0, 22.5), "r": 8.0, "time": 50.0, "gloom": 0.6, "label": "The ringers' apron", "noun": "cairns", "prop": "cairn_up",
				"waves": [{"at": 14.0, "kinds": ["wretch"], "n": 2, "say": "The crater gives up what it has, one at a time, up the scree."},
					{"at": 34.0, "kinds": ["gaunt"], "n": 2, "say": "Something tolls in the crater's floor, flat, and the dark comes up the slope to answer it."}],
				"held": "The fourth cairn stone is stood up again, and the bell below says nothing all night.", "away": "Back to the apron. The cairns are kept by whoever stands by them.",
				"text": "Stand the fourth cairn up and keep the apron through the night ({t} s)"},
			{"kind": "turnin", "who": "coyle", "text": "Tell Coyle where the round ended"},
		],
		"reward": {"ash": 26, "items": {"relic_fragment": 1, "ember_shard": 1}},
		"choose": [{"set": "bell", "slot": "lantern", "rarity": 2}, {"slot": "vestment", "rarity": 2}],
		"outcome": {"": "Coyle took the gate key off his belt and turned it over. 'Six cairns,' he said. 'So somebody came back for them, after. Or one of them did.' He did not say which. He wrote six names on the gate's inside post with a nail, low down where the guard would see them every night, and scored the fourth through and wrote it again."}},
	"wr_morning_count": {"name": "The Morning Count", "giver": "gorse", "zone": "westreach", "offer": true, "avail": "qd:wr_stand_down",
		"where": "Gorse, at the eel weirs in Reedholm",
		"text": "Gorse's grandfather marched up to the Greyfell in the Order's last levy and was counted at the keep every dawn after. The count was chalked on the west bailey's wall, by name, under cover of the crag, and Gorse has a notion it is still there. He wants to know the last morning his grandfather was counted.",
		"steps": [
			{"kind": "visit", "at": Vector2(-506.0, -167.0), "r": 12.0, "label": "The Broken Keep's west bailey", "text": "Climb to the Broken Keep's west bailey on its terrace"},
			{"kind": "clues", "at": Vector2(-506.0, -167.0), "r": 10.0, "need": 2, "label": "The bailey's wall",
				"text": "Read the garrison's count off the bailey ({n}/{of} read)",
				"clues": [
					{"key": "rows", "at": Vector2(-509.0, -164.5), "prop": "tablet", "name": "chalked rows", "text": "Rows of names in chalk under the crag's lip, each row a dawn, each name ticked. The rows run for a winter and a half. The rain never reached them."},
					{"key": "gap", "at": Vector2(-503.5, -169.0), "name": "a gap in the rows", "text": "Halfway down, a row with every name ticked and none crossed, and then the next row starts without the ticks. Someone kept calling the roll after nobody answered."},
					{"key": "wade", "at": Vector2(-506.0, -171.0), "prop": "tablet", "name": "a name scored deep", "text": "GORSE, T., OF REEDHOLM, cut into the stone under the chalk, not written. The last tick beside it is the morning of the Night. The ones after are in another hand."},
				]},
			{"kind": "turnin", "who": "gorse", "text": "Tell Gorse the last morning his grandfather was counted"},
		],
		"reward": {"ash": 24, "items": {"relic_fragment": 1}},
		"choose": [{"set": "ferryman", "slot": "vestment", "rarity": 2}, {"slot": "girdle", "rarity": 2}],
		"outcome": {"": "Gorse heard the date and nodded as if it were a tide. 'The morning of,' he said. 'Then he stood the night.' He did not ask about the other hand that went on ticking. He went down to the weirs and lifted the first one, and let it stand open, and has never set it since."}},
}
