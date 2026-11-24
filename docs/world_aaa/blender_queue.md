# Blender queue (heavy slots, at most two at once)

Every model in Blender with a reviewed turnaround (asset-design-bar). In order:

1. Animation clips: the wanderer bound to UmbralHumanoid and his clip set; the horse's clip set (docs/world_aaa/animation_plan.md).
2. Signature landmarks: the Falling Mountain and its falls, the Drowned Tower, the Moonbridge (docs/world_aaa/landmarks.md; the
   landmark agent's mesh list).
3. Bosses (anchoress, ascended_warden, bone_abbot, speaking_crown, thornwarden) and creatures (crawler, leaper, burrower, mite).
4. Villagers to the AAA standard (the shared skeleton and kit).
5. Props and buildings that still read as boxes.
6. The waymarks' missing props (docs/world_aaa/waymarks.md): a fallen tree across a stream with a log bridge, a fox den, a
   spring with a cup, a gibbet, crimson / saffron / indigo cloth and ribbon variants, shrine candle clusters and offering bowls, a
   small hut ruin, a pack and bedroll, chalk trail marks.
7. Skills: Blender-simulated smoke and fire flipbooks for the realistic VFX kit (docs/skills_aaa/kit.md).
8. The interiors' missing props (docs/world_aaa/interiors.md, "Props to make"): straw bed, cradle, hearth pot and hanging cauldron,
   crock and jar sets, herb bundles, round and long rugs, candlesticks, a child's toy, a letter, bookshelf, loom, spinning wheel,
   chest, stool, bucket, cupboard, sarcophagus, urn, censer, altar cloth, cobweb. Each file name is already listed in
   core/world/interiors/room_props.gd: drop the glb into art/models/props and the rooms pick it up.
