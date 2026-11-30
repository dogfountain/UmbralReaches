class_name OssPool
extends Lava
## The Ossuary's still pool: where the chasm had lava, the pit has dark water. A fall from the bridge or a
## tier is not a death: the pool gives you back at the last ground you stood on, as the starwater does in
## the Rift (a Wound, the toast, a rift-in at the spot). No pull of its own, no burn.
## Its face (the black still water the Ossuary lays: ossuary.gd _pool) is shaped here: face_rects(), face_mesh(), footprint().

const OssHall := preload("res://world/areas/ossuary/oss_hall.gd")
const GROW := 7.0                ## the face reaches this far past the pit's foot (the Realm's sheet reached 4 m past the rim and a cell more: polish, 20 Nov)
const FACE_UP := 0.04            ## the face stands this far over OssFrame.POOL_Y


func _on_body_entered(body: Node3D) -> void:
	var p := body as Player
	if p != null:
		p.lava_burn(LAVA_GLOOM * 0.5, true)



## The pool's whole footprint (local xz): the pit's rectangle grown GROW. The Realm's water is taken out under all of it.
static func footprint() -> Rect2:
	var x0: float = OssFrame.PIT_X0 - GROW
	var z0: float = OssFrame.PIT_Z0 - GROW
	return Rect2(x0, z0, OssFrame.PIT_X1_HALL + GROW - x0, OssFrame.PIT_Z1 + GROW - z0)


## The pool's face as local xz rects: the footprint with the Counting Stair's shaft (its walls included, OssHall's own
## constants, so the cut follows the shaft if it moves) left out. West of the shaft's outer west wall the whole length; east
## of it, the strips north and south of the shaft. The shaft's west wall (x 29.2..29.8) stands from the hall's floor to the
## roof, so the water meets stone along the cut.
static func face_rects() -> Array[Rect2]:
	var f: Rect2 = footprint()
	var sx: float = OssHall.SX0 - OssHall.SHAFT_T            # the shaft's outer west face (29.2)
	var szn: float = OssHall.ZN_OUT - OssHall.SHAFT_T        # its outer north face (-97.2)
	var szs: float = OssHall.ZS_OUT + OssHall.SHAFT_T        # its outer south face (-82.2)
	var out: Array[Rect2] = [Rect2(f.position.x, f.position.y, sx - f.position.x, f.size.y)]
	if f.end.x > sx:
		if szn > f.position.y:
			out.append(Rect2(sx, f.position.y, f.end.x - sx, szn - f.position.y))
		if f.end.y > szs:
			out.append(Rect2(sx, szs, f.end.x - sx, f.end.y - szs))
	return out


## The face: one flat sheet at the pool's level over face_rects() (one draw; faces up, wound as the Realm's water sheet is,
## realm_land.gd _pool_data).
static func face_mesh() -> ArrayMesh:
	var y: float = OssFrame.POOL_Y + FACE_UP
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for r in face_rects():
		var b := verts.size()
		verts.append_array(PackedVector3Array([Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y),
			Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y)]))
		idx.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2]))
	var nrms := PackedVector3Array()
	nrms.resize(verts.size())
	nrms.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = nrms
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
