extends Mesh
## A mesh's surfaces read once and kept on the CPU, for SurfaceTool.append_from (W42). With the renderer on its own thread
## an ArrayMesh's arrays live there: append_from of the ArrayMesh itself read them back on every call, a sync each (4,203 in
## one load: the dungeon kits lay one module hundreds of times). Load by path (no class_name):
##   const CpuMesh := preload("res://core/util/cpu_mesh.gd")
##   st.append_from(CpuMesh.of(mesh), 0, xf)
## Only what append_from asks for (the arrays and the primitive); it is never drawn.

## instance id of the source mesh -> its CpuMesh (no reference to it: arrays only, no RIDs). Realm.release_caches clears it.
static var _cache := {}
const SELF := "res://core/util/cpu_mesh.gd"

var arrays: Array = []
var prims: Array = []


static func of(m: Mesh) -> Mesh:
	var e: Variant = _cache.get(m.get_instance_id())
	# (an id is reused once its mesh is freed: a built-once mesh (a wayside barrow's mound, a rag) took a freed mesh's arrays and
	# drew as that, or as nothing. The entry holds a weak ref to its source and is rebuilt when that is not this mesh.)
	if e == null or (e[0] as WeakRef).get_ref() != m:
		var c: Variant = (load(SELF) as GDScript).new()
		for sf in m.get_surface_count():
			c.arrays.append(m.surface_get_arrays(sf))
			c.prims.append(m.surface_get_primitive_type(sf))
		e = [weakref(m), c]
		_cache[m.get_instance_id()] = e
	return e[1]


func _get_surface_count() -> int:
	return arrays.size()


func _surface_get_arrays(i: int) -> Array:
	return arrays[i]


func _surface_get_primitive_type(i: int) -> int:
	return prims[i]
