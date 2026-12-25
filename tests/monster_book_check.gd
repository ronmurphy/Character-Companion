# The monsters' numbers against the free rules' own stat blocks (2026-12-25: every block of SRD 5.1 and 5.2.1
# was compared by a script). A sample of what was wrong, and what must hold for every monster in both years:
# what the Roll button rolls is what the words say.
#   godot --headless --path . -s res://tests/monster_book_check.gd
extends SceneTree

var passed := 0
var failed := 0

func ok(what: String, good: bool, got = "") -> void:
	if good:
		passed += 1
		print("PASS ", what)
	else:
		failed += 1
		print("FAIL ", what, "  got=", got)

func _entry(m: Dictionary, name: String) -> Dictionary:
	for sec in ["traits", "actions", "bonus", "reactions", "legendary"]:
		for a in m.get(sec, []):
			if str(a.name) == name:
				return a
	return {}

func _init() -> void:
	var y14: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/srd_monsters.json")).monsters
	var y24: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/srd_monsters_2024.json")).monsters
	var f14 := {
		"adult-brass-dragon": ["speed", "40 ft., burrow 30 ft., fly 80 ft."], "crocodile": ["speed", "20 ft., swim 30 ft."],
		"giant-wasp": ["speed", "10 ft., fly 50 ft."], "blink-dog": ["senses", "passive perception 13"],
		"spider": ["senses", "darkvision 30 ft., passive perception 10"], "hunter-shark": ["senses", "blindsight 30 ft., passive perception 12"],
		"black-bear": ["skills", "Perception +3"], "swarm-of-ravens": ["skills", "Perception +5"],
		"werewolf-wolf": ["skills", "Perception +4, Stealth +3"], "half-red-dragon-veteran": ["skills", "Athletics +5, Perception +2"],
		"ice-devil": ["immune", "cold, fire, poison"], "manticore": ["languages", "Common"], "doppelganger": ["alignment", "neutral"],
	}
	for k in f14:
		ok("2014 %s: %s" % [k, f14[k][0]], str(y14[k].get(f14[k][0], "")) == f14[k][1], y14[k].get(f14[k][0], ""))
	ok("2014 spy: Sleight of Hand", "Sleight of Hand +4" in str(y14.spy.skills), y14.spy.skills)
	for k in ["black-pudding", "flying-sword", "ochre-jelly", "rug-of-smothering", "shambling-mound", "shrieker", "violet-fungus"]:
		var im := str(y14[k].cond_immune)
		ok("2014 %s can't be deafened, and nothing is twice" % k, "Deafened" in im and im.count("Blinded") == 1, im)
	for n in ["Bite", "Tentacle"]:
		ok("2014 kraken: %s +17" % n, int(_entry(y14.kraken, n).get("hit", 0)) == 17, _entry(y14.kraken, n).get("hit"))
	ok("2014 gynosphinx: Claw +8", int(_entry(y14.gynosphinx, "Claw").get("hit", 0)) == 8)
	ok("2014 adult silver dragon: Wing Attack DC 21", int(_entry(y14["adult-silver-dragon"], "Wing Attack (Costs 2 Actions)").dc.n) == 21)
	ok("2014 solar: the arrow kills at 100 hit points or fewer", "100 hit points or fewer" in str(_entry(y14.solar, "Slaying Longbow").desc))
	for k in ["iron-golem:Poison Breath", "ice-devil:Wall of Ice"]:
		ok("2014 %s comes back on a 6" % k, int(_entry(y14[k.get_slice(":", 0)], k.get_slice(":", 1)).get("recharge", 0)) == 6)
	for k in ["bronze", "gold", "silver"]:
		ok("2014 adult %s dragon: Change Shape, once" % k, (y14["adult-%s-dragon" % k].actions as Array).filter(func(a): return a.name == "Change Shape").size() == 1)
	ok("2024 lich: Fireball at level 5", "Fireball (level 5 version)" in str(_entry(y24.lich, "Spellcasting").desc), _entry(y24.lich, "Spellcasting").desc)
	ok("2024 ancient copper dragon: Mind Jolt whole", "level 5 version" in str(_entry(y24["ancient-copper-dragon"], "Mind Jolt").desc) and y24["ancient-copper-dragon"].legendary.size() == 3)
	ok("2024 pirate captain: Captain's Charm", int(_entry(y24["pirate-captain"], "Captain’s Charm").get("dc", {}).get("n", 0)) == 14)

	# Every entry of every monster: to hit, DC and dice are in its own words.
	var hit := RegEx.create_from_string("(?i)(?:\\+(\\d+) to hit|Attack Roll: \\+(\\d+))")
	var bad := []
	var n := 0
	for book in [["2014", y14], ["2024", y24]]:
		for k in book[1]:
			for sec in ["traits", "actions", "bonus", "reactions", "legendary"]:
				for a in (book[1][k] as Dictionary).get(sec, []):
					var d := str(a.desc)
					var at := "%s %s: %s" % [book[0], k, a.name]
					if a.has("hit"):
						n += 1
						var m := hit.search(d)
						if m == null or int(m.get_string(1) + m.get_string(2)) != int(a.hit):
							if not (m == null and int(a.hit) == 0 and "+0" in d):
								bad.append(at + ", to hit %s" % a.hit)
					if a.has("dc"):
						n += 1
						if not ("DC %d" % int(a.dc.n)) in d:
							bad.append(at + ", DC %s" % a.dc.n)
					for x in a.get("dmg", []):
						n += 1
						if not str(x.dice).replace(" ", "") in d.replace(" ", "").replace("−", "-").replace("–", "-"):
							bad.append(at + ", dice " + str(x.dice))
	ok("what's rolled is what's written, %d numbers in both years" % n, n > 1900 and bad.is_empty(), bad.slice(0, 12))
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
