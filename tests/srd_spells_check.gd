# The free rules' spells (core/srd_spells.gd, data/srd_spells.json) filling a PDF import's spells:
# the file's two editions; names the SRD shortens ("Someone's Hideous Laughter"); a spell it hasn't
# got; and the sample PDFs read in the app (core/pdf_text.gd) and filled, checked against D&D
# Beyond's own data for the same character (Tamsin: a JSON and a PDF). A D&D Beyond import is
# left as it is, and filling twice changes nothing.
#   godot --headless --path app -s res://tests/srd_spells_check.gd -- ../samples
extends SceneTree

const SrdSpells := preload("res://core/srd_spells.gd")
const PdfText := preload("res://core/pdf_text.gd")
const ImportPDF := preload("res://core/import_pdf.gd")
const ImportDDB := preload("res://core/import_ddb.gd")

var fails := 0

func eq(what: String, cond: bool, got = "") -> void:
	if cond:
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, "  ", got)

func _pdf(path: String) -> Dictionary:
	var res := PdfText.read(FileAccess.get_file_as_bytes(path))
	var idm := RegEx.create_from_string("_(\\d{5,})\\.pdf$").search(path.get_file())
	return ImportPDF.convert(res.pages, {"id": idm.get_string(1) if idm != null else "", "file": path.get_file()}).get("character", {})

func _sp(ch: Dictionary, name: String) -> Dictionary:
	for s in ch.get("spells", []):
		if str(s.get("name", "")) == name:
			return s
	return {}

# A sample PDF in the folder by its D&D Beyond number (the file is "<D&D Beyond name>_<number>.pdf";
# the name isn't written here).
func _sample(dir: String, id: String) -> String:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with("_%s.pdf" % id):
			return dir.path_join(f)
	return dir.path_join("missing_%s.pdf" % id)

func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "../samples"
	var d := SrdSpells.data()
	eq("the 2014 rules' spells (SRD 5.1)", d.get("2014", {}).size() == 319, d.get("2014", {}).size())
	eq("the 2024 rules' spells (SRD 5.2)", d.get("2024", {}).size() == 339, d.get("2024", {}).size())
	eq("credits the SRD", str(d.get("_source", "")).contains("CC-BY-4.0"))
	var fb := SrdSpells.find("Fireball", "2014")
	eq("Fireball: 8d6 fire, +1d6 a slot, DEX save, 20 ft sphere at 150 ft",
		fb.damage.dice == "8d6" and fb.damage.type == "fire" and fb.damage.scaling == "slot-level" and fb.damage.steps[0].dice == "1d6"
		and fb.save == "dex" and fb.range.aoeType == "Sphere" and int(fb.range.aoeValue) == 20 and int(fb.range.feet) == 150, fb)
	var st: Dictionary = SrdSpells.find("Fire Bolt", "2014").damage.steps[0]
	eq("Fire Bolt grows with the character: 2d10 at 5", int(st.level) == 5 and str(st.dice) == "2d10", st)
	eq("Cure Wounds heals: 1d8 (2014), 2d8 (2024)", SrdSpells.find("Cure Wounds", "2014").healing == "1d8" and SrdSpells.find("Cure Wounds", "2024").healing == "2d8"
		and SrdSpells.find("Cure Wounds", "2024").damage == null)
	eq("Morwen's Hideous Laughter is the SRD's Hideous Laughter", SrdSpells.find("Morwen’s Hideous Laughter", "2014").get("name", "") == "Hideous Laughter")
	eq("Morwen's Hand is Arcane Hand", SrdSpells.find("Morwen's Hand", "2014").get("name", "") == "Arcane Hand")
	eq("a spell the free rules haven't got: nothing", SrdSpells.find("Toll the Dead", "2014").is_empty())
	# A PDF import: every spell gets its text (or says it isn't in the free rules).
	var ddb: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("ddb-100000001.json"))))))
	var kp := _sample(dir, "100000001")
	if not FileAccess.file_exists(kp):
		print("skipped the PDFs: none in ", dir)
	else:
		var k := _pdf(kp)
		eq("Tamsin's PDF: every spell has text now", k.spells.all(func(s): return not SrdSpells.needs(s)), k.spells.filter(func(s): return SrdSpells.needs(s)).map(func(s): return s.name))
		for nm in ["Cure Wounds", "Hellish Rebuke", "Guiding Bolt", "Flaming Sphere", "Sacred Flame", "Eldritch Blast"]:
			var a := _sp(k, nm)
			var b := _sp(ddb, nm)
			if a.is_empty() or b.is_empty():
				eq(nm + " on both", false, [a.is_empty(), b.is_empty()])
				continue
			var da = a.get("damage")
			var db = b.get("damage")
			var same_dmg: bool = (da == null) == (db == null) and (da == null or (str(da.dice) == str(db.dice) and str(da.type).to_lower() == str(db.type).to_lower()))
			eq("%s: the same damage, healing, save and attack as D&D Beyond's" % nm,
				same_dmg and a.get("healing") == b.get("healing") and a.get("save") == b.get("save") and a.get("attack") == b.get("attack") and a.get("school") == b.get("school"),
				[[da, a.get("healing"), a.get("save"), a.get("attack"), a.get("school")], [db, b.get("healing"), b.get("save"), b.get("attack"), b.get("school")]])
		var hr := _sp(k, "Hellish Rebuke")
		eq("Hellish Rebuke adds 1d10 a slot, as D&D Beyond's", hr.get("damage") is Dictionary and hr.damage.scaling == "slot-level" and hr.damage.steps[0].dice == "1d10", hr.get("damage"))
		var eb := _sp(k, "Eldritch Blast")
		eq("Eldritch Blast's text from SRD 5.1", str(eb.get("description", "")).contains("beam of crackling energy") and eb.get("srd") == "5.1", eb.get("srd"))
		var tc := _sp(k, "Thunderclap")
		if not tc.is_empty():
			eq("Thunderclap isn't in the free rules: it says so", str(tc.description).contains("isn't in the free rules"), tc.description)
		eq("filling again changes nothing", SrdSpells.fill(k) == 0)
	var pp := _sample(dir, "100000003")
	if FileAccess.file_exists(pp):
		var p := _pdf(pp)
		var dm := _sp(p, "Detect Magic")
		eq("Pell (2024): Detect Magic from SRD 5.2, a ritual", dm.get("srd") == "5.2" and dm.get("ritual", false) and str(dm.get("description", "")).length() > 100, [dm.get("srd"), dm.get("ritual")])
		eq("Pell: every spell has text now", p.spells.all(func(s): return not SrdSpells.needs(s)))
	var dp := _sample(dir, "100000002")
	if FileAccess.file_exists(dp):
		var dn := _pdf(dp)
		eq("Harrok: every spell has text now", dn.get("spells", []).all(func(s): return not SrdSpells.needs(s)))
	# What the player types for a spell the free rules haven't got: kept in the character, and in
	# this device's file (CC_MY_SPELLS here), which fills the same spell on another character.
	if OS.get_environment("CC_MY_SPELLS") != "":
		DirAccess.remove_absolute(OS.get_environment("CC_MY_SPELLS"))
		var c1 := {"meta": {"rules": "2014"}, "spells": [{"name": "Thunderclap", "level": 0, "description": ""}]}
		SrdSpells.fill(c1)
		eq("Thunderclap: not in the free rules, marked so", c1.spells[0].get("srd") == "", c1.spells[0])
		var e := {"name": "Thunderclap", "dice": "1d6", "type": "thunder", "save": "con", "attack": null, "healing": "", "note": "Each creature within 5 ft."}
		SrdSpells.apply_mine(c1.spells[0], e)
		SrdSpells.save_mine(e)
		eq("typed in: 1d6 thunder, CON save, the note", c1.spells[0].damage.dice == "1d6" and c1.spells[0].damage.type == "thunder" and c1.spells[0].save == "con"
			and str(c1.spells[0].description).contains("Each creature within 5 ft.") and c1.spells[0].srd == "mine", c1.spells[0])
		var c2 := {"meta": {"rules": "2014"}, "spells": [{"name": "Thunderclap", "level": 0, "description": "", "damage": null}]}
		eq("another character's Thunderclap gets it from the device's file", SrdSpells.fill(c2) == 1 and c2.spells[0].get("damage") is Dictionary and c2.spells[0].damage.dice == "1d6", c2.spells[0])
		var c3 := {"meta": {"rules": "2014"}, "spells": [{"name": "Thunderclap", "level": 0, "description": "<p>%s</p>" % SrdSpells.NOT_FREE, "srd": ""}]}
		eq("one marked before the file had it gets it too", SrdSpells.fill(c3) == 1 and c3.spells[0].srd == "mine", c3.spells[0])
		DirAccess.remove_absolute(OS.get_environment("CC_MY_SPELLS"))
	# Damage you pick the type of, and spells that add to your weapon hits.
	eq("Chromatic Orb (2024): six types to pick from", (SrdSpells.find("Chromatic Orb", "2024").damage.get("choose", []) as Array).size() == 6)
	var hm := {"meta": {"rules": "2014"}, "spells": [{"name": "Hunter's Mark", "level": 1, "description": "<p>D&D Beyond's text.</p>"}]}
	eq("Hunter's Mark from D&D Beyond (no rider of its own): +1d6 from the free rules", SrdSpells.rider_of(hm, "Hunter's Mark").get("dice") == "1d6")
	eq("Hex (2024): +1d6 necrotic", SrdSpells.rider_of({"meta": {"rules": "2024"}, "spells": []}, "Hex").get("type") == "necrotic")
	eq("not concentrating: no rider", SrdSpells.rider_of(hm, "").is_empty())
	eq("Divine Favor rolls nothing when cast (its 1d4 is the rider)", SrdSpells.find("Divine Favor", "2014").damage == null and SrdSpells.find("Divine Favor", "2014").rider.dice == "1d4")
	eq("Spiritual Weapon (2014): 2d8 at slot 4, 3d8 at 6", SrdSpells.find("Spiritual Weapon", "2014").damage.slots["4"] == "2d8" and SrdSpells.find("Spiritual Weapon", "2014").damage.slots["6"] == "3d8")
	# D&D Beyond's own import: its text is its own, nothing filled.
	var before := JSON.stringify(ddb)
	eq("a D&D Beyond import isn't touched", SrdSpells.fill(ddb) == 0 and JSON.stringify(ddb) == before)
	print("%d failed" % fails)
	quit(1 if fails else 0)
