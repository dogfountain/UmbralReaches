extends Node
## Every scene in CineLib (the five rises and the story's scenes, 30 Nov: the story audit's 7.2 and the camera audit's CAM-27)
## builds from its table with stand-in anchors, and keeps the toolkit's promises:
##   - 4 to 16 s of shots, skippable, the wanderer locked, the HUD hidden, letterboxed, the music ducked;
##   - once per save (`cine_<id>`; the two endings are the story's own flags);
##   - every point names an anchor the scene can find (its own table, the caller's context, or the wanderer);
##   - Aurel's name is not on screen before a great one has fallen or the third edict is read (ST-7), and is after;
##   - a scene whose line was already said is wordless (ctx "lines" false).
##   HOME=<scratch> godot --headless --path . res://zz/cine_lib_test.tscn
const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
const StoryScenes := preload("res://core/cine/cine_lib_story.gd")
const NO_FLAG := ["ending_sky", "ending_door"]
var bad := 0


func _ready() -> void:
	var stand := Node3D.new()
	add_child(stand)
	var ctx := {}
	for k: String in ["fire", "boss", "npc", "ward", "arena"]:
		var n := Node3D.new()
		n.name = k
		stand.add_child(n)
		n.position = Vector3(3.0, 0.0, -4.0)
		ctx[k] = n
	ctx["at"] = Vector3(5.0, 0.0, 5.0)
	ctx["boss_at"] = Vector3(2.0, 0.0, -6.0)
	ctx["boss_h"] = 4.0
	var slain := Travel.bosses_slain.duplicate()
	var persist := CodexStore.persist
	var read := CodexStore.read.duplicate()
	CodexStore.persist = false
	CodexStore.read = {}
	Travel.bosses_slain.clear()
	for id: String in CineLib.ids():
		_scene(id, ctx)
	_reveal(ctx)
	var quiet := ctx.duplicate()
	quiet["lines"] = false
	var ff := CineLib.scene("first_fire", quiet)
	_ok(ff.subs.is_empty() and not _has_cue(ff, "aurel"), "first_fire with its line already said is wordless")
	Travel.bosses_slain = slain
	CodexStore.read = read
	CodexStore.persist = persist
	print("CINELIB done bad=%d (%d scenes)" % [bad, CineLib.ids().size()])
	get_tree().quit(1 if bad > 0 else 0)


func _ok(c: bool, what: String) -> void:
	if not c:
		print("FAIL " + what)
		bad += 1


func _has_cue(sc: CineScene, kind: String) -> bool:
	for c: Dictionary in sc.cues:
		if String(c.get("do", "")) == kind:
			return true
	return false


func _scene(id: String, ctx: Dictionary) -> void:
	var sc := CineLib.scene(id, ctx)
	_ok(sc != null and not sc.shots.is_empty(), "%s builds" % id)
	if sc == null or sc.shots.is_empty():
		return
	var l := sc.length()
	_ok(l >= 4.0 and l <= 16.0, "%s: %.1f s of shots" % [id, l])
	_ok(sc.skippable and sc.lock_player and sc.hide_hud and sc.bars > 0.05, "%s: skippable, locked, no HUD, letterboxed" % id)
	_ok(sc.duck != Vector2.ZERO, "%s: the music steps back" % id)
	_ok(sc.flag == "cine_" + id or NO_FLAG.has(id), "%s: once per save (flag '%s')" % [id, sc.flag])
	var known := {"player": true}
	for k: Variant in sc.anchors:
		known[String(k)] = true
	for k: Variant in ctx:
		if ctx[k] is Node3D:
			known[String(k)] = true
	for s: Dictionary in sc.shots:
		for key: String in ["pos", "pos_to", "look", "look_to", "focus", "focus_to"]:
			if s.has(key):
				_spec(id, key, s[key], known)
		for p: Variant in s.get("path", []):
			_spec(id, "path", p, known)
	print("ok   %s  %.1f s, %d shots, %d subtitles" % [id, l, sc.shots.size(), sc.subs.size()])


func _spec(id: String, key: String, spec: Variant, known: Dictionary) -> void:
	if not spec is Dictionary:
		_ok(false, "%s: %s is not a point spec" % [id, key])
		return
	var a := String((spec as Dictionary).get("a", ""))
	var f := String((spec as Dictionary).get("f", ""))
	_ok(a == "" or known.has(a), "%s: %s names anchor '%s'" % [id, key, a])
	_ok(f == "" or known.has(f), "%s: %s faces anchor '%s'" % [id, key, f])


## ST-7: the voice from the sky is unnamed until a great one has fallen or the third edict has been read.
func _reveal(ctx: Dictionary) -> void:
	var who := _who(CineLib.scene("first_fire", ctx))
	_ok(who != "" and who != "Aurel", "before any fall the voice is unnamed ('%s')" % who)
	CodexStore.read["rim_edict_3"] = 1
	_ok(_who(CineLib.scene("aurel_summit", ctx)) == "Aurel", "the third edict read: he is Aurel")
	CodexStore.read.erase("rim_edict_3")
	Travel.bosses_slain["thornwarden"] = true
	_ok(_who(CineLib.scene("fall_thornwarden", ctx)) == "Aurel", "a great one fallen: he is Aurel")
	Travel.bosses_slain.clear()


func _who(sc: CineScene) -> String:
	for s: Dictionary in sc.subs:
		if String(s.get("who", "")) != "":
			return String(s.who)
	return ""
