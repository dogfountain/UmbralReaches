extends RefCounted
## Two more long tasks for the night's last miles: the Rift's rim (The Watch on the Rim) and the summit's approach (Lamps for the Last Mile) (docs/STORY.md "the regions' long tasks"). Each has a coal carried a long way through country that has not been walked with a light for nine winters,
## and a thing left standing for the pick (30 Nov, ST-11: its own shape each): the Watch stands the last watch at the Threshold
## before the walk; the Last Mile is walked in the dark and read at the tower. Old saves: core/story/quest_migrate.gd MAPS. Offered by an existing giver once their earlier task is handed in. House style (docs/LORE.md).
## Registered through quest_chains_added.gd. No class_name.

const ORDER := ["rim_watch", "last_mile"]

const QUESTS := {
	"rim_watch": {"name": "The Watch on the Rim", "giver": "coyle", "zone": "rift", "offer": true, "shape": 2, "avail": "qd:ll_gate",
		"where": "Serjeant Coyle, at the East Gate in Lastlight",
		"text": "Serjeant Coyle's postern has been shut nine winters against what knocks, and he has never once looked to the rim, where the knocking comes from. He has men enough for a watch, if they had a reason. Go down into the Rift to the Pilgrims' Threshold, at the foot of the pilgrims' stair, read what the last watch left, stand the watch they did not finish, follow their way back up the Descent to the last bell's stone on the Lip, take its flame to the east gate, and decide whether Lastlight keeps a watch on the rim at all.",
		"steps": [
			{"kind": "clues", "at": Vector2(450.6, -37.4), "r": 12.0, "need": 2, "label": "The Pilgrims' Threshold",
				"text": "Read the Threshold for what the last watch left ({n}/{of} read)",
				"clues": [
					{"key": "chapel", "at": Vector2(448.6, -37.2), "name": "the chapel at the stair's foot", "text": "A small chapel with a hole in its roof the shape of a star, and under the hole a floor swept every day for nine winters. A broom stands in the corner. Somebody sweeps it who is not here, and the swept place is always exactly under the stars."},
					{"key": "log", "at": Vector2(451.8, -39.8), "prop": "book", "name": "a watch-log", "text": "A watch-log chained to a post: FIRST WATCH: SKY TURNING. SECOND WATCH: SKY TURNING. And so down the page, the same two words, every watch, every night, in a dozen hands. The last entry is in no hand at all, only a pen laid on the line."},
					{"key": "cloak", "at": Vector2(451.4, -34.6), "name": "a watchman's cloak", "text": "A cloak on a peg, Lastlight's grey, with a watch-badge pinned to it: a lamp, and under the lamp, a door. The pin is bright. Whoever took the post did not leave in a hurry, and did not come back, and did not take their cloak."},
				]},
			{"kind": "vigil", "at": Vector2(450.6, -37.4), "r": 9.0, "time": 50.0, "gloom": 0.6, "label": "The Pilgrims' Threshold", "noun": "watch", "prop": "lantern_lit",
				"waves": [{"at": 10.0, "kinds": ["husk"], "n": 2, "say": "Up off the crust come the ones the last watch was set against, slow, as if the log had called them."},
					{"at": 26.0, "kinds": ["gaunt"], "n": 3, "say": "Something tall stands where the chapel's light ends and looks up through the star in the roof, and does not come in."},
					{"at": 40.0, "kinds": ["husk"], "n": 2, "say": "Through the roof the sky turns. You find you have written it in the log yourself: SKY TURNING."}],
				"held": "The watch is stood. The swept place under the roof's star is still swept, and the pen is no longer laid across the line: the line has your mark on it.", "away": "Go back to the chapel. A watch is kept at its post, or it is not kept.",
				"text": "Stand the last watch at the Threshold, where the log stops ({t} s)"},
			{"kind": "tracks", "r": 12.0, "label": "The Descent",
				"text": "Follow the watch's way back up the Descent to the last bell's stone on the Lip ({n}/{of})",
				"marks": [
					{"at": Vector2(455.4, -26.8), "text": "A watchman's brazier at the Foot, the last cool stone before the crust, tipped on its side, cold, with a ring of burnt wood round it where a fire was kept all one winter. Beside it a bone needle and a thread, and a half-mended glove, as if the mender had been called away."},
					{"at": Vector2(445.0, -23.0), "text": "The Descent's lowest landing. A boot-print in the ash, nine winters old, going down, with a second beside it, bare, small, a child's. Nobody who left a mark has come up this way since."},
					{"at": Vector2(445.8, -9.5), "text": "The first landing, and the Rift below it: black crust all the way to the Ward Crag, and the fire pouring out of the crag's side into the lake. The wind comes up off the crust warm and smelling of rain. Nobody has stood here and not looked down."},
					{"prop": "tablet", "at": Vector2(459.8, -5.4), "text": "The last bell's stone, on the Lip where the Stair began, cut short at its name and finished with a nail: HE WAS CALLED IORWETH. At its foot a candle-stub, lit, by whom you do not know, burning the colour of milk."},
				]},
			{"kind": "find", "text": "Take a flame from the candle at the last bell's stone, in the lantern"},
			{"kind": "lantern_walk", "from": "rim_watch_coal", "to": Vector2(508.25, 71.25), "r": 8.0, "label": "Lastlight's east gate",
				"relight": "Take another flame from the candle at the last bell's stone.",
				"arrive": "You light the east gate's wick from the rim's flame. The postern, for the first time in nine winters, has a light on its inside, and the dark on the other side of the wood, you could swear, leans toward it, politely, like a guest at a window.",
				"text": "Carry the rim's flame from the Lip to Lastlight's east gate. Walk it, the whole way: a run, a roll, a blow or deep water puts it out"},
			{"kind": "place", "text": "Decide whether Lastlight keeps a watch on the rim: send a watch up, take the watch down, or leave the gate lit and the rim alone"},
			{"kind": "turnin", "who": "coyle", "text": "Tell Coyle whether the rim keeps a watch"},
		],
		"alt": {"up": {6: "Tell Coyle the watch goes up with a broom"}, "down": {6: "Tell Coyle the watch comes down"}, "gate": {6: "Tell Coyle the gate stays lit"}},
		"reward": {"ash": 40, "items": {"relic_fragment": 2, "ember_shard": 1}},
		"choose": [{"set": "kindler", "slot": "lantern", "rarity": 3}, {"set": "bell", "slot": "focus", "rarity": 3}, {"set": "tally", "slot": "girdle", "rarity": 3}],
		"leaves": {"up": {"at": Vector2(507.75, 71.75), "prop": "lantern_lit"}, "down": {"at": Vector2(507.75, 71.75), "prop": "page"}, "gate": {"at": Vector2(507.75, 71.75), "prop": "lantern_lit"}},
		"outcome": {"up": "Coyle read the rota twice, and then, slowly, crossed his own name into the twelfth row. 'A broom,' he said. 'The cleanest watch the garrison ever stood. Nine winters, and the first thing we needed was somebody to sweep.' He put his cap on and took it off again, and went to find a broom.",
			"down": "Coyle closed the log and sat on the guardhouse bench with it on his knees. 'Still,' he said. 'It says still.' He did not look as if he believed it, and did not look as if he minded. 'A watch that is stood down is not a watch that failed. It is a watch that was told it could go home.'",
			"gate": "'Lit.' Coyle looked at the wick for a long time. 'I have been afraid of that gate for nine winters.' He pulled his chair to the postern, and sat down in front of it with a cup of tea, facing the draught. 'If something is going to knock, I should like to be sitting down.'",
			"": "The count was left as it was."}},
	"last_mile": {"name": "Lamps for the Last Mile", "giver": "isolde", "zone": "summit", "offer": true, "shape": 2, "avail": "qd:ll_oil",
		"where": "Old Isolde, in the lamp tower at Lastlight",
		"text": "Isolde has kept the last lamp sixty years, and the last mile past it, from the Crossing's foot to the summit's ward, has never had a lamp of its own: the Order forbade them, by Edict II, and every pilgrim walked it in the dark. She wants the mile lit before she dies, or at least begun. Walk it first, in the dark, from the Lip to the ward, and count the places the Order cut for lamps. Take a coal from the cold lamp at the head of the Ward Stair, carry it back to her tower, and decide what the last mile's lamps are to say.",
		"steps": [
			{"kind": "tracks", "r": 12.0, "label": "The last mile",
				"text": "Walk the last mile from the Crossing's foot to the ward, in the dark, counting the places for a lamp ({n}/{of})",
				"marks": [
					{"at": Vector2(445.8, -9.5), "text": "A place on the Descent's first landing, flat, where a post could stand, and a hole in the rock beside it, drilled and never filled: the Order's mason cut the sockets for lamps, and then the Edict came, and he stopped, and left the holes."},
					{"at": Vector2(473.4, -36.4), "text": "A second socket, on the isle in the crust, far below and on, with an iron ring set in it, rusted, and a hook. A lamp was to have hung here. The ring is bright where a hand has held it, a hand that came, and looked, and did not hang anything."},
					{"at": Vector2(469.0, -50.6), "text": "A third at the crag's door, and a fourth beyond it: a line of sockets across the crust and up the stair inside the crag, drilled at the exact interval for a lamplighter's round. It is the plan of a road that was designed, and forbidden, and never lit."},
					{"at": Vector2(463.0, -66.2), "text": "The mile ends at the head of the stair, under the ward, and far behind you, down the whole of it, is Lastlight's lamp, the tower's own light. For the first time on the walk you can see your own hands. Sixty years of one lamp, and a mile of sockets, and an old woman at the top of her tower who has counted them."},
				]},
			{"kind": "find", "text": "Take a coal from the cold lamp at the head of the Ward Stair, in the lantern"},
			{"kind": "lantern_walk", "from": "last_mile_coal", "to": Vector2(512.25, 70.25), "r": 8.0, "label": "Isolde's lamp tower",
				"posts": [Vector2(463.0, -6.0)],
				"relight": "Take another coal from the cold lamp at the head of the Ward Stair.",
				"arrive": "You carry the Crossing's coal up the tower's stair and lay it beside the flame that has burned sixty years. The two lights lean together. From the window, down the whole mile of dark, one socket, very far off, seems to be waiting for a post.",
				"text": "Carry the Crossing's coal down the Ward Stair, back over the Cinder Way and up the Descent, to Lastlight's lamp tower. Walk it, the whole way: a run, a roll, a blow or deep water puts it out"},
			{"kind": "clues", "at": Vector2(509.25, 69.25), "r": 12.0, "need": 2, "label": "The lamp tower",
				"text": "Read the tower for what sixty years of one lamp means ({n}/{of} read)",
				"clues": [
					{"key": "book", "at": Vector2(506.85, 70.85), "prop": "book", "name": "the lamp-book", "text": "Isolde's lamp-book, sixty years of dusks, each with its weather. At the back, in the last quire, in her careful hand, a plan: a mile, a post every fifty paces, sockets numbered from one to nineteen. It is ruled, and measured, and signed, and has never been shown."},
					{"key": "stair", "at": Vector2(509.25, 71.65), "name": "the tower's stair", "text": "The tower's stair, ninety steps, with a handrail worn by her hand, and at the top a window facing north. From the window you can see the whole mile, and the sockets, and the dark, and the Crowns behind it, black on a still sky."},
					{"key": "cup", "at": Vector2(511.65, 72.45), "prop": "cup", "name": "a cup left out", "text": "A cup of tea at the window, left out, cold, and beside it a second cup, clean, turned down. She has laid a place for the lamplighter who will come. She laid it nine winters ago, and again each dusk."},
				]},
			{"kind": "place", "text": "Decide what the last mile's lamps say: light the first socket, light every one, or leave one dark"},
			{"kind": "turnin", "who": "isolde", "text": "Tell Isolde what the lamps will say"},
		],
		"alt": {"first": {5: "Tell Isolde the first lamp is lit"}, "all": {5: "Tell Isolde all nineteen are lit"}, "dark": {5: "Tell Isolde the last socket is left dark"}},
		"reward": {"ash": 40, "items": {"relic_fragment": 2, "ember_shard": 1}},
		"choose": [{"set": "kindler", "slot": "lantern", "rarity": 3}, {"set": "bell", "slot": "focus", "rarity": 3}, {"set": "tally", "slot": "girdle", "rarity": 3}],
		"leaves": {"first": {"at": Vector2(511.75, 69.75), "prop": "lantern_lit"}, "all": {"at": Vector2(511.75, 69.75), "prop": "lantern_lit"}, "dark": {"at": Vector2(511.75, 69.75), "prop": "lantern_cold"}},
		"outcome": {"first": "Isolde stood at the window for a long time. 'One,' she said. 'It is all I asked. It is a great deal.' She took the third cup down from its hook, and set it, carefully, beside the others, and for the first time in your hearing she sat, and let the tower keep its own lamp.",
			"all": "'All nineteen.' Isolde read her plan over twice with her finger on the ruled lines, and then she laughed, helplessly, and put her hand to her face. 'Exactly as drawn. I never thought it would be exactly as drawn. I thought something would go wrong.'",
			"dark": "'One left dark.' Isolde nodded very slowly. 'For whoever is last. Yes. It is the lamplighter's last courtesy: you always leave a place.' She went to the window, and looked down the mile, and found the gap at once, as one finds the empty chair at a table.",
			"": "The count was left as it was."}},
}

const PICKUPS := {
	"rim_watch_coal": {"quest": "rim_watch", "step": 3, "near": Vector2(459.4, -4.6), "kind": "lantern_lit", "name": "the last bell's candle", "verb": "Take a flame from",
		"say": "The candle at the last bell's stone burns the colour of milk, in no wind. When you touch your lantern to it, the flame takes without a flicker, and the candle goes on burning as if you had not touched it. A watch-flame is a thing that can be shared without being lessened."},
	"rim_watch_place": {"quest": "rim_watch", "step": 5, "near": Vector2(507.25, 71.25), "kind": "place", "name": "the east gate", "verb": "Decide at", "conv": "story_rim_watch",
		"say": "The east gate."},
	"last_mile_coal": {"quest": "last_mile", "step": 1, "near": Vector2(461.8, -66.6), "kind": "lantern_lit", "name": "the cold lamp at the head of the Ward Stair", "verb": "Take a coal from",
		"say": "A lamp at the head of the Ward Stair, under the ward, cold, a bed of black ash in it. It is the only lamp the Order allowed on the last mile, and it was never lit. When you touch your lantern to the ash a coal wakes, as if it had been tidied and left for an occasion."},
	"last_mile_place": {"quest": "last_mile", "step": 4, "near": Vector2(511.25, 69.25), "kind": "place", "name": "the tower's window", "verb": "Decide at", "conv": "story_last_mile",
		"say": "The tower's window."},
}

const CONVS := {
	"story_rim_watch": {"name": "The Watch on the Rim", "start": [["qat:rim_watch:5", "here"], ["", "gone"]], "nodes": {
		"here": {"say": "The rim's flame burns on the inside of the east gate, and the bar is down, and beyond it the draught breathes under the postern. Down on the rim a watch-log has a new last line, in your hand.", "who": "", "choices": [
			{"text": "Send a watch up to the Threshold, with a lamp, and a broom.", "to": "up"},
			{"text": "Take the watch down. The rim has been watched enough.", "to": "down"},
			{"text": "Leave the east gate lit, and the rim alone. Let whatever knocks see the light.", "to": "gate"},
			{"text": "Not yet.", "to": ""},
		]},
		"up": {"say": "You write it on the rota yourself: a watch of two, a lamp, a broom, a week at a time. It is the twelfth row, and Coyle crosses out the rubbed-out name and writes his own. The chapel at the stair's foot, by the end of the month, has a swept floor and a person to sweep it.", "who": "", "do": "qp:rim_watch:up,qa:rim_watch", "next": ""},
		"down": {"say": "You tell Coyle to stand the garrison down from the rim. He does not argue. The watch-log is closed, and its last line, in his own hand, is: SKY STILL. It is the first time in nine winters that the two words have been different.", "who": "", "do": "qp:rim_watch:down,qa:rim_watch", "next": ""},
		"gate": {"say": "You leave the wick burning in the gate's lantern and go. Whatever is on the far side may come to the postern if it wishes, and find a lit window, and a stone doorstep, and no one there to be afraid of it.", "who": "", "do": "qp:rim_watch:gate,qa:rim_watch", "next": ""},
		"gone": {"say": "The place stands as you left it.", "who": "", "next": ""},
	}},
	"story_last_mile": {"name": "Lamps for the Last Mile", "start": [["qat:last_mile:4", "here"], ["", "gone"]], "nodes": {
		"here": {"say": "The Crossing's coal burns beside a flame sixty years old, and Isolde's plan lies open at the last quire: a mile, nineteen sockets, ruled and measured and never shown. You have walked every one of them in the dark.", "who": "", "choices": [
			{"text": "Light the first socket only, at the Crossing's foot, and let the rest follow.", "to": "first"},
			{"text": "Light all nineteen, in one night, with Isolde's plan in your hand.", "to": "all"},
			{"text": "Light all but one. Leave the nineteenth dark, for whoever is last.", "to": "dark"},
			{"text": "Not yet.", "to": ""},
		]},
		"first": {"say": "You carry the coal down the mile at dusk and set it in the first iron ring. The lamp takes. It is a small light, and it is the beginning of a thing. Isolde, at the window, sees it, and says nothing, and lays a third cup.", "who": "", "do": "qp:last_mile:first,qa:last_mile", "next": ""},
		"all": {"say": "It takes the whole night, and you carry the coal a socket at a time, through the dark, and by dawn the mile is a line of nineteen lights, evenly spaced, to the summit's ward. It is the first thing in nine winters that is exactly as the plan said.", "who": "", "do": "qp:last_mile:all,qa:last_mile", "next": ""},
		"dark": {"say": "You light eighteen, and leave the last socket bare, at the mile's far end, below the ward. It is a gap the width of a lamp. It looks, from the tower, like a place laid for someone, and Isolde sees what you meant, and nods.", "who": "", "do": "qp:last_mile:dark,qa:last_mile", "next": ""},
		"gone": {"say": "The place stands as you left it.", "who": "", "next": ""},
	}},
}
