extends RefCounted
## What the off-road destinations say (explore_sites.gd; docs/world_aaa/exploration.md): a name and a line for the discovery
## banner, and one to three pages each, terse and dark (docs/LORE.md). Every pool is drawn by site number so a Realm reads the
## same every build. Nothing here names a coordinate.

## kind -> [[name, banner line], ...]
const NAMES := {
	"tower": [["The Leaning Watch", "a fire on the roof, and nobody to keep it"], ["Corbel's Lookout", "a climb for a chest and a view"], ["The Last Eye", "the watch that saw it coming"]],
	"chantry": [["The Fallen Chantry", "the roof came down on the choir"], ["Saint Orrin's Cell", "a vault under the broken nave"], ["The Silent Chapel", "the bell was taken, the dead were not"]],
	"camp": [["The Reavers' Hollow", "a fire where no road goes"], ["The Deserters' Camp", "the Order's coats, worn by the wrong men"], ["Skarn's Rest", "a banner of teeth"]],
	"lair": [["The Gnawing Den", "something lives in the rock and keeps what it takes"], ["The Alpha's Hollow", "bones laid out like a tally"], ["The Scratch", "claw marks to the height of two men"]],
	"barrow": [["The Sunken Barrow", "a door in the hill that was shut from inside"], ["Hob's Mound", "the old kings did not lie easy"], ["The Cold Cairn", "blue fire on a grave"]],
	"stones": [["The Counting Stones", "five stones that want touching in order"], ["The Whisper Ring", "the stones remember who came first"], ["The Moon-Reckoners", "notches for every night they kept"]],
	"wreck": [["The Beached Hull", "a boat, a long way from any road"], ["The Ferryman's Grave", "the lake gave it back"], ["The Drowned Keel", "the lantern still burns on the stern"]],
	"farm": [["The Burned Farm", "a pale light in the doorway"], ["Thrale's Steading", "the fire took the house and left the dog"], ["The Ash Field", "somebody still sets a place at the table"]],
	"witch": [["The Hedge-Witch's Hut", "green smoke, and a door left open"], ["Old Marren's Cauldron", "she was not hanged; she was fed"], ["The Root-Mother's Kitchen", "bundles hang where the roof was"]],
	"bones": [["The Giant's Rest", "ribs like the arches of an abbey"], ["The Fallen Titan", "something that size does not just die"], ["The Long Skull", "two cold lights in the sockets"]],
	"battlefield": [["The Field of Banners", "the war ended; the armies did not leave"], ["The Pike Lines", "ten thousand stood here, and they are still standing"], ["Marrow Field", "a hundred graves, and the banners are fresh"]],
}

const POOLS := {
	"tower": [
		["The watch log", "The fire on the roof was lit every dusk for sixty years. The last entry is in a different hand and says only: it is not the fire they come to, it is the one who lights it. The ladder was kicked down, from the top."],
		["Scratched in the parapet", "FOUR OF US UP HERE, THREE FIRES LEFT. IF THE BEACON GOES OUT THE ROAD IS LOST. IT WENT OUT. WE WATCHED THE ROAD GO."],
	],
	"chantry": [
		["The sexton's ledger", "Forty-one buried under the nave, none of them quiet. I locked the vault and told the choir it was a cellar. The choir sang louder so they would not hear the knocking. Then the roof."],
		["On the lectern", "The page is open at the burial rite. Someone has crossed out the word REST in every line and written WAIT."],
	],
	"camp": [
		["Orders, folded small", "The north road is ours at night. Take the pilgrims' bread, leave their lanterns lit so the next ones come. Nobody leaves with a coat that fits. -- S."],
		["A tally on a plank", "Eleven robbed. Four who would not be robbed. Two who followed us home. We do not talk about the two."],
	],
	"lair": [
		["Cut into the stone", "A hunter's last mark: the arrow points in, the tally says nineteen, the count has been crossed out and a smaller one cut under it."],
	],
	"barrow": [
		["The door-stone", "The slab was sealed from the inside. Under the lichen, in a pilgrim's hand: HE KNOCKED FOR THREE DAYS. WE HAD THE CAIRN BUILT BY THE FOURTH."],
		["The worn stone", "Everything else about the mound is moss. This one stone is smooth, as if a thousand hands had pressed it once and gone."],
	],
	"stones": [
		["Carved on the capstone", "The fewest first. The moon is patient, and so are we. Do not touch the stone that wants to be touched first."],
		["A herder's scratch", "Five stones, five notches to the count. Touch them wrong and the circle goes quiet for an hour. Touch them right and the ground gives up what it has been keeping."],
	],
	"wreck": [
		["Burned into the strake", "THE LAKE WAS HERE. HE POLED US OUT TO FIND THE LIGHT. WE FOUND IT. THE LAKE WENT AND THE BOAT STAYED, AND SO DID WHAT WAS UNDER IT."],
	],
	"farm": [
		["A child's letter, singed", "Mam says the sky has gone in so we are to keep the fire in. I kept it in. It is in the house still. It is in the barn and it is in the thatch. Tell Da the dog got out."],
		["On the table-plank, chalked", "SIX PLACES SET. SIX LEFT AT THE BEDS. NOBODY HOME. I SET THEM AGAIN EVERY NIGHT AND EVERY MORNING THEY ARE EATEN."],
		["By the cellar hatch", "The hatch is held with a plough-chain. Under it, small and steady, a knocking that keeps the rhythm of a mother counting her children."],
	],
	"witch": [
		["Pinned inside the door", "I was the village's midwife for forty years. When they came with the torches I said I had no more coals to give. Then I gave them mine, one by one. -- Marren"],
		["On a clay jar's label", "FOR THE ONES WHO WALK AT NIGHT. THREE DROPS ON THE TONGUE, AND THEY KNOW YOU AS KIN. DO NOT TELL THE ORDER."],
	],
	"bones": [
		["A pilgrim's carving, high on a rib", "He was walking east when the sky went in. He lay down where he was. The abbey sent men to bury him and the men did not come back."],
	],
	"battlefield": [
		["The commander's plaque", "HERE THE LINE HELD. NOT AGAINST THE ENEMY: THE ENEMY WAS ALREADY THE SKY. THEY HELD BECAUSE THEY WERE TOLD TO, AND NO ONE TOLD THEM TO STOP."],
		["A banner-bearer's last wish", "Bury the colours with me. If I am to stand here until the end of the night, let me not stand bare."],
	],
}

## Names for the dead of a battlefield or a farm's little yard: [title, text].
const DEAD := [
	["Sergeant Hale", "SERGEANT HALE. HE COUNTED THEM IN AND COUNTED THEM OUT, AND WAS ONE SHORT."],
	["A drummer boy", "NO NAME GIVEN. THE DRUM IS BURIED WITH HIM, SO THE MARCH DOES NOT FOLLOW HIM HOME."],
	["Tamsin Fry", "TAMSIN FRY, WHO BROUGHT THE WATER AND SANG THE WOUNDED TO SLEEP."],
	["Colour-bearer Oake", "COLOUR-BEARER OAKE. THE FLAG WAS FOUND UNDER HIM, STILL STANDING."],
	["Two brothers", "TWO BROTHERS, ONE STONE. THE SECOND NAME WAS NEVER CUT."],
	["Captain Veyne", "CAPTAIN VEYNE: I GAVE THE ORDER. PUT ME IN THE FRONT."],
]


static func name_of(kind: String, n: int) -> Array:
	var a: Array = NAMES[kind]
	return a[n % a.size()]


static func pages(kind: String) -> Array:
	return POOLS.get(kind, [])
