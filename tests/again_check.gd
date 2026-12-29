# What can still help a roll that failed (core/again.gd, ui/again.gd; the user's pick A, 2026-12-25): Indomitable, the
# monk's point, Tactical Mind, Stroke of Luck, Dark One's Own Luck, Peerless Skill and a bard's die, on the save card,
# the sheet's rolls, a door and a death save. Every character is made in code.
# Run through tests/all.sh (again), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Again := preload("res://core/again.gd")
const Rules := preload("res://core/engine.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const HitCard := preload("res://ui/hit_card.gd")
const Themes := preload("res://ui/themes.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

# res: {counter: [max, used, reset]}.
static func _pc(year: String, cls: String, level: int, feats: Array, res := {}) -> Dictionary:
	return {"id": "pc%s%s%d" % [year, cls, level], "meta": {"rules": year}, "identity": {"name": "Wren"}, "classes": [{"name": cls, "level": level, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 16}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 10}, "cha": {"base": 10}},
		"items": [], "spells": [], "features": feats.map(func(n): return {"name": n, "description": ""}), "modifiers": [], "hp": {"base": 44}, "speeds": {"walk": 30}, "state": {},
		"resources": res.keys().map(func(k): return {"name": k, "max": res[k][0], "used": res[k][1], "reset": res[k][2]})}

static func _used(ch: Dictionary, name: String) -> int:
	for r in ch.resources:
		if str(r.name).begins_with(name):
			return int(r.used)
	return -1

# What a guest's net sent: the messages of kind t ("attack": each r; others: each message).
static func _sent(net, t: String) -> Array:
	return net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return (m.m.r if t == "attack" else m.m) if m.get("m") is Dictionary else (m.op if t == "fight_op" else m))

func _label(n: Node, text: String, begins := false) -> Label:
	if n == null:
		return null
	if n is Label and n.is_visible_in_tree() and ((n as Label).text == text or (begins and (n as Label).text.begins_with(text))):
		return n
	for k in n.get_children():
		var r := _label(k, text, begins)
		if r != null:
			return r
	return null

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return str(l.text))

# A tap on the control showing text (a chip, a button), as a finger gives it. False when none shows it.
func tap_text(text: String, begins := false) -> bool:
	var lb := _label(root, text, begins)
	var c: Node = lb
	while c is Control:
		if (c as Control).mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
			for pressed in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = pressed
				c.gui_input.emit(ev)
			return true
		c = c.get_parent()
	return false

var net
var sheet: Node

func _ids(ch: Dictionary, q: Dictionary) -> Array:
	return Again.options(ch, q).map(func(o): return o.id)

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_rules()
	await _saves()
	await _checks()
	await _others()
	await _attacks()
	await _real()
	await _turned()
	print("again: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# ---------- who has what, and when ----------
func _rules() -> void:
	var f24 := _pc("2024", "Fighter", 9, ["Indomitable", "Tactical Mind"], {"Indomitable": [1, 0, "long"], "Second Wind": [3, 0, "short"]})
	var f14 := _pc("2014", "Fighter", 13, ["Indomitable (2 uses)"], {"Indomitable (2 uses)": [2, 1, "long"]})
	var save := {"kind": "save", "d": 6, "bonus": 1, "dc": 15}
	var o: Array = Again.options(f24, save)
	ok("2024's Indomitable on a failed save: roll again, + the fighter level", o.size() == 1 and o[0].btn == "Indomitable: roll again, +9" and int(o[0].plus) == 9, o)
	o = Again.options(f14, save)
	ok("2014's: roll again, nothing added; a counter an import calls \"Indomitable (2 uses)\"", o.size() == 1 and o[0].btn == "Indomitable: roll again" and o[0].note.contains("1 left until a long rest"), o)
	ok("a save made: nothing asked", _ids(f24, {"kind": "save", "d": 14, "bonus": 1, "dc": 15}).is_empty())
	ok("a DC even a 20 + 9 can't make: nothing asked", _ids(f24, {"kind": "save", "d": 6, "bonus": 1, "dc": 31}).is_empty() and _ids(f24, {"kind": "save", "d": 6, "bonus": 1, "dc": 30}) == ["indomitable"])
	ok("a save that fails on its own (Paralyzed): nothing asked", _ids(f24, save.merged({"fail": "Paralyzed"})).is_empty())
	ok("none left: nothing asked", _ids(_pc("2024", "Fighter", 9, ["Indomitable"], {"Indomitable": [1, 1, "long"]}), save).is_empty())
	ok("Indomitable Might isn't Indomitable", _ids(_pc("2024", "Barbarian", 18, ["Indomitable Might"], {"Indomitable Might": [1, 0, "long"]}), save).is_empty())
	var m14 := _pc("2014", "Monk", 14, ["Diamond Soul"], {"Ki Points": [14, 13, "short"]})
	var m24 := _pc("2024", "Monk", 14, ["Disciplined Survivor"], {"Focus Points": [14, 0, "short"]})
	ok("a monk's point rolls a failed save again, both years", Again.options(m14, save).map(func(x): return x.btn) == ["Diamond Soul: roll again, 1 ki"] and Again.options(m24, save).map(func(x): return x.btn) == ["Disciplined Survivor: roll again, 1 focus"],
		[Again.options(m14, save), Again.options(m24, save)])
	ok("…on a save only, and not at 13", _ids(m14, {"kind": "check", "d": 3}).is_empty() and _ids(_pc("2014", "Monk", 13, [], {"Ki Points": [13, 0, "short"]}), save).is_empty())
	var check := {"kind": "check", "d": 4, "bonus": 7}
	ok("Tactical Mind on a check, whose DC the app doesn't know", _ids(f24, check) == ["tactical"], _ids(f24, check))
	ok("…with the DC known: only when it failed and a d10 can turn it", _ids(f24, check.merged({"dc": 21})) == ["tactical"] and _ids(f24, check.merged({"dc": 22})).is_empty() and _ids(f24, check.merged({"dc": 11})).is_empty())
	var r14 := _pc("2014", "Rogue", 20, ["Stroke of Luck"], {"Stroke of Luck": [1, 0, "short"]})
	var r24 := _pc("2024", "Rogue", 20, ["Stroke of Luck"], {"Stroke of Luck": [1, 0, "short"]})
	ok("Stroke of Luck: 2014 a check, 2024 a save too", _ids(r14, check) == ["stroke"] and _ids(r14, save).is_empty() and _ids(r24, check) == ["stroke"] and _ids(r24, save) == ["stroke"])
	ok("…not on a 20, nor in a contest (nobody knows yet that it failed)", _ids(r14, {"kind": "check", "d": 20, "bonus": 5}).is_empty() and _ids(r14, check.merged({"contest": true})).is_empty())
	var w14 := _pc("2014", "Warlock", 6, ["Dark One's Own Luck"], {"Dark One's Own Luck": [1, 0, "short"]})
	ok("Dark One's Own Luck: a check, a save and initiative, not an attack", _ids(w14, check) == ["dark"] and _ids(w14, save) == ["dark"] and _ids(w14, {"kind": "init", "d": 5}) == ["dark"] and _ids(w14, {"kind": "attack", "d": 5}).is_empty())
	var b14 := _pc("2014", "Bard", 14, ["Peerless Skill"], {"Bardic Inspiration": [3, 0, "short"]})
	var b24 := _pc("2024", "Bard", 15, ["Peerless Skill"], {"Bardic Inspiration": [3, 0, "short"]})
	o = Again.options(b14, check) + Again.options(b24, check)
	ok("Peerless Skill: 2014 a d10 at 14, before the DM says; 2024 a d12 at 15, kept if it still fails", o.size() == 2 and int(o[0].die) == 10 and not o[0].failed and not o[0].get("keeps", false) and int(o[1].die) == 12 and o[1].failed and o[1].keeps, o)
	Play.set_inspired(f24, 8, "Lyra", "2024")
	ok("a bard's die and Tactical Mind that only make it together: both offered", _ids(f24, check.merged({"dc": 29})) == ["tactical", "bard"] and _ids(f24, check.merged({"dc": 30})).is_empty(), _ids(f24, check.merged({"dc": 29})))
	var death := {"kind": "save", "d": 1, "dc": 10, "nat": true}
	var miss := {"kind": "attack", "d": 6, "missed": true}
	ok("a missed attack: Stroke of Luck, a hit in 2014 and a 20 in 2024; 2024's Peerless Skill, not 2014's", Again.options(r14, miss).map(func(x): return x.btn) == ["Stroke of Luck: a hit"]
		and Again.options(r24, miss).map(func(x): return x.btn) == ["Stroke of Luck: a 20"] and _ids(b24, miss) == ["peerless"] and _ids(b14, miss).is_empty())
	ok("…a 1 on the d20: no die turns it; not known to have missed, or a hit made of it: nothing asked", _ids(b24, miss.merged({"d": 1}, true)).is_empty() and _ids(r14, miss.merged({"d": 1}, true)) == ["stroke"]
		and _ids(r24, {"kind": "attack", "d": 6}).is_empty() and _ids(r14, miss.merged({"sure": true})).is_empty())
	# A bard's die on an attack (Duet's list, 2026-12-29, #18): 2024's when it missed, 2014's before the DM says.
	var going := {"kind": "attack", "d": 6, "told": true}
	ok("a 2024 bard's die: on an attack that missed, not asked before the DM's device says; with none to say, the player does", _ids(f24, miss) == ["bard"] and _ids(f24, going).is_empty() and _ids(f24, going.merged({"told": false}, true)) == ["bard"], [_ids(f24, miss), _ids(f24, going)])
	ok("…a natural 1 misses with it too", _ids(f24, miss.merged({"d": 1}, true)).is_empty())
	var might := {"kind": "save", "d": 2, "bonus": 1, "might": 16}
	Play.set_inspired(r14, 8, "Lyra", "2014")
	ok("…a 2014 bard's: before it, not on the miss", _ids(r14, going) == ["bard"] and _ids(r14, miss) == ["stroke"], [_ids(r14, going), _ids(r14, miss)])
	ok("Indomitable Might's 16: a DC 16 is made, nothing asked; a DC 17 the d8 can't reach from 3, neither; from 9 it can", _ids(r14, might.merged({"dc": 16})).is_empty()
		and _ids(r14, might.merged({"dc": 17})).is_empty() and _ids(r14, might.merged({"dc": 17, "d": 8}, true)) == ["bard"], [_ids(r14, might.merged({"dc": 17})), _ids(r14, might.merged({"dc": 17, "d": 8}, true))])
	Play.drop_inspired(r14)
	ok("a death save's 1: a new roll, not a die added to it", _ids(f24, death) == ["indomitable"], _ids(f24, death))
	_one_die(f24, f14)

# "You can reroll only one of the dice" (SRD 5.1; 5.2 the same): the lower one, and the other stays.
func _one_die(_f24: Dictionary, f14: Dictionary) -> void:
	var f24 := _pc("2024", "Fighter", 9, ["Indomitable"], {"Indomitable": [1, 0, "long"]})
	var q := {"kind": "save", "bonus": 1, "dc": 15}
	var dis := q.merged({"mode": "dis", "d": 4, "dice": [11, 4]})
	var adv := q.merged({"mode": "adv", "d": 11, "dice": [4, 11]})
	ok("disadvantage, 4 and 11, DC 15: the 11 stays, so 2014's can't make it and isn't asked; at DC 12 it is", _ids(f14, dis).is_empty() and _ids(f14, dis.merged({"dc": 12}, true)) == ["indomitable"], [_ids(f14, dis), _ids(f14, dis.merged({"dc": 12}, true))])
	ok("…2024's + 9 can: 11 + 1 + 9 makes 21, not 22", _ids(f24, dis.merged({"dc": 21}, true)) == ["indomitable"] and _ids(f24, dis.merged({"dc": 22}, true)).is_empty())
	ok("…advantage: a 20 on the new one makes 21", _ids(f14, adv.merged({"dc": 21}, true)) == ["indomitable"] and _ids(f14, adv.merged({"dc": 22}, true)).is_empty())
	ok("…a hidden DC: two 4s with disadvantage, a new die changes nothing in 2014", _ids(f14, dis.merged({"dc": 0, "dice": [4, 4]}, true)).is_empty() and _ids(f24, dis.merged({"dc": 0, "dice": [4, 4]}, true)) == ["indomitable"] and _ids(f14, dis.merged({"dc": 0}, true)) == ["indomitable"])
	ok("…a death save with two 1s: nothing", _ids(f24, {"kind": "save", "mode": "dis", "d": 1, "dice": [1, 1], "dc": 10, "nat": true}).is_empty())
	var notes := [adv, dis.merged({"dc": 12}, true), q.merged({"mode": "dis", "d": 4, "dice": []}), q.merged({"d": 4})].map(func(x): return str(Again.options(f14, x)[0].note).get_slice("rest. ", 1))
	ok("…and the card says which", notes == ["Only the 4 is rolled again; the 11 stays, and the higher counts.", "Only the 4 is rolled again; the 11 stays, and the lower counts.",
		"Only your lower d20, and the lower of the two counts.", "The new roll counts, even if it's lower."], notes)

# ---------- the DM's save card ----------
func _card() -> Node:
	for n in root.get_children():
		if n.get_script() == load("res://ui/save_ask.gd") and not n.is_queued_for_deletion():
			return n
	return null

func _hit(id: String, more := {}) -> Dictionary:
	return {"id": id, "who": "The DM", "from": "A lich", "attack": "Hold Person", "ask": true, "save_ab": "wis", "dc": 15, "dmg": 10, "type": "psychic", "half": true, "to": "Wren"}.merged(more, true)

func _table(ch: Dictionary) -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()
		await _frames()
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.fight = {}
	net.turn = {}
	sheet = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sheet)
	await _frames()

func _saves() -> void:
	var f := _pc("2024", "Fighter", 9, ["Indomitable"], {"Indomitable": [1, 0, "long"]})
	await _table(f)
	Play.set_inspired(f, 8, "Lyra", "2024")
	var h := _hit("ag1")
	net._hit_in(h)
	await _frames()
	var pad := _card()
	var bonus := int(pad._bonus)
	pad._finish({"n": 8, "app": true})
	await _frames()
	var seen := _labels(root)
	ok("a failed save stays on its card: \"WIS save: failed\", its DC, both that can help, Keep the %d" % (8 + bonus), seen.has("WIS save: failed") and seen.has("DC 15") and seen.has("Indomitable: roll again, +9") and seen.has("+ d8 Inspiration")
		and seen.has("Keep the %d" % (8 + bonus)), seen)
	seed(7)
	tap_text("Indomitable: roll again, +9")
	await _frames()
	if _label(root, "+ d8 Inspiration") != null:
		tap_text("Keep the ", true)
		await _frames()
	var said := str(h.get("save_said", ""))
	var m := RegEx.create_from_string("d20 \\((\\d+), Indomitable: the 8 rolled again, (\\d+)\\) [+−] (\\d+) \\+ 9 Indomitable = (\\d+) vs DC 15").search(said)
	ok("Indomitable: the new roll counts with + 9, said on the save", m != null and m.get_string(1) == m.get_string(2) and int(m.get_string(4)) == int(m.get_string(1)) + bonus + 9 and (h.save_made == (int(m.get_string(4)) >= 15)), said)
	ok("…its use spent, the bard's die still held, and in the History line", _used(f, "Indomitable") == 1 and not Play.inspired(f).is_empty() and str(net.log_entry("ag1").get("save_roll", {})).contains("+ 9 Indomitable"), [f.resources, net.log_entry("ag1").get("save_roll")])
	Play.drop_inspired(f)
	var h2 := _hit("ag2")
	net._hit_in(h2)
	await _frames()
	_card()._finish({"n": 6, "app": true})
	await _frames()
	ok("none left and no die: the failed save goes straight on", _card() == null and h2.get("save_made", true) == false, _labels(root))
	# Kept.
	f.resources[0].used = 0
	var h3 := _hit("ag3")
	net._hit_in(h3)
	await _frames()
	_card()._finish({"n": 6, "app": true})
	await _frames()
	tap_text("Keep the ", true)
	await _frames()
	ok("Keep: the save fails as it was, nothing spent", h3.get("save_made", true) == false and not str(h3.save_said).contains("Indomitable") and _used(f, "Indomitable") == 0, h3.get("save_said"))
	# With two d20s: one of them again, on the card's own roll.
	for mode in ["adv", "dis"]:
		var bad := []
		var tried := 0
		for i in 40:
			f.resources[0].used = 0
			var hx := _hit("agx%s%d" % [mode, i], {"dc": 26 if mode == "adv" else 24})
			net._hit_in(hx)
			await _frames(2)
			var c := _card()
			c._mode = 1 if mode == "adv" else 2
			seed(i)
			c._roll()
			await _frames(3)
			var two := RegEx.create_from_string("Only the (\\d+) is rolled again; the (\\d+) stays").search(" ".join(_labels(root)))
			if two == null:
				if _card() != null:
					bad.append(_labels(root))
				continue
			tried += 1
			tap_text("Indomitable: roll again, +9")
			await _frames(3)
			var sx := str(hx.get("save_said", ""))
			var mx := RegEx.create_from_string("d20 \\((\\d+), %s: (\\d+) and (\\d+); Indomitable: the (\\d+) rolled again, (\\d+) beside the (\\d+)\\)" % ("advantage" if mode == "adv" else "disadvantage")).search(sx)
			if mx == null:
				bad.append(sx)
				continue
			var g := range(1, 7).map(func(k): return int(mx.get_string(k)))
			if g[3] != mini(g[1], g[2]) or g[5] != maxi(g[1], g[2]) or g[0] != (maxi(g[4], g[5]) if mode == "adv" else mini(g[4], g[5])) or g[3] != int(two.get_string(1)) or g[5] != int(two.get_string(2)):
				bad.append(sx)
		ok("a save with %s, Indomitable: the lower d20 again, the other stays (%d saves)" % ["advantage" if mode == "adv" else "disadvantage", tried], tried >= 8 and bad.is_empty(), [tried, bad.slice(0, 3)])
	f.resources[0].used = 0
	# The DC hidden: asked on any roll, without telling it.
	var h4 := _hit("ag4", {"hide_dc": true})
	net._hit_in(h4)
	await _frames()
	_card()._finish({"n": 17, "app": true})
	await _frames()
	seen = _labels(_card())
	ok("a hidden DC: \"DID IT FAIL?\", on a save it makes too, and no DC told", seen.has("DID IT FAIL?") and seen.has("DC hidden") and not seen.any(func(l): return l.contains("15")), seen)
	tap_text("No, keep it")
	await _frames()
	ok("…No, keep it: goes on", h4.get("save_made", false) == true and _used(f, "Indomitable") == 0, h4.get("save_said"))
	# Indomitable Might makes the save by itself: a bard's die isn't asked about.
	var bb := _pc("2024", "Barbarian", 18, ["Indomitable Might"])
	await _table(bb)
	Play.set_inspired(bb, 8, "Lyra", "2024")
	var hm := _hit("ag4m", {"save_ab": "str"})
	net._hit_in(hm)
	await _frames()
	_card()._finish({"n": 2, "app": true})
	await _frames()
	ok("Indomitable Might's 16 makes a DC 15 on a 2: no question, the bard's die still held", _card() == null and hm.get("save_made", false) == true and not Play.inspired(bb).is_empty(), [hm.get("save_said"), _labels(root)])
	# Dark One's Own Luck on a save.
	var w := _pc("2024", "Warlock", 6, ["Dark One's Own Luck"], {"Dark One's Own Luck": [3, 0, "long"]})
	await _table(w)
	var h5 := _hit("ag5", {"save_ab": "str"})
	net._hit_in(h5)
	await _frames()
	bonus = int(_card()._bonus)
	_card()._finish({"n": 14 - bonus, "app": true})
	await _frames()
	tap_text("Dark One's Own Luck: + 1d10")
	await _frames()
	ok("Dark One's Own Luck: its d10 makes a 14 against DC 15", h5.get("save_made", false) == true and str(h5.save_said).contains("Dark One's Own Luck = ") and _used(w, "Dark One's Own Luck") == 1, h5.get("save_said"))

	# Two saves at once (two traps, two spells): one Indomitable helps one of them.
	var two := _pc("2024", "Fighter", 9, ["Indomitable"], {"Indomitable": [1, 0, "long"]})
	await _table(two)
	var ha := _hit("ag6", {"dc": 28})
	var hb := _hit("ag7", {"dc": 28, "attack": "Fear"})
	for x in [ha, hb]:
		net._hit_in(x)
	await _frames()
	for id in ["ag6", "ag7"]:
		net._save_pads[id]._finish({"n": 8, "app": true})
	await _frames()
	var offered := _labels(root).count("Indomitable: roll again, +9")
	tap_text("Indomitable: roll again, +9")
	await _frames()
	tap_text("Indomitable: roll again, +9")
	await _frames()
	var help := [ha, hb].map(func(x): return str(x.get("save_said", "")).contains("+ 9 Indomitable"))
	ok("two saves asked at once, one Indomitable: it rolls one of them again, the other says it's used", offered == 2 and help.count(true) == 1 and _used(two, "Indomitable") == 1
		and [ha, hb].any(func(x): return str(x.get("save_said", "")).contains("used on another roll already")), [offered, ha.get("save_said"), hb.get("save_said"), two.resources])

# ---------- the sheet's own rolls ----------
func _checks() -> void:
	var f := _pc("2024", "Fighter", 5, ["Tactical Mind"], {"Second Wind": [3, 0, "short"]})
	await _table(f)
	net._out.clear()
	sheet._roll_check("Athletics check", 7, "check", "str")
	await _frames()
	var seen := _labels(root)
	var first: Array = _sent(net, "log")
	ok("a check: \"DID IT FAIL?\", Tactical Mind or No, keep it", seen.has("DID IT FAIL?") and seen.has("Tactical Mind: + 1d10") and seen.has("No, keep it"), seen)
	ok("…the roll is in History already, for the DM to answer", first.size() == 1 and str(first[0].e.what) == "Athletics check", first)
	tap_text("Tactical Mind: + 1d10")
	await _frames()
	ok("…its d10 on it: \"DID IT MAKE IT?\", nothing spent yet", _labels(root).has("DID IT MAKE IT?") and _used(f, "Second Wind") == 0, _labels(root))
	tap_text("It still failed")
	await _frames()
	var logs: Array = _sent(net, "log")
	ok("…It still failed: the Second Wind isn't spent, and it says so", _used(f, "Second Wind") == 0 and str(logs).contains("it still fails, so the use isn"), [f.resources, logs])
	ok("…one History line, now with the d10", logs.size() == 2 and str(logs[0].e.id) == str(logs[1].e.id) and int(logs[1].e.total) > int(logs[0].e.total) and str(logs[1].e.rolls).contains("Tactical Mind"), logs)
	sheet._roll_check("Athletics check", 7, "check", "str")
	await _frames()
	tap_text("Tactical Mind: + 1d10")
	await _frames()
	tap_text("Yes")
	await _frames()
	ok("…Yes: one Second Wind spent", _used(f, "Second Wind") == 1, f.resources)
	net._out.clear()
	sheet._roll_check("Stealth check", 3, "check", "dex")
	await _frames()
	tap_text("No, keep it")
	await _frames()
	logs = _sent(net, "log")
	ok("No, keep it: nothing spent, still one line in History", _used(f, "Second Wind") == 1 and logs.size() == 2 and str(logs[0].e.id) == str(logs[1].e.id) and int(logs[0].e.total) == int(logs[1].e.total), logs)
	# A DC the app knows.
	var made := false
	var lost := false
	var bad := []
	for i in 60:
		f.resources[0].used = 0
		var res := []
		var go := func(): res.append(await sheet._d20("check", "wis", 0, "Medicine: stabilize Kenny (DC 10)", "", {"dc": 10}))
		go.call()
		await _frames(3)
		if _label(root, "Tactical Mind: + 1d10") == null:
			if res.is_empty() or int(res[0][1]) < 10:
				bad.append(res)
			continue
		if not _labels(root).has("DC 10") or _labels(root).has("DID IT FAIL?"):
			bad.append(_labels(root))
		tap_text("Tactical Mind: + 1d10")
		await _frames(3)
		var good: bool = int(res[0][1]) >= 10
		made = made or good
		lost = lost or not good
		if _used(f, "Second Wind") != (1 if good else 0):
			bad.append([res, f.resources])
	ok("a DC of 10 the app knows: asked only on a fail; spent when it made it, kept when it still failed", made and lost and bad.is_empty(), [made, lost, bad])
	# A 20 on the d20.
	var r := _pc("2014", "Rogue", 20, ["Stroke of Luck"], {"Stroke of Luck": [1, 0, "short"]})
	await _table(r)
	var got := []
	var roll := func(): got.append(await sheet._d20("check", "dex", 11, "Stealth check"))
	for i in 30:
		seed(i)
		got.clear()
		roll.call()
		await _frames()
		if tap_text("Stroke of Luck: a 20"):
			break
	await _frames()
	ok("Stroke of Luck: the check is a 20 + 11, spent", got.size() == 1 and int(got[0][1]) == 31 and int(got[0][2]) == 20 and _used(r, "Stroke of Luck") == 1, got)

# ---------- a door, a death save ----------
func _others() -> void:
	var Door = load("res://ui/door_card.gd")
	var Checks = load("res://core/checks.gd")
	var f := _pc("2024", "Fighter", 5, ["Tactical Mind"], {"Second Wind": [3, 0, "short"]})
	await _table(f)
	var c := {"name": "Force it open", "skill": "Athletics", "ability": "str"}
	var ro := {"d": 5, "dice": [5], "bonus": 6, "minus": 0, "total": 11, "dc": 12, "ok": false, "line": "", "label": "Athletics"}
	var done := []
	var go := func():
		await Door._again(sheet, sheet.t, f, c, ro, false)
		done.append(1)
	go.call()
	await _frames()
	ok("a door that held by 1: its card offers Tactical Mind", _labels(root).has("Force it open: failed") and _labels(root).has("Tactical Mind: + 1d10"), _labels(root))
	ok("…its DC stays the DM's", _labels(root).has("DC hidden") and not _labels(root).any(func(l): return l.contains("DC 12")), _labels(root))
	tap_text("Tactical Mind: + 1d10")
	await _frames()
	ok("…with the d10 it opens, and the sum says why", done.size() == 1 and ro.ok and int(ro.total) >= 12 and Checks.sum_said(ro).contains("Tactical Mind = %d" % int(ro.total)) and _used(f, "Second Wind") == 1, ro)
	# The map goes while it's asked (the table closed): the question goes too, nothing spent.
	var map := Control.new()
	root.add_child(map)
	f.resources[0].used = 0
	var gone := []
	var ro2 := {"d": 5, "dice": [5], "bonus": 6, "minus": 0, "total": 11, "dc": 12, "ok": false, "line": "", "label": "Athletics"}
	var go2 := func():
		await Door._again(map, sheet.t, f, c, ro2, false)
		gone.append(1)
	go2.call()
	await _frames()
	var up := _label(root, "Tactical Mind: + 1d10") != null
	map.queue_free()
	await _frames()
	ok("a door's map gone while it's asked: the question goes, no Second Wind spent", up and gone.size() == 1 and _label(root, "Tactical Mind: + 1d10") == null and _used(f, "Second Wind") == 0 and not ro2.ok, [up, gone, f.resources])
	# A death save failed, rolled again with Indomitable.
	var d := _pc("2024", "Fighter", 9, ["Indomitable"], {"Indomitable": [1, 0, "long"]})
	await _table(d)
	var asked := false
	for i in 40:
		Play.damage(d, int(Rules.compute(d).hitPoints.current)) if i == 0 else null
		Play.set_death_saves(d, 0, 0)
		d.resources[0].used = 0
		var out := []
		var dgo := func(): out.append(await load("res://ui/death_saves.gd").roll(self, sheet.t, d, false, Callable()))
		seed(i)
		dgo.call()
		await _frames()
		if tap_text("Indomitable: roll again, +9"):
			await _frames()
			asked = out.size() == 1 and str(out[0].said).contains("rolled again") and _used(d, "Indomitable") == 1 and (int(out[0].d) == 1 or int(out[0].fail) == 0)
			ok("a failed death save: Indomitable rolls it again, + 9", asked, out)
			break
	if not asked:
		ok("a failed death save asked", false, [_labels(root), Play.death_state(d)])
	sheet.queue_free()
	await _frames()

# ---------- an attack that missed ----------
# The player's sheet and the DM's card in one: what the sheet sends is put through the DM's side of it (ui/hit_card.gd).
const RAPIER := {"name": "Rapier", "kind": "weapon", "ab": "dex", "toHit": 8, "damage": "1d8+3 Piercing", "notes": "Finesse", "range": 5}

func _at_table(ch: Dictionary, ac: int, more := {}) -> Dictionary:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 2, "r": 1, "hp": 200, "hp_max": 200, "ac": ac}.merged(more, true)]}]
	net.shared_file = "t.jpg"
	net.combat_log.clear()
	net._out.clear()
	HitCard._judged.clear()
	if root.has_node("HitCards/Box"):
		for c in root.get_node("HitCards/Box").get_children():
			c.free()
	await _table(ch)
	return ch.maps[0].tokens[1]

func _dm(r: Dictionary) -> Dictionary:
	net.role = "host"
	HitCard.player_attack(self, Themes.get_theme("obsidian"), r, net)
	net.role = "guest"
	net.combat_changed.emit()
	await _frames()
	return net.log_entry(str(r.get("log", "")))

func _rows() -> Array:
	return root.get_node("HitCards/Box").get_children().map(func(h): return h.get_meta("hits").size())

# An attack as rail_attack sends it, with this d20.
func _swing(d: int, dmg: int, rolls: Array, more := {}) -> Dictionary:
	net._out.clear()
	sheet._send_attack("Rapier", d + 8, false, dmg, "piercing", false, {"rolls": sheet._hit_rolls(["To hit: d20 (%d) + 8 = %d" % [d, d + 8], d + 8, d, [], ""]) + rolls, "critical": false}.merged(more, true))
	await _frames()
	return _sent(net, "attack")[-1]

func _attacks() -> void:
	var dice := [{"t": "damage 1d8 (4) + 3 = 7 piercing"}, {"t": "Sneak Attack: 10d6 (3, 3, 3, 3, 3, 3, 3, 3, 3, 3) = 30 piercing (advantage)"}, {"t": "Hex: 1d6 (5) = 5 necrotic"},
		{"t": "Colossus Slayer: 1d8 (8) = 8 piercing, if it was hurt before this hit"}]
	# 2014: the miss is a hit.
	var r14 := _pc("2014", "Rogue", 20, ["Stroke of Luck"], {"Stroke of Luck": [1, 0, "short"]})
	var foe: Dictionary = await _at_table(r14, 25)
	var a: Dictionary = await _swing(9, 37, dice.slice(0, 2))
	ok("the attack goes with its History line's id; nothing asked before the DM's device says it missed", str(a.get("log", "")) != "" and _label(root, "YOU CAN STILL") == null, a)
	var e: Dictionary = await _dm(a)
	var seen := _labels(root)
	ok("17 against AC 25: \"Rapier: missed\", a hit or keep the miss, and no AC told", e.get("miss", false) and seen.has("Rapier: missed") and seen.has("Stroke of Luck: a hit") and seen.has("Keep the miss") and seen.has("d20 (9) + 8 = 17 · Sorrel"), [e, seen])
	net._out.clear()
	tap_text("Stroke of Luck: a hit")
	await _frames()
	var b: Dictionary = _sent(net, "attack")[-1]
	ok("Stroke of Luck, 2014: the same attack once more, sure to hit, not a critical hit; spent", b.log == a.log and b.again and b.sure and not b.crit and int(b.dmg) == 37 and int(b.roll) == 17 and _used(r14, "Stroke of Luck") == 1, b)
	e = await _dm(b)
	ok("…the same History line, now a hit for 37, and one row on the DM's card", not e.miss and int(e.taken) == 37 and int(foe.hp) == 163 and net.combat_log.filter(func(x): return x.get("k") == "hit").size() == 1 and _rows() == [1], [e, foe.hp, _rows()])
	ok("…both say why", str(e.how).contains("17, Stroke of Luck, vs AC 25") and str(e.rolls).contains("the miss is a hit"), e)
	await _dm(b)
	ok("sent twice: it hits once", int(foe.hp) == 163, foe.hp)
	a = await _swing(9, 7, dice.slice(0, 1))
	var left: Array = sheet._turn_wait.duplicate()  # (every attack has an id since 2026-12-26, so r.log doesn't tell)
	e = await _dm(a)
	ok("none left: nothing asked", left.is_empty() and _label(root, "YOU CAN STILL") == null, [a, left])
	# 2024: a 20, a critical hit: only its dice once more.
	var r24 := _pc("2024", "Rogue", 20, ["Stroke of Luck"], {"Stroke of Luck": [1, 0, "short"]})
	foe = await _at_table(r24, 25)
	a = await _swing(9, 42, dice, {"parts": [{"n": 5, "type": "necrotic"}]})
	await _dm(a)
	net._out.clear()
	tap_text("Stroke of Luck: a 20")
	await _frames()
	b = _sent(net, "attack")[-1]
	var again: Array = (b.rolls as Array).map(func(x): return str(x.t)).filter(func(x): return x.begins_with("Critical, its dice again: "))
	var sum := 0
	for x in again:
		sum += int(x.get_slice(" = ", 1).get_slice(" ", 0))
	ok("Stroke of Luck, 2024: a 28, a critical hit; the dice once more, not the 3 nor an \"if\"", b.crit and int(b.roll) == 28 and again.size() == 3 and again[0].begins_with("Critical, its dice again: 1d8 (") and not again[0].contains(" + ")
		and again[1].contains("10d6 (") and int(b.dmg) == 42 + sum, b)
	ok("…each type its own", int(b.parts[0].n) == 5 + int(again[2].get_slice(" = ", 1).get_slice(" ", 0)), [b.parts, again])
	e = await _dm(b)
	ok("…it hits on that line", not e.miss and int(e.taken) == int(b.dmg) and int(foe.hp) == 200 - int(b.dmg), [e, foe.hp])
	# A critical hit already if it hits (a creature that can't move): its dice were doubled.
	r24.resources[0].used = 0
	a = await _swing(9, 7, dice.slice(0, 1), {"critical": true})
	await _dm(a)
	net._out.clear()
	tap_text("Stroke of Luck: a 20")
	await _frames()
	b = _sent(net, "attack")[-1]
	ok("dice doubled already: not again", b.crit and int(b.dmg) == 7, b)
	await _dm(b)
	# Kept; a hit; the DM calling it a hit with the question up.
	r24.resources[0].used = 0
	a = await _swing(9, 7, dice.slice(0, 1))
	await _dm(a)
	net._out.clear()
	tap_text("Keep the miss")
	await _frames()
	ok("Keep the miss: nothing sent, nothing spent", _sent(net, "attack").is_empty() and _used(r24, "Stroke of Luck") == 0 and sheet._asks.is_empty(), [_sent(net, "attack"), sheet._asks])
	a = await _swing(18, 7, dice.slice(0, 1))
	await _dm(a)
	ok("a hit: nothing asked", _label(root, "YOU CAN STILL") == null)
	a = await _swing(9, 7, dice.slice(0, 1))
	await _dm(a)
	var up := _label(root, "YOU CAN STILL") != null
	net._log_merge({"id": a.log, "miss": false})
	net.combat_changed.emit()
	await _frames()
	ok("the DM calls it a hit meanwhile: the question goes, nothing spent", up and _label(root, "YOU CAN STILL") == null and _used(r24, "Stroke of Luck") == 0 and sheet._asks.is_empty(), [up, _labels(root)])
	e = await _dm(a.merged({"again": true, "crit": true}))
	ok("…and once more from the player then: not taken", not e.has("again"), e)
	# The sheet made anew (a phone turned) with the question up.
	a = await _swing(9, 7, dice.slice(0, 1))
	await _dm(a)
	var was := sheet
	sheet = load("res://ui/sheet.gd").new().setup(r24)
	root.add_child(sheet)
	was.queue_free()
	await _frames(8)
	ok("a phone turned with it open: asked again on the new sheet", _label(root, "Stroke of Luck: a 20") != null and sheet._asks.size() == 1, [_labels(root), sheet._asks.size()])
	tap_text("Keep the miss")
	await _frames()
	# A natural 1, known here to miss.
	var got := []
	var roll := func(): got.append(await sheet._hit_roll(8, "Rapier", RAPIER))
	for i in 200:
		seed(i)
		got.clear()
		roll.call()
		await _frames(2)
		if _label(root, "Stroke of Luck: a 20") != null:
			break
	var one := _labels(root).has("Rapier: missed")
	tap_text("Stroke of Luck: a 20")
	await _frames()
	ok("a natural 1 is asked at once: a 20 in 2024", one and got.size() == 1 and int(got[0][2]) == 20 and int(got[0][1]) == 28 and _used(r24, "Stroke of Luck") == 1, got)
	r14.resources[0].used = 0
	await _at_table(r14, 25)
	for i in 200:
		seed(i)
		got.clear()
		roll.call()
		await _frames(2)
		if tap_text("Stroke of Luck: a hit"):
			break
	await _frames()
	ok("…2014: a hit whatever its total, not read as a 1, nor a critical hit", got.size() == 1 and int(got[0][2]) == 2 and int(got[0][1]) == 9 and got[0][5] == true, got)
	net._out.clear()
	r14.resources[0].used = 0  # (one left, and still nothing to wait for)
	sheet._send_attack("Rapier", 9, false, 7, "piercing", false, {"rolls": sheet._hit_rolls(got[0]) + dice.slice(0, 1)})
	await _frames()
	b = _sent(net, "attack")[-1]
	ok("…sent as sure to hit", b.get("sure", false) and sheet._turn_wait.is_empty(), [b, sheet._turn_wait])
	# Peerless Skill: the DM's device says whether the die made it.
	var bard := _pc("2024", "Bard", 14, ["Peerless Skill"], {"Bardic Inspiration": [3, 0, "short"]})
	foe = await _at_table(bard, 18)
	a = await _swing(9, 7, dice.slice(0, 1))
	await _dm(a)
	net._out.clear()
	tap_text("Peerless Skill: + 1d10")
	await _frames()
	b = _sent(net, "attack")[-1]
	ok("Peerless Skill: its d10 on the 17, sent again, not spent yet", int(b.roll) > 17 and int(b.roll) <= 27 and b.again and _used(bard, "Bardic Inspiration") == 0 and _label(root, "DID IT MAKE IT?") == null, b)
	e = await _dm(b)
	ok("…18 or more hits AC 18: one Bardic Inspiration spent", not e.miss and int(foe.hp) == 193 and _used(bard, "Bardic Inspiration") == 1, [e, bard.resources])
	foe = await _at_table(bard, 30)
	a = await _swing(9, 7, dice.slice(0, 1))
	await _dm(a)
	net._out.clear()
	tap_text("Peerless Skill: + 1d10")
	await _frames()
	e = await _dm(_sent(net, "attack")[-1])
	ok("…still a miss against AC 30: none spent, and it says so", e.miss and int(foe.hp) == 200 and _used(bard, "Bardic Inspiration") == 1 and _labels(root).any(func(l): return l.contains("it still misses")) and _label(root, "YOU CAN STILL") == null, [e, _labels(root)])
	# A 2024 bard's die held by someone else: the roll goes, and it's asked once the DM's device says it missed.
	var fan := _pc("2024", "Fighter", 5, [], {})
	Play.set_inspired(fan, 8, "Lyra", "2024")
	foe = await _at_table(fan, 18)
	got.clear()
	roll.call()
	await _frames(4)
	ok("a 2024 bard's die: not asked as the attack is rolled", got.size() == 1 and _card() == null and not Play.inspired(fan).is_empty(), got)
	a = await _swing(9, 7, dice.slice(0, 1))
	await _dm(a)
	net._out.clear()
	var asks := tap_text("+ d8 Inspiration")
	await _frames()
	b = _sent(net, "attack")[-1] if _sent(net, "attack").size() else {}
	ok("…it missed: asked, the d8 on the 17, sent again, and the die is used", asks and int(b.get("roll", 0)) > 17 and int(b.get("roll", 0)) <= 25 and b.get("again", false) and Play.inspired(fan).is_empty(), [asks, b])
	e = await _dm(b)
	ok("…and it hits AC 18", not e.get("miss", false) and int(foe.hp) == 193, [e, foe.hp])
	# Two misses with one Bardic Inspiration left: the second waits for the first one's answer.
	for ac in [18, 30]:
		var lore := _pc("2024", "Bard", 14, ["Peerless Skill"], {"Bardic Inspiration": [3, 2, "short"]})
		await _at_table(lore, ac)
		var a1: Dictionary = await _swing(9, 7, dice.slice(0, 1))
		var a2: Dictionary = await _swing(9, 7, dice.slice(0, 1))
		await _dm(a1)
		await _dm(a2)
		net._out.clear()
		tap_text("Peerless Skill: + 1d10")
		await _frames(8)
		var waits := _label(root, "Peerless Skill: + 1d10") == null
		await _dm(_sent(net, "attack")[-1])
		await _frames(6)
		var more := _label(root, "Peerless Skill: + 1d10") != null
		ok("two misses, one Bardic Inspiration: %s" % ("the first one's die hit, so the second isn't asked about" if ac == 18 else "the first still missed and it's not spent, so the second is asked"),
			waits and more == (ac == 30) and _used(lore, "Bardic Inspiration") == (3 if ac == 18 else 2), [waits, more, lore.resources])
		tap_text("Keep the miss")
		await _frames()
	# Graze's damage on the miss is given back; the DM's cover stays.
	r14.resources[0].used = 0
	foe = await _at_table(r14, 25)
	a = await _swing(9, 7, dice.slice(0, 1), {"mastery": {"p": "Graze", "mod": 3, "dc": 13}})
	await _dm(a)
	var grazed := int(foe.hp)
	var holder: Node = root.get_node("HitCards/Box").get_child(-1)
	net.role = "host"
	HitCard._dm_cover(self, Themes.get_theme("obsidian"), net, holder.get_meta("s"), holder, 2)
	net.role = "guest"
	net._out.clear()
	tap_text("Stroke of Luck: a hit")
	await _frames()
	e = await _dm(_sent(net, "attack")[-1])
	ok("a miss that grazed for 3, turned: 7 in all, the DM's cover kept", grazed == 197 and int(foe.hp) == 193 and str(e.how).contains("AC 27"), [grazed, foe.hp, e])

# ---------- the player's own dice ----------
func _pad() -> Node:
	for n in root.get_children():
		if n.get_script() == RollPad and not n.is_queued_for_deletion():
			return n
	return null

func _type(n: int) -> bool:
	var p := _pad()
	if p == null:
		return false
	p._finish({"n": n, "total": n + p.bonus})
	await _frames()
	return true

func _real() -> void:
	RollPad.set_real_dice(true)
	var f := _pc("2024", "Fighter", 9, ["Indomitable", "Tactical Mind"], {"Indomitable": [1, 0, "long"], "Second Wind": [3, 0, "short"]})
	await _table(f)
	var got := []
	var save := func(): got.append(await sheet._d20("save", "wis", 1, "WIS save", "", {"dc": 15}))
	save.call()
	await _frames()
	await _type(6)
	tap_text("Indomitable: roll again, +9")
	await _frames()
	var asked := _pad() != null and got.is_empty()
	await _type(8)
	ok("real dice: Indomitable asks what the new d20 showed, and it counts, + 9", asked and got.size() == 1 and int(got[0][1]) == 18 and int(got[0][2]) == 8 and _used(f, "Indomitable") == 1, got)
	f.resources[0].used = 0
	got.clear()
	save.call()
	await _frames()
	await _type(6)
	tap_text("Indomitable: roll again, +9")
	await _frames()
	_pad()._finish({"cancel": true})
	await _frames()
	ok("…its pad closed: not used, the 7 stays", got.size() == 1 and int(got[0][1]) == 7 and _used(f, "Indomitable") == 0, [got, f.resources])
	# Two d20s of their own: only the one kept was typed.
	for mode in ["adv", "dis"]:
		got.clear()
		f.resources[0].used = 0
		var two := func(): got.append(await sheet._d20("save", "wis", 1, "WIS save", "", {"dc": 15, mode: ["a test"]}))
		two.call()
		await _frames()
		await _type(4)
		tap_text("Indomitable: roll again, +9")
		await _frames()
		var says := _labels(_pad())
		await _type(8)
		ok("…with %s: \"Roll your lower d20 again\", and the one they kept counts" % mode, says.has("Roll your lower d20 again, then enter the %s of the two." % ("higher" if mode == "adv" else "lower")) and got.size() == 1 and int(got[0][1]) == 18, [says, got])
	var low := true
	for i in 12:
		got.clear()
		f.resources[0].used = 0
		var dis := func(): got.append(await sheet._d20("save", "wis", 1, "WIS save", "", {"dc": 15, "dis": ["a test"]}))
		dis.call()
		await _frames()
		await _type(4)
		tap_text("Indomitable: roll again, +9")
		await _frames()
		_pad()._finish({"app": true})
		await _frames()
		low = low and _pad() != null and _labels(_pad()).any(func(l): return l.contains("your other d20"))
		await _type(6)
		low = low and got.size() == 1 and int(got[0][2]) <= 6
	ok("…the app rolls it for them: asks what the other shows, and the lower counts", low, got)
	# Advantage, the 4 kept typed, the app rolls the lower one: it's not the 4 that goes.
	got.clear()
	f.resources[0].used = 0
	var adv := func(): got.append(await sheet._d20("save", "wis", 1, "WIS save", "", {"dc": 15, "adv": ["a test"]}))
	adv.call()
	await _frames()
	await _type(4)
	tap_text("Indomitable: roll again, +9")
	await _frames()
	_pad()._finish({"app": true})
	await _frames()
	ok("…with advantage: \"the lower d20 rolled again\", beside the 4 that stays", got.size() == 1 and int(got[0][2]) >= 4 and str(got[0][3]).contains("Indomitable: the lower d20 rolled again, ") and str(got[0][3]).contains(" beside the 4"), got)
	f.resources[0].used = 0
	got.clear()
	var check := func(): got.append(await sheet._d20("check", "str", 7, "Athletics check", "", {"dc": 15}))
	check.call()
	await _frames()
	await _type(4)
	tap_text("Tactical Mind: + 1d10")
	await _frames()
	await _type(5)
	ok("…Tactical Mind's d10, typed: 16 makes DC 15, one spent", got.size() == 1 and int(got[0][1]) == 16 and _used(f, "Second Wind") == 1, [got, f.resources])
	var r := _pc("2024", "Rogue", 20, ["Stroke of Luck"], {"Stroke of Luck": [1, 0, "short"]})
	await _at_table(r, 25)
	var a: Dictionary = await _swing(9, 7, [{"t": "damage 1d8 (yours: 4) + 3 = 7 piercing"}])
	await _dm(a)
	net._out.clear()
	tap_text("Stroke of Luck: a 20")
	await _frames()
	asked = _pad() != null and _sent(net, "attack").is_empty()
	await _type(6)
	var sent: Array = _sent(net, "attack")
	ok("…a missed attack made a critical hit: its d8 once more is asked, 7 + 6", asked and sent.size() == 1 and int(sent[0].dmg) == 13 and sent[0].crit, sent)
	RollPad.set_real_dice(false)
	sheet.queue_free()
	await _frames()

# ---------- the phone turned while something's asked (main.gd _turn_later, ui/hold_turn.gd) ----------
# The app's own main screen: the sheet it makes anew on a turn waits for the answer.
func _until(done: Callable) -> bool:
	var since := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - since < 3000:
		await process_frame
	return done.call()

# The screen turned, as main.gd _fit_phone has it on a phone.
func _turn(to: Vector2i) -> void:
	root.content_scale_size = to
	root.size = to

func _turned() -> void:
	const TALL := Vector2i(412, 915)
	const WIDE := Vector2i(915, 412)
	net.role = ""
	_turn(TALL)
	var main = load("res://main.gd").new()
	load("res://ui/kit.gd").full(main)
	root.add_child(main)
	await _frames(6)
	var f := _pc("2024", "Fighter", 9, ["Indomitable"], {"Indomitable": [1, 0, "long"]})
	main.open_sheet(f)
	await _frames(6)
	var was = main.screen
	_turn(WIDE)
	await _frames()
	ok("turned with nothing asked: the wide screen at once", main._wide and main.screen != was)
	_turn(TALL)
	await _frames()
	# A concentration save that failed (DC 30), Indomitable asked.
	was = main.screen
	was._status_set("conc", "Bless")
	was._conc_roll([60], 2)
	await _frames()
	var asked := _label(root, "Indomitable: roll again, +9") != null
	_turn(WIDE)
	await _frames(20)
	ok("turned while Indomitable is asked: the question stays, and the sheet it's for", asked and _label(root, "Indomitable: roll again, +9") != null and main.screen == was and not main._wide, _labels(root).slice(-12))
	ok("…the save isn't decided", Play.concentration(f) == "Bless" and _used(f, "Indomitable") == 0, f.state)
	tap_text("Indomitable: roll again, +9")
	var came: bool = await _until(func(): return main._wide)
	await _frames(6)
	ok("…answered: rolled again, then the wide screen", came and main.screen != was and _used(f, "Indomitable") == 1 and Play.conc_due(f).is_empty(), [came, f.resources, f.state])
	ok("…and nothing more asked about a save that's made or lost", _label(root, "Roll CON save", true) == null, _labels(root))
	# Turned and turned back before the answer: the same sheet.
	_turn(TALL)
	await _until(func(): return not main._wide)
	await _frames()
	was = main.screen
	f.resources[0].used = 0
	var got := []
	var roll := func(): got.append(await was._d20("save", "wis", 1, "WIS save", "", {"dc": 30}))
	roll.call()
	await _frames()
	_turn(WIDE)
	await _frames(6)
	_turn(TALL)
	await _frames(6)
	tap_text("Keep the ", true)
	await _until(func(): return not main._turn_waits)
	ok("turned and turned back: the same sheet, its roll done", got.size() == 1 and main.screen == was and not main._wide, got)
	# The player's own dice: the pad's number goes to the sheet that asked.
	RollPad.set_real_dice(true)
	got.clear()
	roll.call()
	await _frames()
	_turn(WIDE)
	await _frames(6)
	var pad_at: Rect2 = _pad()._lift.get_child(0).get_global_rect() if _pad() != null else Rect2()
	ok("turned with the roll pad up: all of it on the screen, the keys beside the words", pad_at.has_area() and root.get_visible_rect().encloses(pad_at) and not _pad()._body.vertical, [pad_at, root.get_visible_rect()])
	await _type(20)
	came = await _until(func(): return main._wide)
	ok("…its 20 counts", came and got.size() == 1 and int(got[0][2]) == 20, got)
	RollPad.set_real_dice(false)
	# Arcane Recovery's window: its slot comes back.
	_turn(TALL)
	await _until(func(): return not main._wide)
	var z := _pc("2024", "Wizard", 2, ["Arcane Recovery"], {"Arcane Recovery": [1, 0, "long"]})
	z["spellSlots"] = {"pact": null, "standard": [{"level": 1, "max": 3, "used": 2}]}
	main.open_sheet(z)
	await _frames(6)
	main.screen._slots_back("Arcane Recovery")
	await _frames()
	_turn(WIDE)
	await _frames(6)
	var pressed := tap_text("Get 1 slot back")
	came = await _until(func(): return main._wide)
	ok("turned with Arcane Recovery's window up: the slot comes back", pressed and came and int(z.spellSlots.standard[0].used) == 1 and _used(z, "Arcane Recovery") == 1, [pressed, z.spellSlots, z.resources])
	# The list left with a question up: nothing's decided on a sheet that's gone.
	_turn(TALL)
	await _until(func(): return not main._wide)
	main.open_sheet(f)
	await _frames(6)
	was = main.screen
	f.resources[0].used = 0
	was._status_set("conc", "Bless")
	was._conc_roll([60], 2)
	await _frames()
	main.show_list()
	await _frames(6)
	ok("the sheet left while it's asked: the save is still owed, the spell still on", Play.concentration(f) == "Bless" and Play.conc_due(f).size() == 1 and _used(f, "Indomitable") == 0, f.state)
	main.queue_free()
	await _frames()
