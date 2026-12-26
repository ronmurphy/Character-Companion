# Falling, jumping, and a creature's Exhaustion and Dodge, both years (SRD 5.1 p. 85-86, 291; 5.2 p. 181-184):
# ui/hurt_heal.gd's Fall, core/table_net.gd take_hit, core/play.gd jumps, core/save_edge.gd tired, ui/map_view.gd
# slowed_ft, ui/turn_ui.gd _tired_rows (the missing rows of docs/srd/11-conditions-glossary.md, 2026-12-26).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (moves): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const DmCard := preload("res://ui/dm_card.gd")
const HurtHeal := preload("res://ui/hurt_heal.gd")
const MapView := preload("res://ui/map_view.gd")
const AttackMode := preload("res://core/attack_mode.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const Checks := preload("res://core/checks.gd")
const DmDo := preload("res://core/dm_do.gd")
const Grapple := preload("res://core/grapple.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Reactions := preload("res://core/reactions.gd")
const TurnHarm := preload("res://core/turn_harm.gd")
const TurnDue := preload("res://ui/turn_due.gd")
const ALL_OF_THEM := 81

var net
var mv
var gob := {}
var eri := {}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	await _jumps()
	await _table()
	await _tired()
	_burning()
	await _falls()
	mv.queue_free()
	await _frames()
	await _fell_player()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("moves: %d failed" % failed)
	quit(1 if failed else 0)

func words(n: Node) -> String:
	return " | ".join(n.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return str(l.text))) if n != null else ""

# ---------- jumps ----------

func j4(c: Dictionary) -> Array:
	var j: Dictionary = Play.jumps(c, Rules.compute(c))
	return [j.long, j.high, j.long0, j.high0]

func _jumps() -> void:
	for y in ["2014", "2024"]:
		ok("%s: Strength 16: 16 ft long and 6 high with a run, half of each standing" % y, j4(hero("Fighter", 5, [], y)) == [16, 6, 8, 3], j4(hero("Fighter", 5, [], y)))
		var weak := hero("Wizard", 5, [], y, {"abilities": {"str": {"base": 7}, "dex": {"base": 14}, "con": {"base": 12}}})
		ok("%s: Strength 7: 7 and 1, standing 3 and 0" % y, j4(weak) == [7, 1, 3, 0], j4(weak))
		var thief := hero("Rogue", 5, [], y, {"abilities": {"str": {"base": 10}, "dex": {"base": 18}, "con": {"base": 12}}, "features": [{"name": "Second-Story Work"}]})
		ok("%s: a Thief %s" % [y, "4 ft farther with a run" if y == "2014" else "jumps by Dexterity"], j4(thief) == ([14, 3, 5, 1] if y == "2014" else [18, 7, 9, 3]), j4(thief))
	var champ := hero("Fighter", 7, [], "2014", {"features": [{"name": "Remarkable Athlete"}]})
	ok("2014: a Champion's Remarkable Athlete: 3 ft farther with a run", j4(champ) == [19, 6, 8, 3], j4(champ))
	ok("…2024's is something else", j4(hero("Fighter", 7, [], "2024", {"features": [{"name": "Remarkable Athlete"}]})) == [16, 6, 8, 3])
	for y in ["2014", "2024"]:
		var boots := {"id": "b", "name": "Boots of Striding and Springing", "equipped": true, "attuned": true, "requiresAttunement": true, "quantity": 1}
		for how in ["Jump", "Boots of Striding and Springing"]:
			var c := hero("Fighter", 5, [boots] if how != "Jump" else [], y)
			if how == "Jump":
				ItemPlay.add_spell(c, {"name": "Jump"})
			ok("%s %s: %s" % [y, how, "three times as far" if y == "2014" else "30 ft for 10, the rest as it was"], j4(c) == ([48, 18, 24, 9] if y == "2014" else [16, 6, 8, 3]) and str(Play.jumps(c, Rules.compute(c)).leap) == ("" if y == "2014" else how), [j4(c), Play.jumps(c, Rules.compute(c))])
		var frog := hero("Druid", 5, [], y)
		frog.state["shape"] = {"key": "frog", "name": "Frog", "temp": 0, "rules": y}
		ok("%s: a frog's Standing Leap, run or not" % y, j4(frog) == [10, 5, 10, 5], j4(frog))
	var sh = load("res://ui/sheet.gd").new().setup(hero("Fighter", 5, [], "2014"))
	root.add_child(sh)
	await _frames()
	var said := str(sh._speed_parts())
	ok("the sheet says them where it explains the speeds", said.contains("Long jump · standing 8 ft.") and said.contains("High jump · standing 3 ft.") and said.contains("A jump: after 10 ft. on foot"), said)
	sh.queue_free()
	await _frames()

# ---------- a creature's Exhaustion ----------

func _table() -> void:
	net = Net.get_net(self)
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("mo.png"))
	gob = {"id": "g1", "name": "Vex", "art": "goblin", "ed": "2014", "hp": 90, "hp_max": 90, "ac": 13, "target": "eri", "c": 11, "r": 10}
	eri = {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("mo.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, eri], "npcs": []}]}
	net.shared_file = "mo.png"
	net.role = "host"
	net.fight = fight3()
	net.fight.cur = "g1"
	net.away = {"dev1": {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 600000}}
	net.combat_log = []
	net.sheets["dev1"] = hero("Fighter", 5, [], "2014")
	mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	mv._sync_turn()

func year(y: String) -> void:
	Monsters.dm_year = y
	gob["ed"] = y

func conds() -> Array:
	return AttackMode.names(Fight.entry(net.fight, "g1").conds)

func tire(n: int) -> void:
	for i in 7:
		Fight.set_cond(net.fight, "g1", "Exhaustion %d" % i, false)
	if n > 0:
		Fight.set_cond(net.fight, "g1", "Exhaustion %d" % n, true)

func swing() -> Dictionary:
	var st := Monsters.of(gob)
	var a: Dictionary = st.actions.filter(func(x): return x.has("hit"))[0]
	return DmCard.adv_for(mv, gob, st, a, {"target": "Eri", "target_dev": "dev1", "lines": [], "typing": -1})

# A burning monster's DC 10 DEX check (2014's Alchemist's Fire): how many of 400 put it out. DEX +2: 13 of 20.
class Tu:
	var net
	func mark_dirty() -> void:
		pass

func _burning() -> void:
	var tu := Tu.new()
	tu.net = net
	var outs := func() -> int:
		var n := 0
		for i in 400:
			Fight.entry(net.fight, "g1")["harm"] = [TurnHarm.FLASK.duplicate()]
			TurnDue.out_now(tu, {"h": TurnHarm.FLASK, "id": "g1", "k": "x"}, true)
			n += 0 if TurnHarm.words(Fight.entry(net.fight, "g1")).size() else 1
		return n
	var got := []
	for x in [["2024", 0], ["2024", 3], ["2014", 0], ["2014", 1]]:
		year(x[0])
		tire(int(x[1]))
		got.append(outs.call())
	ok("putting its fire out: 13 of 20", got[0] in range(220, 301) and got[2] in range(220, 301), got)
	ok("2024, Exhaustion 3: 6 off, 7 of 20", got[1] in range(100, 181), got)
	ok("2014, Exhaustion 1: disadvantage, 17 of 40", got[3] in range(130, 211), got)
	tire(0)
	Fight.entry(net.fight, "g1").erase("harm")
	year("2014")
	net.alert = {}

func _tired() -> void:
	var tu = load("res://ui/turn_ui.gd").new()
	tu.set_character(net.ch, "obsidian")
	tu.active = true
	root.add_child(tu)
	await _frames()
	year("2024")
	tu.cond_pop("eri")
	ok("a player's Exhaustion is on their own sheet, not here", tu._pop.find_child("TiredRow", true, false) == null)
	tu.cond_pop("g1")
	tap(tu._pop.find_child("Tired_2", true, false))
	ok("a monster's: picked with its conditions", conds() == ["Exhaustion 2"], conds())
	tu.cond_pop("g1")
	ok("…its rule under it", words(tu._pop).contains("4"), words(tu._pop))
	tap(tu._pop.find_child("Tired_3", true, false))
	ok("…up a level, one at a time", conds() == ["Exhaustion 3"], conds())
	tu.cond_pop("g1")
	tap(tu._pop.find_child("Tired_1", true, false))
	ok("…and down", conds() == ["Exhaustion 1"], conds())
	var m: Array = tu._marks(Fight.entry(net.fight, "g1")).filter(func(x): return str(x.n).begins_with("Exhaustion"))
	ok("…its mark in the turn order, the level on it", m.size() == 1 and str(m[0].get("badge", "")) == "1" and str(m[0].key) == "exhaustion", m)
	tu.cond_pop("g1")
	tap(tu._pop.find_child("Tired_0", true, false))
	ok("…off", conds().is_empty(), conds())
	tu.queue_free()
	await _frames()

	for n in [2, 4]:  # (the old one not taken off first)
		net.fight_op({"op": "cond", "id": "g1", "n": "Exhaustion %d" % n, "on": true, "left": -1})
	ok("a new level takes the old one's place by itself", conds() == ["Exhaustion 4"], conds())
	tire(0)

	# 2024: 2 off every d20 a level, 5 ft a level; no disadvantage.
	var ft: int = mv.speed_squares(gob)
	tire(3)
	var am := swing()
	ok("2024, level 3: 6 off its attack roll, no disadvantage", SaveEdge.less(am) == 6 and int(am.mode) == 0, am)
	var state := {"target": "Eri", "target_dev": "dev1", "lines": [], "typing": -1}
	var st := Monsters.of(gob)
	var a: Dictionary = st.actions.filter(func(x): return x.has("hit"))[0]
	state.lines = DmCard._roll(st, a, mv, state, gob)
	var r := RegEx.create_from_string("d20 \\((\\d+)\\) \\+ (\\d+) − 6 exhaustion = (-?\\d+)").search(str(state.lines))
	ok("…and the roll itself says so", r != null and int(r.get_string(1)) + int(r.get_string(2)) - 6 == int(r.get_string(3)), state.lines)
	var e: Dictionary = SaveEdge.at(net, gob, "con")
	ok("…6 off a save", SaveEdge.less(e) == 6 and int(e.mode) == 0 and SaveEdge.less_said(6, 6) == " − 6 exhaustion", e)
	Fight.mast_put(net.fight, "g1", {"p": "Baned", "by": "eri", "name": "Eri", "left": 5})
	e = SaveEdge.at(net, gob, "con")
	if e.get("bane", false) == true:
		ok("…Bane's d4 as well", SaveEdge.less(e) - 6 in [1, 2, 3, 4] and SaveEdge.less_said(8, 6) == " − 6 exhaustion − 2 Bane", e)
	else:
		ok("…Bane's d4 as well", false, [e, Fight.entry(net.fight, "g1")])
	Fight.entry(net.fight, "g1").erase("mast")
	ok("…Undead Fortitude and concentration: 6 off", SaveEdge.bane_d4(net, "g1") == 6 and int(Monsters.fort_save(st, 5, 10, 6, 6).tot) == 10 + Monsters.save_bonus(st, "con") - 6 and str(Monsters.fort_save(st, 5, 10, 6, 6).dice).contains("− 6 exhaustion"), Monsters.fort_save(st, 5, 10, 6, 6))
	ok("…said on its concentration", Monsters.conc_said("Bless", Monsters.conc_save(st, 5, 10, "2024", 6, 6), false).contains("6 off for exhaustion"))
	var ck: Dictionary = Checks.roll_monster(gob, {"ab": "dex", "skill": "stealth"}, 10, 15, [{"n": "Exhaustion 3"}])
	ok("…a check: 6 off, one die", int(ck.total) == 15 + int(ck.bonus) - 6 and (ck.dice as Array).size() == 1, ck)
	var th: Dictionary = Grapple.them(Grapple.monster_side(st, {"rules": "2024"}, Fight.entry(net.fight, "g1").conds), 12, 12)
	ok("…6 off against a grapple", int(th.tot) == 12 + int(th.b) - 6 and Grapple.them_said({"rules": "2024", "dc": 14, "them": th}).contains("− 6 exhaustion"), th)
	for w in ["DEX save", "Stealth", "WIS check"]:
		state.erase("lines")
		DmCard._check_roll(mv, gob, state, w, 2)
		ok("…its card's %s: 6 off" % w, str(state.get("lines", "")).contains("+ 2 − 6 exhaustion"), state.get("lines"))
	var hit := {"who": "Eri", "attack": "Maul", "to": "Vex", "to_id": "g1", "dmg": 5, "type": "bludgeoning", "roll": 40, "ed": "2024", "dev": "dev1", "mastery": {"p": "Topple", "mod": 3, "dc": 30}}
	HitCard.player_attack(self, Themes.get_theme("obsidian"), hit, net, 13)
	ok("…6 off Topple's save, said to the DM", str(net.combat_log[-1]).contains("− 6 exhaustion"), net.combat_log)
	Fight.set_cond(net.fight, "g1", "Prone", false)
	var typed: Control = DmCard._typed(mv, st, a, state, gob)
	root.add_child(typed)
	typed.find_children("", "LineEdit", true, false)[0].text = "15"
	tap(_up(_label("Done ›")))
	ok("…and off the DM's own dice, typed", str(state.lines).contains("− 6 exhaustion = %d" % (15 + int(a.hit) - 6)), state.lines)
	typed.free()
	gob.merge({"art": "zombie", "hp": 5}, true)
	HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "attack": "Mace", "to": "Vex", "to_id": "g1", "dmg": 9, "type": "bludgeoning", "roll": 40, "ed": "2024", "dev": "dev1"}, net, 8)
	ok("…a zombie's Undead Fortitude on the hit's card", str(net.combat_log[-1]).contains("− 6 exhaustion"), net.combat_log[-1])
	gob.merge({"art": "goblin", "hp": 90, "target": "eri"}, true)  # (down, it had none)
	tire(3)
	ok("…15 ft slower", mv.speed_squares(gob) == ft - 3, [ft, mv.speed_squares(gob)])
	tire(5)
	ok("…25 ft at level 5", mv.speed_squares(gob) == maxi(0, ft - 5), mv.speed_squares(gob))

	# 2014: checks from level 1, half speed from 2, attacks and saves from 3, no speed at 5.
	year("2014")
	tire(1)
	ck = Checks.roll_monster(gob, {"ab": "dex", "skill": "stealth"}, 10, -1, [{"n": "Exhaustion 1"}])
	ok("2014, level 1: its checks at disadvantage, nothing off", (ck.dice as Array).size() == 2 and int(ck.total) == int(ck.d) + int(ck.bonus), ck)
	ok("…its speed, attacks and saves as they were", mv.speed_squares(gob) == ft and int(swing().mode) == 0 and int(SaveEdge.at(net, gob, "con").mode) == 0)
	tire(2)
	ok("…level 2: half its speed", mv.speed_squares(gob) == ft / 2 and int(swing().mode) == 0, mv.speed_squares(gob))
	tire(3)
	am = swing()
	e = SaveEdge.at(net, gob, "con")
	ok("…level 3: attacks at disadvantage, and says why", int(am.mode) == -1 and str(am.rules.dis).contains("exhaustion 3") and SaveEdge.less(am) == 0, am)
	ok("…and saves", int(e.mode) == -1 and str(e.dis).contains("exhaustion 3") and SaveEdge.less(e) == 0, e)
	ok("…the ones on a plain d20 too", str(SaveEdge.staggered_d20(net, "g1", 10)[1]).contains("exhaustion 3") and int(SaveEdge.staggered_d20(net, "g1", 1)[0]) == 1, SaveEdge.staggered_d20(net, "g1", 10))
	# Its Dodge (ui/dm_card.gd _stance; the rest of it in tests/monster_magic_check.gd) ends at a Speed of 0.
	Fight.set_cond(net.fight, "g1", "Dodging", true)
	var on_it := func() -> int: return int(AttackMode.mode([], Fight.entry(net.fight, "g1").conds, 1, false, "Vex").mode)
	ok("a tired one still dodges", on_it.call() == -1)
	tire(5)
	ok("…level 5: it can't move, and its Dodge is over", mv.speed_squares(gob) == 0 and mv.held_by(gob) == "Exhaustion 5" and on_it.call() == 0 and not "dodging" in SaveEdge.at(net, gob, "dex").adv, [mv.speed_squares(gob), on_it.call()])
	year("2024")
	ok("…2024's rule for it is another", on_it.call() == -1 and mv.held_by(gob) == "")
	Fight.set_cond(net.fight, "g1", "Dodging", false)
	tire(0)

# ---------- falls ----------

func fall(ft: String, who: Dictionary, fell := {}, water := false) -> Control:
	var hh = HurtHeal.open(self, Themes.get_theme("obsidian"), net, fell)
	if fell.is_empty():
		hh._mode = "fall"
		hh._names = {"dev1": "Eri"}
		hh._who = who
	hh._water = water
	hh._amt.text = ft
	hh._fill()
	return hh

func _falls() -> void:
	net.combat_log = []
	ok("1d6 for every 10 ft, 20d6 at most", HurtHeal.fall_dice(9) == 0 and HurtHeal.fall_dice(10) == 1 and HurtHeal.fall_dice(39) == 3 and HurtHeal.fall_dice(200) == 20 and HurtHeal.fall_dice(1000) == 20)
	ok("the feet as they're typed", HurtHeal.feet("30") == 30 and HurtHeal.feet(" 30 ft.") == 30 and HurtHeal.feet("3d6") == -1 and HurtHeal.feet("") == -1)
	# On a monster, from its card.
	year("2014")
	var row: Control = DmCard._checks_row(mv, gob, Monsters.of(gob), DmCard._state(mv, gob))
	var chip: Control = row.find_child("ItFell", true, false)
	ok("its card: It fell ›", chip != null)
	mv.add_child(row)
	tap(chip)
	var hh = root.get_node_or_null("HurtHeal")
	ok("…asks how far, for it alone", hh != null and hh._mode == "fall" and hh._picked() == ["g1"] and not hh._modes.visible, [hh])
	row.queue_free()
	if hh == null:
		return
	hh._amt.text = "8"
	hh._send()
	ok("under 10 ft: nothing, and it stays open", int(gob.hp) == 90 and hh._err.visible and conds().is_empty(), gob.hp)
	mv._sel = 0
	mv.card_for = "g1"
	mv._show_token_bar()
	hh._amt.text = "35 ft"
	hh._say_about()
	ok("…35 ft: 3d6, said before it's rolled", hh._about.text.contains("3d6") and hh._about.text.contains("Prone"), hh._about.text)
	hh._send()
	await _frames()
	var lost := 90 - int(gob.hp)
	ok("…rolled: 3 to 18 off, and Prone", lost >= 3 and lost <= 18 and conds() == ["Prone"], [lost, conds()])
	ok("…its open card shows both", words(mv._token_bar).contains("HIT POINTS | %d |" % int(gob.hp)) and words(mv._token_bar).contains("Prone"), words(mv._token_bar))
	ok("…in History, as bludgeoning", net.combat_log.any(func(x): return str(x.get("from", "")) == "A fall of 35 ft" and str(x.get("type", "")) == "bludgeoning" and int(x.taken) == lost), net.combat_log)
	Fight.set_cond(net.fight, "g1", "Prone", false)
	var defs := {"g": gob.art}
	var most := 0
	for i in 60:
		gob["hp"] = 90
		fall("200", {}, gob)._send()
		most = maxi(most, 90 - int(gob.hp))
	ok("20d6 is the most", most <= 90 and most > 40, most)
	gob.art = "gargoyle"
	var stone: Array = Monsters.after_defences(Monsters.now(net, gob), 10, "bludgeoning")
	gob.art = "fire-elemental"
	Fight.set_cond(net.fight, "g1", "Prone", false)
	gob["hp"] = 90
	fall("30", {}, gob)._send()
	ok("one that can't be prone isn't, hurt all the same", not "Prone" in conds() and int(gob.hp) < 90, [conds(), gob.hp])
	gob.art = str(defs.g)
	gob["hp"] = 2
	fall("200", {}, gob)._send()
	ok("one it kills: down, no Prone to put", int(gob.hp) == 0 and not "Prone" in conds(), [gob.hp, conds()])
	gob["hp"] = 90

	# On players: a hit to their own device.
	net.combat_log = []
	fall("20", {"dev1": true})._send()
	var e: Dictionary = net.combat_log[-1] if net.combat_log.size() else {}
	ok("a player's: 2d6 bludgeoning to their device, the dice in History", str(e.get("to_dev", "")) == "dev1" and str(e.get("type", "")) == "bludgeoning" and int(e.dmg) >= 2 and int(e.dmg) <= 12 and str(e.rolls).contains("2d6"), e)
	hh = fall("20", {"dev1": true})
	ok("2014: no check over water", hh.find_child("Water", true, false) == null)
	hh.close()
	await _frames()
	net.sheets["dev1"] = hero("Fighter", 5, [], "2024")
	hh = fall("20", {"dev1": true})
	ok("2024: into water, the DM's to say", hh.find_child("Water", true, false) != null)
	tap(hh.find_child("Water", true, false))
	ok("…picked", hh._water == true)
	hh.close()
	await _frames()
	net.combat_log = []
	var bad := []
	for i in 40:
		fall("60", {"dev1": true}, {}, true)._send()
		var x: Dictionary = net.combat_log[-1]
		var m := RegEx.create_from_string("= (\\d+), half: (\\d+)").search(str(x.rolls))
		if m == null or int(m.get_string(1)) / 2 != int(x.dmg) or int(m.get_string(2)) != int(x.dmg):
			bad.append(x)
	ok("…its check made: half of what's rolled, rounded down", bad.is_empty() and net.combat_log.size() == 40, bad.slice(0, 1))

# ---------- on the player's device ----------

func _fell_player() -> void:
	net.process_mode = Node.PROCESS_MODE_DISABLED
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		table_of(net, c)
		net.fight = fight3()
		net.fight.list[0].dev = net.device_id()
		net.lock_off = true
		var h := {"id": "f" + y, "from": "A fall of 30 ft", "attack": "", "dmg": 11, "type": "bludgeoning", "fall": 30}
		net.take_hit(h)
		ok("%s: a fall: the damage, and Prone" % y, int(Rules.compute(c).hitPoints.current) == int(Rules.compute(c).hitPoints.max) - 11 and Play.has_condition(c, "Prone") and int(h.taken) == 11, [h, c.state])
		HitCard.hit(self, c, h)
		await _frames()
		ok("…their card says so", _label("You fell 30 ft") != null and _label_with("You're prone now") != null, _labels(root).map(func(l): return l.text).slice(0, 12))
		net._fix("f" + y, -1, "Undo")
		ok("…Undo: up again, the hit points back", not Play.has_condition(c, "Prone") and int(Rules.compute(c).hitPoints.current) == int(Rules.compute(c).hitPoints.max), c.state)
		Play.set_condition(c, "Prone", true)
		net.take_hit({"id": "g" + y, "from": "A fall of 30 ft", "attack": "", "dmg": 11, "type": "bludgeoning", "fall": 30})
		net._fix("g" + y, -1, "Undo")
		ok("…prone before it: Undo leaves that", Play.has_condition(c, "Prone"))
		Play.set_condition(c, "Prone", false)
		net.take_hit({"id": "k" + y, "from": "A fall of 30 ft", "attack": "", "dmg": 0, "type": "bludgeoning", "fall": 30})
		ok("…no damage from it: still standing", not Play.has_condition(c, "Prone"))
		net.take_hit({"id": "n" + y, "from": "Trap", "attack": "", "dmg": 11, "type": "bludgeoning"})
		ok("…a hit that isn't a fall: standing", not Play.has_condition(c, "Prone"))
	var lock := hero("Warlock", 5, [], "2014", {"spells": [{"name": "Hellish Rebuke", "level": 1, "prepared": true, "castingTime": "1 reaction", "range": "60 ft"}], "spellSlots": {"pact": {"level": 3, "max": 2, "used": 0}}})
	table_of(net, lock)
	var by := func(h: Dictionary) -> Array: return Reactions.for_hit(lock, "bludgeoning", h.merged({"dmg": 8, "attack": "Club", "from": "Vex", "from_id": "g1"})).map(func(x): return str(x.get("name", x.get("n", x))))
	ok("nobody to rebuke for a fall", str(by.call({})).contains("Rebuke") and not str(by.call({"fall": 30})).contains("Rebuke"), [by.call({}), by.call({"fall": 30})])
	net.process_mode = Node.PROCESS_MODE_INHERIT
