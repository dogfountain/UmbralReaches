# Model review by eye, part aa (139 sheets)

Every sheet in `/private/tmp/claude-501/sheets_part_aa` was looked at (`shots/model_audit/<name>.png`), with crops where a part looked off.

Revised after the coordinator's two corrections:

1. Magenta on a part whose material is double-sided (`gltf.<part>.double_sided == 1`) is not a hole in game, because Godot draws both
   sides. Such parts are noted as "normals inward (double-sided, shades OK)" and not counted as SEE-THROUGH or INSIDE-OUT.
   Only magenta on single-sided parts counts.
2. The sheets render without the game's textures and shaders. `white_c0` is 0 on all 139 files, so FLAT/WHITE is kept only where a part
   shows a different flat placeholder colour (the orange trunks).

Single-sided parts with back faces in this set: the four horses' `horse` mesh (314-456 rays), `aaa__chanter` G_Body (3),
`aaa__husk` G_Body (1), `falling_mountain_far` Cliff__far (8) and `moonbridge_far` Arch__far (15). All other magenta is on double-sided parts.

Calls kept on the coordinator's word, although the json marks those parts double-sided:
- The cottages' open floors and open-backed stairs, and the slant-cut trunk bases.
- Both are open, uncapped shapes. Double-sided drawing hides the background but still shows a hollow inside.

Verdicts: SEE-THROUGH, FLOATING, INSIDE-OUT, FLAT/WHITE, CUT, BROKEN SHAPE, CHEAP, GOOD.
Format: name | verdict(s) | what is wrong and where | how visible in game

## aaa/ (hero-rig characters)

- aaa__anim_humanoid | BROKEN (placeholder) | the file holds only an 80-tri 2 m `Icosphere`, and the sheet renders blank. It is an animation library carrying a stray placeholder ball | none if never instanced; check it is stripped
- aaa__anim_wanderer | BROKEN (placeholder) | same: only an 80-tri `Icosphere`, blank sheet | none if never instanced
- aaa__bulwark | CHEAP | the shield is a flat raft of open-ended cylinders (top view: hollow tube ends); the mace head is a boxy cage. Note: normals inward on G_Trews (legs), G_Cudgel and G_Belt (double-sided, shades OK) | enemy at melee range: high
- aaa__chanter | SEE-THROUGH (minor) | 3 back-face rays on the single-sided G_Body. Note: normals inward on G_Hood, G_Tunic and G_Cage (double-sided, shades OK) | enemy: low
- aaa__cinder_caster | GOOD | the white apron on the sheet is base colour, not COLOR_0. Note: normals inward on G_Apron (double-sided, shades OK) | enemy: low
- aaa__gaunt | GOOD | Note: normals inward on G_Loin (204 rays, the whole loincloth) and G_Shroud (double-sided, shades OK); fix the winding if lighting reads wrong | enemy: low
- aaa__husk | GOOD (minor) | 1 back-face ray on G_Body. Note: normals inward on G_Spade (107) and G_Kilt (84) (double-sided, shades OK) | enemy: low
- aaa__mannequin | CHEAP | a stacked-box placeholder body: box head, ring-segment torso, stick limbs, spike feet | debug only? If shown in game: very bad
- aaa__mannequin_wretch | CHEAP | the same box mannequin with a saw-tooth torso | as above
- aaa__ossuant | FLOATING | a loose spike floats beside the left shin (front and left views). Note: normals inward on G_Rag and G_Claws (double-sided, shades OK) | enemy: medium
- aaa__pilgrim | GOOD | Note: normals inward on G_Sleeves (303) and G_Robe (163), the whole robe (double-sided, shades OK) | enemy: low
- aaa__quiller | GOOD | Note: normals inward on G_Hood and G_Strap (double-sided, shades OK) | enemy: low
- aaa__shade | GOOD | protected design. Note: normals inward on SH_Hood (197), SH_Mantle (112) and SH_Stole (86); the hem is open from below (double-sided, shades OK) | signature enemy: low issue
- aaa__spitter | GOOD | Note: normals inward on G_Harness (double-sided, shades OK) | low
- aaa__tollman | GOOD | Note: normals inward on G_Tunic and G_Hood (double-sided, shades OK) | low
- aaa__wanderer | GOOD | the white silhouette on the sheet is untextured base colour (no COLOR_0); protected design. Note: normals inward on G_Staff (26) (double-sided, shades OK) | player hero: low issue on this evidence
- aaa__wretch | GOOD | Note: normals inward on G_Kilt and G_Belt (double-sided, shades OK) | low

## bosses/

- bosses__vb_anchoress | CHEAP | a huge block of stacked pillow-like slabs behind the head fills the whole back view (crop): reads as a pile of boxes; slab books at the feet. Note: normals inward on G_Gear (double-sided) | boss: very high
- bosses__vb_ascended_warden | GOOD | Note: normals inward on G_Gear (580: the halo ring, every ray spike, and the disc behind the head) (double-sided, shades OK); fix the winding so lighting on the halo reads right | boss: medium (lighting only)
- bosses__vb_bone_abbot | BROKEN SHAPE | the robe is shredded; the top view is a crumpled mess; the candle crown is all open edges. Note: normals inward on G_Gear (257) (double-sided) | boss: very high
- bosses__vb_speaking_crown | CHEAP | the skirt is flat slats with gaps between them; trumpet-bell head. Note: normals inward on G_Gear (double-sided) | boss: high
- bosses__vb_thornwarden | FLOATING, BROKEN SHAPE | a stag-beast with 13k open edges of thorn cards; thorn bits float under the belly (crop); a lumpy blocky body with a grey ball hanging under the chest; cone tail | boss: very high

## Props and buildings

- anchor_cairn | CHEAP | a neat cone of identical rounded bricks with a stick cross; too regular, reads as stacked soap bars | landmark: medium
- boot | BROKEN SHAPE, CHEAP | reads as a flower pot on a block: a cylinder shaft, a box sole and a dome toe; no boot silhouette | prop close up: high
- brazier | CHEAP (minor) | octagonal plinth with flat sides; the fire is a flat disc (top view) | close prop: medium
- briar_wall | FLOATING | thorn bits float in the air (yellow specks in the front and side views). Note: open stem ends and strands are double-sided | barrier: medium
- cairn | CHEAP, BROKEN SHAPE | a heap of intersecting flat-shaded boxes poking through each other; reads as crumpled cardboard, not stones | marker, close: high
- cairn_field | CHEAP, FLOATING | stacks of rounded boxes; top stones sit with visible gaps and overhangs (front and right views) | dressing: medium
- cottages__cottage_cobb | SEE-THROUGH (kept) | the floor is an open slab (magenta from below); the entry stair is an open-backed shell, its back visible below the foundation from the front view; a roofless ruin with stick rafters. json: cobb__stone is double-sided | village: medium
- cottages__cottage_cobb_far | SEE-THROUGH (kept), CHEAP | flat panel walls; open floor from below | far LOD: low
- cottages__cottage_harrow | SEE-THROUGH (kept) | same open floor and stair shell | village: medium
- cottages__cottage_harrow_far | SEE-THROUGH (kept), CHEAP | flat slabs; open floor | far LOD: low
- cottages__cottage_maud | SEE-THROUGH (kept) | open floor and stair shell. Note: normals inward on the timber strip under the eave (double-sided) | village: medium
- cottages__cottage_maud_far | SEE-THROUGH (kept), CHEAP | open floor; the roof underside shows normals inward (thatch double-sided) | far LOD: low
- cottages__cottage_reed | SEE-THROUGH (kept) | open floor and stair shell | village: medium
- cottages__cottage_reed_far | SEE-THROUGH (kept), CHEAP | open floor; roof underside | far LOD: low
- cottages__cottage_south | SEE-THROUGH (kept) | open floor and stair shell; timber eave strip normals inward (double-sided) | village: medium
- cottages__cottage_south_far | SEE-THROUGH (kept), CHEAP | open floor; roof underside | far LOD: low
- dwarf_bartender | CHEAP, FLOATING | built from primitives: box torso, cylinder arms with a gap at the shoulder, hexagon hands floating off the wrists (top view), slab feet, a face that does not read | tavern NPC: very high
- dwarf_patron_a | CHEAP, FLOATING | the same primitive kit, seated; hands float apart from the arms | very high
- dwarf_patron_b | CHEAP, FLOATING | same | very high
- dwarf_patron_c | CHEAP, FLOATING | same | very high

## Flora (leaf cards are textured in game; judged on shape only)

- flora__birch_0 | CHEAP | the crown is big flat hexagon cards | forest: high count
- flora__birch_1 | CHEAP | same | high
- flora__birch_2 | CHEAP | same; three-stem trunk | high
- flora__cypress_0 | CHEAP | a column of large square cards; the top view is a pile of paper squares | medium
- flora__cypress_1 | CHEAP | same | medium
- flora__fruit_0 | FLAT/WHITE, FLOATING | trunk and branches are flat placeholder orange; one card floats above the crown with no branch (front and back views) | orchard: high
- flora__fruit_1 | FLAT/WHITE, CHEAP | flat orange trunk; sparse giant cards | high
- flora__fruit_2 | FLAT/WHITE, CHEAP | flat orange trunk; leaf clusters off the branch tips | high
- flora__ground_ashdrift | GOOD | three ground quads, texture-dependent | low
- flora__ground_bramble | CHEAP | giant flat hexagon cards on sticks; does not read as bramble | medium
- flora__ground_cattail | CHEAP | three huge flat panels in a triangle; no cattail shape in the geometry | low-medium
- flora__ground_cinders | GOOD | small rounded pebbles | low
- flora__ground_deadbush | CHEAP | a few huge cards on a twig base | medium
- flora__ground_fern | CHEAP | a star of flat rectangles | medium
- flora__ground_flowers | CHEAP | crossed strip cards | medium
- flora__ground_glowcap | CHEAP | every cap is hollow underneath, no gills (double-sided, so not a hole) | close: medium
- flora__ground_gorse | CHEAP, FLOATING | a few big cards, some detached from the stems (top view) | medium
- flora__ground_grass | GOOD | crossed cards, texture-dependent | low
- flora__ground_heather | GOOD | card clump | low
- flora__ground_lily | FLOATING | flowers hover above the pads with a clear gap (crop of the side view); pads crumpled and poking through each other. Note: pad undersides double-sided | pond: medium
- flora__ground_litter | GOOD | ground quads | low
- flora__ground_log | CHEAP, CUT | a hexagonal prism log with flat hex end caps; loose bark shells at the ends with open rims; box branch stubs | close prop: high
- flora__ground_moss | GOOD | ground quads | low
- flora__ground_mushroom | CHEAP | hollow cap undersides, no gills (double-sided) | close: medium
- flora__ground_reeds | GOOD | strip cards | low
- flora__ground_roots | CHEAP | four-sided square tubes with hollow diamond ends visible from the side (double-sided) | close ground: medium
- flora__ground_scaffold | CHEAP, FLOATING | loose cylinder sticks and planks; the diagonal sticks rest on nothing clear (front view) | low-medium
- flora__ground_shrub | CHEAP | a handful of huge cards | medium
- flora__ground_stump | CHEAP | octagonal stump with a flat top (no rings, no break); roots are flat wedges with open tips | close: medium
- flora__ground_tallgrass | GOOD | wall of cards | low
- flora__oak_0 | CHEAP | a dense crown of hexagon cards | high count
- flora__oak_1 | CHEAP | same | high
- flora__oak_2 | CHEAP | same | high
- flora__oak_3 | CHEAP | same | high
- flora__pine_0 | FLOATING | horizontal slab cards; the top tuft sits as a detached cluster above the crown (front, back) | high
- flora__pine_1 | CHEAP | slab cards; top cards stick out sideways | high
- flora__pine_2 | CHEAP | same | high
- flora__pine_3 | FLOATING | the top card cluster leans off the trunk tip (front view) | high
- flora__sapling_0 | CHEAP | cards on a stick | medium
- flora__sapling_1 | CHEAP | same | medium
- flora__sapling_2 | CHEAP | pine-tier slabs; roots are straight spikes | medium
- flora__snag_0 | CUT, SEE-THROUGH (kept), FLOATING | the trunk ends in a flat cut cap; the open base is cut on a slant, so the hollow shows from the side views; a stray sliver floats in the top view | medium
- flora__snag_1 | CHEAP | the open base shows on the slanted bottom; leaves on a "snag" | medium
- flora__snag_2 | FLAT/WHITE | the trunk is flat placeholder orange; open base | medium
- flora__snag_3 | CHEAP | open base visible from the 3/4 view | medium
- flora__willow_0 | SEE-THROUGH (kept) | the trunk base is cut on a slant, so the open bottom shows in the front, left and 3/4 views | high
- flora__willow_1 | SEE-THROUGH (kept) | same slanted open base (front) | high
- flora__willow_2 | SEE-THROUGH (kept), FLOATING | slanted open base; leaf strips scattered beyond the branch tips (top view) | high
- flora__windtree_0 | SEE-THROUGH (kept) | open base visible on the leaning trunk (front, right) | medium
- flora__windtree_1 | SEE-THROUGH (kept) | same | medium
- flora__yew_0 | FLOATING | one card cluster floats past the crown edge at the right (front) | medium
- flora__yew_1 | FLOATING | lone cards float above and beside the crown (front, back) | medium

## More props

- found_block | GOOD (kit) | plain bevelled cubes; fine as a foundation kit piece | low
- gauntlet | CHEAP, BROKEN SHAPE, FLOATING | a flat box cuff over a purple blob with three cylinder fingers and box nails; a nail box floats off the thumb (side views) | held or worn: very high
- gothic_bay | GOOD | Note: normals inward on Wall (1004), Spandrel, Archivolt and the piers; the window shows its back side (double-sided, shades OK). Fix the winding: 6.7 % of rays see back faces | architecture: medium (lighting)
- grunt_bulwark | FLOATING | the shield hangs from the knees to below the feet, clipping into the ground. Note: normals inward on the helmet and shield (body, double-sided) | enemy: very high
- grunt_burrower | CHEAP | plate bands are flat open strips; legs are tubes with fin plates | enemy: medium
- grunt_chanter | FLOATING | a staff pole runs from the hem to far below the feet; the robe is a stiff cone of flat panels. Note: hood normals inward (double-sided) | enemy: high
- grunt_cinder_caster | FLOATING | a censer pole and pot hang below the feet into the ground. Note: hood normals inward (double-sided) | enemy: high
- grunt_crawler | FLOATING, CHEAP | head, thorax and abdomen are separate blobs with gaps (side views); the legs are loose bars, not joined, in the top view | enemy: high
- grunt_gaunt | GOOD | Note: hood and skirt normals inward (body 482, double-sided) | low
- grunt_husk | FLOATING | the shield floats in front of the body with a clear gap (side views); a loose curved bar sits far off the body (top view). Note: hood normals inward (double-sided) | enemy: very high
- grunt_leaper | GOOD (minor) | the wolf form reads; fur cards open-edged as expected | low
- grunt_mite | FLOATING, CHEAP | the head floats off the body (side views); legs are loose sticks around a cone-roofed body | enemy: high
- grunt_ossuant | GOOD (minor) | open rib strips; reads as a skeleton | low
- grunt_pilgrim | FLOATING | the backpack box floats behind the back (side views); a staff pole goes far below the feet. Note: hood normals inward (double-sided) | enemy: high
- grunt_quiller | FLOATING | the quiver floats well behind the back (side views). Note: hood normals inward (double-sided) | enemy: high
- grunt_spitter | GOOD (minor) | small inward normals on the skirt hem (double-sided) | low
- grunt_tollman | FLOATING | a lantern or bucket hangs detached below the feet. Note: hood and skirt normals inward (double-sided) | enemy: high
- grunt_wretch | FLOATING | a pole runs through the body to below the feet. Note: collar band normals inward (double-sided) | enemy: high
- hand_lantern | FLOATING, CHEAP | the hanging ring and links float above the cap with gaps between them (front, side); the cap is a plain double cone; the glass is flat panels. Note: IronCage normals inward (double-sided) | carried by the player: very high
- hermit_cell | GOOD | stone hut on a stone plinth | low
- hermit_leanto | GOOD | reads well | low
- hermit_ring | CHEAP (minor) | the standing stones are plain tapered prisms | medium
- horse_draught | SEE-THROUGH, CUT, CHEAP | the saddle and saddlebags show open insides on the single-sided `horse` mesh (405 rays; sides, top); hooves are pointed wedges like arrowheads; faceted low-poly body | mount, close: very high
- horse_fenpony | SEE-THROUGH, CUT, CHEAP | same open saddle (426 rays) and rein band; wedge hooves | very high
- horse_garron | SEE-THROUGH, CUT, CHEAP | same (456 rays) | very high
- horse_palfrey | SEE-THROUGH, CUT, CHEAP | same (314 rays) | very high
- husk_head | CHEAP, BROKEN SHAPE | two overlapping spheres with two dot eyes; no face | close up: high
- husk_torso | CHEAP | a cone over a flared box with a jagged band; reads as a bucket | close up: high
- import__stone_step_platform | CHEAP (minor) | three plain stacked slabs, no wear or bevel variation | medium
- landmarks__drowned_causeway | CHEAP | a row of plain box pillars with flat mushroom caps; a gap in the row (top view) | landmark: medium
- landmarks__drowned_tower | FLOATING (minor) | small stone chips float off the island edge (right view, 3/4 below) | landmark: medium
- landmarks__drowned_tower_far | CHEAP | a cylinder and cone on a flat cone skirt | far LOD: low
- landmarks__falling_mountain | BROKEN SHAPE | a lumpy mass of melted boxes. Note: Cliff__rock normals inward along the block seams (262 rays, double-sided) | landmark: high silhouette
- landmarks__falling_mountain_far | BROKEN SHAPE, SEE-THROUGH (minor) | the same melted-box mass; 8 back-face rays on the single-sided Cliff__far (top view, a spot by the centre) | far: low-medium
- landmarks__hermit_camp | CHEAP | the lean-to wall is one big flat sheet; crates and logs are primitive boxes and cylinders; a lone pole stands apart | POI: medium
- landmarks__moonbridge | BROKEN SHAPE | a crumpled, melted surface. Note: Arch__rock normals inward along the seams (201 rays, double-sided) | landmark: high
- landmarks__moonbridge_far | BROKEN SHAPE, SEE-THROUGH (minor) | crumpled arch; 15 back-face rays on the single-sided Arch__far (small spots on the legs) | far: low
- landmarks__moonbridge_ring | CUT, CHEAP | the stones are thin flat twisted planks (wedge facets); flat radial blades on the ground with open edges | landmark: medium
- lantern | GOOD | the street lamp reads well; Ironwork normals inward at the glass bottom (double-sided) | low
- life__boar | GOOD | reads well | low
- life__cat | BROKEN SHAPE | a spike sticks straight up from the top of the head between the ears (every view); slab body | ambient: medium
- life__deer | CHEAP | round disc ears; a boxy collar step at the neck join | medium
- life__dog | BROKEN SHAPE, CHEAP | the ears are flat boxes sticking straight out sideways (front and back views) | medium
- life__elk | BROKEN SHAPE | antlers are flat discs on sticks. Note: chest and throat normals inward (Elk, double-sided) | medium
- life__fox | CHEAP (minor) | reads as a fox; oversized cone ears, primitive | low
