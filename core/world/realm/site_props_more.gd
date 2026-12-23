extends RefCounted
## More variants for the clutter families (the deeper-models pass): site_props.gd's crate, barrel, bench, cart, sack and
## firewood each had one or two modelled variants, so every yard drew the same few shapes in a row. Each family gets two or
## three more: stacks, pairs, a lying barrel, a pot on the bench, a loaded cart, a sack pile, a chopping block, a wood stack.
## (30 Nov, the model check's code-built list, item 3: these were OssKit boxes, and beside the modelled crate and barrel at every
## fire the box ones showed. Now each is composed from the modelled props themselves, art/models/props/*.glb, merged into one mesh
## per material, so a stack of crates is three of the same crate.) Drawn like the modelled ones (one MultiMesh per variant and
## material, chosen by instance index). Foot at y = 0, middle at the origin in xz, like the rest.
## Load by path: preload("res://core/world/realm/site_props_more.gd").

const KINDS := ["crate", "barrel", "bench", "cart", "sack", "firewood"]
const SITE_PROPS := "res://core/world/realm/site_props.gd"      # (loaded, not preloaded: it preloads this file)

## kind -> variants -> [file, position, yaw, scale (a float, or a Vector3 for a log stood on end), tilt about x]
const RECIPES := {
	"crate": [
		[["crate", Vector3(-0.22, 0.0, 0.0), 0.1, 1.0], ["crate", Vector3(0.5, 0.0, 0.1), -0.3, 0.85], ["crate", Vector3(-0.1, 0.67, 0.0), 0.5, 0.9]],
		[["crate", Vector3.ZERO, 0.0, 1.0], ["sack", Vector3(0.02, 0.62, 0.0), 0.6, 0.85]],
		[["crate", Vector3(-0.36, 0.0, 0.0), 0.2, 1.0], ["crate_broken", Vector3(0.4, 0.0, 0.1), 0.9, 0.95]],
	],
	"barrel": [
		[["barrel", Vector3(-0.36, 0.0, 0.0), 0.0, 1.0], ["barrel", Vector3(0.36, 0.0, 0.12), 0.3, 0.92]],
		[["barrel_tipped", Vector3.ZERO, 0.0, 1.0]],
		[["barrel", Vector3(-0.15, 0.0, 0.0), 0.0, 1.0], ["prop_bucket", Vector3(0.4, 0.0, 0.2), 0.7, 1.0]],
	],
	"bench": [
		[["bench", Vector3.ZERO, 0.0, 1.0], ["prop_pot_hearth", Vector3(0.35, 0.47, 0.0), 0.4, 0.5], ["prop_crock_set", Vector3(-0.4, 0.47, 0.0), 0.2, 0.55]],
		[["prop_stool", Vector3.ZERO, 0.3, 1.0]],
	],
	"cart": [
		[["handcart", Vector3.ZERO, 0.0, 1.0], ["crate", Vector3(-0.35, 0.58, 0.12), 0.15, 0.7], ["crate", Vector3(0.22, 0.58, -0.14), -0.25, 0.62],
			["sack", Vector3(0.25, 0.58, 0.28), 1.2, 0.8]],
	],
	"sack": [
		[["sack", Vector3(-0.25, 0.0, 0.0), 0.3, 1.0], ["sack_open", Vector3(0.28, 0.0, 0.05), -0.4, 1.0], ["sack", Vector3(0.0, 0.38, 0.02), 1.4, 0.9, 1.4]],
	],
	"firewood": [
		[["site_log_a", Vector3(0.0, 0.22, 0.0), 0.0, Vector3(1.0, 1.0, 0.36), PI * 0.5], ["site_log_b", Vector3(0.45, 0.0, 0.25), 1.1, 0.35],
			["site_log_b", Vector3(0.35, 0.0, -0.3), 0.4, 0.3]],
		[["sig_wood_stack", Vector3.ZERO, 0.0, 0.6]],
	],
}

static var _cache := {}


## Extra variants of `key` as [[{mesh, mat}]]: each variant is a list of parts (one per material).
static func extra(key: String) -> Array:
	if _cache.has(key):
		return _cache[key]
	var sp: Variant = load(SITE_PROPS)                 # (untyped: its static parts() is called through the loaded script)
	var out: Array = []
	for v: Array in RECIPES.get(key, []):
		out.append(_compose(sp, v))
	_cache[key] = out
	return out


## One variant: each piece's modelled parts (SiteProps.parts: the props' own sets, timber lifted for the night) placed by its
## transform, merged into one mesh per material.
static func _compose(sp: Variant, pieces: Array) -> Array:
	var tools := {}
	var mats := {}
	for pc: Array in pieces:
		var sc: Variant = pc[3]
		var s3: Vector3 = sc if sc is Vector3 else Vector3.ONE * float(sc)
		var b := Basis(Vector3.UP, float(pc[2]))
		if pc.size() > 4:
			b = b * Basis(Vector3.RIGHT, float(pc[4]))
		var xf := Transform3D(b * Basis.from_scale(s3), pc[1])
		for pd: Dictionary in sp.parts(String(pc[0])):
			var m: Material = pd.mat
			var id := m.get_instance_id() if m != null else 0
			if not tools.has(id):
				tools[id] = SurfaceTool.new()
				mats[id] = m
			var mesh: Mesh = pd.mesh
			for si in mesh.get_surface_count():
				(tools[id] as SurfaceTool).append_from(mesh, si, xf)
	var out: Array = []
	for id: int in tools:
		out.append({"mesh": (tools[id] as SurfaceTool).commit(), "mat": mats[id]})
	return out
