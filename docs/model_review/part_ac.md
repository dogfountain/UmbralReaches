# Model review, part ac (139 sheets, props lore_tablet_weathered to wayside_grave_aldo)

I looked at every sheet in `shots/model_audit/` by eye and zoomed in where something looked wrong.
Two rules applied here:
- Every visual part in this batch has `double_sided == 1`, so magenta on its own is logged as a note ("normals inward (double-sided)"), not as SEE-THROUGH. SEE-THROUGH means the background shows through a real gap.
- `white_c0` is 0 for every model, so FLAT/WHITE is used only for shading or shape faults, not for grey colour.

Format: name | verdict(s) | what is wrong and where | how visible in game

lore_tablet_weathered | CHEAP | Flat slab with big flat facets. The top view shows lumpy triangulated facets. No inscription or carving on a "lore" tablet. | close (lore pickup)
lore_tuft_a | CHEAP | Fat octagonal puck base with 10 spike blades. The base reads as a plastic disc, not a tussock. | close, ground clutter
lore_tuft_b | CHEAP | Same puck base. Magenta on one blade in every view: normals inward (double-sided). | close
lore_tuft_c | CHEAP | Same as b. Magenta at the blade roots: normals inward (double-sided). | close
lore_wall_a_m | CHEAP | Courses of crude chamfered boxes. Bottoms are open (96 open edges) with magenta slivers between courses: normals inward (double-sided), only visible if the wall is lifted. Front faces have triangulated shading streaks. | mid
lore_wall_a_p | CHEAP | Identical to a_m. | mid
lore_wall_ashlar | SEE-THROUGH, CHEAP | V-shaped notches between chamfered blocks show the background in the front, back and side views (rows 2-4 at the block ends). Open bottoms (normals inward, double-sided). | mid
lore_wall_b_m | CHEAP | Like a_m with more magenta between courses (normals inward, double-sided). Blocks are crooked boxes. | mid
lore_wall_b_p | CHEAP | Identical to b_m. | mid
lore_wall_c_m | CHEAP | Like a_m. A vertical magenta slit on the top course and in the top view between the two block columns (normals inward, double-sided). | mid
lore_wall_c_p | CHEAP | Identical to c_m. | mid
lore_wall_cope | CHEAP, CUT | A 60-tri bar. The side views show diagonal triangulation shading streaks across the faces. | mid
lore_wall_stump_m | CHEAP | Boxy blocks with open bottoms, and magenta in the front and back views between blocks (normals inward, double-sided). | mid
lore_wall_stump_p | CHEAP | Identical to stump_m. | mid
lore_waystone | CHEAP, FLOATING (minor) | Plain obelisk. A small chip block sticks out under the cap (front/left views), barely attached. Open bottom (double-sided). | mid, roadside
lore_wheel | SEE-THROUGH, FLOATING | The iron tyre is a separate thin band with a dark gap all round between it and the felloes (front and 3/4 views). The felloe segments also have gaps between them. | close
market_cross | CHEAP | Stepped base and shaft are flat-sided blocks. The cross head looks crumpled from the 3/4 below view. | mid, village centre
market_stall_a | CHEAP | The magenta valance on the awning is cloth (normals inward, double-sided). Plank wall, crates and fruit are simple boxes and spheres. | close, village
market_stall_b | CHEAP | Same frame. Pots hang on a line. Same cloth note. | close
market_stall_c | FLOATING, CHEAP | An octagonal disc (cheese or sign) floats in mid-air by the left post with no contact (left/right views). Hoppers have open rims. | close
moor_windbreak | CHEAP, SEE-THROUGH | Seven separate low-poly icosphere eggs in an arc with gaps between them (top view). Doesn't read as a windbreak. | mid
mooring_post | CHEAP | 6-sided post. The rope ends in mid-air (meant to run to a boat, but it is cut off). | mid, waterside
ox_skull | BROKEN SHAPE | A tapered box head with sphere-nub "eyes" and tube horns. No eye sockets, nasal cavity or bone form. Reads as a cartoon bull mask, not a skull. | close (the "crumpled bone prop" class)
postern_gate | GOOD (minor CHEAP) | Bars, spikes and a drop-bar in brackets read correctly. Plain square bars, no rivets. | close
prop_altar_cloth | FLAT, CHEAP | A 1 cm flat sheet with tassel sticks. No drape over the altar edges. | close, interior
prop_bed_straw | CHEAP | Box bed: flat headboard panel, box mattress, a sphere "pillow" and a loose slab. The back view is one blank panel. | close, interior
prop_bookshelf | BROKEN SHAPE (check) | The straight front and back views both show a blank solid slab with no shelves or books. Only the 3/4 view shows shelves. Either a board covers the open face or the face setup is wrong. | close, interior
prop_brazier | GOOD | Detailed bowl, scroll legs and rivets (rivets have open edges). The plinth is a plain octagonal prism. | close
prop_bucket | CHEAP | Staves are fine, but there are no real hoops, only small stray rectangles near the base. | close
prop_candlestick | FLOATING | The finger-loop bar floats beside the stem, not touching it (front, back and 3/4 views; zoom confirmed). | close, interior
prop_cauldron | CHEAP | Low 12-sided silhouette with faceting visible on the belly. Handle lugs poke through as straight pins. | close
prop_censer | GOOD | The tripod and teardrop censer read well. Tiny magenta at the finial tip (double-sided). | close
prop_chest | CHEAP | The domed lid is a single skin: a dark edge band along the arc in the side views. Iron straps are flat strips with open edges. Overall a plain box. | close, interior
prop_cobweb | GOOD | Fine as a cobweb card. | close
prop_cradle | BROKEN SHAPE, CHEAP | A solid box on rockers. The rockers only meet the box at the ends, with a gap in the middle. Two loose slats stick out diagonally at the head (side views). Spindles stand above the rim. | close, interior
prop_crock_set | CHEAP | Lathe pots are acceptable, but the jug handle is a flat rectangular tab (top view). Silhouettes are 10-sided. | close
prop_cupboard | FLOATING | Four bowls float above the cupboard top: flat lenses with a clear gap (front view, zoom confirmed). Magenta strips down both door edges: the carcass inside shows through the door gap (double-sided). | close, interior
prop_herb_bundle | BROKEN SHAPE | The "herb bundles" are smooth teardrop blobs on strings. They read as gourds, not herbs. | close, interior
prop_letter | GOOD | A flat sheet with a seal, fine for its size. | close
prop_loom | GOOD (minor CHEAP) | Warp-weighted loom reads correctly. The cloth is a flat slab. | close
prop_pot_hearth | CHEAP | Faceted pot with a segmented handle. OK. | close
prop_rug_long | GOOD | Flat rug with fringe. Faint seam lines in the top view. | close
prop_rug_round | CUT (minor) | A dark crease ring around the inner circle in the top view (shading or seam artifact). | close
prop_sarcophagus | CHEAP, FLOATING (minor) | 164 tris: plain box, gable lid, flat panels, no carving. A cross bar sits balanced on the gable ridge with gaps under its arms. | close, crypt
prop_spinning_wheel | FLOATING, CHEAP | A short slat floats above the bench by the distaff (side views, zoom confirmed). The treadle plank lies loose on the floor. The frame is one sloped plank. | close, interior
prop_stool | CHEAP | Disc seat on three plain sticks. | close
prop_toy_horse | CHEAP | Blocky boxes. Acceptable as a toy. | close
prop_urn | CUT | Handles are chains of separate boxes with gaps and kinks, and the ends don't meet the body (zoom). | close
punt | CHEAP | Placed upturned on purpose (village_props.gd). Even so it is a square-ended box tray with no rake or sheer, and reads as a crate. | mid, waterside
quarry_block | CHEAP | A plain box on skids with low-poly chips. | mid
quest_lantern | GOOD (minor CHEAP) | Reads as a lantern. The glass is a solid egg. | close (quest item)
quest_mug | GOOD | | close
quest_slate | CHEAP | A slab leaning on a shapeless lump base. The inscription is three raised bars. | close (quest item)
quest_staff | CHEAP | A plain stick with a separate pouch lying 0.3 m away on the ground. The pouch is a lumpy low-poly bag. | close (quest item)
quest_tongs | GOOD | | close
rite_lamp | CHEAP | Plain square pillar with a tiny lantern on top. | mid
root_knot | BROKEN SHAPE | A lumpy disc on four straight stick legs. Reads as a UFO or table, not a root knot. | close, ground
rope_seg | BROKEN SHAPE | A ball of flat, intersecting ribbon strips, crumpled in every view. Unreadable as rope. | close
ruin_drowned | FLOATING, BROKEN SHAPE | Both piers (PierA and PierB in the json) sit at x=0 on top of each other, so the 5.5 m arch hangs in mid-air above one centre column (front/back views). ArchStub overlaps the arch's left end (magenta, double-sided). | far landmark, but large and obvious
ruin_marker | CHEAP | Faceted stele in a socket base. The top view shows a cavity with jumbled geometry around the stele. | mid
ruin_shrine | CHEAP (minor) | Tower is fine. A stray cube pokes out of the base corner (all views). | far landmark
sack | BROKEN SHAPE, CHEAP | 40 tris: crude faceted cone with an open neck. The base is open (magenta from below, double-sided). | close
sack_open | CHEAP | Open base (magenta from below) and magenta inside the rim: normals inward (double-sided). Shape is acceptable. | close
sig_ballista | CHEAP | Box-beam frame. Open edges at the axle ends. The bowstring is added at runtime. | far signature prop
sig_bark_rack | CHEAP | The whole rack leans about 15 degrees with no brace (side views). Bark strips are flat slabs. | far
sig_bell_half | CHEAP | Broken bell reads correctly. Thin band rings stick out past the bell surface. A shard lies tilted on the ground. | far
sig_boat_hull | GOOD | Wreck frame reads well. | far
sig_cairn_stack | FLOATING, SEE-THROUGH, BROKEN SHAPE | Tiers are separate rings with dark gaps between them. The top stone floats clearly above the top tier (zoom). Reads as a toy ring-stacker, not a cairn. | far, but at eye level
sig_carved_stone | CHEAP | A plain standing stone with token carving bars. Loose debris capsules have open ends (magenta, double-sided). | far
sig_charcoal_clamp | CHEAP | Low-poly dome with random cubes stuck in it. Stakes and logs are acceptable. | far
sig_column_stub | GOOD | | far
sig_eel_basket | CHEAP | Reads as a coopered barrel, not wicker. Open edge at the funnel rim. A stray pebble sits in the top view. | far
sig_fallen_arch | FLOATING, CHEAP | Five plain boxes. The centre block floats about 0.5 m up with nothing below it (front/back views). | far
sig_fish_rack | CHEAP | Bare A-frames and two rails, with no fish (thatch part only). | far
sig_fungus_ring | CHEAP | Nine primitive T-shaped mushrooms (cylinder plus cap). The glow caps are added at runtime. | far
sig_grave_mound | SEE-THROUGH | The mound is a shell with open ends and no floor: background shows under the arch at both ends (front/back views). Magenta end in the 3/4 view. The headstone is a plain slab. | far, but visible at eye level
sig_haystack | CHEAP | Faceted 16-sided dome with no straw detail. Rope weights and crown slats have open ends (magenta, double-sided). | far
sig_helmet_cairn | FLOATING, CHEAP | The top helmet floats about 0.15 m above the top block (zoom confirmed). Side helmets and shields cling at angles to the block edges. Stack is plain boxes. | far
sig_lamp_post | CUT, CHEAP | The base box is open on top (yellow square, top view) and there is a gap line between the pole foot and the base (front views). The lantern is added at runtime. | far
sig_lantern_pole | GOOD (minor CHEAP) | Lantern added at runtime. | far
sig_leaning_pillar | GOOD | Minor: the capital is a crumpled octagon in the top view. | far
sig_notice_board | CHEAP | Posts are open strips (yellow seams along their whole length). The board is blank in the model (chalk quad added at runtime). | far
sig_pews | CHEAP | Pews are plain slabs. | far
sig_pikes | CHEAP | Thin sticks with arrow tips. | far
sig_pipe | CUT | Heavy triangulated shading streaks along the pipe barrel (front/back views). Hoop rims are stacked open loops (yellow) with magenta slivers (double-sided). | far
sig_plough | CHEAP, FLOATING (minor) | Plank frame. A small peg cube floats beside the beam (side views). | far
sig_reed_fence | GOOD | | far
sig_saltheap | CHEAP | Faceted lump with a shovel stuck in. Acceptable at range. | far
sig_scarecrow | GOOD | | far
sig_scorch_post | CHEAP | A 90-tri tapered post. | far
sig_shield_pole | FLOATING | The shield is not attached: there is a clear gap between the shield and the pole in the top and side views. | far
sig_signal_pole | GOOD (minor CHEAP) | | far
sig_sluice_wheel | CHEAP | Box paddles. A big bearing block sits inside the lower wheel and reads as an error. | far
sig_snare | FLOATING, CHEAP | Three bare sticks. The two short ones hover about 0.1 m off the ground (front view). The rope is added at runtime. | far
sig_string_poles | GOOD (minor CHEAP) | Rope and lanterns are added at runtime. | far
sig_wind_flag | GOOD (minor CHEAP) | The banner is added at runtime. | far
sig_windbreak | CUT | Both gable ends and the base are open: the hollow inside shows at eye level from the ends (magenta, double-sided, so not see-through but visibly hollow). | far
sig_wood_stack | FLOATING, CHEAP | Logs are plain octagonal prisms with gaps between them, not resting on each other (front/back views). Stray pebble in the top view. | far
sig_wreath_stake | CHEAP | The wreath is a ring of flat box tiles with visible joints. | far
site_bucket_a | GOOD | | close
site_bucket_b | GOOD | Minor S-shaped crease on the inner floor. | close
site_hay_a | GOOD (minor CHEAP) | Patchy faceted shading on the bale. | close
site_hay_b | BROKEN SHAPE | Loose hay made of overlapping rectangular slabs (top view). Reads as planks or paper. | close
site_kindling_a | FLOATING, CUT | The binding loop is far larger than the bundle, floats around it with a big gap and is open at one point (yellow). Sticks are square bars. | close
site_kindling_b | CHEAP | Square bar sticks. | close
site_log_a | CUT | The end-grain disc is set inside the bark tube, leaving a magenta ring at both ends (the inner wall shows; double-sided). Small flat bark flaps stuck on. | close
site_log_b | CUT | Same as log_a and worse: the end disc is offset, leaving a wide crescent. | close
split_log | CHEAP | A 24-tri wedge with no bark. | close, small
ss_barrow | CHEAP | Smooth blob mound. The entrance stones in the top view are a separate arc outside the mound. Open edges at the roof slab. | far
ss_block_a | CUT, FLAT | A 40-tri cube with smoothed normals: pillow-like soft shading and pinched corners. | depends on use
ss_block_b | CUT, FLAT | Same, plus open edges and a diagonal triangulation crease. | -
ss_block_c | CUT, FLAT | Same as a. | -
ss_crypt | SEE-THROUGH | Diamond-shaped holes between the wall courses show the background (front, back and side views). Roof faces have large open sliver triangles (yellow, top view). Plinth is a plain box. | far, but large
ss_oak | BROKEN SHAPE (minor) | Branches are twisted drill-bit spirals. Root and branch tips are open (magenta, double-sided). The trunk sculpt itself is good. | far
ss_plank_a | CHEAP, CUT | Despite the name it is a 1 m bevelled cube. Triangulation shading streaks. | -
ss_plank_b | CHEAP, CUT | Same as a. | -
ss_plank_c | CHEAP, CUT | Same as a. | -
ss_tower | CHEAP | Masonry relief is acceptable. Merlon tops are open (magenta, double-sided) and visible from below. Open seams along the wall corners (1600 open edges). | far
stake_lantern | GOOD | | mid
stake_lantern_s | GOOD | | mid
tavern_chair | GOOD (minor CHEAP) | | close, interior
tavern_duckboard | GOOD | | close
tavern_footstep | CHEAP | A plain box step. | close
tavern_hearth | BROKEN SHAPE, FLAT | The firebox is a flat recessed panel with no depth and reads like a TV screen. The chimney breast is plain slabs. | close, tavern hero piece
tavern_lamp_post | GOOD | | mid
tavern_rushes | GOOD | Sparse strands, fine as floor rushes. | close
tavern_table | GOOD | | close
tavern_tap | GOOD (minor CUT) | The spout joins the body with a notch. | close
trough | CHEAP | Legs have open feet (magenta from below, double-sided). Plank sides are acceptable. | mid
turf_stack | FLOATING | The top turf slab floats well above the stack (front and side views). | mid
village_gate | GOOD | | mid
wall_low | GOOD (minor CHEAP) | Plain coursed boxes. | mid
wall_pier | CHEAP | Box drums with a pyramid cap. | mid
washing_line | GOOD | | mid
wayside_clamp | GOOD (minor CHEAP) | Open base (double-sided). | mid
wayside_fire_ring_a | CHEAP | Low-poly icosphere stones. The ash disc dips below ground (magenta underside, double-sided). | mid
wayside_fire_ring_b | CHEAP | Same as a. | mid
wayside_fire_ring_c | GOOD (minor CHEAP) | The spit frame reads well. | mid
wayside_grave_aldo | FLOATING, CHEAP | The flower sprig floats about 0.1 m above the mound (front and side views). Its leaves are magenta (double-sided). The mound is a smooth egg. | mid, story grave
