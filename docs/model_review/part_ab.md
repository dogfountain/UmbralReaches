# Model review, part ab (139 sheets, 1 Dec 2026)

I looked at every sheet in `shots/model_audit/` from the list `sheets_part_ab`, and cropped and zoomed the doubtful spots.
Views: F = front, B = back, L = left, R = right, T = top, U = 3/4 below. Magenta on a double-sided part (json gltf.<part>.double_sided == 1, which is every part here except ossuary_bones' skulls) is noted as "normals inward (double-sided)" and is not counted as SEE-THROUGH or INSIDE-OUT. SEE-THROUGH here means real missing geometry (background visible through a gap). No part has white_c0 > 0, so nothing is FLAT/WHITE; the sheets carry no game textures.
Format: name | verdict(s) | what is wrong and where | how visible in game.

life__hare | CHEAP | Body is a mannequin of separate capsules: the shoulder, thigh and foreleg pieces show hard seams and overlaps in F/L/R/U; no fur or face detail. Magenta speck at the chin: normals inward (double-sided) | Mid: wildlife seen at 5-20 m
life__stag | CHEAP | Same capsule-mannequin build: blocky box neck joint (L/R), stick legs, antler tines are cones stuck on (T); no muscle form | Mid-far: wildlife
loot_props | CHEAP | 15 loot meshes sit on one origin in this file, so the sheet shows them piled up; one bent arm trails spikes (T); the items are primitive. Magenta dome/porthole rim and pouch: normals inward (double-sided); open rim edges | Close: loot is picked up
menhir | FLOATING, CHEAP | A thin plate hangs ~1 plate-width off the stone in R/L (zoomed); the other plates are flat cards glued on; the stone is a coarse ~10-sided extrusion with flat shading | Mid: landmark stone
mossy_platform | CUT, CHEAP | The underside is one fan disc with 30+ spokes to the centre (T, U); tiers are plain stacked discs with rocks dropped on; open seams (yellow) along every tier. Magenta on CobbleDais/StoneMonument: normals inward (double-sided) | Mid: walkable platform
necro_mausoleum | CHEAP | The side annex is a plain 3-box stack (F, T); in R/L the door/step slabs run down past the plinth; open seams on every pilaster and course line (all views); small magenta: normals inward (double-sided) | Close: enterable landmark
orchard_mother_tree | SEE-THROUGH, CHEAP | Missing cap: open hollow octagon at the trunk top (T), so the trunk is a hollow tube; the trunk is a plain tapered cylinder with roots and branches stuck on. Large magenta streaks on the trunk (B, L, R, U): normals inward (double-sided), so lit wrong rather than holes | Hero: the orchard centrepiece
oss_abbey | FLOATING | A loose plank sticks out of the base at an angle (L, R, zoomed); flat yellow window cards. Magenta box under the base and in the belfry (U): normals inward (double-sided) | Far-mid: tower landmark
oss_ground | CUT | The spire is a triangle fan with open seams (all views, T); the well-house roof is a plain slab (R/L). Magenta in the spire, belfry ring and base (T, U): normals inward (double-sided) | Mid: tower near the player path
ossuary_bones | BROKEN SHAPE, SEE-THROUGH, INSIDE-OUT | Crumpled: the skull is a lumpy blob, the jaw is a shredded fan of magenta spikes (F, B), a bent wire hook trails off (T); the long bones are flat bent strips. Single-sided part (Skull0/1__bone), so the magenta really shows as holes | Close: ossuary dressing, the "crumpled bone prop" complaint
ossuary_kit | CHEAP | Plain box beams and a flat slab; every seam is open (yellow in all views); magenta specks: normals inward (double-sided) | Close: interior kit walls
ossuary_pit_hall | CUT | Fan-split dome, thousands of open edges inside (U). 62% back faces: the whole dome and wall band face inward, magenta from outside (all views): normals inward (double-sided), fine as an interior | Hero interior
props__ash_cart | CHEAP | Bed is a plain box; cargo is faceted geodesic balls (T); square stick legs and handle | Close: town prop
props__banner_cloth | CHEAP | A single flat sheet with a zigzag hem; rod and rings barely there (B) | Mid: wall dressing
props__bar_counter | CHEAP | The counter is one flat box. Magenta slits between the back panels (B) and the open bottom (U): normals inward (double-sided) | Close: tavern interior
props__bar_shelf | CHEAP | Bottles and jars are 8-sided (T); flat planks; braces only on the outside | Close: tavern
props__bar_shelf_b | CHEAP | Same as bar_shelf | Close: tavern
props__barrel | CHEAP | No staves, ~16 sides; hoops are open ribbons. Open bottom magenta (U): normals inward (double-sided) | Close: common prop
props__barrel_tipped | CHEAP | Hoops are open ribbons with magenta at the rims: normals inward (double-sided); one end is open with a faceted inside (F, L), probably meant | Close
props__bell_mould | SEE-THROUGH, CHEAP | Wide see-through gaps between the mould staves (F, R, L); the ring plug lies apart | Mid: forge yard
props__bench | BROKEN SHAPE | Seat planks are open-bottomed troughs (L/R yellow rims), so the seat is a hollow shell; legs are flared slabs. Magenta under the seat and legs (U): normals inward (double-sided) | Close: sit-on prop
props__bracket_fungus | CHEAP, CUT | Flat-cut half-discs with no gills, no thickness change | Close but small: tree dressing
props__camp_bedroll | CHEAP | Flat slab mat, box pillow, an octagonal ball for the roll; reads as boxes | Close: camp
props__camp_den | CHEAP | Square-section sticks; magenta single-sided ground disc (U); sticks pierce each other | Close: camp
props__camp_firepit | CHEAP | Low-poly faceted stones, 7-sided logs, no ash or char | Close: camp centre
props__camp_hides | CHEAP | Hides are flat rectangles hung by wires; square beam frame | Close: camp
props__camp_log | CHEAP | 9-sided log with a square stick for a branch; flat ends | Close: sit prop
props__camp_rack | FLOATING, CHEAP | Shields stand clear of the A-frame with a gap (L, R, zoomed); spears are bare sticks | Close: camp
props__camp_spit | CHEAP | Hearth ring of plain cubes; faceted pot; square beam tripod; magenta pit floor (U) | Close: camp
props__camp_stakes | CHEAP | Square stakes with pyramid tips, no bevels | Mid: camp edge
props__camp_tent | CHEAP | Tent cloth is flat planes; the floor is a flat slab (U); no sag or folds | Close: camp
props__camp_watch | CHEAP | All square beams and slab roofs; reads but is primitive | Mid-far: tower silhouette
props__carved_block | CHEAP | A bevelled cube with one ring motif; side pins are cylinders | Mid: ruin dressing
props__chain_link | GOOD | Open weld seam with magenta (L, U): normals inward (double-sided), tiny | Close but tiny
props__chandelier | CHEAP | A bare wagon wheel on wires; candle cups are tiny, no candles | Mid: overhead interior
props__chop_block | BROKEN SHAPE, CHEAP | The axe has only a square handle, no head (all views); faceted stump; chip cards lie flat | Close: yard prop
props__crate | GOOD | Reads as a planked crate. Open bottom (U) and a slit along the back lid rail (B): normals inward (double-sided) | Close: very common prop
props__crate_broken | GOOD | Broken planks read. Open bottom (U): normals inward (double-sided) | Close
props__crypt_grate | GOOD | Clean bars and rails | Close
props__downs_camp | FLOATING, CHEAP | A loose kit of lattice, two dish hats, rope rings and a bare rod lying apart (T); the hats/rings sit above the post bottoms in F/B; very primitive | Mid
props__ember_post | GOOD | Reads as a lantern post. Magenta flame/glass and cap underside (all views, U): normals inward (double-sided); open cage edges | Close: lit path post
props__fallen_headstone | BROKEN SHAPE, CHEAP | A rounded box with four bolts/pegs on top; does not read as a headstone; no inscription | Close: graveyard
props__fingerpost | CHEAP | Square post on a cross foot; magenta post bottom (U, buried) | Mid
props__fingerpost_arm | CHEAP, CUT | Flat plank arrow; the inner panel is skewed (L); open wedge pins | Mid
props__firewood | CHEAP | 7-sided logs with open end caps (yellow); stake bottoms magenta (U): normals inward (double-sided) | Close
props__graft_trestle | CHEAP | Slab top on stick X-legs; the scions are lines poking through the board edge (T) | Close: orchard
props__handcart | CHEAP | 12-sided wheels, chunky blocks. Bed planks open underneath (U): normals inward (double-sided) | Close
props__hidden_clue_blaze | CHEAP | The flag is a flat card; the pole shows colour bands | Close: a clue the player looks for
props__hidden_clue_lantern | CHEAP | Thin pole, box lantern, oversized pyramid cap (T) | Close: clue
props__hidden_clue_ribbon | GOOD | Readable posts and a twisted ribbon | Close
props__hidden_clue_slab | CHEAP | Bevelled box with raised bar "runes" instead of carved ones | Close: clue
props__hidden_clue_stones | CHEAP | Lumpy stones with small magenta slivers (F, B) | Close: clue
props__hidden_find_ledge | CHEAP | A stack of plain boxes with box chips | Close: find spot
props__hidden_find_mound | CHEAP | The shovel is a stick with a box blade; cube clods; magenta bottom (U, buried) | Close: find spot
props__hidden_find_stump | CHEAP, BROKEN SHAPE | Cylinder stump with prism roots stuck on, cone splinters on top; one root chunk sits loose at the front (F, L) | Close: find spot
props__hitch_rail | CHEAP | Square posts and rails; magenta post bottoms (buried) | Mid
props__hk_cresset | CHEAP | Faceted 10-sided bowl, twisted wedge legs; open rim (yellow) | Mid
props__hk_deck | CHEAP | Deck boards are hollow shells, open underneath (U; normals inward, double-sided); in R/L a lone post stands at one end | Close: walkable deck
props__hk_flight_l | BROKEN SHAPE | The flight is 3 huge box steps with a stringer slab cutting diagonally through them (L, R, zoomed); not stairs a person could climb. Open step bottoms (U): normals inward (double-sided) | Hero: walkable stairs; the "treads" complaint
props__hk_flight_r | BROKEN SHAPE | Same as hk_flight_l | Hero: walkable stairs
props__hk_house | SEE-THROUGH, CUT | Dark see-through slot between the top log and the gable (F, B, zoomed); dark triangle holes at the log-end notches (L, R, zoomed); roof planks are long sliver triangles with open edges (L, R, T) | Close: house beside the stairs
props__hk_landing | CHEAP | Planks are hollow shells, open underneath (U; normals inward, double-sided) | Close: walkable
props__hk_lantern | CHEAP | The glass is a faceted barrel. Magenta roof underside and base top (U): normals inward (double-sided) | Close: hangs overhead
props__hk_wire | GOOD | A simple wire with end caps | Far
props__hw_forge | GOOD | Good masonry; slab roof. Open strip along the roof edge at the front wall top (F, U): normals inward (double-sided) | Close: Hearthward hub
props__hw_hearthstone | CHEAP | A bevelled box with a lid slab ajar; reads as a crate, not a hearthstone | Close: hub
props__hw_notice | FLOATING (suspect), CHEAP | In R/L a slat stands clear of the post (zoomed); the brace triangle juts out; plain planks | Close: hub
props__hw_shrine | BROKEN SHAPE | The roof box overhangs the thin wall by ~2/3 of its depth with no brackets (R/L, zoomed). Magenta eave underside (U): normals inward (double-sided) | Close: hub
props__hw_well | CHEAP | Open edges on the crank ring; slab roof; otherwise reads | Close: hub
props__inn_sign | BROKEN SHAPE, FLOATING | The chain links fly out diagonally from the bracket into the air (L, R, U), attached to nothing | Close: hub
props__ladder | GOOD | Plain but correct | Close
props__lamp_cresset | GOOD | Cage and legs read; the flame is the Flame part (emissive in game) | Mid
props__lamp_hang | CHEAP | The glass is a faceted barrel; cage bars are slabs. Magenta inside the band (U): normals inward (double-sided) | Close
props__lamp_niche | CHEAP | Plain block pedestal; magenta under the flame: normals inward (double-sided) | Close
props__lamp_pane | GOOD | Magenta glass on two sides (R, L, U): Glass is double-sided, so fine in game | Close: interior lamp
props__lamp_post | GOOD | Small open edges on the collars; reads well | Mid
props__lamp_street | GOOD | Reads; second lantern-shaped collar mid-pole is odd | Mid
props__lean_to_frame | FLOATING, CHEAP | The rafters end above the ground and short of the post feet (R, L); the hanging poles end in the air (F) | Mid
props__log_seat | CHEAP | 12-sided log, a slab seat, a square stub branch | Close
props__lore_bench | FLOATING | The seat slab floats clear of both leg blocks (F, B, R, L, zoomed gap); leg bottoms magenta (U, double-sided) | Close: sit-on prop, shows at once
props__lore_cairn_stack | BROKEN SHAPE, CHEAP | A heap of sharp interpenetrating cubes; reads as boxes, not stacked stones | Mid: landmark cairn
props__lore_cart_broken_hay | CHEAP | The hay is a faceted blob. Magenta through slats and bed (B, R, U): normals inward (double-sided) | Close: lore site
props__lore_cart_broken_none | GOOD | Reads as a wrecked cart. Magenta slats and bed: normals inward (double-sided) | Close
props__lore_cart_broken_sacks | CHEAP | Geodesic sacks. Magenta slats and bed: normals inward (double-sided) | Close
props__lore_cart_whole_hay | CHEAP | Faceted hay blob. Bed open underneath (U): normals inward (double-sided) | Close
props__lore_cart_whole_none | GOOD | Reads as a cart. Bed open underneath (U): normals inward (double-sided) | Close
props__lore_cart_whole_sacks | CHEAP | Geodesic sacks. Bed open underneath (U): normals inward (double-sided) | Close
props__lore_fence_post | CHEAP | A plain thin post with a crude top section (T) | Mid
props__lore_fence_post_b | CHEAP | Same | Mid
props__lore_fence_rail | CHEAP | A plain hex rail | Mid
props__lore_field_a_m | CHEAP | A smooth-shaded low-poly blob, no rock surface; soap-like | Mid
props__lore_field_a_p | CHEAP | Same mesh as a_m | Mid
props__lore_field_b_m | CHEAP | Soap blob | Mid
props__lore_field_b_p | CHEAP | Same as b_m | Mid
props__lore_field_c_m | CHEAP | Soap blob | Mid
props__lore_field_c_p | CHEAP | Same as c_m | Mid
props__lore_field_d_m | CHEAP | Soap blob | Mid
props__lore_field_d_p | CHEAP | Same as d_m | Mid
props__lore_flag2_a | CHEAP, CUT | A bevelled slab; sliver shading streak on the side (F, L) | Close: paving, ground level
props__lore_flag2_b | CHEAP | Two bevelled slabs | Close: paving
props__lore_flag_a | CHEAP | Bevelled slab; slight sliver at one corner (T) | Close: paving
props__lore_flag_b | CHEAP | Two slabs | Close: paving
props__lore_grave_0 | CHEAP | Blank hexagonal headstone slab, flat lens mound; magenta base (U, buried) | Close: graveyard
props__lore_grave_1 | CUT, CHEAP | Kerb stones are hollow open shells (yellow everywhere); the mound lens has sliver edges. Magenta (U, L): normals inward (double-sided) | Close: graveyard
props__lore_grave_2 | CUT, CHEAP | Same hollow kerb shells and slivers; magenta: normals inward (double-sided) | Close: graveyard
props__lore_grave_3 | CHEAP | Closed kerbs, but blank and boxy; magenta kerb bottoms (buried) | Close
props__lore_headstone_broken | FLOATING | The broken-off top chunk hangs in mid-air beside the slab, about a quarter of the height above the ground (F, R, L); clean flat cut, not a break | Close: graveyard
props__lore_headstone_cross | CHEAP | Chunky cross, blank base; magenta bottom (buried) | Close
props__lore_headstone_rough | CHEAP | Blank faceted slab | Close
props__lore_headstone_round | CHEAP | Blank round-top slab, no inscription | Close
props__lore_headstone_slab | CHEAP | Blank slab with a gable cap | Close
props__lore_lamp_post_dark | GOOD | Reads well | Mid
props__lore_lamp_post_lit | GOOD | Same mesh as dark | Mid
props__lore_lectern | CHEAP | Spool pedestal; the slanted book rest touches the column at one edge only (R, L); magenta base (buried) | Close: lore read point
props__lore_lectern_book | BROKEN SHAPE, SEE-THROUGH | Two separate flat page slabs with an open gap where the spine should be (T, U); no cover; the text is faint raised lines | Close: the player reads it
props__lore_plinth_base | CHEAP | A plain stepped slab | Mid: kit
props__lore_plinth_block | CHEAP | A bare bevelled cube, featureless | Mid: kit
props__lore_plinth_cap | CHEAP | A plain stepped slab | Mid: kit
props__lore_rubble_a_m | BROKEN SHAPE, CHEAP | A crumpled ball: smooth-shaded chunks with shading creases; reads as wadded paper, not rubble | Mid
props__lore_rubble_a_p | BROKEN SHAPE, CHEAP | Same as a_m | Mid
props__lore_rubble_b_m | BROKEN SHAPE, CHEAP | Crumpled ball, creased shading | Mid
props__lore_rubble_b_p | BROKEN SHAPE, CHEAP | Same as b_m | Mid
props__lore_rubble_c_m | BROKEN SHAPE, CHEAP | Crumpled ball | Mid
props__lore_rubble_c_p | BROKEN SHAPE, CHEAP | Same as c_m | Mid
props__lore_rubble_d_m | BROKEN SHAPE, CHEAP | Crumpled ball | Mid
props__lore_rubble_d_p | BROKEN SHAPE, CHEAP | Same as d_m | Mid
props__lore_rune_stone | BROKEN SHAPE, CUT | No runes on it at all (F, B); long sliver triangles streak the front | Close: lore stone named for its runes
props__lore_saint_0 | BROKEN SHAPE | The hands/offering at the chest are a shredded mess of open edges (B, R, L, T); stray open edges over the robe; crumpled low-poly. Magenta: normals inward (double-sided) | Hero: statue, close
props__lore_saint_1 | BROKEN SHAPE | Melted look: the hem is a ring of bulbous spheres (F, L, T); the hood reads as bear ears from above (T); magenta base | Hero: statue
props__lore_saint_2 | CHEAP | Faceted crumpled robe, stray open edges; magenta base | Hero: statue
props__lore_saint_3 | BROKEN SHAPE | Head missing or melted: ragged hood top (F, R, L); blob-ball hem; magenta base | Hero: statue
props__lore_scarecrow | CHEAP | Low-poly; open straw tufts at the hands. Magenta patch in the tunic: cloth is double-sided | Mid: field
props__lore_site_rubble2_a | CHEAP | Two smooth soap blobs | Mid
props__lore_site_rubble2_b | CHEAP | Faceted icosphere rocks | Mid
props__lore_site_rubble_a | CHEAP | Smooth soap blobs | Mid
props__lore_site_rubble_b | BROKEN SHAPE, FLOATING | Loose single triangles float off the rock (T, F, B); chip magenta: normals inward (double-sided) | Mid
props__lore_stele | CHEAP | Blank obelisk slab | Mid
props__lore_tablet_cracked | FLOATING | The broken chunk floats ~15% of the height above the ground (F, B, R, L); magenta pinholes along the crack: double-sided | Close: lore read point
props__lore_tablet_leaning | CUT | Crumpled wedge facets at the front base (F); magenta pinholes at the corners: double-sided | Close
