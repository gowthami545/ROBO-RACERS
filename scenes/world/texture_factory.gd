extends RefCounted
class_name TextureFactory
## Generates crisp procedural PBR ImageTextures (asphalt, curbs, city windows, garage tiles).


static func create_asphalt_textures() -> Dictionary:
	var sz := 256
	var albedo_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rough_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 104729

	for y in range(sz):
		var u := float(y) / float(sz)
		for x in range(sz):
			var v := float(x) / float(sz)
			# Subtle tire-track wear along left/right lanes
			var track_wear := exp(-pow((v - 0.30) * 6.5, 2.0)) + exp(-pow((v - 0.70) * 6.5, 2.0))
			var grain := rng.randf_range(-0.025, 0.025)
			var puddle := sin(u * TAU * 2.0 + v * TAU) * cos(v * TAU * 3.0 - u * TAU)
			var base_val := clampf(0.11 - track_wear * 0.028 + grain, 0.04, 0.20)
			albedo_img.set_pixel(x, y, Color(base_val * 0.92, base_val * 0.96, base_val * 1.08, 1.0))

			# Roughness: wet patches reflect neon smoothly (0.22), dry grain rougher (0.68)
			var r_val := clampf(0.62 - track_wear * 0.14 - maxf(0.0, puddle) * 0.32 + grain * 2.0, 0.18, 0.78)
			rough_img.set_pixel(x, y, Color(r_val, r_val, r_val, 1.0))

	albedo_img.generate_mipmaps()
	rough_img.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo_img),
		"roughness": ImageTexture.create_from_image(rough_img),
	}


static func create_curb_texture(col_a: Color, col_b: Color) -> ImageTexture:
	var w := 64
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var stripe := ((y / 32) % 2) == 0
		var col := col_a if stripe else col_b
		for x in range(w):
			var edge_shade := 0.85 if (x < 6 or x > w - 7) else 1.0
			img.set_pixel(x, y, Color(col.r * edge_shade, col.g * edge_shade, col.b * edge_shade, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func create_building_textures(seed_val: int, accent: Color) -> Dictionary:
	var w := 128
	var h := 256
	var albedo_img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var emit_img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var wall_col := Color(0.08, 0.10, 0.15)
	var mullion_col := Color(0.04, 0.05, 0.08)

	albedo_img.fill(wall_col)
	emit_img.fill(Color(0.0, 0.0, 0.0, 1.0))

	var cols := 8
	var rows := 24
	var cell_w := w / cols
	var cell_h := h / rows

	for r in range(rows):
		var floor_lit_chance := rng.randf_range(0.25, 0.72)
		for c in range(cols):
			var lit := rng.randf() < floor_lit_chance
			var win_col := Color(0.10, 0.14, 0.22)
			var e_col := Color.BLACK
			if lit:
				var tone := rng.randf()
				if tone < 0.55:
					e_col = Color(0.85, 0.92, 1.0) * rng.randf_range(0.45, 0.95)
				elif tone < 0.82:
					e_col = Color(1.0, 0.84, 0.55) * rng.randf_range(0.45, 0.90)
				else:
					e_col = accent * rng.randf_range(0.55, 1.0)
				win_col = e_col * 0.45

			var x0 := c * cell_w + 2
			var x1 := (c + 1) * cell_w - 2
			var y0 := r * cell_h + 2
			var y1 := (r + 1) * cell_h - 3
			for py in range(y0, mini(y1, h)):
				for px in range(x0, mini(x1, w)):
					albedo_img.set_pixel(px, py, win_col)
					emit_img.set_pixel(px, py, e_col)

			# Structural dark vertical beams
			for py in range(r * cell_h, mini((r + 1) * cell_h, h)):
				albedo_img.set_pixel(c * cell_w, py, mullion_col)

	albedo_img.generate_mipmaps()
	emit_img.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo_img),
		"emission": ImageTexture.create_from_image(emit_img),
	}


static func create_hangar_floor_textures() -> Dictionary:
	var sz := 256
	var albedo_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rough_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777

	for y in range(sz):
		for x in range(sz):
			var seam := (x % 64 < 2) or (y % 64 < 2)
			var n := rng.randf_range(-0.015, 0.015)
			var base := 0.06 if seam else (0.14 + n)
			albedo_img.set_pixel(x, y, Color(base * 0.95, base, base * 1.1, 1.0))
			var r := 0.72 if seam else (0.28 + n * 2.0)
			rough_img.set_pixel(x, y, Color(r, r, r, 1.0))

	albedo_img.generate_mipmaps()
	rough_img.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo_img),
		"roughness": ImageTexture.create_from_image(rough_img),
	}
