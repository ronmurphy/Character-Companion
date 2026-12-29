# Hearts on moments (the user's picks, 2026-12-24; ui/moments.gd): which lines can be picked, what a mark
# holds (never a creature's hit points or the DM's secrets), one a player and line, the card, the History,
# and the heart on a player's bar.
#   godot --headless --path app -s res://tests/moments_check.gd -- DIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Moments := preload("res://ui/moments.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Fight := preload("res://core/fight.gd")
const Themes := preload("res://ui/themes.gd")
const PlayHistory := preload("res://core/play_history.gd")
const Naturals := preload("res://core/naturals.gd")

var fails := 0
var net

func ok(what: String, yes: bool, got = null) -> void:
	print(("PASS " if yes else "FAIL ") + what + ("" if yes else ": got %s" % [got]))
	fails += 0 if yes else 1

func eq(what: String, got, want) -> void:
	ok(what, got == want, "%s, want %s" % [got, want])

func frames(n := 4) -> void:
	for k in n:
		await process_frame

func press(c: Control) -> void:
	if c == null:
		ok("a button to press", false, "none")
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		ev.position = ev.global_position
		c.gui_input.emit(ev)

func labels(n: Node) -> String:
	return " | ".join(n.find_children("*", "Label", true, false).map(func(l): return l.text)) if n != null else "(none)"

func card() -> Control:
	return root.get_node_or_null("MomentCard")

func hearts(n: Node) -> int:
	return n.find_children("Heart*", "", true, false).filter(func(c): return not c.is_queued_for_deletion()).size()

func _initialize() -> void:
	_run.call_deferred()

# ---------- 5. Who said or did it (ui/moment_people.gd; the user's pick C, 2026-12-28) ----------
func lit() -> Array:
	return card()._faces.get_children().filter(func(c): return c.get_meta("on", false) and not c.is_queued_for_deletion()).map(func(c): return str(c.get_meta("n")))

func face(n: String) -> Control:
	for c in card()._faces.get_children():
		if str(c.get_meta("n", "")) == n and not c.is_queued_for_deletion():
			return c
	return null

# Eight goblins at a party of five, as the DM throws them; one hidden by hand.
func crowd(ch: Dictionary, me: String) -> void:
	var names := ["Holt", "Eri", "Kas", "Wren", "Boro"]
	net._guest_players = [{"name": "Morrow", "device": "Computer", "id": "dev-dm", "dm": true}]
	var toks := []
	for i in 5:
		net._guest_players.append({"name": names[i], "device": "Phone", "id": me if i == 0 else "dev-%d" % i, "away": i == 4})
		toks.append({"id": "p%d" % i, "name": names[i], "c": i, "r": 0, "color": "#4a7fc0"}.merged({"me": true} if i == 0 else {"owner": "dev-%d" % i}))
	for i in 8:
		toks.append({"id": "g%d" % i, "name": "Goblin %d" % (i + 1), "art": "goblin", "c": i, "r": 3, "hp": 7, "hp_max": 7})
	toks.append({"id": "lurk", "name": "Lurker", "art": "goblin", "c": 9, "r": 3, "hide": true})
	ch.maps[0].tokens = toks
	net.fight = {}
	net.held = []

func _people(ch: Dictionary, t: Dictionary, me: String) -> void:
	var P = load("res://ui/moment_people.gd")
	crowd(ch, me)
	var party := ["Holt", "Eri", "Kas", "Wren", "Boro", "DM"]
	var gobs := range(1, 9).map(func(i): return "Goblin %d" % i)
	var ns := func() -> Array: return P.everyone(net).map(func(p): return p.n)
	eq("faces: every player (one away too), the DM, all eight enemies, never the one hidden by hand", ns.call(), party + gobs)
	net._dm = me
	ok("on the DM's screen it has none either: a heart goes to every phone", not "Lurker" in ns.call() and "Goblin 8" in ns.call(), ns.call())
	net._dm = "dev-dm"
	var f := Fight.start(ch.maps[0].tokens.filter(func(tk): return tk.id in ["p0", "g0", "g1", "lurk"]), me)
	net.fight = f
	eq("in a fight: its own creatures", ns.call(), party + ["Goblin 1", "Goblin 2"])
	Fight.entry(f, "g1")["conds"] = [{"n": "Hidden 17"}]
	eq("…not one that took the Hide action", ns.call(), party + ["Goblin 1"])
	Fight.entry(f, "g1")["conds"] = []
	ch.maps[0].tokens = ch.maps[0].tokens.filter(func(tk): return tk.id != "g1")
	eq("…nor one gone from the map unseen", ns.call(), party + ["Goblin 1"])
	net.combat_log = [{"id": "dn", "k": "down", "who": "Goblin 2"}]
	eq("…but one everybody saw go down", ns.call(), party + ["Goblin 1", "Goblin 2"])
	crowd(ch, me)

	eq("who did it, from the line's words", ["Longsword (Eri) → Goblin 2", "Goblin 2 → Eri", "Kas: Persuasion", "Goblin 12 → Kas", "Round 3", "Eriksson's Hammer → Kas"].map(func(x): return P.doer(x, party + gobs)),
		["Eri", "Goblin 2", "Kas", "", "", ""])
	eq("in words", [P.words({"text": "Hold my ale.", "people": ["Eri"], "way": "said"}), P.words({"text": "", "people": ["Eri", "Kas", "DM"], "way": "said"}), P.words({"text": "boom", "people": ["Eri", "Kas"], "way": "did"}),
		P.words({"text": "boom", "people": ["Eri"], "way": "did"}, "Eri"), P.words({"text": "boom"}), P.words({"text": "x", "people": [3, "", {"a": 1}], "way": 4})],
		["Eri said “Hold my ale.”", "Eri, Kas and DM said it", "Eri and Kas did it · boom", "boom", "boom", "x"])

	net.combat_log = [{"id": "a", "k": "hit", "from": "Longsword (Eri)", "to": "Goblin 2", "to_id": "g1", "monster": true, "taken": 7, "type": "slashing"},
		{"id": "b", "k": "heal", "who": "Kas", "to": "Holt", "what": "Cure Wounds", "n": 5, "got": 5, "to_dev": me}]
	Moments.open(self, t, net)
	await frames(8)
	eq("the card: who did the newest is lit, and Did", [lit(), card()._way], [["Kas"], "did"])
	press(card().find_child("Line1", true, false))
	await frames()
	eq("another line: its own", lit(), ["Eri"])
	press(card().find_child("LineNone", true, false))
	await frames()
	eq("something else: nobody yet, Said", [lit(), card()._way, "Who said it?" in labels(card())], [[], "said", true])
	press(face("Wren"))
	await frames()
	press(face("Goblin 8"))
	await frames()
	eq("a tap each: two lit", [lit(), "Wren and Goblin 8 said it" in labels(card())], [["Wren", "Goblin 8"], true])
	press(face("Goblin 8"))
	await frames()
	press(card().find_child("Line1", true, false))
	await frames()
	eq("a tap again: off; and once picked by hand another line leaves it", lit(), ["Wren"])
	card()._text.text = "Hold my ale."
	press(card().find_child("SaveMoment", true, false))
	await frames()
	var m: Dictionary = Moments.mine(net, "a")
	eq("saved with who and said", [m.get("people"), m.get("way"), m.get("text")], [["Wren"], "said", "Hold my ale."])
	var kept: Dictionary = PlayHistory.for_player(m)
	eq("…in a player's file too", [kept.get("people"), kept.get("way")], [["Wren"], "said"])
	net._guest_players = net._guest_players.filter(func(p): return p.name != "Wren")
	Moments.open(self, t, net, "a")
	await frames(8)
	eq("opened again: as it was, also when they've gone home", [lit(), card()._way], [["Wren"], "said"])
	press(card().find_child("Way_did", true, false))
	await frames()
	press(card().find_child("SaveMoment", true, false))
	await frames()
	eq("changed to Did: one heart still", [Moments.marks(net, "a").size(), Moments.mine(net, "a").get("way")], [1, "did"])
	crowd(ch, me)
	net.combat_log = net.combat_log.filter(func(e): return e.id == "a")

	# Room for all fourteen, on every shape of screen: every face whole in its box, or a slide away, over the words and Save.
	var was := [root.size, root.content_scale_size]
	for at in [Vector2i(412, 915), Vector2i(360, 740), Vector2i(915, 412), Vector2i(800, 360), Vector2i(1280, 800), Vector2i(800, 1280)]:
		root.size = at
		root.content_scale_size = at
		Moments.open(self, t, net)
		card()._text.grab_focus()
		await frames()
		for kb in [0.0, 200.0 if at.x > at.y else 300.0]:
			K.keyboard_fake = kb
			await frames(10)
			var c := card()
			var box: Rect2 = c._faces_sc.get_global_rect().grow(1.0)
			var cells: Array = c._faces.get_children().filter(func(x): return not x.is_queued_for_deletion())
			var whole: int = cells.filter(func(x): return box.encloses(x.get_global_rect())).size() if c._side.is_visible_in_tree() else 0
			var fits: bool = c._card.get_global_rect().position.y >= 0.0 and c._card.get_global_rect().end.y <= at.y - kb and c._text.get_global_rect().end.y <= at.y - kb
			ok("%dx%d, a keyboard %d high: the card is on the screen" % [at.x, at.y, int(kb)], fits, c._card.get_global_rect())
			if kb == 0.0:
				eq("…all 14 faces in sight", [cells.size(), whole], [14, 14])
				ok("…who said it only once", not card().find_child("WhoSmall", true, false).is_visible_in_tree())
			elif not c._side.is_visible_in_tree():
				var sm: Control = c.find_child("WhoSmall", true, false)
				ok("…no room for faces: who, beside Save", sm.is_visible_in_tree() and sm.text == "Eri did it" and sm.size.x > 60.0, [sm.text, sm.get_global_rect()])
			elif at.y > at.x:
				ok("…a row of faces at least", whole >= 5, whole)
			var over: Array = cells.filter(func(x): return x.size.x > 60.0 or x.get_global_rect().end.x > box.end.x)
			eq("…none past the edge", over.size(), 0)
		K.keyboard_fake = 0.0
		card().close()
		await frames()
	root.size = Vector2i(412, 915)
	root.content_scale_size = root.size
	for i in 60:
		ch.maps[0].tokens.append({"id": "x%d" % i, "name": "Skeleton %d" % i, "art": "skeleton", "c": i, "r": 5})
	Moments.open(self, t, net)
	await frames(10)
	var c2 := card()
	ok("74 of them: they slide in their own box, the card still on the screen", c2._faces.size.y > c2._faces_sc.size.y + 10.0 and c2._card.get_global_rect().position.y >= 0.0 and c2._card.get_global_rect().end.y <= 915.0, [c2._faces.size, c2._faces_sc.size, c2._card.get_global_rect()])
	c2.close()
	K.keyboard_fake = -1.0
	root.size = was[0]
	root.content_scale_size = was[1]

# ---------- 6. A natural 20 or 1 by itself (core/naturals.gd; the user's pick B, 2026-12-28) ----------
func nat(e: Dictionary) -> Array:
	return Naturals.of(net, e).map(func(x): return [x.by, x.n])

func _naturals(ch: Dictionary, t: Dictionary, me: String) -> void:
	crowd(ch, me)
	var hit := func(d: int, end := "", more := {}) -> Dictionary:
		return {"id": "h", "k": "hit", "from": "Longsword (Eri)", "to": "Goblin 2", "by_dev": "dev-1", "monster": true, "taken": 14, "type": "slashing",
			"rolls": CombatLog.clean_rolls([CombatLog.roll("to hit", "d20 (%d) + 5 = %d%s" % [d, d + 5, end]).merged({"d": d}), CombatLog.roll("damage", "2d8 (6, 5) + 3 = 14 slashing")])}.merged(more, true)
	eq("an attack's 20 and 1, not its 19; the d20 comes over the net", [nat(hit.call(20, "  natural 20!")), nat(hit.call(1, "  natural 1")), nat(hit.call(19))], [[["Eri", 20]], [["Eri", 1]], []])
	eq("Stroke of Luck made the 1 a hit: no cracked heart", nat(hit.call(2, "  natural 1")), [])
	var old: Dictionary = hit.call(20, "  natural 20!")
	for r in old.rolls:
		r.erase("d")
	eq("from an older app: its words", nat(old), [["Eri", 20]])
	old.rolls = [CombatLog.roll("", "Lucky: a natural 1 is rolled again"), CombatLog.roll("to hit", "d20 (10) + 5 = 15")]
	eq("…a rule that talks of a natural 1 isn't one, nor a 10", nat(old), [])
	eq("taken back: none", nat(hit.call(20, "", {"undone": true})), [])
	eq("the DM's dice: none", [nat(hit.call(20, "", {"by_dev": "dev-dm"})), nat({"k": "check", "who": "Goblin 1", "what": "Hide", "total": 26, "d": 20}),
		nat({"k": "hit", "from": "Goblin 1", "to": "Eri", "to_dev": "dev-1", "rolls": [CombatLog.roll("to hit", "d20 (20) + 4 = 24  natural 20!", "", false, true)]})], [[], [], []])
	eq("a player's save against a monster's spell, and a spell of another's", [nat({"k": "hit", "from": "Goblin 1", "to": "Kas", "to_dev": "dev-2", "save_roll": {"t": "DEX save d20 (1) + 2 = 3", "d": 1}}),
		nat({"k": "hit", "from": "Eri's Fireball", "to": "Kas", "to_dev": "dev-2", "by_dev": "dev-1", "save_roll": {"t": "x", "d": 20}})], [[["Kas", 1]], [["Kas", 20]]])
	eq("a check, one the DM asked for, a death save, initiative", [nat({"k": "check", "who": "Kas", "dev": "dev-2", "total": 4, "nat": 1}), nat({"k": "check", "who": "Kas", "dev": "dev-2", "total": 23, "d": 20, "ask": true}),
		nat({"k": "dsave", "who": "Kas", "dev": "dev-2", "d": 20}), nat({"k": "fight", "text": "Kas: initiative 22.", "nat": 20, "roller": "dev-2", "who": "Kas"})],
		[[["Kas", 1]], [["Kas", 20]], [["Kas", 20]], [["Kas", 20]]])
	eq("a check that came to 20 isn't one", nat({"k": "check", "who": "Kas", "dev": "dev-2", "total": 20, "nat": 0}), [])
	eq("somebody gone home: the line's name", nat(hit.call(20, "", {"by_dev": "dev-gone", "from": "Fire Bolt (Mira)"})), [["Mira", 20]])

	# In the History, as every device draws it: nothing of its own was sent.
	net.combat_log = [hit.call(20), {"id": "s", "k": "check", "who": "Kas", "what": "Stealth", "dev": "dev-2", "total": 4, "nat": 1},
		{"id": "p", "k": "check", "who": "Kas", "what": "Perception", "dev": "dev-2", "total": 14, "nat": 0},
		{"id": "z", "k": "check", "who": "Kas", "what": "Arcana", "dev": "dev-2", "total": 24, "nat": 20, "dm_only": true}]
	var mv: Control = load("res://ui/map_view.gd").new().setup(ch, t)
	root.add_child(mv)
	mv.size = Vector2(1200, 800)
	await frames()
	CombatLog.toggle(mv)
	await frames()
	var log_: Node = mv.get_node("CombatLog")
	var nats := func() -> Array: return log_.find_children("Natural*", "", true, false).filter(func(c): return not c.is_queued_for_deletion()).map(func(c): return labels(c))
	eq("under their lines, the newest first; not the DM's own line", nats.call(), ["Kas: natural 1", "Eri: natural 20"])
	eq("…and no line of their own", net.combat_log.size(), 4)
	Moments.put(net, "h", "right through the pot")
	log_.queue_free()
	await frames()
	CombatLog.toggle(mv)
	await frames()
	log_ = mv.get_node("CombatLog")
	ok("a heart tapped on it too: both", "Eri: natural 20 | Holt: right through the pot" in labels(log_), labels(log_))
	Moments.open(self, t, net, "h")
	await frames()
	ok("…and only the tapped one can be taken off", str(Moments.mine(net, "h").get("text", "")) == "right through the pot" and "Take the heart off" in labels(card()), labels(card()))
	card().close()
	mv.queue_free()
	await frames()

	# In the night's file, for the group's comic.
	eq("the file's line says whose, and which", PlayHistory.nat_of(net, net.combat_log[0]), [{"by": "Eri", "n": 20}])

func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(45.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))
	load("res://ui/dm_dock.gd").PREFS = dir.path_join("moments.cfg")
	var t: Dictionary = Themes.get_theme("obsidian")
	var ch: Dictionary = load("res://tests/help_out_check.gd").new().who("Holt", "2024", {"display": {"theme": "obsidian"}})
	var img := Image.create(400, 240, false, Image.FORMAT_RGB8)
	var pic := dir.path_join("moments-map.png")
	img.save_png(pic)
	ch["maps"] = [{"map": pic, "table": true, "named": true, "grid": {"x": 0.0, "y": 0.0, "w": 0.1, "h": 1.0 / 6, "across": 10, "down": 6, "feet": 5},
		"tokens": [{"id": "p1", "name": "Holt", "me": true, "c": 2, "r": 2}, {"id": "g1", "name": "Bandit", "art": "bandit", "c": 4, "r": 2, "hp": 4, "hp_max": 11}]}]
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.status = "At Morrow's table"
	net._dm = "dev-dm"
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(ch.maps[0])
	var me: String = net.my_id()
	net._guest_players = [{"name": "Morrow", "device": "Computer", "id": "dev-dm", "dm": true}, {"name": "Holt", "device": "Phone", "id": me}]
	net.combat_log = [
		{"id": "a", "k": "hit", "from": "Longsword (Holt)", "to": "Bandit", "to_id": "g1", "monster": true, "taken": 7, "type": "slashing", "hp": 4, "hp_max": 11},
		{"id": "b", "k": "heal", "who": "Eri", "to": "Holt", "what": "Cure Wounds", "n": 5, "got": 5, "to_dev": me},
		{"id": "c", "k": "check", "who": "Eri", "what": "Persuasion", "total": 24},
		{"id": "d", "k": "fight", "text": "Eri stabilized Kas.", "stab": true},
		{"id": "e", "k": "fight", "text": "Holt: 1 attack, moved 10 ft"},
		{"id": "f", "k": "check", "who": "Lurker", "what": "Stealth", "total": 21, "dm_only": true},
		{"id": "g", "k": "fx", "fx": "attack"},
		{"id": "h", "k": "hit", "from": "Fireball (Eri)", "to": "Holt", "area": true, "dmg": 20},
		{"id": "i", "k": "hit", "from": "Bandit", "to": "Holt", "taken": 3, "undone": true, "to_dev": me},
		{"id": "j", "k": "fight", "text": "Round 3"}]

	# ---------- 1. Which lines, and what a mark holds ----------
	var ids := func(l: Array): return l.map(func(e): return str(e.id))
	eq("a player picks from the latest three things somebody did: no secret roll, no effect, no burning area, no undone hit, no round", ids.call(Moments.latest(net)), ["d", "c", "b"])
	net._dm = me
	eq("the DM's own list has the secret roll", ids.call(Moments.latest(net)), ["f", "d", "c"])
	net.combat_log.append({"id": "k", "k": "fight", "text": "Bandit gets 3 HP back (regeneration)", "hp": 7, "hp_max": 11, "stab": true})
	var m1 := Moments.put(net, "k", "")
	eq("what the line said, never a creature's hit points", str(net.log_entry(m1).get("about", "")), "Bandit gets 3 HP back (regeneration)")
	var m2 := Moments.put(net, "f", "he hid in plain sight")
	eq("a heart on the DM's secret line stays the DM's", net.log_entry(m2).get("dm_only", false), true)
	eq("…and isn't in a player's file", PlayHistory.for_player(net.log_entry(m2)), {})
	net._dm = "dev-dm"
	net._out = []
	var m3 := Moments.put(net, "a", "right through\nthe soup pot", 12.0)
	var e3: Dictionary = net.log_entry(m3)
	eq("a mark: who, which line, the words on one line, how long it took", [e3.by, e3.dev, e3.of, e3.about, e3.text, e3.late], ["Holt", me, "a", "Longsword (Holt) → Bandit", "right through the soup pot", 12])
	ok("…its time is the tap's, not the end of the typing", absf(Time.get_unix_time_from_system() - 12.0 - float(e3.at)) < 2.0, e3.at)
	eq("everyone gets it", net._out.map(func(b): return JSON.parse_string(b.get_string_from_utf8())).map(func(m): return [m.t, m.e.k]), [["log", "mark"]])
	eq("the same line again: the same heart, new words", [Moments.put(net, "a", "x".repeat(400)), str(net.log_entry(m3).text).length()], [m3, Moments.TEXT_MAX])
	net.combat_log.append({"id": "eri1", "k": "mark", "by": "Eri", "dev": "dev-eri", "of": "a", "about": "", "text": "my favourite"})
	eq("somebody else's heart on it is their own", [Moments.marks(net, "a").size(), str(Moments.mine(net, "a").id)], [2, m3])
	var n1 := Moments.put(net, "", "a joke")
	var n2 := Moments.put(net, "", "another joke")
	ok("with no line: a new one each time", n1 != n2 and str(net.log_entry(n1).text) == "a joke", [n1, n2])
	var kept: Dictionary = PlayHistory.for_player(net.log_entry(m3))
	eq("a player's file keeps the words and the line it's about", [kept.get("k"), kept.get("of"), kept.get("by"), kept.get("about"), str(kept.get("text", "")).length()], ["mark", "a", "Holt", "Longsword (Holt) → Bandit", 160])
	eq("in words", CombatLog.words(net.log_entry(n1), t, false).slice(0, 2), ["Holt marked a moment", "a joke"])

	# ---------- Bloodied and Barely standing (core/hurt.gd) ----------
	var Hurt = load("res://core/hurt.gd")
	eq("half or fewer: Bloodied; a tenth or fewer: Barely standing; down: neither", [16, 15, 4, 3, 1, 0].map(func(h): return Hurt.word(h, 30)), ["", "Bloodied", "Bloodied", "Barely standing", "Barely standing", ""])
	eq("a small creature's last hit point: Barely standing too; one that has only one: as it is", [Hurt.word(1, 7), Hurt.word(2, 7), Hurt.word(1, 1)], ["Barely standing", "Bloodied", ""])
	eq("an odd 31: 15 is Bloodied, 16 isn't", [Hurt.word(16, 31), Hurt.word(15, 31)], ["", "Bloodied"])
	eq("how hard, for their size", [2, 3, 7, 8, 14, 15, 40].map(func(n): return Hurt.hard(n, 30)), ["light", "solid", "solid", "heavy", "heavy", "huge", "huge"])
	var b := {"k": "hit", "from": "Longsword (Holt)", "to": "Bandit", "monster": true, "taken": 7, "type": "slashing", "hp": 1, "hp_max": 11}
	eq("a player reads the word, never the numbers; the DM both", [CombatLog.words(b, t, false, true)[1], CombatLog.words(b, t, true, true)[1], CombatLog.words(b, t, false, false)[1]],
		["7 slashing · Barely standing", "7 slashing · HP 1/11 · Barely standing", "7 slashing"])
	eq("a miss, a hit undone, one that killed: no word", [{"taken": 0, "miss": true}, {"undone": true}, {"hp": 0, "dead": true}].any(func(x): return "standing" in CombatLog.words(b.merged(x, true), t, false, true)[1]), false)
	eq("after a heal too", CombatLog.words({"k": "heal", "who": "Eri", "to": "Kas", "what": "Cure Wounds", "n": 5, "got": 5, "hp": 9, "hp_max": 30, "to_dev": "k"}, t, false, true)[1], "+5 HP · HP 9/30 · Bloodied")

	# ---------- 2. The card ----------
	Moments.take_off(net, m3)
	eq("taken off", Moments.mine(net, "a"), {})
	net.combat_log = net.combat_log.filter(func(e): return e.id in ["a", "b", "c"])
	Moments.open(self, t, net)
	await frames()
	var c := card()
	ok("the card: the latest three and Something else, the newest picked", c != null and "Persuasion" in labels(c) and "Cure Wounds" in labels(c) and "Something else" in labels(c) and c._of == "c", labels(c))
	press(c.find_child("Line2", true, false))
	await frames()
	eq("a tap picks another", c._of, "a")
	c._text.text = "what a hit"
	c._text.text_changed.emit("what a hit")
	press(c.find_child("LineNone", true, false))
	press(c.find_child("Line2", true, false))
	await frames()
	eq("the words typed stay while choosing", c._text.text, "what a hit")
	c._text.grab_focus()
	K.keyboard_fake = 300.0
	await frames()
	ok("over the phone's keyboard", c._center.get_global_rect().end.y <= root.get_visible_rect().size.y - 299.0, c._center.get_global_rect())
	# A phone held sideways: less than half of its height is left over the keyboard (the review, 2026-12-24).
	var was := [root.size, root.content_scale_size]
	root.size = Vector2i(915, 412)
	root.content_scale_size = root.size  # as main.gd does when it's turned
	for kb in [0.0, 200.0, 215.0, 230.0]:
		K.keyboard_fake = kb
		await frames(8)
		var over: float = root.get_visible_rect().size.y - kb
		var seen := func(n: Control) -> bool: return n.is_visible_in_tree() and n.get_global_rect().position.y >= 0.0 and n.get_global_rect().end.y <= over
		ok("sideways, a keyboard %d high: the words and Save over it" % int(kb), seen.call(c._text) and seen.call(c.find_child("SaveMoment", true, false)), [c._text.get_global_rect(), c.find_child("SaveMoment", true, false).get_global_rect(), over])
		if kb > 215.0:
			continue  # no room for a line as well
		var pickd: Control = c.find_child("Line2", true, false)
		var box: Rect2 = c._scroll.get_global_rect()
		ok("…and the line it's about", seen.call(pickd) and box.grow(1.0).encloses(pickd.get_global_rect()), [pickd.get_global_rect(), box, c._scroll.scroll_vertical])
	K.keyboard_fake = 262.0
	await frames(8)
	ok("no room for a line: the words and Save alone, no title", not c._title.is_visible_in_tree() and not c._who.is_visible_in_tree() and c._scroll.size.y < 1.0 and c._card.get_global_rect().position.y >= 0.0 and c._card.get_global_rect().end.y <= 150.0,
		[c._title.is_visible_in_tree(), c._scroll.size, c._card.get_global_rect(), root.get_visible_rect()])
	root.size = Vector2i(412, 915)
	root.content_scale_size = root.size
	K.keyboard_fake = 300.0
	await frames(8)
	ok("upright: the title, every line and the note, over the keyboard", c._title.is_visible_in_tree() and c._who.is_visible_in_tree() and c._scroll.size.y >= c._pick.size.y - 1.0 and c._card.get_global_rect().end.y <= 616.0, [c._card.get_global_rect(), c._scroll.size, c._pick.size])
	root.size = was[0]
	root.content_scale_size = was[1]
	K.keyboard_fake = -1.0
	press(c.find_child("SaveMoment", true, false))
	await frames()
	ok("saved, and the card shut", card() == null and str(Moments.mine(net, "a").get("text", "")) == "what a hit", Moments.mine(net, "a"))
	Moments.open(self, t, net, "a")
	await frames()
	c = card()
	ok("the line's own heart again: its words, to change or take off", c._text.text == "what a hit" and not "Something else" in labels(c) and "Take the heart off" in labels(c), labels(c))
	press(c.find_child("HeartOff", true, false))
	await frames()
	eq("taken off from the card", Moments.mine(net, "a"), {})
	var many: int = net.combat_log.size()
	Moments.take_off(net, "cleared-away")
	eq("a heart the DM cleared away meanwhile: no empty line in its place", net.combat_log.size(), many)
	n1 = Moments.put(net, "", "a joke")
	Moments.open(self, t, net, "", n1)
	await frames()
	card()._text.text = "a better joke"
	press(card().find_child("SaveMoment", true, false))
	await frames()
	eq("one with no line, changed: still one", net.combat_log.filter(func(e): return e.k == "mark" and not e.get("undone", false)).map(func(e): return [e.id, e.text]), [[n1, "a better joke"]])

	# ---------- 3. The History ----------
	Moments.put(net, "a", "through the soup pot")
	net.combat_log.append({"id": "j2", "k": "fight", "text": "Round 4"})
	net.combat_log.append({"id": "sec", "k": "mark", "by": "Morrow", "dev": "dev-dm", "of": "c", "text": "the plot thickens", "dm_only": true})
	var mv: Control = load("res://ui/map_view.gd").new().setup(ch, t)
	root.add_child(mv)
	mv.size = Vector2(1200, 800)
	await frames()
	CombatLog.toggle(mv)
	await frames()
	var log_: Node = mv.get_node("CombatLog")
	ok("the words under their line, by whom; the lone one on its own row", "Holt: through the soup pot" in labels(log_) and "Holt marked a moment | a better joke" in labels(log_) and not "marked Longsword" in labels(log_), labels(log_))
	ok("the DM's secret heart isn't there", not "plot thickens" in labels(log_), labels(log_))
	eq("a heart on each action, none on a round", hearts(log_), 3)
	ok("Mark this moment at the top", log_.find_child("MarkNow", true, false) != null)
	press(log_.find_child("MarkNow", true, false))
	await frames()
	ok("…opens the card", card() != null)
	card().close()
	mv._table_menu()
	await frames()
	press(mv.find_child("MomentRow", true, false))
	await frames()
	ok("so does the table's menu, for when no fight is on", card() != null and not mv._table_open)
	card().close()
	mv.queue_free()
	await frames()

	# ---------- 4. The player's bar ----------
	var f := Fight.start(ch.maps[0].tokens, me)
	Fight.entry(f, "p1")["init"] = 15
	Fight.entry(f, "g1")["init"] = 9
	f["round"] = 1
	f["cur"] = "p1"
	net.fight = f
	for w in [412.0, 1200.0]:
		var tu: Control = load("res://ui/turn_ui.gd").new()
		root.add_child(tu)
		tu.size = Vector2(w, 900)
		tu.set_character(ch, "obsidian")
		tu.active = true
		f["cur"] = "p1"
		tu.mark_dirty()
		await frames(6)
		eq("%d wide, my turn: one heart, on my bar" % int(w), [hearts(tu), is_instance_valid(tu._strip) and hearts(tu._strip) == 1], [1, true])
		tu._folded = true
		tu.mark_dirty()
		await frames(6)
		eq("%d wide, folded: still there" % int(w), hearts(tu), 1)
		f["cur"] = "g1"
		tu.mark_dirty()
		await frames(6)
		eq("%d wide, another's turn: on the turn order" % int(w), [hearts(tu), hearts(tu._tracker)], [1, 1])
		press(tu._tracker.find_child("Heart*", true, false))
		await frames()
		ok("%d wide: a tap opens the card" % int(w), card() != null)
		if card() != null:
			card().close()
		net._dm = me
		tu.mark_dirty()
		await frames(6)
		eq("the DM's bar has none (theirs are in the History)", hearts(tu), 0)
		net._dm = "dev-dm"
		tu.queue_free()
		await frames()
	await _people(ch, t, me)
	await _naturals(ch, t, me)
	net.role = ""
	print("%d failed" % fails)
	quit(1 if fails else 0)
