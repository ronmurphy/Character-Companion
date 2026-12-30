# A monster's saving throw on the DM's device (core/save_edge.gd; found 2026-12-23: every one was a plain d20
# and its bonus): Magic Resistance and the other traits, Restrained and Paralyzed, and the spells that treat a
# creature's kind differently (Blight, Shatter, Hold Monster…). Then the Restorations, which really end one
# thing, and the spells whose failed save the app didn't show yet (Bane, Slow, Suggestion, Grease…).
# Real stat blocks of both years, the real DM's card, real casts. Each fails without its fix.
# Run through tests/all.sh (srd_kinds), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const Monsters := preload("res://core/monsters.gd")
const InApp := preload("res://core/in_app.gd")
const Area := preload("res://core/area.gd")
const Fight := preload("res://core/fight.gd")
const LH := preload("res://core/lay_hands.gd")
const HitCard := preload("res://ui/hit_card.gd")

class Disk:
	func save(_ch) -> void:
		pass

var fails := 0
var ends := 0  # the parts that ran to their end: a script error stops one, and says nothing
var net
var Sub := GDScript.new()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got).left(700)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 6) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar more := []\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \" at Sorrel\"\n" \
		+ "func _aim_more(what: String, reach_ft: int, most: int, text: String, leap := false) -> Dictionary:\n\tmore.append([what, most])\n\treturn {\"to\": []}\n" \
		+ "func _area_wanted() -> bool:\n\treturn false\nfunc _worth_ok(sp: Dictionary, n := 1) -> bool:\n\treturn true\n" \
		+ "var says := []\nvar asked := []\nfunc _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"\", hint := \"\") -> String:\n\tasked.append([name, picks, words, hint])\n\treturn str(says.pop_front()) if says.size() else str(picks[0])\n" \
		+ "var said := \"\"\nfunc _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n"
	var err := Sub.reload()
	ok("the check's own sheet loads", err == OK, err)
	if err == OK:
		_traits()
		_conditions()
		_kinds()
		_data()
		await _card()
		await _rebuke()
		_wizard()
		await _restore()
		await _undo()
		await _casts()
	ok("every part ran to its end", ends == 10, ends)
	print("srd_kinds: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(0 if fails == 0 else 1)

# A monster by its name in a year's SRD.
static func _m(name: String, year: String) -> Dictionary:
	for k in Monsters.all(year):
		if str(Monsters.all(year)[k].get("name", "")) == name:
			return Monsters.all(year)[k]
	return {}

static func _of(name: String, year: String, ab: String, how := {}, conds := []) -> Dictionary:
	return SaveEdge.of(_m(name, year), conds, ab, how)

const SPELL := {"magic": true, "spell": "Fireball", "year": "2014", "half": true, "type": "fire"}

# ---------- its traits ----------
func _traits() -> void:
	for y in ["2014", "2024"]:
		var e := _of("Stone Golem", y, "con", SPELL)
		ok("%s: Magic Resistance: advantage against a spell" % y, e.mode == 1 and e.adv == ["Magic Resistance"] and SaveEdge.said(e) == "advantage: Magic Resistance", e)
		ok("%s: …not against what isn't magic" % y, _of("Stone Golem", y, "con", {"magic": false}).mode == 0)
		ok("%s: a goblin has none of it" % y, _of("Goblin" if y == "2014" else "Goblin Warrior", y, "wis", SPELL.merged({"cond": ["Charmed"]})).mode == 0 and not _m("Goblin" if y == "2014" else "Goblin Warrior", y).is_empty())
	var charm := {"magic": true, "spell": "Charm Monster", "year": "2024", "cond": ["Charmed"]}
	for n in ["Cultist", "Cult Fanatic", "Drow", "Ettin", "Duergar"]:
		ok("%s: advantage against being charmed" % n, _of(n, "2014", "wis", charm).mode == 1, _of(n, "2014", "wis", charm))
	ok("Cultist: not against a Fireball", _of("Cultist", "2014", "dex", SPELL).mode == 0)
	ok("Knight: Brave, against Fear only", _of("Knight", "2014", "wis", {"magic": true, "spell": "Fear", "cond": ["Frightened"]}).mode == 1 and _of("Knight", "2014", "wis", charm).mode == 0)
	ok("Duergar: against any spell", _of("Duergar", "2014", "dex", SPELL).mode == 1)
	ok("Deep Gnome: INT, WIS and CHA against magic, not CON", _of("Deep Gnome (Svirfneblin)", "2014", "wis", SPELL).mode == 1 and _of("Deep Gnome (Svirfneblin)", "2014", "con", SPELL).mode == 0)
	ok("Mule: only against being knocked prone", _of("Mule", "2014", "str", {"cond": ["Prone"]}).mode == 1 and _of("Mule", "2014", "str", {"cond": ["Restrained"]}).mode == 0)
	ok("Lich: Turn Resistance isn't for a spell's save", not "Turn Resistance" in _of("Lich", "2014", "wis", SPELL).adv)
	ok("Vampire: its mist's advantage only as mist", _of("Vampire, Vampire Form", "2014", "con", SPELL).mode == 0 and _of("Vampire, Mist Form", "2014", "con", SPELL).mode == 1)
	ok("Berserker (2024): Bloodied Frenzy at half its hit points", _of("Berserker", "2024", "con", {"hp": 30, "hp_max": 67}).mode == 1 and _of("Berserker", "2024", "con", {"hp": 40, "hp_max": 67}).mode == 0)
	ok("Hobgoblin Captain: its aura hangs on more than the app knows", _of("Hobgoblin Captain", "2024", "con", SPELL).mode == 0 and not _m("Hobgoblin Captain", "2024").is_empty())
	for y in ["2014", "2024"]:
		ok("%s Assassin: Evasion on a DEX save for half, not a CON one" % y, _of("Assassin", y, "dex", SPELL).evade and not _of("Assassin", y, "con", SPELL).evade)
		ok("%s …%s while it's stunned" % [y, "still" if y == "2014" else "not"], _of("Assassin", y, "dex", SPELL, [{"n": "Stunned"}]).evade == (y == "2014"))  # (only SRD 5.2 has "It can't use this trait if it has the Incapacitated condition")
	var r := _of("Rakshasa", "2014", "dex", SPELL)
	ok("Rakshasa (2014): no spell of level 6 or lower", r.none and str(r.why).contains("level 6"), r)
	r = _of("Rakshasa", "2014", "dex", SPELL.merged({"spell": "Delayed Blast Fireball"}, true))
	ok("…advantage against level 7", not r.none and r.mode == 1, r)
	r = _of("Rakshasa", "2024", "dex", SPELL)
	ok("Rakshasa (2024): succeeds, and a spell's attack misses", r.sure == 1 and r.miss and not r.none, r)
	ends += 1

# ---------- its conditions ----------
func _conditions() -> void:
	ok("Restrained: disadvantage on DEX", _of("Bandit", "2014", "dex", {}, [{"n": "Restrained"}]).mode == -1 and _of("Bandit", "2014", "con", {}, [{"n": "Restrained"}]).mode == 0)
	for c in ["Paralyzed", "Petrified", "Stunned", "Unconscious"]:
		ok("%s: STR and DEX fail by themselves, WIS rolls" % c, _of("Bandit", "2024", "dex", {}, [{"n": c}]).sure == -1 and _of("Bandit", "2024", "str", {}, [{"n": c}]).sure == -1 and _of("Bandit", "2024", "wis", {}, [{"n": c}]).sure == 0)
	var e := _of("Stone Golem", "2014", "dex", SPELL, [{"n": "Restrained"}])
	ok("Restrained with Magic Resistance: they cancel out", e.mode == 0 and SaveEdge.said(e).contains("cancel out"), e)
	ok("two dice: the higher, the lower, or the first", SaveEdge.best({"mode": 1}, 5, 17) == 17 and SaveEdge.best({"mode": -1}, 5, 17) == 5 and SaveEdge.best({"mode": 0}, 5, 17) == 5)
	# A save reckoned in one place (SaveEdge.roll, round 3 of the audit for repeated code, 2026-12-26).
	var st := {"abilities": [10, 14, 16, 10, 10, 10]}
	var got := SaveEdge.roll({"mode": -1, "dis": ["restrained"]}, st, "dex", 8, 5, 17, 2)
	ok("a save: the lower die, its bonus and its cover", got.tot == 9 and got.made and got.sum == "d20 (5, 17) + 2 + 2 cover = 9", got)
	got = SaveEdge.roll({"mode": 0, "bane": true, "d4": 3, "tired": 4}, st, "con", 10, 12)
	ok("…with Bane and exhaustion off it", got.tot == 8 and not got.made and got.sum == "d20 (12) + 3 − 4 exhaustion − 3 Bane = 8", got)
	ok("…Paralyzed: no die decides it", not SaveEdge.roll({"mode": 0, "sure": -1}, st, "dex", 5, 20).made and SaveEdge.roll({"mode": 0, "sure": 1}, st, "dex", 25, 1).made)
	# One die in the air as its disadvantage goes or an advantage comes (Staggering Blow used up by the save before it):
	# the card reckons it again each time it's drawn, and it mustn't change.
	ok("…one die thrown stays one die", range(40).all(func(_i): return SaveEdge.roll({"mode": 1, "adv": ["x"]}, st, "con", 10, 4).tot == 7))
	ok("…none given: rolled here, two for an advantage", range(40).all(func(_i):
		var g := SaveEdge.roll({"mode": 1, "adv": ["x"]}, st, "con", 10)
		return g.d in range(1, 21) and g.d2 in range(1, 21) and g.tot == maxi(g.d, g.d2) + 3))
	ends += 1

# ---------- its kind ----------
func _kinds() -> void:
	var k := func(name: String, my: String, spell: String, year: String, ab := "con", more := {}) -> Dictionary:
		return _of(name, my, ab, {"magic": true, "spell": spell, "year": year}.merged(more))
	ok("Blight 2014: nothing for undead and constructs", k.call("Zombie", "2014", "Blight", "2014").none and k.call("Animated Armor", "2014", "Blight", "2014").none and not k.call("Zombie", "2014", "Blight", "2024").none)
	var tr: Dictionary = k.call("Treant", "2014", "Blight", "2014")
	ok("…a plant: disadvantage and the most damage", tr.mode == -1 and tr.max, tr)
	tr = k.call("Treant", "2024", "Blight", "2024")
	ok("Blight 2024: a plant fails", tr.sure == -1 and not tr.max, tr)
	ok("Shatter 2014: stone and metal, not a flesh golem", k.call("Animated Armor", "2014", "Shatter", "2014").mode == -1 and k.call("Gargoyle", "2014", "Shatter", "2014").mode == -1
		and "made of stone or metal" in k.call("Iron Golem", "2014", "Shatter", "2014").dis and not "made of stone or metal" in k.call("Flesh Golem", "2014", "Shatter", "2014").dis)
	ok("Shatter 2024: constructs, not a gargoyle", k.call("Animated Armor", "2024", "Shatter", "2024").mode == -1 and k.call("Gargoyle", "2024", "Shatter", "2024").mode == 0)
	for s in ["Sunbeam", "Sunburst"]:
		ok("%s 2014: undead and oozes; 2024 has no such rule" % s, k.call("Zombie", "2014", s, "2014").mode == -1 and k.call("Black Pudding", "2014", s, "2014").mode == -1 and k.call("Zombie", "2014", s, "2024").mode == 0)
	ok("Moonbeam 2014: a shapechanger, of either year's blocks", k.call("Werewolf, Wolf Form", "2014", "Moonbeam", "2014").mode == -1 and k.call("Doppelganger", "2024", "Moonbeam", "2014").mode == -1
		and k.call("Wolf", "2014", "Moonbeam", "2014").mode == 0 and k.call("Doppelganger", "2024", "Moonbeam", "2024").mode == 0)
	ok("Polymorph 2014: no effect on a shapechanger", k.call("Doppelganger", "2014", "Polymorph", "2014", "wis").none)
	ok("Hold Monster: not on undead in 2014, in 2024 it is", k.call("Zombie", "2014", "Hold Monster", "2014", "wis").none and not k.call("Zombie", "2024", "Hold Monster", "2024", "wis").none)
	ok("Hold Person, Charm Person, Dominate Person: a humanoid", k.call("Ogre", "2014", "Hold Person", "2014", "wis").none and not k.call("Bandit", "2024", "Hold Person", "2024", "wis").none
		and k.call("Wolf", "2024", "Charm Person", "2024", "wis").none and k.call("Ogre", "2024", "Dominate Person", "2024", "wis").none)
	ok("Animal Friendship, Dominate Beast: a beast, a swarm of them too", k.call("Bandit", "2024", "Animal Friendship", "2024", "wis").none and not k.call("Swarm of Bats", "2014", "Dominate Beast", "2014", "wis").none
		and not k.call("Wolf", "2014", "Animal Friendship", "2014", "wis").none)
	ok("…2014: not with an Intelligence of 4 or more", k.call("Giant Eagle", "2014", "Animal Friendship", "2014", "wis").none and not k.call("Giant Eagle", "2014", "Animal Friendship", "2024", "wis").none)
	ok("Command 2014: not on undead", k.call("Zombie", "2014", "Command", "2014", "wis").none and not k.call("Zombie", "2014", "Command", "2024", "wis").none)
	ok("Flesh to Stone: 2014 needs flesh, 2024 constructs succeed", k.call("Stone Golem", "2014", "Flesh to Stone", "2014").none and not k.call("Flesh Golem", "2014", "Flesh to Stone", "2014").none and k.call("Stone Golem", "2024", "Flesh to Stone", "2024").sure == 1)
	ok("Suggestion 2014: not on one that can't be charmed", k.call("Zombie", "2014", "Suggestion", "2014", "wis").none == false and k.call("Stone Golem", "2014", "Suggestion", "2014", "wis").none)
	ok("Stinking Cloud 2014: immune to poison succeeds", k.call("Zombie", "2014", "Stinking Cloud", "2014").sure == 1 and k.call("Bandit", "2014", "Stinking Cloud", "2014").sure == 0)
	for s in ["Charm Person", "Dominate Person", "Modify Memory", "Dominate Monster"]:
		ok("%s: advantage while they're fighting it" % s, k.call("Bandit", "2014", s, "2014", "wis", {"fight": true}).mode == 1 and k.call("Bandit", "2014", s, "2014", "wis").mode == 0)
	ok("the most a roll can come to", SrdSpells.most("8d8") == 64 and SrdSpells.most("4d6+3") == 27 and SrdSpells.most("2d4-1") == 7, SrdSpells.most("8d8"))
	ends += 1

# ---------- the data ----------
func _data() -> void:
	for y in ["2014", "2024"]:
		var bad := []
		for n in ["Animal Friendship", "Command", "Bane", "Slow", "Confusion", "Faerie Fire", "Calm Emotions", "Levitate", "Polymorph", "Resilient Sphere", "Zone of Truth", "Gust of Wind", "Suggestion",
				"Mass Suggestion", "Compulsion", "Modify Memory", "Flesh to Stone", "Grease", "Sleet Storm", "Divine Word"] + (["Charm Monster", "Irresistible Dance", "Ray of Enfeeblement"] if y == "2024" else []):
			var sc := InApp.save_cond_of(n, y)
			var sp := SrdSpells.find(n, y)
			if sc.is_empty() or sp.get("save") == null or str(sp.get("edition")) != y or str(sc.get("note", "")).length() > 215:
				bad.append(n)
		ok("%s: each of the added spells has a save and what a failed one does" % y, bad.is_empty(), bad)
		ok("%s: Suggestion charms by 2024's rules only" % y, InApp.save_cond_of("Suggestion", y).get("cond", []) == (["Charmed"] if y == "2024" else []) and (str(InApp.save_cond_of("Suggestion", y).get("fail", "")) == "") == (y == "2024"))
		ok("%s: Haste, Beacon of Hope and Magic Circle ask nobody for a save" % y, ["Haste", "Beacon of Hope", "Magic Circle"].all(func(n): return SrdSpells.find(n, y).get("save") == null))
		var a := Area.of_spell(SrdSpells.find("Grease", y))
		ok("%s: Grease is a 10-foot square" % y, str(a.get("shape", "")) == "cube" and int(a.get("size", 0)) == 10, a)
	ok("2014: Irresistible Dance has no save when it's cast", SrdSpells.find("Irresistible Dance", "2014").get("save") == null and InApp.save_cond_of("Irresistible Dance", "2014").get("no_save", false) == true)
	ends += 1

# ---------- the DM's card ----------
func _hits() -> Array:
	var out := []
	for h in root.find_children("*", "VBoxContainer", true, false):
		if str(h.get_meta("kind", "")) == "dm_hit" and not h.is_queued_for_deletion():
			out.append_array(h.get_meta("hits"))
			h.queue_free()
	return out

static func _text(n: Node) -> String:
	var out := ""
	if n is Label:
		out += n.text + "\n"
	for c in n.get_children():
		out += _text(c)
	return out

static func _key(name: String, year: String) -> String:
	for k in Monsters.all(year):
		if str(Monsters.all(year)[k].get("name", "")) == name:
			return k
	return ""

# The DM's own table with one monster on it, in a fight, with these conditions.
func _foe(name: String, conds := [], year := "2014") -> Dictionary:
	var tk := {"id": "g1", "name": "Rock", "art": _key(name, year), "ed": year, "c": 3, "r": 1, "hp": 200, "hp_max": 200}
	net.role = "host"
	net._dm = net.my_id()
	net.shared_file = "t.jpg"
	net.combat_log.clear()
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [{"map": "user://t.jpg", "table": true, "cols": 10, "rows": 10, "tokens": [tk]}]}
	var f: Dictionary = Fight.start([{"id": "me1", "name": "Wren", "owner": "wrendev"}, {"id": "g1", "name": "Rock", "art": tk.art}], net.my_id())
	Fight.set_init(f, "me1", 18, 14)
	Fight.set_init(f, "g1", 1, 1)
	Fight.next(f)
	net.fight = f
	for c in conds:
		net.fight_op({"op": "cond", "id": "g1", "n": c, "on": true, "left": -1})
	return tk

func _hit(more: Dictionary, a := 0, b := 0) -> Dictionary:
	HitCard.player_attack(self, load("res://ui/themes.gd").get_theme("obsidian"), {"who": "Wren", "dev": "wrendev", "attack": "Fireball", "to": "Rock", "to_id": "g1", "dmg": 20, "type": "force", "crit": false,
		"save": true, "save_ab": "dex", "dc": 15, "half": true, "spell": true, "ed": "2014"}.merged(more, true), net, a, b)
	var words := ""
	for h in root.find_children("*", "VBoxContainer", true, false):
		if str(h.get_meta("kind", "")) == "dm_hit" and not h.is_queued_for_deletion():
			words += _text(h)
	var l := _hits()
	return (l[0] as Dictionary).merged({"words": words}) if l.size() == 1 else {"n": l.size()}

func _card() -> void:
	_foe("Stone Golem")
	var s := _hit({}, 3, 18)  # DEX −1
	ok("the card: a golem's two dice, the higher counts", int(s.pick) == 1 and str(s.how).contains("d20 (3, 18)") and str(s.how).contains("= 17") and str(s.how).contains("advantage: Magic Resistance") and int(s.applied) == 10, s)
	ok("…and says so on the card and in the history", str(s.words).contains("Magic Resistance") and net.combat_log.any(func(e): return str(e.get("how", "")).contains("Magic Resistance")), s.words)
	s = _hit({"spell": false, "attack": "Breath Weapon"}, 3, 18)
	ok("…a breath weapon isn't magic: one die", int(s.pick) == 0 and str(s.how).contains("d20 (3) "), s.how)
	_foe("Bandit", ["Restrained"])
	s = _hit({}, 18, 3)
	ok("Restrained: the lower counts", int(s.pick) == 0 and str(s.how).contains("d20 (18, 3)") and str(s.how).contains("disadvantage: restrained"), s.how)
	_foe("Bandit", ["Paralyzed"])
	s = _hit({}, 20, 20)
	ok("Paralyzed: a DEX save fails by itself, whatever the die", int(s.pick) == 0 and int(s.applied) == 20 and str(s.how).contains("fails by itself: paralyzed"), s.how)
	_foe("Zombie")
	s = _hit({"attack": "Hold Monster", "save_ab": "wis", "dmg": 0, "type": "", "half": false, "cond": ["Paralyzed"], "conc": true}, 1)
	ok("2014 Hold Monster on a zombie: no effect, no condition put on", str(s.options[int(s.pick)].t) == "No effect" and s.get("cond_on", false) == false and (Fight.entry(net.fight, "g1").get("conds", []) as Array).is_empty() and str(s.words).contains("No effect"), s)
	ok("…naming the spell once", str(s.words).count("Hold Monster") == 1, s.words)
	ok("…the history says no effect", net.combat_log.any(func(e): return e.get("none", false) == true), net.combat_log)
	ok("…and the DM may still say it fails", s.options.any(func(o): return str(o.t) == "It fails the save"), s.options)
	s = _hit({"attack": "Hold Monster", "ed": "2024", "save_ab": "wis", "dmg": 0, "type": "", "half": false, "cond": ["Paralyzed"], "conc": true}, 1)
	ok("…by the caster's rules: 2024's holds it", s.get("cond_on", false) == true, s)
	_foe("Treant")
	s = _hit({"attack": "Blight", "save_ab": "con", "dmg": 30, "dmg_max": 64, "type": "necrotic"}, 1, 1)
	ok("2014 Blight on a plant: 64, the most it can do", int(s.applied) == 64 and str(s.how).contains("the most it can do"), s)
	_foe("Assassin")
	s = _hit({}, 1)
	ok("an Assassin's Evasion: half on a fail…", int(s.pick) == 0 and int(s.applied) == 10, s)
	s = _hit({}, 20)
	ok("…nothing on a success", int(s.pick) == 1 and int(s.applied) == 0, s)
	_foe("Bandit")
	var charm := {"attack": "Charm Person", "save_ab": "wis", "dmg": 0, "type": "", "half": false, "cond": ["Charmed"]}
	s = _hit(charm, 3, 18)
	ok("Charm Person in the fight: advantage, they're fighting it", str(s.how).contains("d20 (3, 18)") and str(s.how).contains("you're fighting it"), s.how)
	net.fight = {}
	s = _hit(charm, 3, 18)
	ok("…out of one: a plain d20", str(s.how).contains("d20 (3) "), s.how)
	_foe("Rakshasa", [], "2024")
	s = _hit({"attack": "Fire Bolt", "save": false, "save_ab": "", "dc": 0, "roll": 30, "ed": "2024"})
	ok("a 2024 Rakshasa: a spell's attack of 30 misses", int(s.pick) == 1 and int(s.applied) == 0 and str(s.how).contains("misses it"), s)
	s = _hit({"attack": "Longsword", "save": false, "save_ab": "", "dc": 0, "roll": 30, "spell": false})
	ok("…a sword's hits", int(s.pick) == 0 and int(s.applied) == 20, s)
	_foe("Rakshasa")
	s = _hit({"attack": "Magic Missile", "save": false, "save_ab": "", "dc": 0})
	ok("a 2014 Rakshasa: Magic Missile does nothing", str(s.options[int(s.pick)].t) == "No effect" and int(s.applied) == 0, s)
	net.fight = {}
	await _frames()
	ends += 1

func _rebuke() -> void:
	_foe("Stone Golem")
	var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	HitCard.react(self, th, {"id": "rb", "who": "Wren", "name": "Hellish Rebuke", "effect": "rebuke", "target": "Rock", "target_id": "g1", "save": "Dexterity", "dc": 15, "dmg": 12, "type": "force", "lines": []}, net, 3, 18)
	await _frames(2)
	var l := root.find_child("RebukeRoll", true, false)
	ok("Hellish Rebuke: Magic Resistance too", l != null and l.text.contains("d20 (3, 18)") and l.text.contains("= 17") and l.text.contains("Magic Resistance") and l.text.ends_with("saved"), l.text if l != null else "no line")
	if l != null:
		l.free()
	HitCard.react(self, th, {"id": "rb2", "who": "Wren", "name": "Wrath of the Storm", "effect": "rebuke", "target": "Rock", "target_id": "g1", "save": "Dexterity", "dc": 15, "dmg": 12, "type": "force", "lines": []}, net, 3, 18)
	await _frames(2)
	l = root.find_child("RebukeRoll", true, false)
	ok("…Wrath of the Storm isn't a spell: one die", l != null and l.text.contains("d20 (3) ") and l.text.ends_with("failed"), l.text if l != null else "no line")
	net.fight = {}
	ends += 1

# The DM's wizard calls a save.
func _wizard() -> void:
	var DmDo = load("res://core/dm_do.gd")
	var tk := _foe("Stone Golem")
	var ask := {"ab": "wis", "dc": 15, "why": "Fear", "half": false, "dmg": {}}
	var r: Dictionary = DmDo._save({"net": net}, ask, [{"player": false, "name": "Rock", "tk": tk}])
	ok("the wizard's save: Fear is a spell, so Magic Resistance counts", str(r.said).contains("Magic Resistance"), r)
	r = DmDo._save({"net": net}, ask.merged({"why": "a rockslide"}, true), [{"player": false, "name": "Rock", "tk": tk}])
	ok("…a rockslide isn't", not str(r.said).contains("Magic Resistance"), r)
	tk = _foe("Bandit", ["Stunned"])
	r = DmDo._save({"net": net}, ask.merged({"ab": "str", "why": "", "dc": -50}, true), [{"player": false, "name": "Rock", "tk": tk}])
	ok("…a stunned bandit fails a STR save by itself", str(r.said).contains("fails (stunned)"), r)
	net.fight = {}
	ends += 1

# ---------- the Restorations ----------
static func _pc(year: String, names: Array) -> Dictionary:
	return {"id": "pc" + year, "meta": {"rules": year}, "identity": {"name": "Wren"}, "classes": [{"name": "Cleric", "level": 17, "hitDie": 8, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 10}, "dex": {"base": 10}, "con": {"base": 10}, "int": {"base": 10}, "wis": {"base": 16}, "cha": {"base": 10}},
		"items": [], "spells": names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": "Cleric", "prepared": true}, true)),
		"features": [], "modifiers": [], "resources": [], "hp": {"base": 90}, "speeds": {"walk": 30}, "state": {},
		"spellSlots": {"standard": range(1, 10).map(func(k): return {"level": k, "max": 9, "used": 0})}}

func _sheet(ch: Dictionary) -> Node:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 2, "r": 1, "hp": 11}, {"id": "p1", "name": "Holt", "c": 1, "r": 2, "owner": "holtdev"}]}]
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg"
	net.fight = {}
	net.held = []
	net.turn = {}
	net._out.clear()
	net.combat_log.clear()
	var ss = Sub.new().setup(ch)
	ss.storage = Disk.new()
	root.add_child(ss)
	await _frames()
	return ss

func _bye(ss: Node) -> void:
	ss.queue_free()
	net.fight = {}
	await _frames()

static func _sent(n, t: String) -> Array:
	return n._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == t).map(func(m): return m.m)

static func _idx(ss: Node, n: String) -> int:
	for j in ss.s.spells.size():
		if str(ss.s.spells[j].name) == n:
			return j
	return -1

func _cast(ss: Node, n: String, lv: int, to = null) -> void:
	net._out.clear()
	ss.said = ""
	ss._cast(_idx(ss, n), lv)
	await _frames()
	for x in root.get_children():
		if x.get_script() == load("res://ui/heal_pick.gd") and not x.is_queued_for_deletion():
			x._finish({"cancel": true} if to == null else {"to": to})
	await _frames(10)

static func _used(ch: Dictionary, lv: int) -> int:
	return int(ch.spellSlots.standard[lv - 1].used)

const ME := [{"kind": "me", "id": "", "name": "You"}]

func _restore() -> void:
	for y in ["2014", "2024"]:
		var ch := _pc(y, ["Lesser Restoration", "Greater Restoration", "Protection from Poison", "Remove Curse"])
		var ss = await _sheet(ch)
		Play.set_condition(ch, "Poisoned", true)
		Play.set_condition(ch, "Blinded", true)
		await _cast(ss, "Lesser Restoration", 2)
		ok("%s Lesser Restoration: closed, nothing spent" % y, _used(ch, 2) == 0 and ss.asked.is_empty(), _used(ch, 2))
		ss.says = ["Poisoned"]
		await _cast(ss, "Lesser Restoration", 2, ME)
		ok("%s …asks which, what you have first" % y, ss.asked.size() == 1 and ss.asked[0][1].slice(0, 2) == ["Blinded", "Poisoned"] and str(ss.asked[0][2].Poisoned) == "Poisoned · on now" and str(ss.asked[0][2].Deafened) == "Deafened", ss.asked)
		ok("%s …%s" % [y, "a disease is one of them" if y == "2014" else "no disease in 2024"], ("a disease" in ss.asked[0][1]) == (y == "2014"), ss.asked)
		ok("%s …ends that one only, a slot spent" % y, Play.conditions(ch) == ["Blinded"] and _used(ch, 2) == 1 and str(ss.said).contains("ends Poisoned"), [Play.conditions(ch), _used(ch, 2), ss.said])
		ss.asked.clear()
		Play.set_exhaustion(ch, 3)
		await _cast(ss, "Greater Restoration", 5, ME)
		ok("%s Greater Restoration: a level of exhaustion, first as you have it" % y, str(ss.asked[0][1][0]) == LH.TIRED and Play.exhaustion(ch) == 2 and str(ss.said).contains("takes off a level of exhaustion"), [ss.asked, Play.exhaustion(ch), ss.said])
		ss.says = ["a curse"]
		await _cast(ss, "Greater Restoration", 5, ME)
		ok("%s …a curse: said, the sheet unchanged" % y, str(ss.said).contains("ends a curse") and not str(ss.said).contains("your sheet didn") and Play.exhaustion(ch) == 2 and Play.conditions(ch) == ["Blinded"], ss.said)
		# Another player: to their own device, with what it ends.
		ss.says = ["Paralyzed"]
		await _cast(ss, "Lesser Restoration", 2, [{"kind": "player", "id": "holtdev", "name": "Holt", "away": false, "tk": {"id": "p1"}}])
		var h := _sent(net, "heal")
		ok("%s …on Holt: his device ends it" % y, h.size() == 1 and (h[0].get("h", h[0].get("g", {})) as Dictionary).get("cure", []) == ["Paralyzed"], [h, ss.said])
		ss.asked.clear()
		Play.set_condition(ch, "Poisoned", true)
		await _cast(ss, "Protection from Poison", 2, ME)
		ok("%s Protection from Poison: ends Poisoned, with nothing to ask" % y, not Play.has_condition(ch, "Poisoned") and ss.asked.is_empty(), [Play.conditions(ch), ss.asked])
		await _bye(ss)
	# What a message may ask for: only names it knows.
	ok("a message's own words are left out", LH.clean(["Petrified", LH.TIRED, "a curse", "your sword", "Prone"]) == ["Petrified", LH.TIRED, "a curse"], LH.clean(["Petrified", LH.TIRED, "a curse", "your sword", "Prone"]))
	ends += 1

# The one it's cast on, and the DM's Undo: a level of exhaustion comes off, and goes back on.
func _undo() -> void:
	var ch := _pc("2024", [])
	var ss = await _sheet(ch)
	Play.set_exhaustion(ch, 2)
	net._heal_in({"id": "gr1", "from": "Mira", "what": "Greater Restoration", "n": 0, "cure": [LH.TIRED]})
	ok("the one it's cast on: a level of exhaustion off", Play.exhaustion(ch) == 1, Play.exhaustion(ch))
	net._heal_fix_in("gr1")
	ok("the DM's Undo: back on", Play.exhaustion(ch) == 2 and not "a level of exhaustion" in Play.conditions(ch), [Play.exhaustion(ch), Play.conditions(ch)])
	await _bye(ss)
	ends += 1

# ---------- what goes to the DM's card ----------
func _casts() -> void:
	for y in ["2014", "2024"]:
		var ss = await _sheet(_pc(y, ["Bane", "Suggestion", "Mass Suggestion", "Command", "Flesh to Stone", "Polymorph", "Blight", "Haste"]))
		await _cast(ss, "Bane", 2)
		var a := _sent(net, "attack").map(func(m): return m.r)
		ok("%s Bane: three creatures, one more from a level 2 slot, and what it does" % y, ss.more == [["Bane", 4]] and a.size() == 1 and str(a[0].fail).contains("1d4") and str(a[0].get("ed", "")) == y and a[0].spell == true, [ss.more, a])
		ss.more.clear()
		await _cast(ss, "Suggestion", 2)
		a = _sent(net, "attack").map(func(m): return m.r)
		ok("%s Suggestion: %s" % [y, "Charmed" if y == "2024" else "in words"], a.size() == 1 and a[0].get("cond", []) == (["Charmed"] if y == "2024" else []) and (str(a[0].get("fail", "")) != "") == (y == "2014") and ss.more.is_empty(), a)
		await _cast(ss, "Flesh to Stone", 6)
		a = _sent(net, "attack").map(func(m): return m.r)
		ok("%s Flesh to Stone: Restrained, held by concentration" % y, a.size() == 1 and a[0].cond == ["Restrained"] and a[0].conc == true, a)
		await _cast(ss, "Blight", 4)
		a = _sent(net, "attack").map(func(m): return m.r)
		ok("%s Blight: %s" % [y, "its most damage goes along, for a plant" if y == "2014" else "no such rule"], a.size() == 1 and int(a[0].get("dmg_max", 0)) == (64 if y == "2014" else 0) and str(a[0].get("ed", "")) == y, a)
		await _bye(ss)
	ends += 1
