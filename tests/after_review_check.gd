# What the review of 2026-12-28 found, each put right: a Refresh from D&D Beyond keeps what only the app knows of a thing
# (core/refresh.gd), 2024's Heroic Inspiration on a check whose DC is hidden (ui/check_ask.gd), the DM's clock and 2014's
# Elemental Affinity (core/clock.gd), no alignment written (core/attune.gd), a druid's known forms saved from the turn and
# Dust of Disappearance taken back from friends too (ui/turn_ui.gd), Call a check's skill (ui/save_call.gd).
# The DM's assistant and Divine Eminence: tests/dm_do_check.gd.
# With tests/everyday_check.gd's helpers. Through tests/all.sh (after_review): its own settings.
extends "res://tests/everyday_check.gd"

const Attune := preload("res://core/attune.gd")
const Refresh := preload("res://core/refresh.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Clock := preload("res://core/clock.gd")
const Again := preload("res://core/again.gd")
const Call := preload("res://core/check_call.gd")
const CheckAsk := preload("res://ui/check_ask.gd")
const SaveCall := preload("res://ui/save_call.gd")
const SRD := preload("res://core/srd_items.gd")
const REVIEW := 28

func _run() -> void:
	_refreshed()
	await _alignment()
	_hidden_dc()
	_clock()
	await _forms_saved()
	for y in ["2014", "2024"]:
		await _dust_back(y)
	await _skill_kept()
	if ran != REVIEW:
		print("FAIL %d checks ran, not %d: one crashed on the way (or REVIEW is old)" % [ran, REVIEW])
		failed += 1
	print("after_review: %d failed" % failed)
	quit(1 if failed else 0)

# A download from D&D Beyond with these things in its gear.
static func _download(things: Array, al = null) -> Dictionary:
	var c := hero("Fighter", 5, things.map(func(n): return {"id": "i-" + n, "name": n, "quantity": 2, "equipped": false}), "2014", {"identity": {"name": "Eri", "alignment": al}})
	var base := {}
	for it in c["items"]:
		base[it.id] = ImportDDB.item_base(it)
	c["ddbBase"] = {"items": base}
	return c

func _refreshed() -> void:
	var things := ["Restorative Ointment", "Carpet of Flying", "Torch", "Rope"]
	var old := _download(things)
	for x in [["Restorative Ointment", "doses", 1], ["Carpet of Flying", "flies", "30"], ["Torch", "burnt", 1200]]:
		old["items"].filter(func(it): return it.name == x[0])[0][x[1]] = x[2]
	# (As it's saved and read back.)
	old = JSON.parse_string(JSON.stringify(old))
	var now := Refresh.merge(old, _download(things))
	var of := func(n: String) -> Dictionary: return now["items"].filter(func(it): return it.name == n)[0]
	ok("a Refresh keeps an open jar's doses", int(of.call("Restorative Ointment").get("doses", 0)) == 1, of.call("Restorative Ointment"))
	ok("…the carpet's size", str(of.call("Carpet of Flying").get("flies", "")) == "30", of.call("Carpet of Flying"))
	ok("…and what a torch burnt", int(of.call("Torch").get("burnt", 0)) == 1200, of.call("Torch"))
	ok("…a thing with none of these has none", of.call("Rope").keys().all(func(k): return not k in ["doses", "flies", "burnt"]), of.call("Rope"))

func _alignment() -> void:
	var tal := {"id": "tl", "name": "Talisman of Pure Good", "quantity": 1}.merged(SRD.find("Talisman of Pure Good", "2014"))
	var can := func(al) -> bool: return Attune.why_not(hero("Fighter", 5, [], "2014", {"identity": {"name": "Eri", "alignment": al}}), tal) == ""
	ok("no alignment written: attuning says nothing; an evil one is told", can.call(null) and can.call("") and can.call("Neutral Good") and not can.call("Lawful Evil"))
	await at_table("2014", [], {"identity": {"name": "Eri", "alignment": null}})
	sh._alignment_pick()
	await _frames(3)
	var l := root.find_children("*", "Label", true, false).filter(func(x): return x.text == "Lawful Good" and x.is_visible_in_tree())
	ok("the name's card: Lawful Good to pick", l.size() > 0)
	if l.size():
		tap(_up(l[-1]))
	await _frames(4)
	var me: Dictionary = JSON.parse_string(JSON.stringify(sh.ch))
	var got := func(al) -> String: return str(Refresh.merge(me, _download([], al)).identity.get("alignment"))
	ok("picked, and a Refresh keeps it while D&D Beyond has none", str(me.identity.alignment) == "Lawful Good" and got.call(null) == "Lawful Good", [me.identity, got.call(null)])
	var twice := Refresh.merge(JSON.parse_string(JSON.stringify(Refresh.merge(me, _download([])))), _download([]))
	ok("…the next Refresh too", str(twice.identity.get("alignment")) == "Lawful Good", twice.identity)
	ok("…one set there since wins", got.call("Chaotic Good") == "Chaotic Good", got.call("Chaotic Good"))
	ok("one never touched here is D&D Beyond's", str(Refresh.merge(_download([], "Neutral"), _download([], "True Good")).identity.alignment) == "True Good" and Refresh.merge(_download([], "Neutral"), _download([])).identity.alignment == null)

func _hidden_dc() -> void:
	var c := hero("Rogue", 5, [], "2024", {"state": {"inspiration": true}})
	for hid in [false, true]:
		var q := {"k": "check", "ask": true, "group": "g", "ab": "dex", "skill": "stealth", "what": "Stealth", "dc": 15, "hide_dc": hid}
		var p: Control = CheckAsk.new().setup_check(load("res://ui/themes.gd").get_theme("obsidian"), c, q, Call.rolls_with(c, q))
		root.add_child(p)
		var ids: Array = Again.options(c, p._question({"n": 2})).map(func(o): return str(o.id))
		ok("2024: a check the DM calls, its DC %s: Heroic Inspiration offered" % ("hidden" if hid else "shown"), "heroic" in ids, ids)
		p.free()

func _clock() -> void:
	var on := func(y: String) -> Array:
		var c := hero("Sorcerer", 14, [], y)
		c["state"] = {"effects": ["Elemental Affinity", "Draconic Flight"]}
		return Clock.running(c).map(func(r): return [str(r.name), int(r.s)])
	ok("2014 Elemental Affinity: an hour on the DM's clock", ["Elemental Affinity", 3600] in on.call("2014"), on.call("2014"))
	ok("…2024's lasts for good", not on.call("2024").any(func(r): return r[0] == "Elemental Affinity"), on.call("2024"))

func _forms_saved() -> void:
	await at_table("2024", [], {"classes": [{"name": "Druid", "level": 4, "hitDie": 8}]})
	var net = Net.get_net(self)
	var saves := [0]
	net.save_cb = func(): saves[0] += 1
	var tu := _turns_ui()
	await _frames()
	tu._wild_shape("bonus")
	await _frames(3)
	var ws := root.get_node_or_null("WildShape")
	ok("Wild Shape from the turn", ws != null)
	if ws != null:
		for n in ["PickForms", "GoodForms", "BecomeBeast"]:
			var b: Node = ws.find_child(n, true, false)
			if b != null:
				tap(b)
			await _frames(3)
		saves[0] = 0
		tap(ws.find_child("CloseShape", true, false))
		await _frames(3)
	ok("…its known forms picked, closed: saved at once, and no action spent", net.ch.state.get("forms", []).size() == 4 and saves[0] > 0 and not net.my_turn().get("bonus", false), [net.ch.state.get("forms"), saves, net.my_turn()])
	tu.queue_free()
	net.save_cb = func(): pass
	await _frames()

func _dust_back(y: String) -> void:
	await at_table(y, [], {"items": [{"id": "dd", "name": "Dust of Disappearance", "quantity": 2}.merged(SRD.find("Dust of Disappearance", y))]})
	var net = Net.get_net(self)
	next_turn()
	var tu := _turns_ui()
	await _frames()
	net._out.clear()
	sh._dust_use("dd")
	await _frames(6)
	var p := pick_list()
	ok(y + " the dust asks who's near", p != null)
	if p != null:
		p._finish({"to": [{"kind": "player", "id": "holt", "name": "Holt", "dev": "dev2"}]})
	await _frames(10)
	var relayed := func(t: String) -> Array: return sent(net).filter(func(m): return m.get("t") == "relay" and m.get("to") == "holt" and m.m.get("t") == t).map(func(m): return m.m)
	var recs: Array = relayed.call("buff")
	var holt := hero("Fighter", 5, [], y)
	if recs.size():
		ItemPlay.add_spell(holt, (recs[0].rec as Dictionary).merged({"from": "eri"}, true))
	ok(y + " …it's on you and on Holt", "Invisible" in Play.conditions(sh.ch) and "Invisible" in Play.conditions(holt), [Play.conditions(sh.ch), recs])
	net._out.clear()
	tu._bonus_undo("act_undo")
	await _frames(3)
	var ends: Array = relayed.call("buff_end")
	ok(y + " …not used after all: the dust is back, yours ends, and Holt's phone is told", int(Play.item(sh.ch, "dd").quantity) == 2 and not "Invisible" in Play.conditions(sh.ch) and ends.size() == 1 and ends[0].get("undo") == true and str(ends[0].spell) == "Dust of Disappearance", [Play.item(sh.ch, "dd").get("quantity"), ends])
	ok(y + " …a spell ended by its concentration leaves the dust", ItemPlay.end_spell(holt, "Dust of Disappearance", "eri").is_empty() and "Invisible" in Play.conditions(holt))
	ok(y + " …and there it's off", ItemPlay.end_spell(holt, "Dust of Disappearance", "eri", true).size() == 1 and not "Invisible" in Play.conditions(holt), Play.conditions(holt))
	tu.queue_free()
	await _frames()

func _skill_kept() -> void:
	var pop: Control = SaveCall.open(self, load("res://ui/themes.gd").get_theme("obsidian"), Net.get_net(self))
	await process_frame
	for n in ["Kind_Check", "Ab_STR", "SkillsMore", "Skill_intimidation", "Ab_CHA"]:
		tap(pop.find_child(n, true, false))
		await process_frame
	ok("Call a check, More open: Intimidation stays picked back on its own ability", pop._skill == "intimidation" and pop._ab == "CHA", [pop._skill, pop._ab])
	tap(pop.find_child("Ab_WIS", true, false))
	await process_frame
	ok("…and on another", pop._skill == "intimidation" and pop._ab == "WIS", [pop._skill, pop._ab])
	pop.queue_free()
