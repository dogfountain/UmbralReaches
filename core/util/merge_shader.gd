extends RefCounted
## What the merges read of a shader (core/util/mesh_merge.gd, multimesh_merge.gd): its code flattened to what the compiler keeps, the
## words that make a material unsafe to merge, and why a material was refused (the `--merge-why` report).
## Load by path (no class_name): const MergeShader := preload("res://core/util/merge_shader.gd")

const BAD_WORDS := ["MODEL_MATRIX", "NODE_POSITION", "INSTANCE", "instance uniform", "ALPHA", "MODELVIEW", "MODEL_NORMAL",
	"OBJECT", "#include", "skip_vertex_transform", "world_vertex_coords"]


static var _flat_cache := {}


## A shader as the compiler sees it for the purposes of the checks here: comments gone, `#include`s (ShaderInclude resources) expanded
## once each, `#ifdef` / `#ifndef` / `#else` blocks resolved against the `#define`s (the weather's master shaders are generated per
## state: COVER_SCISSOR, COVER_TRI_WORLD), spaces dropped. An include that cannot be loaded stays as "#include" (not safe). The
## shaders with includes (the weather cover on every prop: 3,500+ meshes, 24 Nov) were refused wholesale before, for the text of their
## unused branches and includes.
static func flat(sh: Shader) -> String:
	if _flat_cache.has(sh):
		return _flat_cache[sh]
	var out := PackedStringArray()
	_flatten(sh.code, {}, {}, out)
	var flat := "\n".join(out).replace(" ", "").replace("\t", "").replace("\r", "")
	_flat_cache[sh] = flat
	return flat


static var _block_comment: RegEx


static func _flatten(code: String, defs: Dictionary, seen: Dictionary, out: PackedStringArray) -> void:
	if _block_comment == null:
		_block_comment = RegEx.create_from_string("/\\*[\\s\\S]*?\\*/")
	code = _block_comment.sub(code, " ", true)
	var stack: Array = []                         # [parent active, this branch's condition, known]
	var active := true
	for raw: String in code.split("\n"):
		var ci := raw.find("//")
		var q1 := raw.find("\"")
		if ci > q1 and q1 >= 0:                            # a "//" inside a quoted path ("res://...") is not a comment
			var q2 := raw.find("\"", q1 + 1)
			ci = raw.find("//", q2 + 1) if q2 >= 0 else -1
		var t := (raw.substr(0, ci) if ci >= 0 else raw).replace("\t", " ").strip_edges()
		if t.begins_with("#"):
			var parts := t.split(" ", false)
			var d: String = parts[0]
			var nm: String = parts[1] if parts.size() > 1 else ""
			if d == "#ifdef" or d == "#ifndef":
				var cond: bool = defs.has(nm) == (d == "#ifdef")
				stack.append([active, cond, true])
				active = active and cond
			elif d == "#if":
				stack.append([active, true, false])      # (not evaluated: every branch counts)
			elif d == "#elif" and not stack.is_empty():
				# (30 Nov: an #elif pushed a second entry that its #endif never popped: realm_ground's tier chain left one
				# behind for every later #else in the file to read. It continues its #if's entry, unevaluated.)
				var top_e: Array = stack.back()
				top_e[2] = false
				active = bool(top_e[0])
			elif d == "#else" and not stack.is_empty():
				var top: Array = stack.back()
				active = bool(top[0]) and (not bool(top[1]) or not bool(top[2]))
			elif d == "#endif" and not stack.is_empty():
				active = bool((stack.pop_back() as Array)[0])
			elif active and d == "#define":
				defs[nm] = true
			elif active and d == "#include":
				var path := t.substr(t.find("\"") + 1)
				path = path.substr(0, path.find("\""))
				if seen.has(path):
					continue
				seen[path] = true
				var inc: Variant = load(path) if ResourceLoader.exists(path) else null
				if inc is ShaderInclude:
					_flatten((inc as ShaderInclude).code, defs, seen, out)
				else:
					out.append("#include")
			continue
		if active:
			out.append(t)


## A shader's code without the world-space transforms of the vertex and normal (MODEL_MATRIX * vec4(VERTEX, 1.0),
## MODEL_MATRIX * vec4(NORMAL, 0.0)): a merged mesh gives the same world values (its pieces are uniformly
## scaled: uses_model_normal() pieces are checked for that).
static func strip_world(code: String) -> String:
	var c := code.replace(" ", "")
	c = c.replace("MODEL_MATRIX*vec4(VERTEX,1.0)", "W").replace("MODEL_MATRIX*vec4(NORMAL,0.0)", "W").replace("mat3(MODEL_MATRIX)*NORMAL", "W")
	if c.contains("ALPHA_SCISSOR_THRESHOLD"):
		c = c.replace("ALPHA_SCISSOR_THRESHOLD", "").replace("ALPHA=a.a;", "")   # (an alpha scissor draws opaque: what the standard materials allow)
	return c.replace("instanceuniform", "instance uniform")


static func why(m: Material) -> String:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR: return "std transparency %d" % b.transparency
		if b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED: return "std billboard"
		if b.grow: return "std grow"
		if b.proximity_fade_enabled: return "std proximity"
		if (b.uv1_triplanar and not b.uv1_world_triplanar) or (b.uv2_triplanar and not b.uv2_world_triplanar): return "std triplanar"
		if b.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED: return "std distance fade %d" % b.distance_fade_mode
		if b.next_pass != null: return "std next_pass"
		return "std ?"
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null: return "shader null"
		if (m as ShaderMaterial).next_pass != null: return "shader next_pass"
		var code := strip_world(flat(sh))
		for word in BAD_WORDS:
			if code.contains(word):
				return "shader %s: %s" % [String(sh.resource_path).get_file(), word]
		return "shader ?"
	return m.get_class()
