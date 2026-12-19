# Clean-room procedural 256x256 seamless 3D wall and door textures & UI swatch helpers
# (the user's pick A + D preset chip, 2026-12-18: mockups/3d_textures/option_a_popover_and_menu.png,
# mockups/3d_textures/option_d_gallery_sheet.png).
#
# Built once lazily in memory (zero external asset licences, 100% clean room):
#   Walls: auto (samples map floor, falling back to stone on white/monochrome maps),
#          stone, cavern, tavern, brick, marble, wood.
#   Doors: oak, iron, rustic, grate (alpha-scissor see-through portcullis), secret (flush stone).
extends RefCounted

const K := preload("res://ui/kit.gd")

const WALL_LIST := [
	["auto", "Auto", "Auto from map"],
	["stone", "Stone", "Cut Stone"],
	["cavern", "Cavern", "Cavern Rock"],
	["tavern", "Tavern", "Timber & Plaster"],
	["brick", "Brick", "Crypt Brick"],
	["marble", "Marble", "Keep Marble"],
	["wood", "Wood", "Wood Palisade"],
]

const DOOR_LIST := [
	["oak", "Oak", "Oak & Iron"],
	["iron", "Iron", "Iron Vault"],
	["rustic", "Rustic", "Rustic Wood"],
	["grate", "Grate", "Iron Portcullis"],
	["secret", "Secret", "Secret Stone"],
]

static var _built := false
static var _wall_imgs: Dictionary = {}
static var _wall_texs: Dictionary = {}
static var _door_imgs: Dictionary = {}
static var _door_texs: Dictionary = {}

# The app closing (main.gd _exit_tree): the art let go, so Godot doesn't list it as "leaked at exit".
static func clear() -> void:
	_wall_imgs.clear()
	_wall_texs.clear()
	_door_imgs.clear()
	_door_texs.clear()
	_built = false

static func wall_short(id: String) -> String:
	for item in WALL_LIST:
		if item[0] == id:
			return str(item[1])
	return "Auto"

static func wall_title(id: String) -> String:
	for item in WALL_LIST:
		if item[0] == id:
			return str(item[2])
	return "Auto from map"

static func door_short(id: String) -> String:
	for item in DOOR_LIST:
		if item[0] == id:
			return str(item[1])
	return "Oak"

static func door_title(id: String) -> String:
	for item in DOOR_LIST:
		if item[0] == id:
			return str(item[2])
	return "Oak & Iron"

static func ensure_built() -> void:
	if _built:
		return
	_built = true
	if _load_baked():
		return
	_make_wall_textures()
	_make_door_textures()

# The textures as _make_wall_textures and _make_door_textures make them, saved by
# tools/bake_textures_3d.gd (lossless PNG of the full-size picture; the smaller sizes made again on
# load, as when they're made): making them took 8.7 s on a slow tablet the first time a map went 3D
# in each run (Christmas, 2026-12-19), loading them a few ms. Missing files: made as before.
const BAKED := "res://ui/tex3d"

static func baked(name: String) -> Image:
	var p := BAKED.path_join(name + ".bin")
	if not FileAccess.file_exists(p):
		return null
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(p)) != OK or img.is_empty():
		return null
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return img

static func _load_baked() -> bool:
	var walls := {}
	var doors := {}
	for item in WALL_LIST:
		var img := baked("wall_" + str(item[0]))
		if img == null:
			return false
		walls[item[0]] = img
	for item in DOOR_LIST:
		var img := baked("door_" + str(item[0]))
		if img == null:
			return false
		doors[item[0]] = img
	for id in walls:
		_wall_imgs[id] = walls[id]
		_wall_texs[id] = ImageTexture.create_from_image(walls[id])
	for id in doors:
		_door_imgs[id] = doors[id]
		_door_texs[id] = ImageTexture.create_from_image(doors[id])
	return true

static func wall_tex(id: String) -> Texture2D:
	ensure_built()
	return _wall_texs.get(id, _wall_texs["stone"])

static func door_tex(id: String) -> Texture2D:
	ensure_built()
	return _door_texs.get(id, _door_texs["oak"])

# The door picture's middle colour (a door leaf's edge), from the kept Image, not the GPU copy.
static func door_mid_color(id: String) -> Color:
	ensure_built()
	var img: Image = _door_imgs.get(id, _door_imgs["oak"])
	return img.get_pixel(img.get_width() / 2, img.get_height() / 2)

static func swatch_chip(t: Dictionary, tex: Texture2D, label: String, selected: bool, on_tap: Callable, compact := true) -> Control:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var side := 20.0 if compact else 26.0
	tr.custom_minimum_size = Vector2(side, side) * K.S
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic_frame := K.P({
		"fill": Color(0, 0, 0, 0.35),
		"radius": 5,
		"border": t.bg.fill2 if selected else Color(t.text2, 0.38),
		"bw": 1.3,
	}, tr, [1, 1, 1, 1])
	pic_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col: Color = t.bg.fill2 if selected else t.text
	var lbl := K.L(label, t.fb, 11 if compact else 12, col)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := K.HB(5, [K.center_v(pic_frame), K.center_v(lbl)])
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c_border: Color = t.chip.get("border", Color(t.text2, 0.26))
	var st := {
		"fill": t.accent if selected else t.chip.fill,
		"radius": 8,
		"border": t.accent if selected else c_border,
		"bw": 1.2,
	}
	var chip := K.P(st, hb, [5, 4, 7, 4])
	K.on_tap(chip, on_tap)
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	return chip

static func _hash2(x: int, y: int, seed_n: int = 0) -> float:
	var n: int = (x * 374761393 + y * 668265263 + seed_n * 1442695041) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = (n ^ (n >> 16)) & 0x7fffffff
	return float(n % 10000) / 10000.0

static func _value_noise(fx: float, fy: float, period: int, seed_n: int) -> float:
	var ix0: int = posmod(floori(fx), period)
	var iy0: int = posmod(floori(fy), period)
	var ix1: int = (ix0 + 1) % period
	var iy1: int = (iy0 + 1) % period
	var tx: float = fx - floorf(fx)
	var ty: float = fy - floorf(fy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a: float = _hash2(ix0, iy0, seed_n)
	var b: float = _hash2(ix1, iy0, seed_n)
	var c: float = _hash2(ix0, iy1, seed_n)
	var d: float = _hash2(ix1, iy1, seed_n)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)

static func _fbm(u: float, v: float, base_p: int, seed_n: int) -> float:
	var s: float = 0.0
	var amp: float = 0.55
	var p: int = base_p
	for oct in 3:
		s += _value_noise(u * float(p), v * float(p), p, seed_n + oct * 31) * amp
		p *= 2
		amp *= 0.5
	return clampf(s, 0.0, 1.0)

static func _make_wall_textures() -> void:
	var sz: int = 256
	# 1. Cut Stone ("stone"): dressed ashlar courses with bevelled blocks, mortar joints & lower moss.
	var stone := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	var rows_y: Array[int] = [0, 42, 86, 128, 172, 214, 256]
	for y in sz:
		var u_row: int = 0
		for ri in range(rows_y.size() - 1):
			if y >= rows_y[ri] and y < rows_y[ri + 1]:
				u_row = ri
				break
		var y0: int = rows_y[u_row]
		var y1: int = rows_y[u_row + 1]
		var dy_top: int = y - y0
		var dy_bot: int = y1 - 1 - y
		var cols_n: int = 4 if (u_row % 2 == 0) else 3
		var step_x: int = sz / cols_n
		var off_x: int = (u_row * 43) % sz
		for x in sz:
			var wx: int = (x + off_x) % sz
			var bi: int = wx / step_x
			var dx_l: int = wx % step_x
			var dx_r: int = step_x - 1 - dx_l
			var n1: float = _fbm(float(x) / float(sz), float(y) / float(sz), 8, 11)
			var n2: float = _fbm(float(x) / float(sz), float(y) / float(sz), 24, 37)
			var mortar: bool = dy_top < 3 or dy_bot < 2 or dx_l < 3 or dx_r < 2
			var col: Color
			if mortar:
				col = Color(0.14, 0.135, 0.13).lerp(Color(0.22, 0.21, 0.20), n2)
			else:
				var bseed: float = _hash2(bi, u_row, 91)
				var base := Color(0.46, 0.45, 0.43).lerp(Color(0.58, 0.55, 0.50), bseed)
				base = base.lerp(Color(0.35, 0.34, 0.33), (n1 - 0.45) * 0.65)
				base = base.darkened((0.5 - n2) * 0.18)
				if dy_top < 6 or dx_l < 5:
					base = base.lightened(0.12)
				elif dy_bot < 5 or dx_r < 5:
					base = base.darkened(0.16)
				if y > 205:
					var moss_k: float = clampf(float(y - 205) / 50.0, 0.0, 1.0) * clampf(n1 * 1.3 - 0.35, 0.0, 0.62)
					base = base.lerp(Color(0.24, 0.33, 0.20), moss_k)
				col = base
			stone.set_pixel(x, y, col)
	stone.generate_mipmaps()
	_wall_imgs["stone"] = stone
	_wall_texs["stone"] = ImageTexture.create_from_image(stone)

	# 2. Cavern Rock ("cavern"): rough fractured subterranean limestone/slate strata & crags.
	var cav := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in sz:
		var v: float = float(y) / float(sz)
		for x in sz:
			var u: float = float(x) / float(sz)
			var warp: float = _fbm(u, v, 6, 101) * 0.18
			var strata: float = _fbm(u * 0.7 + warp, v * 2.2 - warp * 0.6, 8, 131)
			var crag: float = _fbm(u + strata * 0.08, v, 18, 167)
			var ridge: float = absf(crag - 0.50) * 2.0
			var c := Color(0.25, 0.23, 0.21).lerp(Color(0.49, 0.44, 0.37), strata)
			if ridge < 0.12:
				c = c.darkened(0.45 * (1.0 - ridge / 0.12))
			else:
				c = c.lightened((ridge - 0.45) * 0.16)
			if y > 196:
				c = c.darkened(float(y - 196) / 60.0 * 0.24)
			cav.set_pixel(x, y, c)
	cav.generate_mipmaps()
	_wall_imgs["cavern"] = cav
	_wall_texs["cavern"] = ImageTexture.create_from_image(cav)

	# 3. Timber & Plaster ("tavern"): Tudor oak beams, stone plinth, diagonal braces & warm daub plaster.
	var tav := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in sz:
		var v: float = float(y) / float(sz)
		for x in sz:
			var u: float = float(x) / float(sz)
			var grain: float = _fbm(u * 0.5, v * 3.0, 10, 211)
			var hgrain: float = _fbm(u * 3.0, v * 0.5, 10, 223)
			var top_beam: bool = y < 24
			var mid_beam: bool = y >= 156 and y < 176
			var stone_plinth: bool = y >= 220
			var post: bool = x < 14 or x >= 242 or (x >= 118 and x < 138)
			var brace_l: bool = y >= 24 and y < 156 and x >= 14 and x < 118 and absf(float(x - 14) - float(y - 24) * 0.78) < 10.5
			var brace_r: bool = y >= 24 and y < 156 and x >= 138 and x < 242 and absf(float(241 - x) - float(y - 24) * 0.78) < 10.5
			var c: Color
			if stone_plinth:
				var bx: int = (x + ((y / 18) * 37)) % 64
				if y == 220 or y == 238 or bx < 3:
					c = Color(0.18, 0.17, 0.16)
				else:
					c = Color(0.39, 0.37, 0.34).lerp(Color(0.48, 0.45, 0.41), grain)
			elif top_beam or mid_beam:
				c = Color(0.24, 0.15, 0.09).lerp(Color(0.36, 0.24, 0.14), hgrain)
				if y == 23 or y == 156 or y == 175:
					c = c.darkened(0.32)
			elif post or brace_l or brace_r:
				c = Color(0.23, 0.14, 0.08).lerp(Color(0.35, 0.23, 0.13), grain)
				if x == 13 or x == 242 or x == 118 or x == 137:
					c = c.darkened(0.30)
			else:
				var daub: float = _fbm(u, v, 14, 251)
				c = Color(0.69, 0.63, 0.52).lerp(Color(0.79, 0.73, 0.62), daub)
				if y < 30 or (y >= 150 and y < 156) or (y >= 176 and y < 182):
					c = c.darkened(0.12)
			tav.set_pixel(x, y, c)
	tav.generate_mipmaps()
	_wall_imgs["tavern"] = tav
	_wall_texs["tavern"] = ImageTexture.create_from_image(tav)

	# 4. Crypt Brick ("brick"): weathered catacomb running-bond terracotta & soot bricks.
	var brk := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	var bh: int = 16
	var bw: int = 32
	for y in sz:
		var r_i: int = y / bh
		var dy: int = y % bh
		var ox: int = (r_i % 2) * (bw / 2)
		for x in sz:
			var wx: int = (x + ox) % sz
			var c_i: int = wx / bw
			var dx: int = wx % bw
			var n: float = _fbm(float(x) / float(sz), float(y) / float(sz), 16, 307)
			if dy < 2 or dx < 2:
				brk.set_pixel(x, y, Color(0.20, 0.18, 0.17).lerp(Color(0.29, 0.27, 0.25), n))
			else:
				var bs: float = _hash2(c_i, r_i, 313)
				var bc := Color(0.47, 0.26, 0.20).lerp(Color(0.36, 0.24, 0.21), bs)
				if bs > 0.78:
					bc = bc.lerp(Color(0.26, 0.23, 0.22), 0.55)
				bc = bc.lerp(bc.lightened(0.14), n * 0.5)
				if dy == 2 or dx == 2:
					bc = bc.lightened(0.10)
				elif dy == bh - 1 or dx == bw - 1:
					bc = bc.darkened(0.16)
				brk.set_pixel(x, y, bc)
	brk.generate_mipmaps()
	_wall_imgs["brick"] = brk
	_wall_texs["brick"] = ImageTexture.create_from_image(brk)

	# 5. Keep Marble ("marble"): veined temple/palace marble slabs with bronze frieze band.
	var mar := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in sz:
		var v: float = float(y) / float(sz)
		for x in sz:
			var u: float = float(x) / float(sz)
			var w1: float = _fbm(u, v, 6, 401)
			var vein: float = absf(sin((u * 2.0 + v * 1.4 + w1 * 0.9) * PI * 2.0))
			var c := Color(0.66, 0.65, 0.62).lerp(Color(0.78, 0.77, 0.74), w1)
			if vein < 0.20:
				c = c.lerp(Color(0.44, 0.45, 0.49), (1.0 - vein / 0.20) * 0.60)
			if (y >= 22 and y < 32) or (y >= 196 and y < 204):
				c = Color(0.64, 0.51, 0.26).lerp(Color(0.78, 0.64, 0.36), w1)
			elif y % 64 < 2 or ((x + (y / 64) * 64) % 128) < 2:
				c = c.darkened(0.20)
			mar.set_pixel(x, y, c)
	mar.generate_mipmaps()
	_wall_imgs["marble"] = mar
	_wall_texs["marble"] = ImageTexture.create_from_image(mar)

	# 6. Wood Palisade ("wood"): vertical hewn logs / cabin timber planks with iron cross-bands.
	var wd := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	var pw: int = 32
	for y in sz:
		var v: float = float(y) / float(sz)
		for x in sz:
			var u: float = float(x) / float(sz)
			var pi: int = x / pw
			var dx: int = x % pw
			var g: float = _fbm(u * 0.6, v * 4.0, 12, 503)
			var arch: float = sin(float(dx) / float(pw) * PI)
			var pcol := Color(0.33, 0.21, 0.12).lerp(Color(0.47, 0.32, 0.19), _hash2(pi, 1, 509) * 0.5 + g * 0.5)
			pcol = pcol.darkened((1.0 - arch) * 0.28)
			if dx < 2:
				pcol = Color(0.14, 0.09, 0.05)
			if (y >= 44 and y < 54) or (y >= 202 and y < 212):
				pcol = Color(0.22, 0.23, 0.25).lerp(Color(0.34, 0.35, 0.38), g)
				if absf(float(dx) - 16.0) < 3.2 and (absf(float(y) - 49.0) < 3.2 or absf(float(y) - 207.0) < 3.2):
					pcol = Color(0.56, 0.57, 0.60)
			wd.set_pixel(x, y, pcol)
	wd.generate_mipmaps()
	_wall_imgs["wood"] = wd
	_wall_texs["wood"] = ImageTexture.create_from_image(wd)

	# Auto swatch thumbnail (diagonal split showing warm & cool map-tinted Cut Stone masonry):
	var auto_img := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var sc: Color = stone.get_pixel(x, y)
			if x + y < sz:
				auto_img.set_pixel(x, y, Color(clampf(sc.r * 1.12, 0.0, 1.0), clampf(sc.g * 0.92, 0.0, 1.0), clampf(sc.b * 0.74, 0.0, 1.0), 1.0))
			else:
				auto_img.set_pixel(x, y, Color(clampf(sc.r * 0.78, 0.0, 1.0), clampf(sc.g * 0.94, 0.0, 1.0), clampf(sc.b * 1.14, 0.0, 1.0), 1.0))
	auto_img.generate_mipmaps()
	_wall_imgs["auto"] = auto_img
	_wall_texs["auto"] = ImageTexture.create_from_image(auto_img)

static func _make_door_textures() -> void:
	var sz: int = 256
	# 1. Oak & Iron ("oak"): heavy oak planks, black iron strap hinges, rivets & brass ring.
	var oak := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in sz:
		var v: float = float(y) / float(sz)
		for x in sz:
			var u: float = float(x) / float(sz)
			var dx: int = x % 42
			var g: float = _fbm(u * 0.5, v * 4.0, 10, 601)
			var c := Color(0.38, 0.24, 0.12).lerp(Color(0.53, 0.35, 0.19), g)
			if x < 12 or x >= sz - 12 or y < 12 or y >= sz - 12:
				c = c.darkened(0.24)
			elif dx < 2:
				c = Color(0.16, 0.10, 0.05)
			var strap: bool = ((y >= 44 and y < 60) or (y >= 196 and y < 212)) and x < 196
			if strap:
				c = Color(0.17, 0.18, 0.20).lerp(Color(0.29, 0.30, 0.33), g)
				if (x % 36 >= 14 and x % 36 < 22) and ((y >= 48 and y < 56) or (y >= 200 and y < 208)):
					c = Color(0.55, 0.56, 0.59)
			var ring_d: float = Vector2(float(x) - 210.0, float(y) - 134.0).length()
			if ring_d >= 9.0 and ring_d <= 15.0:
				c = Color(0.84, 0.68, 0.30)
			oak.set_pixel(x, y, c)
	oak.generate_mipmaps()
	_door_imgs["oak"] = oak
	_door_texs["oak"] = ImageTexture.create_from_image(oak)

	# 2. Iron Vault ("iron"): bolted dark steel vault plates & reinforced frame.
	var irn := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in sz:
		var v: float = float(y) / float(sz)
		for x in sz:
			var u: float = float(x) / float(sz)
			var n: float = _fbm(u, v, 14, 641)
			var c := Color(0.24, 0.26, 0.29).lerp(Color(0.38, 0.41, 0.45), n)
			var frame: bool = x < 18 or x >= sz - 18 or y < 18 or y >= sz - 18 or (y >= 120 and y < 136) or (x >= 120 and x < 136)
			if frame:
				c = c.lightened(0.14)
				if ((x % 28 >= 10 and x % 28 < 17) and (y < 14 or y >= sz - 14)) or ((y % 28 >= 10 and y % 28 < 17) and (x < 14 or x >= sz - 14)):
					c = Color(0.62, 0.65, 0.69)
			if x >= 196 and x < 230 and y >= 108 and y < 148:
				c = Color(0.54, 0.45, 0.24)
			irn.set_pixel(x, y, c)
	irn.generate_mipmaps()
	_door_imgs["iron"] = irn
	_door_texs["iron"] = ImageTexture.create_from_image(irn)

	# 3. Rustic Wood ("rustic"): weathered rough-sawn planks with diagonal Z-brace.
	var rst := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in sz:
		var v: float = float(y) / float(sz)
		for x in sz:
			var u: float = float(x) / float(sz)
			var g: float = _fbm(u * 0.6, v * 4.0, 12, 677)
			var c := Color(0.33, 0.27, 0.21).lerp(Color(0.47, 0.39, 0.30), g)
			if x % 36 < 3:
				c = Color(0.15, 0.12, 0.09)
			var z_top: bool = y >= 24 and y < 44 and x >= 16 and x < sz - 16
			var z_bot: bool = y >= sz - 44 and y < sz - 24 and x >= 16 and x < sz - 16
			var z_diag: bool = y >= 44 and y < sz - 44 and absf(float(sz - 28 - x) - float(y - 34) * 1.08) < 13.0
			if z_top or z_bot or z_diag:
				c = Color(0.26, 0.20, 0.14).lerp(Color(0.38, 0.30, 0.21), g)
			rst.set_pixel(x, y, c)
	rst.generate_mipmaps()
	_door_imgs["rustic"] = rst
	_door_texs["rustic"] = ImageTexture.create_from_image(rst)

	# 4. Iron Portcullis ("grate"): alpha-scissor see-through iron bars & cross-rails.
	var grt := Image.create(sz, sz, true, Image.FORMAT_RGBA8)
	for y in sz:
		var v: float = float(y) / float(sz)
		for x in sz:
			var u: float = float(x) / float(sz)
			var n: float = _fbm(u, v, 16, 709)
			var bar_v: bool = (x % 32) >= 11 and (x % 32) < 21
			var bar_h: bool = y < 16 or y >= sz - 16 or (y >= 80 and y < 94) or (y >= 166 and y < 180)
			var outer: bool = x < 12 or x >= sz - 12
			if bar_v or bar_h or outer:
				var c := Color(0.19, 0.20, 0.23, 1.0).lerp(Color(0.36, 0.38, 0.42, 1.0), n)
				if bar_v and bar_h:
					c = c.lightened(0.18)
				grt.set_pixel(x, y, c)
			else:
				grt.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
	grt.generate_mipmaps()
	_door_imgs["grate"] = grt
	_door_texs["grate"] = ImageTexture.create_from_image(grt)

	# 5. Secret Stone ("secret"): flush cut-stone masonry with a subtle DM hairline seam.
	var sec: Image = (_wall_imgs["stone"] as Image).duplicate()
	for y in sz:
		for x in [6, 7, sz - 8, sz - 7]:
			sec.set_pixel(x, y, sec.get_pixel(x, y).darkened(0.38))
	sec.generate_mipmaps()
	_door_imgs["secret"] = sec
	_door_texs["secret"] = ImageTexture.create_from_image(sec)
