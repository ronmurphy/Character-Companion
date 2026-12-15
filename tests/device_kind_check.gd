# Phone or Tablet (core/util.gd is_tablet), for the layout and the name others see at a table (the
# user, 2026-12-14: their phone, its Display size set smaller, said "Tablet" when joining).
#   godot --headless --path app -s res://tests/device_kind_check.gd
extends SceneTree

const U := preload("res://core/util.gd")

var fails := 0

func ok(what: String, cond: bool) -> void:
	print(("PASS " if cond else "FAIL ") + what)
	if not cond:
		fails += 1

func _initialize() -> void:
	ok("the user's phone (moto g stylus 2025, Display size smaller: 1220 × 2712 at 382): Phone", not U.is_tablet(Vector2(1220, 2712), 382))
	ok("…at its real 450: Phone", not U.is_tablet(Vector2(1220, 2712), 450))
	ok("…set smaller still (300, 4.1 inches short side): Phone, by its shape", not U.is_tablet(Vector2(1220, 2712), 300))
	ok("…on its side: Phone", not U.is_tablet(Vector2(2712, 1220), 382))
	ok("the user's tablet (TB305FU, 800 × 1340 at 162): Tablet", U.is_tablet(Vector2(800, 1340), 162))
	ok("…on its side: Tablet", U.is_tablet(Vector2(1340, 800), 162))
	ok("an older 16:9 phone (1080 × 1920 at 420): Phone", not U.is_tablet(Vector2(1080, 1920), 420))
	ok("a 16:9 tablet (1200 × 1920 at 240): Tablet", U.is_tablet(Vector2(1200, 1920), 240))
	ok("nothing measured: Phone", not U.is_tablet(Vector2(0, 0), 0))
	var src := FileAccess.get_file_as_string("res://core/table_net.gd")
	ok("the table's name uses the same rule", src.contains("\"Tablet\" if load(\"res://core/util.gd\").is_tablet() else \"Phone\""))
	print("device_kind: %d failed" % fails)
	quit(1 if fails else 0)
