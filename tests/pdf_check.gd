# The D&D Beyond PDF import (core/import_pdf.gd) on the user's own two PDFs in ../samples:
# - every number each PDF prints is the number the app works out from the converted character;
# - Tamsin's PDF against his D&D Beyond JSON (the link import) for the same character: the same
#   numbers, proficiencies, languages, senses, gear, spells and uses;
# - the barbarian's: subclass, Rage's uses, Unarmored Defense, no warnings.
#   godot --headless --path app -s res://tests/pdf_check.gd -- ../samples
# Needs pdftotext; without it (or the PDFs) it says so and passes.
extends SceneTree

const ImportPDF := preload("res://core/import_pdf.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Rules := preload("res://core/engine.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func _pdf(path: String) -> Dictionary:
	var out := []
	if OS.execute("pdftotext", ["-bbox", path, "-"], out, true) != 0 or out.is_empty():
		return {}
	return ImportPDF.convert(ImportPDF.pages_from_bbox("".join(out)), {"id": "1", "file": path.get_file()})

# A sample PDF in the folder by its D&D Beyond number (the file is "<D&D Beyond name>_<number>.pdf";
# the name isn't written here).
func _sample(dir: String, id: String) -> String:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with("_%s.pdf" % id):
			return dir.path_join(f)
	return dir.path_join("missing_%s.pdf" % id)

func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "../samples"
	var kh := _pdf(_sample(dir, "100000001"))
	var ba := _pdf(_sample(dir, "100000002"))
	if kh.is_empty() or ba.is_empty():
		print("skipped: no pdftotext or no sample PDFs in ", dir, "\n0 failed")
		quit(0)
		return
	for r in [kh, ba]:
		eq("read " + str(r.character.identity.name), r.error, "")
		for row in ImportPDF.compare(r.character, r.sheet):
			eq("%s: %s" % [r.character.identity.name, row[0]], row[2], row[1])
		eq("%s: no warnings" % r.character.identity.name, r.character.meta.warnings, [])

	# Pell, a 2024 wizard (D&D Beyond's free premade, the user's PDF, 2026-12-08): every number
	# the PDF prints (Unarmed Strike: 1 + STR -1 = 0), and "Detect Magic [R]" a ritual by that name.
	var pr := _pdf(_sample(dir, "100000003"))
	if pr.is_empty():
		print("skipped: no Pell PDF in ", dir)
	else:
		eq("Pell: rules", pr.character.meta.rules, "2024")
		for row in ImportPDF.compare(pr.character, pr.sheet):
			eq("Pell: " + row[0], row[2], row[1])
		var dm: Array = pr.character.spells.filter(func(x): return str(x.name).begins_with("Detect Magic"))
		eq("Pell: Detect Magic, a ritual", [dm[0].name, dm[0].ritual] if dm.size() else [], ["Detect Magic", true])

	# Tamsin: the PDF's character against the JSON's.
	var js = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("ddb-100000001.json")))
	var a: Dictionary = Rules.compute(kh.character)
	var b: Dictionary = Rules.compute(ImportDDB.convert(js))
	eq("subclass", kh.character.classes[0].subclass, "The Celestial")
	eq("pact slots", kh.character.spellSlots.pact.max, 2)
	for k in ["level", "profBonus"]:
		eq(k, a[k], b[k])
	eq("AC", a.armorClass.total, b.armorClass.total)
	eq("HP", a.hitPoints.max, b.hitPoints.max)
	eq("initiative", a.initiative.total, b.initiative.total)
	for ab in Rules.ABILS:
		eq(ab + " save", a.saves[ab].total, b.saves[ab].total)
		eq(ab + " save proficiency", a.saves[ab].prof, b.saves[ab].prof)
	for i in a.skills.size():
		eq(a.skills[i].name + " proficiency", a.skills[i].prof, b.skills[i].prof)
	for k in ["armor", "weapons", "tools", "languages"]:
		var x: Array = a.proficiencies[k].duplicate()
		var y: Array = b.proficiencies[k].duplicate()
		if k == "weapons":
			y.erase("Shortbow")  # the PDF leaves out a weapon "Simple Weapons" already covers
		x.sort()
		y.sort()
		eq("proficiencies: " + k, x, y)
	eq("senses", a.senses.map(func(s): return s.name + str(s.value)), b.senses.map(func(s): return s.name + str(s.value)))
	eq("casting", [a.casting[0].dc, a.casting[0].attack], [b.casting[0].dc, b.casting[0].attack])
	var names := func(arr: Array) -> Array:
		var n: Array = arr.map(func(x): return str(x.name))
		n.sort()
		return n
	eq("spells", names.call(kh.character.spells), names.call(ImportDDB.convert(js).spells))
	var eb := {}
	for at in a.attacks:
		if at.name == "Eldritch Blast":
			eb = at
	eq("Eldritch Blast from the attacks table", [eb.get("toHit"), eb.get("damage")], [5, "1d10+3 Force"])
	eq("uses", kh.character.resources.map(func(r): return "%s %d %s" % [r.name, r.max, r.reset]), ["Healing Light 5 long"])
	var worn: Array = kh.character.items.filter(func(i): return i.equipped).map(func(i): return str(i.name))
	eq("worn: armour found from the AC", "Studded Leather, +1" in worn, true)
	eq("details: ideals", str(kh.character.text.ideals).begins_with("Knowledge."), true)

	# The barbarian.
	var bc: Dictionary = ba.character
	eq("barbarian subclass", bc.classes[0].subclass, "Path of Wild Magic")
	eq("Rage uses", bc.resources.filter(func(r): return r.name == "Rage").map(func(r): return "%d %s %s" % [r.max, r.reset, r.activation]), ["3 long bonus action"])
	eq("Unarmored Defense (CON)", bc.modifiers.filter(func(m): return m.subType == "unarmored-armor-class").map(func(m): return m.ability), ["con"])
	eq("hit die", bc.classes[0].hitDie, 12)
	print("%d failed" % fails)
	quit(1 if fails else 0)
