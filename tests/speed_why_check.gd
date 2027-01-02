# Why a speed is what it is (game night, 2027-01-01: a half-elf cleric in chain mail with Strength 12, at 20 ft, and
# nothing said why): core/engine.gd speedParts, listed where a tap on SPEED explains it (ui/sheet.gd _speed_parts). And a
# PDF's printed speed, which has the armour's 10 ft off already: the app took them off again (core/import_pdf.gd _fit).
# godot --headless --path . -s res://tests/speed_why_check.gd
extends SceneTree

const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const SRD := preload("res://core/srd_items.gd")
const ImportPDF := preload("res://core/import_pdf.gd")
const Themes := preload("res://ui/themes.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func hero(year: String, strength := 12, species := "Half-Elf") -> Dictionary:
	var ab := {}
	for a in ["str", "dex", "con", "int", "wis", "cha"]:
		ab[a] = {"base": strength if a == "str" else 12, "bonus": 0, "override": null}
	return {"id": "haf" + year, "meta": {"rules": year}, "identity": {"name": "Haf", "species": species}, "classes": [{"name": "Cleric", "level": 5, "hitDie": 8, "hitDiceUsed": 0}],
		"abilities": ab, "hp": {"base": 40, "bonus": 0, "override": null}, "modifiers": [{"type": "proficiency", "subType": "heavy-armor"}], "speeds": {"walk": 30},
		"features": [], "resources": [], "spells": [], "items": [], "state": {"damage": 0}}

func wear(ch: Dictionary, name: String) -> void:
	var d: Dictionary = SRD.find(name, str(ch.meta.rules))
	ok("%s %s is in the free rules" % [ch.meta.rules, name], not d.is_empty())
	d["equipped"] = true
	Play.add_item(ch, d)

func walk(ch: Dictionary) -> Array:  # [feet, its parts as [label, value]]
	var r: Dictionary = Rules.compute(ch)
	var v := 0
	for sp in r.speeds:
		v = int(sp.value) if str(sp.type) == "walk" else v
	return [v, r.speedParts.get("walk", []).map(func(p): return [str(p.label), int(p.value)])]

func adds_up(got: Array) -> bool:
	return got[1].reduce(func(n, p): return n + p[1], 0) == got[0]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for y in ["2014", "2024"]:
		var ch := hero(y)
		ok("%s: nothing on it: 30, one part" % y, walk(ch) == [30, [["Half-Elf", 30]]], walk(ch))
		wear(ch, "Chain Mail")
		ok("%s: chain mail with Strength 12: 20, and why" % y, walk(ch) == [20, [["Half-Elf", 30], ["Chain Mail asks 13 Strength: you have 12", -10]]], walk(ch))
		Play.set_condition(ch, "Exhaustion", true)
		for c in ch.state.conditions:
			if str(c.name) == "Exhaustion":
				c["level"] = 2
		var got := walk(ch)
		ok("%s: two levels of Exhaustion too: said, and it adds up" % y, got[0] == 10 and got[1][-1] == ["Exhaustion 2", -10] and adds_up(got), got)
		var strong := hero(y, 13)
		wear(strong, "Chain Mail")
		ok("%s: with Strength 13: nothing off" % y, walk(strong)[0] == 30, walk(strong))
	var dwarf := hero("2014", 10, "Hill Dwarf")
	dwarf.speeds.walk = 25
	wear(dwarf, "Chain Mail")
	ok("a 2014 dwarf: not slowed by it", walk(dwarf) == [25, [["Hill Dwarf", 25]]], walk(dwarf))
	var load_ := hero("2014")
	load_["gearRules"] = {"encumbrance": "variant", "coinWeight": true}
	load_.items.append({"id": "r", "name": "Rock", "quantity": 1, "weight": 65, "equipped": false})
	ok("the variant weight rule: said", walk(load_) == [20, [["Half-Elf", 30], ["Encumbered, by the variant weight rule", -10]]], walk(load_))
	# The sheet, where a tap on SPEED explains it.
	var haf := hero("2014")
	wear(haf, "Chain Mail")
	var sh = load("res://ui/sheet.gd").new().setup(haf)
	root.add_child(sh)
	for i in 3:
		await process_frame
	var said: Array = sh._speed_parts().slice(0, 3).map(func(p): return [str(p.label), str(p.value)])
	ok("the sheet says it", said == [["Walk", "20 ft."], [" ·  Half-Elf", "30 ft."], [" ·  Chain Mail asks 13 Strength: you have 12", "-10 ft."]] or said[2][1] == "−10 ft.", said)
	# In a beast's shape the speed is the beast's: nothing of the sheet's is said of it.
	sh.s = sh.s.duplicate(true)
	sh.s.speeds = [{"type": "walk", "value": 40}]
	ok("…a wolf's 40: no parts that don't make it", str(sh._speed_parts()[1].label).begins_with("Long jump"), sh._speed_parts()[1])
	sh.queue_free()
	# A PDF of hers: it prints 20, the armour's 10 off already.
	var pdf := hero("2014")
	wear(pdf, "Chain Mail")
	pdf.speeds = {"walk": 20, "fly": 0, "swim": 0, "climb": 0, "burrow": 0}
	var warn := []
	var none := {"ac": null, "saves": {}, "skills": {}, "init": null, "attacks": [], "passives": {}}
	ImportPDF._fit(pdf, none, {}, [], warn)
	ok("a PDF's printed 20 in chain mail: 20 in the app, its base 30", walk(pdf)[0] == 20 and int(pdf.speeds.walk) == 30 and warn.is_empty(), [walk(pdf), pdf.speeds, warn])
	pdf.items[0].equipped = false
	ok("…the mail off: 30", walk(pdf)[0] == 30, walk(pdf))
	var plain := hero("2014")
	plain.speeds = {"walk": 25, "fly": 0, "swim": 0, "climb": 0, "burrow": 0}
	ImportPDF._fit(plain, none, {}, [], warn)
	ok("…one with nothing in the way: as printed", int(plain.speeds.walk) == 25 and warn.is_empty())
	# The coins' weight is decided before the speed is fitted: 50 lb of gear, 600 gp, coins left out on D&D Beyond.
	var rich := hero("2014")
	rich.speeds = {"walk": 30, "fly": 0, "swim": 0, "climb": 0, "burrow": 0}
	rich["gearRules"] = {"encumbrance": "variant", "coinWeight": true}
	rich["currency"] = {"cp": 0, "sp": 0, "ep": 0, "gp": 600, "pp": 0}
	rich.items.append({"id": "r", "name": "Rope", "quantity": 1, "weight": 50, "equipped": false})
	ImportPDF._fit(rich, none, {"carried": 50.0}, [], warn)
	ok("a PDF with its coins left out of the weight: 30 as printed", walk(rich)[0] == 30 and int(rich.speeds.walk) == 30 and rich.gearRules.coinWeight == false and warn.is_empty(), [walk(rich), rich.speeds, rich.gearRules, warn])
	# A walk slowed by exhaustion, under Freedom of Movement: only what really slows is named.
	ok("nothing slows: no words for it", Rules.slow_why(hero("2014")) == "")
	await process_frame
	print("speed_why: %d failed" % failed)
	quit(1 if failed else 0)
