# Checks with a tool, and a skill with another ability (SRD 5.1 pages 70 and 78, SRD 5.2 pages 9, 93 and 94; 2026-12-28):
# core/checks.gd player_bonus, core/tool_use.gd, the sheet's cards (ui/sheet.gd _tool_card, _skill_card) and the DM's call
# (ui/save_call.gd, core/check_call.gd). And 2024's Heroic Inspiration (page 8) on a save the DM calls, a death save and a
# damage die (core/again.gd heroic, ui/sheet.gd _heroic_damage); and the forms a 2024 druid knows (page 42: core/play.gd
# forms, ui/wild_shape.gd).
# With tests/everyday_check.gd's helpers. Through tests/all.sh (skill_tools): its own settings. -- OUT_DIR
extends "res://tests/everyday_check.gd"

const Checks := preload("res://core/checks.gd")
const ToolUse := preload("res://core/tool_use.gd")
const Call := preload("res://core/check_call.gd")
const SaveCall := preload("res://ui/save_call.gd")
const Again := preload("res://core/again.gd")
const ALL_OF := 82

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_other_ability()
	_list()
	await _cards()
	await _call()
	_heroic()
	await _heroic_save()
	await _heroic_die()
	await _forms()
	if ran != ALL_OF:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF is old)" % [ran, ALL_OF])
		failed += 1
	print("skill_tools: %d failed" % failed)
	quit(1 if failed else 0)

static func _has(kind: String, sub: String) -> Dictionary:
	return {"type": kind, "subType": sub, "source": "Test"}

# Strength 16 (+3), Dexterity 14 (+2), Charisma 12 (+1), proficiency +3 at level 5.
static func _pc(y: String, cls: String, mods: Array, more := {}) -> Dictionary:
	return hero(cls, 5, [], y, {"abilities": {"str": {"base": 16}, "dex": {"base": 14}, "con": {"base": 10}, "int": {"base": 8}, "wis": {"base": 10}, "cha": {"base": 12}}, "modifiers": mods}.merged(more, true))

static func _n(c: Dictionary, ab: String, skill := "", tool := "") -> int:
	return int(Checks.player_bonus(c, {"ability": ab, "skill": skill, "tool": tool}).bonus)

func _tap(n: Node) -> void:
	if n == null:
		return
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	for down in [true, false]:
		e = e.duplicate()
		e.pressed = down
		n.gui_input.emit(e)

func _texts(n: Node) -> Array:
	return [] if n == null else n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and not l.is_queued_for_deletion()).map(func(l): return str(l.text))

func _find(name: String) -> Node:
	for x in root.find_children(name, "", true, false):
		if not x.is_queued_for_deletion() and x.is_visible_in_tree():
			return x
	return null

# ---------- the rules ----------

func _other_ability() -> void:
	for y in ["2014", "2024"]:
		var c := _pc(y, "Fighter", [_has("proficiency", "intimidation"), _has("expertise", "stealth"), _has("proficiency", "stealth")])
		ok(y + " Strength (Intimidation): Strength's +3 and the proficiency", _n(c, "str", "intimidation") == 6 and _n(c, "cha", "intimidation") == 4, [_n(c, "str", "intimidation"), _n(c, "cha", "intimidation")])
		ok(y + " …Expertise counts twice with any ability", _n(c, "int", "stealth") == -1 + 6, _n(c, "int", "stealth"))
		ok(y + " …a skill they lack: the other ability alone", _n(c, "str", "persuasion") == 3, _n(c, "str", "persuasion"))
		var pb := Checks.player_bonus(c, {"ability": "str", "skill": "intimidation"})
		ok(y + " …rolled as a Strength check, proficient", str(pb.ab) == "str" and pb.more.prof == true, pb)
		c.modifiers.append(_has("half-proficiency", "ability-checks"))  # Jack of All Trades
		ok(y + " Jack of All Trades: half of it on a skill they lack, with another ability too", _n(c, "str", "persuasion") == 4 and _n(c, "str", "intimidation") == 6, [_n(c, "str", "persuasion"), _n(c, "str", "intimidation")])
		c.modifiers.append({"type": "bonus", "subType": "ability-checks", "value": 1, "source": "Stone of Good Luck"})
		c.modifiers.append({"type": "bonus", "subType": "intimidation", "value": 2, "source": "Test"})
		ok(y + " a Stone of Good Luck counts once, the skill's own bonus stays with it", _n(c, "str", "intimidation") == 3 + 3 + 1 + 2 and _n(c, "str", "persuasion") == 3 + 1 + 1, [_n(c, "str", "intimidation"), _n(c, "str", "persuasion")])
		var tools := _pc(y, "Rogue", [_has("proficiency", "thieves-tools"), _has("proficiency", "sleight-of-hand")])
		ok(y + " a tool they know: any ability with it", _n(tools, "dex", "", "Thieves' Tools") == 5 and _n(tools, "int", "", "Thieves' Tools") == 2, [_n(tools, "dex", "", "Thieves' Tools"), _n(tools, "int", "", "Thieves' Tools")])
		var w := Call.rolls_with(tools, {"ab": "dex", "skill": "sleight-of-hand", "tool": "Thieves' Tools"})
		ok(y + " …with a skill they know too: " + ("advantage" if y == "2024" else "no advantage"), int(w.bonus) == 5 and str(w.mode) == ("adv" if y == "2024" else ""), w)
	# 2014's Remarkable Athlete is for Strength, Dexterity and Constitution checks: it goes by the ability rolled, not the skill's own.
	var ath := _pc("2014", "Fighter", [], {"features": [{"name": "Remarkable Athlete"}]})
	ok("2014 Remarkable Athlete: Strength (Persuasion) has half the proficiency, Intelligence (Stealth) hasn't", _n(ath, "str", "persuasion") == 3 + 2 and _n(ath, "int", "stealth") == -1, [_n(ath, "str", "persuasion"), _n(ath, "int", "stealth")])
	# 2024's Primal Knowledge makes Intimidation a Strength check while raging: the card's CHA chip is still Charisma's.
	var barb := _pc("2024", "Barbarian", [_has("proficiency", "intimidation")], {"features": [{"name": "Primal Knowledge"}, {"name": "Rage"}]})
	load("res://core/effects.gd").set_on(barb, "Rage", true)
	var cha := Checks.player_bonus(barb, {"ability": "cha", "skill": "intimidation", "other": true})
	ok("2024 raging: Intimidation is Strength's, and with Charisma it's Charisma's", _n(barb, "cha", "intimidation") == 6 and int(cha.bonus) == 4 and str(cha.ab) == "cha", [_n(barb, "cha", "intimidation"), cha])
	ok("a called check's words", Call.said({"ab": "dex", "tool": "Thieves' Tools"}) == "Thieves' Tools (DEX)" and Call.title({"ab": "dex", "skill": "sleight-of-hand", "tool": "Thieves' Tools"}) == "Sleight of Hand with Thieves' Tools"
		and Call.said({"ab": "dex", "skill": "stealth"}) == "Stealth (DEX)" and Call.said({"ab": "dex"}) == "DEX check")

func _list() -> void:
	var none := Maker.tools().filter(func(x): return ToolUse.of(Rules.tool_name(x)).is_empty())
	ok("2024: every tool the rules name has its ability and what it does, by its name on the sheet", none.is_empty(), none)
	ok("…a lute is an instrument, dice a gaming set", str(ToolUse.of("Lute").ab) == "cha" and str(ToolUse.of("Dice Set").ab) == "wis")
	ok("…one the rules don't name: nothing", ToolUse.of("Vehicles (Land)").is_empty() and ToolUse.of("").is_empty())
	ok("…thieves' tools: a lock and a trap, DC 15 each", ToolUse.of("Thieves' Tools").does == [["Pick a lock", 15], ["Disarm a trap", 15]] and str(ToolUse.of("Thieves' Tools").ab) == "dex")

# ---------- the sheet's cards ----------

func _cards() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, [], {"modifiers": [_has("proficiency", "thieves-tools"), _has("proficiency", "intimidation")], "abilities": {"str": {"base": 16}, "dex": {"base": 14}, "con": {"base": 10}, "int": {"base": 8}, "wis": {"base": 10}, "cha": {"base": 12}}})
		var net = Net.get_net(self)
		net.combat_log = []
		var pb := int(sh.s.profBonus)
		var page := VBoxContainer.new()
		sh._page_skills(page)
		root.add_child(page)
		await process_frame
		_tap(page.find_child("Tool0", true, false))
		await process_frame
		var card := _find("ToolCard")
		var said := _texts(card)
		ok(y + " Skills, Training: a tool opens its card, a chip for each ability", said.has("Thieves' Tools") and said.has("DEX +%d" % (2 + pb)) and said.has("STR +%d" % (3 + pb)), said)
		if y == "2024":
			ok("…2024: what it does, with its DC", said.has("Pick a lock") and said.has("Disarm a trap") and said.has("DEX · DC 15"), said)
			_tap(_label_box(card, "A skill I know fits too: advantage"))
			await process_frame
			card = _find("ToolCard")
			_tap(_label_box(card, "Disarm a trap"))
		else:
			ok("…2014: no list, the DM says which ability", not said.has("Pick a lock") and said.has("A CHECK WITH IT: THE DM SAYS WHICH ABILITY") and not said.has("A skill I know fits too: advantage"), said)
			_tap(card.find_child("With_dex", true, false))
		await _until_log(net)
		var e := _last(net)
		var words := " | ".join(U.ag(e, "rolls").map(func(x): return str(x.t)))
		if y == "2024":
			ok("…a trap disarmed: d20 with advantage, against DC 15, said in History", str(e.get("what", "")) == "Thieves' Tools: disarm a trap" and words.contains("DC 15: it %s" % ("works" if int(e.total) >= 15 else "doesn't work")) and words.contains("From a skill you know too |") and str(e.get("cost", "")) == "action" and RegEx.create_from_string("d20 \\(\\d+, \\d+\\) \\+ %d" % (2 + pb)).search(words) != null, e)
		else:
			ok("…a check with it: the proficiency in it", str(e.get("what", "")) == "Thieves' Tools (DEX) check" and words.contains("+ %d" % (2 + pb)), e)
		if y == "2024":
			_tap(page.find_child("Tool0", true, false))
			await process_frame
			card = _find("ToolCard")
			_tap(_label_box(card, "Pick a lock"))
			for i in 6:
				await process_frame
			ok("…the action spent: a second use isn't rolled, and the card stays", net.combat_log.filter(func(x): return str(x.k) == "check").size() == 1 and _find("ToolCard") == card, net.combat_log)
			if is_instance_valid(card):
				card.free()
		# A skill with another ability.
		net.combat_log = []
		sh._skill_card(sh.s.skills.filter(func(x): return x.id == "intimidation")[0])
		await process_frame
		var chip := _find("With_str")
		ok(y + " a skill's card: with another ability, not its own again", chip != null and _texts(chip) == ["STR +%d" % (3 + pb)] and _find("With_cha") == null, _texts(chip))
		_tap(chip)
		await _until_log(net)
		e = _last(net)
		ok("…rolled", str(e.get("what", "")) == "Intimidation (STR) check" and str(e.get("rolls", [])).contains("+ %d" % (3 + pb)) and _find("With_str") == null, e)
		for nm in ["Intimidation", "Persuasion"]:  # (one they know, in a row of its own, and one they don't)
			var l: Node = page.find_children("*", "Label", true, false).filter(func(x): return str(x.text) == nm)[0]
			_tap(l.get_parent() if nm == "Intimidation" else l)
			await process_frame
			var with := _find("With_str")
			ok("%s …%s's name on the Skills tab opens that card" % [y, nm], with != null)
			if with != null:
				with.get_parent().free()
		page.free()

func _until_log(net) -> void:
	for i in 60:
		await process_frame
		if net.combat_log.any(func(e): return str(e.k) == "check"):
			return

func _last(net) -> Dictionary:
	var l: Array = net.combat_log.filter(func(e): return str(e.k) == "check")
	return l[-1] if l.size() else {}

# The panel a label is in, to tap.
func _label_box(n: Node, text: String) -> Node:
	for l in n.find_children("*", "Label", true, false) if n != null else []:
		if str(l.text) == text:
			var p: Node = l
			while p != null and not (p is PanelContainer):
				p = p.get_parent()
			return p
	return null

# ---------- the DM's call ----------

func _call() -> void:
	if is_instance_valid(sh):
		sh.free()
	var net = _host()
	var me := _pc("2024", "Rogue", [_has("proficiency", "thieves-tools"), _has("proficiency", "sleight-of-hand")])
	net.sheets["dev1"] = me
	var pop: Control = SaveCall.open(self, Themes.get_theme("obsidian"), net)
	await process_frame
	_tap(pop.find_child("Kind_Check", true, false))
	await process_frame
	var l := _texts(pop._skills)
	ok("the DM's call, DEX: its skills, thieves' tools and More", l == ["Just DEX", "Acrobatics", "Sleight of Hand", "Stealth", "Thieves' Tools", "More ›"], l)
	_tap(pop.find_child("Tool_thieves-tools", true, false))
	await process_frame
	ok("…the tool alone", pop._tool == "Thieves' Tools" and pop._skill == "")
	_tap(pop.find_child("Skill_sleight-of-hand", true, false))
	await process_frame
	ok("…and a skill with it", pop._tool == "Thieves' Tools" and pop._skill == "sleight-of-hand")
	_tap(pop.find_child("Ab_STR", true, false))
	await process_frame
	ok("…another ability: both off", pop._tool == "" and pop._skill == "" and _texts(pop._skills) == ["Just STR", "Athletics", "More ›"], [pop._tool, pop._skill, _texts(pop._skills)])
	_tap(pop.find_child("SkillsMore", true, false))
	await process_frame
	_tap(pop.find_child("Skill_intimidation", true, false))
	await process_frame
	ok("…More: every skill and the kits, Strength (Intimidation) picked", pop._skill == "intimidation" and _texts(pop._skills).size() == 1 + 18 + 6 + 1, _texts(pop._skills))
	_tap(pop.find_child("SkillsMore", true, false))
	await process_frame
	ok("…Fewer: one that isn't shown isn't picked", pop._skill == "")
	_tap(pop.find_child("Ab_DEX", true, false))
	await process_frame
	_tap(pop.find_child("Tool_thieves-tools", true, false))
	await process_frame
	pop._who = {"dev1": true}
	net.combat_log = []
	pop._send()
	await process_frame
	ok("…Ask: the players' call has the tool", str(_last(net).get("tool", "")) == "Thieves' Tools" and str(_last(net).get("ab", "")) == "dex", net.combat_log)
	for x in root.find_children("*", "Control", true, false).filter(func(n): return n.get_script() == load("res://ui/check_card.gd")):
		x.free()
	var g: String = net.call_check(["dev1"], {"ab": "dex", "skill": "sleight-of-hand", "tool": "Thieves' Tools", "why": "The trap", "dc": 15})
	var e: Dictionary = Call.lines(net.combat_log, g)[0]
	ok("the call has the tool in it", str(e.tool) == "Thieves' Tools" and str(e.what) == "Sleight of Hand with Thieves' Tools", e)
	var w := Call.rolls_with(me, e)
	ok("…and the player rolls it with both: +5, advantage", int(w.bonus) == 5 and str(w.mode) == "adv", w)
	net.role = ""

# ---------- Heroic Inspiration ----------

func _ids(c: Dictionary, q: Dictionary) -> Array:
	return Again.options(c, q).map(func(o): return str(o.id))

func _heroic() -> void:
	var c := _pc("2024", "Wizard", [])
	var save := {"kind": "save", "d": 6, "bonus": 1, "dc": 15}
	ok("none: nothing to offer", _ids(c, save).is_empty())
	c.state["inspiration"] = true
	ok("Heroic Inspiration: a failed save, a death save's 1, a miss", _ids(c, save) == ["heroic"] and _ids(c, {"kind": "save", "d": 1, "dc": 10, "nat": true}) == ["heroic"] and _ids(c, {"kind": "attack", "d": 7, "missed": true}) == ["heroic"])
	ok("…not on one that's made, nor one a 20 can't make", _ids(c, save.merged({"d": 14}, true)).is_empty() and _ids(c, save.merged({"dc": 25}, true)).is_empty())
	ok("…a DC the app doesn't know: asked only on the DM's own call", _ids(c, {"kind": "check", "d": 6}).is_empty() and _ids(c, {"kind": "save", "d": 6, "called": true}) == ["heroic"])
	c.features = [{"name": "Tactical Mind", "description": ""}]
	c["resources"] = [{"name": "Second Wind", "max": 2, "used": 0, "reset": "short"}]
	ok("…beside another thing that asks whether it failed", _ids(c, {"kind": "check", "d": 6}) == ["tactical", "heroic"], _ids(c, {"kind": "check", "d": 6}))
	Again.spend(c, Again.heroic(c)[0])
	ok("spent: it's gone", not Play.inspiration(c) and _ids(c, save).is_empty())
	var old := _pc("2014", "Wizard", [], {"state": {"inspiration": true}})
	ok("2014's Inspiration is used before the roll: not asked after it", _ids(old, save).is_empty())

func _heroic_save() -> void:
	for hid in [false, true]:
		await at_table("2024", [], {"state": {"inspiration": true}})
		var net = Net.get_net(self)
		net.save_cb = func(): pass
		var h := {"id": "hs%d" % int(hid), "who": "The DM", "from": "A lich", "attack": "Hold Person", "ask": true, "save_ab": "wis", "dc": 14, "dmg": 10, "type": "psychic", "half": true, "to": "Eri", "hide_dc": hid}
		var what := "a hidden DC" if hid else "a save the DM calls"
		net._hit_in(h)
		await process_frame
		var pad: Node = null
		for x in root.get_children():
			if x.get_script() == SaveAsk and not x.is_queued_for_deletion():
				pad = x
		ok(what, pad != null)
		pad._finish({"n": 2, "app": true})
		for i in 4:
			await process_frame
		var b := _find("Again_heroic")
		ok("…%s offers Heroic Inspiration" % ("asked whether it failed: its card" if hid else "failed: its card"), b != null and _texts(b) == ["Heroic Inspiration: roll again"] and _texts(root).any(func(x): return x == "DID IT FAIL?") == hid, _texts(pad))
		_tap(b)
		for i in 6:
			await process_frame
		ok("…rolled again, spent, and said on the save", not Play.inspiration(net.ch) and str(h.get("save_said", "")).contains("Heroic Inspiration: the 2 rolled again"), h.get("save_said"))

func _heroic_die() -> void:
	await at_table("2024", [], {"state": {"inspiration": true}})
	var net = Net.get_net(self)
	net.combat_log = []
	var sword := {"name": "Longsword", "damage": "2d8 + 3 slashing", "kind": "weapon", "ab": "str"}
	await sh._damage_roll(sword, false)
	var was: Dictionary = sh._last_dmg.duplicate(true)
	ok("damage rolled: its dice are remembered", str(was.get("what", "")) == "Longsword" and int(was.die) == 8 and was.dice.size() == 2 and int(was.sum) == int(was.dice[0]) + int(was.dice[1]) + 3, was)
	await sh._roll_text_real("3d6", "Fireball damage", true)
	ok("…a spell's too", str(sh._last_dmg.what) == "Fireball" and sh._last_dmg.dice.size() == 3 and int(sh._last_dmg.die) == 6, sh._last_dmg)
	sh._dmg_was("Longsword", 8, [8, 8], 19)
	ok("…all at their highest: nothing to roll again", sh._low_dmg() == 0)
	sh._dmg_was("Longsword", 8, [6, 1], 10)
	sh._last_dmg.ms -= 121000
	ok("…nor one of more than two minutes ago", sh._low_dmg() == 0)
	sh._dmg_was("Longsword", 8, [6, 1], 10)
	sh._insp_info()
	await process_frame
	ok("Heroic Inspiration on Status: the lowest die", _texts(root).has("Reroll the 1 (d8 damage)"), _texts(root))
	seed(3)
	sh._heroic_damage()
	await _until_log(net)
	var e := _last(net)
	var words := " | ".join(U.ag(e, "rolls").map(func(x): return str(x.t)))
	var m := RegEx.create_from_string("the d8 \\(1\\) rerolled: (\\d)").search(words)
	ok("…rerolled: the new die counts, in History", m != null and int(e.total) == 9 + int(m.get_string(1)) and str(e.what) == "Longsword damage, rerolled (Heroic Inspiration)", e)
	ok("…spent, and that damage can't be rolled again", not Play.inspiration(net.ch) and sh._low_dmg() == 0)
	var saved := [0]
	sh.play_changed.connect(func(): saved[0] += 1)
	sh._shape_said({"did": "forms"})
	ok("a druid's forms picked on the Wild Shape card: the sheet saves them", saved[0] > 0)

# ---------- the forms a 2024 druid knows ----------

func _forms() -> void:
	if is_instance_valid(sh):
		sh.free()
	var d := func(y: String, lv: int) -> Dictionary: return hero("Druid", lv, [], y)
	ok("2024: 4 forms from level 2, 6 from 4, 8 from 8; 2014 doesn't count them", [1, 2, 3, 4, 7, 8, 20].map(func(n): return Play.forms_known(d.call("2024", n))) == [0, 4, 4, 6, 6, 8, 8] and Play.forms_known(d.call("2014", 8)) == 0)
	var c: Dictionary = d.call("2024", 2)
	ok("…the four the rules recommend are forms a level 2 druid may take", Play.FORMS_GOOD.all(func(k): return Play.wild_beasts(c).any(func(b): return b.key == k)))
	var said := []
	var shown := func(ws) -> Array: return ws._tiles.get_children().filter(func(x): return not x.is_queued_for_deletion()).map(func(x): return str(x.name).trim_prefix("Beast_"))
	var ws = load("res://ui/wild_shape.gd").open(self, Themes.get_theme("obsidian"), c, func(r): said.append(r))
	await process_frame
	ok("none picked: every beast allowed, and the line to pick them", shown.call(ws).size() == 6 and _texts(ws).has("You know 4 forms. Pick them, and only those show here."), _texts(ws))
	ok("…its two rows are whole", ws._sc.size.y >= ws._tiles.size.y - 1.0 and ws._tiles.size.y > 0.0, [ws._sc.size, ws._tiles.size, ws.get_viewport_rect().size])
	_tap(ws.find_child("PickForms", true, false))
	await process_frame
	ok("picking: all of the land's to tap, Done below", _texts(ws).has("Your forms: 0 of 4. Tap a beast to take it or leave it.") and _texts(ws).has("Done") and shown.call(ws).size() == ws._group().size(), _texts(ws))
	_tap(ws.find_child("GoodForms", true, false))
	await process_frame
	ok("…the recommended four in one tap, first in the list", _texts(ws).has("Your forms: 4 of 4. Tap a beast to take it or leave it.") and shown.call(ws).slice(0, 4).all(func(k): return k in Play.FORMS_GOOD), shown.call(ws))
	_tap(ws.find_child("Beast_elk", true, false))
	await process_frame
	ok("…a fifth isn't taken, and it says why", not "elk" in c.state.forms and c.state.forms.size() == 4 and _texts(ws).has("You know 4 already: tap one of yours to leave it first."), c.state)
	_tap(ws.find_child("Beast_rat", true, false))
	await process_frame
	_tap(ws.find_child("Beast_elk", true, false))
	await process_frame
	_tap(ws.find_child("BecomeBeast", true, false))
	await process_frame
	var l: Array = shown.call(ws)
	l.sort()
	ok("…one left, another taken; Done: only those four show", l == ["elk", "riding-horse", "spider", "wolf"] and _texts(ws).has("Your 4 forms. After a long rest you can change one."), [l, _texts(ws)])
	ok("…with no search box and no Land and Water for four", (ws._find == null or not ws._find.visible) and not ws._wheres.visible)
	_tap(ws.find_child("CloseShape", true, false))
	await process_frame
	ok("closed: whoever opened it saves them", said == [{"did": "forms"}], said)
	c.classes[0].level = 4
	ws = load("res://ui/wild_shape.gd").open(self, Themes.get_theme("obsidian"), c, func(r): said.append(r))
	await process_frame
	ok("level 4: two more to pick", _texts(ws).has("4 of your 6 forms: 2 more to pick."), _texts(ws))
	_tap(ws.find_child("Beast_wolf", true, false))
	await process_frame
	_tap(ws.find_child("BecomeBeast", true, false))
	await process_frame
	ok("…and one of them is still a shape to take", str(Play.shape(c).get("name", "")) == "Wolf" and str(said[-1].did) == "shape", said)
	var old: Dictionary = d.call("2014", 4)
	ws = load("res://ui/wild_shape.gd").open(self, Themes.get_theme("obsidian"), old, func(_r): pass)
	await process_frame
	ok("2014: no such line", ws.find_child("PickForms", true, false) == null and not _texts(ws).any(func(x): return x.contains("forms")), _texts(ws))
	ws.free()
	ok("…nor any kept", Play.forms(old).is_empty())
