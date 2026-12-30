# The save a monster's hit asks for (core/monster_saves.gd; the user's pick A, 2026-12-25: "The bite asks by itself"):
# every stat block's words read, both years; the DM's card; the player's phone, with the save asked again as each of
# their turns ends, what a reaction or an Undo does to it. Through tests/all.sh (monster_saves): it needs its own
# settings. -- OUT_DIR
extends "res://tests/channel_check.gd"

const MS := preload("res://core/monster_saves.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Power := preload("res://ui/dm_power.gd")
const ALL := 154

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_read()
	_words()
	_reach()
	await _phone()
	await _phone_words()
	await _lowered()
	await _dm_card_side()
	await _power_card()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("monster_saves: %d failed" % failed)
	quit(1 if failed else 0)

static func _all(y: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/srd_monsters%s.json" % ("" if y == "2014" else "_2024"))).monsters

static func act(y: String, mon: String, n: String) -> Dictionary:
	for sec in ["actions", "bonus", "legendary"]:
		for a in (_all(y)[mon].get(sec, []) if _all(y)[mon].get(sec) is Array else []):
			if str(a.name).begins_with(n):
				return a
	return {}

# ---------- the words ----------

func _read() -> void:
	for y in ["2014", "2024"]:
		var hits := 0
		var powers := 0
		var bad := []
		for k in _all(y):
			var m: Dictionary = _all_of(y)[k]
			for sec in ["actions", "bonus", "legendary"]:
				for a in (m.get(sec, []) if m.get(sec) is Array else []):
					var r := MS.read(a)
					if r.is_empty():
						if a.has("dc") and not a.has("hit"):
							bad.append("%s %s: not read" % [k, a.name])
						continue
					if a.has("hit"):
						hits += 1
					else:
						powers += 1
					if not str(r.ab) in ["str", "dex", "con", "int", "wis", "cha"] or int(r.dc) < 5 or int(r.dc) > 30 or not r.has("conds") or not r.has("half"):
						bad.append("%s %s: %s" % [k, a.name, r])
					elif a.has("hit") and MS.short(r) == "":
						bad.append("%s %s: nothing on a failure" % [k, a.name])
		ok("%s: every hit with a save is read (%d), and every power that asks for one (%d)" % [y, hits, powers], bad.is_empty() and hits == (71 if y == "2014" else 17) and powers == (135 if y == "2014" else 175), [hits, powers, bad.slice(0, 5)])  # (2024: with the stone golem that casts Slow)
	var w := MS.read(act("2014", "wolf", "Bite"))
	ok("2014's wolf: STR 11, or Prone", w.ab == "str" and w.dc == 11 and w.conds == ["Prone"] and not w.get("half") and not w.has("dice"), w)
	var g := MS.read(act("2014", "ghoul", "Claws"))
	ok("…a ghoul's claws: Paralyzed for a minute, saved again each turn, not an elf nor an undead", g.conds == ["Paralyzed"] and g.left == 10 and g.again and g.spare == ["elf", "undead"], g)
	var g4 := MS.read(act("2024", "ghoul", "Claw"))
	ok("…2024's: until the end of its next turn, no save again", g4.conds == ["Paralyzed"] and g4.left == 1 and not g4.has("again") and g4.spare == ["undead", "elf"], g4)
	var s := MS.read(act("2014", "giant-spider", "Bite"))
	ok("…a giant spider's: 2d8 poison, half on a success", s.dice == "2d8" and s.type == "poison" and s.half and s.dc == 11, s)
	var c := MS.read(act("2014", "cockatrice", "Bite"))
	ok("…a cockatrice's: Restrained, then Petrified for a day by a second failure", c.conds == ["Restrained"] and c.next and c.then.conds == ["Petrified"], c)
	var pd := MS.read(act("2014", "pseudodragon", "Sting"))
	ok("…a pseudodragon's sting: Unconscious too by 5 or more, until it's hurt", pd.conds == ["Poisoned"] and pd.secs == 3600 and "Unconscious" in pd.five.conds and pd.five.wake, pd)
	ok("2014's gold dragon: its two breaths, each with its own save", MS.modes(act("2014", "adult-gold-dragon", "Breath")).map(func(x): return [x.name, x.dc.ab, x.has("dmg")]) == [["Fire Breath", "DEX", true], ["Weakening Breath", "STR", false]], MS.modes(act("2014", "adult-gold-dragon", "Breath")))
	ok("…the breath read is the fire: no save again in it", not MS.read(act("2014", "adult-gold-dragon", "Breath")).has("again"))
	ok("2024's aboleth: damage gives a save, it doesn't end the charm", not MS.read(act("2024", "aboleth", "Dominate")).has("wake"))
	var p := MS.put(act("2024", "wolf", "Bite"))
	ok("2024's wolf: Prone with no save, on a Medium or smaller one", p.conds == ["Prone"] and p.size == "Medium" and MS.read(act("2024", "wolf", "Bite")).is_empty(), p)
	ok("…a wyvern's sting: Poisoned until its next turn starts", MS.put(act("2024", "wyvern", "Sting")).get("till") == "start", MS.put(act("2024", "wyvern", "Sting")))
	ok("…not a charge's (its own row), nor one that only counts at 0 HP; a grapple goes with its hit (SRD 5.2 p. 182: monster_hold)", MS.put(act("2024", "boar", "Gore")).is_empty() and MS.put(act("2024", "ankheg", "Bite")).get("conds") == ["Grappled"] and MS.put(act("2024", "phase-spider", "Bite")).is_empty())
	ok("…nothing of the kind in 2014", MS.put(act("2014", "wolf", "Bite")).is_empty())

static var _kept := {}
static func _all_of(y: String) -> Dictionary:
	if not _kept.has(y):
		_kept[y] = _all(y)
	return _kept[y]

func _words() -> void:
	var elf := cleric(5)
	var g := MS.read(act("2014", "ghoul", "Claws"))
	elf.identity["species"] = "High Elf"
	ok("an elf makes no save against a ghoul", MS.spared(g, elf) == "an elf", MS.spared(g, elf))
	elf.identity["species"] = "Half-Elf"
	ok("…a half-elf does, and a human", MS.spared(g, elf) == "" and MS.spared(g, cleric(5)) == "")
	elf.identity["size"] = "Large"
	ok("…one too big for 2024's wolf", MS.spared(MS.put(act("2024", "wolf", "Bite")), elf) == "Large")
	ok("in short", MS.short(MS.read(act("2014", "giant-spider", "Bite"))) == "2d8 poison (half on a success)" and MS.short(g) == "Paralyzed", MS.short(MS.read(act("2014", "giant-spider", "Bite"))))
	ok("for the player: how long, and the save again", MS.fail_words(g) == ["paralyzed for 1 minute", "You save again as each of your turns ends."], MS.fail_words(g))
	var c := MS.fail_words(MS.read(act("2014", "cockatrice", "Bite")))
	ok("…a second failure's worse", c[0] == "restrained" and c[1] == "You save again as your next turn ends: fail that, and you're petrified.", c)
	var w := MS.wire(g)
	ok("an older phone gets the condition for a minute", w.cond == "Paralyzed" and w.cond_secs == 60 and w.rider.again, w)
	# The review of 5d2cc9e, 2026-12-25: words read wrong.
	var nap := MS.read(MS.modes(act("2014", "adult-brass-dragon", "Breath"))[1])
	ok("a brass dragon's Sleep Breath: damage wakes them", nap.conds == ["Unconscious"] and nap.get("wake", false) and nap.secs == 600, nap)
	var dust := MS.read(act("2014", "mummy-lord", "Blinding Dust"))
	ok("a mummy lord's Blinding Dust: the end of their own next turn", dust.conds == ["Blinded"] and dust.get("left", 0) == 1 and not dust.has("till"), dust)
	var roar := MS.read(MS.modes(act("2014", "androsphinx", "Roar"))[1])
	ok("the androsphinx's second roar paralyzes too", "Paralyzed" in roar.conds and "Frightened" in roar.conds and "Deafened" in roar.conds and roar.left == 10, roar)
	var song := MS.read(act("2014", "harpy", "Luring Song"))
	ok("a harpy's song: Charmed and Incapacitated", "Charmed" in song.conds and "Incapacitated" in song.conds, song)
	var ghost := MS.read(act("2024", "ghost", "Possession"))
	ok("a ghost's Possession doesn't last its 24 hours of immunity", "Incapacitated" in ghost.conds and not ghost.has("secs"), ghost)
	var imp: Dictionary = {}
	for k in _all_of("2014"):
		if str(k).begins_with("succubus"):
			imp = MS.read(act("2014", k, "Charm"))
	ok("a succubus's Charm: a day", imp.get("conds") == ["Charmed"] and imp.get("secs", 0) == 86400, imp)

# ---------- powers that are only a save ----------

func _reach() -> void:
	ok("2014's Frightful Presence: each within 120 ft, once in 24 hours", MS.where(act("2014", "adult-red-dragon", "Frightful")) == {"kind": "near", "feet": 120} and MS.read(act("2014", "adult-red-dragon", "Frightful")).get("safe", false))
	ok("a cone, a line (both years), one creature, a burst, its own space", MS.where(act("2014", "gorgon", "Petrifying")) == {"kind": "cone", "feet": 30} and MS.where(act("2014", "behir", "Lightning")) == {"kind": "line", "feet": 20, "width": 5}
		and MS.where(act("2024", "behir", "Lightning")) == {"kind": "line", "feet": 90, "width": 5} and MS.where(act("2024", "mummy", "Dreadful")) == {"kind": "one", "feet": 60}
		and MS.where(act("2014", "gibbering-mouther", "Blinding")) == {"kind": "burst", "feet": 5} and MS.where(act("2014", "air-elemental", "Whirlwind")) == {"kind": "near", "feet": 0})
	ok("2014's Slow of a stone golem: any within 10 ft; what it does, in words", MS.where(act("2014", "stone-golem", "Slow")) == {"kind": "near", "feet": 10} and str(MS.read(act("2014", "stone-golem", "Slow")).say).begins_with("can't use reactions"), MS.read(act("2014", "stone-golem", "Slow")))
	var none := []
	for y in ["2014", "2024"]:
		for k in _all_of(y):
			for sec in ["actions", "bonus", "legendary"]:
				for a in (_all_of(y)[k].get(sec, []) if _all_of(y)[k].get(sec) is Array else []):
					for one in (MS.modes(a) if MS.modes(a).size() else [a]):
						if not a.has("hit") and not MS.read(one).is_empty() and not MS.with_dice(one).has("dmg") and MS.where(one).is_empty():
							none.append("%s %s" % [k, one.name])
	ok("every power that's only a save says who it reaches, but four", none == ["kraken Fling", "rust-monster Antennae", "sprite Heart Sight", "rust-monster Antennae"], none)
	var gold := Monsters.of(tok("d", "Gold", "adult-gold-dragon", 0, 0, {"ed": "2014"}))
	var acts := DmCard._acts(gold)
	var fire: Dictionary = acts.filter(func(a): return a.name == "Fire Breath")[0] if acts.any(func(a): return a.name == "Fire Breath") else {}
	ok("2014's gold dragon: its two breaths, a row each, one Recharge", acts.any(func(a): return a.name == "Weakening Breath") and str(fire.get("of", "")).begins_with("Breath Weapons") and Monsters.recharge_of(fire) == 5 and fire.dmg == [{"dice": "12d10", "type": "fire"}] and DmCard.saves_half(fire), fire)
	var sph := DmCard._acts(Monsters.of(tok("s", "Sphinx", "androsphinx", 0, 0, {"ed": "2014"}))).filter(func(a): return str(a.name).ends_with("Roar"))
	ok("…an androsphinx's three roars reach 500 ft", sph.size() == 3 and sph.all(func(a): return MS.where(a) == {"kind": "near", "feet": 500}), sph.map(func(a): return MS.where(a)))
	var leap := MS.with_dice(act("2014", "bulette", "Deadly"))
	ok("2014's bulette: both damages from its words, and the target's choice of save", leap.get("dmg", []).size() == 2 and MS.read(leap).ab == "str" and MS.read(leap).get("alt") == "dex", leap)
	var quick := hero("Rogue", 5, [], "2014", {"abilities": {"str": {"base": 8}, "dex": {"base": 18}}})
	ok("…the better of the two", MS.ab_for(MS.read(leap), quick) == "dex" and MS.ab_for(MS.read(leap), {}) == "str")
	ok("2024's half-dragon: its breath's dice, with no type of their own", MS.with_dice(act("2024", "half-dragon", "Dragon")).get("dmg", []) == [{"dice": "8d6", "type": ""}], MS.with_dice(act("2024", "half-dragon", "Dragon")).get("dmg"))
	ok("a vrock's poison each turn isn't its save's damage", not MS.with_dice(act("2014", "vrock", "Spores")).has("dmg"))

# ---------- the player's phone ----------

var net
var me := {}

func _card() -> Node:
	for n in root.get_children():
		if n.get_script() == load("res://ui/save_ask.gd") and not n.is_queued_for_deletion():
			return n
	return null

func _red() -> int:
	return root.get_node("HitCards/Box").get_children().filter(func(c): return str(c.get_meta("kind", "")) == "hit" and not c.is_queued_for_deletion()).size() if root.has_node("HitCards/Box") else 0

func _until_card(want := true) -> bool:
	for i in 200:
		if (_card() != null) == want:
			return true
		await process_frame
	return false

# This phone's player in a fight with a wolf, this device the host (as the user's is), another device the DM's.
func _fight(ch: Dictionary) -> void:
	_cards_gone()
	me = ch
	net.role = "host"
	net._dm = "dmdev"
	net.ch = ch
	net.combat_log = []
	net._told = {}
	net._missed = {}
	net._hits = {}
	net._again_key = ""
	net.turn = {}
	var f := Fight.new_fight()
	f.round = 1
	f.list = [{"id": "me", "name": "Eri", "dev": net.my_id(), "init": 20, "d": 5, "tie": 10, "conds": []}, {"id": "w1", "name": "Wolf", "dev": "", "art": "wolf", "init": 5, "d": 5, "tie": 10, "conds": []}]
	f.cur = "w1"
	net.fight = f

func _turn_to(id: String) -> void:
	if id == "me" and net.fight.cur != "me":
		net.fight.round = int(net.fight.round) + 1
	_sync()
	net.fight.cur = id
	net._again_turns()

# The sheet's conditions into the fight, as its tick does each second.
func _sync() -> void:
	net._conds_at = -5000
	net._fight_tick()

# As it comes over the air: numbers as JSON has them.
func _air(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))

func _bite(id: String, r: Dictionary, dmg := 7, more := {}, extra := 0) -> Array:
	var hit := {"id": id, "from": "Wolf", "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": "Bite", "dmg": dmg, "type": "piercing", "roll": 25, "ac": 16, "then_save": true}
	var sv := {"id": id + "s", "from": "Wolf", "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": "Bite", "dmg": extra, "type": str(r.get("type", "")), "save_ab": r.ab, "dc": r.dc, "half": r.get("half", false),
		"ask": true, "save_only": extra <= 0, "with": id}
	var w := MS.wire(r)
	sv.merge({"cond_fail": w.cond, "cond_secs": w.cond_secs, "rider": w.rider})
	hit.merge(more, true)
	for h in [hit, sv]:
		var e: Dictionary = h.duplicate(true)
		e["k"] = "hit"
		net.log_put(e)
	hit = _air(hit)
	sv = _air(sv)
	net._hit_in(hit)
	net._hit_in(sv)
	return [hit, sv]

func _hp() -> int:
	return int(load("res://core/engine.gd").compute(me).hitPoints.current)

func _phone() -> void:
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var wolf := MS.read(act("2014", "wolf", "Bite"))
	_fight(cleric(5, "2014"))
	var full := _hp()
	_bite("b1", wolf)
	ok("the bite lands, and one card asks: no red card", await _until_card() and _hp() == full - 7 and _red() == 0, [_hp(), full, _red()])
	var seen: Array = _card().find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("…\"Wolf's Bite hits you\", the damage, the save, what a failure does", seen.has("Wolf's Bite hits you") and seen.has("7 piercing · HP %d → %d" % [full, full - 7]) and seen.has("STR save · DC 11") and seen.has("On a fail: prone."), seen)
	_card()._finish({"n": 1, "app": true})
	await _frames()
	ok("failed: Prone, on the sheet and in the fight", Play.has_condition(me, "Prone") and _hp() == full - 7, conds(net, "me"))
	net._fix("b1", -1, "Undo")
	ok("the DM undoes the bite: the hit points back, and up again", _hp() == full and not Play.has_condition(me, "Prone") and net.log_entry("b1s").get("undone", false), [_hp(), net.log_entry("b1s")])
	_fight(cleric(5, "2014"))
	_bite("b2", wolf)
	await _until_card()
	_card()._finish({"n": 20, "app": true})
	await _frames()
	ok("saved: the damage stands, nothing more", not Play.has_condition(me, "Prone") and _hp() == full - 7 and net.log_entry("b2s").get("saved", false))
	# Skipped.
	_fight(cleric(5, "2014"))
	_bite("b3", wolf)
	await _until_card()
	net._skip_save("b3s", "Skipped")
	await _frames()
	ok("the DM skips the save: the card goes, the damage stands", _card() == null and _hp() == full - 7 and not Play.has_condition(me, "Prone") and net.log_entry("b3s").get("skipped", false) and not net.log_entry("b3s").has("taken"), net.log_entry("b3s"))
	# The hit undone before the roll.
	_fight(cleric(5, "2014"))
	_bite("b4", wolf)
	await _until_card()
	net._fix("b4", -1, "Undo")
	await _frames()
	ok("the bite undone before the roll: no save", _card() == null and _hp() == full and net.log_entry("b4s").get("undone", false), _hp())
	# Its own damage: a giant spider's 9 poison, half on a success.
	var spider := MS.read(act("2014", "giant-spider", "Bite"))
	_fight(cleric(5, "2014"))
	_bite("b5", spider, 7, {}, 9)
	await _until_card()
	_card()._finish({"n": 20, "app": true})
	await _frames()
	ok("a spider's poison: half of 9 on a success", _hp() == full - 7 - 4, [full, _hp()])
	# A minute, and the save again as each turn ends.
	var ghoul := MS.read(act("2014", "ghoul", "Claws"))
	_fight(cleric(5, "2014"))
	_bite("b6", ghoul)
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _frames()
	var pz: Dictionary = Fight._cond_of(net.my_entry(), "Paralyzed")
	ok("a ghoul's claws: Paralyzed for ten rounds in the fight, with its save", Play.has_condition(me, "Paralyzed") and int(pz.get("left", 0)) == 10 and str(pz.get("again", "")) == "CON save, DC 10", pz)
	ok("…kept to ask again", me.state.get("turnSaves", []).size() == 1 and str(me.state.turnSaves[0].uid) == "b6s", me.state.get("turnSaves"))
	_turn_to("me")
	ok("…nothing asked as their turn starts", _card() == null)
	_turn_to("w1")
	ok("…asked as it ends", await _until_card())
	seen = _card().find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("…\"Save again: paralyzed\", against whose, and what either does", seen.has("Save again: paralyzed") and seen.has("CON save · DC 10 · Wolf's Bite") and seen.has("On a success it's over. On a fail: you stay paralyzed, and save again as your next turn ends."), seen)
	_card()._finish({"n": 1, "app": true})
	await _frames()
	ok("…failed: still Paralyzed", Play.has_condition(me, "Paralyzed") and me.state.get("turnSaves", []).size() == 1)
	_turn_to("me")
	_turn_to("w1")
	await _until_card()
	var agid := str(net.combat_log[-1].id)
	_card()._finish({"n": 19, "app": true})
	await _frames()
	_sync()
	ok("…made: it's over, in the fight too, and not asked again", not Play.has_condition(me, "Paralyzed") and conds(net, "me").is_empty() and not me.state.has("turnSaves"), [conds(net, "me"), me.state.get("turnSaves")])
	net._fix(agid, -1, "Undo")
	ok("…that save undone: Paralyzed again, and asked again", Play.has_condition(me, "Paralyzed") and me.state.get("turnSaves", []).size() == 1 and str(Fight._cond_of(net.my_entry(), "Paralyzed").get("again", "")) != "", [conds(net, "me"), me.state.get("turnSaves")])
	net._fix("b6", -1, "Undo")
	ok("…the claws undone: all of it", not Play.has_condition(me, "Paralyzed") and not me.state.has("turnSaves") and _hp() == full, [_hp(), me.state.get("turnSaves")])
	_turn_to("me")
	_turn_to("w1")
	await _frames()
	ok("…and nothing asked", _card() == null)
	# The condition taken off some other way: not asked.
	_fight(cleric(5, "2014"))
	_bite("b7", ghoul)
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _frames()
	net.fight_op({"op": "cond", "id": "me", "n": "Paralyzed", "on": false})
	Play.set_condition(me, "Paralyzed", false)
	_turn_to("me")
	_turn_to("w1")
	await _frames()
	ok("a Lesser Restoration first: no save as the turn ends", _card() == null and not me.state.has("turnSaves"), me.state.get("turnSaves"))
	# A second failure.
	var cock := MS.read(act("2014", "cockatrice", "Bite"))
	_fight(cleric(5, "2014"))
	_bite("b8", cock)
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _frames()
	ok("a cockatrice: Restrained first", conds(net, "me") == ["Restrained"], conds(net, "me"))
	_turn_to("me")
	_turn_to("w1")
	await _until_card()
	var id8 := str(net.combat_log[-1].id)
	_card()._finish({"n": 1, "app": true})
	await _frames()
	ok("…Petrified by the second failure, not Restrained any more", Play.has_condition(me, "Petrified") and not Play.has_condition(me, "Restrained") and not me.state.has("turnSaves"), [conds(net, "me"), me.state.get("turnSaves")])
	net._fix(id8, -1, "Undo")
	ok("…and what a second failure does, for the reminder", str(Fight._cond_of(net.my_entry(), "Restrained").get("then", {}).get("conds", [])).contains("Petrified"), net.my_entry())
	ok("…undone: Restrained again", Play.has_condition(me, "Restrained") and not Play.has_condition(me, "Petrified") and me.state.get("turnSaves", []).size() == 1, conds(net, "me"))
	# Until the end of the monster's next turn.
	_fight(cleric(5))
	_bite("b9", {"ab": "con", "dc": 15, "conds": ["Poisoned"], "till": "end", "half": false, "say": ""})
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _frames()
	ok("until the end of its next turn: held by the monster's turns", Fight.mast_by(net.my_entry(), "Held").size() == 1 and Play.has_condition(me, "Poisoned"), net.my_entry())
	# By 5 or more.
	var ps := MS.read(act("2014", "pseudodragon", "Sting"))
	_fight(cleric(5, "2014"))
	_bite("b10", ps)
	await _until_card()
	var bonus := int(_card()._bonus)
	_card()._finish({"n": int(ps.dc) - 4 - bonus, "app": true})
	await _frames()
	ok("a pseudodragon's sting failed by 4: Poisoned", Play.has_condition(me, "Poisoned") and not Play.has_condition(me, "Unconscious"), conds(net, "me"))
	_fight(cleric(5, "2014"))
	_bite("b11", ps)
	await _until_card()
	_card()._finish({"n": int(ps.dc) - 5 - bonus, "app": true})
	await _frames()
	ok("…by 5: Unconscious too", Play.has_condition(me, "Poisoned") and Play.has_condition(me, "Unconscious"), conds(net, "me"))
	# Out of a fight: a minute by the clock.
	_fight(cleric(5, "2014"))
	net.fight = {}
	_bite("b12", ghoul)
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _frames()
	ok("no fight: Paralyzed by the clock, nothing to ask at a turn's end", Play.has_condition(me, "Paralyzed") and not load("res://core/item_play.gd").cond_time(me, "Paralyzed").is_empty() and not me.state.has("turnSaves"), me.state)
	# A reaction to offer: the red card first.
	var wiz := cleric(5, "2014")
	wiz["spells"] = [{"name": "Shield", "level": 1, "prepared": true, "castingTime": "1 reaction", "components": {}, "computed": {}}]
	wiz["casting"] = [{"class": "Cleric", "slots": [4, 3, 2]}]
	_fight(wiz)
	var can: Array = HitCard.reacts_now(self, wiz, {"id": "x", "roll": 17, "ac": 16, "type": "piercing", "dmg": 7, "taken": 7})[0]
	ok("(a Shield can be offered here)", can.size() == 1, can)
	_bite("b13", wolf, 7, {"roll": 17})
	await _frames()
	ok("with a Shield to cast, the red card comes first and the save waits", _red() == 1 and _card() == null, _red())
	net.send_react({"name": "Shield", "who": "Eri", "hit": "b13", "misses": true, "lines": []})
	_cards_gone()
	await create_timer(0.4).timeout
	await _frames()
	ok("…Shield made it miss: no save", _card() == null and net.log_entry("b13s").get("skipped", false), net.log_entry("b13s"))
	_fight(wiz)
	_bite("b14", wolf, 7, {"roll": 17})
	await _frames()
	_cards_gone()
	ok("…not used: the save comes as the red card closes", await _until_card())
	_card()._finish({"n": 20, "app": true})
	await _frames()
	# The save lost on the way.
	_fight(cleric(5, "2014"))
	net._hit_in({"id": "b15", "from": "Wolf", "from_id": "w1", "to_dev": net.my_id(), "attack": "Bite", "dmg": 3, "type": "piercing", "then_save": true})
	await _frames()
	var early := _red()
	await create_timer(3.3).timeout
	ok("the save never came: the hit's own card, late", early == 0 and _red() == 1, [early, _red()])
	# From an older DM's app.
	_fight(cleric(5, "2014"))
	net._hit_in({"id": "b16", "from": "Wolf", "from_id": "w1", "to_dev": net.my_id(), "attack": "Bite", "dmg": 3, "type": "piercing"})
	await _frames()
	ok("an older DM's hit: its card at once, as before", _red() == 1 and _card() == null)
	_cards_gone()

# ---------- a lowered hit point maximum (a wight's Life Drain, a vampire's bite) ----------
const LH := preload("res://core/lay_hands.gd")

func _max() -> int:
	return int(load("res://core/engine.gd").compute(me).hitPoints.max)

func _drain_hit(id: String, from: String, dmg: int, more := {}) -> void:
	var h := {"id": id, "from": from, "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": "Drain", "dmg": dmg, "type": "necrotic"}.merged(more, true)
	net.log_put(h.merged({"k": "hit"}))
	net.take_hit(_air(h))

func _lowered() -> void:
	# The words, both years: which part of the damage, saved or not, and whether a long rest gives it back.
	var got := {}
	for y in ["2014", "2024"]:
		for k in _all_of(y):
			for a in (_all_of(y)[k].get("actions", []) if _all_of(y)[k].get("actions") is Array else []):
				var r := MS.read(a)
				var d: Dictionary = r.get("drain", MS.put(a).get("drain", {}))
				if d.size():
					got["%s %s" % [y, k]] = ("save " if r.size() else "hit ") + str(d.type) + ("+" if d.get("both", false) else "") + (" stay" if d.get("stay", false) else "")
	var want := {"2014 clay-golem": "save  stay", "2014 specter": "save ", "2014 succubus-incubus": "save +", "2014 wight": "save ", "2014 wraith": "save ", "2014 vampire-vampire": "hit Necrotic", "2014 vampire-bat": "hit Necrotic", "2014 vampire-spawn": "hit Necrotic",
		"2024 clay-golem": "hit Acid", "2024 specter": "hit ", "2024 succubus": "save +", "2024 vampire-spawn": "save Necrotic", "2024 vampire-vampire": "save Necrotic", "2024 vampire-bat": "save Necrotic", "2024 wight": "save ", "2024 wraith": "hit "}
	ok("every monster that lowers a maximum by its damage is read, both years", got.values().size() == want.size() and _same(got.values(), want.values()), got)
	# 2014's wight: the hit, then the save.
	var wight := MS.read(act("2014", "wight", "Life Drain"))
	_fight(cleric(5, "2014"))
	var full := _hp()
	_bite("c1", wight, 6)
	await _until_card()
	var seen: Array = _card().find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("a wight: the card says what a failure does", seen.any(func(l): return str(l).contains("hit point maximum down by the damage taken")), seen)
	_card()._finish({"n": 1, "app": true})
	await _frames()
	var parts: Array = load("res://core/engine.gd").compute(me).hitPoints.parts
	ok("…failed: the maximum down by the hit's 6, no more hit points gone", _max() == full - 6 and _hp() == full - 6, [_hp(), _max(), full])
	ok("…its line in where the maximum comes from", parts.any(func(p): return str(p.label) == "Lowered by Wolf" and int(p.value) == -6), parts)
	ok("…and the DM reads it", int(net.log_entry("c1s").get("cut", 0)) == 6 and str(net.log_entry("c1s").note).contains("hit point maximum down 6 to %d, until a long rest" % (full - 6)), net.log_entry("c1s"))
	Play.heal(me, 50)
	ok("…healing stops at the lowered one", _hp() == full - 6, _hp())
	net._fix("c1s", -1, "Undo")
	ok("the save undone: the maximum back, the hit points as they were", _max() == full and _hp() == full - 6 and net.log_entry("c1s").get("undone", false), [_hp(), _max(), full])
	_fight(cleric(5, "2014"))
	_bite("c2", wight, 6)
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _frames()
	net._fix("c2", 3, "Halved")
	ok("half the hit given back: half the cut too", _max() == full - 3 and _hp() == full - 3, [_hp(), _max(), full])
	net._fix("c2", -1, "Undo")
	ok("the hit undone: all of both back", _max() == full and _hp() == full, [_hp(), _max(), full])
	_fight(cleric(5, "2014"))
	_bite("c3", wight, 6)
	await _until_card()
	_card()._finish({"n": 20, "app": true})
	await _frames()
	ok("saved: the maximum stays", _max() == full and _hp() == full - 6, [_hp(), _max()])
	_fight(cleric(5, "2014"))
	net.log_put({"id": "c5", "k": "hit", "taken": 6, "back": 2})
	_drain_hit("c5s", "Wight", 0, {"save_only": true, "with": "c5", "rider": MS.wire(wight).rider, "save_ab": "con", "dc": 13, "save_d": 1})
	ok("the app closed between the hit and its save: by what History says it took", _max() == full - 4, [_max(), full])
	# Temporary hit points soak it: damage taken all the same.
	_fight(cleric(5, "2014"))
	Play.set_temp(me, 10)
	_bite("c4", wight, 6)
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _frames()
	ok("soaked by temporary hit points: still down 6", _max() == full - 6 and _hp() == full - 6, [_hp(), _max()])
	net._fix("c4", -1, "Undo")
	ok("…undone: all back", _max() == full and _hp() == full and int(me.state.tempHp) == 10, [_hp(), _max(), me.state])
	# A vampire's bite: its necrotic part alone, with no save (2014).
	var bite: Dictionary = MS.put(act("2014", "vampire-vampire", "Bite")).get("drain", {})
	_fight(cleric(5, "2014"))
	_drain_hit("v1", "Vampire", 12, {"type": "piercing", "parts": [{"n": 8, "type": "necrotic"}], "drain": bite})
	ok("2014's vampire: 12 damage, the maximum down by the 8 necrotic", _max() == full - 8 and _hp() == mini(full - 12, full - 8), [_hp(), _max(), full])
	net._fix("v1", -1, "Undo")
	ok("…undone in one go", _max() == full and _hp() == full, [_hp(), _max()])
	_fight(cleric(5, "2014").merged({"modifiers": [{"type": "resistance", "subType": "necrotic"}]}, true))
	_drain_hit("v2", "Vampire", 12, {"type": "piercing", "parts": [{"n": 8, "type": "necrotic"}], "drain": bite})
	ok("…resistant to necrotic: 4 less hurt, and the maximum down 4", _max() == full - 4 and _hp() == full - 8, [_hp(), _max(), full])
	var on_image := 0
	var wrong := []
	for i in 12:
		_fight(cleric(5, "2024"))
		load("res://core/item_play.gd").add_spell(me, {"name": "Mirror Image", "from": "", "conc": "", "left": 3})
		full = _hp()
		_drain_hit("m%d" % i, "Vampire", 12, {"type": "piercing", "roll": 20, "ac": 10, "parts": [{"n": 8, "type": "necrotic"}], "drain": bite})
		var hurt := int(net.log_entry("m%d" % i).taken) > 0
		on_image += 0 if hurt else 1
		if _max() != (full - 8 if hurt else full):
			wrong.append([i, hurt, _max(), full])
	ok("a bite on a Mirror Image's duplicate lowers nothing", on_image > 0 and wrong.is_empty(), [on_image, wrong])
	# 2024's: the damage and the cut on one save; the succubus's kiss even when it's made.
	var w24 := {"rider": MS.wire(MS.read(act("2024", "wight", "Life Drain"))).rider, "save_ab": "con", "dc": 13, "half": false, "save_app": true}
	_fight(cleric(5, "2024"))
	full = _hp()
	_drain_hit("w1", "Wight", 7, w24.merged({"save_d": 1}))
	ok("2024's wight: failed, 7 and the maximum down 7", _max() == full - 7 and _hp() == full - 7, [_hp(), _max(), full])
	Play.long_rest(me)
	ok("a long rest: the maximum back, and full", _max() == full and _hp() == full and not me.state.has("hpCuts"), [_hp(), _max(), me.state])
	_drain_hit("w2", "Wight", 7, w24.merged({"save_d": 20}))
	ok("…saved: nothing", _max() == full and _hp() == full, [_hp(), _max()])
	_drain_hit("s1", "Succubus", 9, {"type": "psychic", "rider": MS.wire(MS.read(act("2024", "succubus", "Draining Kiss"))).rider, "save_ab": "con", "dc": 15, "half": true, "save_app": true, "save_d": 20})
	ok("a succubus, saved: half of 9, and the maximum down by that 4", _max() == full - 4 and _hp() == full - 4, [_hp(), _max(), full])
	# Greater Restoration, and its Undo.
	ok("Greater Restoration: the maximum back, the hit points as they are", LH.end_on(me, [LH.LOWERED]) == [LH.LOWERED] and _max() == full and _hp() == full - 4, [_hp(), _max()])
	LH.back_on(me, [LH.LOWERED])
	ok("…undone: down again", _max() == full - 4 and _hp() == full - 4, [_hp(), _max()])
	# 2014's clay golem: only Greater Restoration.
	_fight(cleric(5, "2014"))
	full = _hp()
	_bite("g1", MS.read(act("2014", "clay-golem", "Slam")), 5)
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _frames()
	Play.hp_cut(me, "x", 3, "Wight")
	Play.long_rest(me)
	ok("2014's clay golem: a long rest gives back the wight's, not the golem's", _max() == full - 5 and _hp() == full - 5, [_hp(), _max(), full])
	# To nothing: dead, and an Undo of it.
	_fight(cleric(5, "2024"))
	full = _hp()
	Play.hp_cut(me, "x", full - 5, "Wraith")
	_drain_hit("d1", "Wraith", 9, {"drain": MS.put(act("2024", "wraith", "Life Drain")).get("drain", {})})
	ok("a maximum of 0: dead, not only down", Play.death_state(me) == "dead" and net.log_entry("d1").get("dead", false) and str(net.log_entry("d1").note).contains("to 0: dead"), [Play.death_state(me), net.log_entry("d1")])
	net._fix("d1", -1, "Undo")
	ok("…undone: alive, with the 5 of before", Play.death_state(me) != "dead" and _max() == 5 and _hp() == 5 and Play.conditions(me).is_empty(), [_hp(), _max(), Play.death_state(me), Play.conditions(me)])
	# 2024's Aura of Life.
	_fight(cleric(5, "2024"))
	load("res://core/item_play.gd").add_spell(me, {"name": "Aura of Life", "level": 4, "by": "Holt", "from": "holtdev", "conc": "Aura of Life"})
	_drain_hit("a1", "Wraith", 9, {"drain": MS.put(act("2024", "wraith", "Life Drain")).get("drain", {})})
	ok("in an Aura of Life: hurt (halved), the maximum as it was", _max() == full and _hp() == full - 4 and str(net.log_entry("a1").note).contains("Aura of Life"), [_hp(), _max(), net.log_entry("a1")])
	# What the DM's card sends.
	var h := {}
	DmCard._lowers(h, {"roll": 20, "goes": {"put": {"conds": [], "drain": bite}}}, false)
	var kiss := {"rec": MS.read(act("2014", "succubus-incubus", "Draining Kiss"))}
	var life := {"rec": MS.read(act("2024", "wight", "Life Drain"))}
	var sent := []
	for x in [[kiss, true], [kiss, false], [life, true], [life, false], [{"roll": 20, "goes": {"rec": wight}}, false]]:
		var one := {}
		DmCard._lowers(one, x[0], x[1])
		sent.append(one.has("drain"))
	ok("the DM's card sends it with a vampire's hit, and with their own Failed; a kiss's Saved too; a wight's save says it itself", h.get("drain", {}) == bite and sent == [true, true, true, false, false], [h, sent])
	ok("…and says it", DmCard.save_lines(Themes.get_theme("obsidian"), {"put": {"conds": [], "drain": bite}}, "Eri", []).map(func(l): return l[0]) == ["Their hit point maximum goes down by the necrotic damage taken"], DmCard.save_lines(Themes.get_theme("obsidian"), {"put": {"conds": [], "drain": bite}}, "Eri", []))
	_cards_gone()

static func _same(a: Array, b: Array) -> bool:
	a = a.duplicate()
	b = b.duplicate()
	a.sort()
	b.sort()
	return a == b

# ---------- the DM's card ----------

# A power with no condition of its own, as an older DM's app sends 2014's Slowing Breath (tests/lasting_check.gd has
# ours): its words, and the save again each turn.
func _phone_words() -> void:
	_fight(cleric(5, "2014"))
	var slow: Dictionary = MS.modes(act("2014", "adult-copper-dragon", "Breath"))[1]
	var r := MS.read(slow)
	var w := MS.wire(r)
	w.rider.erase("marks")
	var h := {"id": "slow", "from": "Wolf", "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": "Slowing Breath", "dmg": 0, "type": "", "save_ab": r.ab, "dc": r.dc, "half": false, "ask": true, "save_only": true, "cond_fail": w.cond, "cond_secs": w.cond_secs, "rider": w.rider}
	net.log_put(h.merged({"k": "hit"}))
	net._hit_in(_air(h))
	await _until_card()
	var words := func(n: Node) -> Array: return n.find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("Slowing Breath: the card says what it does", words.call(_card()).any(func(l): return str(l).begins_with("On a fail: can't use reactions, its speed is halved")), words.call(_card()))
	_card()._finish({"n": 1, "app": true})
	await _until_card(false)
	await _frames()
	ok("…failed: kept, to save again", net.ch.state.get("turnSaves", []).size() == 1 and str(net.ch.state.turnSaves[0].get("does", "")).begins_with("can't use reactions"), net.ch.state.get("turnSaves"))
	_cards_gone()
	_turn_to("me")
	_turn_to("w1")
	ok("…asked as their turn ends", await _until_card())
	ok("…by its name", "Save again: Slowing Breath" in words.call(_card()) and words.call(_card()).any(func(l): return str(l).contains("it goes on, and you save again")), words.call(_card()))
	_card()._finish({"n": 1, "app": true})
	await _until_card(false)
	await _frames()
	ok("…failed again: it goes on", net.ch.state.get("turnSaves", []).size() == 1 and words.call(root.get_node("HitCards/Box")).any(func(l): return str(l).begins_with("It goes on: can't use")), words.call(root.get_node("HitCards/Box")))
	_cards_gone()
	_turn_to("me")
	_turn_to("w1")
	await _until_card()
	_card()._finish({"n": 20, "app": true})
	await _until_card(false)
	await _frames()
	ok("…made: over", not net.ch.state.has("turnSaves") and "Slowing Breath is over for you." in words.call(root.get_node("HitCards/Box")), words.call(root.get_node("HitCards/Box")))
	_cards_gone()
	# A second one, and the fight ends with it still on: the next fight doesn't ask (the review of 5d2cc9e).
	_fight(cleric(5, "2014"))
	var h2: Dictionary = h.duplicate(true)
	h2["id"] = "slow2"
	net.log_put(h2.merged({"k": "hit"}))
	net._hit_in(_air(h2))
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _until_card(false)
	await _frames()
	_cards_gone()
	ok("slowed again", net.ch.state.get("turnSaves", []).size() == 1)
	var keep: Dictionary = net.ch.state.duplicate(true)
	_fight(net.ch)
	net.ch.state = keep
	_turn_to("me")
	_turn_to("w1")
	await _frames()
	ok("…a new fight: nothing asked, and it's forgotten", _card() == null and not net.ch.state.has("turnSaves"), net.ch.state.get("turnSaves"))
	# A save that was made, undone: there's nothing to give back, but its line says so (Frightful Presence's 24 hours).
	_fight(cleric(5, "2014"))
	var h3: Dictionary = h.duplicate(true)
	h3["id"] = "slow3"
	net.log_put(h3.merged({"k": "hit"}))
	net._hit_in(_air(h3))
	await _until_card()
	_card()._finish({"n": 20, "app": true})
	await _until_card(false)
	await _frames()
	net._fix("slow3", -1, "Undo")
	ok("a save that was made, undone: its line says so", net.log_entry("slow3").get("saved", false) and net.log_entry("slow3").get("undone", false), net.log_entry("slow3"))
	_cards_gone()
	# A drow's bolt, failed by 5 or more: damage wakes them, and they're still Poisoned.
	var bolt := MS.read(act("2014", "drow", "Hand Crossbow"))
	_fight(cleric(5, "2014"))
	_bite("bolt", bolt)
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _until_card(false)
	await _frames()
	_cards_gone()
	_sync()
	ok("a drow's bolt, by 5 or more: Poisoned and Unconscious", Play.has_condition(me, "Poisoned") and Play.has_condition(me, "Unconscious"), conds(net, "me"))
	net.wake_me(2, "x")
	_sync()
	ok("…damage wakes them, still Poisoned", Play.has_condition(me, "Poisoned") and not Play.has_condition(me, "Unconscious"), conds(net, "me"))
	# The DM's number comes while their own reaction card is still up: used once it's asked.
	_fight(cleric(5, "2014"))
	net._save_pads["early"] = null
	net._combat_in(net.dm_device(), {"t": "save_num", "id": "early", "n": 1})
	var h4 := {"id": "early", "from": "Wolf", "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": "Bite", "dmg": 0, "type": "", "save_ab": "str", "dc": 11, "half": false, "ask": true, "save_only": true, "cond_fail": "Prone"}
	net.log_put(h4.merged({"k": "hit"}))
	net._hit_in(_air(h4))
	await _frames()
	ok("the DM's early number is used: no card, and the 1 fails", _card() == null and net.log_entry("early").has("taken") and net.log_entry("early").get("saved", true) == false and Play.has_condition(me, "Prone") and net._typed.is_empty(), net.log_entry("early"))
	_cards_gone()

func _power_card() -> void:
	var th: Dictionary = Themes.get_theme("obsidian")
	net._dm = ""
	_dm_table(net, [tok("d", "Ash", "adult-red-dragon", 10, 14, {"ed": "2014", "target": "eri"}), tok("m", "Mummy", "mummy", 12, 9, {"ed": "2024", "target": "eri"}),
		{"id": "holt", "name": "Holt", "art": "", "owner": "dev2", "c": 16, "r": 15}, {"id": "mira", "name": "Mira", "art": "", "owner": "dev3", "c": 39, "r": 14}])
	for x in net.fight.list:
		if x.id in ["mira", "holt"]:
			x.dev = {"mira": "dev3", "holt": "dev2"}[x.id]
	net.away = {"dev1": {"char": "Eri", "name": "a"}, "dev2": {"char": "Holt", "name": "b"}, "dev3": {"char": "Mira", "name": "c"}}
	net.sheets = {"dev1": cleric(5, "2014"), "dev2": cleric(5, "2014"), "dev3": cleric(5, "2014")}
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var tk: Dictionary = mv._tokens().filter(func(x): return str(x.get("id", "")) == "d")[0]
	var st := Monsters.of(tk)
	var acts := DmCard._acts(st)
	var i := acts.find_custom(func(a): return str(a.name) == "Frightful Presence")
	var words := func(c: Control) -> Array: return c.find_children("*", "Label", true, false).filter(func(l): return l.visible and (l.get_parent() == null or l.get_parent().visible)).map(func(l): return l.text) if c != null else []
	var state := DmCard._state(mv, tk)
	state.merge({"target": "Eri", "target_dev": "dev1"}, true)
	var row: Control = DmCard._attack_row(mv, tk, st, acts[i], i, state)
	ok("Frightful Presence has a row: Use, no dice to type", "Use" in words.call(row) and not "I rolled" in words.call(row) and words.call(row).any(func(l): return str(l).contains("Frightened")), words.call(row))
	row.free()
	state.lines = DmCard._roll(st, acts[i], mv, state, tk)
	ok("…used: its DC and what a failure does", state.lines.any(func(l): return l[0] == "DC 19 WIS saving throw") and state.lines.any(func(l): return l[0] == "On a fail: frightened for 1 minute.") and state.send.get("only_save", false) and state.lines[0][0] == "Frightful Presence", state.lines)
	var on := func(p: Control) -> Dictionary:
		var got := {}
		for c in p.find_children("Who_*", "", true, false):
			got[str(c.name).trim_prefix("Who_")] = c.get_meta("on")
		return got
	var p: Control = DmCard._send_row(mv, tk, state)
	root.add_child(p)
	ok("within 120 ft ticked, one past it not", on.call(p) == {"dev1": true, "dev2": true, "dev3": false} and "Mira · 135 ft" in words.call(p) and "Who, within 120 ft (tap to change)" in words.call(p) and "Ask 2 players ›" in words.call(p), words.call(p))
	_press(p, "Holt")
	p.free()
	p = DmCard._send_row(mv, tk, state)
	root.add_child(p)
	ok("…a tap leaves Holt out", on.call(p) == {"dev1": true, "dev2": false, "dev3": false} and "Ask Eri ›" in words.call(p), words.call(p))
	_press(p, "Holt")
	p.free()
	p = DmCard._send_row(mv, tk, state)
	root.add_child(p)
	_press(p, "Ask 2 players ›")
	p.free()
	var e: Dictionary = net.log_entry(str(state.asked[0].id)) if state.has("asked") else {}
	ok("both phones are asked, with what a failure does", state.get("asked", []).map(func(x): return x.dev) == ["dev1", "dev2"] and e.get("ask", false) and e.save_ab == "wis" and int(e.dc) == 19 and int(e.dmg) == 0 and e.get("rider", {}).get("again", false) and e.cond_fail == "Frightened" and str(e.from_id) == "d", e)
	net.log_put({"id": str(state.asked[0].id), "taken": 0, "saved": false, "save_only": true, "note": "WIS save: d20 (3) + 4 = 7 vs DC 19: failed (now frightened)"})
	p = DmCard._send_row(mv, tk, state)
	root.add_child(p)
	var l: Array = words.call(p)
	ok("the answers: Eri Frightened, Holt still rolling, Mira to ask", "rolled 7" in l and "Frightened" in l and "still rolling…" in l and "Mira · 135 ft" in l and "Roll here" in l and "Type it" in l and "Skip" in l, l)
	_press(p, "Roll here")
	ok("…rolled here for Holt", int(state.asked[1].get("typed", 0)) in range(1, 21), state.asked)
	net.log_put({"id": str(state.asked[1].id), "taken": 0, "saved": true, "save_only": true, "note": "WIS save: d20 (17) + 4 = 21 vs DC 19: made it"})
	p.free()
	p = DmCard._send_row(mv, tk, state)
	l = words.call(p)
	ok("…Holt saved, safe from it for a day", "Saved" in l and "rolled 21" in l and l.any(func(x): return str(x).begins_with("Saved: safe from it for 24 hours.")), l)
	p.free()
	state.lines = DmCard._roll(st, acts[i], mv, state, tk)
	Fight.set_cond(net.fight, "eri", "Frightened", false)
	p = DmCard._send_row(mv, tk, state)
	ok("used again, once Eri's fear is over: \"or the effect ends for it\", so she's safe too", on.call(p).dev1 == false and "Eri · safe from it" in words.call(p), words.call(p))
	p.free()
	Fight.set_cond(net.fight, "eri", "Frightened", true, 10)  # (her phone's, as she failed)
	p = DmCard._send_row(mv, tk, state)
	ok("used again: Holt isn't ticked", on.call(p) == {"dev1": true, "dev2": false, "dev3": false} and "Holt · safe from it" in words.call(p), words.call(p))
	p.free()
	net.log_put({"id": str(state.get("asked", [{"id": "x"}])[0].id) if state.has("asked") else "x", "k": "say"})
	# A breath: those in the cone as it points at its target; a wall stops it.
	var gorgon := act("2014", "gorgon", "Petrifying")
	state.lines = DmCard._roll(st, gorgon, mv, state, tk)
	p = DmCard._send_row(mv, tk, state)
	ok("a 30 ft cone at Eri: not Holt, off to its side", on.call(p) == {"dev1": true, "dev2": false, "dev3": false} and "Who, in its 30 ft cone at Eri (tap to change)" in words.call(p), words.call(p))
	p.free()
	tk["target"] = "holt"
	state.lines = DmCard._roll(st, gorgon, mv, state, tk)
	ok("…at Holt: Holt", Power.who(mv, tk, state.send, net).filter(func(x): return x.on).map(func(x): return x.name) == ["Holt"], Power.who(mv, tk, state.send, net))
	mv.current()["walls"] = [load("res://core/walls.gd").make(Vector2(15, 5), Vector2(15, 25))]
	ok("…not through a wall", Power.who(mv, tk, state.send, net).filter(func(x): return x.name == "Holt")[0].why == "behind a wall" and not Power.who(mv, tk, state.send, net).any(func(x): return x.on), Power.who(mv, tk, state.send, net))
	mv.current().erase("walls")
	tk["target"] = "eri"
	# One creature: a tap moves it to another.
	var mk: Dictionary = mv._tokens().filter(func(x): return str(x.get("id", "")) == "m")[0]
	var ms := {"target": "Eri", "target_dev": "dev1", "lines": [], "typing": -1}
	ms.lines = DmCard._roll(Monsters.of(mk), act("2024", "mummy", "Dreadful"), mv, ms, mk)
	p = DmCard._send_row(mv, mk, ms)
	root.add_child(p)
	ok("one creature: who it's going for", on.call(p) == {"dev1": true, "dev2": false, "dev3": false} and "Who: one creature within 60 ft" in words.call(p) and "Ask Eri ›" in words.call(p), words.call(p))
	_press(p, "Holt")
	p.free()
	p = DmCard._send_row(mv, mk, ms)
	ok("…a tap on Holt: Holt, not both", on.call(p) == {"dev1": false, "dev2": true, "dev3": false} and "Ask Holt ›" in words.call(p), words.call(p))
	p.free()
	# Damage and a condition: both go with the ask (it was the damage only).
	var wing := act("2014", "adult-red-dragon", "Wing Attack")
	state.lines = DmCard._roll(st, wing, mv, state, tk)
	ok("Wing Attack: damage to send, as before", state.send.get("only_save", false) != true and int(state.send.dmg) >= 10 and state.lines.any(func(x): return x[0] == "On a fail: prone."), state.lines)
	DmCard._ask(mv, tk, state, "dev1")
	e = net.log_entry(str(state.asked[0].id))
	ok("…and Prone goes with it", int(e.dmg) == int(state.send.dmg) and e.cond_fail == "Prone" and e.get("rider", {}).get("conds", []) == ["Prone"], e)
	var fire := act("2014", "adult-red-dragon", "Fire Breath")
	state.lines = DmCard._roll(st, fire, mv, state, tk)
	DmCard._ask(mv, tk, state, "dev1")
	ok("…a plain breath asks as it did", not net.log_entry(str(state.asked[0].id)).has("rider") and net.log_entry(str(state.asked[0].id)).half == true, net.log_entry(str(state.asked[0].id)))
	# 2014's bulette, STR or DEX: the DM's card reads, and adds up, the one the phone was asked for.
	net.sheets["dev2"] = hero("Rogue", 5, [], "2014", {"abilities": {"str": {"base": 8}, "dex": {"base": 18}}})
	var pad := func(p1: Control, chip: String) -> Array:  # what the pad behind this chip says
		root.add_child(p1)
		_press(p1, chip)
		p1.free()
		var pads := root.get_children().filter(func(c): return c.get_script() == load("res://ui/roll_pad.gd"))
		var said := pads.map(func(c): return " ".join(words.call(c)))
		for c in pads:
			c.free()
		return said
	for how in [[MS.with_dice(act("2014", "bulette", "Deadly")), "Type the number"], [act("2014", "bulette", "Deadly"), "Type it"]]:  # (the second: as a power with no damage)
		state.erase("asked")
		state.lines = DmCard._roll(st, how[0], mv, state, tk)
		if how[1] == "Type it":
			Power.ask(mv, tk, state, net, {"id": "t2", "dev": "dev2", "name": "Holt"})
		else:
			DmCard._ask(mv, tk, state, "dev1")
			DmCard._ask(mv, tk, state, "dev2")
			p = DmCard._send_row(mv, tk, state)
			root.add_child(p)
			ok("Deadly Leap, a rogue's better save is DEX: the DM's card says so", net.log_entry(str(state.asked[1].id)).save_ab == "dex" and "Eri: rolling their STR save…" in words.call(p) and "Holt: rolling their DEX save…" in words.call(p), words.call(p))
			p.free()
		state.asked = [state.asked[-1]]
		var said: Array = pad.call(DmCard._send_row(mv, tk, state), how[1])
		ok("…and %s is for that one" % how[1], said.size() == 1 and str(said[0]).contains("Holt's DEX save"), said)
	state.erase("asked")
	# Every power of both books makes its panel.
	var bad := []
	for y in ["2014", "2024"]:
		for k in _all_of(y):
			for sec in ["actions", "bonus", "legendary"]:
				for a0 in (_all_of(y)[k].get(sec, []) if _all_of(y)[k].get(sec) is Array else []):
					for a in (MS.modes(a0) if MS.modes(a0).size() else [a0]):
						if a.has("hit") or a.has("dmg") or MS.read(a).is_empty():
							continue
						var s2 := {"target": "Eri", "target_dev": "dev1", "lines": [], "typing": -1}
						s2.lines = DmCard._roll(st, a, mv, s2, tk)
						var pp: Control = DmCard._send_row(mv, tk, s2)
						if pp == null or not words.call(pp).any(func(x): return str(x).begins_with("Ask ") or str(x).begins_with("Nobody's ticked")):
							bad.append("%s %s" % [k, a.name])
						if pp != null:
							pp.free()
	ok("every such power of both books can be asked", bad.is_empty(), bad.slice(0, 8))
	net.away = {}
	mv.queue_free()

func _dm_card_side() -> void:
	var th: Dictionary = Themes.get_theme("obsidian")
	net._told = {}
	net._again_key = ""
	net._dm = ""
	var foes := [tok("w", "Wolf", "wolf", 11, 10, {"target": "eri"}), tok("g", "Ghoul", "ghoul", 9, 10, {"target": "eri"})]
	_dm_table(net, foes)
	net.sheets["dev1"] = cleric(5, "2014")
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var tk: Dictionary = mv._tokens().filter(func(x): return str(x.get("id", "")) == "w")[0]
	var wolf := act("2014", "wolf", "Bite")
	var state := {"target": "Eri", "target_dev": "dev1"}
	var goes := DmCard.save_with(mv, state, wolf)
	ok("the wolf's bite: its save goes with it", goes.rec.conds == ["Prone"] and goes.dmg == 0, goes)
	var lines := DmCard.save_lines(th, goes, "Eri", [])
	ok("…said on the card", lines.size() == 1 and lines[0][0] == "Then a STR save, DC 11, or Prone", lines)
	var rolls := []
	var sg := DmCard.save_with(mv, state, act("2014", "giant-spider", "Bite"))
	lines = DmCard.save_lines(th, sg, "Eri", rolls)
	ok("…a spider's poison rolled with the hit", int(sg.dmg) >= 2 and int(sg.dmg) <= 16 and lines.size() == 3 and str(lines[1][0]).begins_with("If it brings them to 0 HP: stable") and rolls.size() == 1 and str(lines[2][0]).ends_with("= %d poison" % int(sg.dmg)), lines)
	var send := {"attack": "Bite", "dmg": 7, "type": "piercing", "by": {"piercing": 7}, "dc": false, "crit": false, "ac": 16, "roll": 25, "miss": false, "to": "Eri", "to_dev": "dev1", "to_id": "eri", "goes": goes}
	state["send"] = send
	var row: Control = DmCard._send_row(mv, tk, state)
	var words := func(c: Control) -> Array: return c.find_children("*", "Label", true, false).map(func(l): return l.text) if c != null else []
	ok("Send says it asks too", "Send 7 to Eri and ask ›" in words.call(row), words.call(row))
	root.add_child(row)
	_press(row, "Send 7 to Eri and ask ›")
	var hit: Dictionary = net.log_entry(str(state.get("sent", "")))
	var sv: Dictionary = net.log_entry(str(state.get("goes_sent", {}).get("id", "")))
	ok("sent: the hit, then its save linked to it", int(hit.get("dmg", 0)) == 7 and hit.get("ask", false) != true and sv.get("ask", false) and str(sv.get("with", "")) == str(hit.id) and sv.save_ab == "str" and int(sv.dc) == 11 and sv.cond_fail == "Prone", [hit, sv])
	row.queue_free()
	row = DmCard._send_row(mv, tk, state)
	root.add_child(row)
	var l: Array = words.call(row)
	ok("Eri is rolling, with Roll it here and Skip the save", "Eri is rolling…" in l and "Roll it here" in l and "Skip the save" in l and "Type the number" in l and "STR save, DC 11, or Prone" in l, l)
	state.merge({"lines": [], "typing": -1})
	mv.card_state["w"] = state
	mv._sel = mv._token_index("w")
	mv.card_for = "w"
	mv._show_token_bar()
	await _frames()
	ok("the map's card counts as showing it", mv.asked_open(str(sv.id)) and not mv.asked_open("another"), [mv._sel, mv._card_node])
	_press(row, "Roll it here")
	ok("Roll it here: a d20 to their phone", int(state.goes_sent.get("typed", 0)) in range(1, 21), state.goes_sent)
	net.log_put({"id": str(sv.id), "taken": 0, "saved": false, "save_only": true, "note": "STR save: d20 (3) + 0 = 3 vs DC 11: failed (now prone)"})
	row.queue_free()
	row = DmCard._send_row(mv, tk, state)
	root.add_child(row)
	l = words.call(row)
	ok("…then what came of it, with its own Undo", "STR save: d20 (3) + 0 = 3 vs DC 11: failed (now prone)" in l and "Undo the save" in l, l)
	row.queue_free()
	# One it doesn't ask.
	var gk: Dictionary = mv._tokens().filter(func(x): return str(x.get("id", "")) == "g")[0]
	net.sheets["dev1"].identity["species"] = "Elf"
	var gs := {"target": "Eri", "target_dev": "dev1", "send": send.merged({"attack": "Claws", "goes": DmCard.save_with(mv, state, act("2014", "ghoul", "Claws"))}, true)}
	row = DmCard._send_row(mv, gk, gs)
	root.add_child(row)
	ok("an elf and a ghoul: only the damage", "Send 7 to Eri ›" in words.call(row), words.call(row))
	_press(row, "Send 7 to Eri ›")
	row.queue_free()
	row = DmCard._send_row(mv, gk, gs)
	ok("…and it says why", "No save: Eri is an elf." in words.call(row) and not gs.has("goes_sent"), words.call(row))
	row.free()
	# 2024's wolf: Prone, no save.
	var ws := {"target": "Eri", "target_dev": "dev1", "send": send.merged({"goes": DmCard.save_with(mv, state, act("2024", "wolf", "Bite"))}, true)}
	row = DmCard._send_row(mv, tk, ws)
	root.add_child(row)
	_press(row, "Send 7 to Eri ›")
	ok("2024's wolf: Prone with the hit, nothing asked", "Prone" in conds(net, "eri") and not ws.has("goes_sent"), [conds(net, "eri"), ws.get("goes_sent")])
	row.queue_free()
	row = DmCard._send_row(mv, tk, ws)
	root.add_child(row)
	_press(row, "Undo")
	ok("…Undo takes it off", not "Prone" in conds(net, "eri"), conds(net, "eri"))
	row.queue_free()
	# A Shield made it miss: "Undo the damage" on the reaction's card is a fix_hit too (the review of 5d2cc9e).
	var xs := {"target": "Eri", "target_dev": "dev1", "send": send.merged({"goes": DmCard.save_with(mv, state, act("2024", "wolf", "Bite"))}, true)}
	row = DmCard._send_row(mv, tk, xs)
	root.add_child(row)
	_press(row, "Send 7 to Eri ›")
	var was_on: bool = "Prone" in conds(net, "eri")
	net.fix_hit(str(xs.sent), -1, "Shield")
	ok("…and a Shield that made it miss does too", was_on and not "Prone" in conds(net, "eri"), conds(net, "eri"))
	row.queue_free()
	# The DM's own "Failed" for a power with damage: what else a failure does goes with it (Wing Attack: Prone).
	var wing := {}
	for k in ["adult-red-dragon", "ancient-red-dragon"]:
		wing = act("2014", k, "Wing Attack")
		if not wing.is_empty():
			break
	var fs := {"target": "Eri", "target_dev": "dev1", "send": {"attack": "Wing Attack", "dmg": 15, "type": "bludgeoning", "by": {"bludgeoning": 15}, "dc": true, "dc_n": 22, "dc_ab": "DEX", "half": false, "to": "Eri", "to_dev": "dev1", "to_id": "eri", "rec": MS.read(wing), "where": MS.where(wing)}}
	row = DmCard._send_row(mv, tk, fs)
	root.add_child(row)
	_press(row, "Failed: send 15 ›")
	ok("the DM's own Failed: Wing Attack's Prone goes with it", fs.has("sent") and "Prone" in conds(net, "eri"), [fs.get("sent"), conds(net, "eri")])
	net.fix_hit(str(fs.get("sent", "")), -1, "Undo")
	ok("…and its Undo takes both back", not "Prone" in conds(net, "eri"), conds(net, "eri"))
	row.queue_free()
	# Until the start of the monster's next turn (2024's wyvern).
	var vs := {"target": "Eri", "target_dev": "dev1", "send": send.merged({"attack": "Sting", "goes": DmCard.save_with(mv, state, act("2024", "wyvern", "Sting"))}, true)}
	row = DmCard._send_row(mv, tk, vs)
	root.add_child(row)
	_press(row, "Send 7 to Eri ›")
	ok("2024's wyvern: Poisoned, held by its turns", "Poisoned" in conds(net, "eri") and Fight.mast_by(Fight.entry(net.fight, "eri"), "Held").size() == 1, Fight.entry(net.fight, "eri"))
	row.queue_free()
	# 2014's bearded devil: "Each time the devil hits the wounded target with this attack, the damage dealt by the wound
	# increases": no second save (the review, 2026-12-25).
	var glaive := DmCard.save_with(mv, state, act("2014", "bearded-devil", "Glaive")).merged({"from_id": "w"})
	net.harm_put("eri", glaive.rec.harm, "old", tk)
	var ds := {"target": "Eri", "target_dev": "dev1", "send": send.merged({"attack": "Glaive", "goes": glaive}, true)}
	row = DmCard._send_row(mv, tk, ds)
	root.add_child(row)
	_press(row, "Send 7 to Eri ›")
	row.queue_free()
	row = DmCard._send_row(mv, tk, ds)
	ok("a devil's hit on one it wounded already: no save, the wound grows, and the card says so", not ds.has("goes_sent") and str(Fight.entry(net.fight, "eri").harm[0].dice) == "2d10" and "No save: Eri is wounded already, and the wound grows." in words.call(row), [Fight.entry(net.fight, "eri").get("harm"), words.call(row)])
	row.free()
	net.fix_hit(str(ds.get("sent", "")), -1, "Undo")
	ok("…and its Undo takes only its own share", str(Fight.entry(net.fight, "eri").harm[0].dice) == "1d10", Fight.entry(net.fight, "eri").get("harm"))
	# Every hit with a save, and every one that puts something on, makes a card and a message.
	var bad := []
	for y in ["2014", "2024"]:
		for k in _all_of(y):
			for a in (_all_of(y)[k].get("actions", []) if _all_of(y)[k].get("actions") is Array else []):
				if not a.has("hit"):
					continue
				var gg := DmCard.save_with(mv, {}, a)
				if gg.is_empty():
					continue
				if DmCard.save_lines(th, gg, "", []).is_empty():
					bad.append("%s %s" % [k, a.name])
				elif gg.has("rec") and JSON.parse_string(JSON.stringify(MS.wire(gg.rec))) == null:
					bad.append("%s %s: wire" % [k, a.name])
	ok("every such hit of both books has its lines", bad.is_empty(), bad.slice(0, 5))
	mv.queue_free()

func _press(n: Node, text: String) -> void:
	for l in n.find_children("*", "Label", true, false):
		if l.text == text:
			var c: Node = l
			while c != null and not (c is Control and c.gui_input.get_connections().size()):
				c = c.get_parent()
			for down in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = down
				ev.global_position = (c as Control).get_global_rect().get_center()
				(c as Control).gui_input.emit(ev)
			return
	print("(no \"%s\" to press)" % text)
