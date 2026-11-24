#!/bin/zsh
# The whole flora, stage by stage, one Blender process at a time (each through the memory guard: stage.sh -> run_guarded.sh).
#   tools/blender/flora/run_all.sh [textures] [trees] [ground] [review]
# textures: the bark sets and both card atlases; trees: every tree (build + impostor cell) and the impostor atlas; ground: every
# ground-cover kind; review: night turntables and close-ups of every species and ground set (FLORA_REVIEW = where they go).
cd "$(dirname "$0")/../../.."
S=tools/blender/flora/stage.sh
want() { [ $# -eq 0 ] && return 0; }
parts=("$@")
[ ${#parts} -eq 0 ] && parts=(textures trees ground review)
TREES=(oak_0 oak_1 oak_2 oak_3 birch_0 birch_1 birch_2 pine_0 pine_1 pine_2 pine_3 willow_0 willow_1 willow_2 snag_0 snag_1 snag_2 snag_3
	sapling_0 sapling_1 sapling_2 fruit_0 fruit_1 fruit_2 cypress_0 cypress_1 yew_0 yew_1 windtree_0 windtree_1)
GROUND=(grass tallgrass heather fern reeds cattail shrub bramble gorse deadbush)
for p in $parts; do
	case $p in
	textures)
		for k in oak pine birch willow dead charred yew cypress; do $S flora_bark.py --kind $k; done
		$S flora_cards.py --atlas leaf --cell 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15
		$S flora_cards.py --atlas leaf --stage assemble
		$S flora_cards.py --atlas ground --cell 0,1,2,3,4,5,6,7
		$S flora_cards.py --atlas ground --stage assemble ;;
	trees)
		for t in $TREES; do $S flora_tree.py --id $t --stage build; $S flora_tree.py --id $t --stage imp; done
		$S flora_tree.py --stage imp_assemble ;;
	ground)
		for k in $GROUND; do $S flora_ground.py --kind $k; done
		python3 tools/blender/flora/import_flags.py ;;
	review)
		for t in oak_0 oak_3 birch_1 pine_0 willow_0 willow_1 willow_2 snag_0 snag_2 snag_3 sapling_0 fruit_0 fruit_2 cypress_0 yew_0 windtree_0; do
			$S flora_tree.py --id $t --stage review; done
		for k in $GROUND; do $S flora_ground.py --kind $k --stage review; done ;;
	esac
done
echo FLORA_ALL_DONE
