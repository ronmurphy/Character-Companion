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
	# Down and dead, from the fight every player's device tells (the gauntlet, 2026-12-15: Eri dead
	# after three failed saves still looked alive on Holt's phone).
	net.fight = {"on": true, "id": "f1", "round": 2, "list": [{"id": "e1", "name": "Eri", "dev": "eri-dev", "ds": {"state": "dead", "fail": 3}},
		{"id": "k1", "name": "Kip", "dev": "kip-dev", "ds": {"state": "down", "fail": 1}}, {"id": "g1", "name": "Goblin", "art": "goblin"}]}
	ok("in a fight: Eri dead, Kip down, on another player's phone", [p._player_down({"name": "Eri", "owner": "eri-dev"}, net), p._player_down({"name": "Kip", "owner": "kip-dev"}, net)] == ["dead", "down"],
		[p._player_down({"name": "Eri", "owner": "eri-dev"}, net), p._player_down({"name": "Kip", "owner": "kip-dev"}, net)])
	ok("a monster's token isn't a player's", p._player_down({"name": "Goblin", "art": "goblin", "owner": "eri-dev"}, net) == "")
	# The party split (Antigravity's review, 2026-12-16): Eri's fight waits while the DM runs another.
	net.held = [net.fight]
	net.fight = {"on": true, "id": "f2", "round": 1, "list": [{"id": "h1", "name": "Holt", "dev": "holt-dev"}]}
	ok("Eri's fight waiting: still dead on the map", p._player_down({"name": "Eri", "owner": "eri-dev"}, net) == "dead", p._player_down({"name": "Eri", "owner": "eri-dev"}, net))
	net.held = []
	net.fight = {}
	ok("no fight, nothing told: up", p._player_down({"name": "Eri", "owner": "eri-dev"}, net) == "")
	# Between fights (the user, 2026-12-16: "keeping a dead player outside of combat marked as down is
	# the right thing to do, so a healer can go to them"): as their device last told the table.
	ok("no fight: dead as Eri's device told the table", p._player_down({"name": "Eri", "owner": "eri-dev", "ds": "dead"}, net) == "dead")
	ok("no fight: Kip stable", p._player_down({"name": "Kip", "owner": "kip-dev", "ds": "stable"}, net) == "stable")
	ok("a token's ds that isn't a state: up", p._player_down({"name": "Kip", "owner": "kip-dev", "ds": "x"}, net) == "")
	# The host's own token, sent to the others: down as the host's sheet last was.
	net.role = "host"
	net._sent_me = {"ds": "down"}
	var rec := {"map": "x.png", "tokens": [{"name": "Holt", "me": true, "id": "t1", "c": 0, "r": 0}]}
	var sent: Array = net._tokens_for_guests(rec)
	ok("the host's own token to the others: down, as last looked", sent.size() == 1 and str(sent[0].get("ds", "")) == "down" and str(sent[0].get("owner", "")) == net.device_id(), sent)
	net._sent_me = {"ds": ""}
	ok("…up again: no mark", not net._tokens_for_guests(rec)[0].has("ds"))
	# The upright map's own token, read from this device's sheet: down at 0 HP.
	var holt2 := {"id": "holt", "identity": {"name": "Holt"}, "classes": [{"name": "Fighter", "level": 1}], "abilities": {}, "items": [], "spells": [],
		"hitPoints": {"max": 10}, "state": {"damage": 10}}
	net.ch = holt2
	ok("this device's own: down at 0 HP (sent to the table)", net.my_down() == "down", net.my_down())
	net.ch = {}
	net._sent_me = {}
	net.role = "guest"
	# Dead enemies (core/bodies.gd), as on the map sideways (the review, 2026-12-24: this one still drew them alive).
	var pic := out.path_join("still-map.png")
	Image.create(400, 240, false, Image.FORMAT_RGB8).save_png(pic)
	var gob := func(id: String, c: int, body: String, hp := 0) -> Dictionary: return {"id": id, "name": id, "art": "goblin", "c": c, "r": 2, "hp": hp, "hp_max": 7, "body": body}
	net.ch = {"id": "holt", "identity": {"name": "Holt"}, "maps": [{"map": pic, "table": true, "named": true, "grid": {"x": 0.0, "y": 0.0, "w": 0.1, "h": 1.0 / 6, "across": 10, "down": 6, "feet": 5},
		"tokens": [{"id": "me", "name": "Holt", "me": true, "c": 5, "r": 2}, gob.call("up", 0, "", 7), gob.call("fell", 1, ""), gob.call("bag", 2, "bag"), gob.call("taken", 3, "shared"), gob.call("open", 5, "open")]}]}
	net.status = "At Gabe's table"
	net.map_in = true
	net.shared_file = load("res://core/map_photo.gd").map_file(net.ch.maps[0])
	p.t = {"accent": Color.GOLD}
	p.size = Vector2(400, 240)
	ok("the picture has the table's map", p.renew(net))
	var ids := func() -> Array: return p.toks.map(func(tk): return tk.id)
	ok("a player: no bag of the DM's, nor one whose loot is gone", ids.call() == ["me", "up", "fell", "open"], ids.call())
	var drawn := func() -> Array: return p._bags_first().map(func(i): return p.toks[i].id)
	ok("the bag is drawn first, under who stands on it", drawn.call() == ["open", "me", "up", "fell"], drawn.call())
	var there := func(c: int) -> String: return str(p.token_at(p._off + (p.g0 + Vector2(c + 0.5, 2.5) * p.sq) * p._scale).get("id", ""))
	ok("a tap there is on them, not the bag", there.call(5) == "me", there.call(5))
	ok("…and where one lies whose loot is gone: nobody", there.call(3) == "", there.call(3))
	net._dm = net.my_id()
	ok("the DM's phone: the bag too", p.renew(net) and ids.call() == ["me", "up", "fell", "bag", "open"], ids.call())
	net._dm = ""
	net.ch = {}
	net.status = ""
	net.shared_file = ""
	p.free()
	net.role = ""
	net.pics = {}
	print("still_pic: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
