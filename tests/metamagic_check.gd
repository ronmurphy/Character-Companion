# Metamagic as a spell is cast (core/metamagic.gd, ui/empower.gd; SRD 5.1 p. 44, SRD 5.2 p. 66-67; the user's pick A,
# 2026-12-25): the buttons in the opened spell, what each option does, in each year's rules, and its points; Empowered
# after the damage, Seeking after a miss. Real casts from the sheet; every character is made in code.
# Run through tests/all.sh (metamagic), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Meta := preload("res://core/metamagic.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Clock := preload("res://core/clock.gd")
const HitCard := preload("res://ui/hit_card.gd")
const HealPick := preload("res://ui/heal_pick.gd")
const Themes := preload("res://ui/themes.gd")

class Disk:
	func save(_ch) -> void:
		pass

var fails := 0
var net
var Sub := GDScript.new()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got).left(900)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 6) -> void:
	for i in n:
		await process_frame

const ALL := ["Careful", "Distant", "Empowered", "Extended", "Heightened", "Quickened", "Seeking", "Subtle", "Transmuted", "Twinned"]

static func _pc(year: String, names := [], opts := ALL, lv := 10) -> Dictionary:
	return {"id": "pc" + year, "meta": {"rules": year}, "identity": {"name": "Eri"}, "classes": [{"name": "Sorcerer", "level": lv, "hitDie": 6, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 10}, "dex": {"base": 10}, "con": {"base": 10}, "int": {"base": 10}, "wis": {"base": 10}, "cha": {"base": 18}},
		"items": [], "spells": names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": "Sorcerer", "prepared": true}, true)),
		"features": opts.map(func(n): return {"name": "Metamagic Options: %s Spell" % n, "source": "Metamagic", "description": ""}), "modifiers": [],
		"resources": [{"name": "Sorcery Points", "max": 10, "used": 0, "reset": "long"}], "hp": {"base": 60}, "speeds": {"walk": 30}, "state": {},
		"spellSlots": {"standard": range(1, 10).map(func(k): return {"level": k, "max": 9, "used": 0})}}

static func _sent(n, t: String) -> Array:
	return n._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return {"attack": m.m.get("r"), "hit": {"to": m.get("to", ""), "h": m.m.get("h")}}.get(t, m.m) if m.get("m") is Dictionary else m)

func _sheet(ch: Dictionary) -> Node:
	net._guest_players = [{"name": "Eri", "id": net.my_id()}, {"name": "Holt", "id": "holtdev"}, {"name": "Pip", "id": "pipdev"}]
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "cols": 20, "rows": 20, "tokens": [{"id": "me1", "name": "Eri", "me": true, "c": 1, "r": 4, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 4, "r": 4, "hp": 90, "hp_max": 90, "ac": 12}, {"id": "b2", "name": "Kenny", "art": "bandit", "c": 4, "r": 5, "hp": 90, "hp_max": 90, "ac": 12},
		{"id": "p1", "name": "Holt", "c": 3, "r": 4, "owner": "holtdev"}, {"id": "p2", "name": "Pip", "c": 4, "r": 3, "owner": "pipdev"}]}]
	net.map_in = true
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg"
	net.fight = {}
	net.turn = {}
	net._buff_sent = {}
	net._out.clear()
	net.combat_log.clear()
	HitCard._judged.clear()
	var ss = Sub.new().setup(ch)
	ss.storage = Disk.new()
	root.add_child(ss)
	await _frames()
	return ss

func _bye(ss: Node) -> void:
	ss.queue_free()
	await _frames()

static func _idx(ss: Node, n: String) -> int:
	for j in ss.s.spells.size():
		if str(ss.s.spells[j].name) == n:
			return j
	return -1

static func _press(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

static func _text(n: Node) -> String:
	var out := ""
	if n is Label:
		out += n.text + "\n"
	for c in n.get_children():
		out += _text(c)
	return out

func _find(n: String) -> Control:
	return root.find_child(n, true, false) as Control

func _still() -> Control:
	for c in root.get_children():
		if c is Control and c.get("_modal") == true and not c.is_queued_for_deletion():
			return c
	return null

static func _left(ch: Dictionary) -> int:
	return int(Meta.points(ch).left)

# A cast with these options. answers: what its questions are answered, in turn. emp: "keep", or how many dice's button
# to press on Empowered's card. {sent (to the DM), hits (to players), said, asks, cost, slots, emp (its card's words)}.
func _cast(ss: Node, n: String, meta: Array, lv := 0, answers := [], emp := "keep") -> Dictionary:
	net._out.clear()
	ss.said = ""
	ss.asks = []
	ss.answers = answers.duplicate()
	var i := _idx(ss, n)
	var own := int(ss.s.spells[i].level)
	var was := _left(ss.ch)
	var used: int = ss.ch.spellSlots.standard.reduce(func(a, x): return a + int(x.used), 0)
	ss._cast(i, lv if lv > 0 else (own if own > 0 else -1), false, false, false, meta)
	var asked := ""
	for k in 60:
		await process_frame
		var p := _still()
		if p != null and p._cast != null:
			await _frames(3)
			_press(p._cast)
		for w in root.get_children():
			if w.get_script() == HealPick and not w.is_queued_for_deletion():  # "Who is it for?": you, then the players near, as many as it lets you
				ss.asks.append(["who", w._reach, w._most])
				w._finish({"to": w._targets.filter(func(x): return str(x.kind) in ["me", "player"]).slice(0, w._most)})
		var e := _find("Empower")
		if e != null and not e.is_queued_for_deletion():
			asked += _text(e)
			_press(_find("EmpowerKeep" if emp == "keep" else "EmpowerRoll"))
			await _frames(2)
	return {"buffs": _sent(net, "buff"), "sent": _sent(net, "attack"), "hits": _sent(net, "hit"), "said": ss.said, "asks": ss.asks, "cost": was - _left(ss.ch), "emp": asked,
		"slots": ss.ch.spellSlots.standard.reduce(func(a, x): return a + int(x.used), 0) - used}

func _of(l: Array, who: String) -> Dictionary:
	for r in l:
		if str(r.get("to", "")) == who or str((r.get("h", {}) as Dictionary).get("to", "")) == who:
			return r
	return {}

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nvar asks := []\nvar answers := []\nvar more := [{\"id\": \"b2\", \"name\": \"Kenny\"}]\n" \
		+ "func _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\tasks.append([\"aim\", reach_ft])\n\treturn \" → Sorrel\"\n" \
		+ "func _aim_more(what: String, reach_ft: int, most: int, text: String, leap := false) -> Dictionary:\n\tasks.append([\"more\", reach_ft, most])\n\treturn {\"to\": more.duplicate(true)}\n" \
		+ "func _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"\", hint := \"\") -> String:\n\tasks.append([ask, picks, words])\n\treturn str(answers.pop_front()) if answers.size() else str(picks[0])\n" \
		+ "var typed := []\nfunc _real_dice(dice: String, bonus: int, title: String, note := \"\") -> Array:\n\tif typed.is_empty():\n\t\treturn []\n\tasks.append([\"dice\", dice, title])\n\tvar n := int(typed.pop_front())\n\treturn [\"%s (yours: %d) = %d\" % [dice, n, n], n] if n > 0 else []\n" \
		+ "var hits := []\nfunc _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\treturn hits.pop_front() if hits.size() else await super(bonus, title, a)\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n"
	if Sub.reload() != OK:
		ok("the sheet stand-in reads", false)
	_rules()
	await _buttons()
	await _saves()
	await _changes()
	await _twinned()
	await _empowered()
	await _seeking()
	await _review()
	await _review_hits()
	print("metamagic: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(0 if fails == 0 else 1)

# ---------- which spell each goes on, and its points ----------
func _rules() -> void:
	var c14 := _pc("2014")
	var c24 := _pc("2024")
	ok("2014 has no Transmuted or Seeking; Empowered has no button", Meta.known(c14) == ["Careful", "Distant", "Extended", "Heightened", "Quickened", "Subtle", "Twinned"] and Meta.known(c24) == Meta.NAMES, [Meta.known(c14), Meta.known(c24)])
	ok("only what the sheet has, and only with a Sorcery Points counter", Meta.known(_pc("2024", [], ["Careful"])) == ["Careful"] and Meta.known(_pc("2024").merged({"resources": []}, true)) == [])
	ok("Heightened: 3 points in 2014, 2 in 2024; Twinned: the spell's level in 2014 (a cantrip 1), 1 in 2024",
		[Meta.cost(c14, "Heightened", 3), Meta.cost(c24, "Heightened", 3), Meta.cost(c14, "Twinned", 3), Meta.cost(c14, "Twinned", 0), Meta.cost(c24, "Twinned", 3)] == [3, 2, 3, 1, 1])
	var fits := func(ch: Dictionary, y: String, opt: String, names: Array, lv := 0) -> Array:
		return names.filter(func(n):
			var sp := SrdSpells.find(n, y)
			return Meta.why_not(ch, sp, opt, maxi(lv, int(sp.level))) == "")
	for y in ["2014", "2024"]:
		var ch: Dictionary = c14 if y == "2014" else c24
		ok("%s Careful and Heightened: spells others save against" % y, fits.call(ch, y, "Careful", ["Fireball", "Hold Person", "Fire Bolt", "Web", "Haste"]) == ["Fireball", "Web"]
			and fits.call(ch, y, "Heightened", ["Fireball", "Hold Person", "Fire Bolt", "Web", "Haste"]) == ["Fireball", "Hold Person", "Web"],
			[fits.call(ch, y, "Careful", ["Fireball", "Hold Person", "Fire Bolt", "Web", "Haste"]), fits.call(ch, y, "Heightened", ["Fireball", "Hold Person", "Fire Bolt", "Web", "Haste"])])
		ok("%s Distant: feet or a touch, not your own" % y, fits.call(ch, y, "Distant", ["Fireball", "Shocking Grasp", "Burning Hands", "Shield"]) == ["Fireball", "Shocking Grasp"])
		ok("%s Extended: a minute or longer, less than a day" % y, fits.call(ch, y, "Extended", ["Fireball", "Haste", "Mage Armor", "Shield"]) == ["Haste", "Mage Armor"])
		ok("%s Quickened: 1 action" % y, fits.call(ch, y, "Quickened", ["Fireball", "Misty Step", "Shield"]) == ["Fireball"])
	ok("2014 Twinned: one creature only at the level it's cast", fits.call(c14, "2014", "Twinned", ["Fire Bolt", "Haste", "Hold Person", "Polymorph", "Disintegrate", "Magic Missile", "Scorching Ray", "Fireball", "Blur", "Acid Splash", "Chain Lightning"])
		== ["Fire Bolt", "Haste", "Hold Person", "Polymorph", "Disintegrate"], fits.call(c14, "2014", "Twinned", ["Fire Bolt", "Haste", "Hold Person", "Polymorph", "Disintegrate", "Magic Missile", "Scorching Ray", "Fireball", "Blur", "Acid Splash", "Chain Lightning"]))
	var one := ["Tongues", "Power Word Kill", "Message", "Lesser Restoration", "Revivify", "True Polymorph", "Dispel Magic"]
	ok("…one creature, though it has no attack, save or healing (the review, 2026-12-26)", fits.call(c14, "2014", "Twinned", one) == one, fits.call(c14, "2014", "Twinned", one))
	var none := ["Light", "Wall of Stone", "Spiritual Weapon", "Heat Metal", "Knock", "Mage Hand", "Telekinesis", "Enthrall", "Astral Projection", "Water Breathing", "Animal Shapes", "Plane Shift"]
	ok("…not an object, a place, a thing it makes, or several", fits.call(c14, "2014", "Twinned", none) == [], fits.call(c14, "2014", "Twinned", none))
	var own := {"name": "Grave Hush", "level": 1, "range": {"origin": "Ranged", "feet": 60}, "description": "A creature of your choice within range can't speak above a whisper."}
	ok("…a spell the free rules haven't got: by its own words", Meta.why_not(c14, own, "Twinned", 1) == "" and Meta.why_not(c14, own.merged({"description": "A door you can see within range shuts."}, true), "Twinned", 1) != "")
	ok("…Hold Person with a 3rd-level slot takes two: not then", fits.call(c14, "2014", "Twinned", ["Hold Person", "Haste"], 4) == ["Haste"])
	ok("2024 Twinned: a higher slot takes one more", fits.call(c24, "2024", "Twinned", ["Charm Person", "Hold Person", "Fly", "Invisibility", "Fire Bolt", "Haste", "Fireball", "Magic Missile"]) == ["Charm Person", "Hold Person", "Fly", "Invisibility"],
		fits.call(c24, "2024", "Twinned", ["Charm Person", "Hold Person", "Fly", "Invisibility", "Fire Bolt", "Haste", "Fireball", "Magic Missile"]))
	ok("Transmuted: the six types", fits.call(c24, "2024", "Transmuted", ["Fireball", "Ice Storm", "Magic Missile", "Disintegrate", "Lightning Bolt"]) == ["Fireball", "Ice Storm", "Lightning Bolt"])
	var orb := SrdSpells.find("Chromatic Orb", "2024").duplicate(true)
	orb.damage = {"dice": "3d8", "type": "acid"}
	ok("…not Chromatic Orb, whose type is picked at the cast, whatever the sheet's own copy says", fits.call(c24, "2024", "Transmuted", ["Chromatic Orb", "Sorcerous Burst"]) == [] and Meta.why_not(c24, orb, "Transmuted", 1).begins_with("You pick its damage type"), Meta.why_not(c24, orb, "Transmuted", 1))
	ok("…Prismatic Spray: any of its five rays", Meta.changes(c24, SrdSpells.find("Prismatic Spray", "2024")) == ["fire", "acid", "lightning", "poison", "cold"] and Meta.why_not(c24, SrdSpells.find("Prismatic Wall", "2024"), "Transmuted", 9) == "", Meta.changes(c24, SrdSpells.find("Prismatic Spray", "2024")))
	# One on a spell; two in 2024 while Innate Sorcery is on (Sorcery Incarnate, 7).
	var fb := SrdSpells.find("Fireball", "2024")
	ok("one option on a spell", Meta.stop(c24, fb, ["Careful", "Heightened"], 3).begins_with("One Metamagic option") and Meta.stop(c24, fb, ["Careful"], 3) == "")
	c24.state["effects"] = {}
	var inn := _pc("2024")
	load("res://core/effects.gd").set_on(inn, "Innate Sorcery", true) if load("res://core/effects.gd").has_method("set_on") else null
	if Meta.most(inn) == 1:
		inn.resources.append({"name": "Innate Sorcery", "max": 2, "used": 0, "reset": "long"})
		for f in ["switch", "toggle", "turn_on", "start"]:
			if load("res://core/effects.gd").has_method(f):
				load("res://core/effects.gd").call(f, inn, "Innate Sorcery", true)
				break
	ok("Sorcery Incarnate, with Innate Sorcery on: two", Meta.most(inn) == 2 and Meta.stop(inn, fb, ["Careful", "Heightened"], 3) == "" and Meta.stop(inn, fb, ["Careful", "Heightened", "Subtle"], 3).begins_with("Two"), inn.state)
	c14.resources[0].used = 8
	ok("too few points: said", Meta.stop(c14, SrdSpells.find("Fireball", "2014"), ["Heightened"], 3) == "It takes 3 sorcery points: you have 2. A long rest brings them back.", Meta.stop(c14, SrdSpells.find("Fireball", "2014"), ["Heightened"], 3))
	ok("twice as long, a day at most", [Meta.longer("Concentration, up to 1 minute"), Meta.longer("8 hours"), Meta.longer("Up to 1 hour")] == ["Concentration, up to 2 minutes", "16 hours", "Up to 2 hours"], [Meta.longer("Concentration, up to 1 minute"), Meta.longer("8 hours")])
	var d := Meta.dice_in("8d6 (6, 1, 4, 2, 5, 1, 3, 2) + 3 = 27")
	ok("a damage roll read back, and two of its dice rolled again", d.vals == [6, 1, 4, 2, 5, 1, 3, 2] and d.plus == 3 and Meta.again("8d6 (6, 1, 4, 2, 5, 1, 3, 2) + 3 = 27", {1: 6, 5: 2}) == ["8d6 (6, 6, 4, 2, 5, 2, 3, 2) + 3 = 33", 33], d)
	ok("the low dice first, none at its average or better", Meta.worst([6, 1, 4, 2, 5, 1, 3, 2], 6, 4) == [1, 5, 3, 7] and Meta.worst([4, 5, 6], 6, 4) == [])

# ---------- the opened spell ----------
func _buttons() -> void:
	var ch := _pc("2024", ["Fireball", "Fire Bolt", "Hold Person"], ["Careful", "Heightened", "Twinned"])
	ch.resources[0].used = 3
	var ss = await _sheet(ch)
	var row: Control = ss._spell_open(_idx(ss, "Fireball"))
	root.add_child(row)
	ok("the opened spell: METAMAGIC, the points, a button each with its price", _text(row).contains("METAMAGIC\n7 of 10 points\nCareful · 1\nHeightened · 2\nTwinned · 1\n"), _text(row))
	ok("…nothing said or lit yet", row.find_child("MetaSaid", true, false) == null)
	_press(row.find_child("Meta_Twinned", true, false))
	row.free()
	row = ss._spell_open(_idx(ss, "Fireball"))
	root.add_child(row)
	ok("a grey one tapped: why not, and nothing lit", _text(row).contains("Twinned is for a spell that takes one more creature") and ss._meta_picks(ss.s.spells[_idx(ss, "Fireball")]) == [], _text(row))
	_press(row.find_child("Meta_Careful", true, false))
	_press(row.find_child("Meta_Heightened", true, false))
	row.free()
	row = ss._spell_open(_idx(ss, "Fireball"))
	root.add_child(row)
	ok("one at a time: Heightened in Careful's place, what it does, and what's next", ss._meta_picks(ss.s.spells[_idx(ss, "Fireball")]) == ["Heightened"] and _text(row).contains("Heightened: one target rolls its saves with disadvantage. Now tap a level to cast it."), _text(row))
	row.free()
	row = ss._spell_open(_idx(ss, "Hold Person"))
	ok("another spell opened: nothing lit on it", ss._meta_picks(ss.s.spells[_idx(ss, "Hold Person")]) == [] and row.find_child("MetaCast", true, false) == null)
	row.free()
	# Its own cast lights it off, and pays.
	net._out.clear()
	ss.answers = ["b2"]
	ss._cast_meta(_idx(ss, "Fireball"), 3)
	for k in 30:
		await process_frame
		if _still() != null and _still()._cast != null:
			_press(_still()._cast)
	ok("cast from there: 2 points, and it's lit no more", _left(ch) == 5 and ss._meta_on.is_empty() and _sent(net, "attack").size() == 2, [_left(ch), ss._meta_on])
	# The quick Cast stays plain.
	ss._meta_on = {"of": load("res://core/materials.gd").key(ss.s.spells[_idx(ss, "Fireball")]), "picks": ["Heightened"], "why": ""}
	ss._quick_cast(_idx(ss, "Fireball"))
	for k in 30:
		await process_frame
		if _still() != null and _still()._cast != null:
			_press(_still()._cast)
	ok("the row's quick Cast: a plain cast", _left(ch) == 5)
	var none: Node = await _sheet(_pc("2024", ["Fireball"], []))
	ok("a sorcerer with none, or another class: no row", none._meta_box(0) == null)
	await _bye(none)
	await _bye(ss)

# ---------- Careful and Heightened ----------
func _saves() -> void:
	for y in ["2014", "2024"]:
		var ch := _pc(y, ["Fireball", "Hold Person", "Hypnotic Pattern"])
		var ss = await _sheet(ch)
		var r := await _cast(ss, "Fireball", ["Careful"], 0, ["p1", "done"])
		var holt := _of(r.hits, "Holt")
		if holt.is_empty():
			for h in r.hits:
				if h.to == "holtdev":
					holt = h
		ok("%s Careful: up to 4 (Charisma +4) of the players in it, asked; 1 point, one slot" % y, str(r.asks[0][0]).contains("Careful") and (r.asks[0][1] as Array).has("p1") and r.cost == 1 and r.slots == 1, r)
		if y == "2014":
			ok("2014 …the one picked succeeds, for half; the other saves as ever", holt.h.get("save_by", "") == "Careful Spell" and holt.h.half == true and r.hits.size() == 3 and r.hits.filter(func(h): return h.to == "pipdev" and not h.h.has("save_by")).size() == 1, r.hits)
		else:
			ok("2024 …the one picked takes nothing; the other saves as ever", r.hits.size() == 2 and r.hits.all(func(h): return h.to != "holtdev" and not h.h.has("save_by")), r.hits)
		ok("%s …said: who, and what's left" % y, r.said.contains("Careful Spell: Holt: the save succeeds" + (", for half" if y == "2014" else "")) and r.said.contains("1 sorcery point spent, 9 left"), r.said)
		r = await _cast(ss, "Fireball", ["Careful"], 0, ["done"])
		ok("%s …nobody picked: no point" % y, r.cost == 0 and r.said.contains("no point is spent") and r.hits.size() == 3, r)
		r = await _cast(ss, "Fireball", ["Careful"], 0, [""])
		ok("%s …closed: not cast" % y, r.cost == 0 and r.slots == 0 and r.sent.is_empty(), r)
		# Heightened: one of them.
		ch.resources[0].used = 0
		r = await _cast(ss, "Fireball", ["Heightened"], 0, ["b2"])
		ok("%s Heightened: which one, of all it's on; only theirs" % y, r.asks.size() == 1 and r.asks[0][1].size() == 5 and _of(r.sent, "Kenny").get("heavy", false) == true and not _of(r.sent, "Sorrel").has("heavy") and r.hits.all(func(h): return not h.h.has("heavy")), r)
		ok("%s …%d points" % [y, 3 if y == "2014" else 2], r.cost == (3 if y == "2014" else 2), r.cost)
		var edge := SaveEdge.at(null, ch.maps[0].tokens[2], "dex", SaveEdge.how_of(_of(r.sent, "Kenny")))
		ok("%s …the DM's card: disadvantage, Heightened Spell" % y, int(edge.mode) == -1 and SaveEdge.said(edge) == "disadvantage: Heightened Spell", edge)
		r = await _cast(ss, "Fireball", ["Heightened"], 0, ["p1"])
		ok("%s …a player's: on their own device" % y, r.hits.filter(func(h): return h.to == "holtdev" and h.h.get("heavy", false) == true).size() == 1 and net.save_more("dex", {"heavy": true}).dis == ["Heightened Spell"], r.hits)
		r = await _cast(ss, "Hold Person", ["Heightened"])
		var again := str(r.sent[0].get("cond_again", ""))
		ok("%s Hold Person: its one target, not asked%s" % [y, "" if y == "2014" else "; the later saves too"], r.sent.size() == 1 and r.sent[0].heavy == true and r.asks.filter(func(a): return str(a[0]).contains("disadvantage")).is_empty()
			and (again.ends_with(", disadvantage") if y == "2024" and again != "" else not again.contains("disadvantage")), r)
		await _bye(ss)
	# The player's own device: Careful's save is made with nothing asked, for half.
	var me := _pc("2014")
	net.ch = me
	net.role = "guest"
	var hp := int(load("res://core/engine.gd").compute(me).hitPoints.current)
	var h := {"id": "cf1", "from": "Eri's Fireball", "attack": "Fireball", "dmg": 20, "type": "fire", "save_ab": "dex", "dc": 30, "half": true, "save_by": "Careful Spell"}
	net.take_hit(h)
	ok("Careful on their device: made against DC 30, half of 20", h.save_made == true and str(h.save_said) == "DEX save: succeeds, Careful Spell" and int(load("res://core/engine.gd").compute(me).hitPoints.current) == hp - 10, h)

# ---------- Distant, Extended, Subtle, Transmuted ----------
func _changes() -> void:
	var ch := _pc("2024", ["Fire Bolt", "Shocking Grasp", "Ray of Frost", "Haste", "Mage Armor", "Fireball", "Ice Storm", "Scorching Ray", "Blur"])
	var ss = await _sheet(ch)
	var r := await _cast(ss, "Fire Bolt", ["Distant"])
	ok("Distant: Fire Bolt reaches 240 ft; 1 point on a cantrip", r.asks[0] == ["aim", 240] and r.cost == 1, r)
	r = await _cast(ss, "Shocking Grasp", ["Distant"])
	ok("…a touch: 30 ft", r.asks[0] == ["aim", 30], r.asks)
	r = await _cast(ss, "Fire Bolt", [])
	ok("…a plain cast after it: 120 ft, no point", r.asks[0] == ["aim", 120] and r.cost == 0, r)
	r = await _cast(ss, "Blur", ["Extended"])
	ok("Extended: Blur for 2 minutes on the clock", Play.concentration(ch) == "Blur" and Play.spell_secs(ch, "Blur") == 120 and Clock.running(ch).any(func(x): return x.what == "conc" and int(x.s) == 120), [ch.state, Play.spell_secs(ch, "Blur")])
	ok("…2024: advantage on the saves to keep it", "Extended Spell" in Play.concentration_adv(ch))
	r = await _cast(ss, "Blur", [])
	ok("…cast again plain: 1 minute, no advantage", Play.spell_secs(ch, "Blur") == 60 and not ("Extended Spell" in Play.concentration_adv(ch)) and not ch.state.has("extended"), ch.state)
	r = await _cast(ss, "Mage Armor", ["Extended"])
	ok("…Mage Armor: 16 hours", ItemPlay.records(ch).any(func(x): return str(x.name) == "Mage Armor" and is_equal_approx(float(x.get("hours", 0)), 16.0)), ItemPlay.records(ch))
	ch.resources[0].used = 0
	r = await _cast(ss, "Fireball", ["Transmuted"], 0, ["cold"])
	ok("Transmuted: Fireball's fire is cold for everyone in it", r.sent.all(func(x): return x.type == "cold") and r.hits.all(func(x): return x.h.type == "cold") and r.cost == 1 and r.asks[0][1] == ["acid", "cold", "lightning", "poison", "thunder"], r)
	r = await _cast(ss, "Fireball", ["Transmuted"], 0, [""])
	ok("…closed: not cast", r.slots == 0 and r.cost == 0 and r.sent.is_empty(), r)
	r = await _cast(ss, "Ice Storm", ["Transmuted"], 0, ["thunder"])
	ok("…Ice Storm: its cold, not its bludgeoning", r.sent.size() == 2 and r.sent[0].type == "bludgeoning" and r.sent[0].type2 == "thunder", r.sent)
	r = await _cast(ss, "Fireball", [])
	ok("…the next Fireball: fire", r.sent.all(func(x): return x.type == "fire"), r.sent)
	r = await _cast(ss, "Fireball", ["Subtle"])
	ok("Subtle: 1 point, and said", r.cost == 1 and r.said.contains("Subtle Spell: no words or gestures"), r)
	r = await _cast(ss, "Fireball", ["Quickened"])
	ok("Quickened from here: 2 points, said once", r.cost == 2 and r.said.count("Quickened Spell") == 1 and not r.said.contains("spent, "), r)
	# Given back with the slot.
	var was := _left(ch)
	var spent := {"key": "slot:3", "level": 3, "quick": {"key": Meta.points(ch).key, "n": 2}, "meta": {"key": Meta.points(ch).key, "n": 1}}
	var said := Play.unspend(ch, spent)
	ok("a cast taken back: every point too", _left(ch) == was + 3 and said.ends_with("and 3 sorcery points"), [said, _left(ch), was])
	await _bye(ss)

# ---------- Twinned ----------
func _twinned() -> void:
	var ch := _pc("2014", ["Fire Bolt", "Disintegrate", "Hold Person", "Ray of Enfeeblement"])
	var ss = await _sheet(ch)
	var r := {}
	for k in 8:  # (a natural 1 isn't sent)
		ch.resources[0].used = 0
		r = await _cast(ss, "Fire Bolt", ["Twinned"])
		if r.sent.size() == 2:
			break
	var both: Array = r.sent
	ok("2014 Twinned Fire Bolt: the second its own roll and damage; a cantrip 1 point", both.size() == 2 and both[0].to == "Sorrel" and both[1].to == "Kenny" and both.all(func(x): return x.has("roll") and (str(x.rolls).contains("damage 2d10") or str(x.rolls).contains("damage 4d10"))) and r.cost == 1, r)
	ch.resources[0].used = 0
	r = await _cast(ss, "Disintegrate", ["Twinned"])
	ok("…Disintegrate: the same damage, a save each; 6 points", r.sent.size() == 2 and r.sent.map(func(x): return x.to) == ["Sorrel", "Kenny"] and r.sent[0].dmg == r.sent[1].dmg and r.sent.all(func(x): return x.save_ab == "dex") and r.cost == 6 and r.slots == 1, r)
	ch.resources[0].used = 0
	r = await _cast(ss, "Hold Person", ["Twinned"])
	ok("…Hold Person at level 2: two of them; 2 points", r.asks.has(["more", 60, 2]) and r.sent.size() == 2 and r.cost == 2, r)
	ch.resources[0].used = 0
	ss.more = []
	for n in ["Fire Bolt", "Hold Person"]:
		r = await _cast(ss, n, ["Twinned"])
		ok("…%s with no second one picked: no point" % n, r.cost == 0 and r.said.contains("Twinned Spell: no second creature picked, so no point is spent"), r)
	ss.more = [{"id": "b2", "name": "Kenny"}]
	r = await _cast(ss, "Hold Person", ["Twinned"], 3)
	ok("…at level 3 it takes two itself: said, not cast", r.sent.is_empty() and r.slots == 0 and r.said.contains("more than one creature at level 3"), r)
	await _bye(ss)
	ch = _pc("2014", ["Haste", "Cure Wounds"])
	ss = await _sheet(ch)
	r = await _cast(ss, "Haste", ["Twinned"])
	ok("…Haste: two of you, 3 points", r.asks[0] == ["who", 30, 2] and r.cost == 3 and r.slots == 1 and Play.concentration(ch) == "Haste" and r.buffs.size() == 1 and not r.said.contains("Tell the DM who"), r)
	net._guest_players = []
	r = await _cast(ss, "Haste", ["Twinned"])
	net._guest_players = [{"name": "Holt", "id": "holtdev"}]
	ok("…on you alone: no point", r.cost == 0 and r.slots == 1 and r.said.contains("no second creature picked"), r)
	r = await _cast(ss, "Cure Wounds", ["Twinned"])
	ok("…Cure Wounds: two of you, 1 point", r.asks[0] == ["who", 5, 2] and r.cost == 1, r)
	r = await _cast(ss, "Cure Wounds", ["Distant"])
	ok("…Distant: 30 ft, one of you", r.asks[0] == ["who", 30, 1] and r.cost == 1, r)
	r = await _cast(ss, "Haste", ["Extended"])
	ok("…Extended Haste: 2 minutes on their sheet too", ItemPlay.records(ch).any(func(x): return str(x.name) == "Haste" and is_equal_approx(float(x.get("hours", 0)), 2.0 / 60.0)), ItemPlay.records(ch))
	await _bye(ss)
	ch = _pc("2024", ["Hold Person", "Fly", "Fire Bolt"])
	ss = await _sheet(ch)
	r = await _cast(ss, "Fly", ["Twinned"])
	ok("2024 Twinned Fly: two of you; 1 point", r.asks[0] == ["who", 5, 2] and r.cost == 1, r)
	r = await _cast(ss, "Hold Person", ["Twinned"])
	ok("2024 Twinned: Hold Person with a level 2 slot takes two; 1 point", r.asks.has(["more", 60, 2]) and r.sent.size() == 2 and r.cost == 1, r)
	r = await _cast(ss, "Hold Person", ["Twinned"], 3)
	ok("…with a level 3 slot, three", r.asks.has(["more", 60, 3]), r.asks)
	r = await _cast(ss, "Fire Bolt", ["Twinned"])
	ok("…not Fire Bolt: said, not cast", r.sent.is_empty() and r.cost == 0 and r.said.contains("Twinned is for a spell"), r)
	await _bye(ss)

# ---------- Empowered: after the damage ----------
func _empowered() -> void:
	var ch := _pc("2024", ["Fireball", "Magic Missile", "Scorching Ray", "Fire Bolt"], ["Empowered"])
	var ss = await _sheet(ch)
	ok("Empowered alone: no row of buttons", ss._meta_box(0) == null)
	var r := {}
	for k in 4:  # (not asked when all eight dice are 4 or better: one Fireball in 256)
		r = await _cast(ss, "Fireball", [])
		if r.emp != "":
			break
	ok("the dice asked about after the roll, the total to keep", r.emp.contains("Fireball: ") and r.emp.contains("Empowered Spell: tap up to 4 dice to roll again. The new numbers count.") and r.emp.contains("Keep "), r.emp)
	ok("…kept: no point", r.cost == 0 and r.sent.size() == 2, r)
	for k in 4:
		r = await _cast(ss, "Fireball", [], 0, [], "roll")
		if r.emp != "":
			break
	var line := ""
	for x in r.sent[0].rolls:
		line = str(x.t) if str(x.t).begins_with("damage") else line
	var d := Meta.dice_in(line.trim_prefix("damage "))
	ok("…rolled again: 1 point, the same new total for everyone, its dice add up", r.cost == 1 and r.said.contains("Empowered Spell: ") and r.said.contains("rolled again") and not d.is_empty() and d.vals.size() == 8
		and d.vals.reduce(func(a, b): return a + b, 0) == int(r.sent[0].dmg) and r.sent[0].dmg == r.sent[1].dmg and r.hits.all(func(h): return int(h.h.dmg) == int(r.sent[0].dmg)), [r, line])
	# Your own dice: asked with the total only, then all of them typed anew.
	ch.resources[0].used = 0
	ss.typed = [20, 31]
	r = await _cast(ss, "Fireball", [], 0, [], "roll")
	ok("your own dice: the new total typed counts for everyone; 1 point", r.emp.contains("roll up to 4 of your dice again") and r.asks[-1] == ["dice", "8d6", "Fireball, Empowered"] and r.cost == 1 and r.sent.all(func(x): return int(x.dmg) == 31) and r.said.contains("31, not 20"), r)
	ss.typed = [20, 0]
	r = await _cast(ss, "Fireball", [], 0, [], "roll")
	ok("…its pad closed: the first total, no point", r.cost == 0 and r.sent.all(func(x): return int(x.dmg) == 20), r)
	ss.typed = [48]
	r = await _cast(ss, "Fireball", [], 0, [], "roll")
	ok("…all sixes: not asked", r.emp == "" and r.cost == 0, r)
	for k in 6:
		ch.resources[0].used = 0
		r = await _cast(ss, "Magic Missile", [], 0, [], "roll")
		if r.cost > 0:
			break
	ok("Magic Missile: any of its darts for 1 point", r.cost == 1 and r.emp.contains("Dart 1") and r.emp.contains("Dart 3"), r)
	for k in 8:
		ch.resources[0].used = 0
		r = await _cast(ss, "Scorching Ray", [], 0, [], "roll")
		if r.cost > 0 and r.sent.size() == 3:
			break
	ok("Scorching Ray: a point for each ray, one to start with; what's sent has the new dice", r.cost == 1 and r.emp.contains("Ray 1") and r.emp.contains("tap up to 4 dice in a ray to roll again, 1 point for each ray") and r.sent.all(func(x):
		var t := ""
		for y in x.rolls:
			t = str(y.t) if str(y.t).begins_with("damage") else t
		return Meta.dice_in(t.trim_prefix("damage ")).vals.reduce(func(a, b): return a + b, 0) == int(x.dmg)), r)
	# (Every attack has an id since 2026-12-26: the one its point waits on.)
	var logged: Array = r.sent.filter(func(x): return ss._emp_wait.any(func(w): return str(w.log) == str(x.get("log", "-"))))
	ok("…the ray it went on goes with its History line's id", logged.size() == 1, logged)
	# The attack missed: the point back; a hit after all: spent again.
	var id := str(logged[0].log) if logged.size() else ""
	var was := _left(ch)
	net.log_put({"id": id, "k": "hit", "miss": true, "at": 1.0})
	net.combat_changed.emit()
	await _frames()
	ok("the DM's device says it missed: the point is back", _left(ch) == was + 1 and ss.said.contains("its point is back"), [_left(ch), was])
	net._log_merge({"id": id, "miss": false})
	net.combat_changed.emit()
	await _frames()
	ok("…a hit after all: spent again", _left(ch) == was, [_left(ch), was])
	ch.resources[0].used = 10
	r = await _cast(ss, "Fireball", [])
	ok("no points left: not asked", r.emp == "" and r.sent.size() == 2, r)
	await _bye(ss)
	var other: Node = await _sheet(_pc("2024", ["Fireball"], ["Careful"]))
	r = await _cast(other, "Fireball", [])
	ok("without Empowered: not asked", r.emp == "", r)
	await _bye(other)

# ---------- Seeking: after a miss ----------
func _seeking() -> void:
	const Again := preload("res://core/again.gd")
	var ch := _pc("2024", ["Fire Bolt"], ["Seeking"])
	ok("Seeking Spell: a missed spell attack, not a weapon's, not a hit's", Again.options(ch, {"kind": "attack", "d": 5, "missed": true, "spell": true}).map(func(o): return o.id) == ["seeking"]
		and Again.options(ch, {"kind": "attack", "d": 5, "missed": true}).is_empty() and Again.options(ch, {"kind": "attack", "d": 5, "spell": true}).is_empty())
	ok("…not in 2014", Again.options(_pc("2014", [], ["Seeking"]), {"kind": "attack", "d": 5, "missed": true, "spell": true}).is_empty())
	var ss = await _sheet(ch)
	ss._send_attack("Fire Bolt", 9, false, 11, "fire", false, {"rolls": ss._hit_rolls(["To hit: d20 (3, 1) + 8 = 9", 9, 1, [], "dis", false, [3, 1]]).map(func(x): return x.merged({"d": 1}, true)) + [{"t": "damage 2d10 (5, 6) = 11 fire"}]})
	await _frames()
	var a: Dictionary = _sent(net, "attack")[-1]
	ok("the attack keeps both its dice and its line's id", str(a.get("log", "")) != "" and a.rolls[0].mode == "dis" and a.rolls[0].dice.map(func(x): return int(x)) == [3, 1], a)
	net.role = "host"
	HitCard.player_attack(self, Themes.get_theme("obsidian"), a, net)
	net.role = "guest"
	net.combat_changed.emit()
	await _frames()
	var btn: Label = null
	for l in root.find_children("*", "Label", true, false):
		if l.text == "Seeking Spell: roll again, 1 point":
			btn = l
	ok("9 against AC 12: Seeking Spell offered", btn != null, _text(root))
	net._out.clear()
	if btn != null:
		var c: Node = btn
		while c is Control and (c as Control).mouse_default_cursor_shape != Control.CURSOR_POINTING_HAND:
			c = c.get_parent()
		_press(c)
	await _frames()
	var b: Dictionary = _sent(net, "attack")[-1] if _sent(net, "attack").size() else {}
	ok("…the same attack once more with one die rolled again, the 3 staying: 11 at most; 1 point", b.get("again", false) == true and b.log == a.log and int(b.roll) <= 11 and int(b.dmg) == 11 and _left(ch) == 9, b)
	await _bye(ss)

# ---------- the review of 2026-12-26: its nine, one by one ----------
const Materials := preload("res://core/materials.gd")
const ItemSpells := preload("res://core/item_spells.gd")

func _label(words: String) -> Control:
	var all := root.find_children("*", "Label", true, false)
	all.reverse()  # (the one on top: the page has a "Not now" of its own)
	for l in all:
		if l.text != words:
			continue
		var c: Node = l
		while c is Control and c.gui_input.get_connections().is_empty():
			c = c.get_parent()
		var up: Node = c
		while up != null and not up.is_queued_for_deletion():
			up = up.get_parent()
		if up == null and c is Control:  # (nothing it's in is going)
			return c
	return null

# Waits for f, some frames, pressing the "who's in it?" card's Cast as it comes.
func _until(f: Callable, n := 60) -> bool:
	for k in n:
		if f.call():
			return true
		await process_frame
		if _still() != null and _still()._cast != null:
			await _frames(3)
			_press(_still()._cast)
	return f.call()

func _review() -> void:
	# A redraw of the sheet (the DM's damage reaching them) while Empowered's card is up: it comes back.
	var ch := _pc("2024", ["Fireball", "Ice Storm"], ["Empowered"])
	var ss = await _sheet(ch)
	var up := func() -> bool: return _find("Empower") != null and not _find("Empower").is_queued_for_deletion()
	var was := false
	for k in 4:  # (one Fireball in 256 isn't asked about)
		net._out.clear()
		ss._cast(_idx(ss, "Fireball"), 3)
		was = await _until(up)
		if was:
			break
	var first := _find("Empower")
	ss.rebuild()
	await _frames(8)
	ok("Empowered's card up, the sheet drawn again: the card is back, nothing sent yet", was and up.call() and _find("Empower") != first and _sent(net, "attack").is_empty() and _left(ch) == 10, [was, up.call(), _left(ch)])
	_press(_find("EmpowerRoll"))
	await _frames(10)
	ok("…and its dice still roll again: 1 point, the damage sent", _left(ch) == 9 and not up.call() and _sent(net, "attack").size() == 2, [_left(ch), _sent(net, "attack").size()])
	var r := {}
	for k in 6:
		r = await _cast(ss, "Ice Storm", [], 0, [], "roll")
		if r.cost > 0:
			break
	var dice := func(x: Dictionary, typ: String) -> int:
		for y in x.rolls:
			if str(y.t).begins_with("damage") and str(y.t).ends_with(typ):
				return Meta.dice_in(str(y.t).trim_prefix("damage ")).vals.reduce(func(a, b): return a + b, 0)
		return -1
	ok("Ice Storm: both its damages on the one card, 1 point", r.cost == 1 and r.emp.contains("Bludgeoning") and r.emp.contains("Cold") and dice.call(r.sent[0], "bludgeoning") == int(r.sent[0].dmg) and dice.call(r.sent[0], "cold") == int(r.sent[0].dmg2), r)
	await _bye(ss)
	# Transmuted: what it became is what's dealt.
	ch = _pc("2024", ["Fire Shield", "Prismatic Spray", "Detect Magic"], ["Transmuted", "Extended"], 17)
	ss = await _sheet(ch)
	r = await _cast(ss, "Fire Shield", ["Transmuted"], 0, ["cold", "thunder"])
	var fs := _idx(ss, "Fire Shield")
	ok("Fire Shield's chill, Transmuted: warm or chill first, then its cold becomes thunder", r.cost == 1 and str(r.asks[0][0]) == "warm or chill?" and str(r.asks[1][0]) == "its cold damage becomes?" and r.asks.size() == 2 and r.said.contains("thunder damage, not cold"), r)
	ss.said = ""
	ss.roll_later(fs)
	await _frames(20)
	for w in root.get_children():
		if w.get_script() == HealPick and not w.is_queued_for_deletion():
			w._finish({"to": []})
	await _frames(10)
	ok("…and its damage on a later turn is thunder", ss.said.contains("thunder") and not ss.said.contains("cold"), ss.said)
	r = await _cast(ss, "Fire Shield", ["Transmuted"], 0, [""])
	ok("…closed: not cast", r.cost == 0 and r.slots == 0, r)
	var red := 0
	var fire := 0
	for k in 14:
		ch.resources[0].used = 0
		r = await _cast(ss, "Prismatic Spray", ["Transmuted"], 0, ["fire", "thunder"])
		for x in r.sent + r.hits.map(func(h): return h.h):
			red += int("thunder" in [str(x.get("type", "")), str(x.get("type2", ""))])
			fire += int("fire" in [str(x.get("type", "")), str(x.get("type2", ""))])
		if red > 0 and k >= 2:
			break
	ok("Prismatic Spray, Transmuted: its red ray deals thunder, never fire", red > 0 and fire == 0 and r.cost == 1, [red, fire, r.asks])
	# Extended, then the same spell as a ritual: as written again.
	ch.resources[0].used = 0
	r = await _cast(ss, "Detect Magic", ["Extended"])
	var long := Play.spell_secs(ch, "Detect Magic")
	ss._cast(_idx(ss, "Detect Magic"), -1, true)
	await _frames(8)
	ok("Detect Magic with Extended, 20 minutes; then as a ritual: 10, and no advantage", long == 1200 and Play.spell_secs(ch, "Detect Magic") == 600 and Play.concentration(ch) == "Detect Magic" and not ("Extended Spell" in Play.concentration_adv(ch)), [long, Play.spell_secs(ch, "Detect Magic")])
	await _bye(ss)
	# No pouch: Subtle isn't a second option on it, and the option goes out once it's cast from that question.
	Materials.rule = "all"
	ch = _pc("2024", ["Fireball"], ["Heightened", "Subtle"])
	ss = await _sheet(ch)
	var fb := _idx(ss, "Fireball")
	ss._cast(fb, 3)
	await _frames(8)
	ok("no pouch, a plain cast: Subtle Spell offered", _label("Subtle Spell, 1 point") != null, _text(root).right(400))
	_press(_label("Not now"))
	await _frames(6)
	ss._meta_on = {"of": Materials.key(ss.s.spells[fb]), "picks": ["Heightened"], "why": ""}
	ss.answers = ["b2"]
	ss._cast_meta(fb, 3)
	await _frames(8)
	ok("…with Heightened on it: only the pouch", _label("Subtle Spell, 1 point") == null and _label("I have a Component Pouch") != null, _text(root).right(400))
	net._out.clear()
	_press(_label("I have a Component Pouch"))
	await _until(func(): return _sent(net, "attack").size() > 0)
	await _frames(6)
	ok("…the pouch: cast, 2 points, and Heightened is lit no more", _left(ch) == 8 and ss._meta_on.is_empty() and _sent(net, "attack").size() == 2, [_left(ch), ss._meta_on, _sent(net, "attack").size()])
	Materials.rule = "off"
	await _bye(ss)
	# A Restoration on two of you.
	ch = _pc("2014", ["Lesser Restoration"], ["Twinned"])
	Play.set_condition(ch, "Poisoned", true)
	ss = await _sheet(ch)
	r = await _cast(ss, "Lesser Restoration", ["Twinned"], 0, ["poisoned", "blinded"])
	ok("2014 Twinned Lesser Restoration: two of you, what it ends asked for each; 2 points", r.asks[0] == ["who", 5, 2] and r.asks.filter(func(a): return str(a[0]) == "what does it end?").size() == 2 and r.cost == 2 and r.slots == 1 and not r.said.contains("Tell the DM who"), r)
	await _bye(ss)

func _review_hits() -> void:
	# 2014 Twinned Fire Bolt, a red draconic sorcerer's: the first a natural 1, so the second's damage has the +4.
	var ch := _pc("2014", ["Fire Bolt"], ["Twinned"])
	ch.features.append_array([{"name": "Elemental Affinity", "source": "Sorcerer", "description": ""}, {"name": "Dragon Ancestor: Red", "source": "Sorcerer", "description": ""}])
	var ss = await _sheet(ch)
	var one := ["To hit: d20 (1) + 8 = 9", 9, 1, [], "", false, [1]]
	var hit := ["To hit: d20 (12) + 8 = 20", 20, 12, [], "", false, [12]]
	ss.hits = [one.duplicate(true), hit.duplicate(true)]
	var r := await _cast(ss, "Fire Bolt", ["Twinned"])
	ok("Twinned Fire Bolt, a natural 1 and a hit: Elemental Affinity's +4 on the damage that's rolled", r.sent.size() == 1 and r.sent[0].to == "Kenny" and str(r.sent[0].rolls).contains(") + 4 = "), r.sent)
	ss.hits = [hit.duplicate(true), hit.duplicate(true)]
	r = await _cast(ss, "Fire Bolt", ["Twinned"])
	ok("…two hits: on the first only", r.sent.size() == 2 and str(r.sent[0].rolls).contains(") + 4 = ") and not str(r.sent[1].rolls).contains(") + 4 = "), r.sent)
	await _bye(ss)
	# Acid Arrow deals half on a miss: Empowered's point stays spent. An attack the DM takes back gives it back.
	ch = _pc("2024", ["Acid Arrow"], ["Empowered"])
	ss = await _sheet(ch)
	for k in 12:
		ch.resources[0].used = 0
		ss.hits = [hit.duplicate(true)]
		r = await _cast(ss, "Acid Arrow", [], 0, [], "roll")
		if r.cost > 0:
			break
	var id := str(r.sent[0].get("log", ""))
	ss.said = ""
	net.log_put({"id": id, "k": "hit", "miss": true, "at": 1.0})
	net.combat_changed.emit()
	await _frames()
	ok("Acid Arrow, Empowered, a miss that deals half: the point stays spent", id != "" and r.sent[0].get("miss_half", false) == true and _left(ch) == 9 and not ss.said.contains("back"), [_left(ch), ss.said])
	net._log_merge({"id": id, "undone": true})
	net.combat_changed.emit()
	await _frames()
	ok("…taken back by the DM: the point too", _left(ch) == 10, _left(ch))
	await _bye(ss)
	# An item's own power is no spell: no Empowered, no Seeking.
	for y in ["2014", "2024"]:
		ch = _pc(y, ["Fire Bolt"], ["Empowered", "Seeking"])
		var ring: Dictionary = load("res://core/srd_items.gd").find("Ring of the Ram", y).duplicate(true)
		ring["equipped"] = true
		Play.set_attuned(ch, Play.add_item(ch, ring), true)
		ss = await _sheet(ch)
		var ram: Dictionary = {}
		for o in ItemSpells.options(ch):
			if str(o.spell) == "Ram's Head":
				ram = o
		net._out.clear()
		ss.hits = [["To hit: d20 (2) + 7 = 9", 9, 2, [], "", false, [2]]]
		var asked := false
		if not ram.is_empty():
			ss.cast_from_item(ram, 3)
		for k in 30:
			await process_frame
			asked = asked or up_now()
		var sent := _sent(net, "attack")
		ok("%s Ring of the Ram: sent, with no Empowered card, and Seeking doesn't wait on it" % y, sent.size() == 1 and not asked and _left(ch) == 10 and ss._turn_wait.is_empty(), [ram.keys(), sent, asked, ss._turn_wait])
		if y == "2024":
			ss.hits = [["To hit: d20 (2) + 8 = 10", 10, 2, [], "", false, [2]]]
			await _cast(ss, "Fire Bolt", [])
			ok("…on a Fire Bolt it does", ss._turn_wait.size() == 1 and ss._turn_wait[0].spell == true, ss._turn_wait)
		await _bye(ss)

func up_now() -> bool:
	return _find("Empower") != null
