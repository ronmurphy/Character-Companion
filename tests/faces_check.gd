# The players' faces kept on a device (core/faces.gd): by name in the folder, once each; a new picture
# takes the old one's place; not this device's own, the test party's, or what isn't a picture; two of
# one name both kept; names a file can have; a device that keeps changing its picture is stopped; and
# with no folder of its own a check writes nothing.
#   CC_FACES_DIR=/tmp/f godot --headless --path app -s res://tests/faces_check.gd
extends SceneTree

const Faces := preload("res://core/faces.gd")
var fails := 0

class Table:
	var role := "guest"
	var pics := {}
	var list := []
	func players() -> Array:
		return list
	func my_id() -> String:
		return "me"

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func pic(c: Color, png := false) -> String:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	img.fill(c)
	return Marshalls.raw_to_base64(img.save_png_to_buffer() if png else img.save_jpg_to_buffer(0.85))

func _initialize() -> void:
	var dir := OS.get_environment("CC_FACES_DIR")
	if dir == "" or Faces.folder() != dir:
		print("FAIL set CC_FACES_DIR")
		quit(1)
		return
	var files := func(): return Array(DirAccess.get_files_at(dir))
	var red := func(f: String) -> bool:
		var img := Image.load_from_file(dir.path_join(f))
		return img != null and img.get_pixel(60, 60).r > 0.8
	var t := Table.new()
	var f: Node = Faces.new()
	t.list = [{"name": "Holt", "id": "me"}, {"name": "Wren", "id": "a"}, {"name": "Dorothy", "id": "test:dorothy"}, {"name": "Rook", "id": "b"}, {"name": "Nobody", "id": "c"}, "not a player"]
	t.pics = {"me": pic(Color.RED), "a": pic(Color.RED), "test:dorothy": pic(Color.RED), "b": Marshalls.raw_to_base64("not a picture at all".to_utf8_buffer()), "gone": pic(Color.RED)}
	f.look(t)
	ok("a player's face kept, by name; not mine, the test party's, a bad one or a stranger's", files.call() == ["Wren.jpg"] and red.call("Wren.jpg"), files.call())
	var at := FileAccess.get_modified_time(dir.path_join("Wren.jpg"))
	DirAccess.remove_absolute(dir.path_join("Wren.jpg"))
	f.look(t)
	ok("written once, not at every look", files.call().is_empty() and at > 0, files.call())
	t.pics.a = pic(Color.BLUE, true)
	f.look(t)
	ok("a new picture kept (a PNG too, as a JPEG)", files.call() == ["Wren.jpg"] and not red.call("Wren.jpg") and FileAccess.get_file_as_bytes(dir.path_join("Wren.jpg"))[0] == 0xFF, files.call())
	t.pics.a = pic(Color.RED)
	f.look(t)
	ok("…in the old one's place", files.call() == ["Wren.jpg"] and red.call("Wren.jpg"), files.call())
	t.list = [{"name": "Wren", "id": "a"}, {"name": "wren", "id": "d"}, {"name": "../Up: \n\"x\"", "id": "e"}, {"name": "", "id": "g"}]
	t.pics = {"a": pic(Color.RED), "d": pic(Color.BLUE), "e": pic(Color.RED), "g": pic(Color.RED)}
	f.look(t)
	ok("two of one name: both", files.call().has("Wren.jpg") and files.call().has("wren 2.jpg") and red.call("Wren.jpg") and not red.call("wren 2.jpg"), files.call())
	ok("a name no file can have: made one, in this folder; none: Player", files.call().has("-Up- -x-.jpg") and files.call().has("Player.jpg") and files.call().size() == 4, files.call())
	for i in 200:
		t.pics.a = pic(Color(i / 200.0, 0, 0))
		f.look(t)
	ok("a device that keeps changing its picture: stopped", f._wrote == Faces.MOST, f._wrote)
	f.free()
	OS.set_environment("CC_FACES_DIR", "")
	ok("a check with no folder of its own keeps nothing", Faces.folder() == "" and Faces.keep("Wren", pic(Color.RED)) == "")
	print("%d failed" % fails)
	quit(1 if fails else 0)
