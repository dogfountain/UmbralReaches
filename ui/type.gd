extends RefCounted
## One type system for every screen (r30): Cinzel for titles and names only, one serif for all body
## text (dialogue lines, choices, subtitles, codex pages, the growth book). Body text used to be a
## per-screen SystemFont in three places and the Godot default sans in the dialogue box.
## Load by path (no class_name): const UIType := preload("res://ui/type.gd")

const TITLE_PATH := "res://ui/fonts/Cinzel.ttf"
## The body serif: EB Garamond, bundled (OFL, ui/fonts/OFL_EBGaramond.txt). (30 Nov: the note asked for it to be bundled, and it is;
## the platform-font fallback that stood in for it is gone.)
const BODY_PATH := "res://ui/fonts/body_serif.ttf"

static var _title: Font
static var _body: Font


static func title() -> Font:
	if _title == null and ResourceLoader.exists(TITLE_PATH):
		_title = load(TITLE_PATH)
	return _title


static func body() -> Font:
	if _body == null:
		_body = load(BODY_PATH)
	return _body
