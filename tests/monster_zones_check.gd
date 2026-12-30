# A monster's spell that goes on hurting whoever is in it (core/monster_zones.gd; the user's rulings, 2026-12-29: docs/srd-rulings.md
# "A monster's spell that lasts"): Spirit Guardians, Cloudkill, Moonbeam, Wall of Fire… of both years, from the DM's card to
# the turn order's lines, the ring on every screen and the half speed in it.
# With tests/turn_start_check.gd's table and helpers. Through tests/all.sh (monster_zones): its own settings. -- OUT_DIR
extends "res://tests/turn_start_check.gd"

const Cast := preload("res://core/monster_cast.gd")
const DmCast := preload("res://ui/dm_cast.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Zones := preload("res://core/monster_zones.gd")
const Engine_ := preload("res://core/engine.gd")
const ALL := 68

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_read()
	await _priest14()
	await _priest24()
	await _cloud()
	await _beam()
	await _wall()
	await _guardian()
	await _hands()
	_player()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("monster_zones: %d failed" % failed)
	quit(1 if failed else 0)

func one(key: String, y: String, n: String) -> Dictionary:
	for g in Cast.of(Monsters.stats(key, y)):
		for x in g.spells:
			if x.name == n:
				return Cast.action(x, y, int(g.level))
	return {}

func _box(id: String) -> Control:
	return DmCast.box(mv, _tok(id), Monsters.of(_tok(id)), DmCard._state(mv, _tok(id)))

# Cast from its card; at: where the DM puts it, [c, r].
func _cast(id: String, said: String, at := []) -> bool:
	var b := _box(id)
	for l in b.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("level")).map(func(c): return str(c.get_meta("level"))):
		var has := func(x: Control): return x.find_children("*", "Control", true, false).filter(func(c): return str(c.get_meta("cast", "")) == said)
		if has.call(b).is_empty():
			tap(b.find_children("*", "Control", true, false).filter(func(c): return str(c.get_meta("level", "")) == l)[0])
			b.free()
			b = _box(id)
		if has.call(b).size():
			tap(has.call(b)[0])
			await _frames()
			if at.size():
				if mv.area_place == null or not is_instance_valid(mv.area_place):
					b.free()
					return false
				mv.area_place._finish({"origin": Vector2(at[0], at[1])})
				await _frames()
			b.free()
			return true
	b.free()
	return false

func _press(id: String, n: String) -> bool:
	var b := _box(id)
	var c: Node = b.find_child(n, true, false) if b != null else null
	var got := c != null
	if got:
		tap(_up(c))
		for i in 200:
			await process_frame
			if i > 3 and TurnDueUi._busy.is_empty():
				break
	if b != null:
		b.free()
	return got

# (In the app the turn order reads its lines anew at every change.)
func _go(id: String, c: int, r: int) -> void:
	for tk in net.ch.maps[0].tokens:
		if tk.id == id:
			tk.c = c
			tk.r = r

func _zone(done := false) -> Array:
	return _rows().filter(func(r): return r.has("zone") and r.has("did") == done)

func _lines() -> Array:
	return _zone().map(_said)

# ---------- the rules and the numbers ----------

func _read() -> void:
	var bad := []
	var n := 0
	for y in ["2014", "2024"]:
		for key in Monsters.all(y):
			for g in Cast.of(Monsters.stats(str(key), y)):
				for x in g.spells:
					var a := Cast.action(x, y, int(g.level))
					if a.has("lasts") != (Zones.rule(str(x.name), y).size() > 0):
						bad.append([y, key, x.name])
					if a.has("lasts"):
						n += 1
						var z: Dictionary = a.lasts
						if z.dice == "" or z.type == "" or (z.ab == "") != (x.name == "Wall of Fire") or z.dc < 10 or Zones.clean(JSON.parse_string(JSON.stringify(z))) != z:
							bad.append([y, key, z])
	ok("every caster's: its save, its dice, its type, and the host keeps it whole", bad.is_empty() and n >= 14, [n, bad])
	var p := one("priest", "2014", "Spirit Guardians")
	ok("a priest's Spirit Guardians: WIS, DC 13, 3d8 radiant, half, 10 minutes", p.lasts == {"y": "2014", "ab": "wis", "dc": 13, "dice": "3d8", "type": "radiant", "half": true, "conc": true, "rounds": 100}, p.get("lasts"))
	ok("…no save as it's cast, either year", not p.has("dc") and not one("priest", "2024", "Spirit Guardians").has("dc"))
	var x := {"dc": 13, "mod": 3, "hit": 5, "by": 5, "evil": true, "name": "Spirit Guardians"}
	var SrdS = load("res://core/srd_spells.gd")
	ok("…an evil caster's are necrotic", Cast.lasts(x, SrdS.find("Spirit Guardians", "2014"), "2014", 3).type == "necrotic")
	ok("a turn started in it hurts by 2014's, one ended in it by 2024's", ["Spirit Guardians", "Cloudkill", "Moonbeam", "Blade Barrier"].all(func(s): return Zones.rule(s, "2014").at == "start" and Zones.rule(s, "2024").at == "end"))
	ok("…Insect Plague and Wall of Fire as it ends, both years", ["Insect Plague", "Wall of Fire"].all(func(s): return Zones.rule(s, "2014").at == "end" and Zones.rule(s, "2024").at == "end"))

# ---------- Spirit Guardians ----------

func _priest14() -> void:
	await _foes([["p", "Priest", "priest", {"ed": "2014", "c": 20, "r": 20, "target": ""}], ["g1", "Goblin", "goblin", {"ed": "2014", "c": 21, "r": 20}], ["n1", "Guard", "guard", {"ed": "2014", "c": 20, "r": 22, "npc": true, "owner": ""}]])
	_go("eri", 18, 20)
	_to("p")
	ok("the priest casts it", await _cast("p", "Spirit Guardians, level 3"))
	ok("…kept on its token, with its save and its damage", _tok("p").get("keeps", {}).get("Spirit Guardians", {}).get("zone", {}).get("dice") == "3d8" and net.conc_of("p") == "Spirit Guardians", _tok("p").get("keeps"))
	ok("…nothing at once, though Eri stands in it (2014: \"starts its turn there\")", _zone().is_empty(), _lines())
	net._mon_aura_at = -9999
	net._mon_aura_tick()
	var rings: Array = net.mon_auras(_tok("p"))
	ok("its ring goes to every screen: 15 ft, a foe's", rings.size() == 1 and int(rings[0].feet) == 15 and rings[0].side == "foe", rings)
	ok("…the DM's map draws it", mv._auras_for(_tok("p")).size() == 1 and mv._auras_for(_tok("g1")).is_empty())
	var n: int = net.combat_log.size()
	net._mon_aura_at = -9999
	net._mon_aura_tick()
	ok("…said once", net.combat_log.size() == n)
	ok("Eri is slowed in it, its own side isn't", net.spirits_on(_tok("eri")) == ["m:p"] and net.spirits_on(_tok("g1")).is_empty(), [net.spirits_on(_tok("eri")), net.spirits_on(_tok("g1"))])
	_next()
	ok("the goblin's turn: nothing, it's spared", _zone().is_empty(), _lines())
	_to("eri")
	var l := _lines()
	ok("Eri's turn starts in it: a WIS save, DC 13, or 3d8 radiant, half on a success", l.size() == 1 and l[0].contains("Eri starts their turn in it: a WIS save, DC 13, or 3d8 radiant (half on a success).") and l[0].contains("Not this time"), l)
	await _tap(_zone()[0], "DueSkip")
	ok("Not this time: gone", _zone().is_empty(), _lines())
	_go("eri", 10, 10)
	_go("eri", 18, 20)
	ok("…out and in again the same turn: nothing more (once a turn)", _zone().is_empty(), _lines())
	_go("eri", 10, 10)
	_next()
	_to("eri")
	ok("a turn started outside: nothing", _zone().is_empty(), _lines())
	_go("eri", 18, 20)
	l = _lines()
	ok("…she comes into it: due now", l.size() == 1 and l[0].contains("Eri came into it"), l)
	await _tap(_zone()[0], "DueRoll")
	_go("eri", 10, 10)
	ok("…asked, and she runs out again: the line stays, for its Undo", _zone(true).size() == 1, _rows().map(_said))
	_next()
	_to("p")
	_go("p", 11, 11)
	ok("2014's moved onto her: not till her turn starts", _zone().is_empty(), _lines())
	_to("eri")
	ok("…then it is", _zone().size() == 1, _lines())
	net.conc_put("p", "")
	ok("its concentration over: no line, no ring", _zone().is_empty(), _lines())
	net._mon_aura_at = -9999
	net._mon_aura_tick()
	ok("…on any screen", net.mon_auras(_tok("p")).is_empty() and net.spirits_on(_tok("eri")).is_empty(), net.mon_auras(_tok("p")))
	await _dm_done()

func _priest24() -> void:
	await _foes([["p", "Priest", "priest", {"c": 20, "r": 20}], ["f1", "Ally", "goblin", {"c": 21, "r": 21, "npc": true, "friend": true}], ["g1", "Goblin", "goblin", {"c": 19, "r": 20}]])
	_go("eri", 10, 10)
	_to("p")
	ok("2024's priest casts it", await _cast("p", "Spirit Guardians, level 3"), _box("p").find_children("*", "Control", true, false).filter(func(c): return c.has_meta("cast") or c.has_meta("level")).map(func(c): return [c.get_meta("cast", ""), c.get_meta("level", "")]))
	_go("p", 12, 10)
	var l := _lines()
	ok("…walks up to Eri: \"it moved onto Eri\", due at once", l.size() == 1 and l[0].contains("it moved onto Eri"), l)
	var hp := int(_tok("g1").hp)
	await _tap(_zone()[0], "DueRoll")
	ok("…asked, and the goblin beside it is spared", _zone().is_empty() and _zone(true).size() == 1 and int(_tok("g1").hp) == hp, _rows().map(_said))
	_to("eri")
	ok("her turn starts in it: nothing yet (2024: \"ends its turn there\")", _zone().is_empty(), _lines())
	_next()
	l = _zone().map(_said)
	ok("…ended there: due, on the next one's turn", l.size() == 1 and l[0].contains("Eri ended their turn in it"), l)
	_to("eri")
	_go("eri", 30, 30)
	_next()
	ok("…she left before it ended: nothing", _zone().is_empty(), _lines())
	await _dm_done()
	# Cast on her after her turn: that turn didn't end in it.
	await _foes([["p", "Priest", "priest", {"c": 12, "r": 10}]])
	_next()
	await _cast("p", "Spirit Guardians, level 3")
	ok("cast on Eri just after her turn: that turn didn't end in it", _zone().is_empty(), _lines())
	await _dm_done()

# ---------- Cloudkill: 2014's moves on ----------

func _cloud() -> void:
	await _foes([["l", "Lich", "lich", {"ed": "2014", "c": 20, "r": 20}], ["g1", "Goblin", "goblin", {"ed": "2014", "c": 30, "r": 20}], ["z1", "Zombie", "zombie", {"ed": "2014", "c": 30, "r": 21}]])
	_go("eri", 29, 20)
	_to("l")
	ok("a lich's Cloudkill, put on the map", await _cast("l", "Cloudkill, level 5", [30, 20]))
	ok("…where it is, on its token", _tok("l").keeps.Cloudkill.zone.at == [30.0, 20.0], _tok("l").get("keeps"))
	ok("…it doesn't move on as it's cast", _rows("drift").is_empty())
	_next()
	var l := _lines()
	ok("the goblin's turn starts in it: it's hurt too", l.size() == 1 and l[0].contains("Goblin starts its turn in it: a CON save, DC 20, or 5d8 poison"), l)
	var hp := int(_tok("g1").hp)
	await _tap(_zone()[0], "DueRoll")
	ok("…rolled: off its hit points", int(_tok("g1").hp) < hp and _zone(true).size() == 1, [_tok("g1").hp, _rows().map(_said)])
	_go("g1", 5, 5)
	ok("…it leaves: the line stays, for its Undo", _zone(true).size() == 1 and _zone().is_empty(), _rows().map(_said))
	_go("g1", 30, 20)
	await _tap(_zone(true)[0], "DueUndo")
	ok("…Undo gives them back", int(_tok("g1").hp) == hp and _zone().size() == 1, _tok("g1").hp)
	_to("z1")
	ok("a zombie, immune to poison: no line", _zone().is_empty(), _lines())
	_to("l")
	var d := _rows("drift")
	ok("the lich's next turn: it moves 10 ft away from it", d.size() == 1 and _said(d[0]).contains("it moves 10 ft away from Lich now"), d.map(_said))
	await _tap(d[0], "DueDrift")
	ok("…moved: two squares on", _tok("l").keeps.Cloudkill.zone.at == [32.0, 20.0], _tok("l").keeps)
	d = _rows("drift")
	ok("…once", d.size() == 1 and d[0].has("did"), d)
	await _tap(d[0], "DueUndo")
	ok("…Undo: back where it was", _tok("l").keeps.Cloudkill.zone.at == [30.0, 20.0] and not _rows("drift")[0].has("did"), _tok("l").keeps)
	await _dm_done()

# ---------- Moonbeam: its caster moves it ----------

func _beam() -> void:
	await _foes([["d", "Druid", "druid", {"c": 20, "r": 20}], ["g1", "Goblin", "goblin", {"c": 30, "r": 30}]])
	_go("eri", 15, 15)
	_to("d")
	ok("a druid's Moonbeam", await _cast("d", "Moonbeam, level 2", [30, 30]), _said_in(_box("d")))
	var l := _lines()
	ok("2024: whoever it lands on, as it's cast", l.size() == 1 and l[0].contains("Goblin is in it: a CON save, DC 13, or 2d10 radiant (half on a success)"), l)
	ok("…no damage rolled for the target besides", not DmCard._state(mv, _tok("d")).has("send"), DmCard._state(mv, _tok("d")).get("send"))
	await _tap(_zone()[0], "DueRoll")
	_go("g1", 35, 35)
	_to("eri")
	_next()
	_to("d")
	ok("nobody in it: nothing", _zone().is_empty(), _lines())
	var b := _box("d")
	var c: Node = b.find_child("ZoneMove", true, false)
	ok("its next turn: Move it, an action", c != null and _said_in(b).contains("Move it · action"), _said_in(b))
	if c != null:
		tap(_up(c))
		await _frames()
		mv.area_place._finish({"origin": Vector2(15, 15)})
		await _frames()
	b.free()
	l = _lines()
	ok("…moved onto Eri: due at once (2024)", l.size() == 1 and l[0].contains("it moved onto Eri: a CON save, DC 13, or 2d10 radiant"), l)
	await _dm_done()

func _said_in(n: Node) -> String:
	return " / ".join(n.find_children("*", "Label", true, false).map(func(l): return l.text))

# ---------- a wall: the DM knows who's in it ----------

func _wall() -> void:
	await _foes([["e", "Efreeti", "efreeti", {"c": 20, "r": 20, "target": "eri"}], ["g1", "Goblin", "goblin", {"c": 21, "r": 20}]])
	_to("e")
	ok("an efreeti's Wall of Fire: no place asked", await _cast("e", "Wall of Fire, level 7") or await _cast("e", "Wall of Fire, level 4"), _said_in(_box("e")))
	_to("eri")
	_next()
	var l := _lines()
	ok("Eri's turn ended: \"if …\", no save", l.size() == 1 and l[0].contains("if Eri ended their turn in it, or within 10 ft of its hot side") and l[0].contains("no save"), l)
	_next()
	ok("…not after the monsters' own turns", _zone().is_empty(), _lines())
	await _dm_done()

func _guardian() -> void:
	await _foes([["m", "Mummy Lord", "mummy-lord", {"ed": "2014", "c": 20, "r": 20}]])
	_go("eri", 10, 10)
	_to("m")
	ok("a mummy lord's Guardian of Faith", await _cast("m", "Guardian of Faith, level 4", [15, 10]))
	_to("eri")
	ok("she stands away from it: nothing", _zone().is_empty(), _lines())
	_go("eri", 13, 10)
	var l := _lines()
	ok("…a step near it: DEX, 20 radiant, half", l.size() == 1 and l[0].contains("Eri moved within 10 ft of it: a DEX save, DC 17, or 20 radiant (half on a success)"), l)
	await _tap(_zone()[0], "DueSkip")
	_next()
	_to("eri")
	ok("…her next turn starts there: nothing by itself", _zone().is_empty(), _lines())
	_go("eri", 14, 10)
	ok("…a step from one square near it to another: again", _zone().size() == 1, _lines())
	await _dm_done()

# ---------- by the DM's hand ----------

func _hands() -> void:
	await _foes([["e", "Efreeti", "efreeti", {"ed": "2014", "c": 20, "r": 20, "target": "eri"}], ["g1", "Goblin", "goblin", {"ed": "2014", "c": 21, "r": 20}]])
	_to("e")
	await _cast("e", "Wall of Fire, level 4")
	var hp := int(_tok("g1").hp)
	ok("its card: who came into it", await _press("e", "Came_g1"), _said_in(_box("e")))
	ok("…rolled at once: 5d8 fire, no save", int(_tok("g1").hp) <= hp - 5, [hp, _tok("g1").hp])
	ok("…and not twice in a turn", not await _press("e", "Came_g1"))
	ok("It's over", await _press("e", "KeepsOver") and U_(_tok("e")).is_empty(), _tok("e").get("keeps"))
	await _dm_done()
	await _foes([["p", "Priest", "priest", {"ed": "2014", "c": 20, "r": 20}]])
	_to("p")
	await _cast("p", "Spirit Guardians, level 3")
	net._mon_aura_at = -9999
	net._mon_aura_tick()
	ok("a priest's ring…", net.mon_auras(_tok("p")).size() == 1)
	await _press("p", "KeepsOver")
	net._mon_aura_at = -9999
	net._mon_aura_tick()
	ok("…goes as the DM says it's over", net.mon_auras(_tok("p")).is_empty(), net.mon_auras(_tok("p")))
	await _dm_done()
	# Taken back: nothing of it stays.
	await _foes([["p", "Priest", "priest", {"ed": "2014", "c": 20, "r": 20}]])
	_to("p")
	await _cast("p", "Spirit Guardians, level 3")
	await _press("p", "TakeBack")
	ok("Take it back: it isn't there", U_(_tok("p")).is_empty() and net.conc_of("p") == "", _tok("p").get("keeps"))
	await _dm_done()
	# Telekinesis comes again, as an action.
	await _foes([["c", "Cloud Giant", "cloud-giant", {"ed": "2014", "c": 20, "r": 20, "target": "eri"}]])
	_to("c")
	await _cast("c", "Telekinesis, level 5") or await _cast("c", "Telekinesis")
	_next()
	_to("c")
	var s := _said_in(_box("c"))
	ok("a cloud giant's Telekinesis again: an action, no slot", s.contains("Telekinesis again") and s.contains("action, no slot") and not s.contains("bonus action, no slot"), s)
	# A guest DM's change: the host keeps its place, its save and its dice.
	var was: Dictionary = _tok("c").keeps.duplicate(true)
	net._dm_tokens([{"id": "c", "keeps": {"Cloudkill": {"g": "5th level", "round": 3, "turn": "x", "fight": "f", "zone": {"y": "2014", "ab": "con", "dc": 20, "dice": "5d8", "type": "poison", "half": true, "conc": true, "rounds": 100, "at": [30, 20], "junk": 1}}}}], [])
	var z: Dictionary = U_(_tok("c")).get("Cloudkill", {}).get("zone", {})
	ok("a guest DM's: kept whole by the host, and no more than that", was.has("Telekinesis") and z.get("at") == [30.0, 20.0] and z.get("dice") == "5d8" and z.get("dc") == 20 and not z.has("junk"), [was, _tok("c").get("keeps")])
	await _dm_done()

func U_(tk: Dictionary) -> Dictionary:
	return tk.keeps if tk.get("keeps") is Dictionary else {}

# ---------- the player's own speed ----------

func _player() -> void:
	var h := hero("Fighter", 5, [], "2014")
	h["speed"] = {"walk": 30}
	h["state"] = {}
	ok("30 ft, 15 in a foe's Spirit Guardians", Engine_._exhausted(h, 30.0) == 30.0 and Engine_._exhausted(h.merged({"state": {"spirited": true}}, true), 30.0) == 15.0)
	ok("…half once, with 2014's Exhaustion too", Engine_._exhausted(h.merged({"state": {"spirited": true, "exhaustion": 2}}, true), 30.0) == 15.0)
