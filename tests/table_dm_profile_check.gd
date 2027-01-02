# The DM's profile at a table (ui/dm_home.gd), the host side, with made-up peers (no second device):
# a DM profile hosting has no token; a device asking to join as the DM waits for the host, gets no
# token, and is DM once let in as DM; and only a very big map is made smaller before it's sent.
#   CC_TABLE_PORTS=100 CC_TABLE_CFG=/tmp/x/t.cfg godot --headless --path app -s res://tests/table_dm_profile_check.gd -- /tmp/x
extends SceneTree

const Net := preload("res://core/table_net.gd")
var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))
	if not cond:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

# What waits to go out to a device, as text.
func _sent(p: Dictionary) -> String:
	var out := ""
	for x in p.out:
		out += (x if x is PackedByteArray else x.get("b", PackedByteArray()) if x is Dictionary else PackedByteArray()).get_string_from_utf8()
	return out

func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_TABLE_CFG") == "":
		print("FAIL set CC_TABLE_PORTS=100 and CC_TABLE_CFG")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var img := Image.create(64, 48, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.3, 0.2))
	img.save_jpg(dir + "/m.jpg")
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "maps": [{"map": dir + "/m.jpg", "at": "2026-12-07 10:00:00", "grid": {"across": 8, "down": 6},
		"tokens": [{"name": "Ogre", "color": "#8a3a3a", "c": 2, "r": 2}]}]}
	var net = Net.get_net(self)
	ok("hosts", net.host(dm, func(): pass) == "", net.status)
	net.share(dm.maps[0])
	ok("the DM's profile has no token", not dm.maps[0].tokens.any(func(x): return x.get("me", false)), dm.maps[0].tokens)
	ok("and is the DM", net.is_dm())
	# A device asks to join as the DM: it waits for the host.
	net.peers[1] = {"tcp": StreamPeerTCP.new(), "buf": PackedByteArray(), "out": [], "state": "new", "device": "", "name": "", "char": ""}
	net._host_message(1, {"t": "hello", "v": Net.VERSION, "device": "cccc", "name": "Tab", "char": "Snag's DM", "dm": true})
	ok("asks, as the DM", net.waiting().size() == 1 and net.waiting()[0].get("dm", false), net.waiting())
	net.peers[2] = {"tcp": StreamPeerTCP.new(), "buf": PackedByteArray(), "out": [], "state": "new", "device": "", "name": "", "char": ""}
	net._host_message(2, {"t": "hello", "v": Net.VERSION, "device": "pppp", "name": "Phone", "char": "Sela", "dm": false})
	net.let_in(2, true)
	net.let_in(1, true, true)
	ok("let in as the DM", net.dm_device() == "cccc" and not net.is_dm(), net.dm_device())
	ok("no token for the DM; one for the player", not dm.maps[0].tokens.any(func(x): return x.get("owner", "") == "cccc") and dm.maps[0].tokens.any(func(x): return x.get("owner", "") == "pppp"), dm.maps[0].tokens)
	ok("the players list says so", net.players().any(func(x): return x.id == "cccc" and x.get("dm", false)), net.players())
	ok("remembered as the last DM", Net.last_dm() == "cccc")
	# An app of another version stays out (the user, 2027-01-01: "yes, please yes": one player with an old app was three
	# problems at once), told what to do, and the host hears who it was.
	for k in [3, 4, 5]:
		net.peers[k] = {"tcp": StreamPeerTCP.new(), "buf": PackedByteArray(), "out": [], "state": "new", "device": "", "name": "", "char": ""}
	net.alert = {}
	net._host_message(3, {"t": "hello", "v": 8, "device": "oooo", "name": "Old phone", "char": "Arlen", "dm": false})
	ok("the apps before 2027-01-02 (8) are turned away", net.peers[3].get("closing", false) and net.peers[3].state == "new" and not net.players().any(func(x): return x.id == "oooo"), net.peers[3])
	var sent := _sent(net.peers[3])
	ok("…told how to update, by its own screen's words", sent.contains("\"t\":\"no\"") and sent.contains("Check now under Updates"), sent)
	ok("…and the host hears who", str(net.alert.get("text", "")).begins_with("Arlen can't join yet"), net.alert)
	net.alert = {}
	net._host_message(4, {"t": "hello", "v": 8, "device": "oooo", "name": "Old phone", "char": "Arlen", "dm": false})
	ok("…once, not at every knock", net.alert.is_empty() and net.peers[4].get("closing", false), net.alert)
	net._host_message(5, {"t": "hello", "v": Net.VERSION + 1, "device": "nnnn", "name": "New phone", "char": "Wren", "dm": false})
	ok("a newer app than the table's: told that the table's has to update", net.peers[5].get("closing", false) and _sent(net.peers[5]).contains("older than yours"), _sent(net.peers[5]))
	net.stop()
	# This device turned away as too old: the update's card comes up (ui/update_bar.gd).
	var was: int = net.update_asked
	net.role = "guest"
	net._guest_message({"t": "no", "old": true, "why": Net.OLD_APP})
	ok("turned away as too old: out, with the words, and the update's card asked for", net.role == "" and net.status == Net.OLD_APP and net.update_asked == was + 1, [net.role, net.status, net.update_asked])
	net.role = "guest"
	net._guest_message({"t": "no", "why": "The host said no."})
	ok("a plain no doesn't ask for it", net.update_asked == was + 1, net.update_asked)
	# Maps to send: a small one as it is; a very big one down to 4096 px, still a PNG.
	ok("a small map goes as it is", Net.map_bytes(dir + "/m.jpg") == FileAccess.get_file_as_bytes(dir + "/m.jpg"))
	var big := Image.create(5000, 200, false, Image.FORMAT_RGB8)
	big.fill(Color(0.2, 0.5, 0.3))
	big.save_png(dir + "/big.png")
	var b := Image.new()
	ok("a very big one is made 4096 wide", b.load_png_from_buffer(Net.map_bytes(dir + "/big.png")) == OK and b.get_width() == 4096, b.get_width())
	print("%d failed" % fails)
	quit(1 if fails else 0)
