# The level 1 spells in play (data/in_app.json, core/item_play.gd, core/fight.gd, ui/sheet.gd, ui/hit_card.gd): what the
# SRD read of 2026-12-25 found wrong (docs/srd/spells-1.md).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (spells_low): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const InApp := preload("res://core/in_app.gd")
const ItemPlay := preload("res://core/item_play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Bonus := preload("res://core/bonus.gd")
const DmCard := preload("res://ui/dm_card.gd")
const ALL_OF_THEM := 83

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_words()
	_heroism()
	_marks()
	await _dm_side()
	await _casts()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("spells_low: %d failed" % failed)
	quit(1 if failed else 0)

static func spell(n: String, y: String, cn := "Cleric", ab := "wis") -> Dictionary:
	var e: Dictionary = SrdSpells.find(n, y).duplicate(true)
	e.merge({"source": cn, "ability": ab, "prepared": true, "alwaysPrepared": false, "usesSlot": int(e.level) > 0, "uses": null}, true)
	return e

static func caster(y: String, spells: Array, cls := "Cleric", more := {}) -> Dictionary:
	return hero(cls, 5, [], y, {"abilities": {"str": {"base": 16}, "dex": {"base": 14}, "con": {"base": 12}, "int": {"base": 10}, "wis": {"base": 16}, "cha": {"base": 16}}, "features": [],
		"spells": spells, "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}, {"level": 3, "max": 2, "used": 0}]}}.merged(more, true))

func _words() -> void:
	var text := func(n: String, y: String) -> String: return str(SrdSpells.find(n, y).description)
	ok("2014's Heroism has its higher slots", text.call("Heroism", "2014").contains("one additional creature for each slot level above 1st"))
	ok("2024's Command has Approach", text.call("Command", "2024").contains("Approach.</strong> The target moves toward you by the shortest and most direct route"))
	ok("2014's water puts out flames", text.call("Create or Destroy Water", "2014").contains("extinguishing exposed flames in the area"))
	ok("Hideous Laughter: the Intelligence limit is 2014's only", str(InApp.save_cond_of("Hideous Laughter", "2014").note).contains("Intelligence of 4") and not str(InApp.save_cond_of("Hideous Laughter", "2024").note).contains("Intelligence"))
	ok("Charm Person's end, each year's own", str(InApp.save_cond_of("Charm Person", "2014").note).contains("harmful") and str(InApp.save_cond_of("Charm Person", "2024").note).contains("damages it"))
	ok("Thunderwave's push is said, both years", ["2014", "2024"].all(func(y): return str(InApp.save_cond_of("Thunderwave", y).get("fail", "")).contains("pushed 10 ft")))
	ok("Dissonant Whispers' run too", str(InApp.save_cond_of("Dissonant Whispers", "2024").get("fail", "")).contains("reaction"))

func _heroism() -> void:
	for y in ["2014", "2024"]:
		ok("%s: Heroism takes one more a slot level" % y, int(InApp.buff_of("Heroism", y).get("up", 0)) == 1)
		var c := hero("Fighter", 5, [], y)
		ItemPlay.add_spell(c, {"name": "Heroism", "mod": 3, "from": "dev2", "conc": "Heroism"})
		Play.give_temp(c, ItemPlay.turn_temp(c), ItemPlay.turn_temp_from(c))
		var had := int(c.state.get("tempHp", 0))
		ItemPlay.end_spell(c, "Heroism", "dev2")
		ok("%s: its temporary hit points %s" % [y, "go when it ends" if y == "2014" else "stay when it ends"], had == 3 and int(c.state.get("tempHp", 0)) == (0 if y == "2014" else 3), c.state)
	var d := hero("Fighter", 5, [], "2014")
	Play.give_temp(d, 8)
	ItemPlay.add_spell(d, {"name": "Heroism", "mod": 3, "from": "dev2", "conc": "Heroism"})
	Play.give_temp(d, ItemPlay.turn_temp(d), ItemPlay.turn_temp_from(d))
	ItemPlay.end_spell(d, "Heroism", "dev2")
	ok("…not those from something else", int(d.state.get("tempHp", 0)) == 8, d.state)

func _marks() -> void:
	var f := fight3()
	var e := Fight.entry(f, "g1")
	Fight.mast_put(f, "g1", {"p": "Guiding", "by": "eri", "uid": "a", "till": "end"})
	ok("Guiding Bolt: anyone's next attack on it has advantage", Fight.next_adv(e, "holt").get("uses", []) == [{"p": "Guiding", "by": "eri"}], Fight.next_adv(e, "holt"))
	for i in 4:
		Fight.next(f)
	ok("…still there as the caster's next turn starts", str(f.cur) == "eri" and Fight.mast_by(e, "Guiding").size() == 1, e)
	Fight.next(f)
	ok("…gone as it ends", not e.has("mast"), e)
	Fight.mast_put(f, "g1", {"p": "Outlined", "by": "holt", "uid": "b", "spell": "Faerie Fire", "dev": "dev2"})
	var adv := Fight.next_adv(e, "eri")
	ok("Faerie Fire: advantage, not used up by an attack, none for one who can't see it", adv.get("why", []) == ["outlined by Holt"] and (adv.uses as Array).is_empty() and Fight.next_adv(e, "eri", "", false).is_empty(), adv)

# What Bane took off a roll, read from its words: "d20 (12) + 4 − 3 Bane = 13", 3; 0 without it, −1 when the sum is wrong.
static func _less(said: String) -> int:
	var m := RegEx.create_from_string("d20 \\((\\d+)[^)]*\\) ([+−]) (\\d+)(?: − (\\d) Bane)? = (−?-?\\d+)").search(said)
	if m == null:
		return -1
	var off := m.get_string(4).to_int()
	var tot := m.get_string(1).to_int() + m.get_string(3).to_int() * (1 if m.get_string(2) == "+" else -1) - off
	return off if tot == m.get_string(5).replace("−", "-").to_int() and off <= 4 else -1

# The app rolls Bane's d4 itself (it was only said on the creature's turn): its attacks and its saves, never a check.
func _bane(net, mv, gob: Dictionary, send: Callable) -> void:
	var stat: Dictionary = Monsters.of(gob)
	var th: Dictionary = mv.t
	var scim: Dictionary = stat.actions.filter(func(x): return x.has("hit"))[0]
	var words := func(l: Array) -> String: return " | ".join(l.map(func(x): return str(x[0])))
	var st := {}
	var got := []
	for i in 12:
		st = {"target": "Grik", "lines": [], "typing": -1}
		got.append(_less(words.call(DmCard._roll(stat, scim, mv, st, gob))))
	ok("Bane: 1 to 4 off each of its attack rolls", got.all(func(n): return n >= 1 and n <= 4), got)
	ok("…rolled each time", got.any(func(n): return n != got[0]), got)
	st = {"target": "", "lines": [], "typing": 0}
	var typed: Control = DmCard._typed(mv, stat, scim, st, gob)
	root.add_child(typed)
	var d4: LineEdit = typed.find_child("BaneDie", true, false)
	ok("…with the DM's own dice: a box for the d4", d4 != null)
	typed.find_children("", "LineEdit", true, false)[0].text = "12"
	if d4 != null:
		d4.text = "3"
	tap(_up(_label("Done ›")))
	ok("…and it's what comes off", _less(words.call(st.lines)) == 3, st.lines)
	typed.free()
	var chip := func(what: String) -> String:
		st = {}
		DmCard._check_roll(mv, gob, st, what, 2)
		return words.call(st.lines)
	ok("…off a save the DM rolls for it", _less(chip.call("WIS save")) in [1, 2, 3, 4], st)
	ok("…not off a check", _less(chip.call("Stealth")) == 0, st)
	var s: Dictionary = send.call("Sacred Flame", {"save": true, "save_ab": "dex", "dc": 12, "half": false})
	var off := _less(str(s.how))
	ok("…off its save against a player's spell", off in [1, 2, 3, 4], s.how)
	var how := str(s.how)
	HitCard._cover_put(s, 2)
	ok("…the same d4 when its cover changes", str(s.how).contains(" − %d Bane" % off) and str(s.how) != how, [how, s.how])
	HitCard._cover_put(s, 0)
	# A save with no card: Undead Fortitude, a monster's concentration.
	ok("…off Undead Fortitude and concentration", not Monsters.fort_save({"abilities": [10, 10, 10, 10, 10, 10]}, 5, 11, 2).up and Monsters.fort_save({"abilities": [10, 10, 10, 10, 10, 10]}, 5, 11, 1).up \
		and _less(str(Monsters.conc_save(stat, 4, 9, "2024", 3).dice)) == 3 and HitCard.SaveEdge.bane_d4(net, "g1") in [1, 2, 3, 4] and HitCard.SaveEdge.bane_d4(net, "g2") == 0)
	# 2024's grapple is a save, 2014's a contest of checks.
	var Grapple = load("res://core/grapple.gd")
	for y in ["2024", "2014"]:
		var side: Dictionary = Grapple.monster_side(stat, {"rules": y}, [], [], [], HitCard.baned(net, "g1"))
		var line: String = Grapple.them_said({"them": Grapple.them(side, 11), "rules": y, "dc": 13, "roll": 13, "who": "Eri"})
		ok("…%s's grapple: %s" % [y, "a save, so it counts" if y == "2024" else "a check, so it doesn't"], (_less(line) > 0) == (y == "2024") and _less(line) >= 0, line)
	# A save at the start of its turn (2014's shambling mound) was a plain d20: its conditions count too.
	var TurnDueUi = load("res://ui/turn_due.gd")
	var h := {"name": "Engulf", "from": "Mound", "type": "bludgeoning", "save": {"ab": "str", "dc": -10}}
	var did := {"t": "", "toks": []}
	var was := int(gob.hp)
	TurnDueUi._token(net, "g1", "Engulf (Mound)", h, {"total": 3, "parts": []}, did)
	ok("a save its turn asks for: made at DC −10, no damage", int(gob.hp) == was and str(did.t).contains("no damage"), did)
	Fight.set_cond(net.fight, "g1", "Paralyzed", true)
	TurnDueUi._token(net, "g1", "Engulf (Mound)", h, {"total": 3, "parts": []}, did)
	ok("…paralyzed, it fails STR by itself", int(net.table_token("g1").hp) < was, [did, net.table_token("g1").hp])
	Fight.set_cond(net.fight, "g1", "Paralyzed", false)

func _dm_side() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var th: Dictionary = Themes.get_theme("obsidian")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("sl.png"))
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2024", "hp": 60, "hp_max": 60, "ac": 15, "target": "g2", "c": 11, "r": 10}
	var grik := {"id": "g2", "name": "Grik", "art": "goblin", "ed": "2024", "hp": 60, "hp_max": 60, "ac": 15, "target": "g1", "c": 12, "r": 10}
	var eri := {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("sl.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, grik, eri]}]}
	net.shared_file = "sl.png"
	net.role = "host"
	net.fight = fight3()
	net.away = {"dev1": {"char": "Eri", "name": ""}}  # at the table (not on the bench), with no phone behind it here
	net.sheets["dev1"] = hero()
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var e := Fight.entry(net.fight, "g1")
	var last := func() -> Dictionary:
		var hb: Node = root.get_node("HitCards/Box")
		return hb.get_child(hb.get_child_count() - 1).get_meta("s")
	var send := func(n: String, more: Dictionary) -> Dictionary:
		var sc := InApp.save_cond_of(n, "2024")
		var r := {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": n, "dmg": 5, "type": "poison", "nofx": true, "spell": true, "ed": "2024", "cond": sc.get("cond", []), "cond_note": str(sc.get("note", ""))}
		for k in ["fail", "mark", "till"]:
			if sc.has(k):
				r[k] = sc[k]
		HitCard.player_attack(self, th, r.merged(more, true), net)
		return last.call()
	var s: Dictionary = send.call("Guiding Bolt", {"roll": 18})
	ok("a Guiding Bolt that hits leaves its mark", Fight.mast_by(e, "Guiding") == ["Eri"], e)
	HitCard._dm_apply(self, th, net, s, root.get_node("HitCards/Box").get_child(-1), 1)
	ok("…\"It misses\" takes it off", not e.has("mast"), e)
	HitCard._dm_apply(self, th, net, s, root.get_node("HitCards/Box").get_child(-1), 0)
	net._fight_apply("dev1", {"op": "mastery_used", "id": "g1", "p": "Guiding", "by": "eri"})
	ok("a player's roll uses it up", not e.has("mast"), e)
	Fight.mast_put(net.fight, "g1", {"p": "Guiding", "by": "eri", "uid": "again", "till": "end"})
	# A creature of the DM's attacking it uses it up.
	var swing := {"name": "Scimitar", "desc": "Melee Weapon Attack: +4 to hit, reach 5 ft., one target.", "hit": 4, "dmg": [{"dice": "1d6+2", "type": "slashing"}]}
	var am := DmCard.adv_rules(mv, grik, Monsters.of(grik), swing)
	ok("a creature of the DM's has advantage on it too", str(am.get("adv", [])).contains("Guiding Bolt"), am)
	DmCard._roll_used(mv, grik, {"rules": am})
	ok("…and its roll uses it up", not e.has("mast"), e)
	# Faerie Fire and Bane last as long as the caster concentrates.
	send.call("Faerie Fire", {"save": true, "save_ab": "dex", "dc": 40, "dmg": 0, "conc": true})
	Fight.set_cond(net.fight, "g1", "Invisible", true)
	ok("Faerie Fire on a failed save: outlined, and no longer invisible to an attack", Fight.mast_by(e, "Outlined") == ["Eri"] and not ("Invisible" in DmCard._fight_conds(net, "g1")), [e, DmCard._fight_conds(net, "g1")])
	Fight.set_cond(net.fight, "g1", "Invisible", false)
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Bless"})
	ok("…another spell's end leaves it", Fight.mast_by(e, "Outlined").size() == 1, e)
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Faerie Fire"})
	ok("…its own takes it off", not e.has("mast"), e)
	net._fight_apply("dev1", {"op": "spell_again", "spell": "Faerie Fire"})
	ok("…and \"it goes on\" brings it back", Fight.mast_by(e, "Outlined") == ["Eri"], e)
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Faerie Fire"})
	send.call("Bane", {"save": true, "save_ab": "cha", "dc": 40, "dmg": 0, "conc": true})
	ok("Bane's d4 is kept on the creature", Fight.mast_by(e, "Baned") == ["Eri"] and Fight.mast_word(e.mast[0]) == "Baned by Eri" and str(load("res://core/reminders.gd").of(net, e)).contains("1d4"), e)
	_bane(net, mv, gob, send)
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Bane"})
	ok("…and once it ends, nothing comes off", _less(" | ".join(DmCard._roll(Monsters.of(gob), swing, mv, {"target": "Grik", "lines": [], "typing": -1}, gob).map(func(l): return str(l[0])))) == 0)
	s = send.call("Bane", {"save": true, "save_ab": "dex", "dc": 1, "dmg": 0, "conc": true})
	# (Its +2 Dexterity: with Charisma's −1 a natural 1 failed even DC 1, one run in 20.)
	ok("…not on one that saved", not e.has("mast"), e)
	# Until the end of the caster's next turn.
	net.fight.cur = "eri"
	send.call("Ray of Sickness", {"roll": 18})
	var sick := func() -> bool: return not Fight._cond_of(e, "Poisoned").is_empty()
	ok("Ray of Sickness: Poisoned", sick.call(), e)
	Fight.next(net.fight)
	while str(net.fight.cur) != "eri":
		Fight.next(net.fight)
	ok("…past its own turn, as the caster's next one starts", str(net.fight.cur) == "eri" and sick.call(), e)
	Fight.next(net.fight)
	ok("…until that one ends", not sick.call() and not e.has("mast"), e)
	net.fight.cur = "eri"
	s = send.call("Ray of Sickness", {"roll": 18})
	HitCard._dm_apply(self, th, net, s, root.get_node("HitCards/Box").get_child(-1), 1)
	ok("…a miss after all: neither the condition nor its clock", not sick.call() and not e.has("mast"), e)
	# 2014's Color Spray, a pool of hit points: the same clock.
	net.fight.cur = "eri"
	var cs := InApp.save_cond_of("Color Spray", "2014")
	HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "", "attack": "Color Spray", "dmg": 0, "type": "", "nofx": true, "spell": true, "ed": "2014", "pool": 500, "ids": ["g1"], "marks": {},
		"cond": cs.cond, "cond_note": str(cs.note), "till": cs.till, "cond_left": 1}, net)
	ok("2014's Color Spray: Blinded until the caster's next turn ends", not Fight._cond_of(e, "Blinded").is_empty() and int(Fight._cond_of(e, "Blinded").left) == -1 and e.mast.any(func(m): return m.p == "Held" and m.cond == "Blinded" and m.till == "end"), e)
	e.conds = []
	e.erase("mast")
	# Sleep: the second save, said on its turn.
	send.call("Sleep", {"save": true, "save_ab": "wis", "dc": 40, "dmg": 0, "conc": true, "cond_wake": true, "cond_again": "WIS save, DC 40"})
	var tips := str(load("res://core/reminders.gd").of(net, e))
	ok("2024's Sleep: its turn says the save as it ends", tips.contains("WIS save, DC 40") and tips.contains("Unconscious"), [tips, e])
	Fight.set_cond(net.fight, "g1", "Incapacitated", false)
	# Protection from Evil and Good.
	var skel := {"id": "g1", "name": "Bones", "art": "skeleton", "ed": "2024", "target": "eri"}
	var on := func(tk: Dictionary) -> bool: return str(DmCard.adv_rules(mv, tk, Monsters.of(tk), swing).get("dis", [])).contains("Protection from Evil and Good")
	gob.target = "eri"
	ok("nothing without the spell", not on.call(skel))
	ItemPlay.add_spell(net.sheets["dev1"], {"name": "Protection from Evil and Good", "from": "dev2"})
	ok("Protection from Evil and Good: a skeleton has disadvantage, a bandit hasn't", on.call(skel) and not on.call(gob.merged({"art": "bandit"}, true)), DmCard.adv_rules(mv, skel, Monsters.of(skel), swing))
	ItemPlay.add_spell(net.sheets["dev1"], {"name": "Sanctuary", "from": "dev2"})
	var war := DmCard.adv_rules(mv, gob, Monsters.of(gob), swing)
	ok("Sanctuary: said to the DM as a goblin aims at the warded one", DmCard.adv_said({"rules": war, "mode": 0}).contains("WIS save"), war)
	mv.queue_free()
	net.fight = {}
	net.role = ""
	for c in root.get_node("HitCards/Box").get_children():
		c.free()
	await _frames()

func _shown(net, c: Dictionary) -> Control:
	table_of(net, c)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	return sh

func _casts() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var c := caster("2024", [spell("Guiding Bolt", "2024")])
	var sh = await _shown(net, c)
	Fight.mast_put(net.fight, "g1", {"p": "Guiding", "by": "holt", "uid": "x", "till": "end"})
	ok("a player's attack reads another's Guiding Bolt", str(sh._target_fx({"kind": "weapon", "name": "Mace"}).get("adv", [])).contains("Guiding Bolt"), sh._target_fx({"kind": "weapon"}))
	Fight.entry(net.fight, "g1").erase("mast")
	Fight.mast_put(net.fight, "g1", {"p": "Outlined", "by": "holt", "uid": "y", "spell": "Faerie Fire", "dev": "dev2"})
	Fight.set_cond(net.fight, "g1", "Invisible", true)
	var fx: Dictionary = sh._target_fx({"kind": "weapon", "name": "Mace"})
	ok("…and Faerie Fire's outline, which an invisible one can't get out of", str(fx.get("adv", [])).contains("outlined by Holt") and (fx.get("dis", []) as Array).is_empty(), fx)
	sh.queue_free()
	await _frames()
	# Sanctuary: who it's for, not who it's aimed at.
	for y in ["2014", "2024"]:
		c = caster(y, [spell("Sanctuary", y)])
		sh = await _shown(net, c)
		sh._cast(0, 1)
		await _frames(6)
		ok("%s: Sanctuary asks who it's for" % y, _label_with("Sanctuary · Warded") != null, _labels(root).map(func(l): return l.text).slice(-14))
		tap(_up(_label("You")))
		await _frames(3)
		tap(_up(_label("Cast it")))
		await _frames(8)
		ok("…the ward is on them, no enemy named", ItemPlay.records(c).map(func(r): return r.name) == ["Sanctuary"] and _label_with("Sanctuary → Goblin") == null and attacks_in(sent(net)).is_empty(), ItemPlay.records(c))
		ok("…casting a spell %s" % ("ends it" if y == "2024" else "on a friend doesn't end it"), ItemPlay.broken_by(c, "cast") == (["Sanctuary"] if y == "2024" else []))
		ItemPlay.add_spell(c, {"name": "Sanctuary", "from": ""})
		ok("…an attack does", ItemPlay.broken_by(c, "attack") == ["Sanctuary"])
		sh.queue_free()
		await _frames()
	# Divine Favor's d4 is for attacks with weapons in 2024.
	for y in ["2014", "2024"]:
		c = caster(y, [spell("Divine Favor", y, "Paladin", "cha")], "Paladin")
		sh = await _shown(net, c)
		if y == "2014":
			c.state["concentration"] = "Divine Favor"
		else:
			SrdSpells.start_lasting(c, "Divine Favor", str(net.fight.get("id", "")), 2, 10)
		var fist: Dictionary = await sh._rider_roll({"kind": "unarmed", "name": "Unarmed Strike", "damage": "4 Bludgeoning"}, false)
		var mace: Dictionary = await sh._rider_roll({"kind": "weapon", "name": "Mace", "damage": "1d6+3 Bludgeoning"}, false)
		ok("%s: Divine Favor on a mace%s" % [y, ", not on a fist" if y == "2024" else " and a fist"], int(mace.add) > 0 and (int(fist.add) > 0) == (y == "2014"), [mace, fist])
		sh.queue_free()
		await _frames()
	# A smite cast on a critical hit: its dice twice.
	for n in ["Searing Smite", "Divine Smite", "Shining Smite"]:
		c = caster("2024", [spell(n, "2024", "Paladin", "cha")], "Paladin")
		sh = await _shown(net, c)
		var lv := int(c.spells[0].level)
		for crit in [true, false]:
			net.turn = {}
			net._out.clear()
			sh._smite({"kind": "weapon", "name": "Mace", "damage": "1d6+3 Bludgeoning"}, crit, true, {"lines": [], "add": 0, "maybe": 0, "parts": []})
			await sh._cast(0, lv)
			await _frames(3)
			var l: Array = attacks_in(sent(net))
			var want: String = {"Searing Smite": ["1d6", "2d6"], "Divine Smite": ["2d8", "4d8"], "Shining Smite": ["2d6", "4d6"]}[n][1 if crit else 0]
			ok("%s on a%s hit: %s" % [n, " critical" if crit else "", want], l.size() == 1 and str(l[0].rolls).contains(want + " (") and l[0].get("critical", false) == crit, l)
		sh.queue_free()
		await _frames()
	# 1d8 more on an undead.
	c = caster("2024", [spell("Divine Smite", "2024", "Paladin", "cha")], "Paladin")
	sh = await _shown(net, c)
	for tk in c.maps[0].tokens:
		if str(tk.id) == "g1":
			tk["art"] = "zombie"
	net._out.clear()
	await sh._cast(0, 1)
	await _frames(3)
	var u: Array = attacks_in(sent(net))
	ok("Divine Smite from the spell list on a zombie: 3d8", u.size() == 1 and str(u[0].rolls).contains("3d8 ("), u)
	sh.queue_free()
	await _frames()
	# 2014's Branding Smite waits for its hit.
	c = caster("2014", [spell("Branding Smite", "2014", "Paladin", "cha")], "Paladin")
	sh = await _shown(net, c)
	net.role = ""
	net.fight = {}
	sh._smite({"kind": "weapon", "name": "Mace", "damage": "1d6+3 Bludgeoning"}, true, true, {"lines": [], "add": 0, "maybe": 0, "parts": []})
	await _frames()
	sh.roll_later(0)
	await _frames(4)
	ok("2014's Branding Smite on a critical hit: 4d6", _label_with("4d6 (") != null, _labels(root).map(func(l): return l.text).slice(-8))
	sh.queue_free()
	await _frames()
	# False Life.
	for y in ["2014", "2024"]:
		c = caster(y, [spell("False Life", y, "Wizard", "int")], "Wizard")
		sh = await _shown(net, c)
		await sh._cast(0, 2)
		await _frames(3)
		var tmp := int(c.state.get("tempHp", 0))
		var lo := 10 if y == "2014" else 11
		ok("%s: False Life with a level 2 slot: %s and 5 more" % [y, "1d4 + 4" if y == "2014" else "2d4 + 4"], tmp >= lo and tmp <= (13 if y == "2014" else 17), c.state)
		ok("…%s" % ("for an hour: gone with it" if y == "2014" else "nothing to run out"), ItemPlay.records(c).size() == (1 if y == "2014" else 0))
		if y == "2014":
			ItemPlay.end(c, str(ItemPlay.records(c)[0].key))
			ok("…then none are left", int(c.state.get("tempHp", 0)) == 0, c.state)
		sh.queue_free()
		await _frames()
	# Expeditious Retreat, Goodberry.
	for y in ["2014", "2024"]:
		c = caster(y, [spell("Expeditious Retreat", y, "Wizard", "int"), spell("Goodberry", y, "Druid")], "Wizard")
		sh = await _shown(net, c)
		var dash := func() -> bool: return Bonus.options(c, Rules.compute(c)).any(func(e): return str(e.name) == "Dash (Expeditious Retreat)" and e.btns == ["Dash"])
		var before: bool = dash.call()
		await sh._cast(0, 1)
		await _frames(3)
		ok("%s: Expeditious Retreat is a Dash, and one more from the bonus actions while it lasts" % y, not before and int(net.my_turn().get("dash", 0)) == 1 and net.my_turn().get("bonus_undo", {}).get("dash", false) and dash.call(), net.my_turn())
		await sh._cast(1, 1)
		await _frames(3)
		var bag: Array = c.items.filter(func(it): return str(it.name) == "Goodberry")
		var row: Array = Bonus.options(c, Rules.compute(c)).filter(func(e): return str(e.name).begins_with("Goodberry"))
		ok("%s: Goodberry: ten to eat, 1 hit point each, with %s" % [y, "an action" if y == "2014" else "a bonus action"], bag.size() == 1 and int(bag[0].quantity) == 10 and row.size() == 1 and str(row[0].roll) == "1" and (str(row[0].turn) == "action") == (y == "2014"), [bag, row])
		sh.queue_free()
		await _frames()
	# Inflict Wounds: an attack in 2014, a save in 2024.
	for y in ["2014", "2024"]:
		c = caster(y, [spell("Inflict Wounds", y)])
		sh = await _shown(net, c)
		var iw := {}
		for i in 20:
			seed(i)
			net.turn = {}
			net._out.clear()
			c.spellSlots.standard[1].used = 0
			await sh._cast(0, 2)
			await _frames(2)
			var l: Array = attacks_in(sent(net))
			if l.size() and not l[0].get("nat1", false) and not l[0].get("crit", false):
				iw = l[0]
				break
		ok("%s: Inflict Wounds with a level 2 slot: %s" % [y, "an attack, 4d10" if y == "2014" else "a CON save, 3d10, half"], str(iw.get("rolls", "")).contains("4d10 (" if y == "2014" else "3d10 (")
			and (iw.has("roll") and not iw.save if y == "2014" else not iw.has("roll") and iw.save_ab == "con" and iw.half), iw)
		sh.queue_free()
		await _frames()
	# Hex: which ability.
	c = caster("2024", [spell("Hex", "2024", "Warlock", "cha")], "Warlock")
	sh = await _shown(net, c)
	sh._cast(0, 1)
	await _frames(5)
	tap(_up(_label_with("Goblin")))
	await _frames(5)
	tap(_up(_label("Wisdom")))
	await _frames(6)
	ok("Hex asks which ability, and says it to the table", net.combat_log.any(func(e): return str(e.get("text", "")) == "Eri's Hex on Goblin: disadvantage on its Wisdom checks."), net.combat_log.map(func(e): return e.get("text", "")))
	# Sleep's second save goes along.
	var sl := spell("Sleep", "2024", "Wizard", "int")
	sl["computed"] = {"dc": 15}
	var how: Dictionary = sh._sc_how(sl, InApp.save_cond_of("Sleep", "2024"), ["Incapacitated"])
	ok("2024's Sleep: the second save is sent with it", str(how.get("cond_again", "")) == "WIS save, DC 15" and not sh._sc_how(sl, InApp.save_cond_of("Sleep", "2014"), ["Unconscious"]).has("cond_again"), how)
	sh.queue_free()
	await _frames()
