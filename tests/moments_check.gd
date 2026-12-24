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
	net.role = ""
	print("%d failed" % fails)
	quit(1 if fails else 0)
