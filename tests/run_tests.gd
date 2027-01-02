# Checks the importer + engine against D&D Beyond's own PDF numbers (port of tests/check-viewer.js).
# Run: godot --headless --path app -s res://tests/run_tests.gd
extends SceneTree

const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const SRDItems := preload("res://core/srd_items.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const Web := preload("res://core/web.gd")
const AgentTools := preload("res://core/agent_tools.gd")
const AgentPrefs := preload("res://core/agent_prefs.gd")
const Fight := preload("res://core/fight.gd")
const TokenCopy := preload("res://core/token_copy.gd")
const MonsterNames := preload("res://core/monster_names.gd")
const NameTags := preload("res://ui/name_tags.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const TurnUI := preload("res://ui/turn_ui.gd")
const SHORT := {"str": "STR", "dex": "DEX", "con": "CON", "int": "INT", "wis": "WIS", "cha": "CHA"}

var pass_n := 0
var fail_n := 0

func eq(label: String, got, want) -> void:
	var g := U.ns(got) if (got is float or got is int) else str(got)
	var w := U.ns(want) if (want is float or want is int) else str(want)
	if g == w:
		pass_n += 1
	else:
		fail_n += 1
		print("FAIL %s: got %s, want %s" % [label, g, w])

func load_json(path: String):
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func find_by(arr: Array, key: String, val):
	for x in arr:
		if x.get(key) == val:
			return x
	return null

func _initialize() -> void:
	var root := ProjectSettings.globalize_path("res://").path_join("..")
	var key: Dictionary = load_json(root.path_join("tests/answer-key-100000001.json"))
	var raw = load_json(root.path_join("samples/ddb-100000001.json"))
	eq("detected as D&D Beyond", ImportDDB.is_ddb(raw), true)
	var ch := ImportDDB.convert(raw)
	# Round trip through JSON text, as the app stores it.
	ch = JSON.parse_string(JSON.stringify(ch))
	var s := Rules.compute(ch)

	for a in key.abilities:
		eq(a + " score", s.abilities[a].score, key.abilities[a].score)
		eq(a + " mod", U.signed(s.abilities[a].mod), key.abilities[a].mod)
	for a in key.saves:
		eq(a + " save", U.signed(s.saves[a].total), key.saves[a])
	for k in key.skills:
		eq("skill " + k, U.signed(find_by(s.skills, "id", k).total), key.skills[k])
	for k in key.passives:
		eq("passive " + k, find_by(s.passives, "id", k).total, key.passives[k])
	eq("AC", s.armorClass.total, key.ac)
	eq("initiative", U.signed(s.initiative.total), key.initiative)
	eq("prof bonus", U.signed(s.profBonus), key.profBonus)
	eq("max HP", s.hitPoints.max, key.maxHp)
	eq("current HP", s.hitPoints.current, key.currentHp)
	eq("walk speed", find_by(s.speeds, "type", "walk").value, key.speed)
	var dv = find_by(s.senses, "name", "Darkvision")
	eq("darkvision", dv.value if dv != null else null, key.darkvision)
	eq("weight carried", s.weight.carried, key.weightCarried)
	eq("capacity", s.weight.capacity, key.capacity)
	eq("rules", ch.meta.rules, key.rules)
	for want in key.attacks:
		var got = find_by(s.attacks, "name", want.name)
		if got == null:
			fail_n += 1
			print("FAIL missing attack " + want.name)
			continue
		eq(want.name + " to hit", U.signed(got.toHit), want.toHit)
		eq(want.name + " damage", str(got.damage).strip_edges(), want.damage)
	eq("attack count", s.attacks.size(), key.attacks.size())
	for want in key.spells:
		var got = find_by(s.spells, "name", want.name)
		if got == null:
			fail_n += 1
			print("FAIL missing spell " + want.name)
			continue
		if want.has("range"):
			eq(want.name + " range", got.computed.rangeText, want.range)
		if want.has("toHit"):
			eq(want.name + " to hit", U.signed(got.computed.toHit), want.toHit)
		if want.has("save"):
			eq(want.name + " save", "%s %d" % [SHORT[got.save], got.computed.dc], want.save)
		if want.has("source"):
			eq(want.name + " source", got.source, want.source)
	eq("spell count", s.spells.size(), key.spells.size())
	var pact: Dictionary = ch.spellSlots.pact
	eq("pact slots", "%d/%d/%d" % [pact.level, pact.max, pact.used], "%d/%d/%d" % [key.pactSlots.level, key.pactSlots.max, key.pactSlots.used])
	eq("spell DC", s.casting[0].dc, key.spellDc)
	eq("spell attack", U.signed(s.casting[0].attack), key.spellAttack)

	# Prepared spells: a class that prepares (spellPrepareType) marks its whole list "known",
	# so only D&D Beyond's prepared flag counts; cantrips stay ready.
	var prep_raw = JSON.parse_string(JSON.stringify(raw))
	var prep_d: Dictionary = prep_raw.get("data", prep_raw)
	prep_d.classes[0].definition["spellPrepareType"] = 1
	prep_d.classSpells[0].spells[1]["prepared"] = true
	var prep_names := []
	for sp in ImportDDB.convert(prep_raw).spells:
		if sp.prepared and sp.source == "Warlock":
			prep_names.append("%s %d" % [sp.name, sp.level])
	eq("prepared when the class prepares", ", ".join(prep_names.filter(func(x): return not x.ends_with(" 0"))), "Cure Wounds 1")
	eq("known = ready for a class that knows", s.spells.filter(func(x): return x.source == "Warlock" and not x.prepared).size(), 0)

	# The URL → character id parser for "fetch by link"
	var Fetch = load("res://core/ddb_fetch.gd")
	if Fetch != null:
		eq("id from builder URL", Fetch.parse_id("https://www.dndbeyond.com/characters/100000001/builder/whats-next"), "100000001")
		eq("id from sheet URL", Fetch.parse_id("dndbeyond.com/characters/100000001"), "100000001")
		eq("id from share URL", Fetch.parse_id("https://www.dndbeyond.com/profile/someone/characters/100000001"), "100000001")
		eq("id alone", Fetch.parse_id(" 100000001 "), "100000001")
		eq("API URL", Fetch.parse_id("https://character-service.dndbeyond.com/character/v5/character/100000001"), "100000001")
		eq("not a character", Fetch.parse_id("https://www.dndbeyond.com/spells/2618"), "")

	# Storage: save, list, re-import keeps the theme, atomic write leaves no temp file
	var Storage = load("res://core/storage.gd")
	var tmpdir := OS.get_cache_dir().path_join("dndv-test-%d" % Time.get_ticks_usec())
	var st = Storage.new(tmpdir)
	eq("save", st.save(ch.duplicate(true)), OK)
	var listed: Array = st.list()
	eq("list count", listed.size(), 1)
	eq("list name", listed[0].name if listed.size() else "", str(ch.identity.name))  # the sample's own
	var saved: Dictionary = st.get_character(ch.id)
	saved.display.theme = "hearthstone"
	st.save(saved)
	var reimport: Dictionary = ImportDDB.convert(raw)
	st.save(reimport)
	eq("re-import keeps theme", st.get_character(ch.id).display.theme, "hearthstone")
	eq("no temp file left", FileAccess.file_exists(st.path_for(ch.id) + ".tmp"), false)
	eq("backup kept", FileAccess.file_exists(st.path_for(ch.id) + ".bak"), true)
	# An empty feat spell from D&D Beyond (Snag's sheet, 2026-12-07): dropped on load and on import.
	var nameless: Dictionary = st.get_character(ch.id)
	var n_spells: int = nameless.spells.size()
	nameless.spells.append({"name": null, "level": 0, "source": "Feat", "prepared": true})
	st.save(nameless)
	eq("a nameless spell is dropped on load", st.get_character(ch.id).spells.size(), n_spells)
	var raw2: Dictionary = raw.duplicate(true)
	raw2.data.spells["feat"] = U.ag(raw2.data.spells, "feat") + [{"definition": null, "componentId": 1}]
	eq("and on import", ImportDDB.convert(raw2).spells.size(), n_spells)
	st.remove(ch.id)
	eq("removed from the list", st.list().size(), 0)
	eq("backup kept after remove", FileAccess.file_exists(st.path_for(ch.id) + ".bak"), true)
	for f in DirAccess.get_files_at(tmpdir):
		DirAccess.remove_absolute(tmpdir.path_join(f))
	DirAccess.remove_absolute(tmpdir)

	# Play: hit points, uses, rests
	var Play = load("res://core/play.gd")
	var pc: Dictionary = ch.duplicate(true)
	eq("hit dice text", Play.hit_dice_text(pc), "4 of 4 d8")
	var tr: Array = Play.trackers(pc)
	eq("trackers", ", ".join(tr.map(func(t): return "%s %d/%d" % [t.name, t.max - t.used, t.max])),
		"Pact slots · lv 2 0/2, Healing Light 4/5, Misty Step 1/1")
	Play.set_temp(pc, 5)
	Play.damage(pc, 7)
	var hp: Dictionary = Rules.compute(pc).hitPoints
	eq("damage soaks temp first", "%d/%d temp %d" % [hp.current, hp.max, hp.temp], "16/31 temp 0")
	Play.damage(pc, 100)
	eq("HP stops at 0", Rules.compute(pc).hitPoints.current, 0)
	Play.heal(pc, 10)
	eq("heal", Rules.compute(pc).hitPoints.current, 10)
	# Death saves (5e): down, a hit while down, a crit, stable, a 20, killed outright.
	var dc: Dictionary = ch.duplicate(true)
	var dmax := int(Rules.compute(dc).hitPoints.max)
	Play.heal(dc, 999)
	Play.set_death_saves(dc, 2, 2)  # stale counts from before: going down starts again
	Play.damage(dc, dmax - 1)
	eq("death: up at 1 HP", Play.death_state(dc), "")
	Play.damage(dc, 1)
	eq("death: down, saves start again", "%s %s" % [Play.death_state(dc), Play.death_saves(dc)], "down { \"success\": 0, \"fail\": 0 }")
	eq("death: 10 is a success", Play.death_save(dc, 10).said, "a success")
	eq("death: 9 is a fail", Play.death_save(dc, 9).said, "a fail")
	Play.damage(dc, 3)
	eq("death: a hit while down is a fail", Play.death_saves(dc).fail, 2)
	var r1: Dictionary = Play.death_save(dc, 1)
	eq("death: a 1 is two fails: dead", "%s %s" % [r1.said, r1.state], "two fails: dead dead")
	Play.heal(dc, 4)
	eq("death: healing clears the saves", "%s %s" % [Play.death_state(dc), Play.death_saves(dc)], " { \"success\": 0, \"fail\": 0 }")
	Play.damage(dc, 4)
	Play.death_save(dc, 12)
	Play.death_save(dc, 3)
	Play.death_save(dc, 15)
	var r3: Dictionary = Play.death_save(dc, 18)
	eq("death: third success: stable, fails cleared", "%s %d/%d" % [r3.state, r3.success, r3.fail], "stable 3/0")
	Play.damage(dc, 2, true)
	eq("death: a crit while stable starts again with two fails", "%s %s" % [Play.death_state(dc), Play.death_saves(dc)], "down { \"success\": 0, \"fail\": 2 }")
	var r20: Dictionary = Play.death_save(dc, 20)
	eq("death: a 20 is up with 1 HP", "%s %d %s" % [r20.said, Rules.compute(dc).hitPoints.current, Play.death_state(dc)], "up with 1 HP 1 ")
	Play.damage(dc, 1 + dmax)
	eq("death: killed outright (max HP left over)", Play.death_state(dc), "dead")
	Play.set_used(pc, "res:0", 99)
	eq("used clamps to max", pc.resources[0].used, 5)
	Play.set_used(pc, "spell:%d" % pc.spells.find(pc.spells.filter(func(x): return x.get("uses") != null)[0]), 1)
	pc.classes[0].hitDiceUsed = 3
	Play.short_rest(pc)
	eq("short rest: pact back", pc.spellSlots.pact.used, 0)
	eq("short rest: long-rest use stays", pc.resources[0].used, 5)
	Play.long_rest(pc)
	var after: Dictionary = Rules.compute(pc)
	eq("long rest: full HP", after.hitPoints.current, 31)
	eq("long rest: uses back", pc.resources[0].used, 0)
	eq("long rest: half hit dice back", Play.hit_dice_text(pc), "3 of 4 d8")

	# Casting: a slot spell spends the lowest slot left, or the one asked for
	var cc: Dictionary = ch.duplicate(true)
	cc.spellSlots["standard"] = [{"level": 1, "max": 2, "used": 0}, {"level": 2, "max": 1, "used": 0}]
	cc.spellSlots.pact = null
	var cw: int = cc.spells.find(cc.spells.filter(func(x): return x.level == 1 and x.get("uses") == null)[0])
	var cu: int = cc.spells.find(cc.spells.filter(func(x): return x.get("uses") != null)[0])
	eq("cast options", ", ".join(Play.cast_options(cc, cw).map(func(o): return "%d:%d" % [o.level, o.left])), "1:2, 2:1")
	eq("cast at lowest", Play.cast(cc, cw), 1)
	eq("cast upcast", Play.cast(cc, cw, 2), 2)
	eq("cast again", Play.cast(cc, cw), 1)
	eq("cast with none left", Play.cast(cc, cw), -1)
	eq("cast a spell with uses", "%d %d" % [Play.cast(cc, cu), cc.spells[cu].uses.used], "%d 1" % int(cc.spells[cu].level))
	var pw: Dictionary = ch.duplicate(true)
	pw.spellSlots.pact.used = 0
	eq("pact slot casts at pact level", "%d %d" % [Play.cast(pw, cw), pw.spellSlots.pact.used], "2 1")

	# Refresh from D&D Beyond: the build comes from the download, the play state stays
	var Refresh = load("res://core/refresh.gd")
	var old_ch: Dictionary = ch.duplicate(true)
	old_ch["display"] = {"theme": "walnut"}
	Play.damage(old_ch, 9)
	old_ch.spellSlots.pact.used = 1
	old_ch.resources[0].used = 2
	old_ch.state["notes"] = {"mine": "Owes the guild 20 gp", "backstory": "My own version"}
	var fresh: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
	fresh.classes[0].level = 5
	fresh.items.append({"name": "Rope", "quantity": 1})
	var gone_spell: String = fresh.spells.pop_back().name
	var merged: Dictionary = Refresh.merge(old_ch, fresh)
	eq("refresh keeps damage taken", merged.state.damage, old_ch.state.damage)
	eq("refresh keeps slots, uses, theme", "%d %d %s" % [merged.spellSlots.pact.used, merged.resources[0].used, merged.display.theme], "1 2 walnut")
	eq("refresh keeps the player's notes", "%s | %s" % [merged.state.notes.mine, merged.state.notes.backstory], "Owes the guild 20 gp | My own version")
	var diff: Array = Refresh.changes(old_ch, merged)
	eq("refresh lists changes", " | ".join(diff.map(func(r): return "%s: %s" % r).filter(func(x): return not x.begins_with("Max HP"))), "Level: Warlock 4 → Warlock 5 | Removed spells: %s | New gear: Rope" % gone_spell)
	eq("no changes", Refresh.changes(old_ch, old_ch).size(), 0)
	var now := int(Time.get_unix_time_from_datetime_string("2026-12-05T01:00:00"))
	eq("ago", ", ".join(["2026-12-05T00:59:30Z", "2026-12-05T00:50:00Z", "2026-12-04T20:00:00Z", "2026-12-03T22:00:00Z", "2026-11-30T01:00:00Z"].map(func(x): return Refresh.ago(x, now))), "just now, 10 min ago, 5 h ago, yesterday, 5 days ago")

	# Portraits: the link is imported; pictures are recognised by their first bytes
	var Portraits = load("res://core/portraits.gd")
	eq("avatar link imported", str(ch.identity.get("avatarUrl", "")).begins_with("https://www.dndbeyond.com/avatars/"), true)
	eq("avatar sized url", Portraits.sized_url("https://x.test/a.jpeg?width=150&height=150"), "https://x.test/a.jpeg?width=300&height=300&fit=crop&quality=95")
	var pimg := Image.create(8, 8, false, Image.FORMAT_RGB8)
	pimg.fill(Color.ORANGE)
	eq("portrait png/jpg/junk", "%s %s %s" % [Portraits.image_from_bytes(pimg.save_png_to_buffer()) != null, Portraits.image_from_bytes(pimg.save_jpg_to_buffer()) != null, Portraits.image_from_bytes("<html>not a picture</html>".to_utf8_buffer()) != null], "true true false")

	var ptmp := OS.get_cache_dir().path_join("dndv-portrait-test-%d" % Time.get_ticks_usec())
	Portraits.dir = ptmp
	var big := Image.create(1200, 900, false, Image.FORMAT_RGB8)
	eq("big portrait scaled to 400", "%s %s" % [Portraits.save_bytes("x", big.save_png_to_buffer()), Portraits.texture("x").get_size()], "true (400.0, 300.0)")
	DirAccess.remove_absolute(Portraits.path_for("x"))
	DirAccess.remove_absolute(ptmp)
	Portraits.dir = "user://portraits"

	# Opening a file: ours, D&D Beyond's, or neither
	var Roster = load("res://ui/roster.gd")
	eq("open our file", Roster.read_character_file("res://samples/sample.dndv.json").character.get("id"), "ddb-100000001")
	eq("open a D&D Beyond file", Roster.read_character_file(root.path_join("samples/ddb-100000001.json")).character.get("id"), "ddb-100000001")
	var saved_back: Dictionary = JSON.parse_string(JSON.stringify(ch))
	eq("refresh id from a saved file", Roster.source_id(saved_back), "100000001")
	eq("refresh id is a valid link", Fetch.parse_id(Roster.source_id(saved_back)), "100000001")
	var smp: Dictionary = ch.duplicate(true)
	smp.meta["sample"] = true
	var smp_list: Control = Roster.new()
	var smp_card: Control = smp_list._card(smp, {"theme": "obsidian", "name": "Tamsin Vale"})
	eq("sample has no Refresh", smp_card.get_meta("inner").get_child(0).get_child_count(), 1)
	smp_card.free()
	smp_list.free()
	eq("open a non-character", Roster.read_character_file("res://project.godot").error != "", true)

	var Sheet = load("res://ui/sheet.gd")
	var fb := {"level": 3, "damage": {"dice": "8d6", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d6"}]}}
	eq("upcast dice", "%s, %s, %s" % [Sheet.dice_at(fb, "8d6", 3), Sheet.dice_at(fb, "8d6", 5), Sheet.dice_at({"level": 1, "damage": {"dice": "1d4 + 1", "scaling": "slot-level", "steps": []}}, "1d4+1", 3)], "8d6, 10d6, 1d4+1")
	eq("Magic Missile darts", "%s, %s, %d" % [Sheet.upcast_note({"name": "Magic Missile", "level": 1}, 1), Sheet.upcast_note({"name": "Magic Missile", "level": 1}, 3), Sheet.upcast_note({"name": "Fireball", "level": 3}, 4).length()], "3 darts, 5 darts, 0")
	eq("range without the area", "%s | %s | %s" % [Rules.range_text({"origin": "Ranged", "feet": 150, "aoeType": "Sphere", "aoeValue": 20}, false), Rules.area_text({"origin": "Ranged", "feet": 150, "aoeType": "Sphere", "aoeValue": 20}), Rules.range_text({"origin": "Self", "aoeType": "Cone", "aoeValue": 15})], "150 ft. | 20 ft. Sphere | Self (15 ft. Cone)")

	# Rituals and the prepared limit (a 2014 wizard 5 with Int 16: 5 + 3 = 8)
	var wz := {"meta": {"rules": "2014"}, "abilities": {"int": {"base": 16}}, "classes": [{"name": "Wizard", "level": 5, "spellcasting": {"ability": "int"}}], "spells": [
		{"name": "Find Familiar", "level": 1, "source": "Wizard", "ritual": true, "prepared": false},
		{"name": "Augury", "level": 2, "source": "Cleric", "ritual": true, "prepared": false},
		{"name": "Detect Magic", "level": 1, "source": "Cleric", "ritual": true, "prepared": true},
		{"name": "Light", "level": 0, "source": "Wizard", "ritual": false, "prepared": true}]}
	for k in 9:
		wz.spells.append({"name": "S%d" % k, "level": 1, "source": "Wizard", "prepared": k < 8})
	wz.spells.append({"name": "Always", "level": 1, "source": "Wizard", "prepared": true, "alwaysPrepared": true})
	var qc := {"spells": [{"name": "Magic Missile", "level": 1, "prepared": true}],
		"spellSlots": {"standard": [{"level": 1, "max": 2, "used": 0}, {"level": 2, "max": 1, "used": 0}]}}
	var qlv := []
	for k in 3:
		var ql: int = Play.quick_level(qc, 0)
		qlv.append(ql)
		if ql > 0:
			Play.cast(qc, 0, ql)
	eq("plain Cast never takes a higher slot by itself", "%s, level 2 left %d" % [str(qlv), 1 - int(qc.spellSlots.standard[1].used)], "[1, 1, -1], level 2 left 1")
	eq("ritual: wizard unprepared, cleric needs it prepared", "%s %s %s %s" % [Play.can_ritual(wz, 0), Play.can_ritual(wz, 1), Play.can_ritual(wz, 2), Play.can_ritual(wz, 3)], "true false true false")
	var lim: Array = Play.prepare_limits(wz, Rules.compute(wz))
	eq("prepared limit 2014 wizard", "%s %d of %d" % [lim[0].className, lim[0].count, lim[0].max], "Wizard 8 of 8")
	wz.meta.rules = "2024"
	eq("prepared limit 2024 wizard 5", Play.prepare_limits(wz, Rules.compute(wz))[0].max, 9)
	wz.meta.rules = "2014"
	wz.classes = [{"name": "Paladin", "level": 5, "spellcasting": {"ability": "cha"}}, {"name": "Warlock", "level": 2, "spellcasting": {"ability": "cha"}}]
	eq("prepared limit paladin, none for warlock", Play.prepare_limits(wz, Rules.compute(wz)).map(func(l): return "%s %d" % [l.className, l.max]), ["Paladin 2"])
	eq("refresh only from D&D Beyond, not the sample", "%s %s %s" % [Refresh.can_refresh({"meta": {"source": "dndbeyond", "sourceId": 5.0}}), Refresh.can_refresh({"meta": {"source": "dndbeyond", "sourceId": 5.0, "sample": true}}), Refresh.can_refresh({"meta": {"source": "file"}})], "true false false")

	# ---------- gear ----------
	var g := {"identity": {"size": "Medium"}, "abilities": {"str": {"base": 8}}, "currency": {"pp": 3, "gp": 10, "ep": 0, "sp": 45, "cp": 12},
		"gearRules": {"encumbrance": "variant", "coinWeight": false},
		"items": [{"id": "1", "name": "Bag of Holding", "weight": 15.0, "quantity": 1, "isContainer": true, "contentsWeight": 0.0, "containerId": null},
			{"id": "2", "name": "Fine clothes", "weight": 6.0, "quantity": 1, "containerId": "1"},
			{"id": "3", "name": "Rope", "weight": 10.0, "quantity": 3, "containerId": null},
			{"id": "4", "name": "Wand", "weight": 1.0, "quantity": 1, "containerId": null, "requiresAttunement": false,
				"charges": {"max": 7, "used": 6, "reset": "dawn", "resetText": "regains 1d6 + 1 expended charges daily at dawn"}},
			{"id": "5", "name": "A", "attuned": true}, {"id": "6", "name": "B", "attuned": true}, {"id": "7", "name": "C"}, {"id": "8", "name": "D"}]}
	var gw: Dictionary = Rules.carrying(g, 8)
	eq("weight: bag contents don't count", "%s of %s, %s" % [U.ns(gw.carried), U.ns(gw.capacity), gw.status], "46 of 120, encumbered")
	g.state = {"coinWeight": true}
	eq("weight: coins at 50 to a pound when switched on", Rules.carrying(g, 8).coins, 1.4)
	eq("attunement stops at three", "%s %s %d" % [Play.set_attuned(g, "7", true), Play.set_attuned(g, "8", true), Play.attuned_count(g)], "true false 3")
	eq("can't put a bag inside what's inside it", "%s %s" % [Play.move_item(g, "1", "2"), Play.move_item(g, "3", "1")], "false true")
	var rg: Array = Play.recharge_items(g, true)
	var wl: int = 7 - int(g.items[3].charges.used)
	var cloak: Dictionary = {}
	for e in SRDItems.all():
		if e.name == "Cloak of Protection":
			cloak = e
	var ac_before: int = Rules.compute(ch).armorClass.total
	var cid: String = Play.add_item(ch, cloak.merged({"equipped": true}))
	var ac_unattuned: int = Rules.compute(ch).armorClass.total
	Play.set_attuned(ch, cid, true)
	eq("an added Cloak of Protection: +1 AC once attuned", "%d %d" % [ac_unattuned - ac_before, Rules.compute(ch).armorClass.total - ac_before], "0 1")
	Play.remove_item(ch, cid)
	var pot: String = Play.add_item(ch, {"name": "Potion of Healing", "quantity": 2})
	Play.damage(ch, 10)
	var hp0: int = Rules.compute(ch).hitPoints.current
	var pr: Dictionary = Play.use_item(ch, pot, 1, true)
	var healed: int = Rules.compute(ch).hitPoints.current - hp0
	eq("drink a Potion of Healing: 2d4 + 2 healed, one fewer", "%s %s %d" % [healed >= 4 and healed <= 10, healed == int(pr.total), int(Play.item(ch, pot).quantity)], "true true 1")
	Play.remove_item(ch, pot)
	var wd: String = Play.add_item(ch, {"name": "Wand of Magic Missiles", "charges": 7})
	var wr: Dictionary = Play.use_item(ch, wd, 2)
	eq("wand: 2 charges, 4 darts of 1d4 + 1", "%s %s %d, message +%ds" % [str(wr.text).begins_with("4 darts"), int(wr.total) >= 8 and int(wr.total) <= 20, int(Play.item(ch, wd).charges.used), wr.extra], "true true 2, message +1s")
	Play.remove_item(ch, wd)
	# The free rules' magic items (data/srd_magic_items.json): found by any words, made from their weapon.
	var ls1: Array = SRDItems.search("+1 longsword", 4, "2014")
	eq("SRD magic: '+1 longsword' finds Longsword, +1 (a weapon, +1 magic)", "%s %s %s" % [ls1[0].name if ls1.size() else "-", ls1[0].weapon.damage if ls1.size() else "-",
		ls1[0].modifiers[0].subType if ls1.size() else "-"], "Longsword, +1 1d8 magic")
	var lid: String = Play.add_item(ch, SRDItems.find("Longsword, +1").merged({"equipped": true}))
	var plain_id: String = Play.add_item(ch, SRDItems.find("Longsword").merged({"equipped": true}))
	var atks: Array = Rules.compute(ch).attacks
	var a1: Dictionary = atks.filter(func(a): return a.name == "Longsword, +1")[0]
	var a0: Dictionary = atks.filter(func(a): return a.name == "Longsword")[0]
	# The same die as the plain one (1d10 when held in two hands: core/engine.gd), its bonus one more.
	var d0 := str(a0.damage).split(" ")[0]
	var die0 := d0.get_slice("+", 0).get_slice("-", 0)
	eq("an added Longsword, +1: +1 to hit and damage", "%d %s" % [int(a1.toHit) - int(a0.toHit), str(a1.damage).split(" ")[0]],
		"1 %s%s" % [die0, U.signed(int(d0.trim_prefix(die0)) + 1)])
	Play.remove_item(ch, lid)
	Play.remove_item(ch, plain_id)
	eq("SRD magic: each year's own weight (Bag of Holding 15 lb in 2014, 5 lb in 2024), a container", "%s %s %s" % [U.ns(SRDItems.find("Bag of Holding", "2014").weight),
		U.ns(SRDItems.find("Bag of Holding", "2024").weight), SRDItems.find("Bag of Holding").get("isContainer")], "15 5 true")
	var gem: Dictionary = SRDItems.find("Gem of Brightness")
	var gid: String = Play.add_item(ch, gem)
	Play.item(ch, gid).charges.used = 3
	Play.recharge_items(ch, true)
	eq("SRD magic: charges that never come back stay spent on a long rest (Gem of Brightness)", "%d %d" % [int(gem.charges), int(Play.item(ch, gid).charges.used)], "50 3")
	Play.remove_item(ch, gid)
	var hid: String = Play.add_item(ch, SRDItems.find("Amulet of Health", "2024").merged({"equipped": true}))
	Play.set_attuned(ch, hid, true)
	eq("SRD magic: Amulet of Health makes CON 19 once attuned", int(Rules.compute(ch).abilities.con.score), 19)
	Play.remove_item(ch, hid)
	eq("SRD: a sheet sees only its own year's (no Musket for 2014, no Drow Poison for 2024)", "%s %s %s %s" % [SRDItems.find("Musket", "2014").is_empty(),
		SRDItems.find("Musket", "2024").is_empty(), SRDItems.find("Drow Poison", "2024").is_empty(), SRDItems.find("Drow Poison", "2014").is_empty()], "true false true false")
	eq("SRD magic: 2014's Shield, +2 (+2 AC); a variant weapon's likeliest first; 2024 masteries", "%s %s %s %s" % [int(SRDItems.find("Shield, +2").modifiers[0].value),
		SRDItems.search("defender", 1)[0].name, SRDItems.mastery_of({"baseType": "Crossbow, Hand"}), SRDItems.find("Longsword", "2024").line.contains("mastery Sap")],
		"2 Defender (Longsword) Vex true")
	eq("SRD gear: each year's Explorer's Pack (59 lb, 55 lb), its contents in its text", "%s %s %s" % [U.ns(SRDItems.find("Explorer's Pack", "2014").weight),
		U.ns(SRDItems.find("Explorer's Pack", "2024").weight), SRDItems.find("Explorer's Pack").description.contains("10 torches")], "59 55 true")
	eq("SRD gear: a poison is used up, with its text (Malice)", "%s %s" % [SRDItems.is_consumable(SRDItems.find("Malice")), SRDItems.find("Malice").description.contains("DC 15")], "true true")
	eq("SRD gear: the artisan's tools and instruments", ["Weaver's Tools", "Lyre", "Three-Dragon Ante Set"].map(func(n): return SRDItems.find(n).is_empty()), [false, false, false])
	# The 2024 monsters (SRD 5.2): the table's rules pick the year; a key the year lacks gets the other's.
	var Mon = load("res://core/monsters.gd")
	var Ed = load("res://core/edition.gd")
	var gwar: Dictionary = Mon.stats("goblin-warrior", "2024")
	eq("SRD 5.2 monsters: the 2024 list, a goblin warrior's scimitar rolls only its sure damage (not the Advantage 1d4)",
		"%s %s %s %s" % [Mon.all("2024").size() > 300, gwar.get("ed", ""), JSON.stringify(gwar.actions[0].dmg), gwar.bonus[0].name],
		'true 2024 [{"dice":"1d6+2","type":"slashing"}] Nimble Escape')
	eq("SRD 5.2 monsters: a cat's 1 damage and a jackal's 1d4 – 1 read from the text; a mimic's grappled-only bite left out",
		[Mon.stats("cat", "2024").actions[0].dmg[0].dice, Mon.stats("jackal", "2024").actions[0].dmg[0].dice,
		(Mon.stats("mimic", "2024").actions.filter(func(a): return a.name == "Bite")[0].dmg as Array).map(func(d): return d.dice)], ["1", "1d4-1", ["1d8+3", "1d8"]])
	var rd24: Dictionary = Mon.stats("adult-red-dragon", "2024")
	eq("legendary actions a round: 2024's dragon 3 (4 in its lair), the tarrasque 3, 2014's dragon 3, a goblin none",
		[Mon.leg_uses(rd24), Mon.leg_uses_text(rd24), Mon.leg_uses(Mon.stats("tarrasque", "2024")), Mon.leg_uses(Mon.stats("adult-red-dragon", "2014")), Mon.leg_uses(gwar)],
		[[3, 4], "3 a round, 4 in its lair", [3], [3], []])
	eq("a breath comes back on a 5 or 6 (\"Recharge 5–6\", both years)", [rd24.actions.filter(func(a): return a.name == "Fire Breath")[0].get("usage"),
		int(rd24.actions.filter(func(a): return a.name == "Fire Breath")[0].get("recharge", 0)), Mon.stats("adult-red-dragon", "2014").actions.filter(func(a): return a.name == "Fire Breath")[0].get("usage")],
		["Recharge 5–6", 5, "Recharge 5–6"])
	var rd14: Dictionary = Mon.stats("adult-red-dragon", "2014")
	var legs24: Array = rd24.legendary
	eq("legendary counts: Legendary Resistance a day (2024 3, 4 in its lair; 2014 3; a goblin none), what a legendary action costs, once a round, a breath's d6",
		[Mon.lr_per_day(rd24), Mon.lr_per_day(rd14), Mon.lr_per_day(gwar), Mon.lr_left(rd24, 1, true), Mon.leg_left(rd24, 2, false), Mon.leg_left(rd24, 5, true),
		rd14.legendary.map(func(a): return Mon.leg_cost(a)), legs24.map(func(a): return Mon.leg_once(a)),
		Mon.recharge_of({"name": "Bite"}), Mon.recharge_of({"name": "Spit", "usage": "Recharge 6"}), Mon.recharge_of({"name": "Breath Weapon (Recharge 4-6)"})],
		[[3, 4], [3], [], [3, 4], [1, 3], [0, 4], [1, 1, 2], [true, true, false], 0, 6, 4])
	var att := func(m: String, ed: String, leg: String) -> Array:
		var sb: Dictionary = Mon.stats(m, ed)
		return Mon.leg_attacks(sb, sb.legendary.filter(func(a): return a.name == leg)[0]).map(func(a): return a.name)
	eq("a legendary action's attack by name: Pounce's Rend, 2014's tail attack, Claw or Tail, 2014's attack with its rotting fist, Fiery Rays its own dice",
		[att.call("adult-red-dragon", "2024", "Pounce"), att.call("adult-red-dragon", "2014", "Tail Attack"), att.call("tarrasque", "2024", "Onslaught"), att.call("tarrasque", "2014", "Attack"),
		att.call("mummy-lord", "2014", "Attack"), att.call("adult-red-dragon", "2024", "Fiery Rays")],
		[["Rend"], ["Tail"], ["Claw", "Tail"], ["Claw", "Tail"], ["Rotting Fist"], []])
	var fe := {"id": "d", "leg": 2, "leg_once": ["Fiery Rays"], "spent": {"Fire Breath": 5, "Spit": 6}}
	var dice := [5, 3]
	var rolled: Array = Fight.turn_start(fe, func(): return dice.pop_front())
	eq("its turn: legendary actions back, each spent breath rolls its d6 (a 5 brings Fire Breath back, a 3 doesn't bring Spit)",
		[rolled, fe.has("leg"), fe.has("leg_once"), fe.get("spent"), fe.get("rolled")],
		[[{"name": "Fire Breath", "d": 5, "back": true}, {"name": "Spit", "d": 3, "back": false}], false, false, {"Spit": 6}, {"Fire Breath": 5, "Spit": 3}])
	Fight.turn_start(fe, func(): return 6)
	eq("... and its next turn rolls again (Spit back on a 6)", [fe.has("spent"), fe.get("rolled")], [false, {"Spit": 6}])
	Ed.lock = "2024"
	var rd_text: String = AgentTools.DmTools.monster_text("adult red dragon")
	Ed.lock = ""
	eq("the DM's agent reads the 2024 dragon: whole numbers, its legendary count, SRD 5.2",
		[rd_text.contains("AC 19 · HP 256 ("), rd_text.contains("CR 17 (18000 XP)"), rd_text.contains("Legendary actions (3 a round, 4 in its lair):"), rd_text.contains("SRD 5.2")], [true, true, true, true])
	eq("2014 or 2024 by the table: 2014 away from one; a 2024 table's ogre is 2024's; a 2014 goblin there keeps its own",
		[Mon.table_year(), Mon.stats("ogre").get("ed", "2014")], ["2014", "2014"])
	Ed.lock = "2024"
	eq("... at a 2024 table", [Mon.table_year(), Mon.stats("ogre").get("ed", ""), Mon.stats("goblin").name, Mon.in_year(["goblin", "orc", "wolf", "poisonous-snake"])],
		["2024", "2024", "Goblin", ["goblin-warrior", "wolf", "venomous-snake"]])
	eq("... an ogre placed at 2014 stays 2014's there; one with no year is the table's", [Mon.of({"art": "ogre", "ed": "2014"}).get("ed", "2014"), Mon.of({"art": "ogre"}).get("ed", "")],
		["2014", "2024"])
	Ed.lock = ""
	Mon.dm_year = "2024"
	eq("the DM's screen away from the table: their table's rules", Mon.table_year(), "2024")
	Mon.dm_year = ""
	# The DM's own monsters.json: "2014" / "2024" sections and "rules" count only in that year.
	var mdir := OS.get_user_data_dir().path_join("mon-years-test")
	DirAccess.make_dir_recursive_absolute(mdir)
	var mf := FileAccess.open(mdir.path_join("monsters.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify({"monsters": {"Owlbear Chief": {"name": "Owlbear Chief", "hp": 80}, "Old Orc": {"name": "Old Orc", "rules": "2014"}},
		"2024": {"Orc Raider": {"name": "Orc Raider", "hp": 16}, "owlbear-chief": {"name": "Owlbear Chief 2024"}}}))
	mf.close()
	Mon.dir = mdir
	Mon.forget()
	eq("the DM's monsters.json: both years' own, a 2024 section only at 2024 (and wins there), rules 2014 only at 2014",
		[Mon.all("2014").has("owlbear-chief"), Mon.all("2014").has("orc-raider"), Mon.all("2014").has("old-orc"), Mon.all("2024").get("orc-raider", {}).get("name", ""),
		Mon.all("2024").get("owlbear-chief", {}).get("name", ""), Mon.all("2024").has("old-orc"), "orc-raider" in Mon.keys([], "2024"), "orc-raider" in Mon.keys([], "2014")],
		[true, false, true, "Orc Raider", "Owlbear Chief 2024", false, true, false])
	Mon.dir = ""
	Mon.forget()
	DirAccess.remove_absolute(mdir.path_join("monsters.json"))
	DirAccess.remove_absolute(mdir)
	eq("dawn recharge rolls 1d6 + 1", "%s %s" % [wl >= 3 and wl <= 7, rg[0].ends_with("(1d6 + 1)")], "true true")
	eq("pay 25 gp in gold only: not enough gold", "%s %s" % [Play.pay(g, 25, "gp", "exact"), g.currency.gp], "false 10")
	eq("pay 25 gp with change: gold, then breaks platinum, silver kept", "%s %s" % [Play.pay(g, 25, "gp"), JSON.stringify(g.currency)], 'true {"cp":12,"ep":0,"gp":5,"pp":1,"sp":45}')
	eq("pay 3 gp in gold only", "%s %s" % [Play.pay(g, 3, "gp", "exact"), g.currency.gp], "true 2")
	eq("can't pay more than you have", "%s %d" % [Play.pay(g, 100, "pp"), Play.coins_cp(g)], "false 1662")
	# Refresh: the app's change kept unless D&D Beyond changed the same thing; own items kept.
	var base := {"items": {"9": {"equipped": false, "attuned": false, "quantity": 1.0, "used": 0, "containerId": null}}, "currency": {"pp": 0, "gp": 50, "ep": 0, "sp": 0, "cp": 0}}
	var old_c := {"state": {}, "ddbBase": base, "currency": {"pp": 0, "gp": 30, "ep": 0, "sp": 0, "cp": 0},
		"items": [{"id": "9", "name": "Staff", "equipped": true, "quantity": 1.0}, {"id": "own-1", "name": "Bandit's map", "quantity": 1}]}
	var new_c := {"state": {}, "ddbBase": base.duplicate(true), "currency": {"pp": 0, "gp": 50, "ep": 0, "sp": 7, "cp": 0}, "items": [{"id": "9", "name": "Staff", "equipped": false, "quantity": 1.0}]}
	var mg: Dictionary = Refresh.merge(old_c, new_c)
	eq("refresh keeps the app's equip, coins and own items", "%s %d %d %d" % [mg.items[0].equipped, mg.items.size(), mg.currency.gp, mg.currency.sp], "true 2 30 7")
	new_c.items[0].quantity = 2.0
	new_c.ddbBase.items["9"].quantity = 2.0
	old_c.state["gearRemoved"] = ["9"]
	var oldc := {"meta": {"source": "dndbeyond"}, "currency": {"gp": 5}, "items": [{"id": "9", "name": "Staff", "equipped": false, "quantity": 1.0}]}
	Play.ensure_ddb_base(oldc)
	oldc.items[0].equipped = true
	eq("a character from before today keeps its gear changes too", Refresh.merge(oldc, {"state": {}, "ddbBase": {"items": {"9": {"equipped": false, "attuned": false, "quantity": 1.0, "used": 0, "containerId": null}}, "currency": {"gp": 5}}, "currency": {"gp": 5}, "items": [{"id": "9", "name": "Staff", "equipped": false, "quantity": 1.0}]}).items[0].equipped, true)
	eq("an item removed in the app comes back when D&D Beyond changes it", Refresh.merge(old_c, new_c).items.size(), 2)

	# The agent only asks; the player's Yes applies it (the user's rule).
	var agc := ImportDDB.convert(raw)
	agc["id"] = "agent-test"
	agc.currency = {"pp": 0, "gp": 20, "ep": 0, "sp": 0, "cp": 0}
	var adk = AgentDesk.for_character(agc)
	var ahp: int = Rules.compute(agc).hitPoints.current
	var amx: int = Rules.compute(agc).hitPoints.max
	var apr: Dictionary = adk.propose([{"op": "damage", "amount": 7}, {"op": "coins", "amount": 5, "coin": "gp"}, {"op": "add_item", "name": "Torch", "quantity": 2}], "Arrow trap, and the torches")
	eq("a proposal changes nothing until Yes", "%s %d %d" % [apr.ok, Rules.compute(agc).hitPoints.current, agc.currency.gp], "true %d 20" % ahp)
	eq("the proposal says what changes", ", ".join(apr.lines), "HP %d / %d → %d / %d, Gold 20 → 15, Add Torch ×2" % [ahp, amx, ahp - 7, amx])
	eq("it asks the player", apr.question, "Should I make that change for you?")
	eq("typed yes/no only counts as the whole message", "%s|%s|%s|%s" % [adk.typed_answer("Yes!"), adk.typed_answer("No thanks."), adk.typed_answer("yes but what about my AC"), adk.typed_answer("Don’t")], "yes|no||no")
	eq("Yes applies it", "%s %d %d" % [adk.answer(apr.id, true), Rules.compute(agc).hitPoints.current, agc.currency.gp], "applied %d 15" % (ahp - 7))
	eq("an answered proposal can't be applied twice", "%s %d" % [adk.answer(apr.id, true), agc.currency.gp], "applied 15")
	var ap2: Dictionary = adk.propose([{"op": "heal", "amount": 3}])
	eq("No leaves it", "%s %d" % [adk.answer(ap2.id, false), Rules.compute(agc).hitPoints.current], "rejected %d" % (ahp - 7))
	var ap3: Dictionary = adk.propose([{"op": "heal", "amount": 3}])
	Play.damage(agc, 1)
	eq("a change made meanwhile makes it stale", "%s %d" % [adk.answer(ap3.id, true), Rules.compute(agc).hitPoints.current], "stale %d" % (ahp - 8))
	eq("no typed answer without one question waiting", adk.typed_answer("yes"), "")
	eq("can't pay more than there is", adk.propose([{"op": "coins", "amount": 500}]).get("error"), "not_enough")
	eq("unknown things are refused", "%s %s" % [adk.propose([{"op": "remove_item", "item": "Vorpal Sword"}]).error, adk.propose([{"op": "delete_character"}]).error], "not_found unknown_op")
	eq("the same desk for the same character", AgentDesk.for_character(agc) == adk, true)

	# The agent's web tools: DuckDuckGo's results page, a page as Markdown, the SRD through Open5e.
	var ddg := """<div class="result results_links results_links_deep result--ad "><a class="result__a" href="//duckduckgo.com/y.js?ad=1">Buy dice</a></div>
<div class="result results_links web-result "><h2 class="result__title"><a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fexample.org%2Frules%2Fgrapple%3Fa%3D1&amp;rut=abc">Grapple &amp; Shove <b>Rules</b></a></h2>
<a class="result__snippet" href="x">How to <b>grapple</b> in 5e.</a></div>
<div class="result results_links web-result "><a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2F5e.tools%2Fbook.html&amp;rut=x">5etools</a></div>"""
	var sr: Array = Web.parse_search(ddg)
	eq("search: ads and unlicensed book sites left out", sr.size(), 1)
	eq("search: the real link, title and snippet", "%s | %s | %s" % [sr[0].url, sr[0].title, sr[0].snippet], "https://example.org/rules/grapple?a=1 | Grapple & Shove Rules | How to grapple in 5e.")
	eq("search as Markdown", Web.search_markdown("grapple", sr).split("\n")[2], "1. [Grapple & Shove Rules](https://example.org/rules/grapple?a=1)")
	var page := """<html><head><title>Cover &ndash; Rules</title><style>p{}</style></head><body><nav><a href="/">Home</a></nav>
<main><h1>Cover</h1><p>Walls give <b>half cover</b> (+2 AC) &amp; more. See <a href="/rules/dex">Dexterity saves</a>.</p>
<ul><li>Half: +2</li><li>Three-quarters: +5</li></ul><script>alert(1)</script>""" + "<p>Filler text.</p>".repeat(40) + """</main><footer>© site</footer></body></html>"""
	var pm: Dictionary = Web.html_to_markdown(page, "https://example.org/rules/cover")
	eq("page: title", pm.title, "Cover – Rules")
	eq("page: heading, bold, links made whole", pm.markdown.split("\n\n").slice(0, 2), ["# Cover", "Walls give **half cover** (+2 AC) & more. See [Dexterity saves](https://example.org/rules/dex)."])
	eq("page: lists, no scripts, menus or footers", "%s|%s|%s|%s" % [pm.markdown.contains("- Half: +2\n- Three-quarters: +5"), pm.markdown.contains("alert"), pm.markdown.contains("Home"), pm.markdown.contains("©")], "true|false|false|false")
	eq("page: cut when long", Web.html_to_markdown(page, "", 120).cut, true)
	eq("relative links", "%s %s" % [Web.absolute("b.html", "https://x.org/a/c.html"), Web.absolute("//cdn.x.org/i", "https://x.org/")], "https://x.org/a/b.html https://cdn.x.org/i")
	eq("entities", Web.entities("&#39;a&#x27; &lt;b&gt; &frac12; &zork;"), "'a' <b> ½ &zork;")
	eq("pages on this computer or the home network aren't read", [Web.refuse("http://127.0.0.1:8080/mcp") != "", Web.refuse("http://192.168.1.5/") != "", Web.refuse("http://localhost/") != "", Web.refuse("file:///etc/passwd") != "", Web.refuse("https://example.org/") == "", Web.refuse("https://5e.tools/x") != ""], [true, true, true, true, true, true])
	var o5 := JSON.stringify({"results": [
		{"key": "srd_fireball", "name": "Fireball", "document": "srd", "level": 3, "desc": "A bright streak (2014).", "url": "https://api.open5e.com/v2/spells/srd_fireball/"},
		{"key": "srd-2024_delayed-blast-fireball", "name": "Delayed Blast Fireball", "document": {"key": "srd-2024", "name": "System Reference Document 5.2"}, "level": 7, "desc": "…", "url": "https://api.open5e.com/v2/spells/srd-2024_delayed-blast-fireball/"},
		{"key": "srd-2024_fireball", "name": "Fireball", "document": {"key": "srd-2024", "name": "System Reference Document 5.2"}, "level": 3, "school": {"name": "Evocation"}, "concentration": false, "damage_roll": "8d6", "desc": "A bright streak flashes (2024).", "url": "https://api.open5e.com/v2/spells/srd-2024_fireball/"}]})
	var rm := Web.rules_markdown("fireball", [o5], "2024")
	eq("SRD: the player's edition first, with its facts and link", rm.split("\n").slice(2, 6), ["### Fireball (SRD 5.2)", "damage roll: 8d6 · level: 3 · school: Evocation", "A bright streak flashes (2024).", "Source: SRD 5.2, https://open5e.com/spells/srd-2024_fireball"])
	eq("SRD: the other edition next, the rest listed", "%s|%s" % [rm.contains("### Fireball (SRD 5.1)"), rm.contains("- Also: Delayed Blast Fireball (SRD 5.2)")], "true|true")
	eq("SRD: the edition-first order flips for 2014", Web.rules_markdown("fireball", [o5], "2014").split("\n")[2], "### Fireball (SRD 5.1)")
	eq("Open5e addresses", Web.rules_urls("fire ball", "spell"), ["https://api.open5e.com/v2/spells/?name__icontains=fire%20ball&document__key__in=srd-2014,srd-2024,core&limit=6"])
	eq("the web tools wait for the network", AgentTools.run(adk, "web_search", {"query": "cover"}).has("web"), true)
	eq("an ACP command line", AgentPrefs.split_command("npx -y \"my agent\" --flag ''"), ["npx", "-y", "my agent", "--flag", ""])

	# Notes, checks and the agent's own files.
	var np: Dictionary = adk.propose([{"op": "note", "page": "My notes", "text": "Owes Snag 5 gp."}], "Remember the debt")
	eq("a note is asked first", "%s|%s" % [np.ok, ", ".join(np.lines)], "true|Write My notes: “Owes Snag 5 gp.”")
	adk.answer(np.id, true)
	var np2: Dictionary = adk.propose([{"op": "note", "page": "mine", "text": "Paid back."}])
	eq("adding to a note shows only what's added", ", ".join(np2.lines), "Add to My notes: “Paid back.”")
	adk.answer(np2.id, true)
	eq("the note reads back", AgentTools.notes(agc, "my notes"), "My notes:\nOwes Snag 5 gp.\n\nPaid back.")
	var ck: String = AgentTools.run(adk, "check", {"what": "Wisdom save", "mode": "advantage"}).content[0].text
	eq("a check uses the sheet's bonus", ck.begins_with("Wisdom saving throw: d20 (") and ck.contains("Advantage: ") and ck.contains("this roll's own") and ck.contains("%s %d = " % ["+" if Rules.compute(agc).saves.wis.total >= 0 else "−", absi(Rules.compute(agc).saves.wis.total)]), true)
	# The agent's check follows the sheet's status rules; its status ops go through Yes/No.
	var sp2: Dictionary = adk.propose([{"op": "condition", "name": "poisoned"}, {"op": "next_roll", "mode": "advantage"}])
	eq("status ops read as changes", sp2.lines.has("Conditions none → Poisoned") and sp2.lines.has("Next roll normal → advantage"), true)
	adk.answer(sp2.id, true)
	var ck2: String = AgentTools.run(adk, "check", {"what": "Stealth"}).content[0].text
	eq("a check uses conditions and the one-roll mark", ck2.contains("one-roll advantage (used up now)") and ck2.contains("Poisoned (while on)") and ck2.contains("cancel out"), true)
	eq("…and the mark is used up", Play.next_roll(agc), "")
	eq("the sheet text has the status", AgentTools.status_text(agc).begins_with("Status: Poisoned (Disadvantage"), true)
	var sp3: Dictionary = adk.propose([{"op": "condition", "name": "Poisoned", "on": false}, {"op": "concentrate", "spell": "flaming sphere"}])
	adk.answer(sp3.id, true)
	eq("concentrate finds the spell by name", Play.concentration(agc), "Flaming Sphere")
	var sp4: Dictionary = adk.propose([{"op": "damage", "amount": 7}])
	adk.answer(sp4.id, true)
	eq("the desk keeps the damage for the concentration save", adk.last_damage, 7)
	eq("an unknown check is an error", AgentTools.run(adk, "check", {"what": "Juggling"}).get("isError", false), true)
	eq("files: write, append, read, list", "%s|%s|%s" % [AgentTools.files(agc, "write", "loot.md", "- rope").content[0].text, AgentTools.files(agc, "append", "loot.md", "\n- lamp").content[0].text, AgentTools.files(agc, "read", "loot.md").content[0].text], "Saved loot.md (6 bytes).|Saved loot.md (13 bytes).|- rope\n- lamp")
	eq("files: no paths outside the folder", "%s %s" % [AgentTools.files(agc, "read", "../../app.cfg").get("isError", false), AgentTools.files(agc, "write", ".hidden", "x").get("isError", false)], "true true")
	AgentTools.files(agc, "delete", "loot.md")
	eq("files: delete", AgentTools.files(agc, "list", "").content[0].text, "No files yet.")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AgentTools.files_dir(agc)))

	# A portrait offer: checked bytes, asked first, saved only on Yes.
	var oimg := Image.create(8, 8, false, Image.FORMAT_RGB8)
	oimg.fill(Color.RED)
	var pjob := {"tool": "set_portrait", "url": "https://example.org/tamsin.png", "note": ""}
	eq("not a picture is refused", AgentTools.web_result(adk, pjob, [{"code": 200, "body": "<html>", "bytes": "<html>".to_utf8_buffer()}]).get("isError", false), true)
	var opw: Dictionary = AgentTools.web_result(adk, pjob, [{"code": 200, "body": "", "bytes": oimg.save_png_to_buffer()}])
	eq("a picture becomes a question", "%s|%s" % [opw.has("wait"), ", ".join(adk.proposals[opw.wait].lines)], "true|Portrait → from example.org")
	var PortraitsT = load("res://core/portraits.gd")
	var had := FileAccess.file_exists(PortraitsT.path_for(str(agc.id)))
	adk.answer(opw.wait, true)
	eq("Yes saves it", FileAccess.file_exists(PortraitsT.path_for(str(agc.id))) and not had, true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PortraitsT.path_for(str(agc.id))))

	# The agent's Markdown in the chat.
	var MD = load("res://ui/markdown.gd")
	var lc := Color("#336699")
	eq("Markdown: bold, italics, code", MD.to_bbcode("**Half cover** gives *+2* to `AC`", lc), "[b]Half cover[/b] gives [i]+2[/i] to [code]AC[/code]")
	eq("Markdown: links and bare addresses", MD.to_bbcode("See [SRD 5.2](https://open5e.com/x) or https://example.org/a.", lc), "See [url=https://open5e.com/x][color=#336699][u]SRD 5.2[/u][/color][/url] or [url=https://example.org/a][color=#336699][u]https://example.org/a[/u][/color][/url].")
	eq("Markdown: lists, headings, no BBCode of its own", MD.to_bbcode("## Cover\n- Half: +2\n2. [color=red]x[/color]", lc), "[b]Cover[/b]\n•  Half: +2\n2.  [lb]color=red[rb]x[lb]/color[rb]")
	eq("Markdown: not a link without http", MD.to_bbcode("[x](javascript:alert(1)) a*b*c 2*3*4", lc), "[lb]x[rb](javascript:alert(1)) a*b*c 2*3*4")

	# Through my computer: what the agent may do on the computer (only files in ~/CharacterCompanion).
	var PL = load("res://core/plasma_link.gd")
	var cb := "/home/x/Documents/Character Companion"
	var preq := func(kind: String, path: String) -> Dictionary:
		return {"toolCall": {"kind": kind, "locations": [{"path": path}], "rawInput": {"file_path": path}}}
	eq("folder: write in a character's folder", PL.inside(preq.call("edit", cb + "/sela/notes.md"), cb), true)
	eq("folder: read another character's", PL.inside(preq.call("read", cb + "/snag/loot.md"), cb), true)
	eq("folder: not outside", PL.inside(preq.call("edit", "/home/x/.bashrc"), cb), false)
	eq("folder: not a look-alike folder", PL.inside(preq.call("edit", cb + "Evil/x.md"), cb), false)
	eq("folder: no ..", PL.inside(preq.call("edit", cb + "/sela/../../.ssh/k"), cb), false)
	eq("folder: no commands", PL.inside({"toolCall": {"kind": "execute", "rawInput": {"command": "ls " + cb}}}, cb), false)
	# Protocol 34: the app's own tools for the agent on the computer.
	var AT = load("res://core/agent_tools.gd")
	var rtl: Array = AT.relay_list()
	eq("relay tools: the chosen twelve (fill_in_guide, 2026-12-12)", rtl.size(), 12)
	eq("relay tools: no screenshot or files", rtl.filter(func(x): return x.name in ["screenshot", "files", "web_fetch", "journal_write"]).size(), 0)
	eq("relay tools: a change waits 10 minutes", rtl.filter(func(x): return x.name == "propose_change")[0]._meta["io.github.plasmallm/longest_ms"], 600000)
	eq("relay tools: valid names", rtl.filter(func(x): return not RegEx.create_from_string("^[A-Za-z0-9_-]{1,40}$").search(x.name)).size(), 0)
	eq("relay tools: readme under 4000", AT.relay_readme().length() < 4000, true)
	eq("relay tools: list under 256 KB", JSON.stringify(rtl).length() < 256000, true)
	# Reading aloud (core/agent_voice.gd).
	var VO = load("res://core/agent_voice.gd")
	eq("voice: links read as their text, no address", VO.plain("Source: [SRD 5.2 · Grapple](https://x.org/a) and https://y.com/b"), "Source: SRD 5.2 · Grapple and")
	eq("voice: no stars, bullets or headings", VO.plain("## Yes\n\n- **one hand** free\n1. `DC` 13"), "Yes\none hand free\nDC 13")
	eq("voice: code left out", VO.plain("Roll:\n```\n1d20+5\n```\nDone."), "Roll:\nDone.")
	eq("voice: long text in pieces", VO._parts("Ab. ".repeat(1200)).size() > 1, true)
	eq("voice: a tool for every link", AT.list().filter(func(x): return x.name == "voice").size(), 1)
	eq("voice: through my computer too", AT.RELAY_TOOLS.has("voice"), true)
	# Voice on turns short answers on; off puts them back (the player's prefs kept as they were).
	var PF = load("res://core/agent_prefs.gd")
	var pkeep := FileAccess.get_file_as_string(PF.PATH) if FileAccess.file_exists(PF.PATH) else ""
	PF.set_values({"voice": false, "short": false})
	VO.set_on(true)
	eq("voice on: short answers on", PF.value("short"), true)
	eq("voice on: the agent is told", AT.system_prompt({"identity": {"name": "X"}}, "tools").contains("reads your answers aloud"), true)
	VO.set_on(false)
	eq("voice off: short answers back off", PF.value("short"), false)
	PF.set_values({"short": true})
	VO.set_on(true)
	VO.set_on(false)
	eq("voice off: short answers stay on if they were", PF.value("short"), true)
	if pkeep != "":
		var pf := FileAccess.open(PF.PATH, FileAccess.WRITE)
		pf.store_string(pkeep)
		pf.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PF.PATH))
	var vm := {"text": "First part.\n\nSecond"}
	VO.feed(vm)
	eq("voice: off, nothing kept to say later", vm._said, vm.text.length())
	var pcc := func(n: String, title := "x", srv = null) -> Dictionary:
		var c := {"toolName": n}
		if srv != null:
			c["mcpServer"] = {"name": srv}
		return {"toolCall": {"title": title, "_meta": {"claudeCode": c}}}
	eq("permission: never by title alone", PL.is_app_tool({"toolCall": {"title": "mcp__characters__check"}}), false)
	eq("permission: a command named like a tool", PL.is_app_tool(pcc.call("Bash", "mcp__characters__roll && rm -rf ~")), false)
	eq("permission: our tool by Claude's name", PL.is_app_tool(pcc.call("mcp__characters__sheet")), true)
	eq("permission: and its server", PL.is_app_tool(pcc.call("mcp__characters__sheet", "x", "characters")), true)
	eq("permission: another server's", PL.is_app_tool(pcc.call("mcp__characters__sheet", "x", "tablet")), false)
	eq("permission: not the tablet", PL.is_app_tool(pcc.call("mcp__tablet__tap")), false)
	eq("permission: not an unlisted tool", PL.is_app_tool(pcc.call("mcp__characters__files")), false)
	eq("permission: nothing after the name", PL.is_app_tool(pcc.call("mcp__characters__roll2")), false)
	eq("which character: its own folder", PL.which_character(cb + "/snag", cb, cb + "/snag"), "")
	eq("which character: the shared folder", PL.which_character(cb, cb, cb + "/snag"), "")
	eq("which character: another one", PL.which_character(cb + "/sela/", cb, cb + "/snag"), "sela")
	eq("prompt: relay with tools has no change blocks", AT.system_prompt({}, "relay_tools", cb).contains("Don't write change blocks"), true)
	eq("prompt: relay without tools has change blocks", AT.system_prompt({}, "relay", cb).contains("```change"), true)

	# Which model thinks: start on Sonnet, and the note after an approved switch.
	var mopts := [{"id": "model", "category": "model", "currentValue": "opus",
		"options": [{"value": "opus", "name": "Opus"}, {"value": "sonnet", "name": "Sonnet"}]}]
	eq("model: Opus chat goes to Sonnet", PL.sonnet_pick(mopts), {"id": "model", "value": "sonnet"})
	mopts[0].currentValue = "sonnet"
	eq("model: already Sonnet, nothing sent", PL.sonnet_pick(mopts), {})
	eq("model: grouped options", PL.sonnet_pick([{"id": "m", "category": "model", "currentValue": "default",
		"options": [{"group": "g", "options": [{"value": "default", "name": "Default"}, {"value": "claude-sonnet-5-5", "name": "Sonnet 5.5"}]}]}]), {"id": "m", "value": "claude-sonnet-5-5"})
	eq("model: no model option", PL.sonnet_pick([]), {})
	var hopts := [{"id": "model", "category": "model", "currentValue": "haiku",
		"options": [{"value": "opus", "name": "Opus"}, {"value": "sonnet", "name": "Sonnet"}, {"value": "haiku", "name": "Haiku"}]}]
	eq("model: Haiku kept when the wizard chooses", PL.sonnet_pick(hopts, true), {})
	eq("model: Haiku back to Sonnet when it may not", PL.sonnet_pick(hopts, false), {"id": "model", "value": "sonnet"})
	hopts[0].currentValue = "opus"
	eq("model: never stays on Opus", PL.sonnet_pick(hopts, true), {"id": "model", "value": "sonnet"})
	eq("switch note: down a model", PL.switch_note({"target": "Haiku 5.5", "current": "Sonnet 5.5"}, "Morwen"), "Morwen has opted for the efficient answer… (Haiku 5.5)")
	eq("switch note: up a model", PL.switch_note({"target": "Opus 5.5 at High", "current": "Sonnet 5.5 at Medium"}, "Morwen"), "Morwen chose the intelligent answer… (Opus 5.5 at High)")
	eq("switch note: effort only", PL.switch_note({"target": "Sonnet 5.5 at Low", "current": "Sonnet 5.5 at High"}, "Morwen"), "Morwen has opted for the efficient answer… (Sonnet 5.5 at Low)")
	eq("folder: no paths, no", PL.inside({"toolCall": {"kind": "edit"}}, cb), false)
	eq("folder: one path outside spoils it", PL.inside({"toolCall": {"kind": "edit", "locations": [{"path": cb + "/a.md"}, {"path": "/etc/x"}]}}, cb), false)
	eq("folder: no home known, no", PL.inside(preq.call("edit", "/Documents/Character Companion/a.md"), "/Documents/Character Companion"), false)
	# Change blocks in the agent's answer: hidden from the chat, turned into Yes/No cards.
	var araw := "Added it.\n```change\n{\"note\": \"test\", \"ops\": [{\"op\": \"note\", \"page\": \"My notes\", \"text\": \"test\", \"append\": true}]}\n```"
	eq("change block: hidden", PL.visible_part(araw), "Added it.\n")
	eq("change block: start held back", PL.visible_part("Added it. ``"), "Added it. ")
	eq("change block: plain code shown", PL.visible_part("Use `x` or ```py"), "Use `x` or ```py")
	var blocks: Array = PL.change_blocks(araw)
	eq("change block: read", "%d %s %s" % [blocks.size(), blocks[0].note, blocks[0].ops[0].op], "1 test note")
	eq("change block: bad JSON left out", PL.change_blocks("```change\n{oops\n```").size(), 0)
	# A streamed answer with a change block: the chat shows the words, then a Yes/No card.
	var rdk = AgentDesk.new()
	rdk.ch = agc.duplicate(true)
	var rl = PL.new()
	rl.desk = rdk
	rl.state = "busy"
	var half := araw.length() / 2
	for piece in [araw.substr(0, 12), araw.substr(12, half - 12), araw.substr(half)]:
		rl._chunk(piece)
	rl._finish_turn()
	var whos := []
	for m in rdk.messages:
		whos.append(str(m.who) + (":" + str(m.text).strip_edges() if m.who == "agent" else ""))
	eq("change block: words then a card", ", ".join(whos), "agent:Added it., change")
	eq("change block: Yes writes the note", "%s %s" % [rdk.answer(rl._asked[0], true) if rl._asked.size() else "none", AgentDesk.note_text(rdk.ch, "mine").contains("test")], "applied true")
	rl.free()

	# The agent's name: one from the pool (the pack's, or "Wizard"), another on request.
	var APr = load("res://core/agent_prefs.gd")
	eq("name: from the pool", APr.wizards().has(APr.random_name()), true)
	var other_ok := true
	var first := str(APr.wizards()[0])
	for i in 30:
		if APr.wizards().size() > 1 and APr.random_name(first) == first:
			other_ok = false
	eq("name: another is another", other_ok, true)

	# A map from a photo (core/map_photo.gd): edges → corners, the homography, the grid.
	var MP = load("res://core/map_photo.gd")
	var cs := [Vector2(345, 635), Vector2(1590, 640), Vector2(1768, 1447), Vector2(45, 1305)]
	var back: Array = MP.corners_from_edges(MP.edges_from_corners(cs))
	eq("map: edges give the corners back", back.size() == 4 and back[2].distance_to(cs[2]) < 0.01 and back[0].distance_to(cs[0]) < 0.01, true)
	# Edges given by any two points along them, past the corners (a covered corner).
	var e := [[cs[0].lerp(cs[1], 0.3), cs[0].lerp(cs[1], 0.6)], [cs[1].lerp(cs[2], 0.2), cs[1].lerp(cs[2], 0.5)],
		[cs[2].lerp(cs[3], 0.4), cs[2].lerp(cs[3], 0.9)], [cs[3].lerp(cs[0], 0.1), cs[3].lerp(cs[0], 0.7)]]
	eq("map: hidden corner from two edges", MP.corners_from_edges(e)[2].distance_to(cs[2]) < 0.01, true)
	eq("map: parallel edges", MP.corners_from_edges([[Vector2(0, 0), Vector2(1, 0)], [Vector2(0, 1), Vector2(1, 1)], [Vector2(0, 2), Vector2(1, 2)], [Vector2(0, 3), Vector2(1, 3)]]), [])
	var hm: PackedFloat64Array = MP.uv_matrix(cs, Vector2(2048, 1536))
	var ok_h := true
	for i in 4:
		var uv: Vector2 = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)][i]
		if MP.apply(hm, uv).distance_to(Vector2(cs[i].x / 2048.0, cs[i].y / 1536.0)) > 1e-6:
			ok_h = false
	eq("map: homography maps the corners", ok_h, true)
	eq("map: degenerate homography", MP.homography([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]).size(), 0)
	eq("map: convex", MP.is_convex(cs), true)
	eq("map: twisted", MP.is_convex([cs[0], cs[2], cs[1], cs[3]]), false)
	eq("map: out size", MP.out_size(1.5), Vector2i(2048, 1365))
	var sq: Dictionary = MP.default_grid(1.5)
	eq("map: default grid", MP.grid_counts(sq), Vector2i(36, 24))
	eq("map: grid count", MP.grid_counts(MP.grid_with_count(sq, 33, true)), Vector2i(33, 24))
	# A flat picture's squares stay square (the user's Tavern, 2026-12-21: 4:3 saved as 43 × 37).
	eq("map: a first grid from the picture's shape", [4.0 / 3.0, 16.0 / 9.0, 1.0, 3.0 / 4.0, 9.0 / 16.0].map(func(a): return MP.grid_counts(MP.default_grid(a))), [Vector2i(36, 27), Vector2i(32, 18), Vector2i(36, 36), Vector2i(27, 36), Vector2i(18, 32)])
	var by43: Dictionary = MP.square_grid(MP.default_grid(4.0 / 3.0), 43, true, 4.0 / 3.0)
	eq("map: 43 across is 32 down on 4:3, nothing stretched", [MP.grid_counts(by43), snappedf(MP.stretch(by43, 4.0 / 3.0), 0.001)], [Vector2i(43, 32), 1.0])
	eq("map: 30 down is 40 across", MP.grid_counts(MP.square_grid(by43, 30, false, 4.0 / 3.0)), Vector2i(40, 30))
	eq("map: 43 × 37 on 4:3 is 15% taller", snappedf(MP.stretch({"w": 1.0 / 43.0, "h": 1.0 / 37.0}, 4.0 / 3.0), 0.01), 1.15)
	var home: Dictionary = MP.grid_home({"x": 0.512, "y": 0.298, "w": 0.025, "h": 0.1})
	eq("map: the gold square anywhere, the map starts at its corner", [snappedf(home.x, 0.0001), snappedf(home.y, 0.0001)], [0.012, -0.002])
	eq("map: flat, cropped, at an angle", [MP.is_flat([Vector2(0, 0), Vector2(800, 0), Vector2(800, 600), Vector2(0, 600)], Vector2(800, 600)), MP.is_flat([Vector2(50, 41), Vector2(700, 40), Vector2(701, 500), Vector2(50, 500)], Vector2(800, 600)), MP.is_flat(cs, Vector2(2048, 1536))], [true, true, false])
	eq("map: file name", MP.base_name("Sela: the/Bold", Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 12, "day": 5, "hour": 20, "minute": 14, "second": 0}) - Time.get_time_zone_from_system().bias * 60), "Sela- the-Bold 2026-12-05 2014")
	var chm := {}
	MP.add_map(chm, "/p.jpg", "/m.jpg", cs, Vector2(2048, 1536), sq)
	eq("map: record", [chm.maps.size(), chm.maps[0].grid.across, chm.maps[0].corners[0]], [1, 36, [0.1685, 0.4134]])

	var bc: Array = MP.parse_border("Here you go.\nCORNERS 0.1685,0.4134 0.7764,0.4167 0.8633,0.9421 0.022,0.8496\nThe notebook covers the bottom-right corner; 6 figures.", Vector2(2048, 1536))
	eq("map: agent's corners", bc.size() == 4 and bc[2].distance_to(cs[2]) < 1.0, true)
	eq("map: agent's note", MP.border_note("CORNERS 0.1,0.1 0.9,0.1 0.9,0.9 0.1,0.9\nNothing covered; 2 figures."), "Nothing covered; 2 figures.")
	eq("map: no corners", MP.parse_border("I couldn't open it.", Vector2(100, 100)), [])
	eq("map: twisted corners refused", MP.parse_border("CORNERS 0.1,0.1 0.9,0.9 0.9,0.1 0.1,0.9", Vector2(100, 100)), [])
	# The agent counts the grid and finds the figures (option A, 2026-12-05).
	var reply := "CORNERS 0.1,0.1 0.9,0.1 0.9,0.9 0.1,0.9\nGRID 36 x 24\nFIGURE 0.5,0.5 0.48,0.4,0.52,0.51 pink wizard\nFIGURE 0.2,0.8 0.18,0.7,0.22,0.81 \"Grey knight\"\nThe box hides the bottom-left corner."
	eq("map: grid counted", MP.parse_grid(reply), Vector2i(36, 24))
	eq("map: grid unknown", MP.parse_grid("GRID ?"), Vector2i.ZERO)
	var figs: Array = MP.parse_figures(reply, Vector2(1000, 1000))
	eq("map: figures read", figs.map(func(f): return [f.name, f.base]), [["pink wizard", Vector2(500, 500)], ["Grey knight", Vector2(200, 800)]])
	eq("map: note without the lines", MP.border_note(reply), "The box hides the bottom-left corner.")
	var sq2 := {"x": 0.0, "y": 0.0, "w": 0.1, "h": 0.1}
	var onmap: Dictionary = MP.figure_on_map(figs[0], [Vector2(100, 100), Vector2(900, 100), Vector2(900, 900), Vector2(100, 900)], sq2)
	eq("map: figure's base on the map", onmap.base.snapped(Vector2(0.001, 0.001)), Vector2(0.5, 0.5))
	eq("map: figure's square", MP.square_of(onmap.base, sq2), Vector2i(5, 5))
	var toks: Array = MP.figure_tokens([onmap], sq2)
	eq("map: token from a figure", [toks[0].name, toks[0].color, toks[0].c, toks[0].r], ["Pink wizard", "#e07bb5", 5, 5])
	var fimg := Image.create(100, 100, false, Image.FORMAT_RGB8)
	fimg.fill(Color(0.4, 0.3, 0.2))
	fimg.fill_rect(Rect2i(45, 45, 10, 10), Color.MAGENTA)
	var cleaned: Image = MP.erase_figures(fimg, [{"box": Rect2(0.45, 0.45, 0.1, 0.1)}], sq2)
	eq("map: figure erased", Vector3(cleaned.get_pixel(50, 50).r, cleaned.get_pixel(50, 50).g, cleaned.get_pixel(50, 50).b).distance_to(Vector3(fimg.get_pixel(10, 10).r, fimg.get_pixel(10, 10).g, fimg.get_pixel(10, 10).b)) < 0.02, true)
	eq("map: the original kept", fimg.get_pixel(50, 50) == Color.MAGENTA, true)
	var cnt := "GRID 48 x 27\nFIRST 0.031,0.052\nFairly sure; the bottom row is half hidden."
	eq("map count: first crossing", MP.parse_first(cnt), Vector2(0.031, 0.052))
	var gq: Dictionary = MP.grid_from_count({"x": 0.0, "y": 0.0, "w": 0.1, "h": 0.1}, MP.parse_grid(cnt), MP.parse_first(cnt))
	eq("map count: squares", MP.grid_counts(gq), Vector2i(48, 27))
	eq("map count: lined up with the crossing", [snappedf(gq.x, 0.0001), snappedf(gq.y, 0.0001)], [snappedf(fposmod(0.031, 1.0 / 48), 0.0001), snappedf(fposmod(0.052, 1.0 / 27), 0.0001)])
	eq("map count: a guess", [MP.parse_grid("GRID 37 21 ?"), MP.grid_is_guess("GRID 37 21 ?"), MP.grid_is_guess(cnt)], [Vector2i(37, 21), true, false])
	eq("map count: the note", MP.border_note(cnt), "Fairly sure; the bottom row is half hidden.")
	eq("map count: prompt names the file", MP.count_prompt("the file \"map to count.jpg\"").contains("map to count.jpg"), true)
	# The same maps on every device: send what the computer lacks, fetch what this one lacks.
	var here := [{"map": "/phone/Maps/A 2026-12-05 2029 map.jpg", "photo": "/phone/Maps/A.jpg", "at": "2026-12-05 20:29:00", "grid": {"across": 36}},
		{"map": "/phone/Maps/A 2026-12-01 1900 map.jpg", "photo": "", "at": "2026-12-01 19:00:00"}]
	var there := [{"file": "A 2026-12-01 1900 map.jpg", "at": "2026-12-01 19:00:00"}, {"file": "A 2026-12-03 2100 map.jpg", "at": "2026-12-03 21:00:00"}]
	var plan: Dictionary = MP.sync_plan(here, there)
	eq("map sync: send", plan.send.map(func(r): return MP.map_file(r)), ["A 2026-12-05 2029 map.jpg"])
	eq("map sync: fetch", plan.fetch.map(func(r): return MP.map_file(r)), ["A 2026-12-03 2100 map.jpg"])
	eq("map sync: list newest first", plan.list.map(func(r): return r.file), ["A 2026-12-05 2029 map.jpg", "A 2026-12-03 2100 map.jpg", "A 2026-12-01 1900 map.jpg"])
	eq("map sync: no device paths in the list", plan.list[0].has("map") or plan.list[0].has("photo"), false)
	eq("map sync: grid kept", plan.list[0].grid.across, 36)
	var chs := {"maps": here.duplicate(true)}
	MP.take_shared(chs, plan.fetch[0], "/tablet/Maps/A 2026-12-03 2100 map.jpg")
	MP.take_shared(chs, plan.fetch[0], "/tablet/Maps/A 2026-12-03 2100 map.jpg")
	eq("map sync: fetched map in date order, once", chs.maps.map(func(r): return r.map.get_file()), ["A 2026-12-05 2029 map.jpg", "A 2026-12-03 2100 map.jpg", "A 2026-12-01 1900 map.jpg"])
	eq("map sync: a map taken off this device isn't fetched again", MP.sync_plan(here, there, ["A 2026-12-03 2100 map.jpg"]).fetch.size(), 0)
	eq("map sync: then only the fetch is left", MP.sync_plan(here, plan.list).send.size() + MP.sync_plan(here, plan.list).fetch.size(), 1)

	# The rail's quick actions: 2 attacks + 3 spells; taps reorder, pins come first.
	var rch: Dictionary = ch.duplicate(true)
	rch.erase("state")
	var rs := Rules.compute(rch)
	var picks: Array = Play.rail_picks(rch, rs)
	print("rail picks: ", picks.map(func(p): return p.key))
	eq("rail: 2 attacks first", picks.slice(0, 2).map(func(p): return p.kind), ["attack", "attack"])
	eq("rail: no unarmed while weapons hit harder", picks.any(func(p): return p.key == "a:Unarmed Strike"), false)
	eq("rail: up to 3 spells", picks.filter(func(p): return p.kind == "spell").size() <= 3, true)
	eq("rail: avg dice", Play.avg_dice("2d6+3"), 10.0)
	var dagger: String = "a:" + str(rs.attacks.filter(func(a): return a.kind == "weapon")[-1].name)
	for k in 3:
		Play.count_use(rch, dagger)
	eq("rail: most tapped attack first", Play.rail_picks(rch, rs)[0].key, dagger)
	Play.set_pin(rch, "a:Unarmed Strike", true)
	eq("rail: pinned first", Play.rail_picks(rch, rs)[0].key, "a:Unarmed Strike")
	eq("rail: pinned keeps 2 others", Play.rail_picks(rch, rs).filter(func(p): return p.kind == "attack").size(), 2)
	Play.set_pin(rch, "s:Misty Step", true)
	eq("rail: pinned utility spell shown", Play.rail_picks(rch, rs).any(func(p): return p.key == "s:Misty Step"), true)
	Play.set_pin(rch, "a:Unarmed Strike", false)
	eq("rail: unpinned", Play.is_pinned(rch, "a:Unarmed Strike"), false)

	# Status: conditions, exhaustion, concentration, the one-roll advantage.
	var sch: Dictionary = ch.duplicate(true)
	sch.erase("state")
	sch.meta.rules = "2014"
	eq("status: nothing at first", Play.d20_effects(sch, "attack").dis, [])
	Play.set_condition(sch, "Poisoned", true)
	eq("status: poisoned → attacks at disadvantage", Play.d20_effects(sch, "attack").dis, ["Poisoned"])
	eq("status: poisoned → checks too", Play.d20_effects(sch, "check", "wis").dis, ["Poisoned"])
	eq("status: poisoned → saves not", Play.d20_effects(sch, "save", "con").dis, [])
	Play.set_condition(sch, "Invisible", true)
	var rr: Dictionary = Play.roll_d20(sch, "attack")
	eq("status: invisible + poisoned cancel, one d20", [rr.mode, rr.dice.size()], ["", 1])
	Play.set_condition(sch, "Poisoned", false)
	rr = Play.roll_d20(sch, "attack")
	eq("status: invisible → advantage, two d20s, keeps the higher", [rr.mode, rr.dice.size(), rr.d == maxi(rr.dice[0], rr.dice[1])], ["adv", 2, true])
	eq("status: the line shows both", rr.line.contains("%d and %d" % [rr.dice[0], rr.dice[1]]), true)
	Play.set_condition(sch, "Invisible", false)
	Play.set_next_roll(sch, "dis")
	rr = Play.roll_d20(sch, "save", "dex")
	eq("status: next roll disadvantage keeps the lower", [rr.mode, rr.d == mini(rr.dice[0], rr.dice[1])], ["dis", true])
	eq("status: next roll used up", Play.next_roll(sch), "")
	eq("status: says the one-roll one was used up", rr.line.contains("one-roll disadvantage (used up now)"), true)
	Play.set_condition(sch, "Prone", true)
	rr = Play.roll_d20(sch, "attack")
	eq("status: a condition keeps it, said as lasting", [rr.mode, rr.line.contains("Prone (while on)"), rr.line.contains("one-roll")], ["dis", true, false])
	Play.set_condition(sch, "Prone", false)
	Play.set_condition(sch, "Restrained", true)
	eq("status: restrained → DEX saves at disadvantage", Play.d20_effects(sch, "save", "dex").dis, ["Restrained"])
	Play.set_condition(sch, "Restrained", false)
	Play.concentrate(sch, "Hex")
	eq("status: casting another ends the first", Play.concentrate(sch, "Bless"), "Hex")
	eq("status: stunned → STR/DEX saves fail", Play.d20_effects(sch, "save", "str").fail, "")
	eq("status: stunned ends concentration", Play.set_condition(sch, "Stunned", true), "Bless")
	eq("status: stunned → STR/DEX saves fail", Play.d20_effects(sch, "save", "dex").fail, "Stunned")
	eq("status: concentration DC", [Play.concentration_dc(sch, 9), Play.concentration_dc(sch, 30)], [10, 15])
	Play.set_exhaustion(sch, 3)
	eq("status: exhaustion 3 (2014) → attacks at disadvantage", Play.d20_effects(sch, "attack").dis, ["Exhaustion 3"])
	eq("status: exhaustion not a condition pill", Play.conditions(sch), ["Stunned"])
	sch.meta.rules = "2024"
	eq("status: exhaustion 3 (2024) → −6", [Play.d20_effects(sch, "attack").minus, Play.d20_effects(sch, "attack").dis], [6, []])
	Play.set_condition(sch, "Invisible", true)
	eq("status: 2024 invisible → advantage on initiative", Play.d20_effects(sch, "init").adv, ["Invisible"])
	Play.set_condition(sch, "Poisoned", true)
	Play.skip_once(sch, "Poisoned")
	eq("status: not this time leaves it out", Play.d20_effects(sch, "attack").dis, [])
	rr = Play.roll_d20(sch, "attack")
	eq("status: …for one roll only", Play.d20_effects(sch, "attack").dis, ["Poisoned"])
	Play.set_condition(sch, "Poisoned", false)
	Play.set_condition(sch, "Invisible", false)
	Play.long_rest(sch)
	eq("status: a long rest removes one exhaustion level", Play.exhaustion(sch), 2)
	Play.set_exhaustion(sch, 0)
	eq("status: exhaustion cleared", Play.exhaustion(sch), 0)

	eq("short subclass",", ".join(["School of Evocation", "The Celestial", "Life Domain", "Hunter", "Path of the Berserker"].map(Sheet.short_subclass)), "Evocation, Celestial, Life, Hunter, Berserker")

	# The fight (core/fight.gd): the turn order, rounds, conditions counting down.
	var ftoks := [{"id": "g1", "name": "Snag", "owner": "devG"}, {"id": "e1", "name": "Sela", "owner": "devE"},
		{"id": "m1", "name": "Goblin", "art": "goblin"}, {"id": "h1", "name": "Host", "me": true}]
	var fgt := Fight.start(ftoks, "devH")
	eq("fight: everyone in", fgt.list.size(), 4)
	eq("fight: the monster rolled, players wait", [Fight.entry(fgt, "m1").init != null, Fight.entry(fgt, "g1").init, Fight.waiting(fgt).size()], [true, null, 3])
	eq("fight: the host's own token is the host's", Fight.entry(fgt, "h1").dev, "devH")
	Fight.set_init(fgt, "g1", 30)
	Fight.set_init(fgt, "e1", 2)
	Fight.set_init(fgt, "h1", 2)
	eq("fight: highest first, waiting none", [fgt.list[0].id, Fight.waiting(fgt).size()], ["g1", 0])
	var fnx := Fight.next(fgt)
	eq("fight: the first Next starts round 1 with the top", [fgt.round, fgt.cur, fnx.new_round], [1, "g1", true])
	Fight.set_cond(fgt, "g1", "Prone", true, 1)
	Fight.set_cond(fgt, "g1", "Poisoned", true)
	fnx = Fight.next(fgt)
	eq("fight: Prone for 1 round wears off at the end of the turn", [fnx.expired.map(func(x): return x.n), Fight.entry(fgt, "g1").conds.size()], [["Prone"], 1])
	var forder := []
	for k in 6:
		forder.append(fgt.cur)
		Fight.next(fgt)
	eq("fight: round 2 comes after the last", fgt.round >= 2, true)
	eq("fight: a monster at 0 HP is skipped", Fight.next(fgt, ["m1"]).has("expired") and fgt.cur != "m1", true)
	Fight.remove(fgt, str(fgt.cur))
	eq("fight: removing whose turn it is passes the turn on", Fight.entry(fgt, str(fgt.cur)).is_empty(), false)
	eq("fight: tokens added and removed follow", Fight.follow_tokens(fgt, [{"id": "g1", "name": "Snag", "owner": "devG"}, {"id": "m2", "name": "Orc", "art": "orc"}], "devH"), true)
	eq("fight: …the orc in, the others out", fgt.list.map(func(x): return x.id).has("m2") and fgt.list.size() == 2, true)
	# Copies at full HP (core/token_copy.gd; the DM's request, 2026-12-09).
	var cpn := [0]
	var nid := func():
		cpn[0] += 1
		return "c%d" % cpn[0]
	var gob := {"id": "go", "name": "Goblin", "art": "goblin", "c": 5, "r": 5, "hp": 2, "hp_max": 7, "color": "#aa3333", "target": "e1", "conds": ["Prone"]}
	var ctoks := [gob, {"id": "e1", "name": "Sela", "owner": "devE", "c": 9, "r": 9}]
	var cps := TokenCopy.copies(ctoks, gob, 3, 20, 20, nid)
	eq("copy: three, to the right, below-right and below (a 2 × 2 block)", cps.map(func(x): return Vector2i(x.c, x.r)), [Vector2i(6, 5), Vector2i(6, 6), Vector2i(5, 6)])
	eq("copy: named on, full HP, same look, nothing carried over", [cps.map(func(x): return x.name), cps[0].has("hp"), cps[0].hp_max, cps[0].color, cps[0].art, cps[0].has("target"), cps[0].has("conds"), cps[0].join_as],
		[["Goblin 2", "Goblin 3", "Goblin 4"], false, 7, "#aa3333", "goblin", false, false, "go"])
	ctoks.append({"id": "x", "name": "Goblin 2", "art": "goblin", "c": 6, "r": 5})
	var cps2 := TokenCopy.copies(ctoks, ctoks[2], 1, 20, 20, nid)
	eq("copy: a taken square is skipped; Goblin 2's copy is Goblin 3", [Vector2i(cps2[0].c, cps2[0].r), cps2[0].name], [Vector2i(7, 5), "Goblin 3"])
	eq("copy: no more than the map holds", TokenCopy.copies([{"id": "k", "name": "Kobold", "art": "kobold", "c": 0, "r": 0}], {"id": "k", "name": "Kobold", "art": "kobold", "c": 0, "r": 0}, 10, 3, 2, nid).size(), 5)
	var ogre := {"id": "og", "name": "Ogre", "art": "ogre", "c": 2, "r": 2}
	eq("copy: a Large ogre's copy goes two squares over", TokenCopy.copies([ogre], ogre, 1, 20, 20, nid).map(func(x): return Vector2i(x.c, x.r)), [Vector2i(4, 2)])
	eq("copy: a player's token isn't copied", [TokenCopy.copies(ctoks, ctoks[1], 2, 20, 20, nid).size(), TokenCopy.can_copy({"id": "m", "me": true})], [0, false])
	# Monsters' names (core/monster_names.gd; the user's pick B, 2026-12-12).
	var nl := {}
	for x in MonsterNames.NAMES:
		nl[str(x).to_lower()] = true
	eq("names: 100 of our own and 64 from the 1000s, none twice", [MonsterNames.NAMES.size(), nl.size()], [164, 164])
	eq("names: none longer than Bearugard (a token's label has room for it)", MonsterNames.NAMES.filter(func(x): return str(x).length() > 9), [])
	eq("names: the 1000s' are in (Faith and Ann's idea, 2027-01-01)", ["Leofric", "Gunnhild", "Wulfnoth"].all(func(x): return x in MonsterNames.NAMES), true)
	eq("names: short and kind", [MonsterNames.short("Kenny (Bandit)"), MonsterNames.short("Goblin 2"), MonsterNames.kind_of({"name": "Kenny (Bandit)"}),
		MonsterNames.kind_of({"name": "Goblin 3", "art": "goblin"}), MonsterNames.kind_of({"name": "Token 1"})], ["Kenny", "Goblin 2", "Bandit", "Goblin", ""])
	var nrng := RandomNumberGenerator.new()
	nrng.seed = 7
	var taken := ["Eri", "Kenny (Bandit)", "Moll (Bandit)", "Goblin 2"]
	var got_ok := true
	for k in 40:
		var nm := MonsterNames.pick(taken, "Bandit", nrng)
		var sh := MonsterNames.short(nm)
		if not nm.ends_with(" (Bandit)") or sh in ["Kenny", "Moll", "Eri"] or sh.substr(0, 1) in ["K", "M"]:
			got_ok = false
	eq("names: a new one, its first letter not one a monster has", got_ok, true)
	eq("names: every one taken: none (the caller numbers it)", MonsterNames.pick(MonsterNames.NAMES.duplicate(), "Orc", nrng), "")
	eq("names: a player's name isn't given", MonsterNames.pick(MonsterNames.NAMES.filter(func(x): return x != "Kenny") + [], "Orc", nrng), "Kenny (Orc)")
	eq("names: Kenny taken by a player too", MonsterNames.pick(MonsterNames.NAMES.filter(func(x): return x != "Kenny") + ["Kenny"], "Orc", nrng), "")
	var named := TokenCopy.copies([{"id": "kb", "name": "Kenny (Goblin)", "art": "goblin", "c": 5, "r": 5}], {"id": "kb", "name": "Kenny (Goblin)", "art": "goblin", "c": 5, "r": 5}, 3, 20, 20, nid, true, nrng)
	var firsts := {"K": true}
	var nok := named.size() == 3
	for x in named:
		var sh := MonsterNames.short(str(x.name))
		nok = nok and str(x.name).ends_with(" (Goblin)") and not firsts.has(sh.substr(0, 1))
		firsts[sh.substr(0, 1)] = true
	eq("copy: named, each its own name and first letter", nok, true)
	eq("copy: an old Goblin 2's named copy says Goblin", str(TokenCopy.copies([{"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 1, "r": 1}], {"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 1, "r": 1}, 1, 20, 20, nid, true, nrng)[0].name).ends_with(" (Goblin)"), true)
	# Their tags in a crowd (ui/name_tags.gd): under the token first; side by side, the second moves.
	var spots := NameTags.place([[Vector2(100, 100), 20.0, 90.0], [Vector2(146, 100), 20.0, 90.0]], 18.0, true)
	eq("name tags: the first under its token, the second not over it", [spots[0][1], spots[0][0].position.y > 120.0, spots[1][1], spots[0][0].intersects(spots[1][0])], [false, true, true, false])
	var cf := Fight.start([{"id": "go", "name": "Goblin", "art": "goblin"}, {"id": "or", "name": "Orc", "art": "orc"}], "devH")
	Fight.set_init(cf, "go", 12, 10)
	Fight.set_init(cf, "or", 18, 15)
	Fight.follow_tokens(cf, [{"id": "go", "name": "Goblin", "art": "goblin"}, {"id": "or", "name": "Orc", "art": "orc"},
		{"id": "c1", "name": "Goblin 2", "art": "goblin", "join_as": "go"}, {"id": "c2", "name": "Goblin 3", "art": "goblin", "join_as": "go"}], "devH")
	eq("copy: in a fight, copies act on the goblin's initiative, right after it", [cf.list.map(func(x): return x.id), Fight.entry(cf, "c2").init], [["or", "go", "c1", "c2"], 12])
	eq("fight: sheet conditions keep their rounds", [Fight.sheet_conds(fgt, "g1", ["Poisoned", "Prone"]), Fight.entry(fgt, "g1").conds.size()], [true, 2])
	eq("fight: a diagonal is one square", Fight.squares_between(Vector2i(0, 0), Vector2i(3, 2)), 3)
	var fkit := Fight.turn_kit({"features": [{"name": "Extra Attack"}, {"name": "Cunning Action"}, {"name": "Action Surge"}]}, {"speeds": [{"type": "walk", "value": 25}, {"type": "fly", "value": 60}]})
	eq("fight: the turn kit from the sheet", [fkit.attacks, fkit.walk, fkit.fly, fkit.cunning, fkit.surge], [2, 25, 60, true, true])
	eq("fight: Extra Attack (2) is three attacks", Fight.turn_kit({"features": [{"name": "Extra Attack (2)"}]}, {}).attacks, 3)
	# A chip in the turn order stops its tap: Attack ▾ on the monster's row opened the row's pop-up too
	# (seen driving the DM's screen, 2026-12-09); K.on_tap alone leaves it PASS.
	var tu_chip = TurnUI.new()
	tu_chip.t = load("res://ui/themes.gd").get_theme("obsidian")
	var chip_c: Control = tu_chip._chip("Attack ▾", func(): pass)
	eq("fight: a turn-order chip keeps its tap to itself", chip_c.mouse_filter, Control.MOUSE_FILTER_STOP)
	chip_c.free()
	tu_chip.free()
	eq("fight: move left, with Dash and flying", [TurnUI.move_left({"moved": 10, "dash": 1}, fkit), TurnUI.move_left({"moved": 10, "mode": "fly"}, fkit)], [[40, 50], [50, 60]])
	eq("target: weapon reach and range", [TargetPick.attack_reach({"kind": "weapon", "notes": "Martial"}), TargetPick.attack_reach({"kind": "weapon", "notes": "Martial, Reach"}),
		TargetPick.attack_reach({"kind": "weapon", "notes": "Simple, Range (80/320)"}), TargetPick.attack_reach({"kind": "spell", "notes": "120 ft."})], [5, 10, 80, 120])
	eq("target: spells that ask and those that don't", [
		TargetPick.spell_reach({"attack": "ranged", "computed": {"range": {"origin": "Ranged", "feet": 120}, "damage": {}}}),
		TargetPick.spell_reach({"computed": {"range": {"origin": "Touch"}, "damage": {}}}),
		TargetPick.spell_reach({"healing": "1d8", "computed": {"range": {"origin": "Touch"}, "damage": null}}),
		TargetPick.spell_reach({"computed": {"range": {"origin": "Self", "aoeType": "Cone"}, "damage": {}}}),
		TargetPick.spell_reach({"computed": {"range": {"origin": "Touch"}, "damage": null}})], [120, 5, -1, -1, -1])
	# A monster's attack: advantage or disadvantage from conditions (found 2026-12-09, the live test).
	var AM = load("res://core/attack_mode.gd")
	eq("bow at a prone target 4 squares off: disadvantage", AM.mode([], [{"n": "Prone"}], 4, true, "Eri").mode, -1)
	eq("why", AM.said(AM.mode([], [{"n": "Prone"}], 4, true, "Eri")), "Disadvantage: Eri is prone, more than 5 ft. away.")
	eq("scimitar at a prone target side by side: advantage", AM.mode([], ["Prone"], 1, false, "Eri").mode, 1)
	# Down at 0 HP is Unconscious and Prone (the review, 2026-12-15): beyond 5 ft. they cancel.
	eq("bow at a downed target 4 squares off: a straight roll (Unconscious's advantage, Prone's disadvantage)", AM.mode([], ["Unconscious", "Prone"], 4, true, "Eri").mode, 0)
	eq("a sword beside a downed target: advantage", AM.mode([], ["Unconscious", "Prone"], 1, false, "Eri").mode, 1)
	eq("a poisoned goblin: disadvantage", AM.mode([{"name": "Poisoned"}], [], 1, false).mode, -1)
	eq("poisoned, at a restrained target: they cancel", AM.mode(["Poisoned"], ["Restrained"], 1, false).mode, 0)
	eq("paralyzed, side by side: advantage and a hit is a crit", [AM.mode([], ["Paralyzed"], 1, false).mode, AM.mode([], ["Paralyzed"], 1, false).crit, AM.mode([], ["Paralyzed"], 3, true).crit], [1, true, false])
	eq("invisible target: disadvantage; invisible attacker: advantage", [AM.mode([], ["Invisible"], 1, false).mode, AM.mode(["Invisible"], [], 1, false).mode], [-1, 1])
	eq("exhaustion 3: disadvantage in 2014, -6 in 2024", [AM.mode([], [], 1, false, "x", {"exhaustion": 3}).mode, AM.mode([], [], 1, false, "x", {"exhaustion": 3, "rules": "2024"}).minus], [-1, 6])
	eq("a bow with an enemy within 5 ft.: disadvantage", AM.mode([], [], 3, true, "x", {"foe_near": true}).mode, -1)
	eq("nothing: a plain roll", AM.mode([], [], 2, true).mode, 0)
	var TN = load("res://core/table_net.gd")
	eq("a new player's token: between the other players", TN._free_square({"grid": {"across": 10, "down": 8}, "tokens": [{"c": 4, "r": 4, "owner": "a"}, {"c": 6, "r": 4, "me": true}]}), Vector2i(5, 4))
	eq("no players yet: by the middle, not on the goblin", TN._free_square({"grid": {"across": 10, "down": 8}, "tokens": [{"c": 5, "r": 4, "name": "Goblin"}]}), Vector2i(4, 3))
	eq("target: squares between tokens (an ogre is 2 x 2)", [TargetPick.gap({"c": 0, "r": 0}, {"c": 1, "r": 1}), TargetPick.gap({"c": 0, "r": 0}, {"c": 3, "r": 0, "art": "ogre"})], [1, 3])
	var tcc := {"spells": [{"name": "Shield", "level": 1}, {"name": "Fire Bolt", "level": 0}], "spellSlots": {"standard": [{"level": 1, "max": 2, "used": 2}]}}
	eq("cast: can it be cast (slots spent, cantrip)", [Play.can_cast(tcc, 0), Play.can_cast(tcc, 1)], [false, true])
	# A melee monster walks into reach: around a player in the way, through a friend, never stopping on anyone.
	var ap := Fight.approach(Vector2i(0, 0), 1, Rect2i(5, 0, 1, 1), 1, [], [], 10, 10, 10)
	eq("approach: straight to the side of its target", [ap.reached, ap.path.size(), ap.path[-1]], [true, 4, Vector2i(4, 0)])
	ap = Fight.approach(Vector2i(0, 3), 1, Rect2i(5, 3, 1, 1), 1, [], [], 8, 6, 10)
	eq("approach: in a straight line when that's as short (it zigzagged up and down: a charge has to be straight)", ap.path, [Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)])
	ap = Fight.approach(Vector2i(0, 0), 1, Rect2i(5, 3, 1, 1), 1, [], [], 8, 6, 10)
	eq("approach: on a slant, a steady line, to the square beside it (not its corner)", ap.path, [Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 3)])
	ap = Fight.approach(Vector2i(0, 1), 1, Rect2i(6, 1, 1, 1), 1, [Rect2i(1, 0, 1, 3)], [Rect2i(1, 0, 1, 3)], 10, 10, 10)
	eq("approach: round a foe in the way, not through it", [ap.reached, ap.path.any(func(q): return q.x == 1 and q.y <= 2)], [true, false])
	ap = Fight.approach(Vector2i(0, 0), 1, Rect2i(3, 0, 1, 1), 1, [], [Rect2i(2, 0, 1, 1)], 10, 1, 10)
	eq("approach: through a friend, but not stopping on it", [ap.reached, ap.path.size()], [false, 1])
	ap = Fight.approach(Vector2i(0, 0), 1, Rect2i(20, 0, 1, 1), 1, [], [], 30, 10, 6)
	eq("approach: too far: as far as its speed goes", [ap.reached, ap.path.size(), ap.path[-1]], [false, 6, Vector2i(6, 0)])
	ap = Fight.approach(Vector2i(0, 0), 2, Rect2i(6, 0, 1, 1), 1, [], [], 10, 10, 10)
	eq("approach: an ogre (2 x 2) stops with its edge beside", [ap.reached, ap.path[-1]], [true, Vector2i(4, 0)])
	# Area spells (core/area.gd, the user's pick A 2026-12-07): the shape from the sheet, else the spell's words.
	var Ar = load("res://core/area.gd")
	var fbl := {"name": "Fireball", "level": 3, "school": "Evocation", "range": {"origin": "Ranged", "feet": 150, "aoeType": "Sphere", "aoeValue": 20},
		"description": "A bright streak flashes... in a 20-foot-radius sphere ... takes 8d6 fire damage on a failed save, or half as much damage on a successful one."}
	eq("area: Fireball from the sheet: a 20-ft sphere, 150 ft", [Ar.of_spell(fbl).shape, Ar.of_spell(fbl).size, Ar.of_spell(fbl).range], ["sphere", 20, 150])
	eq("area: from the words when the sheet has none", [Ar.of_spell({"range": "Self", "description": "Each creature in a 15-foot cone must make"}).shape, Ar.of_spell({"range": {"feet": 0}, "description": "A stroke of lightning forming a line 100 feet long and 5 feet wide"}).get("width", 0)], ["cone", 5])
	eq("area: Fire Bolt has none", Ar.of_spell({"range": {"feet": 120, "aoeType": null}, "description": "You hurl a mote of fire"}), {})
	var at := Vector2(10, 10)  # a grid corner
	var toks_ar := [{"c": 9, "r": 9}, {"c": 13, "r": 9}, {"c": 14, "r": 9}, {"c": 6, "r": 6}, {"c": 12, "r": 12, "size": "Large"}]
	eq("area: 20 ft from a corner: 4 squares out counts, 5 doesn't; a big token by any square", Ar.in_sphere(toks_ar, at, 20, 5, func(tk): return 2 if tk.has("size") else 1), [0, 1, 4])
	eq("area: Sculpt Spells: 1 + the spell's level, evocation only", [Ar.sculpt_max({"features": [{"name": "Sculpt Spells"}]}, fbl, 3), Ar.sculpt_max({"features": [{"name": "Sculpt Spells"}]}, fbl, 5), Ar.sculpt_max({"features": []}, fbl, 3), Ar.sculpt_max({"features": [{"name": "Sculpt Spells"}]}, {"school": "Conjuration"}, 3)], [4, 6, 0, 0])
	# Cones, lines and cubes (core/area.gd covers): a square counts when its middle is inside.
	var cone_a := {"shape": "cone", "size": 15, "at": Vector2(1, 0.5), "dir": Vector2(1, 0)}  # from a caster at (0,0), facing east
	var cone_sq := []
	for ccx in range(0, 5):
		for rry in range(-3, 4):
			if Ar.covers(cone_a, ccx, rry, 5):
				cone_sq.append(Vector2i(ccx, rry))
	eq("area: a 15-ft cone east: 1, 1 then 3 squares wide, not the caster's", cone_sq, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, -1), Vector2i(3, 0), Vector2i(3, 1)])
	var line_a := {"shape": "line", "size": 100, "width": 5, "at": Vector2(1, 0.5), "dir": Vector2(1, 0)}
	eq("area: a 100-ft line: 20 squares in a row, not beside it", [Ar.covers(line_a, 1, 0, 5), Ar.covers(line_a, 20, 0, 5), Ar.covers(line_a, 21, 0, 5), Ar.covers(line_a, 5, 1, 5)], [true, true, false, false])
	var diag_a := {"shape": "line", "size": 30, "width": 5, "at": Vector2(1, 1), "dir": Vector2(1, 1).normalized()}
	eq("area: a diagonal line takes the diagonal squares (its neighbours by a quarter at a corner: no)", [Ar.covers(diag_a, 1, 1, 5), Ar.covers(diag_a, 3, 3, 5), Ar.covers(diag_a, 2, 1, 5)], [true, true, false])
	# Rule B (2026-12-10): a line takes a square it crosses by at least a quarter (Eri's Lightning
	# Bolt went past an armour whose middle was 0.66 of a square off the line).
	var off_a := {"shape": "line", "size": 100, "width": 5, "at": Vector2(1, 0.84), "dir": Vector2(1, 0)}
	var graze_a := {"shape": "line", "size": 100, "width": 5, "at": Vector2(1, 0.7), "dir": Vector2(1, 0)}
	eq("area: a line takes a square it crosses by a third, not one it grazes by a fifth", [Ar.covers(off_a, 5, 0, 5), Ar.covers(off_a, 5, 1, 5), Ar.covers(off_a, 5, 2, 5), Ar.covers(graze_a, 5, 1, 5)], [true, true, false, false])
	eq("area: a line's share of a square", snappedf(Ar.line_share(off_a, 5, 1, 5), 0.01), 0.34)
	var bolt_toks := [{"c": 0, "r": 0}, {"c": 4, "r": 0}, {"c": 7, "r": 1}, {"c": 9, "r": 2}, {"c": 11, "r": 1, "size": "Large"}]
	eq("area: Lightning Bolt: the caster skipped, the armour a third in counts, the one beside doesn't, a Large one by its square", Ar.in_area(bolt_toks, off_a, 5, func(tk): return 2 if tk.has("size") else 1, 0), [1, 2, 4])
	# Walls and doors (core/walls.gd): a wall along x = 2 from row 0 to 3.
	var Wl = load("res://core/walls.gd")
	var wall_x := [Wl.make(Vector2i(2, 0), Vector2i(2, 3))]
	eq("walls: a step across stops, one beside it doesn't, below its end does not", [Wl.blocks(wall_x, Vector2i(1, 1), Vector2i(2, 1)), Wl.blocks(wall_x, Vector2i(1, 1), Vector2i(1, 2)), Wl.blocks(wall_x, Vector2i(1, 3), Vector2i(2, 3))], [true, false, false])
	eq("walls: no slipping diagonally past its end", [Wl.blocks(wall_x, Vector2i(1, 2), Vector2i(2, 3)), Wl.blocks(wall_x, Vector2i(1, 3), Vector2i(2, 4))], [true, false])
	var door_x := [Wl.make(Vector2i(2, 0), Vector2i(2, 1), "door"), Wl.make(Vector2i(2, 1), Vector2i(2, 3), "window")]
	var was_shut: bool = Wl.blocks(door_x, Vector2i(1, 0), Vector2i(2, 0))
	door_x[0].open = true
	eq("walls: a closed door stops, an open one doesn't, a window does", [was_shut, Wl.blocks(door_x, Vector2i(1, 0), Vector2i(2, 0)), Wl.blocks(door_x, Vector2i(1, 1), Vector2i(2, 1))], [true, false, true])
	var wrch: Dictionary = Wl.reach(wall_x, Vector2i(1, 1), 3, 10, 10)
	eq("walls: a walk of 3 goes round the end: 2 steps to (1, 3), (2, 2) is 5 away", [wrch.has(Vector2i(2, 1)), int(wrch.get(Vector2i(1, 3), -1)), wrch.has(Vector2i(2, 3)), wrch.has(Vector2i(2, 2))], [false, 2, true, false])
	var ap_w: Dictionary = Fight.approach(Vector2i(0, 1), 1, Rect2i(4, 1, 1, 1), 1, [], [], 10, 10, 10, wall_x)
	eq("walls: a monster walks round the wall's end", [ap_w.reached, ap_w.path.any(func(q): return q.y >= 3)], [true, true])
	eq("walls: the one tapped, the panel's count", [Wl.at_point(door_x, Vector2(2.1, 0.5)), Wl.at_point(door_x, Vector2(3.0, 0.5)), Wl.summary(wall_x + door_x)], [0, -1, "1 wall · 1 door (1 open) · 1 window"])
	# The strip's drawing (ui/dm_strip.gd): a door dragged along a wall splits it (the user's idea, 2026-12-10).
	var wd_sw := [Wl.make(Vector2i(11, 10), Vector2i(19, 10))]
	Wl.put_door(wd_sw, PackedVector2Array([Vector2(14.2, 10.1), Vector2(15.0, 9.9), Vector2(15.8, 10.05)]), "door")
	var wd_kinds_at := func(list): return list.map(func(w): return [w.a, w.b, w.k])
	eq("door dragged along a long wall: wall, a two-square door, wall", wd_kinds_at.call(wd_sw), [[[11, 10], [14, 10], "wall"], [[14, 10], [16, 10], "door"], [[16, 10], [19, 10], "wall"]])
	eq("the door stops a step, the wall beside it too", [Wl.blocks(wd_sw, Vector2i(14, 9), Vector2i(14, 10)), Wl.blocks(wd_sw, Vector2i(12, 9), Vector2i(12, 10))], [true, true])
	var wd_tw := [Wl.make(Vector2i(0, 0), Vector2i(0, 6))]
	Wl.put_door(wd_tw, PackedVector2Array([Vector2(0.1, 2.6)]), "door")
	eq("a tap on a wall: a door one square wide, where it was tapped", wd_kinds_at.call(wd_tw), [[[0, 0], [0, 2], "wall"], [[0, 2], [0, 3], "door"], [[0, 3], [0, 6], "wall"]])
	Wl.put_door(wd_tw, PackedVector2Array([Vector2(0.05, 2.5)]), "door")
	eq("a tap on that door: wall again, one piece", wd_kinds_at.call(wd_tw), [[[0, 0], [0, 6], "wall"]])
	eq("a tap away from any wall: nothing", Wl.put_door(wd_tw, PackedVector2Array([Vector2(3, 3)]), "door"), false)
	var wd_ow := [Wl.make(Vector2i(11, 10), Vector2i(14, 10)), Wl.make(Vector2i(14, 10), Vector2i(16, 10), "door"), Wl.make(Vector2i(16, 10), Vector2i(19, 10))]
	var wd_added: Array = Wl.add(wd_ow, Vector2(11, 10), Vector2(19, 10))
	eq("a box over a wall with a door: nothing new along it, the door kept", [wd_added.size(), wd_ow.size(), wd_ow[1].k], [0, 3, "door"])
	var wd_half_w: Array = Wl.add(wd_ow, Vector2(8, 10), Vector2(12, 10))
	eq("a wall half over one: only the new stretch", wd_kinds_at.call(wd_half_w), [[[8, 10], [11, 10], "wall"]])
	var wd_bx: PackedVector2Array = Wl.box_pts(Vector2i(11, 3), Vector2i(19, 10))
	eq("a box's corners in order; none without width", [Array(wd_bx), Wl.box_pts(Vector2i(2, 2), Vector2i(2, 5)).size()], [[Vector2(11, 3), Vector2(19, 3), Vector2(19, 10), Vector2(11, 10)], 0])
	var wd_rg: PackedVector2Array = Wl.ring_pts(Vector2(5, 5), 3.0)
	eq("a round room: pieces round the circle, about 3/4 of a square each", [wd_rg.size(), snappedf(wd_rg[0].distance_to(Vector2(5, 5)), 0.01), wd_rg[0]], [25, 3.0, Vector2(5, 2)])
	var wd_rw := []
	Wl.outline(wd_rw, wd_rg, "rm1")
	eq("its walls are the room's; a step out of it stops; from the middle you can't walk out", [wd_rw.size(), wd_rw[0].room, Wl.blocks(wd_rw, Vector2i(5, 3), Vector2i(5, 1)), Wl.reach(wd_rw, Vector2i(5, 5), 9, 20, 20).has(Vector2i(5, 9))], [25, "rm1", true, false])
	Wl.put_door(wd_rw, PackedVector2Array([Vector2(5.0, 2.05)]), "door")
	eq("a tap on a round wall: that short piece is the door, and there's a way out", [wd_rw.filter(func(w): return w.k == "door").size(), Wl.reach(wd_rw, Vector2i(5, 5), 12, 20, 20).has(Vector2i(5, 0))], [1, false])
	wd_rw.filter(func(w): return w.k == "door")[0].open = true
	eq("open, the way out goes through it", Wl.reach(wd_rw, Vector2i(5, 5), 12, 20, 20).has(Vector2i(5, 0)), true)
	var wd_ell: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(6, 0), Vector2(6, 2), Vector2(2, 2), Vector2(2, 6), Vector2(0, 6)])
	eq("a room's middle: a box's centre; an L's falls outside it, so the square inside nearest it", [Wl.middle(wd_bx), Geometry2D.is_point_in_polygon(Wl.middle(wd_ell), wd_ell)], [Vector2(15, 6.5), true])
	var wd_rms := [Wl.new_room(wd_bx), Wl.new_room(Wl.box_pts(Vector2i(13, 5), Vector2i(15, 7)))]
	eq("the room tapped: the smallest one the point is in, none outside", [Wl.room_at(wd_rms, Vector2(14, 6)), Wl.room_at(wd_rms, Vector2(12, 4)), Wl.room_at(wd_rms, Vector2(30, 4))], [1, 0, -1])
	var wd_crec := {"walls": [Wl.make(Vector2i(0, 0), Vector2i(4, 0))], "rooms": [{"id": "x1", "pts": [[0, 0], [4, 0], [4, 4]]}]}
	wd_crec.walls[0]["room"] = "x1"
	wd_crec.walls.append(Wl.make(Vector2i(9, 9), Vector2i(9, 12)))
	Wl.remove_room(wd_crec, 0)
	eq("a room taken away: its own walls go, the others stay", [wd_crec.rooms.size(), wd_crec.walls.size()], [0, 1])
	eq("rooms over the network: only well-formed ones, shown kept",
		Wl.clean_rooms([{"id": "a", "pts": [[0, 0], [2, 0], [2, 2]], "shown": true}, {"pts": [[0, 0], [1, 1]]}, {"pts": [[0, 0], ["x", 1], [2, 2]]}, "junk"]).map(func(r): return [r.id, r.shown, r.pts.size()]), [["a", true, 3]])
	eq("walls over the network keep a round room's points and its room", [Wl.clean([{"a": [5.38, 2.01], "b": [6.1, 2.2], "room": "rm1"}])[0].a, Wl.clean([{"a": [5.38, 2.01], "b": [6.1, 2.2], "room": "rm1"}])[0].room], [[5.38, 2.01], "rm1"])
	eq("the strip's count with rooms", Wl.summary(wd_sw, wd_rms), "2 walls · 2 rooms · 1 door (closed)")
	# Merging rooms (the user's tool, 2026-12-10): the walls inside go, cut exactly where they cross.
	var mg_len := func(ws: Array) -> float:
		var t := 0.0
		for w in ws:
			t += Wl.a_of(w).distance_to(Wl.b_of(w))
		return snappedf(t, 0.01)
	var mg_ends_meet := func(ws: Array) -> bool:
		for w in ws:
			for mg_e in [Wl.a_of(w), Wl.b_of(w)]:
				var n := 0
				for x in ws:
					if not is_same(x, w) and (Wl.a_of(x).distance_to(mg_e) < 0.02 or Wl.b_of(x).distance_to(mg_e) < 0.02):
						n += 1
				if n == 0:
					return false
		return true
	var mg_room := func(rec: Dictionary, pts: PackedVector2Array, id: String) -> void:
		var r: Dictionary = Wl.new_room(pts)
		r.id = id
		Wl.outline(rec.walls, pts, id)
		rec.rooms.append(r)
	var mg_rec := {"walls": [], "rooms": []}
	mg_room.call(mg_rec, Wl.box_pts(Vector2i(0, 0), Vector2i(4, 4)), "ra")
	mg_room.call(mg_rec, Wl.box_pts(Vector2i(2, 2), Vector2i(6, 6)), "rb")
	Wl.put_door(mg_rec.walls, PackedVector2Array([Vector2(1.5, 0)]), "door")
	eq("merge: a tap where two rooms overlap picks both; in one room alone, only that one", [Wl.merge_at(mg_rec.rooms, Vector2(3, 3)), Wl.merge_at(mg_rec.rooms, Vector2(1, 1))], [["ra", "rb"], ["ra"]])
	eq("merge: before, a wall between the overlap and the rest", Wl.blocks(mg_rec.walls, Vector2i(3, 3), Vector2i(4, 3)), true)
	eq("merge: done", Wl.merge(mg_rec, ["ra", "rb"]), "")
	eq("merged: one room round both (8 corners, 28 squares), walls only round the outside (24 long, no gaps), the door kept, all the room's",
		[mg_rec.rooms.size(), mg_rec.rooms[0].id, mg_rec.rooms[0].pts.size(), absf(Wl._area(Wl.pts_of(mg_rec.rooms[0]))), mg_len.call(mg_rec.walls), mg_ends_meet.call(mg_rec.walls), mg_rec.walls.filter(func(w): return w.k == "door").size(), mg_rec.walls.all(func(w): return w.get("room", "") == "ra")],
		[1, "ra", 8, 28.0, 24.0, true, 1, true])
	eq("merged: the overlap and the rest are one room, the outside still walled", [Wl.blocks(mg_rec.walls, Vector2i(3, 3), Vector2i(4, 3)), Wl.blocks(mg_rec.walls, Vector2i(5, 5), Vector2i(6, 5))], [false, true])
	var mg_s := {"walls": [], "rooms": []}
	mg_room.call(mg_s, Wl.box_pts(Vector2i(0, 0), Vector2i(3, 3)), "sa")
	mg_room.call(mg_s, Wl.box_pts(Vector2i(3, 0), Vector2i(6, 3)), "sb")
	eq("merge side by side: a tap on the wall between picks both", Wl.merge_at(mg_s.rooms, Vector2(3.1, 1.5)), ["sa", "sb"])
	eq("merge side by side: the wall between goes", [Wl.merge(mg_s, ["sa", "sb"]), Wl.blocks(mg_s.walls, Vector2i(2, 1), Vector2i(3, 1)), absf(Wl._area(Wl.pts_of(mg_s.rooms[0]))), mg_len.call(mg_s.walls), mg_ends_meet.call(mg_s.walls)], ["", false, 18.0, 18.0, true])
	var mg_t := {"walls": [], "rooms": []}
	mg_room.call(mg_t, Wl.box_pts(Vector2i(0, 4), Vector2i(6, 6)), "tb")
	mg_room.call(mg_t, Wl.ring_pts(Vector2(7, 5), 2.5), "tr")
	eq("merge a box into a round room: the walls meet where they cross (no gap), the way between open, no way out",
		[Wl.merge(mg_t, Wl.merge_at(mg_t.rooms, Vector2(5.5, 5))), mg_t.rooms.size(), mg_ends_meet.call(mg_t.walls), Wl.blocks(mg_t.walls, Vector2i(5, 4), Vector2i(6, 4)), Wl.reach(mg_t.walls, Vector2i(1, 4), 40, 20, 20).has(Vector2i(7, 5)), Wl.reach(mg_t.walls, Vector2i(1, 4), 40, 20, 20).has(Vector2i(7, 0))],
		["", 1, true, false, true, false])
	var mg_far := {"walls": [], "rooms": []}
	mg_room.call(mg_far, Wl.box_pts(Vector2i(0, 0), Vector2i(2, 2)), "fa")
	mg_room.call(mg_far, Wl.box_pts(Vector2i(5, 5), Vector2i(7, 7)), "fb")
	eq("merge rooms that don't meet: no, and nothing changes", [Wl.merge(mg_far, ["fa", "fb"]) != "", mg_far.rooms.size(), mg_far.walls.size()], [true, 2, 8])
	var mg_ch := {"walls": [], "rooms": []}
	mg_room.call(mg_ch, Wl.box_pts(Vector2i(0, 0), Vector2i(2, 2)), "ca")
	mg_room.call(mg_ch, Wl.box_pts(Vector2i(4, 0), Vector2i(6, 2)), "cc")
	mg_room.call(mg_ch, Wl.box_pts(Vector2i(1, 0), Vector2i(5, 2)), "cb")
	eq("merge three in a chain (the first two don't meet; the third joins them)", [Wl.merge(mg_ch, ["ca", "cc", "cb"]), mg_ch.rooms.size(), absf(Wl._area(Wl.pts_of(mg_ch.rooms[0]))), mg_len.call(mg_ch.walls), mg_ends_meet.call(mg_ch.walls)], ["", 1, 12.0, 16.0, true])
	# A room inside a room stays its own (the user: "wanting it to be a seperate fog of war reveal").
	var mg_in := {"walls": [], "rooms": []}
	mg_room.call(mg_in, Wl.box_pts(Vector2i(0, 0), Vector2i(10, 10)), "big")
	mg_room.call(mg_in, Wl.box_pts(Vector2i(2, 2), Vector2i(4, 4)), "closet")
	eq("a tap in a room inside a room: only the big one (nothing to merge)", Wl.merge_at(mg_in.rooms, Vector2(3, 3)), ["big"])
	eq("a room inside a room: its own; the big one sees it as a hole (the closet isn't the big room's area)",
		[Wl.room_at(mg_in.rooms, Vector2(3, 3)), Wl.inner_rooms(mg_in.rooms, 0), Wl.in_area(mg_in.rooms, 0, Vector2(3, 3)), Wl.in_area(mg_in.rooms, 0, Vector2(6, 6)), Wl.in_area(mg_in.rooms, 1, Vector2(3, 3))],
		[1, [1], false, true, true])
	var mg_er := {"walls": [], "rooms": []}
	mg_room.call(mg_er, Wl.box_pts(Vector2i(0, 0), Vector2i(4, 4)), "e1")
	mg_er.walls.remove_at(0)
	eq("a wall erased from a room (an archway): the room stays", [snappedf(Wl.walled_share(mg_er.walls, Wl.pts_of(mg_er.rooms[0])), 0.01), Wl.drop_open_rooms(mg_er), mg_er.rooms.size()], [0.75, 0, 1])
	mg_er.walls.remove_at(0)
	mg_er.walls.remove_at(0)
	eq("three of its four walls erased: the room goes (no tint left)", [Wl.drop_open_rooms(mg_er), mg_er.rooms.size()], [1, 0])
	# Rooms merged in a ring round a yard: the yard stays out of the room (a hole).
	var mg_yd := {"walls": [], "rooms": []}
	mg_room.call(mg_yd, Wl.box_pts(Vector2i(0, 0), Vector2i(6, 2)), "y1")
	mg_room.call(mg_yd, Wl.box_pts(Vector2i(0, 4), Vector2i(6, 6)), "y2")
	mg_room.call(mg_yd, Wl.box_pts(Vector2i(0, 0), Vector2i(2, 6)), "y3")
	mg_room.call(mg_yd, Wl.box_pts(Vector2i(4, 0), Vector2i(6, 6)), "y4")
	var mg_ydr: String = Wl.merge(mg_yd, ["y1", "y2", "y3", "y4"])
	var mg_y0: Dictionary = mg_yd.rooms[0] if mg_yd.rooms.size() else {}
	eq("a ring of rooms merged: one room with the yard as a hole; the yard isn't in it, its walls stay, the middle isn't in the yard",
		[mg_ydr, mg_yd.rooms.size(), Wl.holes_of(mg_y0).size(), snappedf(absf(Wl._area(Wl.holes_of(mg_y0)[0])), 0.01) if Wl.holes_of(mg_y0).size() else 0.0, Wl.in_room(mg_y0, Vector2(3, 3)), Wl.in_room(mg_y0, Vector2(1, 1)), Wl.room_at(mg_yd.rooms, Vector2(3, 3)), Wl.blocks(mg_yd.walls, Vector2i(2, 2), Vector2i(1, 2)), Geometry2D.is_point_in_polygon(Wl.middle(Wl.pts_of(mg_y0), Wl.holes_of(mg_y0)), Wl.holes_of(mg_y0)[0]) if Wl.holes_of(mg_y0).size() else true],
		["", 1, 1, 4.0, false, true, -1, true, false])
	eq("a room's holes go over the network", Wl.holes_of(Wl.clean_rooms(mg_yd.rooms)[0]).size(), 1)
	# Walls with no room (drawn bit by bit): a tap where two shapes overlap merges them too.
	var mg_nr := []
	for mg_e2 in [[Vector2(0, 0), Vector2(4, 0)], [Vector2(4, 0), Vector2(4, 4)], [Vector2(4, 4), Vector2(0, 4)], [Vector2(0, 4), Vector2(0, 0)], [Vector2(2, 2), Vector2(6, 2)], [Vector2(6, 2), Vector2(6, 6)], [Vector2(6, 6), Vector2(2, 6)], [Vector2(2, 6), Vector2(2, 2)]]:
		Wl.add(mg_nr, mg_e2[0], mg_e2[1])
	var mg_lone := []
	for mg_e3 in [[Vector2(10, 10), Vector2(13, 10)], [Vector2(13, 10), Vector2(13, 13)], [Vector2(13, 13), Vector2(10, 13)], [Vector2(10, 13), Vector2(10, 10)]]:
		Wl.add(mg_lone, mg_e3[0], mg_e3[1])
	eq("no rooms: a tap where two shapes overlap takes the walls inside (24 long round the outside, no gaps); a lone shape: nothing",
		[Wl.merge_area(mg_nr, Vector2i(3, 3), 20, 20) > 0, Wl.blocks(mg_nr, Vector2i(3, 3), Vector2i(4, 3)), Wl.blocks(mg_nr, Vector2i(5, 5), Vector2i(6, 5)), mg_len.call(mg_nr), mg_ends_meet.call(mg_nr), Wl.merge_area(mg_lone, Vector2i(11, 11), 20, 20), mg_lone.size()],
		[true, false, true, 24.0, true, 0, 4])
	# Snap off (the user's S1): boxes and doors anywhere; Handles and loose ends (H1, H3).
	eq("a box anywhere (snap off); none without width", [Array(Wl.box_pts(Vector2(1.25, 2.5), Vector2(3.4, 4.05))), Wl.box_pts(Vector2(1, 1), Vector2(1.02, 5)).size()], [[Vector2(1.25, 2.5), Vector2(3.4, 2.5), Vector2(3.4, 4.05), Vector2(1.25, 4.05)], 0])
	var sn_w := [Wl.make(Vector2(0, 0), Vector2(5, 0))]
	Wl.put_door(sn_w, PackedVector2Array([Vector2(1.3, 0.05), Vector2(2.7, -0.05)]), "door", false)
	eq("snap off: a door dragged goes where the finger went, not to whole squares", sn_w.filter(func(w): return w.k == "door").map(func(w): return [w.a, w.b]), [[[1.3, 0], [2.7, 0]]])
	var sn_box := []
	Wl.outline(sn_box, Wl.box_pts(Vector2i(0, 0), Vector2i(3, 3)), "")
	var sn_t := [Wl.make(Vector2(0, 0), Vector2(6, 0)), Wl.make(Vector2(3, 0), Vector2(3, 4))]
	eq("loose ends: a box has none; a lone wall two; a wall ending on another (a T) only its far end and the other's two",
		[Wl.loose(sn_box), Wl.loose([Wl.make(Vector2(0, 0), Vector2(2, 0))]).size(), Wl.loose(sn_t).size(), Wl.loose(sn_t).has(Vector2(3, 0))], [[], 2, 3, false])
	eq("the wall end near a point (none too far, none of the walls skipped)", [Wl.end_near(sn_box, Vector2(3.1, 2.9), 0.3), is_nan(Wl.end_near(sn_box, Vector2(1.5, 1.5), 0.3).x), is_nan(Wl.end_near(sn_box, Vector2(3.1, 2.9), 0.3, sn_box).x)], [Vector2(3, 3), true, true])
	# Fog of war (the user, 2026-12-10: a Reveal button in each room's middle; a room inside a room is its own reveal).
	var fg_rec := {"walls": [], "rooms": [], "fog": true}
	mg_room.call(fg_rec, Wl.box_pts(Vector2i(0, 0), Vector2i(10, 10)), "big")
	mg_room.call(fg_rec, Wl.box_pts(Vector2i(2, 2), Vector2i(4, 4)), "closet")
	var fg_seen := func(at: Vector2) -> bool:
		return Wl.fog_seen(Wl.fog_image(fg_rec, Vector2(-1, -1), Vector2(12, 12)), Vector2(-1, -1), Vector2(12, 12), at)
	var fg_a := [fg_seen.call(Vector2(6, 6)), fg_seen.call(Vector2(3, 3))]
	Wl.reveal(fg_rec, 0, true)
	var fg_b := [fg_seen.call(Vector2(6, 6)), fg_seen.call(Vector2(3, 3)), fg_seen.call(Vector2(11, 11)), fg_seen.call(Vector2(9.9, 0.1))]
	Wl.reveal(fg_rec, 1, true)
	var fg_c: bool = fg_seen.call(Vector2(3, 3))
	Wl.reveal_all(fg_rec, false)
	eq("fog: the rooms hidden at first; the big room revealed, its closet still hidden; outside the rooms always seen; the closet revealed too; all hidden again",
		[fg_a, fg_b, fg_c, fg_seen.call(Vector2(6, 6)), Wl.fog_on(fg_rec), Wl.fog_on({})], [[false, false], [true, false, true, true], true, false, true, false])
	var fg_dup := [Wl.new_room(Wl.box_pts(Vector2(0, 0), Vector2(6, 5))), Wl.new_room(Wl.box_pts(Vector2(0.3, 0), Vector2(6, 5.2))), Wl.new_room(Wl.box_pts(Vector2(1, 1), Vector2(3, 3))), Wl.new_room(Wl.box_pts(Vector2(8, 0), Vector2(10, 2)))]
	eq("fog: a room drawn again over another (walls moved a little) shares its button; a closet in it and a room beside it don't",
		[Wl.room_groups(fg_dup), Wl.same_room(Wl.pts_of(fg_dup[0]), Wl.pts_of(fg_dup[2]))], [[[0, 1], [2], [3]], false])
	var fg_two := {"rooms": [fg_dup[0], fg_dup[1]], "fog": true}
	fg_two.rooms[0]["shown"] = true
	eq("fog: where two rooms overlap, the revealed one wins", Wl.fog_seen(Wl.fog_image(fg_two, Vector2.ZERO, Vector2(10, 10)), Vector2.ZERO, Vector2(10, 10), Vector2(3, 2.5)), true)
	var fg_area := func(polys: Array) -> float:
		var sum := 0.0
		for q in polys:
			sum += absf(Wl._area(q))
		return snappedf(sum, 0.1)
	eq("fog: the tint's polygons cut round a room inside a room and round a yard (no holes left to fill)",
		[fg_area.call(Wl.area_polys(fg_rec.rooms, 0)), fg_area.call(Wl.area_polys(fg_rec.rooms, 1)), fg_area.call(Wl.area_polys(mg_yd.rooms, 0)), Wl.area_polys(fg_rec.rooms, 0).all(func(q): return Geometry2D.triangulate_polygon(q).size() > 0)],
		[96.0, 4.0, 32.0, true])
	var fg_mid: Vector2 = Wl.middle(Wl.pts_of(fg_rec.rooms[0]), [Wl.pts_of(fg_rec.rooms[1])])
	eq("fog: the big room's button sits well away from its closet's (the roomiest spot); a box's stays in its centre",
		[Rect2(2, 2, 2, 2).grow(1.5).has_point(fg_mid), Geometry2D.is_point_in_polygon(fg_mid, Wl.pts_of(fg_rec.rooms[0])), Wl.middle(Wl.pts_of(fg_rec.rooms[1]))], [false, true, Vector2(3, 3)])
	eq("fog: a revealed room stays revealed over the network", Wl.clean_rooms([{"id": "a", "pts": [[0, 0], [2, 0], [2, 2]], "shown": true}])[0].shown, true)
	# Light (the user, 2026-12-10: light stops at walls; darkvision is each player's own, "a player that does not have dark vision (humans) won't have this, it will be black").
	var lt_w := []
	Wl.outline(lt_w, Wl.box_pts(Vector2i(0, 0), Vector2i(10, 10)), "")
	lt_w.append(Wl.make(Vector2(5, 0), Vector2(5, 6)))
	var lt_torch := [{"at": Vector2(2.5, 2.5), "bright": 4.0, "dim": 8.0}]
	var lt_at := func(walls: Array, base: String, lights: Array, seers: Array, p: Vector2) -> int:
		var a := Vector2(-1, -1)
		var b := Vector2(12, 12)
		return Wl.light_at(Wl.light_image(walls, base, lights, a, b), a, b, p, Wl.sight_image(walls, seers, a, b))
	eq("light: a torch's bright and dim; behind a wall dark; past the wall's end dim; outside the room dark",
		[lt_at.call(lt_w, "dark", lt_torch, [], Vector2(2.5, 5.5)), lt_at.call(lt_w, "dark", lt_torch, [], Vector2(2.5, 9.5)), lt_at.call(lt_w, "dark", lt_torch, [], Vector2(7.5, 2.5)),
		lt_at.call(lt_w, "dark", lt_torch, [], Vector2(6.5, 9.0)), lt_at.call(lt_w, "dark", lt_torch, [], Vector2(11, 2.5))], [Wl.BRIGHT, Wl.DIM, Wl.DARK, Wl.DIM, Wl.DARK])
	var lt_win := lt_w.duplicate(true)
	lt_win[-1].k = "window"
	var lt_door := lt_w.duplicate(true)
	lt_door[-1].k = "door"
	var lt_open := lt_door.duplicate(true)
	lt_open[-1].open = true
	eq("light: through a window and an open door, not a closed door",
		[lt_at.call(lt_win, "dark", lt_torch, [], Vector2(7.5, 2.5)), lt_at.call(lt_door, "dark", lt_torch, [], Vector2(7.5, 2.5)), lt_at.call(lt_open, "dark", lt_torch, [], Vector2(7.5, 2.5))], [Wl.DIM, Wl.DARK, Wl.DIM])
	var lt_dv := [{"at": Vector2(8.5, 2.5), "range": 3.0}]
	eq("light: darkvision sees the dark in grey, only on its own screen and not through a wall; a torch's light wins over it",
		[lt_at.call(lt_w, "dark", lt_torch, lt_dv, Vector2(7.5, 2.5)), lt_at.call(lt_w, "dark", lt_torch, [], Vector2(7.5, 2.5)), lt_at.call(lt_w, "dark", [], lt_dv, Vector2(4.5, 2.5)), lt_at.call(lt_w, "dark", lt_torch, [{"at": Vector2(2.5, 6.5), "range": 3.0}], Vector2(2.5, 5.5))],
		[Wl.GREY, Wl.DARK, Wl.DARK, Wl.BRIGHT])
	eq("light: a dim place is dim outside the lights; daylight has no picture (all bright)",
		[lt_at.call(lt_w, "dim", lt_torch, [], Vector2(11, 2.5)), lt_at.call(lt_w, "dim", lt_torch, [], Vector2(2.5, 3.5)), Wl.light_image(lt_w, "day", lt_torch, Vector2.ZERO, Vector2(10, 10)) == null, lt_at.call(lt_w, "day", [], [], Vector2(7.5, 2.5))], [Wl.DIM, Wl.BRIGHT, true, Wl.BRIGHT])
	var lt_box := []
	Wl.outline(lt_box, Wl.box_pts(Vector2i(0, 0), Vector2i(3, 3)), "")
	eq("light: a look with no walls is a circle; in a closed box, the box",
		[snappedf(absf(Wl._area(Wl.sight_poly([], Vector2.ZERO, 2.0))), 0.1), snappedf(absf(Wl._area(Wl.sight_poly(lt_box, Vector2(1.5, 1.5), 10.0))), 0.1), Wl.sight_poly(lt_box, Vector2(1.5, 1.5), 0.0).size()], [12.6, 9.0, 0])
	# The player's Light button lists the lights in their gear (the user, 2026-12-10: "the player's
	# light source should be based on their carried gear").
	var lt_ch := {"items": [{"name": "Backpack", "isContainer": true, "quantity": 1}, {"name": "Torch", "quantity": 10.0}, {"name": "Torch", "quantity": 2},
		{"name": "Lantern, Hooded", "quantity": 1}, {"name": "Oil (flask)", "quantity": 3}, {"name": "Lamp oil", "quantity": 1}, {"name": "Clamp", "quantity": 1},
		{"name": "Candles", "quantity": 0}, {"name": "Lamp", "quantity": 1}], "spells": [{"name": "Eldritch Blast"}, {"name": "Light"}]}
	eq("light: the gear's torches (both lines), lantern and lamp, and the Light cantrip; not oil, a clamp, none left, a pack",
		Wl.gear_lights(lt_ch).map(func(g): return [g.k, g.name, g.n]), [["torch", "Torch", 12], ["lantern", "Lantern, Hooded", 1], ["hood", "Lantern, Hooded, hood down", 0], ["lamp", "Lamp", 1], ["light", "Light (cantrip)", 0]])
	var lt_fade := Image.create_from_data(30, 1, false, Image.FORMAT_L8, PackedByteArray(range(30).map(func(_i): return 255)))
	Wl.fade_sight(lt_fade, Vector2.ZERO, Vector2(30, 1), Vector2(0.5, 0.5), 2.0, 12.0)
	eq("darkvision by the rules' range: clear to 10 ft, half by 35 ft, none past 60; the way read from the map, by the rules unless short",
		[lt_fade.get_pixel(1, 0).r8, lt_fade.get_pixel(7, 0).r8 in range(120, 135), lt_fade.get_pixel(12, 0).r8, Wl.dv_mode({}), Wl.dv_mode({"dv": "short"}), Wl.dv_mode({"dv": "x"})], [255, true, 0, "rules", "short", "rules"])
	eq("light: no gear, no lights; the kinds all have sizes", [Wl.gear_lights({}), Wl.LIGHTS.lamp, Wl.LIGHTS.spell, Wl.token_light({"light": "spell"})], [[], [15, 45], [20, 40], "spell"])
	eq("area: Thunderwave's 15-ft cube touches the caster on the side asked, never over them", [Ar.cube_beside(Vector2i(5, 5), 1, 3, Vector2(6, 4)), Ar.cube_beside(Vector2i(5, 5), 1, 3, Vector2(1, 4))], [Rect2(6, 4, 3, 3), Rect2(2, 4, 3, 3)])
	var back_a: Dictionary = Ar.from_entry(Ar.to_entry(cone_a))
	eq("area: a cone as plain numbers and back (the history)", [back_a.shape, back_a.at, back_a.dir], ["cone", Vector2(1, 0.5), Vector2(1, 0)])
	# The DM's card for a player's damage (ui/hit_card.gd player_attack): the monster's save and defences.
	var MonS = load("res://core/monsters.gd")
	eq("monster save: its stat block's, else the ability's modifier", [MonS.save_bonus({"saves": "CON +6, INT +8, WIS +6", "abilities": [21, 9, 15, 18, 15, 18]}, "wis"), MonS.save_bonus({"abilities": [11, 12, 12, 10, 10, 10]}, "dex"), MonS.save_bonus({"abilities": [7, 15, 9, 8, 7, 8]}, "wis")], [6, 1, -2])
	eq("monster defences: immune, resists, vulnerable, none", [MonS.after_defences({"immune": "fire"}, 9, "fire"), MonS.after_defences({"resist": "lightning, thunder, bludgeoning, piercing, and slashing from nonmagical weapons"}, 9, "thunder"), MonS.after_defences({"vulnerable": "fire"}, 9, "Fire"), MonS.after_defences({"resist": "cold"}, 9, "fire")], [[0, "immune to fire"], [4, "resists thunder"], [18, "vulnerable to fire"], [9, ""]])
	eq("monster defences: resistant and vulnerable: halved, then doubled", MonS.after_defences({"resist": "fire", "vulnerable": "fire"}, 21, "fire"), [20, "resists fire, then vulnerable to fire"])
	eq("monster defences: a weapon's slashing against 'from nonmagical weapons' is the DM's call", MonS.after_defences({"resist": "lightning, thunder, bludgeoning, piercing, and slashing from nonmagical weapons"}, 9, "slashing"), [9, ""])
	ap = Fight.approach(Vector2i(0, 0), 1, Rect2i(4, 0, 1, 1), 1, [], [Rect2i(1, 0, 1, 1)], 10, 1, 10)
	eq("approach: passes through a friend in a corridor", [ap.reached, ap.path], [true, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]])
	eq("approach: already in reach: no step", Fight.approach(Vector2i(0, 0), 1, Rect2i(1, 1, 1, 1), 1, [], [], 0, 0, 6).path.size(), 0)
	var lh_t := {"name": "Longsword", "roll": 17, "ms": 1000, "turn": "f1:2:eri"}
	eq("damage goes with its to-hit: 30 s later; 3 minutes later on the same turn; not on the next turn; not another weapon",
		[Sheet.hit_goes_with(lh_t, "Longsword", 31000, ""), Sheet.hit_goes_with(lh_t, "Longsword", 181000, "f1:2:eri"),
		Sheet.hit_goes_with(lh_t, "Longsword", 181000, "f1:3:eri"), Sheet.hit_goes_with(lh_t, "Dagger", 2000, "f1:2:eri")], [true, true, false, false])
	eq("damage goes with its to-hit: out of a fight, 90 s at most; nothing rolled yet",
		[Sheet.hit_goes_with({"name": "Longsword", "ms": 1000, "turn": ""}, "Longsword", 92000, ""), Sheet.hit_goes_with({}, "Longsword", 1000, "")], [false, false])
	var TP = load("res://ui/target_pick.gd")
	eq("an attack's furthest reach: a longbow's long range, a dagger's thrown range, melee, a reach weapon",
		[TP.attack_reach_max({"notes": "Ammunition, Range (150/600), Heavy"}), TP.attack_reach_max({"notes": "Finesse, Light, Thrown, Range (20/60)"}), TP.attack_reach_max({"notes": "Versatile"}), TP.attack_reach_max({"notes": "Heavy, Reach, Two-Handed"})], [600, 60, 5, 10])
	eq("out of reach, said: a sword's square, a reach weapon's two, a bow's feet", [TP.reach_words(5), TP.reach_words(10), TP.reach_words(600), TP.reach_words(120)], ["1 square", "2 squares", "600 ft", "120 ft"])
	var me_t := {"c": 2, "r": 2}
	eq("the last target still in reach: beside me for a sword, 3 squares off for a sword, 3 squares off for a bow, beside a Large ogre",
		[TP.reaches(me_t, {"c": 3, "r": 3}, 5), TP.reaches(me_t, {"c": 5, "r": 2}, 5), TP.reaches(me_t, {"c": 5, "r": 2}, 600), TP.reaches(me_t, {"c": 3, "r": 1, "size": "L"}, 5)], [true, false, true, true])
	var tpad = RollPad.new().setup({}, "Initiative", "total", 0)
	eq("roll pad: a total (the DM typing initiative) takes 1 to 99", [tpad.lo, tpad.hi], [1, 99])
	tpad.free()
	eq("roll pad: dice ranges", [RollPad.dice_range("d20"), RollPad.dice_range("2d6"), RollPad.dice_range("1d8 + 1d4")], [Vector2i(1, 20), Vector2i(2, 12), Vector2i(2, 12)])
	# Closed with a number typed in: it goes, as OK sends it; closed empty, or a number the dice can't
	# show: Cancel (the user, 2026-12-17: type it in, "then close the pad, with the number having been sent").
	var pads_got := []
	for typed in ["7", "", "1"]:
		var cpad = RollPad.new().setup({}, "Longsword damage", "2d6", 3)
		cpad.done.connect(func(r): pads_got.append(r))
		for ch_k in typed:
			cpad._press(ch_k)
		cpad._close()  # (it frees itself)
	eq("roll pad closed: 7 typed → sent (7 + 3); empty → cancel; 1 on 2d6 → cancel", pads_got, [{"n": 7, "total": 10}, {"cancel": true}, {"cancel": true}])
	var spad = RollPad.new().setup({}, "Dexterity save", "d20", 2)
	var spad_l: Array = spad.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	eq("roll pad: Send (the messenger's icon), not OK", ["Send" in spad_l, "OK" in spad_l, "Roll it for me instead" in spad_l], [true, false, true])
	spad.free()
	var dpad = RollPad.new().setup({}, "Eri's DEX save", "d20", 2, "", "Eri")
	eq("roll pad: the DM typing a player's number has no \"Roll it for me\"", dpad.find_children("*", "Label", true, false).any(func(l): return str(l.text) == "Roll it for me instead"), false)
	dpad.free()

	# Attacks on the map (ui/fx/attack_fx.gd, the user's pick B, 2026-12-09): the weapon by its name.
	var AF = load("res://ui/fx/attack_fx.gd")
	eq("attack effects: by the weapon's name", [AF.kind_of("Longbow", "piercing", true), AF.kind_of("Light Crossbow", "piercing", true), AF.kind_of("Sling", "bludgeoning", true),
		AF.kind_of("Greataxe", "slashing", false), AF.kind_of("Longsword", "slashing", false), AF.kind_of("Mace", "bludgeoning", false), AF.kind_of("Quarterstaff", "bludgeoning", false),
		AF.kind_of("Rapier", "piercing", false), AF.kind_of("Claws", "slashing", false), AF.kind_of("Bite", "piercing", false), AF.kind_of("Scimitar", "slashing", false),
		AF.kind_of("Magic Missile", "force", true, true), AF.kind_of("Fire Bolt", "fire", true, true), AF.kind_of("Spiritual Weapon", "force", false)],
		["arrow", "bolt", "stone", "axe", "sword", "mace", "staff", "rapier", "claw", "bite", "sword", "missiles", "spell", "sword"])
	eq("thrown when out of reach; a sword far off a plain shot; by damage type when the name says nothing",
		[AF.kind_of("Handaxe", "slashing", true), AF.kind_of("Javelin", "piercing", true), AF.kind_of("Dagger", "piercing", true), AF.kind_of("Longsword", "slashing", true), AF.kind_of("Scratch", "piercing", false)],
		["throw_axe", "throw_spear", "throw_dagger", "shot", "rapier"])
	var a_tk := {"id": "a", "c": 2, "r": 5}
	var pl: Dictionary = AF.start({"id": "x", "attack": "Longsword", "type": "slashing", "how": "miss"}, a_tk, {"id": "b", "c": 3, "r": 5})
	pl.t0 = Time.get_ticks_msec() - int(float(pl.hit_t) * 1000.0)
	eq("a missed swing: the target leans back, away from it", AF.offset([pl], "b").x > 0.15, true)
	var ps: Dictionary = AF.start({"id": "y", "attack": "Sacred Flame", "type": "radiant", "how": "save", "spell": true}, a_tk, {"id": "c", "c": 9, "r": 5})
	ps.t0 = Time.get_ticks_msec() - int(float(ps.hit_t) * 1000.0)
	var off: Vector2 = AF.offset([ps], "c")
	eq("a DEX save made: it steps aside, across the shot", [absf(off.y) > 0.4, absf(off.x) < 0.01], [true, true])
	eq("its glow: the damage's colour; a plain weapon none", [ps.glow, pl.glow], ["radiant", ""])
	ps.t0 = Time.get_ticks_msec() - int((float(ps.life) + 0.1) * 1000.0)
	eq("done after its life, and back in place", [AF.done(ps), AF.offset([ps], "c").length() < 0.001], [true, true])
	# The DM's token update: only what the DM changed (Antigravity's review, 2026-12-11): a player's
	# torch or HP that reached the host meanwhile aren't put back by the DM's older copy.
	var TN2 = load("res://core/table_net.gd")
	var seen := {"id": "p1", "name": "Eri", "c": 2, "r": 3, "light": "", "hp": 20}
	eq("DM drags Eri: only where she stands goes", TN2.dm_send(seen, {"id": "p1", "name": "Eri", "c": 5, "r": 3, "light": "", "hp": 20}), {"id": "p1", "c": 5, "r": 3})
	eq("DM's Light tool on her: the light goes too", TN2.dm_send(seen, {"id": "p1", "name": "Eri", "c": 2, "r": 3, "light": "torch", "hp": 20}), {"id": "p1", "c": 2, "r": 3, "light": "torch"})
	eq("a light taken away: said as none", TN2.dm_send({"id": "m", "c": 1, "r": 1, "light": "torch"}, {"id": "m", "c": 1, "r": 1}), {"id": "m", "c": 1, "r": 1, "light": ""})
	eq("a new token: whole", TN2.dm_send(null, {"id": "g", "name": "Goblin", "c": 1, "r": 1}), {"id": "g", "name": "Goblin", "c": 1, "r": 1})
	print("%d passed, %d failed" % [pass_n, fail_n])
	# The test character's agent folder (the chat log core/agent_desk.gd keeps).
	for tid in ["agent-test"]:
		var dir := ProjectSettings.globalize_path("user://agent_files/" + tid)
		var da := DirAccess.open(dir)
		if da:
			da.include_hidden = true
			for f in da.get_files():
				DirAccess.remove_absolute(dir.path_join(f))
			DirAccess.remove_absolute(dir)
	quit(1 if fail_n > 0 else 0)
