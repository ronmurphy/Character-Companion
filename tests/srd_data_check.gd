# Checks the SRD spell data fixes in data/srd_spells.json (built by tools/srd_spells.py):
# the 24 wrongly tagged 2024 attacks, real attack spells preserved, fixed saves/damage/areas/healing,
# damageWhen ("later" and "special"), and baseline spells (Fire Bolt, Guiding Bolt, Fireball) unchanged.
#   godot --headless --path . -s res://tests/srd_data_check.gd
extends SceneTree

var passed := 0
var failed := 0

func check(what: String, ok: bool, got = "") -> void:
	if ok:
		passed += 1
		print("PASS ", what)
	else:
		failed += 1
		print("FAIL ", what, "  got=", got)

func _sp(d: Dictionary, rules: String, key: String) -> Dictionary:
	return d.get(rules, {}).get(key, {})

func _init() -> void:
	var txt := FileAccess.get_file_as_string("res://data/srd_spells.json")
	var parsed = JSON.parse_string(txt)
	check("srd_spells.json parses as Dictionary", parsed is Dictionary)
	if not (parsed is Dictionary):
		print("%d passed, %d failed" % [passed, failed])
		quit(1)
		return
	var d: Dictionary = parsed

	check("2014 spell count is 319", d.get("2014", {}).size() == 319, d.get("2014", {}).size())
	check("2024 spell count is 339", d.get("2024", {}).size() == 339, d.get("2024", {}).size())

	# 1. The 24 spells in 2024 that had bogus attack: "ranged" must now have attack == null.
	var no_atk_2024 := [
		"bane", "bestow curse", "bless", "blur", "dispel evil and good", "faerie fire",
		"fire shield", "foresight", "heat metal", "hex", "holy aura", "hunter's mark",
		"invisibility", "irresistible dance", "magic circle", "magic weapon", "mirror image",
		"mislead", "phantasmal killer", "protection from evil and good", "ray of enfeeblement",
		"sanctuary", "shining smite", "vicious mockery",
	]
	var bad_no_atk := []
	for k in no_atk_2024:
		var sp := _sp(d, "2024", k)
		if sp.is_empty() or sp.get("attack") != null:
			bad_no_atk.append("%s=%s" % [k, sp.get("attack")])
	check("24 non-attack 2024 spells have attack == null", bad_no_atk.is_empty(), bad_no_atk)

	# Real attack spells stay intact in both editions.
	check("2014 fire bolt ranged", _sp(d, "2014", "fire bolt").get("attack") == "ranged")
	check("2024 fire bolt ranged", _sp(d, "2024", "fire bolt").get("attack") == "ranged")
	check("2014 guiding bolt ranged", _sp(d, "2014", "guiding bolt").get("attack") == "ranged")
	check("2024 guiding bolt ranged", _sp(d, "2024", "guiding bolt").get("attack") == "ranged")
	check("2014 scorching ray ranged", _sp(d, "2014", "scorching ray").get("attack") == "ranged")
	check("2024 scorching ray ranged", _sp(d, "2024", "scorching ray").get("attack") == "ranged")
	check("2014 inflict wounds melee", _sp(d, "2014", "inflict wounds").get("attack") == "melee")
	check("2014 chill touch ranged", _sp(d, "2014", "chill touch").get("attack") == "ranged")
	check("2024 chill touch melee", _sp(d, "2024", "chill touch").get("attack") == "melee")
	check("2014 ray of enfeeblement ranged", _sp(d, "2014", "ray of enfeeblement").get("attack") == "ranged")

	# 2. Fixed wrong/missing fields.
	check("2014 animal friendship save == wis", _sp(d, "2014", "animal friendship").get("save") == "wis")
	check("2014 detect thoughts save == wis", _sp(d, "2014", "detect thoughts").get("save") == "wis")
	check("2014 glyph of warding save == dex", _sp(d, "2014", "glyph of warding").get("save") == "dex")
	check("2014 ray of enfeeblement save == con", _sp(d, "2014", "ray of enfeeblement").get("save") == "con")
	check("2024 conjure animals save == dex", _sp(d, "2024", "conjure animals").get("save") == "dex")

	var woi := _sp(d, "2024", "wall of ice")
	check("2024 wall of ice damage.type == cold", woi.get("damage", {}).get("type") == "cold", woi.get("damage"))

	var fs14 := _sp(d, "2014", "flaming sphere")
	check("2014 flaming sphere area == Sphere 5", fs14.get("range", {}).get("aoeType") == "Sphere" and int(fs14.get("range", {}).get("aoeValue", 0)) == 5, fs14.get("range"))

	var fom := _sp(d, "2024", "freedom of movement")
	check("2024 freedom of movement has no bogus save/damage/area",
		fom.get("save") == null and fom.get("damage") == null and fom.get("range", {}).get("aoeType") == null and fom.get("range", {}).get("aoeValue") == null,
		{"save": fom.get("save"), "damage": fom.get("damage"), "range": fom.get("range")})

	var dbf := _sp(d, "2014", "delayed blast fireball")
	check("2014 delayed blast fireball damage == 12d6 fire +1d6/slot",
		dbf.get("damage") is Dictionary and dbf.damage.get("dice") == "12d6" and dbf.damage.get("type") == "fire" and dbf.damage.get("scaling") == "slot-level",
		dbf.get("damage"))

	var sym14 := _sp(d, "2014", "symbol")
	check("2014 symbol damage == 10d10 necrotic",
		sym14.get("damage") is Dictionary and sym14.damage.get("dice") == "10d10" and sym14.damage.get("type") == "necrotic",
		sym14.get("damage"))

	check("2014 regenerate healing == 4d8+15", _sp(d, "2014", "regenerate").get("healing") == "4d8+15", _sp(d, "2014", "regenerate").get("healing"))
	check("2024 regenerate healing == 4d8+15", _sp(d, "2024", "regenerate").get("healing") == "4d8+15", _sp(d, "2024", "regenerate").get("healing"))
	check("2024 power word heal healing == all", _sp(d, "2024", "power word heal").get("healing") == "all", _sp(d, "2024", "power word heal").get("healing"))

	# 3. damageWhen ("later" and "special"), with damage preserved.
	var later_spells := [
		["2014", "black tentacles"], ["2014", "cloudkill"], ["2024", "cloudkill"],
		["2024", "conjure animals"], ["2024", "conjure elemental"], ["2024", "dragon's breath"],
		["2014", "faithful hound"], ["2024", "faithful hound"], ["2024", "fire shield"],
		["2014", "flaming sphere"], ["2024", "flaming sphere"], ["2014", "glyph of warding"],
		["2014", "guardian of faith"], ["2014", "moonbeam"], ["2014", "phantasmal killer"],
		["2014", "spike growth"], ["2024", "spike growth"], ["2014", "spirit guardians"],
		["2024", "spirit guardians"], ["2014", "symbol"], ["2024", "symbol"],
		["2014", "web"], ["2024", "web"], ["2014", "weird"],
		# Duet's night list, 2026-12-23 (cast in tests/srd_duet_1223_check.gd).
		["2014", "blade barrier"], ["2014", "forbiddance"], ["2024", "forbiddance"], ["2024", "conjure woodland beings"],
		["2014", "prismatic wall"], ["2024", "prismatic wall"], ["2014", "geas"], ["2024", "geas"], ["2014", "dream"], ["2024", "dream"],
		["2014", "control water"], ["2024", "control water"], ["2014", "delayed blast fireball"], ["2024", "delayed blast fireball"],
		["2024", "glyph of warding"], ["2024", "ensnaring strike"], ["2024", "phantasmal force"], ["2014", "earthquake"], ["2024", "earthquake"],
	]
	var bad_later := []
	for pair in later_spells:
		var sp := _sp(d, pair[0], pair[1])
		if sp.get("damageWhen") != "later" or not (sp.get("damage") is Dictionary):
			bad_later.append("%s/%s: when=%s dmg=%s" % [pair[0], pair[1], sp.get("damageWhen"), sp.get("damage") != null])
	check("43 later-damage spells have damageWhen == later and keep damage", bad_later.is_empty(), bad_later)

	var special_spells := [
		["2014", "bestow curse"], ["2024", "bestow curse"],
		["2014", "dimension door"], ["2024", "dimension door"],
		["2024", "heroes' feast"],
		["2014", "meld into stone"], ["2024", "meld into stone"],
		["2014", "teleport"], ["2014", "wish"], ["2024", "wish"], ["2014", "contact other plane"], ["2024", "contact other plane"],
	]
	var bad_special := []
	for pair in special_spells:
		var sp := _sp(d, pair[0], pair[1])
		if sp.get("damageWhen") != "special" or not (sp.get("damage") is Dictionary):
			bad_special.append("%s/%s: when=%s dmg=%s" % [pair[0], pair[1], sp.get("damageWhen"), sp.get("damage") != null])
	check("12 special-damage spells have damageWhen == special and keep damage", bad_special.is_empty(), bad_special)

	# 2024 spells that now deal damage on cast must NOT be tagged damageWhen "later" (2024 Moonbeam's is
	# "again": at the cast, and again while it lasts; Duet's SRD gaps, 2026-12-20, #5).
	for k in ["moonbeam", "black tentacles", "phantasmal killer", "weird"]:
		check("2024 %s deals damage on cast (no damageWhen, or again)" % k, str(_sp(d, "2024", k).get("damageWhen", "")) in ["", "again"])

	# 4. Baseline normal spells unchanged (Fire Bolt, Guiding Bolt, Fireball).
	for r in ["2014", "2024"]:
		var fb := _sp(d, r, "fire bolt")
		check("%s fire bolt unchanged (ranged, 1d10 fire, no damageWhen)" % r,
			fb.get("attack") == "ranged" and fb.get("save") == null and fb.get("damage", {}).get("dice") == "1d10" and fb.get("damage", {}).get("type") == "fire" and not fb.has("damageWhen"), fb)
		var gb := _sp(d, r, "guiding bolt")
		check("%s guiding bolt unchanged (ranged, 4d6 radiant, no damageWhen)" % r,
			gb.get("attack") == "ranged" and gb.get("save") == null and gb.get("damage", {}).get("dice") == "4d6" and gb.get("damage", {}).get("type") == "radiant" and not gb.has("damageWhen"), gb)
		var fball := _sp(d, r, "fireball")
		check("%s fireball unchanged (dex save, 8d6 fire, sphere 20, no damageWhen)" % r,
			fball.get("attack") == null and fball.get("save") == "dex" and fball.get("damage", {}).get("dice") == "8d6" and fball.get("damage", {}).get("type") == "fire" and int(fball.get("range", {}).get("aoeValue", 0)) == 20 and not fball.has("damageWhen"), fball)

	# 5. The loot claim's random drops (data/loot_drops.json): every drop has a name, a kind and its picture.
	var loot = JSON.parse_string(FileAccess.get_file_as_string("res://data/loot_drops.json"))
	check("loot_drops.json parses as Dictionary", loot is Dictionary)
	if loot is Dictionary:
		for pool in ["common", "uncommon"]:
			var drops: Array = loot.get(pool, [])
			var bad := []
			for e in drops:
				var art := "res://art/items/%s.png" % str(e.get("art", ""))
				if str(e.get("name", "")) == "" or not (e.get("kind") in ["magic", "gear"]) or not ResourceLoader.exists(art):
					bad.append(str(e.get("name", "?")))
			check("%d %s drops have a name, a kind and a picture" % [drops.size(), pool], drops.size() > 0 and bad.is_empty(), bad)

	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
