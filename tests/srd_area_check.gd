# Area spells that put a condition on a failed save (found in the review of 2026-12-23): one without damage
# (Entangle, Fear, Hypnotic Pattern, 2024 Sleep) is placed on the map, so everyone in it saves; a player caught
# in one saves on their own device, the condition ends with the caster's concentration (or its turns), and Web
# asks as their turn starts. And a condition that comes with the damage (Sunburst's Blinded, Black Tentacles).
# Real casts from the sheet, the real "who's in it?" card and the real save card. Each fails without its fix.
# Run through tests/all.sh (srd_area), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const InApp := preload("res://core/in_app.gd")
const Area := preload("res://core/area.gd")
const Fight := preload("res://core/fight.gd")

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

static func _pc(year: String, names := [], more := {}) -> Dictionary:
	var ch := {"id": "pc" + year, "meta": {"rules": year}, "identity": {"name": "Wren"}, "classes": [{"name": "Wizard", "level": 17, "hitDie": 6, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 10}, "dex": {"base": 10}, "con": {"base": 10}, "int": {"base": 16}, "wis": {"base": 10}, "cha": {"base": 10}},
		"items": [], "spells": names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": "Wizard", "prepared": true}, true)),
		"features": [], "modifiers": [], "resources": [], "hp": {"base": 200}, "speeds": {"walk": 30}, "state": {},
		"spellSlots": {"standard": range(1, 10).map(func(k): return {"level": k, "max": 9, "used": 0})}}
	ch.merge(more, true)
	return ch

# What left this device: "attack" (to the DM's card), "hit" (to a player), "fight_op", "buff_end".
static func _sent(n, t: String) -> Array:
	return n._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return ({"attack": m.m.get("r"), "hit": {"to": m.get("to", ""), "h": m.m.get("h")}}.get(t, m.m.merged({"to": m.get("to", "")})) if m.get("m") is Dictionary else (m.op if t == "fight_op" else m)))

# Wren at (1,1), two bandits and two players beside them; the bandit b1 is the one aimed at.
func _sheet(ch: Dictionary) -> Node:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "cols": 20, "rows": 20, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 4, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 4, "r": 4, "hp": 30}, {"id": "b2", "name": "Kenny", "art": "bandit", "c": 4, "r": 5, "hp": 30},
		{"id": "p1", "name": "Holt", "c": 3, "r": 4, "owner": "holtdev"}, {"id": "far", "name": "Pip", "c": 18, "r": 18, "owner": "pipdev"}]}]
	net.map_in = true  # the table's map has come
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg"
	net.fight = {}
	net.held = []
	net.turn = {}
	net._buff_sent = {}
	net._out.clear()
	net.combat_log.clear()
	var ss = Sub.new().setup(ch)
	ss.storage = Disk.new()
	root.add_child(ss)
	await _frames()
	return ss

func _bye(ss: Node) -> void:
	ss.queue_free()
	net.fight = {}
	await _frames()

func _idx(ss: Node, n: String) -> int:
	for j in ss.s.spells.size():
		if str(ss.s.spells[j].name) == n:
			return j
	return -1

# The "who's in it?" card on screen (ui/map_still.gd), or null.
func _still() -> Control:
	for c in root.get_children():
		if c is Control and c.get("_modal") == true and not c.is_queued_for_deletion():
			return c
	return null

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

# A real cast: the card's Cast pressed when it comes. {card: its words, sent: to the DM, hits: to players}.
# nobody: every tick taken off first.
func _cast(ss: Node, n: String, lv := 0, nobody := false) -> Dictionary:
	net._out.clear()
	net.combat_log.clear()
	ss.said = ""
	var card := {"text": ""}
	var i := _idx(ss, n)
	ss._cast(i, lv if lv > 0 else maxi(1, int(ss.s.spells[i].level)))
	for k in 60:
		await process_frame
		if _drawn(root):
			continue
		var p := _still()
		if p != null and p._cast != null:
			await _frames(3)
			for who in ["Sorrel", "Kenny", "Wren", "Holt", "Pip"]:
				if nobody and p._cast_l.text != "Place it":
					var was: String = p._cast_l.text
					_press(_with_text(p, who))
					if p._cast_l.text != "Place it" and int(p._cast_l.text.trim_prefix("Cast on ")) > int(was.trim_prefix("Cast on ")):
						_press(_with_text(p, who))  # it wasn't ticked
			card.text = _text(p)
			_press(p._cast)
			break
	await _frames(20)
	return {"card": card.text, "sent": _sent(net, "attack"), "hits": _sent(net, "hit"), "said": ss.said,
		"log": net.combat_log.filter(func(e): return e is Dictionary and str(e.get("k", "")) == "area")}

# The drawing of a wall (ui/wall_place.gd): a row of five by the wizard's side, and Put it here.
static func _drawn(at: Node) -> bool:
	var w := at.find_child("WallPlace", true, false)
	if w == null or w.is_queued_for_deletion():
		return false
	w.tap(Vector2i(3, 2), Vector2(3.5, 2.5))
	w.tap(Vector2i(3, 6), Vector2(3.5, 6.5))
	w._finish({"wall": w.squares()})
	return true

func _names(l: Array) -> Array:
	var out := l.map(func(r): return str(r.get("to", "")))
	out.sort()
	return out

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nvar aims := []\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\taims.append(what)\n\treturn \"\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n"
	if Sub.reload() != OK:
		ok("the sheet stand-in reads", false)
	_shapes()
	await _placed()
	await _pool()
	await _chain()
	await _on_the_map()
	await _with_damage()
	await _caught()
	await _at_turn()
	await _dm_card()
	print("srd_area: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(0 if fails == 0 else 1)

# ---------- which spells have an area to place ----------
func _shapes() -> void:
	for y in ["2014", "2024"]:
		var got := {}
		for n in ["Entangle", "Fear", "Hypnotic Pattern", "Web", "Earthquake", "Sunburst", "Sunbeam", "Black Tentacles", "Weird", "Wall of Ice", "Hold Person", "Banishment", "Phantasmal Killer"]:
			var a := Area.of_spell(SrdSpells.find(n, y))
			got[n] = "" if a.is_empty() else "%s %d" % [a.shape, int(a.size)]
		ok("%s: Entangle and Black Tentacles are 20-foot squares, Fear a cone, Hold Person nothing" % y, got == {"Entangle": "cube 20", "Fear": "cone 30", "Hypnotic Pattern": "cube 30", "Web": "cube 20",
			"Earthquake": "sphere 100", "Sunburst": "sphere 60", "Sunbeam": "line 60", "Black Tentacles": "cube 20", "Weird": "sphere 30", "Wall of Ice": "", "Hold Person": "", "Banishment": "", "Phantasmal Killer": ""}, got)

# ---------- a condition with no damage: placed, everyone in it saves ----------
func _placed() -> void:
	for y in ["2014", "2024"]:
		var ch := _pc(y, ["Entangle", "Hypnotic Pattern", "Web", "Fear", "Hold Person"] + (["Sleep", "Color Spray", "Phantasmal Force"] if y == "2024" else []))
		var ss = await _sheet(ch)
		var r := await _cast(ss, "Entangle")
		ok("%s Entangle: the card asks who's in it, with its save" % y, r.card.contains("who's in it") and r.card.contains("STR DC") and r.card.contains("aim the square") and not ("Entangle" in ss.aims), [r.card, ss.aims])
		ok("%s …both bandits' saves go to the DM's card, Restrained" % y, _names(r.sent) == ["Kenny", "Sorrel"] and r.sent.all(func(x): return x.cond == ["Restrained"] and x.save_ab == "str" and int(x.dmg) == 0), r.sent)
		ok("%s …the player in it saves on their own device, nobody else" % y, r.hits.map(func(x): return x.to) == ["holtdev"] and r.hits[0].h.cond_fail == "Restrained" and r.hits[0].h.save_only == true and int(r.hits[0].h.dc) > 0, r.hits)
		ok("%s …one line in the history, who was in it" % y, r.log.size() == 1 and "Holt" in r.log[0].get("in", []) and not r.log[0].has("later") and str(r.log[0].fx) == "primal_burst" and str(r.log[0].dt) != "", r.log)
		ok("%s …the message names the player too" % y, r.said.contains("Holt") and r.said.contains("save of their own"), r.said)
		ok("%s …and the note gives the number, not \"your spell save DC\"" % y, str(r.hits[0].h.cond_note).contains("DC %d" % int(r.hits[0].h.dc)) if r.hits.size() else false, r.hits)
		ok("%s …kept, so its end reaches them" % y, net._buff_sent.get("Entangle", {}).has("holtdev"), net._buff_sent)
		r = await _cast(ss, "Web")
		ok("%s Web: placed once, its fire later, and those in it save" % y, r.card.contains("who's in it") and _names(r.sent) == ["Kenny", "Sorrel"] and r.hits.size() == 1 and r.log.size() == 1 and r.log[0].get("later", false) == true and r.hits[0].h.at_turn == true, r)
		ok("%s …the history says both" % y, str(load("res://ui/combat_log.gd").words(r.log[0], load("res://ui/themes.gd").get_theme("obsidian"))[1]).contains("in it: Sorrel, Kenny, Holt · its damage"), r.log)
		r = await _cast(ss, "Web", 0, true)
		ok("%s …across a doorway, nobody in it: placed all the same" % y, r.card.contains("Place it") and r.sent.is_empty() and r.hits.is_empty() and r.log.size() == 1 and Play.concentration(ch) == "Web", r)
		r = await _cast(ss, "Hypnotic Pattern")
		ok("%s Hypnotic Pattern: both conditions, as one" % y, r.hits.size() == 1 and r.hits[0].h.cond_fail == "Charmed, Incapacitated" and r.hits[0].h.cond_all == true and r.sent.size() == 2 and r.sent[0].cond_all == true, r)
		r = await _cast(ss, "Fear")
		ok("%s Fear: the cone" % y, r.card.contains("who's in it") and r.sent.size() == 2 and r.sent[0].cond == ["Frightened"] and r.hits.size() == 1, r)
		ss.aims.clear()
		r = await _cast(ss, "Hold Person")
		ok("%s Hold Person: one creature, aimed at as before" % y, r.card == "" and _names(r.sent) == ["Sorrel"] and "Hold Person" in ss.aims, [r, ss.aims])
		if y == "2024":
			r = await _cast(ss, "Sleep")
			ok("2024 Sleep, creatures of your choice: the player there isn't ticked", _names(r.sent) == ["Kenny", "Sorrel"] and r.hits.is_empty(), r)
			r = await _cast(ss, "Color Spray")
			ok("2024 Color Spray: Blinded for a turn, nothing kept (no concentration)", r.hits.size() == 1 and int(r.hits[0].h.cond_left) == 1 and not net._buff_sent.has("Color Spray"), [r, net._buff_sent])
			r = await _cast(ss, "Phantasmal Force")
			ok("2024 Phantasmal Force: one creature's mind, not everyone within ten feet", r.card == "" and _names(r.sent) == ["Sorrel"] and r.hits.is_empty(), r)
		# The caster in their own Entangle: 2014's catches them, 2024's doesn't ("other than you").
		var place := {"origin": Vector2(1, 1), "feet": 20, "area": {}, "monsters": [], "allies": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 4}], "safe": {}}
		net._out.clear()
		ss._send_area(ss.s.spells[_idx(ss, "Entangle")], place, 0, "", ss._sc_how(ss.s.spells[_idx(ss, "Entangle")], InApp.save_cond_of("Entangle", y), ["Restrained"]).merged({"save_only": true}))
		await _frames()
		ok("%s Entangle around the caster: %s" % [y, "they save too" if y == "2014" else "not them"], _sent(net, "hit").size() == (1 if y == "2014" else 0), _sent(net, "hit"))
		await _bye(ss)

# ---------- 2014's Sleep and Color Spray: a pool of hit points, no save (Duet's night list, 2026-12-24) ----------
func _pool() -> void:
	var ch := _pc("2014", ["Sleep", "Color Spray"])
	var ss = await _sheet(ch)
	var r := await _cast(ss, "Sleep")
	ok("2014 Sleep: placed, 20 ft around a point, its dice said", r.card.contains("who's in it") and r.card.contains("5d8 hit points"), r.card)
	ok("…one message to the DM with everyone in it, the player too, and the pool", r.sent.size() == 1 and r.hits.is_empty() and r.sent[0].ids.has("b1") and r.sent[0].ids.has("b2") and r.sent[0].ids.has("p1")
		and int(r.sent[0].pool) >= 5 and int(r.sent[0].pool) <= 40, r)
	ok("…Unconscious for 10 rounds, ended by damage, no save", r.sent.size() == 1 and r.sent[0].cond == ["Unconscious"] and int(r.sent[0].cond_left) == 10 and r.sent[0].cond_wake == true and r.sent[0].save == false and r.sent[0].conc == false, r.sent)
	ok("…the message says who, and the lowest first", r.said.contains("Holt") and r.said.contains("lowest hit points first"), r.said)
	r = await _cast(ss, "Sleep", 3)
	ok("…a 3rd-level slot: 9d8, on the card and rolled", r.card.contains("9d8 hit points") and r.said.contains("9d8 (") and r.sent.size() == 1 and int(r.sent[0].pool) >= 9, r)
	r = await _cast(ss, "Color Spray")
	ok("2014 Color Spray: 6d10, Blinded for a turn", r.card.contains("6d10 hit points") and r.sent.size() == 1 and r.sent[0].cond == ["Blinded"] and int(r.sent[0].cond_left) == 1 and not r.sent[0].has("cond_wake")
		and int(r.sent[0].pool) >= 6 and int(r.sent[0].pool) <= 60, r)
	await _bye(ss)

# ---------- Chain Lightning: three more bolts from the first target, one more a slot level above the 6th ----------
func _chain() -> void:
	var sub2 := GDScript.new()
	sub2.source_code = "extends \"res://ui/sheet.gd\"\nvar asked := []\nvar said := \"\"\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \" → Sorrel\"\n" \
		+ "func _aim_more(what: String, reach_ft: int, most: int, text: String, leap := false) -> Dictionary:\n\tasked.append([what, reach_ft, most, leap])\n\treturn {\"to\": [{\"id\": \"b2\", \"name\": \"Kenny\"}]}\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n"
	ok("the second sheet stand-in reads", sub2.reload() == OK)
	var keep := Sub
	Sub = sub2
	for y in ["2014", "2024"]:
		var ss = await _sheet(_pc(y, ["Chain Lightning", "Disintegrate"]))
		for lv in [6, 8]:
			ss.asked.clear()
			net._out.clear()
			ss._cast(_idx(ss, "Chain Lightning"), lv)
			await _frames(20)
			var sent := _sent(net, "attack")
			ok("%s Chain Lightning, level %d: up to %d more, within 30 ft of the first" % [y, lv, 3 + lv - 6], ss.asked == [["Chain Lightning", 30, 4 + lv - 6, true]], ss.asked)
			ok("%s …the same 10d8 for each, each with a DEX save for half" % y, _names(sent) == ["Kenny", "Sorrel"] and int(sent[0].dmg) >= 10 and int(sent[0].dmg) == int(sent[1].dmg)
				and sent.all(func(x): return x.save_ab == "dex" and x.half == true), sent)
		ss.asked.clear()
		net._out.clear()
		ss._cast(_idx(ss, "Disintegrate"), 6)
		await _frames(20)
		ok("%s Disintegrate: one creature, as before" % y, ss.asked.is_empty() and _names(_sent(net, "attack")) == ["Sorrel"], [ss.asked, _sent(net, "attack")])
		await _bye(ss)
	Sub = keep
	# The picker's distances: from the first target, not from you.
	var ch := _pc("2014", ["Chain Lightning"])
	var ss = await _sheet(ch)
	ch.maps[0].tokens.append({"id": "b3", "name": "Lark", "art": "bandit", "c": 14, "r": 4, "hp": 30})
	ch.maps[0].tokens.append({"id": "b4", "name": "Moss", "art": "bandit", "c": 9, "r": 4, "hp": 30})
	net.fight = Fight.start(ch.maps[0].tokens.map(func(tk): return tk.merged({"owner": net.device_id()}, true) if tk.get("me", false) else tk), net.device_id())
	net.fight.round = 1
	net.fight.cur = "me1"
	ss._aim_more("Chain Lightning", 30, 4, "", true)
	await _frames()
	var p = root.get_children().filter(func(c): return c.get_script() == load("res://ui/target_pick.gd")).pop_back()
	ok("the picker opens for the next bolt", p != null and _text(p).contains("Second target (Chain Lightning, 2 of 4)") and _text(p).contains("within 30 ft of Sorrel"), _text(p) if p != null else "none")
	if p != null:
		ok("…Moss, 25 ft from the first, in range; Lark, 50 ft from it, greyed", _text(p).contains("Moss\nin range") and _text(p).contains("Lark\n10 squares"), _text(p))
		p._finish({"done": true})
	await _frames()
	await _bye(ss)

# ---------- on a wide screen: the map's own placing bar (ui/area_place.gd) ----------
func _on_the_map() -> void:
	var ch := _pc("2024", ["Entangle", "Sleep"])
	var ss = await _sheet(ch)
	var mv = load("res://ui/map_view.gd").new().setup(ch, load("res://ui/themes.gd").get_theme("obsidian"))
	mv.size = Vector2(1100, 800)
	root.add_child(mv)
	await _frames(10)
	for n in ["Entangle", "Sleep"]:
		net._out.clear()
		ss._cast(_idx(ss, n), 1)
		await _frames(10)
		var pl = mv.area_place
		ok("%s on the map: the placing bar" % n, pl != null and _still() == null, mv.area_place)
		if pl == null:
			continue
		if n == "Entangle":
			ok("…with its save and no damage", _text(pl).contains("STR DC") and _text(pl).contains("Holt: takes it"), _text(pl))
		else:
			pl.origin = Vector2(4, 5)  # Holt, Sorrel and Kenny in five feet of it
			pl._build_bar()
			await _frames(3)
			ok("…2024 Sleep: the ally there starts left out", _text(pl).contains("In it (tap to change)") and _text(pl).contains("Holt: left out"), _text(pl))
			await shot("sleep")
			_press(_with_text(pl, "Holt: left out"))
			await _frames(3)
			ok("…a tap puts them in", _text(pl).contains("Holt: in it"), _text(pl))
			_press(_with_text(pl, "Holt: in it"))
			await _frames(3)
		_press(_with_text(pl, "Cast here"))
		await _frames(20)
		ok("…%s" % ("the ally in it saves" if n == "Entangle" else "nobody left out gets a save"), _sent(net, "hit").size() == (1 if n == "Entangle" else 0) and _names(_sent(net, "attack")) == ["Kenny", "Sorrel"], [_sent(net, "hit"), _sent(net, "attack")])
	mv.queue_free()
	await _bye(ss)

# The button with that text (its panel, which takes the tap).
static func _with_text(n: Node, text: String) -> Control:
	for c in n.find_children("*", "Label", true, false):
		if c.text == text:
			var p: Node = c
			while p != null and not (p is Control and p.gui_input.get_connections().size()):
				p = p.get_parent()
			return p
	return null

func shot(_name: String) -> void:
	pass  # a render of this check takes pictures here

# ---------- a condition with the damage ----------
func _with_damage() -> void:
	for y in ["2014", "2024"]:
		var names := ["Sunburst", "Sunbeam", "Storm of Vengeance", "Black Tentacles", "Weird", "Phantasmal Killer"] + (["Contagion", "Ray of Sickness"] if y == "2024" else [])
		var ch := _pc(y, names)
		var ss = await _sheet(ch)
		var r := await _cast(ss, "Sunburst")
		ok("%s Sunburst: the damage and Blinded for a minute, half on a save" % y, r.sent.size() == 2 and int(r.sent[0].dmg) > 0 and r.sent[0].get("cond", []) == ["Blinded"] and int(r.sent[0].get("cond_left", 0)) == 10 and r.sent[0].half == true, r.sent)
		ok("%s …a player in it: both on their device" % y, r.hits.size() >= 1 and int(r.hits[0].h.dmg) > 0 and r.hits[0].h.get("cond_fail", "") == "Blinded" and r.hits[0].h.save_only == false, r.hits)
		ok("%s …said" % y, r.said.contains("also: blinded"), r.said)
		r = await _cast(ss, "Storm of Vengeance")
		ok("%s Storm of Vengeance: Deafened %s" % [y, "for 5 minutes" if y == "2014" else "until it ends"], r.sent.size() > 0 and r.sent[0].get("cond", []) == ["Deafened"] and int(r.sent[0].get("cond_left", 0)) == (50 if y == "2014" else 0) and r.sent[0].has("cond_stays") == (y == "2014"), r.sent)
		r = await _cast(ss, "Weird")
		ok("%s Weird: Frightened, held" % y, r.sent.size() == 2 and r.sent[0].get("cond", []) == ["Frightened"] and r.sent[0].conc == true and (int(r.sent[0].dmg) > 0) == (y == "2024") and r.hits.size() == (2 if y == "2014" else 0), r)  # (its 30 feet reach the caster too)
		r = await _cast(ss, "Phantasmal Killer")
		ok("%s Phantasmal Killer: %s" % [y, "Frightened" if y == "2014" else "in words on the DM's card"], r.sent.size() == 1 and (r.sent[0].get("cond", []) == ["Frightened"] if y == "2014" else str(r.sent[0].get("fail", "")).contains("isadvantage")), r.sent)
		r = await _cast(ss, "Black Tentacles")
		if y == "2014":
			ok("2014 Black Tentacles: nothing at the cast (it comes as they enter or start a turn there)", r.sent.is_empty() and r.hits.is_empty(), r)
		else:
			ok("2024 Black Tentacles: 3d6 and Restrained at the cast", r.sent.size() == 2 and int(r.sent[0].dmg) > 0 and r.sent[0].get("cond", []) == ["Restrained"], r.sent)
		net._out.clear()
		ss.roll_later(_idx(ss, "Black Tentacles"))
		await _pick_first()
		var later := _sent(net, "attack")
		ok("%s …and with the damage that comes after" % y, later.size() == 1 and later[0].get("cond", []) == ["Restrained"] and later[0].conc == true, later)
		if y == "2024":
			r = await _cast(ss, "Contagion")
			ok("2024 Contagion: Poisoned", r.sent.size() == 1 and r.sent[0].get("cond", []) == ["Poisoned"], r.sent)
			for k in 12:  # (a natural 1 sends nothing)
				r = await _cast(ss, "Ray of Sickness")
				if r.sent.size():
					break
			ok("2024 Ray of Sickness: Poisoned on its hit, no save", r.sent.size() == 1 and r.sent[0].get("cond", []) == ["Poisoned"] and not r.sent[0].has("save_ab") and int(r.sent[0].get("cond_left", 0)) == 1, r.sent)
		await _bye(ss)

# The who-takes-it list (ui/heal_pick.gd): the first creature ticked, then its button.
func _pick_first() -> void:
	for k in 60:
		await process_frame
		for c in root.get_children():
			if c.get_script() != null and str(c.get_script().resource_path).ends_with("heal_pick.gd") and not c.is_queued_for_deletion():
				await _frames(3)
				c._finish({"to": [{"kind": "token", "id": "b1", "name": "Sorrel"}]})
				await _frames(20)
				return

# ---------- a player caught in one: the save, the condition, its end ----------
func _pad() -> Control:
	for k in net._save_pads:
		var p = net._save_pads[k]
		if p != null and is_instance_valid(p) and not p.is_queued_for_deletion():
			return p
	return null

static func _hit(id: String, more := {}) -> Dictionary:
	return {"t": "hit", "h": {"id": id, "area": true, "from": "Eri's Entangle", "who": "Eri", "attack": "Entangle", "to": "Wren", "dmg": 0, "type": "", "save_ab": "str", "dc": 15, "half": false,
		"save_only": true, "cond_fail": "Restrained", "conc": true, "from_dev": "eridev", "cond_note": "It can use its action for a Strength check against DC 15 to free itself."}.merged(more, true)}

func _fight(cur: String) -> Dictionary:
	var f: Dictionary = Fight.start([{"id": "me1", "name": "Wren", "owner": net.my_id()}, {"id": "b1", "name": "Sorrel", "art": "bandit"}], net.my_id())
	Fight.set_init(f, "me1", 10, 10)
	Fight.set_init(f, "b1", 18, 18)
	Fight.next(f)
	if cur == "me1":
		Fight.next(f)
	return f

func _caught() -> void:
	var ch := _pc("2024", ["Entangle"])
	var ss = await _sheet(ch)
	net._combat_in("eridev", _hit("a1"))
	await _frames()
	var p := _pad()
	ok("caught in Entangle: the save card, and what a failure does", p != null and _text(p).contains("STR save") and _text(p).contains("On a fail: restrained."), _text(p) if p != null else "no card")
	if p != null:
		p._finish({"n": 2})
	await _frames()
	ok("…failed: Restrained", Play.conditions(ch) == ["Restrained"], Play.conditions(ch))
	ok("…the card says how to get free", _text(root).contains("against DC 15 to free itself"), _text(root).right(400))
	net._combat_in("otherdev", {"t": "buff_end", "spell": "Entangle"})
	ok("…another caster's Entangle ending leaves it", Play.conditions(ch) == ["Restrained"], Play.conditions(ch))
	net._combat_in("eridev", {"t": "buff_end", "spell": "Entangle"})
	ok("…the caster's concentration ends: off", Play.conditions(ch).is_empty() and not ch.state.has("heldConds"), [Play.conditions(ch), ch.state])
	# Two casters' spells at once: each one's end takes only its own off (core/play.gd hold_also).
	net.take_hit(_hit("b1").h.merged({"save_d": 1, "ask": false, "from_dev": "eridev"}, true))
	net.take_hit(_hit("b2").h.merged({"save_d": 1, "ask": false, "from_dev": "otherdev", "attack": "Web"}, true))
	net._combat_in("eridev", {"t": "buff_end", "spell": "Entangle"})
	ok("…in an Entangle and another's Web: the Entangle's end leaves them Restrained", Play.conditions(ch) == ["Restrained"], ch.state)
	net._combat_in("otherdev", {"t": "buff_end", "spell": "Web"})
	ok("……the Web's too: free", Play.conditions(ch).is_empty(), ch.state)
	net.take_hit(_hit("a2").h.merged({"save_d": 20}))
	ok("…a save made: nothing", Play.conditions(ch).is_empty(), Play.conditions(ch))
	# Broken free, then Restrained by something else: the spell's end isn't that one's.
	net.take_hit(_hit("a3").h.merged({"save_d": 2}))
	Play.set_condition(ch, "Restrained", false)
	Play.set_condition(ch, "Restrained", true)
	net._combat_in("eridev", {"t": "buff_end", "spell": "Entangle"})
	ok("…broken free and Restrained by something else since: that stays", Play.conditions(ch) == ["Restrained"], Play.conditions(ch))
	Play.set_condition(ch, "Restrained", false)
	net.take_hit(_hit("a4", {"attack": "Earthquake", "cond_fail": "Prone", "cond_stays": ["Prone"]}).h.merged({"save_d": 2}))
	net._combat_in("eridev", {"t": "buff_end", "spell": "Earthquake"})
	ok("…Earthquake's Prone stays when it ends", Play.conditions(ch) == ["Prone"], Play.conditions(ch))
	Play.set_condition(ch, "Prone", false)
	# Immune to the first of two that come as one.
	ch.modifiers = [{"type": "immunity", "subType": "charmed", "source": "A charm"}]
	net.take_hit(_hit("a5", {"attack": "Hypnotic Pattern", "cond_fail": "Charmed, Incapacitated", "cond_all": true}).h.merged({"save_d": 2}))
	ok("Hypnotic Pattern on one immune to Charmed: not Incapacitated either", Play.conditions(ch).is_empty(), Play.conditions(ch))
	ch.modifiers = []
	# Color Spray in a fight: for this one's turns, told to the fight.
	net.fight = _fight("b1")
	net._out.clear()
	net.take_hit(_hit("a6", {"attack": "Color Spray", "cond_fail": "Blinded", "conc": false, "cond_left": 1}).h.merged({"save_d": 2}))
	var ops := _sent(net, "fight_op").filter(func(o): return str(o.get("op", "")) == "cond")
	ok("Color Spray: Blinded for one turn on the turn order", Play.conditions(ch) == ["Blinded"] and ops.size() == 1 and ops[0].n == "Blinded" and int(ops[0].left) == 1 and str(ops[0].id) == "me1", [ops, ch.state])
	# The caster's side: their concentration ends, so it's told to the one caught; kept over a restart.
	net.hold_on("holtdev", "Entangle")
	ok("the caster's sheet keeps who's held", ch.state.get("heldOn", {}).has("Entangle"), ch.state)
	net._out.clear()
	net._conc_was = "Entangle"
	Play.end_concentration(ch)
	net._conc_watch()
	ok("the caster stops concentrating: the one caught hears it", _sent(net, "buff_end").map(func(m): return [m.to, m.spell]) == [["holtdev", "Entangle"]], _sent(net, "buff_end"))
	net._conc_was = ""
	await _bye(ss)

# ---------- Web and Stinking Cloud: as their turn starts ----------
func _at_turn() -> void:
	var ch := _pc("2024", ["Web"])
	var ss = await _sheet(ch)
	net.fight = _fight("b1")
	net._buzzed = net._turn_key()
	net._combat_in("eridev", _hit("w1", {"from": "Eri's Web", "attack": "Web", "save_ab": "dex", "at_turn": true}))
	await _frames()
	ok("Web on the bandit's turn: no card yet", _pad() == null and net._turn_saves.size() == 1 and Play.conditions(ch).is_empty(), net._turn_saves)
	net.fight = _fight("me1")
	net._buzz_turn()
	await _frames()
	var p := _pad()
	ok("…their turn starts: the save", p != null and _text(p).contains("DEX save"), net._turn_saves)
	if p != null:
		p._finish({"n": 2})
	await _frames()
	ok("…failed: Restrained", Play.conditions(ch) == ["Restrained"], Play.conditions(ch))
	Play.set_condition(ch, "Restrained", false)
	net.fight = _fight("b1")
	net._combat_in("eridev", _hit("w2", {"from": "Eri's Web", "attack": "Web", "save_ab": "dex", "at_turn": true}))
	await _frames()
	net._combat_in("eridev", {"t": "buff_end", "spell": "Web"})
	ok("…the Web gone before their turn: no save", net._turn_saves.is_empty(), net._turn_saves)
	net._combat_in("eridev", _hit("w3", {"from": "Eri's Web", "attack": "Web", "save_ab": "dex", "at_turn": true}))
	await _frames()
	net.fight = {}
	net._buzz_turn()
	ok("…the fight over before their turn: no save", net._turn_saves.is_empty() and _pad() == null, net._turn_saves)
	net._combat_in("eridev", _hit("w4", {"from": "Eri's Web", "attack": "Web", "save_ab": "dex", "at_turn": true}))
	await _frames()
	p = _pad()
	ok("…no fight at all: asked now", p != null)
	if p != null:
		p._finish({"n": 20})
	await _frames()
	var CL = load("res://ui/combat_log.gd")
	var w: Array = CL.words({"k": "hit", "from": "Eri's Web", "to": "Wren", "save_only": true, "save_ab": "dex", "dc": 15, "at_turn": true}, load("res://ui/themes.gd").get_theme("obsidian"))
	ok("the history: they save as their turn starts", str(w[1]).contains("as their turn starts"), w)
	await _bye(ss)

# ---------- the DM's card ----------
func _dm_card() -> void:
	var ch := _pc("2024", ["Fear"])
	var ss = await _sheet(ch)
	var HC = load("res://ui/hit_card.gd")
	var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	net.fight = _fight("b1")
	net._out.clear()
	HC.player_attack(self, th, {"id": "d1", "who": "Eri", "attack": "Ray of Sickness", "to": "Sorrel", "to_id": "b1", "dmg": 9, "type": "poison", "roll": 30, "save": false, "crit": false,
		"cond": ["Poisoned"], "cond_left": 1, "dev": "eridev", "conc": false}, net)
	await _frames()
	var ops := _sent(net, "fight_op").filter(func(o): return str(o.get("op", "")) == "cond")
	ok("the DM's card: a hit's Poisoned goes on with \"It hits\"", ops.size() == 1 and ops[0].on == true and ops[0].n == "Poisoned" and int(ops[0].left) == 1, ops)
	net._out.clear()
	HC.player_attack(self, th, {"id": "d2", "who": "Eri", "attack": "Ray of Sickness", "to": "Sorrel", "to_id": "b1", "dmg": 9, "type": "poison", "roll": 2, "save": false, "crit": false,
		"cond": ["Poisoned"], "cond_left": 1, "dev": "eridev", "conc": false}, net)
	await _frames()
	ok("…a miss: nothing", _sent(net, "fight_op").filter(func(o): return str(o.get("op", "")) == "cond" and o.on == true).is_empty(), _sent(net, "fight_op"))
	await _bye(ss)
