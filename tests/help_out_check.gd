# Help on a check outside a fight, until it's used (core/help_out.gd, ui/help_out.gd; SRD 5.1 Working
# Together, SRD 5.2 Help): from the helper's Skills tab to the helped one's next check, both devices.
#   godot --headless --path . -s res://tests/help_out_check.gd
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Fight := preload("res://core/fight.gd")
const HO := preload("res://core/help_out.gd")
const Play := preload("res://core/play.gd")
const Checks := preload("res://core/checks.gd")
const K := preload("res://ui/kit.gd")

# A device at the table: what it sends is kept, for the check to hand over.
class Dev extends "res://core/table_net.gd":
	var sent := []
	func _route(device: String, m: Dictionary) -> void:
		sent.append([device, m])
	func players() -> Array:
		return [{"id": "dev-holt", "name": "Holt"}, {"id": "dev-eri", "name": "Eri"}, {"id": "dev-kas", "name": "Kas"}, {"id": "dev-dm", "name": "Gabe", "dm": true}]

# As much of the map as a line of the History needs.
class MapStub extends Control:
	var t := {}
	func _chip(l: Control, fn: Callable, _on := false) -> Control:
		var p := PanelContainer.new()
		p.add_child(l)
		K.on_tap(p, fn)
		return p
	func monster_pic(_art: String) -> Texture2D:
		return null

var failed := 0
var ran := 0
const RUNS := 65

func ok(name: String, cond: bool, got = null) -> void:
	ran += 1
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func who(nm: String, year: String, more := {}) -> Dictionary:
	return {"id": nm.to_lower(), "rules": year, "identity": {"name": nm}, "meta": {"rules": year, "rulesSet": true}, "classes": [{"name": "Rogue", "level": 3, "hitDie": 8}],
		"abilities": {"str": {"base": 10}, "dex": {"base": 16}, "con": {"base": 12}, "int": {"base": 10}, "wis": {"base": 12}, "cha": {"base": 8}}, "hp": {"base": 20},
		"modifiers": [{"type": "proficiency", "subType": "athletics"}, {"type": "proficiency", "subType": "stealth"}], "state": {}, "features": [], "items": [], "spells": []}.merged(more, true)

func dev(id: String, ch: Dictionary) -> Dev:
	var n := Dev.new()
	n.as_dev = id
	n.role = "guest"
	n.ch = ch
	return n

# Everything a device sent, handed to the ones it's for.
func pass_on(from: Dev, to: Array) -> void:
	var all := from.sent
	from.sent = []
	for x in all:
		for d in to:
			if d.my_id() == str(x[0]):
				d._combat_in(from.my_id(), JSON.parse_string(JSON.stringify(x[1])))

func frames(n := 4) -> void:
	for i in n:
		await process_frame

func press(host: Node, nm: String) -> bool:
	var c = host.find_child(nm, true, false)
	if c == null:
		return false
	for on in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = on
		ev.position = c.size / 2.0
		ev.global_position = c.global_position + c.size / 2.0
		c.gui_input.emit(ev)
	return true

func words(host: Node) -> String:
	var out := []
	for l in host.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			out.append(l.text)
	return " | ".join(out)

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _run() -> void:
	_devices()
	_rules()
	await _screen()
	if ran != RUNS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or RUNS is old)" % [ran, RUNS])
		failed += 1
	print("help_out: %d failed" % failed)
	quit(1 if failed else 0)

func _devices() -> void:
	var holt := dev("dev-holt", who("Holt", "2024"))
	var eri := dev("dev-eri", who("Eri", "2024"))
	var kas := dev("dev-kas", who("Kas", "2024"))
	holt.help_out("dev-eri", "Eri", {"skill": "Athletics", "ab": ""})
	ok("1. the helper is helping Eri", HO.helping(holt, holt.ch).get("name", "") == "Eri", holt.ch.state)
	ok("1. …in the history, which the DM sees", holt.combat_log.any(func(e): return str(e.get("text", "")) == "Holt helps Eri: advantage on their next Athletics check."), holt.combat_log)
	pass_on(holt, [eri, kas])
	ok("1. Eri's device has it", HO.on_me(eri, eri.ch).size() == 1 and str(eri.alert.get("text", "")) == "Holt helps you: advantage on your next Athletics check.", [eri.ch.state, eri.alert])
	ok("1. …for Athletics", HO.got(eri, eri.ch, "Athletics", "str").get("name", "") == "Holt's Help")
	ok("1. …not for Stealth, nor a plain Strength check", HO.got(eri, eri.ch, "Stealth", "dex").is_empty() and HO.got(eri, eri.ch, "", "str").is_empty())
	# Kas helps too: one check uses both.
	kas.help_out("dev-eri", "Eri", {"skill": "Athletics", "ab": ""})
	pass_on(kas, [eri])
	var g := HO.got(eri, eri.ch, "Athletics", "str")
	ok("1. two helpers: one check has both", g.get("bys", []) == ["dev-holt", "dev-kas"] and g.get("out", false) == true, g)
	eri.help_out_done(g.bys)
	ok("1. used: gone from Eri", HO.on_me(eri, eri.ch).is_empty() and not eri.ch.state.has("helped"), eri.ch.state)
	pass_on(eri, [holt, kas])
	ok("1. …and both helpers are free again, and told", HO.helping(holt, holt.ch).is_empty() and HO.helping(kas, kas.ch).is_empty() and str(holt.alert.get("text", "")) == "Eri rolled with your Help.", holt.alert)
	# One at a time: helping Kas instead takes it off Eri.
	holt.help_out("dev-eri", "Eri", {"skill": "Stealth", "ab": ""})
	pass_on(holt, [eri, kas])
	holt.help_out("dev-kas", "Kas", {"skill": "Stealth", "ab": ""})
	pass_on(holt, [eri, kas])
	ok("2. one at a time: off Eri, on Kas", HO.on_me(eri, eri.ch).is_empty() and HO.on_me(kas, kas.ch).size() == 1, [eri.ch.state, kas.ch.state])
	holt.help_out("dev-kas", "Kas", {"skill": "Athletics", "ab": ""})
	pass_on(holt, [eri, kas])
	ok("2. the same ally, another check: still one Help", HO.on_me(kas, kas.ch).size() == 1 and HO.what(HO.on_me(kas, kas.ch)[0]) == "Athletics", kas.ch.state)
	holt.help_out_stop()
	pass_on(holt, [eri, kas])
	ok("2. Stop: gone from both, and said", HO.on_me(kas, kas.ch).is_empty() and HO.helping(holt, holt.ch).is_empty() and str(kas.alert.get("text", "")) == "Holt isn't helping you now.", kas.alert)
	# The one helped says no.
	holt.help_out("dev-kas", "Kas", {"skill": "Athletics", "ab": ""})
	pass_on(holt, [kas])
	kas.help_out_done(["dev-holt"], false)
	pass_on(kas, [holt])
	ok("2. Drop it: the helper hears", HO.helping(holt, holt.ch).is_empty() and str(holt.alert.get("text", "")) == "Kas doesn't need your Help now.", holt.alert)
	# Eri's device answers that it has it; an older build doesn't, and the helper's row says so.
	holt.help_out("dev-eri", "Eri", {"skill": "Athletics", "ab": ""})
	ok("2b. not answered yet", HO.helping(holt, holt.ch).get("got", false) == false)
	pass_on(holt, [eri])
	pass_on(eri, [holt])
	ok("2b. Eri's device has it, and Holt's knows", HO.helping(holt, holt.ch).get("got", false) == true, holt.ch.state)
	# The DM says no, from the line in their History.
	var gabe := dev("dev-dm", {"id": "dm", "kind": "dm", "state": {}})
	for d in [holt, eri, kas, gabe]:
		d._dm = "dev-dm"
	var line: Dictionary = holt.combat_log.filter(func(e): return e.has("help"))[-1]
	gabe.log_put(line.duplicate(true))
	kas.combat_log.append(line.duplicate(true))
	kas.help_out_refuse(str(line.id))
	kas._combat_in("dev-holt", {"t": "help_end", "by": "dev-eri"})
	eri._combat_in("dev-kas", {"t": "help_end", "by": "dev-holt"})
	holt._combat_in("dev-kas", {"t": "help_done", "used": false, "to": "dev-eri"})
	ok("2b. another player can't say it for the DM", kas.sent.is_empty() and HO.on_me(eri, eri.ch).size() == 1 and not HO.helping(holt, holt.ch).is_empty(), [kas.sent, eri.ch.state, holt.ch.state])
	var stub := MapStub.new()
	stub.t = load("res://ui/themes.gd").get_theme("obsidian")
	root.add_child(stub)
	var CombatLog = load("res://ui/combat_log.gd")
	var has := func(e: Dictionary, dm: bool) -> bool:
		var rw: Control = CombatLog._row(stub, e, gabe, dm)
		var got: bool = rw.find_child("NoHelp", true, false) != null
		rw.free()
		return got
	ok("2b. No Help on its line: the DM's History only, while it's unused and fresh", has.call(line, true) and not has.call(line, false) and not has.call(line.merged({"help_over": true}), true) and not has.call(line.merged({"at": 1.0}, true), true))
	stub.queue_free()
	gabe.help_out_refuse(str(line.id))
	pass_on(gabe, [holt, eri])
	ok("2b. No Help: gone from both", HO.on_me(eri, eri.ch).is_empty() and HO.helping(holt, holt.ch).is_empty(), [eri.ch.state, holt.ch.state])
	ok("2b. …and both are told who said so", str(eri.alert.get("text", "")) == "The DM says Holt can't help you with this one." and str(holt.alert.get("text", "")) == "The DM says you can't help Eri with this one.", [eri.alert, holt.alert])
	ok("2b. …the line says it, once", gabe.log_entry(str(line.id)).get("undone", false) and gabe.log_entry(str(line.id)).get("help_over", false), gabe.log_entry(str(line.id)))
	# Used: nothing left for the DM to refuse.
	eri.combat_log.clear()
	holt.help_out("dev-eri", "Eri", {"skill": "Stealth", "ab": ""})
	eri.log_put((holt.combat_log[-1] as Dictionary).duplicate(true))
	pass_on(holt, [eri])
	eri.help_out_done(["dev-holt"])
	ok("2b. used: the line's button goes", eri.combat_log[-1].get("help_over", false) == true, eri.combat_log[-1])
	pass_on(eri, [holt])
	# What another device sends is checked.
	eri._combat_in("dev-holt", {"t": "helped", "text": "", "rec": {"skill": "", "ab": "luck"}})
	ok("3. a Help for nothing isn't kept", HO.on_me(eri, eri.ch).is_empty(), eri.ch.state)
	eri._combat_in("dev-holt", {"t": "helped", "text": "", "rec": {"skill": "x".repeat(400), "ab": "", "name": "Somebody else"}})
	ok("3. …a long one is cut, and the name is the table's", str(HO.on_me(eri, eri.ch)[0].skill).length() == 30 and str(HO.on_me(eri, eri.ch)[0].name) == "Holt", eri.ch.state)
	kas._combat_in("dev-eri", {"t": "help_done"})
	eri._combat_in("dev-kas", {"t": "help_end"})
	ok("3. someone else's end doesn't take Holt's", HO.on_me(eri, eri.ch).size() == 1)
	eri.sent = []
	eri.help_out("dev-eri", "Eri", {"skill": "Stealth", "ab": ""})
	ok("3. nobody helps themselves", HO.helping(eri, eri.ch).is_empty() and eri.sent.is_empty())
	eri.ch.state.erase("helped")
	# A fight: there it takes the Help action.
	holt.help_out("dev-eri", "Eri", {"skill": "Athletics", "ab": ""})
	pass_on(holt, [eri])
	var f := {"on": true, "id": "f1", "round": 1, "cur": "e", "list": [{"id": "h", "name": "Holt", "dev": "dev-holt", "conds": []}, {"id": "e", "name": "Eri", "dev": "dev-eri", "conds": []}]}
	eri.fight = f
	holt.fight = f
	ok("4. a fight starts: it doesn't count there", HO.got(eri, eri.ch, "Athletics", "str").is_empty() and HO.helping(holt, holt.ch).is_empty())
	Fight.help_add(eri.fight, "e", "help_check", {"by": "h", "name": "Holt", "skill": "Athletics"})
	var gf := HO.got(eri, eri.ch, "Athletics", "str")
	ok("4. …the Help action's does", gf.get("id", "") == "e" and gf.get("bys", []) == ["h"] and not gf.has("out"), gf)
	holt.sent = []
	holt.help_out("dev-eri", "Eri", {"skill": "Stealth", "ab": ""})
	ok("4. nothing is sent from in a fight", holt.sent.is_empty())
	eri.fight = {}
	holt.fight = {}
	eri._help_fight()  # no fight: nothing of it goes
	ok("4. (no fight: it's still there)", HO.on_me(eri, eri.ch).size() == 1)
	eri.fight = f
	holt.fight = f
	eri._help_fight()
	holt._help_fight()
	eri.fight = {}
	holt.fight = {}
	ok("4. …and after the fight it isn't back", HO.on_me(eri, eri.ch).is_empty() and HO.helping(holt, holt.ch).is_empty(), [eri.ch.state, holt.ch.state])
	# The party split: a fight in another room leaves these two be.
	eri.fight = {"on": true, "id": "f2", "round": 1, "cur": "k", "list": [{"id": "k", "name": "Kas", "dev": "dev-kas", "conds": []}]}
	eri._combat_in("dev-holt", {"t": "helped", "text": "", "rec": {"skill": "Stealth", "ab": ""}})
	ok("4. another room's fight: Help goes on here", HO.got(eri, eri.ch, "Stealth", "dex").get("name", "") == "Holt's Help", eri.ch.state)
	eri.fight = {}
	# A rest, an hour, no table.
	for long in [false, true]:
		HO.add(eri.ch, {"by": "dev-holt", "name": "Holt", "skill": "Stealth"})
		HO.set_helping(eri.ch, "dev-kas", "Kas", "Stealth", "")
		if long:
			Play.long_rest(eri.ch)
		else:
			Play.short_rest(eri.ch)
		ok("5. a %s rest ends it, both ways" % ("long" if long else "short"), not eri.ch.state.has("helped") and not eri.ch.state.has("helping"), eri.ch.state)
	HO.add(eri.ch, {"by": "dev-holt", "name": "Holt", "skill": "Stealth"})
	ok("5. at the table it counts…", HO.on_me(eri, eri.ch).size() == 1)
	eri.role = ""
	ok("5. …not at no table", HO.on_me(eri, eri.ch).is_empty() and HO.got(eri, eri.ch, "Stealth", "dex").is_empty())
	eri.role = "guest"
	eri.ch.state.helped[0].at -= 3700
	ok("5. …nor an hour later", HO.on_me(eri, eri.ch).is_empty(), eri.ch.state)
	for n in [holt, eri, kas]:
		n.free()

func _rules() -> void:
	# SRD 5.1: "trying to open a lock requires proficiency with thieves' tools, so a character who
	# lacks that proficiency can't help another character in that task."
	var lock := func(rec: Dictionary) -> bool: return Fight.help_checks({"help_check": [rec]}, "Sleight of Hand", "dex", "Thieves' Tools", true).size() == 1
	ok("6. 2014: a Dexterity Help on a lock, from one who knows the tools", lock.call({"by": "h", "skill": "", "ab": "dex", "knows": ["Thieves’ Tools"]}))
	ok("6. …not from one who doesn't", not lock.call({"by": "h", "skill": "", "ab": "dex", "knows": ["Navigator's Tools"]}))
	ok("6. …nor with the lock's skill", not lock.call({"by": "h", "skill": "Sleight of Hand", "knows": []}) and lock.call({"by": "h", "skill": "Sleight of Hand", "knows": ["Thieves' Tools"]}))
	ok("6. 2024: their proficiency in the skill or the tool is enough", lock.call({"by": "h", "skill": "Sleight of Hand"}) and lock.call({"by": "h", "skill": "Thieves' Tools"}))
	ok("6. 2014: forcing the door needs no tool", Fight.help_checks({"help_check": [{"by": "h", "skill": "", "ab": "str", "knows": []}]}, "Athletics", "str", "", true).size() == 1)
	var net = Net.new()
	net.role = "host"
	var me: String = Net.device_id()
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "h", "list": [{"id": "h", "name": "Holt", "dev": me, "conds": []}, {"id": "e", "name": "Eri", "dev": "dev-eri", "conds": []}]}
	net.fight_op({"op": "help", "kind": "check", "id": "e", "by": "h", "skill": "", "ab": "dex", "knows": ["Lute"]})
	ok("6. the Help action carries the helper's tools too", Fight.entry(net.fight, "e").help_check[0].get("knows", []) == ["Lute"], Fight.entry(net.fight, "e"))
	net.free()

func _screen() -> void:
	K.S = 1.0
	var net := Dev.new()
	net.name = "TableNet"
	root.add_child(net)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var ch := who("Holt", "2024")
	ch.modifiers.append({"type": "proficiency", "subType": "thieves-tools"})
	net.role = "guest"
	net.as_dev = "dev-holt"
	net.ch = ch
	ch["tester"] = true
	var sh: Control = load("res://ui/sheet.gd").new()
	sh.ch = ch
	sh.tab = "Skills"
	sh.size = Vector2(412, 915)
	root.add_child(sh)
	await frames(6)
	ok("7. the Skills tab has Help someone", sh.find_child("HelpSomeone", true, false) != null, words(sh))
	press(sh, "HelpSomeone")
	await frames()
	ok("7. who: the other players, not me, not the DM", sh.find_child("Who_dev-eri", true, false) != null and sh.find_child("Who_dev-kas", true, false) != null and sh.find_child("Who_dev-holt", true, false) == null and sh.find_child("Who_dev-dm", true, false) == null)
	press(sh, "Who_dev-eri")
	await frames()
	var w := sh.find_child("HelpWhat", true, false)
	ok("7. 2024: what with: my proficient skills and tools only", w != null and w.find_child("What_athletics", true, false) != null and w.find_child("What_thieves_tools", true, false) != null and w.find_child("What_arcana", true, false) == null, words(w) if w else "")
	press(w, "What_athletics")
	await frames(6)
	ok("7. it goes to Eri", net.sent.size() == 1 and net.sent[0][0] == "dev-eri" and net.sent[0][1].rec == {"skill": "Athletics", "ab": ""}, net.sent)
	ok("7. the row says who I'm helping", words(sh).contains("You're helping Eri: Athletics.") and sh.find_child("HelpSomeone", true, false) == null, words(sh))
	ch.state.helping["at"] = Time.get_unix_time_from_system() - 10.0
	net.changed.emit()
	await frames()
	ok("7. …no answer in a few seconds: it says so", words(sh).contains("Their app hasn't answered: tell them."), words(sh))
	press(sh, "HelpStop")
	await frames(6)
	ok("7. Stop: Help someone is back", sh.find_child("HelpSomeone", true, false) != null and net.sent.size() == 2 and str(net.sent[1][1].t) == "help_end", net.sent)
	# 2014: any skill, a plain ability; the lock's line goes by the tools.
	for tools in [["Thieves' Tools"], []]:
		ch.meta.rules = "2014"
		ch.rules = "2014"
		if tools.is_empty():
			ch.modifiers.pop_back()
		sh.rebuild()
		await frames()
		press(sh, "HelpSomeone")
		await frames()
		press(sh, "Who_dev-kas")
		await frames()
		w = sh.find_child("HelpWhat", true, false)
		ok("7. 2014, tools %s: any skill or ability, and the lock's line" % [tools], w != null and w.find_child("What_arcana", true, false) != null and w.find_child("What_dex", true, false) != null
			and words(w).contains("a lock is Dexterity" if tools.size() else "not a lock: you don't know thieves' tools"), words(w) if w else "")
		net.sent = []
		press(w, "What_dex")
		await frames(6)
		ok("7. …it goes with the helper's tools", net.sent.size() == 1 and net.sent[0][1].rec == {"skill": "", "ab": "dex", "knows": tools}, net.sent)
		net.help_out_stop()
		await frames()
	# Helped: the row, the Status chip, and the roll that uses it.
	net.sent = []
	net._combat_in("dev-eri", {"t": "helped", "text": "", "rec": {"skill": "Stealth", "ab": ""}})
	await frames()
	ok("8. helped: the Skills tab says so", words(sh).contains("Eri helps you: advantage on your next Stealth check."), words(sh))
	ok("8. …and the Status row", sh.status_list().any(func(x): return str(x.name) == "Eri's Help: Stealth"), sh.status_list().map(func(x): return x.name))
	var a: Array = await sh._d20("check", "str", 2, "Athletics check")
	ok("8. an Athletics check: no advantage, still there", str(a[4]) == "" and HO.on_me(net, ch).size() == 1, a)
	var b: Array = await sh._d20("check", "dex", 5, "Stealth check")
	ok("8. the Stealth check has it, by name", str(b[4]) == "adv" and str(b[3][0][0]).ends_with("From Eri's Help (used up now)"), b)
	await frames()
	ok("8. …used: gone here, and Eri hears", HO.on_me(net, ch).is_empty() and net.sent.size() == 2 and str(net.sent[0][1].t) == "help_got" and net.sent[1][0] == "dev-eri" and str(net.sent[1][1].t) == "help_done" and not words(sh).contains("Eri helps you"), [net.sent, words(sh)])
	var c: Array = await sh._d20("check", "dex", 5, "Stealth check")
	ok("8. the next one is plain", str(c[4]) == "", c)
	# Its card: on the next roll, whatever it is (a tool's check the sheet has no button for).
	net._combat_in("dev-eri", {"t": "helped", "text": "", "rec": {"skill": "Navigator's Tools", "ab": ""}})
	await frames()
	press(sh, "HelpedBy")
	await frames()
	ok("8. a tap: what it does", words(sh).contains("Use it on my next roll") and words(sh).contains("Advantage on your next Navigator's Tools check"), words(sh))
	for l in sh.find_children("*", "Label", true, false):
		if l.text == "Use it on my next roll":
			l.get_parent().get_parent().name = "UseIt"
	press(sh, "UseIt")
	await frames()
	ok("8. …used on my next roll", Play.next_roll(ch) == "adv" and HO.on_me(net, ch).is_empty(), ch.state)
	Play.set_next_roll(ch, "")
	# A lock, from the door's card: Checks with the tool.
	net._combat_in("dev-eri", {"t": "helped", "text": "", "rec": {"skill": "", "ab": "dex", "knows": []}})
	var p := Checks.of("pick_lock")
	ok("8. a lock, helped by one who can't pick one: nothing", HO.got(net, ch, Checks.skill_name(str(p.skill)), str(p.ability), str(p.tool), true).is_empty() and HO.on_me(net, ch).size() == 1)
	# A fight comes: the row goes, and what was given is gone for good.
	net._guest_message({"t": "fight", "held": [], "f": {"on": true, "id": "f1", "round": 1, "cur": "h", "list": [{"id": "h", "name": "Holt", "dev": "dev-holt", "conds": []}, {"id": "e", "name": "Eri", "dev": "dev-eri", "conds": []}]}})
	await frames()
	var row = sh.find_child("HelpOut", true, false)
	ok("9. in a fight: no row", row != null and not row.visible and row.get_child_count() == 0, words(row) if row else "")
	ok("9. …and nothing kept", not ch.state.has("helped"), ch.state)
	net._guest_message({"t": "fight", "held": [], "f": {}})
	await frames()
	ok("9. the fight over: Help someone again", row.visible and row.find_child("HelpSomeone", true, false) != null)
	net.role = ""
	net.changed.emit()
	await frames()
	ok("9. at no table: no row", not row.visible)
