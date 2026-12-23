extends RefCounted
## Text Scale for the menus (30 Nov, UI audit UI-5: the slider reached the HUD's running text and the footers only; the
## Journal, Tasks, Gear, Kindling, the Count and Settings stayed one size whatever it said). A menu's root is drawn larger as
## a whole (Control.scale) and laid out in the room that leaves (its size is the screen divided by the zoom), so its words
## grow with their boxes and nothing overlaps; the zoom stops where the menu would have fewer than 810 canvas rows to stand in
## (the tallest panel's need, Settings.FIT_ROWS). At 100 % (the default) nothing changes. A menu calls fit(root) when it opens
## (and on a resize); its root must be a plain full-screen Control (no container parent).
## Load by path (no class_name): const MenuZoom := preload("res://ui/menu_zoom.gd")


## The zoom for a canvas this many rows tall.
static func zoom(rows: float) -> float:
	var t := clampf(Settings.text_scale, 0.85, 1.5)
	return clampf(t, 0.85, maxf(1.0, rows / Settings.FIT_ROWS))


## Lay `root` over the whole canvas at the player's zoom.
static func fit(root: Control) -> void:
	if root == null or not root.is_inside_tree():
		return
	var vs := root.get_viewport().get_visible_rect().size
	var z := zoom(vs.y)
	if is_equal_approx(z, 1.0):
		if root.has_meta(&"menu_zoom"):          # back from another size: laid over the screen by its anchors again, so it follows a new window
			root.remove_meta(&"menu_zoom")
			root.scale = Vector2.ONE
			root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return                                   # (the default: the root keeps its full-rect anchors untouched)
	root.set_meta(&"menu_zoom", true)
	root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.scale = Vector2(z, z)
	root.position = Vector2.ZERO
	root.size = vs / z


## Every full-screen root of a menu layer (a CanvasLayer's direct Control children laid over the whole canvas): the character
## screen zooms the page it hosts with this, whoever built the page.
static func fit_layer(layer: Node) -> void:
	if layer == null:
		return
	for c in layer.get_children():
		var ctl := c as Control
		if ctl == null:
			continue
		if ctl.has_meta(&"menu_zoom") or (is_equal_approx(ctl.anchor_left, 0.0) and is_equal_approx(ctl.anchor_top, 0.0) \
				and is_equal_approx(ctl.anchor_right, 1.0) and is_equal_approx(ctl.anchor_bottom, 1.0)):
			fit(ctl)
