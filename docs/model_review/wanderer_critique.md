# The wanderer: what is wrong with the model (2 Dec)

Looked at in Blender on the shipping source (`art/blender/aaa_wanderer.blend`, the game meshes `G_*`, full detail), drawn as the
game draws him (no head under the hood: the void face stands there at runtime). Rest pose and six clip poses (walk, run,
cast_bolt, ride_idle, slide_crouch, reach), a turntable every 30 degrees at eye height, from knee height looking up, and from
above; then close-ups. The background is lime green: a gap shows as green. Not judged here: how the skirt lies on the legs in a
clip (Blender only has the skin weights; in the game the skirt is cloth, checked with `zz/wanderer_clips_review --robe=2`).

Sheets (in `shots/model_review/wanderer/`):
`rest_eye.png`, `rest_low.png`, `rest_high.png`, `<pose>_eye.png`, `<pose>_lowhigh.png` for walk, run, cast, ride, crouch,
reach; `close_sleeves.png`, `close_hands.png`, `close_sleeves_poses.png`, `close_hood_belt.png`, `close_props_boots.png`.

## Worst first

| # | Where | What a player sees at 2-4 m | Sheet | Fix |
| --- | --- | --- | --- | --- |
| 1 | Forearms / wrists | There is no arm. Each glove ends in a ragged open rim at the wrist and hangs in the middle of a wide sleeve bell with nothing joining it to anything: from the front, below, or with the arm raised you look past the glove into an empty sleeve. The body mesh is the head only (`G_BodyHead`, cut at the collar) | `close_sleeves.png`, `close_sleeves_poses.png` | A long leather gauntlet cuff (or forearm) on each glove running up inside the sleeve past the elbow end of the bell, weighted to the lower arm; the sleeve's inside dark |
| 2 | Hands | Lumpy mittens: four sausage fingers with no knuckles, a blob thumb, about 666 triangles a hand. Not a leather glove | `close_hands.png` | New gloves: five fingers with knuckles, a thumb, seams, same dark leather; weighted to the finger bones (the rig has thumb, index, middle, ring, little x 3) |
| 3 | Staff hand (right) | The hand does not hold the staff: the fingers lie open in front of the shaft, the thumb points away, the shaft passes beside the palm. In cast_bolt the shaft also passes through the sleeve bell | `close_hands.png` (lower row), `close_sleeves_poses.png` | A closed grip round the shaft in the rest pose (fingers and thumb wrapped), checked in every clip |
| 4 | Lantern hand (left) | A half-open claw; the lantern's ring hangs under two finger blobs, not through the hand | `close_hands.png` (upper row), `close_props_boots.png` | A hook grip: fingers through the handle ring |
| 5 | Front of the coat below the belt | The two front bands merge into one that bends to his right, kinks at 0.6 m with bright orange smeared texels, and ends in a folded triangle over the hem band; the left front stands 3-5 cm off the right one; a dark slit opens between the two bands just under the belt | `rest_eye.png` (0, 30, 300, 330 degrees), `close_hood_belt.png` (belt_front), `before_hem.png` | The rebuilt skirt (in work): one straight band down the centre front, wrap-over fronts |
| 6 | Hem | Not one edge: a hem band at 0.12-0.22 m with red cloth and dagged teeth under it, the lowest edge anywhere from 0.03 to 0.19 m; the band's texels are stretched into gold streaks for about a third of the way round | `close_props_boots.png` (boots_front, boots_side), `rest_eye.png` | The rebuilt skirt: a level hem, the gold band's lower edge the hem, new unstretched texels |
| 7 | Sleeve bells | The cuffs' rims are a low-poly sawtooth (5-8 cm notches with straight facets), with teal lining slivers along the rim | `close_sleeves.png`, `close_sleeves_poses.png` | Even rims (or a deliberate, finer dag); lining set under the rim |
| 8 | Hood, inside | Without the head: a red funnel (the neck ring) stands in the hood, the lining is two teal walls with gaps between them, teal dashes along the opening's edge. The void face hides most of it in the game; from low angles the dashes show | `close_hood_belt.png` (hood_in) | Partly done by the hood fix (`wanderer_hoodfix.py`, to be applied after the deploy); the rim dashes are left |
| 9 | Hood, outside | A 5 x 12 cm hole at the crown (sky through it from above); slits and a pointed lower edge at the sides over the mantle; teal flecks where hood and mantle meet at the back; a flat faceted pleat down the back | `rest_high.png`, `close_hood_belt.png` (hood_side, hood_back) | The hole, the slits and the collar are closed by the hood fix; the back pleat and the flecks at the mantle seam are left |
| 10 | Shoulder strap | Where the baldric meets the belt (front left and back) it is crumpled into a zigzag of facets: reads as broken | `close_hood_belt.png` (belt_front), `close_props_boots.png` (back_upper) | Straighten the strap's last 10 cm onto the belt |
| 11 | Under the hood at the collar | Two dark grey wedge shapes ("fangs") stand on the mantle left and right of the centre front, joined to nothing | `close_hood_belt.png` (hood_in) | Find what they are (gear clasps or leftovers); seat them on the mantle or remove |
| 12 | Coat surface | Small black or teal flecks (2-4 cm slivers) on the chest sides, the back under the belt and the skirt: the lining's facets through the cloth | `close_hood_belt.png` (satchel, belt_front), `close_props_boots.png` (back_upper) | Below the belt gone with the rebuilt skirt (no lining layer); above it the lining set deeper |
| 13 | Ride pose | In Blender the thighs stand straight out through the skirt (weights only). In the game the cloth carries it; to be checked on the horse | `ride_eye.png` | Checked with the rebuilt skirt: the wrap-over front parts over the saddle |
| 14 | Lantern | Its handle ring floats 1-2 cm under the fingers (see 4); the frame and glass are sound | `close_props_boots.png` | With the hook grip |

Sound: the staff (shaft, binding, cage and orb), the satchel and pouch, the belt and buckle, the boots and ankle wraps, the
mantle and its trim, the sleeves' trim bands, the back of the coat above the hem.

## State on 2 Dec, evening

Done (docs/PROBLEMS.md W96, W98): 5 and 6 (the skirt rebuilt: wrap-over front, level hem, straight bands on new texels), 1 (forearms
and gauntlet cuffs on the gloves), 2 (gloves of jointed pieces on the finger bones), 3 (the fist is on the staff's bound grip in
every clip: the grip moved up the shaft), 8 and 9 in part (the hood tool applied: crown hole, slits and collar closed), 12 below the
belt, 13 (the fronts part over the thighs in the saddle). In the game's own clip poses 3 and 4 were better than the rest pose
shows: the clips close the fist and hook the lantern's ring.

Later the same day: 7 (the bell sleeves rebuilt: straight ends, a straight band at the end, dark inside, no slivers); the cloth has
the horse's barrel as a collider when he rides; the fronts are held together while his knees are together and the inner front is
kept behind the outer as drawn (the band's edge no longer reads torn in turns and casts).

Third round: 10 (the strap's zigzag at the belt smoothed), 11 (the two wedges were the mantle's clasp, hung in front of the
collar since the hood tool: laid on the mantle), 14 (in the game's clip pose the ring passes through the hooked fingers), the
band above the belt (one band from collar to hem), the rider seen facing the horse's head in the game (zz/horse_seq).

Fourth round: the upper sleeves' lower ends cut straight under the elbow; the mantle's dark blotches evened in its texels; the
cloth's horse collider longer and fatter (the saddle no longer through the skirt); the rider seen close and lit on the real
palfrey (he faces its head).

Fifth round (evening): the three things left above. The upper sleeves made new from the shoulder (one clean tube round the arm,
its cap inside the coat's shoulder, on clean wool texels; the bells' weights set round the arm): `shots/robe_ride/final/
sleeves_before.png`, `sleeves_after.png`, `sleeves_poses_*.png`. 9, the hood's back: the pleat was the hood's tail, a flat strip
(not drawn now); every wall under the outer one is out of the mesh (no flecks, and 8's teeth round the opening went with them),
the outer wall cut finer, evened and laid on clean texels, its hem on the mantle's weights: `hood_before.png`, `hood_after.png`,
`hood_game.png`. 13, the robe in the saddle on the real palfrey: his feet in the stirrups, the horse as five colliders, the cloth
driven to a riding cut (level along each leg under the knee, across the croup behind him): `ride_before_sheet.png`,
`ride_sheet.png`, `ride_halt.png`, `ride_gallop_a.png`; the bag at his hip hangs plumb there, the legs under the robe are dyed
dark (they were plain grey and pale cream strips of the atlas). The whole of him: `final_sheet.png`.

Left: in a deep bow a dark slit a finger high at the nape between the hood's hem and the mantle's collar; the mantle's own
facets and dagged hem; 12 above the belt (the lining's slivers at the belt's gathers); the fingers' seams; the belt's band has no inside wall and the strap's end
hangs crumpled under it (its rims and its weights are seen to: PROBLEMS W96); the legs'
meshes (133-triangle tubes, dark now); at one beat of the gallop the saddle's back shows under the robe's back hem from behind.

Sixth round (late; PROBLEMS W96 "2 Dec, late"): the legs made new (trousers and spiral wraps, `wanderer_legs.py`); the belt's
inside wall, the strap's end laid on the band, the hanging gear off the thighs (`wanderer_belt.py` v3); the lining's slivers at
the gathers (the coat's last lining strip, under the band) removed; the nape: the mantle's back collar off the skull
(`wanderer_collar.py`) and the hood's hem re-seated on it; in the saddle the croup handed to the cloth each frame and the riding
cut kept outside the cantle. Owed: the in-game stills of all of it (the combined capture pass). Left: the fingers' seams; the
mantle's own facets and dagged hem.

