# A character with no name (the user's report, 2026-12-20: the laptop's character list said "Cannot
# convert argument 1 from Nil to String" at ui/roster.gd:169, and that card wasn't drawn). The file is
# the one a check run left in the app's folder on 2026-12-09 (ddb-ddb-100000001: every field empty, a
# class with no name). Its card says "Unnamed character" with no "<null> 4", and its sheet opens.
# godot --headless --path . -s res://tests/nameless_check.gd   (tests/all.sh gives it a HOME of its own)
extends SceneTree

const Storage := preload("res://core/storage.gd")
const Update := preload("res://core/update.gd")

# The file as it was on the laptop (its picture link left out), every field D&D Beyond would fill empty.
const BAD := '{"abilities":{"cha":{"base":10,"bonus":0,"override":null},"con":{"base":10,"bonus":0,"override":null},"dex":{"base":10,"bonus":0,"override":null},"int":{"base":10,"bonus":0,"override":null},"str":{"base":10,"bonus":0,"override":null},"wis":{"base":10,"bonus":0,"override":null}},"classes":[{"hitDiceUsed":0,"hitDie":null,"level":4,"name":null,"spellcasting":null,"starting":false,"subclass":null}],"currency":{"cp":0,"ep":0,"gp":0,"pp":0,"sp":0},"ddbBase":{"currency":{"cp":0,"ep":0,"gp":0,"pp":0,"sp":0},"items":{}},"display":{"theme":"obsidian"},"features":[],"format":"dndv-character","gearRules":{"coinWeight":true,"encumbrance":"standard"},"hp":{"base":0,"bonus":0,"override":null},"id":"ddb-ddb-100000001","identity":{"age":null,"alignment":null,"background":"Background","eyes":null,"faith":null,"gender":null,"hair":null,"height":null,"name":null,"player":null,"size":null,"skin":null,"species":null,"weight":null,"xp":0},"items":[],"maps":[],"meta":{"importedAt":"2026-12-10T02:14:13Z","rules":"2014","source":"dndbeyond","sourceId":0,"warnings":[]},"modifiers":[],"resources":[],"speeds":{"burrow":0,"climb":0,"fly":0,"swim":0,"walk":0},"spellSlots":{"pact":null,"standard":[]},"spells":[],"state":{"conditions":[],"damage":0,"deathSaves":{"fail":0,"success":0},"effects":[],"inspiration":false,"tempHp":0},"text":{"allies":null,"appearance":null,"backstory":null,"bonds":null,"enemies":null,"flaws":null,"ideals":null,"organizations":null,"otherHoldings":null,"otherNotes":null,"personalPossessions":null,"personalityTraits":null},"version":1}'

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _texts(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return str(l.text))

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_environment("HOME").begins_with("/tmp"):
		print("FAIL the check's HOME isn't under /tmp: it would write into the app's own folder")
		quit(1)
		return
	# No look for a newer version on GitHub while the list is up.
	var uc := ConfigFile.new()
	uc.load(Update.CFG)
	uc.set_value("u", "checked", Time.get_unix_time_from_system())
	uc.save(Update.CFG)
	var st = Storage.new()
	var f := FileAccess.open(st.path_for("ddb-ddb-100000001"), FileAccess.WRITE)
	f.store_string(BAD)
	f.close()

	var rows: Array = st.list()
	ok("the list's row: Unnamed character, no class with no name", rows.size() == 1 and str(rows[0].name) == "Unnamed character" and str(rows[0].summary) == "", rows)
	var ro = load("res://ui/roster.gd").new().setup(st)
	root.add_child(ro)
	await _frames()
	var tx := _texts(ro)
	ok("its card is drawn, with the name", tx.has("Unnamed character"), tx)
	ok("…and no <null> on it", not tx.any(func(s): return s.contains("<null>")), tx)
	ro.queue_free()
	await _frames()

	var sh = load("res://ui/sheet.gd").new().setup(st.get_character("ddb-ddb-100000001"))
	root.add_child(sh)
	await _frames()
	ok("the sheet opens, with the name", _texts(sh).has("Unnamed character"), _texts(sh).slice(0, 12))
	ok("…its header line: no <null>, no empty part (2014  ›)", _texts(sh).has("2014  ›") and not _texts(sh).any(func(x): return x.contains("<null>")), _texts(sh).filter(func(x): return x.contains("2014")))
	sh.queue_free()
	await _frames()
	print("nameless_check: %s" % ("all passed" if failed == 0 else "%d failed" % failed))
	quit(1 if failed else 0)
