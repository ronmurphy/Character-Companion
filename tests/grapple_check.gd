# Grapple and Shove (core/grapple.gd; the turn strip's Action list): the size rule, 2014's
# Athletics with its own advantage, 2024's save DC, and the history's words. Its own character,
# no sample needed.
#   godot --headless --path . -s res://tests/grapple_check.gd
extends SceneTree

const Grapple := preload("res://core/grapple.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Edition := preload("res://core/edition.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Themes := preload("res://ui/themes.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

static func _ab(side: Dictionary) -> Dictionary:
	return {"ab": side.ab, "bonus": side.bonus}

func _initialize() -> void:
	# A level 5 fighter (Proficiency Bonus 3), STR 16 (+3), proficient in Athletics.
	var eri := {"identity": {"name": "Eri", "size": "Medium"}, "meta": {"rules": "2014"},
		"abilities": {"str": {"base": 16.0}, "dex": {"base": 12.0}, "con": {"base": 14.0}, "int": {"base": 10.0}, "wis": {"base": 10.0}, "cha": {"base": 8.0}},
		"classes": [{"name": "Fighter", "level": 5, "hitDie": 10.0}], "modifiers": [{"type": "proficiency", "subType": "athletics"}]}
	var comp: Dictionary = Rules.compute(eri)

	# Sizes: at most one larger than you.
	eq("size letters and words", [Grapple.size_rank("Tiny"), Grapple.size_rank("M"), Grapple.size_rank("large"), Grapple.size_rank(""), Grapple.size_rank("Big")], [0, 2, 3, -1, -1])
	eq("Medium grapples Large, not Huge", [Grapple.size_ok(eri, {"id": "a", "size": "Large"}), Grapple.size_ok(eri, {"id": "b", "size": "Huge"})], [1, 0])
	eq("a size letter on the picture (ogre-L)", Grapple.size_ok(eri, {"id": "c", "art": "ogre-L"}), 1)
	eq("no target: not checked", Grapple.size_ok(eri, {}), -1)
	var nosize: Dictionary = eri.duplicate(true)
	nosize.identity.erase("size")
	eq("the sheet has no size: not checked", Grapple.size_ok(nosize, {"id": "a", "size": "Large"}), -1)
	var small: Dictionary = eri.duplicate(true)
	small.identity.size = "Small"
	eq("Small: Medium yes, Large no", [Grapple.size_ok(small, {"id": "a", "size": "Medium"}), Grapple.size_ok(small, {"id": "b", "size": "L"})], [1, 0])

	# 2014: the sheet's Athletics, and its advantage from the sheet.
	eq("Athletics: STR 3 + proficiency 3, no advantage", Grapple.athletics(comp), {"total": 6, "mode": "", "prof": true})
	var adv: Dictionary = eri.duplicate(true)
	adv.modifiers.append({"type": "advantage", "subType": "athletics"})
	eq("advantage on Athletics", Grapple.athletics(Rules.compute(adv)).mode, "adv")
	eq("the roll takes it (asked for)", Play.roll_d20(eri, "check", "str", "adv").mode, "adv")
	var nosk := Grapple.athletics({})
	eq("no skills: 0, no mode", [nosk.total, nosk.mode], [0, ""])

	# 2024: DC 8 + STR + Proficiency Bonus; the edition from the sheet or the table's lock.
	eq("save DC 8 + 3 + 3", Grapple.dc(eri, comp), 14)
	# A 2024 monk's Dexterous Attacks: DEX for the DC when it's better, with Martial Arts on.
	var dc_of := func(y: String, st: float, items := []) -> int:
		var m: Dictionary = eri.duplicate(true)
		m.merge({"meta": {"rules": y}, "classes": [{"name": "Monk", "level": 5, "hitDie": 8.0}], "items": items}, true)
		m.abilities.merge({"str": {"base": st}, "dex": {"base": 18.0}}, true)
		return Grapple.dc(m, Rules.compute(m))
	eq("a 2024 monk: 8 + DEX 4 + 3; STR when that's better", [dc_of.call("2024", 10.0), dc_of.call("2024", 20.0)], [15, 16])
	eq("…not with a shield up, nor in 2014", [dc_of.call("2024", 10.0, [{"name": "Shield", "equipped": true, "armor": {"type": "shield", "ac": 2}}]), dc_of.call("2014", 10.0)], [11, 11])
	eq("edition: the sheet's", Edition.of(eri), "2014")
	Edition.lock = "2024"
	eq("edition: the table's lock wins", Edition.of(eri), "2024")
	Edition.lock = ""

	# The history's words (ui/combat_log.gd).
	var t: Dictionary = Themes.get_theme("obsidian")
	var w14: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Goblin", "what": "Grapple", "rules": "2014", "roll": 17, "size": 1}, t)
	eq("2014 grapple", [w14[0], w14[1]], ["Eri → Goblin · Grapple", "Athletics 17: Goblin's Athletics or Acrobatics to beat it"])
	var w24: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Goblin", "what": "Grapple", "rules": "2024", "dc": 13, "size": 1}, t)
	eq("2024 grapple", w24[1], "STR or DEX save DC 13; on a fail, Grappled (escape DC 13)")
	var sh24: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Goblin", "what": "Shove", "how": "prone", "rules": "2024", "dc": 13, "size": 1}, t)
	eq("2024 shove, Prone", [sh24[0], sh24[1]], ["Eri → Goblin · Shove: knock Prone", "STR or DEX save DC 13; on a fail, Prone"])
	var push: Array = CombatLog.words({"k": "grapple", "who": "Eri", "what": "Shove", "how": "push", "rules": "2014", "roll": 9, "size": -1}, t)
	eq("2014 shove, no target, size unchecked", [push[0], push[1]], ["Eri · Shove: push 5 ft", "Athletics 9: the target's Athletics or Acrobatics to beat it · size not checked (at most one size larger)"])
	var undone: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Goblin", "what": "Grapple", "rules": "2024", "dc": 13, "undone": true}, t)
	eq("undone", [str(undone[1]).begins_with("undone · was "), undone[2] == t.text2], [true, true])

	# The target's side, a monster's (the user, 2026-12-11: the DM couldn't roll its Athletics):
	# its better skill (2014) or save (2024), from the stat block (data/srd_monsters.json).
	var M = load("res://core/monsters.gd")
	var armor: Dictionary = M.stats("animated-armor")
	var cap: Dictionary = M.stats("bandit-captain")
	eq("2014, Animated Armor: STR +2 beats DEX +0", _ab(Grapple.monster_side(armor, {"rules": "2014"})), {"ab": "Athletics", "bonus": 2})
	eq("2014, Bandit Captain: its Athletics +4 (DEX +3)", _ab(Grapple.monster_side(cap, {"rules": "2014"})), {"ab": "Athletics", "bonus": 4})
	eq("2024, Bandit Captain: its DEX save +5 (STR +4)", _ab(Grapple.monster_side(cap, {"rules": "2024"})), {"ab": "DEX save", "bonus": 5})
	eq("2014: beat it; a tie holds", [Grapple.player_wins({"rules": "2014", "roll": 17}, 16), Grapple.player_wins({"rules": "2014", "roll": 17}, 17)], [true, false])
	eq("2024: under the DC fails the save", [Grapple.player_wins({"rules": "2024", "dc": 13}, 12), Grapple.player_wins({"rules": "2024", "dc": 13}, 13)], [true, false])
	eq("what a win puts on", [Grapple.condition({"what": "Grapple"}), Grapple.condition({"what": "Shove", "how": "prone"}), Grapple.condition({"what": "Shove", "how": "push"})], ["Grappled", "Prone", ""])
	var rolled: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Animated Armor", "what": "Shove", "how": "prone", "rules": "2014", "roll": 17, "size": 1,
		"them": {"ab": "Athletics", "d": 9, "b": 2, "tot": 11}, "won": true}, t)
	eq("the history after the DM's roll", rolled[1], "Athletics: d20 (9) + 2 = 11 vs Eri's 17: Animated Armor is Prone")
	var held: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Goblin", "what": "Grapple", "rules": "2024", "dc": 13, "size": 1,
		"them": {"ab": "DEX save", "d": 15, "b": 2, "tot": 17}, "won": false, "call": true}, t)
	eq("2024, it saved, the DM's call", held[1], "DEX save: d20 (15) + 2 = 17 vs DC 13: Goblin resists · the DM's call")
	# The target's conditions on a player's attack (ui/sheet.gd _target_fx → Play.roll_d20 more).
	var AM = load("res://core/attack_mode.gd")
	var near: Dictionary = AM.mode([], [{"n": "Prone", "left": -1}], 1, false, "Goblin")
	var far: Dictionary = AM.mode([], [{"n": "Prone", "left": -1}], 4, false, "Goblin")
	eq("Prone beside you: advantage; far: disadvantage", [near.mode, far.mode], [1, -1])
	eq("Grappled: nothing for the attacker", AM.mode([], [{"n": "Grappled"}], 1, false, "Goblin").mode, 0)
	var rr: Dictionary = Play.roll_d20(eri, "attack", "", "", {"adv": near.adv, "dis": near.dis})
	eq("the roll takes it, with the reason", [rr.mode, str(rr.why).contains("prone")], ["adv", true])
	var both: Dictionary = Play.roll_d20(eri, "attack", "", "", {"adv": near.adv, "dis": ["Goblin is invisible"]})
	eq("advantage and disadvantage cancel", both.mode, "")
	_net_part.call_deferred()

# The DM's device rolls it (ui/hit_card.gd grapple_roll): once, into the player's line, and a win's
# condition on the token in the fight; the DM's overrule flips both.
func _net_part() -> void:
	var Fight = load("res://core/fight.gd")
	var HitCard = load("res://ui/hit_card.gd")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = ""
	net.shared_file = "g.jpg"
	net.ch = {"maps": [{"map": "user://g.jpg", "table": true, "tokens": [{"id": "ar", "name": "Animated Armor", "art": "animated-armor", "c": 3, "r": 3},
		{"id": "pc", "name": "Eri", "owner": "y", "c": 4, "r": 3}, {"id": "gn", "name": "Gwark", "owner": "z", "c": 5, "r": 3}]}]}
	net.fight = Fight.start(net.ch.maps[0].tokens, net.device_id())
	var e := {"id": "g1", "k": "grapple", "who": "Eri", "to": "Animated Armor", "to_id": "ar", "what": "Shove", "how": "prone", "rules": "2014", "roll": 30, "size": 1, "dev": "y",
		"at": Time.get_unix_time_from_system()}
	net.log_put(e)
	var conds := func(id: String) -> Array:
		return Fight.entry(net.fight, id).get("conds", []).map(func(c): return str(c.n))
	var line: Dictionary = net.log_entry("g1")
	eq("the DM's device rolled it as it came", [line.has("them"), line.get("won"), str(line.get("them", {}).get("ab", ""))], [true, true, "Athletics"])
	eq("a 30 wins: Prone on the armor", conds.call("ar"), ["Prone"])
	eq("once only", HitCard.grapple_roll(net, line), {})
	HitCard.grapple_flip(net, line)
	eq("the DM's call: it resists, Prone off", [net.log_entry("g1").won, net.log_entry("g1").call, conds.call("ar")], [false, true, []])
	HitCard.grapple_flip(net, net.log_entry("g1"))
	eq("and back", [net.log_entry("g1").won, conds.call("ar")], [true, ["Prone"]])
	net.log_put({"id": "g1", "undone": true})
	eq("the player took it back: Prone off", conds.call("ar"), [])
	# A won push moves the target one square straight away from the player's token (Eri at 4,3 →
	# the armor from 3,3 to 2,3); the DM's overrule puts it back; no room: it stays.
	var g5 := {"id": "g5", "k": "grapple", "who": "Eri", "to": "Animated Armor", "to_id": "ar", "what": "Shove", "how": "push", "rules": "2014", "roll": 40, "size": 1, "dev": "y",
		"at": Time.get_unix_time_from_system()}
	net.log_put(g5)
	var at := func() -> Array:
		var x: Dictionary = net.table_token("ar")
		return [int(x.c), int(x.r)]
	eq("pushed: 3,3 → 2,3, its old square kept", [at.call(), net.log_entry("g5").pushed], [[2, 3], [3, 3]])
	HitCard.grapple_flip(net, net.log_entry("g5"))
	eq("overruled: back at 3,3", [at.call(), net.log_entry("g5").pushed], [[3, 3], false])
	net.table_token("pc").c = 2
	net.table_token("gn").c = 4
	HitCard.grapple_flip(net, net.log_entry("g5"))
	eq("from the other side, Gwark in the way: no room, it stays", [at.call(), net.log_entry("g5").pushed], [[3, 3], "blocked"])
	net.log_put({"id": "g5", "undone": true})
	net.table_token("pc").c = 4
	net.table_token("gn").c = 5
	# The DM's own die typed (the card's "I rolled"): the sum and who wins again.
	var g4 := {"id": "g4", "k": "grapple", "who": "Eri", "to": "Animated Armor", "to_id": "ar", "what": "Grapple", "rules": "2014", "roll": 15, "size": 1, "dev": "y",
		"at": Time.get_unix_time_from_system()}
	net.log_put(g4)
	HitCard.grapple_typed(net, g4, 20)
	eq("typed 20: 22 beats 15, it resists, not Grappled", [net.log_entry("g4").them.tot, net.log_entry("g4").won, conds.call("ar").has("Grappled")], [22, false, false])
	HitCard.grapple_typed(net, g4, 1)
	eq("typed 1: 3, Grappled", [net.log_entry("g4").them.tot, net.log_entry("g4").won, conds.call("ar").has("Grappled")], [3, true, true])
	net.log_put({"id": "g4", "undone": true})
	# Escape (the monster card's "Escape ›"): free on a good enough roll, Grappled off; still held, it stays.
	var g6 := {"id": "g6", "k": "grapple", "who": "Eri", "to": "Animated Armor", "to_id": "ar", "what": "Grapple", "rules": "2024", "dc": 13, "size": 1, "dev": "y",
		"at": Time.get_unix_time_from_system(), "them": {"ab": "STR save", "d": 2, "b": 2, "tot": 4}, "won": true}
	net.log_put(g6)
	HitCard.grapple_cond(net, g6, true)
	eq("held: the card's escape row finds it", str(HitCard.grapple_on(net, "ar").get("id", "")), "g6")
	var tries := 0
	var x: Dictionary = {}
	while tries < 40:
		x = HitCard.grapple_escape(net, "ar")
		tries += 1
		if x.is_empty() or x.free:
			break
		eq("still held after %d" % tries, [conds.call("ar").has("Grappled"), x.tot < 13], [true, true])
	eq("free at last: Grappled off, the line says so", [x.get("free"), conds.call("ar").has("Grappled"), net.log_entry("g6").escaped is Dictionary, HitCard.grapple_on(net, "ar").is_empty()], [true, false, true, true])
	eq("the history's words", CombatLog.words(net.log_entry("g6"), load("res://ui/themes.gd").get_theme("obsidian"))[1].contains("then it escaped"), true)
	# The player holding it goes down: it ends by itself.
	var g7 := g6.duplicate(true)
	g7.id = "g7"
	g7.erase("escaped")
	net.log_put(g7)
	HitCard.grapple_cond(net, g7, true)
	net.log_put({"id": "h1", "k": "hit", "from": "Animated Armor", "to": "Eri", "to_dev": "y", "dmg": 30, "at": Time.get_unix_time_from_system()})
	net.log_put({"id": "h1", "taken": 30, "down": true})
	eq("Eri went down: the grapple ended, Grappled off", [str(net.log_entry("g7").get("ended", "")).contains("went down"), conds.call("ar").has("Grappled")], [true, false])
	# The scan's fixes (2026-12-11 16:30): the DM took Grappled off by hand: no Escape row; an overrule
	# after the player took it back does nothing; a player down by their own HP lets go.
	var g8 := g6.duplicate(true)
	g8.id = "g8"
	net.log_put(g8)
	HitCard.grapple_cond(net, g8, true)
	eq("held again: Escape shows", str(HitCard.grapple_on(net, "ar").get("id", "")), "g8")
	net.fight_op({"op": "cond", "id": "ar", "n": "Grappled", "on": false, "left": -1})
	eq("the DM took Grappled off: no Escape row", HitCard.grapple_on(net, "ar").is_empty(), true)
	net.log_put({"id": "g8", "undone": true})
	HitCard.grapple_flip(net, net.log_entry("g8"))
	eq("taken back, then the DM's overrule: nothing put on", [conds.call("ar").has("Grappled"), net.log_entry("g8").won], [false, true])
	var g9 := g6.duplicate(true)
	g9.id = "g9"
	g9.dev = "z"
	net.log_put(g9)
	HitCard.grapple_cond(net, g9, true)
	net.log_put({"id": "h2", "k": "hit", "own": true, "from": "Gwark", "to": "Gwark", "to_dev": "z", "taken": 40, "down": true, "at": Time.get_unix_time_from_system()})
	eq("Gwark down by his own HP: his grapple ended", [str(net.log_entry("g9").get("ended", "")).contains("went down"), conds.call("ar").has("Grappled")], [true, false])
	var p := {"id": "g2", "k": "grapple", "who": "Eri", "to": "Gwark", "to_id": "gn", "what": "Grapple", "rules": "2014", "roll": 12, "size": -1, "dev": "y", "at": Time.get_unix_time_from_system()}
	net.log_put(p)
	eq("a player as the target: not rolled (out loud)", net.log_entry("g2").has("them"), false)
	var old := {"id": "g3", "k": "grapple", "who": "Eri", "to": "Animated Armor", "to_id": "ar", "what": "Grapple", "rules": "2014", "roll": 30, "size": 1, "dev": "y", "at": 1000.0}
	net.log_put(old)
	eq("one from long ago: not rolled", net.log_entry("g3").has("them"), false)
	# The player's device: the DM's roll comes back into its line, and a note says how it went.
	var cards := func() -> int:
		var cl = root.get_node_or_null("HitCards")
		return cl.get_node("Box").get_children().filter(func(x): return not x.is_queued_for_deletion()).size() if cl != null else 0
	for c in root.get_children():
		if c.name == "HitCards":
			c.free()
	net.role = "guest"
	net._dm = "dmdev"
	net._log_merge({"id": "p1", "k": "grapple", "who": "Eri", "to": "Goblin", "to_id": "ar", "what": "Grapple", "rules": "2014", "roll": 15, "size": 1, "dev": net.device_id(), "at": Time.get_unix_time_from_system()})
	eq("the player's own line: no card yet", cards.call(), 0)
	net._log_merge({"id": "p1", "them": {"ab": "Athletics", "d": 4, "b": 2, "tot": 6}, "won": true})
	eq("the DM's roll came: a note", cards.call(), 1)
	net._log_merge({"id": "p1", "them": {"ab": "Athletics", "d": 4, "b": 2, "tot": 6}, "won": true})
	eq("the same again: no second note", cards.call(), 1)
	net._log_merge({"id": "p1", "won": false, "call": true})
	eq("the DM overruled it: another note", cards.call(), 2)
	net._log_merge({"id": "p1", "them": {"ab": "Athletics", "d": 18, "b": 2, "tot": 20, "typed": true}, "won": false, "call": false})
	eq("the DM typed its die: another note", cards.call(), 3)
	# The player's backup in the history (ui/combat_log.gd "Roll my save"): a save the DM asked of
	# this device, never rolled; not while its card is on its way or open, not once taken.
	var asked := {"id": "s1", "k": "hit", "ask": true, "save_ab": "dex", "dc": 13, "to_dev": net.device_id(), "from": "Pit trap", "dmg": 0}
	eq("asked of me, not rolled: the button", net.save_missed(asked), true)
	eq("asked of another player: none", net.save_missed({"id": "s2", "k": "hit", "ask": true, "to_dev": "other"}), false)
	net._save_pads["s1"] = null
	eq("its card on the way or open: none", net.save_missed(asked), false)
	net._save_pads.erase("s1")
	asked["taken"] = 0
	eq("rolled: none", net.save_missed(asked), false)
	net.role = ""
	for c in root.get_children():
		if c.name == "HitCards":
			c.free()
	print("grapple: %d failed" % fails)
	quit(1 if fails else 0)
