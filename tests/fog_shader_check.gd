# The fog and light over a map made cheaper for a slow tablet's graphics chip (Christmas, 2026-12-19:
# the 2D map at 30 fps with the fog's clouds, 60 without). The pictures are compared by
# tests/render_fog_check.gd (needs a window); here, what makes them cheap:
#   the fog's noise from a texture (MapShade.noise_tex: 256 x 256, made once, the same every run),
#   not sin(); no clouds where the fog is clear; the light's line of sight read once (5, not 10);
#   and the 3D view's copies of the effects set no COLOR (it can't, in 3D).
#   godot --headless --path app -s res://tests/fog_shader_check.gd
extends SceneTree

const MapShade := preload("res://ui/fx/map_shade.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

func _initialize() -> void:
	_run.call_deferred()

# The code without its // comments.
static func _bare(code: String) -> String:
	return RegEx.create_from_string("//[^\\n]*").sub(code, "", true)

func _fragment(code: String) -> String:
	var at := code.find("void fragment()")
	return code.substr(at) if at >= 0 else ""

func _run() -> void:
	var shade = MapShade.new()
	root.add_child(shade)
	var fm := shade._fog.material as ShaderMaterial
	var nt = fm.get_shader_parameter("noise_tex")
	ok("1. the fog has the clouds' noise texture", nt is ImageTexture and nt == MapShade.noise_tex())
	var img: Image = nt.get_image() if nt is ImageTexture else null
	ok("2. 256 x 256, one byte a texel", img != null and img.get_width() == 256 and img.get_height() == 256 and img.get_format() == Image.FORMAT_R8)
	var d1: PackedByteArray = img.get_data() if img != null else PackedByteArray()
	MapShade._noise = null
	var d2: PackedByteArray = MapShade.noise_tex().get_image().get_data()
	ok("3. the same every run (seeded)", d1.size() == 65536 and d1 == d2)
	var mean := 0.0
	for b in d2:
		mean += b
	mean /= maxf(1.0, d2.size())
	ok("4. random values over the whole range (mean near the middle)", absf(mean - 127.5) < 3.0, mean)
	var fog: String = _bare((load("res://ui/fx/fog.gdshader") as Shader).code)
	ok("5. the fog's noise read from it, not sin()", fog.contains("texture(noise_tex,") and not fog.contains("sin("))
	ok("6. no clouds made where the fog is clear", _fragment(fog).contains("if (m > 0.0) {"))
	var light: String = _bare((load("res://ui/fx/light.gdshader") as Shader).code)
	ok("7. the light reads the line of sight once at each of the 5 points", _fragment(light).count("in_los(") == 5, _fragment(light).count("in_los("))
	# The 3D view's copies (ui/map_view_3d.gd _spatial_shader turns the last COLOR = into ALBEDO and
	# ALPHA): a shader with two COLOR = kept one, which a 3D shader can't set, so the 3D fog didn't
	# compile and wasn't drawn (Christmas, 2026-12-19, this change's first build).
	var V3 = load("res://ui/map_view_3d.gd")
	var left := []
	for f in DirAccess.get_files_at("res://ui/fx"):
		if not f.ends_with(".gdshader"):
			continue
		var sp: Shader = V3._spatial_shader(f.get_basename())
		if sp != null and RegEx.create_from_string("\\bCOLOR\\s*=").search(_bare(sp.code)) != null:
			left.append(f)
	ok("8. every effect's 3D copy sets no COLOR (all of it turned into ALBEDO and ALPHA)", left.is_empty(), left)
	shade.queue_free()
	print("%d failed" % fails if fails else "all passed")
	quit(1 if fails else 0)
