# Signature landmarks (scale 1) for the spread Realm

Luke, 24 Nov: "add things like a mountain with waterfall, make the game actually triple a". Read basis.md first (the research:
three landmark scales, layered reveal, night-readable signals, a reason to go; colourful and meaningful). Every model is authored in
Blender (tools/blender/*.py, baked maps, near and far meshes, a turnaround reviewed at full size before integration:
asset-design-bar). Heavy runs only through tools/blender/run_guarded.sh, CPU bakes, one Blender at a time.

Coordinates are in the SPREAD Realm (BOUNDS x -555..555, z -241.5..580.5). Check each spot against RealmLayout's regions, slots and
paths, and WorldLanes sites, before building; move it a few metres if it collides, and say so.

## 1. The Falling Mountain (north-west) and the birth of the Sorrow

- A peak rising out of the Crowns' west end, about (-330, -200), its summit 70 to 90 m over the valley: a strong triangle
  silhouette seen from Weirford, the Sorrow's banks, the Empty Plinth and the road (a scale-1 anchor for the whole west).
- The Sorrow river is born from it: a waterfall leaves a high cleft (~45 m up), falls in two stages (a ledge halfway, spray
  blowing off it) into a plunge pool at its foot, and the pool feeds the river's head (RealmLayout.RIVER's first point, now about
  (-318, -100); extend the river's first points up to the pool so the water reads as one system).
- The fall at night: moonlit white water (a scrolling flow shader with foam, not a flat card), spray mist at the foot catching the
  moon, wet dark rock with glints, a cool blue-white glow, the sound of it heard from 150 m (audio by distance and occlusion).
- A reason to go: a climb up a ledge path behind the fall to a lookout cave (a shrine and a chest; the view over the west), the
  pool's edge with a hermit's camp (a fire, a story), and the cave behind the curtain of water.
- Layered reveal: from the road you see the peak and a white thread; nearer, the ridge hides the foot; round the last bend the
  whole fall and the pool open up.

## 2. The Drowned Tower (Stillwater)

- A leaning stone tower on a rocky island in Stillwater's lake (the lake is 1.5x now), its top floor lit by one window at night (a
  lamp no one should be tending): a scale-1 point of light over black water, seen from the Spire, Saltmarket and the east road.
- Reached by a broken causeway of stepping stones or a moored punt; inside, a spiral stair to the lit room (a find and a story),
  reflections of the window on the water.

## 3. The Moonbridge (the Southern Downs)

- A natural rock arch 25 to 35 m high on the downs' crest, about (0, 470), carved by wind, moonlight through it at night onto a
  ring of standing stones under it: the south's anchor, seen from the Waiting Field, the Oak and the Well.
- The way up the arch's back is a walk along its crest (a vista and a find at the top); under it, the stone ring holds a rite.

## For every landmark

- Silhouette first (readable at 400 m in the dark against the sky), colour identity of its region (basis.md), far mesh and
  LODs, collision where it can be walked, sightlines kept clear (cut or thin flora on the lines from the places named above).
- Night signals: its own light, motion or particles (water, a window, a moonbeam) visible from afar (LightSignatures rows,
  NightRegistry kinds), ambience placed at it.
- A row in RealmLayout's REGIONS (or SLOTS) so the map, the compass and the flora know it; a codex and lore line.
- Perf: within the scene's budgets (draws, triangles, one shadowed light at most), measured once at the end.
