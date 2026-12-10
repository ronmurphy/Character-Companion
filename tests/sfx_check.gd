# The table's sounds (core/sfx.gd): every take loads; an event with several takes doesn't play the
# same one twice running; an attack's swing and its hit or miss by the weapon; a 20's critical hit
# and a 1's womp; only the device of whoever acted plays it; the Settings switch turns them off.
#   godot --headless --path . -s res://tests/sfx_check.gd   (tests/all.sh gives it its own HOME)
extends SceneTree

const Sfx := preload("res://core/sfx.gd")

var fails := 0

func ok(name: String, cond: bool, got = "") -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		fails += 1

# A table as core/sfx.gd sees it: this device, the DM or not, the map's tokens.
class FakeNet extends Node:
	var dev := "phone-a"
	var dm := false
	var toks: Array = []
	func device_id() -> String:
		return dev
	func is_dm() -> bool:
		return dm
	func table_tokens() -> Array:
		return toks
	var came := {}  # as core/table_net.gd _came: when each line reached this device
	func line_age(e: Dictionary) -> float:
		var now := Time.get_unix_time_from_system()
		return now - float(came[e.id]) if came.has(str(e.get("id", ""))) else now - float(e.get("at", 0))
	func table_token(id: String) -> Dictionary:
		for tk in toks:
			if str(tk.get("id", "")) == id:
				return tk
		return {}

func _names(list: Array) -> Array:
	return list.map(func(x): return str(x[0]))

func _initialize() -> void:
	await process_frame  # the root in the tree, for the players and the fake table
	# Every take is there and plays.
	var missing := []
	for what in Sfx.TAKES:
		for f in Sfx.TAKES[what]:
			var st = load(Sfx.DIR + str(f) + ".ogg")
			if not (st is AudioStream) or st.get_length() <= 0.0:
				missing.append(f)
	ok("every take loads as a sound", missing.is_empty(), missing)
	var twice := 0
	var seen := {}
	var prev := ""
	for i in 60:
		var f := Sfx.take("crit")
		seen[f] = true
		if f == prev:
			twice += 1
		prev = f
	ok("a critical hit: all three takes, never the same twice running", seen.size() == 3 and twice == 0, [seen.keys(), twice])
	ok("one take: always that one", Sfx.take("turn") == "your_turn" and Sfx.take("turn") == "your_turn")

	# What an attack sounds like, timed with its effect.
	var me := {"id": "p1", "c": 2, "r": 2, "owner": "phone-a"}
	var gob := {"id": "g1", "c": 3, "r": 2, "art": "goblin", "name": "Goblin"}
	var far := {"id": "g2", "c": 12, "r": 2, "art": "goblin", "name": "Goblin 2"}
	var wolf := {"id": "w1", "c": 3, "r": 3, "art": "wolf", "name": "Wolf"}
	var s := Sfx.attack_sounds({"attack": "Longsword", "type": "slashing", "how": "hit"}, me, gob)
	ok("a sword's hit: its swing, then its clang", _names(s) == ["blade_swing", "blade_hit"] and float(s[0][1]) == 0.0 and float(s[1][1]) > 0.1, s)
	s = Sfx.attack_sounds({"attack": "Longsword", "type": "slashing", "how": "miss"}, me, gob)
	ok("a sword's miss: blocked", _names(s) == ["blade_swing", "blocked"], s)
	s = Sfx.attack_sounds({"attack": "Longsword", "type": "slashing", "how": "hit", "crit": true}, me, gob)
	ok("a 20: the critical hit instead of the clang", _names(s) == ["blade_swing", "crit"], s)
	s = Sfx.attack_sounds({"attack": "Longsword", "type": "slashing", "how": "miss", "nat1": true}, me, gob)
	ok("a 1: the womp as it misses", _names(s) == ["blade_swing", "nat1"], s)
	s = Sfx.attack_sounds({"attack": "Longbow", "type": "piercing", "how": "hit"}, me, far)
	ok("an arrow: the shot, then its hit", _names(s) == ["shot", "shot_hit"], s)
	s = Sfx.attack_sounds({"attack": "Longbow", "type": "piercing", "how": "miss"}, me, far)
	ok("an arrow that misses flies past", _names(s) == ["shot", "past"], s)
	s = Sfx.attack_sounds({"attack": "Mace", "type": "bludgeoning", "how": "hit"}, me, gob)
	ok("a mace: the club's swing and thud", _names(s) == ["blunt_swing", "blunt_hit"], s)
	s = Sfx.attack_sounds({"attack": "Bite", "type": "piercing", "how": "hit"}, wolf, me)
	ok("a bite: no swing, a thud", _names(s) == ["blunt_hit"], s)
	s = Sfx.attack_sounds({"attack": "Fire Bolt", "type": "fire", "how": "hit", "spell": true}, me, far)
	ok("Fire Bolt: its own sound", _names(s) == ["fire_bolt"], s)
	s = Sfx.attack_sounds({"attack": "Magic Missile", "type": "force", "how": "hit", "spell": true}, me, far)
	ok("Magic Missile: a spell cast", _names(s) == ["spell"], s)
	s = Sfx.attack_sounds({"attack": "Ray of Frost", "type": "cold", "how": "save", "spell": true}, me, far)
	ok("a spell dodged: it flies past", _names(s) == ["spell", "past"], s)
	ok("a wolf is a beast, a goblin isn't", Sfx.beast(wolf) and not Sfx.beast(gob))

	# Only the device of whoever acted plays it.
	var net := FakeNet.new()
	root.add_child(net)
	net.toks = [me, gob, far, wolf, {"id": "p2", "c": 2, "r": 3, "owner": "phone-b"}, {"id": "sw", "c": 2, "r": 4, "of": "phone-a"}]
	ok("my token: here", Sfx.acted_here(net, me))
	ok("another player's token: not here", not Sfx.acted_here(net, net.toks[4]))
	ok("my summoned weapon: here", Sfx.acted_here(net, net.toks[5]))
	ok("a monster, on a player's device: not here", not Sfx.acted_here(net, gob))
	net.dm = true
	ok("a monster, on the DM's device: here", Sfx.acted_here(net, gob))
	net.dm = false
	var now := Time.get_unix_time_from_system()
	Sfx.last = []
	Sfx.for_line(net, {"k": "fx", "fx": "attack", "from_id": "p1", "to_id": "g1", "attack": "Longsword", "type": "slashing", "how": "hit", "at": now})
	ok("my attack's line: its sounds here", Sfx.last == ["blade_swing", "blade_hit"], Sfx.last)
	Sfx.last = []
	Sfx.for_line(net, {"k": "fx", "fx": "attack", "from_id": "p2", "to_id": "g1", "attack": "Longsword", "type": "slashing", "how": "hit", "at": now})
	ok("another player's attack: nothing here", Sfx.last.is_empty(), Sfx.last)
	Sfx.for_line(net, {"k": "fx", "fx": "attack", "from_id": "w1", "to_id": "p1", "attack": "Bite", "type": "piercing", "how": "hit", "at": now})
	ok("a monster's attack on a player's device: nothing", Sfx.last.is_empty(), Sfx.last)
	net.dm = true
	Sfx.for_line(net, {"k": "fx", "fx": "attack", "from_id": "w1", "to_id": "p1", "attack": "Bite", "type": "piercing", "how": "hit", "at": now})
	ok("a monster's attack on the DM's device", Sfx.last == ["blunt_hit"], Sfx.last)
	Sfx.last = []
	Sfx.for_line(net, {"k": "fx", "fx": "attack", "from_id": "g1", "to_id": "w1", "attack": "Scimitar", "type": "slashing", "how": "hit", "at": now})
	Sfx.for_line(net, {"k": "fx", "fx": "attack", "from_id": "g1", "to_id": "w1", "attack": "Scimitar", "type": "slashing", "how": "hit", "at": now})
	ok("a beast hit growls, once in a while", Sfx.last.count("beast_hurt") == 1, Sfx.last)
	Sfx.last = []
	Sfx.for_line(net, {"k": "fight", "text": "The fight begins: roll for initiative!", "at": now})
	ok("a fight with a wolf in it begins: a howl on the DM's device", Sfx.last == ["howl"], Sfx.last)
	Sfx.last = []
	Sfx.for_line(net, {"k": "fx", "fx": "attack", "from_id": "g1", "to_id": "p1", "attack": "Scimitar", "type": "slashing", "how": "hit", "at": now - 30})
	ok("an old line (a map opened later): nothing", Sfx.last.is_empty(), Sfx.last)
	# A device whose clock is 30 s behind the DM's: a line that just came still plays.
	net.came["skew"] = now
	Sfx.for_line(net, {"id": "skew", "k": "fx", "fx": "attack", "from_id": "g1", "to_id": "p1", "attack": "Scimitar", "type": "slashing", "how": "hit", "at": now + 30})
	ok("by when the line came, not the stamp of another device's clock", Sfx.last == ["blade_swing", "blade_hit"], Sfx.last)
	net.came["late"] = now - 30
	Sfx.last = []
	Sfx.for_line(net, {"id": "late", "k": "fx", "fx": "attack", "from_id": "g1", "to_id": "p1", "attack": "Scimitar", "type": "slashing", "how": "hit", "at": now})
	ok("a line that came 30 s ago, stamped now: nothing", Sfx.last.is_empty(), Sfx.last)
	net.dm = false
	Sfx.for_line(net, {"k": "area", "fx": "fire_ball", "dt": "fire", "dev": "phone-a", "fc": 2, "fr": 2, "at": now})
	Sfx.for_line(net, {"k": "area", "fx": "fire_ball", "dt": "fire", "dev": "phone-b", "at": now})
	Sfx.for_line(net, {"k": "area", "fx": "arc_bolts", "dt": "lightning", "dev": "phone-a", "at": now})
	ok("my Fireball's blast, my Lightning Bolt's cast; not another's", Sfx.last == ["fireball", "spell"], Sfx.last)
	Sfx.last = []
	Sfx.natural(self, 20)
	Sfx.natural(self, 1)
	Sfx.natural(self, 12)
	ok("a 20 and a 1 sound, a 12 doesn't", Sfx.last == ["nat20", "nat1"], Sfx.last)
	# A 20 on an attack: the critical hit as it lands; with none coming, the 20's own sound after.
	Sfx.last = []
	Sfx.natural_later(self, 20, 0.3)
	Sfx.natural_later(self, 1, 0.3)
	Sfx.play(self, "crit", 0.1)
	await create_timer(0.5).timeout
	ok("a 20 whose critical hit came: no roar after", not Sfx.last.has("nat20"), Sfx.last)
	ok("a 1 whose womp never came: the womp after a moment", Sfx.last.has("nat1"), Sfx.last)

	# The table keeps when each line came (core/table_net.gd line_age), by this device's clock.
	var tn = load("res://core/table_net.gd").new()
	tn._log_merge({"id": "ahead", "k": "fx", "at": now + 30})
	tn._log_merge({"id": "behind", "k": "fx", "at": now - 30})
	ok("the table: a line just come is new, whatever its stamp", absf(tn.line_age(tn.log_entry("ahead"))) < 1.0 and absf(tn.line_age(tn.log_entry("behind"))) < 1.0,
		[tn.line_age(tn.log_entry("ahead")), tn.line_age(tn.log_entry("behind"))])
	ok("a line it never saw come: by its stamp", tn.line_age({"id": "x", "at": now - 20}) > 19.0)
	tn.free()

	# The switch.
	ok("on by default", Sfx.on())
	Sfx.set_on(false)
	Sfx.last = []
	Sfx.natural(self, 20)
	Sfx.for_line(net, {"k": "fx", "fx": "attack", "from_id": "p1", "to_id": "g1", "attack": "Longsword", "type": "slashing", "how": "hit", "at": now})
	ok("off: nothing plays", Sfx.last.is_empty() and not Sfx.on(), Sfx.last)
	Sfx.set_on(true)
	# A sound really plays, and goes when it's done.
	var womps := func(): return root.get_children().filter(func(n): return n is AudioStreamPlayer and n.stream != null and n.stream.resource_path.contains("nat1_"))
	await create_timer(2.0).timeout  # the ones above done
	Sfx.play(self, "nat1")
	await process_frame
	ok("a sound plays on the tree", womps.call().size() == 1 and womps.call()[0].playing, womps.call().size())
	await create_timer(2.0).timeout
	ok("and is gone when it's done", womps.call().is_empty(), womps.call().size())
	net.queue_free()
	await create_timer(1.5).timeout  # the last ones freed
	print("sfx: %s" % ("ok" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
