# The upright phone's map (ui/map_still.gd) draws the players' portraits, as the map sideways does
# (the gauntlet, 2026-12-15: Holt's phone drew "Ho" and "Er" while every other screen had their
# faces): your own from your sheet, the others' from the table; initials only without one.
# Run through tests/all.sh (still_pic), in its own HOME.
extends SceneTree

const MapStill := preload("res://ui/map_still.gd")
const Portraits := preload("res://core/portraits.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _jpg(col: Color) -> PackedByteArray:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.fill(col)
	return img.save_jpg_to_buffer(0.9)

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	Portraits.dir = out.path_join("pics")
	DirAccess.make_dir_recursive_absolute(Portraits.dir)
	Portraits.save_bytes("holt", _jpg(Color.RED))
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.pics = {"eri-dev": Marshalls.raw_to_base64(_jpg(Color.BLUE))}
	var holt := {"id": "holt", "identity": {"name": "Holt"}}
	var p = MapStill.new()
	p.ch = holt
	var mine: Texture2D = p._pic_of({"name": "Holt", "owner": net.device_id(), "me": true}, net)
	ok("your own token: your portrait", mine != null and mine.get_image().get_pixel(32, 32).r > 0.8, mine)
	var eri: Texture2D = p._pic_of({"name": "Eri", "owner": "eri-dev"}, net)
	ok("another player's token: their portrait from the table", eri != null and eri.get_image().get_pixel(32, 32).b > 0.8, eri)
	ok("a player with no portrait: initials", p._pic_of({"name": "Kip", "owner": "kip-dev"}, net) == null)
	ok("a plain token: initials", p._pic_of({"name": "Crate"}, net) == null)
	p.free()
	net.role = ""
	net.pics = {}
	print("still_pic: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
