# The spells of levels 4 and 5 (SRD 5.1 and 5.2.1): what the read of 2026-12-25 found wrong or missing
# (docs/srd/spells-4.md, spells-5.md). Real casts from the sheet (tests/srd_area_check.gd's table and helpers),
# and the DM's real card. Each fails without its fix. Through tests/all.sh (spells_mid): its own settings.
extends "res://tests/srd_area_check.gd"

const Rules := preload("res://core/engine.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Monsters := preload("res://core/monsters.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const HitCard := preload("res://ui/hit_card.gd")
const PARTS := 3  # all of them: a crash half way isn't "all passed"

var parts := 0

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	# The sheet without its waits: nobody asked who it's at, every message kept, a question answered with `pick`.
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nvar pick := \"\"\nvar asked := []\nfunc _aim_first(_what: String, _reach_ft: int, _max_ft := -1, _many := false) -> String:\n\treturn \"\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _info_sheet(a: String, _b: Color, c: String, _d := []) -> Control:\n\tsaid += a + c\n\treturn null\n" \
		+ "func _ask_type(n: String, picks: Array, _last: String, _w := {}, _ask := \"\", _hint := \"\") -> String:\n\tasked.append([n, picks])\n\treturn pick if pick in picks else str(picks[0])\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	_words()
	await _later()
	await _own()
	if parts != PARTS:
		ok("%d parts ran, not %d: one crashed on the way" % [parts, PARTS], false)
	print("spells_mid: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(0 if fails == 0 else 1)

# A wizard of level 17 who casts with INT 16: +9 to hit, DC 17.
static func _wiz(y: String, names: Array) -> Dictionary:
	var ch := _pc(y, names)
	ch.classes[0]["spellcasting"] = {"ability": "int"}
	return ch

func _note(n: String, y: String) -> String:
	return str(InApp.save_cond_of(n, y).get("note", ""))

func _says(n: String, y: String) -> String:
	return str(SrdSpells.find(n, y).description)

static func _key(name: String, year: String) -> String:
	for k in Monsters.all(year):
		if str(Monsters.all(year)[k].get("name", "")) == name:
			return k
	return ""

# ---------- the book's words ----------
func _words() -> void:
	ok("2014 Phantasmal Killer and Weird: a save at the END of its turns", ["Phantasmal Killer", "Weird"].all(func(n): return _says(n, "2014").contains("At the end of each of the") and not _says(n, "2014").contains("At the start") and _note(n, "2014").contains("at the end of each")),
		[_says("Phantasmal Killer", "2014"), _note("Weird", "2014")])
	ok("Hold Monster: not on undead in 2014 only", _note("Hold Monster", "2014").contains("Not on undead") and not _note("Hold Monster", "2024").contains("undead") and _note("Hold Monster", "2024").contains("at the end of each"), _note("Hold Monster", "2024"))
	ok("…2014's own words", _says("Hold Monster", "2014").contains("At the end of each of its turns") and _says("Hold Monster", "2014").contains("6th level or higher") and not _says("Hold Monster", "2014").contains("location"), _says("Hold Monster", "2014"))
	ok("Polymorph: 0 hit points ends 2014's, no temporary ones left ends 2024's", _note("Polymorph", "2014").contains("0 hit points") and _note("Polymorph", "2024").contains("temporary") and not _note("Polymorph", "2024").contains("0 hit points"), _note("Polymorph", "2024"))
	ok("2014 Polymorph: nothing to a shapechanger", _says("Polymorph", "2014").contains("no effect on a shapechanger or a creature with 0 hit points") and not _says("Polymorph", "2014").contains("automatically succeeds")
		and SaveEdge.kind("Polymorph", "2014").get("none", []) == ["shapechanger"] and SaveEdge.kind("Polymorph", "2024").is_empty(), SaveEdge.kind("Polymorph", "2014"))
	ok("2014 Fire Shield: warm and chill, the book's words", _says("Fire Shield", "2014").contains("warm shield or a chill shield") and not _says("Fire Shield", "2014").contains("depending on the model"), _says("Fire Shield", "2014"))
	ok("2024 Hallow: Resistance among its effects, once", _says("Hallow", "2024").count("Resistance to one damage type") == 1, _says("Hallow", "2024"))
	ok("2014 Fabricate: a 10-foot cube", int(SrdSpells.find("Fabricate", "2014").range.aoeValue) == 10)
	# A character made before these fixes: put right as the sheet opens.
	var old := _pc("2024", ["Guardian of Faith"])
	old.spells[0].merge({"srd": "5.2", "damage": null, "damageWhen": null}, true)
	ok("…a character made before them gets them too", SrdSpells.follow(old) and str(U_dice(old.spells[0])) == "20", old.spells[0])
	parts += 1

static func U_dice(sp: Dictionary) -> String:
	return str(sp.damage.get("dice", "")) if sp.get("damage") is Dictionary else ""

# ---------- the damage that comes later ----------
# Rolled from the concentration line or the status row, at the first creature in the list.
func _roll(ss: Node, n: String) -> Array:
	net._out.clear()
	ss.said = ""
	ss.roll_later(_idx(ss, n))
	await _pick_first()
	await _frames(10)
	return _sent(net, "attack")

func _later() -> void:
	for y in ["2014", "2024"]:
		var ss = await _sheet(_wiz(y, ["Wall of Fire", "Guardian of Faith", "Faithful Hound", "Cloudkill"]))
		var r := await _cast(ss, "Wall of Fire")
		ok("%s Wall of Fire: a DEX save as it appears" % y, r.sent.size() == 1 and str(r.sent[0].get("save_ab", "")) == "dex" and r.sent[0].half == true, r.sent)
		ok("…and it says when it burns again", str(r.said).contains("ends its turn in the wall or within 10 ft"), r.said)
		var a := await _roll(ss, "Wall of Fire")
		ok("…after that, no save: 5d8", a.size() == 1 and a[0].save == false and not a[0].has("save_ab") and int(a[0].dmg) >= 5, a)
		await _cast(ss, "Guardian of Faith")
		ok("%s Guardian of Faith: on the status row" % y, "Guardian of Faith" in SrdSpells.later_on(ss.ch), ss.ch.state)
		a = await _roll(ss, "Guardian of Faith")
		ok("…20 radiant, half on a DEX save", a.size() == 1 and int(a[0].dmg) == 20 and str(a[0].type) == "radiant" and str(a[0].get("save_ab", "")) == "dex" and a[0].half == true, a)
		await _cast(ss, "Faithful Hound")
		if y == "2014":
			for k in 12:  # (a natural 1 sends nothing)
				net._out.clear()
				ss.roll_later(_idx(ss, "Faithful Hound"))
				await _frames(12)
				a = _sent(net, "attack")
				if a.size():
					break
			ok("2014 Faithful Hound: its bite rolls to hit, with your +9", a.size() == 1 and a[0].save == false and int(a[0].get("roll", 0)) >= 11 and int(a[0].roll) <= 29 and int(a[0].dmg) >= 4 and str(ss.said).contains("+ 9 ="), [a, ss.said])
		else:
			a = await _roll(ss, "Faithful Hound")
			ok("2024 Faithful Hound: a DEX save, as before", a.size() == 1 and str(a[0].get("save_ab", "")) == "dex" and not a[0].has("roll"), a)
		r = await _cast(ss, "Cloudkill")
		ok("%s Cloudkill: %s" % [y, "nothing yet at the cast" if y == "2014" else "5d8 and a CON save at the cast"], r.sent.is_empty() if y == "2014" else (r.sent.size() == 2 and int(r.sent[0].dmg) >= 5 and str(r.sent[0].save_ab) == "con" and r.sent[0].half == true), r)
		a = await _roll(ss, "Cloudkill")
		ok("…and again on whoever comes in", a.size() == 1 and int(a[0].dmg) >= 5 and str(a[0].get("save_ab", "")) == "con", a)
		await _bye(ss)
	parts += 1

# ---------- your own save, and Dispel Evil and Good's cast ----------
func _own() -> void:
	for y in ["2014", "2024"]:
		var ch := _wiz(y, ["Contact Other Plane", "Dispel Evil and Good"])
		ch.spells[1]["attack"] = "melee"  # as a sheet from before, or D&D Beyond's
		var ss = await _sheet(ch)
		ok("%s Contact Other Plane: DC 15, not your own" % y, int(ss.s.spells[0].computed.dc) == 15 and int(ss.s.spells[1].computed.dc) != 15, ss.s.spells[0].computed)
		var seen := {}
		for k in 60:
			seed(k)
			ch.state = {}
			ss.rebuild()
			ss.said = ""
			await ss._cast(0, 5)
			await _frames(3)
			var hp: Dictionary = Rules.compute(ch).hitPoints
			seen["failed" if str(ss.said).contains("failed.") else "made"] = [int(hp.max) - int(hp.current), Play.conditions(ch), str(ss.said)]
			if seen.size() == 2:
				break
		ok("…made: five questions, no harm", seen.has("made") and seen.made[0] == 0 and seen.made[1].is_empty() and seen.made[2].contains("five questions"), seen)
		ok("…failed: 6d6, and %s" % ("Incapacitated" if y == "2024" else "insane, in words"), seen.has("failed") and seen.failed[0] >= 6 and seen.failed[0] <= 36 and seen.failed[1] == (["Incapacitated"] if y == "2024" else [])
			and seen.failed[2].contains("Incapacitated" if y == "2024" else "insane") and not seen.failed[2].contains("rare case"), seen)
		if y == "2024":
			Play.set_condition(ch, "Incapacitated", true)
			ch.state["otherPlane"] = true
			Play.long_rest(ch)
			ok("…until a long rest", Play.conditions(ch).is_empty() and not ch.state.has("otherPlane"), ch.state)
		ch.state = {}
		ss.rebuild()
		var r := await _cast(ss, "Dispel Evil and Good")
		ok("%s Dispel Evil and Good: no attack roll at the cast" % y, not str(r.said).contains("to hit") and not str(r.said).contains("d20") and Play.concentration(ch) == "Dispel Evil and Good", r.said)
		await _bye(ss)
	parts += 1
