# Model review by eye: part ad (139 sheets)

Sheets: `shots/model_audit/<name>.png` (front, back, left, right, top, 3/4 below). Every sheet was read; doubtful spots were cropped and zoomed.
Rules applied: magenta on a part whose glTF material is double-sided is noted as "normals inward (double-sided)" and is not counted as SEE-THROUGH;
the sheets carry no game textures, so FLAT/WHITE is called only where the json has `white_c0 > 0`.
The `rocks__*` sheets draw every variant together with its hull and LOD0-2 at the origin, so each shows several overlapping shells. Judge single variants from the `.glb`.

Format: name | verdict(s) | what is wrong and where | how visible in game

props__wayside_grave_cairn | CHEAP | Cross is two plain sticks and pokes out below the mound (front); stones are low-poly faceted lumps; mound underside normals inward (double-sided), and open at the base | close roadside prop
props__wayside_grave_pilgrim | CHEAP | A bevelled box slab with an octagonal box headstone; flagstones are flat chips; reads as primitives | close roadside prop
props__well_boards | CHEAP | Five flat planks on two battens with plain gaps you can see through into the well; chalk X is a flat decal; no wear | close prop on top of a well
props__works_holds | CHEAP | The dome is a stepped lathe shape of 5 plain rings; it has no floor (3/4 below is hollow; fine on the ground); the door is a flat inset | mid, hamlet building
props__works_quarry | CHEAP, BROKEN SHAPE | One box with offset slab skins. It has no cut faces, tools or blocks and does not read as a quarry from any view | mid
props__works_smithy | CHEAP | A cube of bevelled ashlar blocks; the only feature is the arched hole (3/4 view); no roof, chimney or forge reads | mid
props__works_well | CHEAP | Shaft is 8 flat plank panels; roof is plain boards; inside of the water disc shows from below, normals inward (double-sided) | close prop
props__works_winch | CHEAP, FLOATING | Box hut. The arm's drop posts stop above the ground (front and back). The wheel arc and step block hang below the base line (front, left) | mid
props__yard_fence_picket | GOOD (minor) | Readable picket fence and gate; a loose box block sits off the fence line at the left end (top view) | close
props__yard_fence_post_rail | GOOD (minor) | Simple post-and-rail fence; plain, few bevels | close
props__yard_fence_wattle | GOOD (minor) | Weave reads well; post tops are open (yellow caps, back view) | close
props__yard_goose_a | FLOATING, CHEAP | The head floats above the neck with a visible gap (side, zoomed). Beak seam is open. 240 tris, faceted | close animal
props__yard_goose_b | FLOATING, CHEAP | Grazing pose; head floats below the neck tip with a gap (front view); beak seam open; very low poly | close animal
props__yard_hurdles | GOOD (minor) | Oval ring of hurdles reads; plain rails | close
props__yard_pen | GOOD (minor) | Simple ring pen; one loose diagonal brace (front) | close
props__yard_pig_a | CHEAP | 370 tris; the head is a cone pushed into the barrel body with a hard seam; stick legs; ears are flat wedges | close animal
props__yard_pig_b | CHEAP | Same body as pig_a with the head lowered; same seams | close animal
props__yard_sheep_a | CHEAP, SEE-THROUGH | Open rings at every knee joint (yellow, all views); faceted blob body; head is wedges | close animal
props__yard_sheep_b | CHEAP, SEE-THROUGH | Open knee rings; the ears stick out sideways as flat blades (top view); grazing head is a wedge | close animal
props_w2__bounty_post | CHEAP | One notice's normals face the wall (magenta in front view; double-sided, so it shows but lights backwards); notices are paper planes; a loose bent hook hangs below the board | hero, interactable
props_w2__chain_span | SEE-THROUGH, CHEAP | Deck is slats with gaps (front view dark stripes); the chains and tower hangings are open tubes and planes (10k open edges). Abutments are stepped plain boxes | hero, walkable bridge
props_w2__chain_span_toll | FLOATING | Roof slab lifts off the wall tops at one end, and two stray thin slats cross it at other angles (side, zoomed). Barrel hoops are open rings | close
props_w2__chests | GOOD | Bevelled chests with sun bosses, pediment lids and handles; closed underside | close loot
props_w2__salt_ship | GOOD (minor) | Detailed hull, rigging, tattered sails and gangplank; small open edges on fittings | mid, landmark
props_w2__summit_mage | GOOD (minor) | Robed statue and staff read well; a sliver at the robe hem has normals inward (double-sided) | close statue
props_w2__village_lamps | BROKEN SHAPE, FLOATING | The lantern sits below the plinth, under ground (zoomed); the bracket arm is empty; loose cubes are scattered round the base (top view) | close, village street
props_w2__way_lanterns | BROKEN SHAPE | A jumble: a tilted column passes through a block, and a second lantern hangs below that block, below ground. Unreadable from the top and 3/4 views | close, wayside
props_w2__weirford_cot_a | SEE-THROUGH, FLOATING | A strip of open air between the walls and the stone plinth runs right round the house (front, sides, zoomed); two loose cubes stand off the side | close, village
props_w2__weirford_cot_b | SEE-THROUGH, FLOATING | Same wall-to-plinth gap all round as cot_a; copy-paste of cot_a | close, village
props_w2__weirford_inn | SEE-THROUGH, FLOATING | Same see-through band under the walls, all sides | close, village hub
props_w2__weirford_smithy | SEE-THROUGH, CHEAP | Same band under the walls. The front wall is one blank flat panel; the cottage shell is reused and no forge reads | close, village
props_w2__weirford_stables | SEE-THROUGH, CHEAP, BROKEN SHAPE | Same band. Cottage shell with blank walls; no stalls or doors, so it does not read as stables | close, village
props_w2__weirford_watch_hut | SEE-THROUGH, FLOATING | Same band under the walls; cottage shell again | close, village
r37_bridge | SEE-THROUGH, CUT | Arch rings are open: a mess of sliver triangles (front, 3/4). The end faces are outlined open (side). Plain slab deck | hero, walkable
r37_mill | CHEAP, SEE-THROUGH | Roof slab is an open single plane (diagonal yellow, side); open wheel spokes; walkway on loose stilts; reads as boxes | mid
r37_palisade | CUT, CHEAP | The gate tower's ladder is one paper-thin fan of triangles (zoomed); logs are open-ended; kit pieces are plain sharpened sticks | mid
r37_plinth | CHEAP, FLOATING | Broken-statue feet are fine. Rubble is plain cubes scattered off the edge; two posts stick out under the plinth (front); small inward specks on the feet (double-sided) | close
r37_roller | CHEAP | A 12-sided cylinder with end caps; no bevel or wear | close prop
r37_siege_tower | SEE-THROUGH, CHEAP | Walls are thin plane panels with open edges and flat zigzag braces (all views); paper-thin edge-on; the ramp is one board | mid
r37_south_hut | CHEAP | Boxy cottage. Gable fill shows normals inward (left view, double-sided); seams open along the eaves; window is a dark square | mid
r37_south_oak | CHEAP, CUT | Trunk is a plain cylinder with stuck-on branches. Branch joints and the broken trunk top are open rings; bark strips have normals inward (double-sided) | landmark tree, close
r37_south_wall | CUT, CHEAP | Facade covered in loose open-edged decal panels. A long diagonal open seam runs across the roof and back; windows are outline slits | mid-far
r37_south_well | BROKEN SHAPE, SEE-THROUGH, CUT | Arch voussoirs have missing triangles (holes, front, zoomed). Stones are stretched boxes with smeared shading; a flat backdrop panel fills the arch; top view is chaos | close, village well
r37_statue | CHEAP (minor) | Fallen giant reads well; the rubble around it is plain cubes; tiny inward specks (double-sided) | mid, landmark
r37_statue_far | CUT | Far LOD: fringe of open sliver spikes along the ring and back (all views) | far
r37_trebuchet | CHEAP | Frame of plain beams, disc wheels and a box counterweight; open seams along the base | mid
r37_weir | CHEAP, SEE-THROUGH | Pure boxes. The spillway is a single-sided slope with open edges (left, 3/4) | mid, in water
r37e_cells | CUT, CHEAP | The facade is flat slabs with open outlines all over (front, back, side). Arch stones are open; the stair is thin plates | mid
r37e_hamlet | CHEAP, SEE-THROUGH | Walls are flat panels with open corner and base seams (yellow lines, all views); braces are flat diagonals; plain gables | mid
r37e_saltworks | SEE-THROUGH, FLOATING | Window holes show straight through to the background (front, zoomed). A beam with a post floats in mid-air off the side (side, zoomed). The crane hangs off the roof | mid
r37e_spire | CUT | Tall tower with open edges on every quoin strip and the roof eaves (top view outline); silhouette fine | far landmark
r37e_works | CUT | Lattice tower reads; banding rings and the hut panels are open; circular open rims under the base | mid
reach_e_nave | CHEAP, CUT | Every stone on the towers is an open plate. Nave walls are flat slabs; rubble is chips; the floor ellipse rim is open | far reach landmark
reach_s_arches | CHEAP | A flat wall slab with cut arch holes, filled by a pile of plain stretched cubes. Side view is one plain slab | mid-far
reach_s_castellum | CUT, CHEAP | Scattered open sliver fragments on every face. One roof face is open with rafters (top, zoomed; ruin?). Rubble is plain cubes | mid-far
reach_towns | CUT, FLOATING | Gate area is a tangle of open broken geometry (zoomed). About 50 small coloured pegs and the posts poke through the underside of the base (3/4 below) | far reach town
reach_w_keep | CUT | Every stone is an open plate. Round tower tops are open radial fans (top view); the wall bases are open, normals inward (double-sided) | far reach landmark
reach_w_shrine | CHEAP | Brick ruin reads. Rubble is plain cuboids, one hovering off the wall end (right view); arch voussoirs open | mid
rift_choir_house | CUT | Ruined chapel reads; the stones are open plates (yellow everywhere); bell blob on the floor | mid
rift_rocks | CUT | Magenta slivers across every visible face (double-sided, normals inward, 13% on Shore1); faceted, crumpled shading | close
rift_way | CUT, CHEAP | A tall magenta panel (the waterfall plane, double-sided) faces inward in front view; magenta slivers on the cliff tops; plain stepped walls | hero area
robe_bracer | CHEAP | Plain cylinder with three tube bands; strap ends are open rings (top view) | hero (wanderer)
robe_hood | BROKEN SHAPE, CHEAP | Crude faceted cone hood. Thin pipe "ribs" bend out above the shoulder with open ends (sides); specks have normals inward (double-sided) | hero (wanderer)
robe_peak | CHEAP | A plain smooth cone | hero (wanderer)
robe_sleeve | CHEAP | Inside of the cuff shows normals inward from below (double-sided); shoulder seam open; faceted tube | hero (wanderer)
robe_torso | GOOD (minor) | Robe, belt and front seam read; small open studs down the front | hero (wanderer)
rock_a | CHEAP | 284-tri lump with soft blobby shading and a flat-cut bottom | close
rock_b | CHEAP | Same as rock_a | close
rocks__basalt | CUT | Overlaid variants. Sliver facets and stretched shading; a flat bottom with spiky chips (3/4 below) | close kit
rocks__boulders | CUT | Overlaid variants; crumpled facets with smeared shading | close kit
rocks__cairns | CUT | Overlaid variants; crumpled faceted stacks with no readable separate stones | close kit
rocks__cliffs | CHEAP, CUT | Overlaid variants; box-like slabs with flat faces and crumple patches | close-mid kit
rocks__slabs | CHEAP | Overlaid variants; soft blob blocks | close kit
rocks__stones | CUT | Overlaid variants; crumpled facets | close kit
rune_slab | CHEAP | A bevelled box; the rune is only an open outline decal on the back (back view) | close
salt_stack | FLOATING (minor) | The plank cover hovers just above the top row (front, zoomed); rope ends open; good block stack | close
sleeper_hearths | CHEAP | Kit of braziers. The bowl bottom and legs show normals inward (double-sided); stone feet are loose blocks; decorative bands are open rings | close
staff | CUT | The leaf head is an open ribbon outline, all yellow (front, top); shaft fine | hero (player weapon)
stair_column | SEE-THROUGH | A dark hole goes right through the base between the plinth parts (front, back). Base and top rim have normals inward (double-sided); the top cap is missing (top view) | hero (Stair of Ascension)
stair_platform | CHEAP | A plain tapered 12-sided disc with no detail | hero (stair)
stair_step | CHEAP | One plain slab | hero (stair)
stone_frame | GOOD (minor) | Clean bevelled arch; the threshold is a thin strip | close
summit_pillar | CHEAP | Plain cylinder with a cone cap; rock ledges are stuck through the column | mid
tavern_shell | CUT | Every roof shingle is an open panel (all views). Bottom wall ring has normals inward (double-sided); the gable eaves are open | close, enterable
threshold_chapel | CHEAP, FLOATING | The upper back wall is a bare flat slab, no bricks (right and back views, zoomed); coping stones run past it over air | close
titan_kerb | GOOD (minor) | A row of bevelled blocks; plain | close
titan_obelisk_5 | FLOATING, CHEAP | Two thin rods hover beside the shaft with a clear gap (front, zoomed); the shaft is stacked boxes | mid-far
titan_obelisk_6 | FLOATING, CHEAP | Same detached rods; stacked boxes | mid-far
titan_obelisk_7 | FLOATING, CHEAP | Same | mid-far
titan_obelisk_8 | FLOATING, CHEAP | Same | mid-far
titan_obelisk_9 | FLOATING, CHEAP | Same | mid-far
titan_warden_anchorhold_l | FLOATING, CHEAP | A crest of loose cubes and a spiked bowl float above the helm (side, zoomed). Shield is a flat plate; blocky low-poly body; sliver triangles in the plinth | landmark statue
titan_warden_anchorhold_r | FLOATING, CHEAP | Mirror of _l, same faults | landmark statue
titan_warden_hierarch_l | FLOATING, BROKEN SHAPE | A spear floats horizontally at shin height with no hand on it (front, top), and a stub floats beside the plinth (side). Same floating crest | landmark statue
titan_warden_hierarch_r | FLOATING, BROKEN SHAPE | Mirror, same floating spear, stub and crest | landmark statue
titan_warden_l | FLOATING, CHEAP | Spear held fine; the floating cube crest; flat shield; blocky | landmark statue
titan_warden_r | FLOATING, CHEAP | Same as _l | landmark statue
toad | GOOD | Sculpted creature reads well from all sides | close enemy
upward_falls | CHEAP | Stepped plain boxes; magenta spray fuzz and one inward block (double-sided); does not read as a waterfall | landmark wonder
upward_falls_far | CHEAP | Stepped boxes (far LOD, acceptable at distance) | far
vista_barrow | SEE-THROUGH, CHEAP | A magenta sliver shows through the entrance between the door stones (left view). Mound is a smooth blob; loose stones scatter off the end; open underside (hidden) | far vista
vista_beacon | CUT | Spiral-stair tower reads. The top platform is shattered into open broken triangles (top view); open base (hidden) | far vista
vista_beacon_far | SEE-THROUGH (minor) | Top cap missing (magenta hole, top view); a plain tapered box | far LOD
vista_bell | GOOD (minor) | Cracked bell and shards read; the crack line is open edges | mid vista
vista_bell_far | GOOD | Clean lathe LOD | far
vista_cairn_tower | GOOD (minor) | Stone-pile tower reads; open base (hidden) | far vista
vista_cairn_tower_far | CHEAP | Stepped cone with open tier ledges (top view); open base | far LOD
vista_caps | SEE-THROUGH | Giant mushroom gills are single-sided. From below (3/4) and at the cap rims (front views) they show magenta, so the caps are see-through when the player looks up at them | landmark, seen from below
vista_milestone | FLOATING, BROKEN SHAPE | Rows of paper-thin stone slivers hover above the wall top (front, zoomed). The small pillars stand on two floating thin plates above their plinths (zoomed); log ends are open (magenta) | mid
vista_southwood | CHEAP (minor) | Hollow log with root ball reads; open ring at the log joint; peg stubs | far vista
wanderer_parts | SEE-THROUGH | Coat hem is single-sided: magenta from a low angle (3/4 below) and at the neck hole (top). Open edges on the hems, mantle and staff wraps | hero (player)
wardens_stone | CUT, CHEAP | Boxes split by open diagonal seams across every face (all views); magenta edge slivers in 3/4 | close
wonder_cave_0 | SEE-THROUGH, CUT | Shell faces inward (double-sided, an interior cave). The floor's edge is a fringe of open sliver spikes, with gaps between floor and walls (front, zoomed); 4 floating islands; crude at 1.4k tris | hero, walk-in
wonder_cave_1 | SEE-THROUGH, CUT | Same floor-to-wall fringe gaps, 4 floating pieces | hero, walk-in
wonder_cave_2 | SEE-THROUGH, CUT | Same, 4 floating | hero, walk-in
wonder_cave_3 | SEE-THROUGH, CUT | Same, 3 floating | hero, walk-in
wonder_cave_4 | SEE-THROUGH, CUT | Same, 3 floating | hero, walk-in
wonder_cave_5 | SEE-THROUGH, CUT | Same, 5 floating | hero, walk-in
wonder_cave_6 | SEE-THROUGH, CUT | Same, 3 floating | hero, walk-in
wonder_cave_mouth | CHEAP, SEE-THROUGH | Lumpy box with a tunnel; a wedge slot opens through the tunnel floor (top, 3/4) | hero entrance
wonder_climb_tower | CUT | Climbing tower reads. A brick band under the overhang shows normals inward (double-sided, 3/4 below); hold columns are stacked cubes; plinth slivers | hero, climbable
wonder_hollow_king | GOOD (minor) | Strong tree sculpt; twig tips are open (magenta specks); 10 tiny floating bits | landmark
wonder_sleeper | GOOD (minor) | Lying giant reads; a few inward specks (double-sided) | landmark
wonder_wardens_tower | CUT | Brick tower reads; scattered open sliver seams; sliver fans at the plinth corners | mid landmark
wonder_wardens_tower_b | CUT | Same; plain rubble cubes; small slit specks | mid landmark
wonder_wardens_tower_c | CUT | Same; brattice open | mid landmark
wonders__sky_chain_anchor | SEE-THROUGH | Single-sided cliff card: the whole back is magenta (back view), plus the left side and the underside (25% back) | landmark, viewable from several sides
wonders__sky_chain_chest | SEE-THROUGH | Background shows through the slits between the front and side planks (front, zoomed); lid planks have streaked shading | hero loot chest
wonders__sky_chain_link | CUT, FLOATING | Crumpled faceted ring with overlapping shells; a small link floats free inside the big one (front) | mid
wonders__star_crater_case | BROKEN SHAPE, CUT | Crate of open planes, yellow everywhere. Many faces have normals inward (double-sided); the lid is one flat wedge polygon; stray magenta triangles on the top | close wonder prop
wonders__star_crater_heart | WHITE, CUT | `white_c0` set; the sphere has random flipped triangles all over (all views; double-sided); drips are hair lines | hero wonder centre
wonders__star_crater_ridge | WHITE, CUT | `white_c0` set; crystal plates have flipped and open triangles; the shelf is a flat slab | close wonder
wonders__star_crater_shards | WHITE, CUT, FLOATING | `white_c0` set; flat crystals with open slivers at the base; 8 floating bits | close wonder
wonders__watchers_east | GOOD (minor) | Twisted column with chains and a crown reads; rubble is plain cubes; one inward speck in the crown | landmark
wonders__watchers_east_far | GOOD (minor) | LOD reads; open seams on the spiral | far
wonders__watchers_west | GOOD (minor) | Same as east | landmark
wonders__watchers_west_far | GOOD (minor) | Same as east_far | far
wretch_head | BROKEN SHAPE, CHEAP | Hourglass-shaped cone "head" with a jagged flat band; flat triangle horns hover off the surface; unreadable as a head | close enemy
wretch_torso | CHEAP | Stacked cylinders like a bottle; no anatomy | close enemy
