# What can still help a roll that failed (core/again.gd, ui/again.gd; the user's pick A, 2026-12-25): Indomitable, the
# monk's point, Tactical Mind, Stroke of Luck, Dark One's Own Luck, Peerless Skill and a bard's die, on the save card,
# the sheet's rolls, a door and a death save. Every character is made in code.
# Run through tests/all.sh (again), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Again := preload("res://core/again.gd")
const Rules := preload("res://core/engine.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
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
	ok("a death save's 1: a new roll, not a die added to it", _ids(f24, death) == ["indomitable"], _ids(f24, death))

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
	ok("a door that held by 1: its card offers Tactical Mind", _labels(root).has("Force it open: failed") and _labels(root).has("DC 12"), _labels(root))
	tap_text("Tactical Mind: + 1d10")
	await _frames()
	ok("…with the d10 it opens, and the sum says why", done.size() == 1 and ro.ok and int(ro.total) >= 12 and Checks.sum_said(ro).contains("Tactical Mind = %d" % int(ro.total)) and _used(f, "Second Wind") == 1, ro)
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
