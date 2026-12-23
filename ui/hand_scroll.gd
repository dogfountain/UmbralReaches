extends Node
## Scrolls a list of words no cursor lands on by hand: the right stick, Page Up and Page Down. (A menu follows its focus down
## its buttons; the plain lines under them, or beside them, were the mouse wheel's alone.) It reads them only while the list is
## on screen. Load by path (no class_name):
##   const HandScroll := preload("res://ui/hand_scroll.gd")
##   HandScroll.attach(scroll)

const SPEED := 520.0                     ## px a second at a full stick or a held key

var _scroll: ScrollContainer
var _part := 0.0                         ## what a frame's step leaves under a whole pixel


static func attach(scroll: ScrollContainer) -> void:
	var h := (load("res://ui/hand_scroll.gd") as GDScript).new() as Node
	h.name = "HandScroll"
	scroll.add_child(h)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS       # the menus pause the world
	_scroll = get_parent() as ScrollContainer
	_scroll.visibility_changed.connect(_wake)
	_wake()


func _wake() -> void:
	set_process(_scroll.is_visible_in_tree())


func _process(delta: float) -> void:
	var hand := Input.get_axis("look_up", "look_down")
	hand += float(Input.is_physical_key_pressed(KEY_PAGEDOWN)) - float(Input.is_physical_key_pressed(KEY_PAGEUP))
	if absf(hand) < 0.2:
		_part = 0.0
		return
	_part += clampf(hand, -1.0, 1.0) * SPEED * delta
	var whole := int(_part)
	_part -= float(whole)
	_scroll.scroll_vertical += whole
