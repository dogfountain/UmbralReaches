extends RefCounted
## A bust made for the dialogue box's square (ui/dialogue.gd): its own copies of the hair's, the brows' and the eyes' materials (the world's
## are shared), the hair's strands stronger (the soft picture melts to a helmet at that size), the eyes' tint nearer white (the
## picture's whites under a brown tint read half shut) and on render layer 2, which the box's eye-light shines on.

static var _strands := {}      ## hair picture path -> the same with its strands made stronger


static func make(bust: Node) -> void:
	for node in bust.find_children("G_*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var m := mi.material_override as StandardMaterial3D
		var eyes := String(mi.name).begins_with("G_Eyes")
		var fine := mi.name == &"G_Brows" or mi.name == &"G_Lashes"
		if m == null or mi.has_meta(&"portrait") or not (eyes or fine or String(mi.name).begins_with("G_Hair_")):
			continue
		m = m.duplicate()
		if fine:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA      # (thin strands cut at a hard threshold break into dots at this size)
			m.albedo_texture = _stronger(m.albedo_texture, true)
		elif eyes:
			m.albedo_color = m.albedo_color.lerp(Color(0.9, 0.88, 0.85), 0.55)
			mi.layers |= 2
		else:
			m.albedo_texture = _stronger(m.albedo_texture, false)
			m.albedo_color = m.albedo_color * 0.84
		mi.material_override = m
		mi.set_meta(&"portrait", true)


static func _stronger(tex: Texture2D, alpha: bool) -> Texture2D:
	if tex == null:
		return null
	var key := "%s|%s" % [tex.resource_path, alpha]
	if not _strands.has(key):
		var img := tex.get_image()
		if img == null or img.is_empty():                # (no renderer: the headless tests)
			return tex
		# the square is 246 px: these are read there three mip levels down, so the work is done on a smaller one of theirs (the
		# full pictures, a pixel at a time, stalled the first talk with every new head of hair)
		for i in (2 if alpha else 1):
			if img.has_mipmaps():
				img.shrink_x2()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()                              # (get_data() would carry the chain; it is made again below)
		if alpha:                                        # (the brows' and lashes' strands twice as dense)
			img.convert(Image.FORMAT_RGBA8)
			var d := img.get_data()
			for i in range(3, d.size(), 4):
				d[i] = mini(d[i] * 2, 255)
			img = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, d)
		else:
			img.adjust_bcs(0.8, 2.4, 1.0)
		if img.is_empty():
			return tex
		img.generate_mipmaps()
		_strands[key] = ImageTexture.create_from_image(img)
	return _strands[key]
