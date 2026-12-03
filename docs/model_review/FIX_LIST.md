# Model fix list, 1 Dec 2026 (from the eye review of all 556 sheets)

Source lines: `part_aa.md`, `part_ab.md`, `part_ac.md`, `part_ad.md` (one line per model, what is wrong and where).
Rules used: magenta on a double-sided part is not a hole; "white" only where `white_c0 > 0` (the sheets carry no textures).
Ranked by how close and how often the player sees it. Fix each, re-run `tools/blender/model_audit.py`, Read the after sheet
zoomed in, and for anything placed in a scene take an in-game still too.

## 1. Walk-in places and things you stand on (see-through, gaps)
- Weirford cot_a/b, inn, smithy, stables, watch_hut: open strip of air between walls and plinth all round; smithy and stables are the cottage shell with blank walls. **2 Dec:** wall/plinth gap ALREADY FIXED 1 Dec (checked low on every side and from inside the door). FIXED: the "loose cubes" were the entry steps hanging 19 cm over air: now solid blocks into the ground (all six). Smithy FIXED: a front wall with a wide braced doorway, an open-fronted forge (stone cheeks, fireback, plastered hood to the stack), bellows, quench trough, coal bin, colliders (the anvil is the game's `works_smithy.glb`). Stables FIXED: a 5 m cart entrance, stable half-doors, filled hay racks and mangers (`weirford_houses.py`). After `shots/model_audit/after_2dec/props_w2__weirford_<name>.png` + `closeup_*`.
- Cottages (all 10, Hearthward): open floors, open-backed entry stair shells (`*__stone`). **2 Dec FIXED** (`cottage_kit.py`): stairs and skirt foot already solid (1 Dec); the skirt top now closed under the floor, `_far` bases and roof slabs closed underneath, maud/south eave strip faced out. Hairline slivers at window reveals left (CLEAN, back rays 0-0.8 %). After `shots/model_audit/after_2dec/cottages__cottage_<name>{,_far}.png`.
- wonder_cave_0-6: floor edge a fringe of open sliver spikes, gaps against the walls, 3-5 floating pieces each. **2 Dec FIXED** (`wonder_caves.py`): fringe/gaps/floating already gone on 1 Dec; the rock folding over itself (`unfold()`) and loose doubled faces (`drop_crumbs()`) removed: no ray from inside escapes, 0 floating, open edges 0 (cave 0: 10, flicker_lib's). Bat Cave = cave 2, closed at its chamber corners. Mouth's slot is the stair opening (by design). After `shots/model_audit/after_2dec/wonder_cave_{0..6,mouth}.png` + `closeup_*`.
- chain_span (gapped slat deck, open chains), r37_bridge (open sliver arch rings). **2 Dec:** chain_span FIXED (`chain_span.py`): under-boarding, joists and hangers on the midspan platforms, approach steps solid to the ground, deck/platform colliders lowered onto the boards (were 6.5 cm high), 48 inside-out collider faces fixed, cresset rims and cask hoops closed, the toll hut's roof-to-wall wedge boarded. r37_bridge FIXED (`r37_west.py`): mortar band behind the voussoirs, joints widened past the flicker tolerance, kerb, plinth and coping stones; back rays 0.25 -> 0.02 %. After `shots/model_audit/after_2dec/props_w2__chain_span{,_toll}.png`, `shots/model_audit/after_2dec/r37_bridge.png`, `closeup_r37_bridge{,_deck}.png`.
- hk_flight_l/r: three box steps with a stringer slab cutting through: not a stair. **2 Dec FIXED** (`hollow_king_props.py`): already rebuilt 1 Dec as six 0.18 m nosed risers with close strings; riser boards now closed solids. Timber (the King's tree stair); walk collision is the kit's ramp (`hollow_king.gd`). After `shots/model_audit/after_2dec/props__hk_flight_{l,r}.png`.
- stair_column (Stair of Ascension): hole in the base, no top cap. **2 Dec LEFT: UNUSED** (nothing in core/world/ui/zz loads it; only tools/make_*.py).
- ss_crypt: diamond holes between wall courses, open sliver roof. **2 Dec FIXED** (`secret_sites.py`): walls closed solids, a dressed coursed plinth with coping and footing, gables up into the slates, slate courses spaced past the flicker pass. Left: a hairline at the wall foot, 4 tiny open triangles at the ridge ends. After `shots/model_audit/after_2dec/props__ss_crypt.png`.
- r37e_saltworks: see straight through the windows, a beam and post float. **2 Dec FIXED** (`r37_east.py`): windows already glazed 1 Dec; frame posts that stood in the door and window now flank them; the salt heap capped. The "crane off the roof" is the kit's parts all at the origin in the file (placed apart in game). r37e_works was cut-damaged (W59): rebuilt CLEAN. After `shots/model_audit/after_2dec/r37e_saltworks.png`, `closeup_r37e_saltworks_hall.png`, `shots/model_audit/after_2dec/r37e_works.png`.
- ruin_drowned: both piers at x=0, the 5.5 m arch hangs in the air. **2 Dec LEFT: not a fault**: a kit, every part at the origin in the file; `realm_pois_west_marches.gd` and `wayside_kit.gd` set the piers at +-2.6 under the arch's feet. CLEAN.
- hk_house: gaps under the gable and at the log-end notches, sliver roof. **2 Dec FIXED** (`hollow_king_props.py`): the gable runs up under the slates, barge boards, slate courses set 15 mm proud (the coplanar overlap had opened them); back rays 0.41 -> 0 %. After `shots/model_audit/after_2dec/props__hk_house.png`.
- r37_south_well: holes in the arch stones, flat backdrop panel. **2 Dec ALREADY FIXED** (1 Dec: cut voussoirs over a dark barrel throat, no backdrop panel). CLEAN. The flanking chalk masses are still plain boxes (buried in game).
- sig_grave_mound, sig_windbreak: hollow shells with open ends. **2 Dec:** sig_grave_mound already closed (1 Dec); its name plate set into the headstone. sig_windbreak FIXED: its rubble core capped (`close_core()`, `signature_props.py`), back rays 0.01 %. After `shots/model_audit/after_2dec/props__sig_{grave_mound,windbreak}.png`.
- orchard_mother_tree: uncapped hollow trunk tube. Slant-cut hollow trunk bases: willow_0/1/2, windtree_0/1, snag_0. **2 Dec FIXED** (`orchard_mother_tree.py`): the open tube was MotherFar (capped now, normals out); the near trunk's door jambs faced inward (fixed), the hollow closed by a charred plug, splinters and spikes rooted in the wood; back rays 0 on every part. Trunk bases FIXED (`flora/flora_tree.py`: the trunk runs on 0.6 m down into a closed rounded foot, limbs start inside their parent): willow_0/1/2, windtree_0/1, snag_0, also snag_1/3 and fruit_0/1/2, snag_2. After `shots/model_audit/after_2dec/orchard_mother_tree.png`, `shots/model_audit/after_2dec/flora__<id>.png` + `closeup_*`.

## 2. Characters and creatures (close, moving)
2 Dec pass (fresh `model_audit.py` on every file, sheets at AUDIT_RES=1024 read zoomed; one batched in-game capture of the enemies):
- dwarf_bartender, dwarf_patron_a/b/c: LEFT. Not drawn: `export_presets.cfg` excludes `dwarf_*`, the game draws the code dwarves
  (dwarf_rig). Their body pass stays W57/W66's artist pass.
- grunt_bulwark / husk / crawler / mite / pilgrim / quiller / chanter / tollman / cinder_caster / wretch (`grunt_*.glb`): NOT DRAWN.
  `GruntModel.USE_AAA` is true and every humanoid kind has `art/models/aaa/<kind>.glb`, so the `grunt_*` files are fallbacks. The
  shields, staffs, bells and censers on their sheets are rigid parts placed on their socket in game (`<tag>_<socket>`, drawn at
  the file's origin on the sheet). The pack/lid/quiver gaps are real in the fallbacks but `grunt_build.py` needs the MPFB add-on,
  which this Blender no longer has: not rebuilt. crawler, mite: rebuilt 1 Dec, one joined body, clean (0 back rays, 0 floating).
  The drawn `aaa/*` grunts were rated GOOD in the review except aaa__bulwark (shield a raft of open tubes) and aaa__ossuant (a
  small spike off the left shin): both need MPFB to rebuild (`aaa_char.py` -> `live_kit`), open.
- bosses: vb_bone_abbot: rebuilt since the review (robe drapes, candle crown 122 open edges in G_Gear), reads right: no change.
  vb_thornwarden: the ball under the chest is the heart-knot (the weak point, by design); the belly thorns root in the hide: no
  change. vb_anchoress: the block wall on her back is her cell (the design: "she brought the wall with her"): no change.
  vb_ascended_warden halo: winding and the file's normals agree (174 of 4,623 halo triangles disagree, scattered, not whole
  blades); Godot draws the gear double-sided and flips a back face's normal, so the halo lights right. A per-triangle flip was
  tried and reverted (it made 94 winding seams). Bosses need MPFB to rebuild too.
- titan_warden (all six): the cube crest was already replaced 1 Dec (a comb sunk into the helm). hierarch_l/r FIXED 2 Dec
  (`wonder_titans.py`): the fallen spear's blade point stood 0.2-0.6 m off the ground; the slope now sets it on the ground, the leaf
  blade laid flat. Bodies still blocky (CHEAP, section 5).
- life__cat: the "spike" is its upright tail seen from front/back: no fault. life__dog FIXED 2 Dec (`pets.py`): the drop ears hung
  2.5 cm off the cheeks (handles from the front); now they lie on the skull. Both still faceted (CHEAP).
- geese: heads already joined 1 Dec. FIXED 2 Dec (`yard_animals.py`): the shank stopped 6 mm over the webbed foot (the foot a
  floating slab); it now runs into the web.
- wretch_head / wretch_torso: not drawn (only BootDiag's load check lists them); the wretch draws `aaa/wretch.glb`.
- anim_humanoid, anim_wanderer: animation libraries; the 80-tri ball is never drawn (AaaClips reads the clips and frees the
  scene). Left (the wanderer's file is not to be touched).
- Not to touch (rule): wanderer_parts coat hem (single-sided, shows from low angles): Luke's call.

## 3. Props you walk past at fires, in towns, in quests
- tavern_hearth: firebox a flat panel, no depth ("a TV screen"). **2 Dec ALREADY FIXED** (recessed firebox, fireback, firedogs, logs). Sheet `shots/model_audit/check_2dec/props__tavern_hearth.png`.
- hand_lantern (the player carries it): ring and links float above the cap. **2 Dec FIXED** (`tools/make_hero_props.py` `build_hand_lantern`, rebuilt alone with HERO_ONLY): the cap's eye now passes through the last link, a forged neck up from the finial. After `shots/model_audit/after_2dec/hand_lantern.png`, `closeup_hand_lantern.png`.
- village_lamps, way_lanterns: lantern under the plinth, below ground; way_lanterns a jumble. **2 Dec LEFT: not a fault**: the lantern nodes sit at the origin in the file; `village_props.gd` hangs them from the bracket hook (checked assembled). way_lanterns is five variants stacked at one origin; apart each reads clean.
- sky_chain_chest (hero loot): see through the plank slits. star_crater_case: open planes, flat wedge lid. **2 Dec ALREADY FIXED** (lining boards behind the slits; star_crater_case a solid plank-and-iron box with a domed stave lid). Sheets in `shots/model_audit/check_2dec/`.
- lore_bench: seat floats over the legs. lore_headstone_broken, lore_tablet_cracked: broken chunk floating. lore_wheel: tyre detached. **2 Dec ALREADY FIXED** (1 Dec), all four checked.
- lore_saint_0 (hands and offering shredded), lore_saint_1/3 melted; lore_lectern_book (no spine, no cover); lore_rune_stone (no runes). **2 Dec FIXED** (`lore_props.py`): saint_0's bowl built as its own field (its cut had notched the chest), the scapular runs up under the mantle (saint_1/2/3 rebuilt too); lectern_book already fixed; rune_stone's runes cut deeper and larger. After `shots/model_audit/after_2dec/props__lore_saint_{0,1,2,3}.png`, `props__lore_rune_stone.png`.
- lore_rubble_a-d (m/p): crumpled paper balls. lore_cairn_stack, cairn, sig_cairn_stack: interpenetrating boxes / toy ring-stacker, floating top stone. **2 Dec FIXED** (`lore_props.py`): the 1 Dec split blocks' fracture faces now carry relief (were dead flat, read as cut gems). lore_cairn_stack, cairn, sig_cairn_stack ALREADY FIXED (1 Dec). After `shots/model_audit/after_2dec/props__lore_rubble_<x>_{m,p}.png`.
- inn_sign: chain links fly out diagonally. prop_candlestick: finger loop floats. prop_cupboard: bowls hover above. prop_bookshelf: blank slab front (check). **2 Dec ALREADY FIXED**: chains straight, candlestick ring forged on, cupboard bowls on the cornice, bookshelf has books (the slab is its back).
- chop_block: axe with no head. boot: a flower pot on a block. gauntlet: box cuff, cylinder fingers, floating nail. **2 Dec:** chop_block FIXED (`kit_arch_props.py`: the head was there but too small, now 1.4x). boot, gauntlet LEFT (wanderer gear, not to touch). After `shots/model_audit/after_2dec/props__chop_block.png`.
- rope_seg: crumpled ball of ribbons. ox_skull: box head, sphere eyes. root_knot: a disc on stick legs. sack: 40-tri cone. **2 Dec ALREADY FIXED** (1 Dec), all four checked.
- site_log_a/b: end discs inside the bark tube. sig_helmet_cairn, sig_fallen_arch, turf_stack, sig_shield_pole, menhir: pieces float clear. **2 Dec:** site_logs, sig_fallen_arch, sig_shield_pole, turf_stack, menhir ALREADY FIXED (1 Dec). sig_helmet_cairn FIXED (the helms' inner face crossed the outer: 0.31 -> 0 % back rays). After `shots/model_audit/after_2dec/props__sig_helmet_cairn.png`.
- hw_shrine: roof juts 2/3 past a thin wall, unsupported. prop_spinning_wheel, wayside_grave_aldo: floating bits. prop_herb_bundle, site_hay_b: broken shapes. **2 Dec:** hw_shrine, spinning_wheel, herb_bundle ALREADY FIXED (corbels and piers carry the roof). wayside_grave_aldo FIXED (`easy/graves.py`: edging stones and leaves bedded). site_hay_b FIXED (`easy/site_clutter.py`: straws follow the heap). After `shots/model_audit/after_2dec/props__wayside_grave_aldo.png`, `props__site_hay_b.png`.
- ossuary_bones: crumpled skull, shredded jaw (single-sided: real holes). **2 Dec:** skulls ALREADY FIXED (closed, 0 % back). LEFT: femur and vertebra coarse (110/72 tris, MultiMesh budget).
- fruit_0/1/2, snag_2: flat orange trunks. **2 Dec ALREADY FIXED** (no emission since 1 Dec; charred bark by design); rebuilt for the closed base.

## 4. Far and background
2 Dec pass:
- star_crater_heart / ridge / shards: FIXED (re-exported from `wonder_star_crater.py` uncut: the files were the old 10x cut's).
  Audit now 0 back rays, 0 floating on all three; the heart a closed gem, the shards solid prisms. (star_crater_case is section 3's.)
- sky_chain_anchor: LEFT, not seen in game. The open back is the hewn north face; the game's crag (`sky_chain.gd _crag`: 23 m
  deep, 9 m past each cheek, top 38 m against the face's 31-34 m) encloses it, and the open underside is under the ground.
- vista_caps: LEFT, not a hole in game. The gills are `__glow` parts the game draws unshaded with CULL_DISABLED
  (`realm_pois_west_reach.gd _mat`); the skins have 1-3 back rays. The magenta under the stem's foot is below ground.
- vista_milestone: already rebuilt (dry-stone enclosure and a pillar on stepped plinths): no floating slivers, 0 back rays.
- titan obelisks: already fixed 1 Dec (two iron bands clasp the shaft); stacked courses still CHEAP.
- oss_abbey "stray plank": not a fault. The file's pieces all sit at the origin; the "plank" is AbbeyRoof's slope showing past the
  tower on the sheet. In game the roof bay sits on the nave.

## 5. CHEAP (about 300 models)
Read as boxes or primitives below the AAA bar: listed per model in the four part files. After 1-4, raise the most-seen ones.
