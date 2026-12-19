# Saves the 3D view's made-in-code textures (ui/textures_3d.gd _make_wall_textures, _make_door_textures;
# ui/map_view_3d.gd _make_stone_wall_texture, _make_wood_texture) into ui/tex3d/*.bin: lossless PNG of
# the full-size picture, which ui/textures_3d.gd baked() loads (the smaller sizes made again there).
# Making them at run time took 8.7 s on a slow tablet (Christmas, 2026-12-19). Run it again after
# changing how a texture is made; tests/textures_3d_check.gd fails until then.
#   godot --headless --path app -s res://tools/bake_textures_3d.gd   (HOME in /tmp, like all.sh)
extends SceneTree

func _initialize() -> void:
	var T = load("res://ui/textures_3d.gd")
	var V3 = load("res://ui/map_view_3d.gd")
	T._make_wall_textures()
	T._make_door_textures()
	var out := {}
	for id in T._wall_imgs:
		out["wall_" + id] = T._wall_imgs[id]
	for id in T._door_imgs:
		out["door_" + id] = T._door_imgs[id]
	out["v3_stone"] = (V3._make_stone_wall_texture() as ImageTexture).get_image()
	out["v3_wood"] = (V3._make_wood_texture() as ImageTexture).get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(T.BAKED))
	for name in out:
		var img: Image = (out[name] as Image).duplicate()
		img.clear_mipmaps()
		var f := FileAccess.open(T.BAKED.path_join(name + ".bin"), FileAccess.WRITE)
		f.store_buffer(img.save_png_to_buffer())
		f.close()
		print("baked %s (%dx%d)" % [name, img.get_width(), img.get_height()])
	T.clear()
	quit(0)
