# 2014's Charge, Pounce and Trampling Charge on the DM's card (core/charge.gd, ui/dm_card.gd _charge_after): the trait's
# words read for all 25 stat blocks, its dice and its STR save with the hit after a straight run, the bonus attack at a
# Prone target. (2024's, in the attack's own words: tests/dm_column_check.gd _charge.)
# With tests/monster_magic_check.gd's table and helpers. Through tests/all.sh (charge): its own settings. -- OUT_DIR
extends "res://tests/monster_magic_check.gd"

const Charge := preload("res://core/charge.gd")
const CHARGES := 45

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_words()
	await _table()
	await _boar()
	await _lion()
	await _wereboar()
	mv.queue_free()
	await _frames()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != CHARGES:
		print("FAIL %d checks ran, not %d: one crashed on the way (or CHARGES is old)" % [ran, CHARGES])
		failed += 1
	print("charge: %d failed" % failed)
	quit(1 if failed else 0)

func of(key: String, n: String, y := "2014") -> Dictionary:
	return Charge.of(Monsters.stats(key, y), act(key, y, n))

# [attack, feet, dice, type, DC (0: no save), the bonus attack] for every block that has one.
func _words() -> void:
	var all := {"boar": ["Tusk", 20, "1d6", "slashing", 11, ""], "centaur": ["Pike", 30, "3d6", "piercing", 0, ""],
		"elephant": ["Gore", 20, "", "", 12, "Stomp"], "elk": ["Ram", 20, "2d6", "bludgeoning", 13, ""],
		"giant-boar": ["Tusk", 20, "2d6", "slashing", 13, ""], "giant-elk": ["Ram", 20, "2d6", "bludgeoning", 14, ""],
		"giant-goat": ["Ram", 20, "2d4", "bludgeoning", 13, ""], "giant-sea-horse": ["Ram", 20, "2d6", "bludgeoning", 11, ""],
		"goat": ["Ram", 20, "1d4", "bludgeoning", 10, ""], "gorgon": ["Gore", 20, "", "", 16, "Hooves"], "lion": ["Claw", 20, "", "", 13, "Bite"],
		"mammoth": ["Gore", 20, "", "", 18, "Stomp"], "minotaur": ["Gore", 10, "2d8", "piercing", 14, ""], "minotaur-skeleton": ["Gore", 10, "2d8", "piercing", 14, ""],
		"panther": ["Claw", 20, "", "", 12, "Bite"], "rhinoceros": ["Gore", 20, "2d8", "bludgeoning", 15, ""], "saber-toothed-tiger": ["Claw", 20, "", "", 14, "Bite"],
		"tiger": ["Claw", 20, "", "", 13, "Bite"], "triceratops": ["Gore", 20, "", "", 13, "Stomp"], "unicorn": ["Horn", 20, "2d8", "piercing", 15, ""],
		"warhorse": ["Hooves", 20, "", "", 14, "Hooves"], "wereboar-boar": ["Tusks", 15, "2d6", "slashing", 13, ""], "wereboar-hybrid": ["Tusks", 15, "2d6", "slashing", 13, ""],
		"weretiger-hybrid": ["Claw", 15, "", "", 14, "Bite"], "weretiger-tiger": ["Claw", 15, "", "", 14, "Bite"]}
	for k in all:
		var w: Array = all[k]
		var s := of(k, w[0])
		var got := [w[0], int(s.get("ft", 0)), str(s.get("dice", "-")), str(s.get("type", "-")), int(s.get("rec", {}).get("dc", 0)), str(s.get("then", ""))]
		var rec: Dictionary = s.get("rec", {})
		ok("%s: %s" % [k, w], got == w and (w[4] == 0 or (str(rec.get("ab", "")) == "str" and "Prone" in rec.get("conds", []) and str(rec.get("say", "")) == "" and not rec.has("five"))), [got, s])
	ok("a minotaur pushes too", str(of("minotaur", "Gore").get("rec", {}).get("move", "")).contains("10 feet away"), of("minotaur", "Gore"))
	ok("only the attack it names: not a lion's bite, a minotaur's axe", of("lion", "Bite").is_empty() and of("minotaur", "Greataxe").is_empty() and of("centaur", "Hooves").is_empty())
	ok("nothing for a wolf, or for 2024's boar (its Gore says it)", of("wolf", "Bite").is_empty() and of("boar", "Gore", "2024").is_empty())

# It ran n squares straight at Eri and stands beside her.
func ran_up(n: int) -> void:
	gob["c"] = 9
	gob["target"] = "eri"
	mv.monster_turn["trail"] = range(n + 1).map(func(i): return Vector2i(9 - n + i, 10))
	mv.monster_turn["moved"] = int(mv.monster_turn.get("moved", 0)) + n
	mv.monster_turn["trail_from"] = int(mv.monster_turn.moved) - n

# Rolled till it hits, the same run before each.
func runs(a: Dictionary, n: int) -> Dictionary:
	var state := {}
	for i in 200:
		mv.card_state.clear()
		mv.monster_turn.erase("done")
		mv.monster_turn.erase("bonus")
		ran_up(n)
		state = DmCard._state(mv, gob)
		state.lines = DmCard._roll(Monsters.of(gob), a, mv, state, gob)
		DmCard._charge_after(mv, gob, Monsters.of(gob), a, state)
		if not state.get("send", {}).get("miss", true) and not state.send.crit:
			return state
	return state

func row_words(state: Dictionary) -> Array:
	var r := charge_row(state)
	var w := words(r)
	if r != null:
		r.free()
	return w

func send_it(state: Dictionary, chip: String) -> void:
	var row: Control = DmCard._send_row(mv, gob, state)
	root.add_child(row)
	ok("there to tap: " + chip, chip in words(row), words(row))
	for l in row.find_children("*", "Label", true, false):
		if l.text == chip:
			tap(_up(l))
	await _frames(3)
	row.queue_free()

func _boar() -> void:
	be("boar")
	var tusk := act("boar", "2014", "Tusk")
	var state := runs(tusk, 4)
	var w := row_words(state)
	ok("a boar that ran 20 ft: its 1d6 in the hit", state.get("charge", {}).get("on", false) and int(state.charge.delta) in range(1, 7) and int(state.send.dmg) == int(state.first_dmg) + int(state.charge.delta), [state.get("charge"), state.get("send")])
	ok("…and a STR save with it", state.send.get("goes", {}).get("rec", {}).get("dc") == 11 and str(state.send.goes.from_id) == "g1" and has_word(w, "Then a STR save, DC 11, or Prone") and has_word(w, "It charged: moved 20 ft straight"), w)
	DmCard._charge_set(state, false)
	w = row_words(state)
	ok("× takes both off", not state.send.has("goes") and int(state.send.dmg) == int(state.first_dmg) and has_word(w, "+ Charged: 1d6 slashing, STR save or Prone"), [state.send, w])
	DmCard._charge_set(state, true)
	await send_it(state, "Send %d to Eri and ask ›" % int(state.send.dmg))
	var h: Dictionary = net.log_entry(str(state.get("sent", "")))
	var sv: Dictionary = net.log_entry(str(state.get("goes_sent", {}).get("id", "")))
	ok("sent: the hit and its save, one card for her", int(h.get("dmg", 0)) == int(state.send.dmg) and sv.get("ask", false) and str(sv.get("with", "")) == str(h.get("id", "-")) and str(sv.get("save_ab", "")) == "str" and int(sv.get("dc", 0)) == 11 and str(sv.get("cond_fail", "")) == "Prone", [h, sv])
	state = runs(tusk, 2)
	w = row_words(state)
	ok("10 ft isn't enough: only offered", not state.charge.on and not state.send.has("goes") and has_word(w, "+ Charged: 1d6 slashing, STR save or Prone"), [state.get("charge"), w])
	be("centaur")
	state = runs(act("centaur", "2014", "Pike"), 6)
	ok("a centaur's Pike: dice and no save", state.charge.on and int(state.charge.delta) >= 3 and not state.send.has("goes"), state)

func _lion() -> void:
	be("lion")
	var claw := act("lion", "2014", "Claw")
	var state := runs(claw, 5)
	var w := row_words(state)
	ok("a lion's Pounce: no dice, a STR save, its bite after", state.charge.on and int(state.send.dmg) == int(state.first_dmg) and state.send.goes.rec.dc == 13 and not has_word(w, "Total") and has_word(w, "If Eri is Prone: one Bite attack at them, as a bonus action"), [state.get("send"), w])
	ok("…the count has room for it", DmCard.attack_count(mv, gob) == [1, 2], [DmCard.attack_count(mv, gob), mv.monster_turn])
	state.send["dm_call"] = "miss"
	DmCard._once_put(mv, state)
	ok("…not when the DM calls a miss", DmCard.attack_count(mv, gob) == [1, 1], mv.monster_turn)
	state.send["dm_call"] = "hit"
	DmCard._charge_set(state, false)
	DmCard._once_put(mv, state)
	w = row_words(state)
	ok("× : no save, no bonus attack", not state.send.has("goes") and DmCard.attack_count(mv, gob) == [1, 1] and has_word(w, "+ Charged: STR save or Prone"), [state.send, w])
	state = runs(claw, 1)
	ok("5 ft: only offered", not state.charge.on and DmCard.attack_count(mv, gob) == [1, 1], state.get("charge"))

# Its tusks ask for a save of their own (the curse), so there are two.
func _wereboar() -> void:
	be("wereboar-hybrid")
	var state := runs(act("wereboar-hybrid", "2014", "Tusks"), 3)
	ok("a wereboar's tusks after 15 ft: the curse's save and the charge's", state.send.goes.rec.ab == "con" and state.send.get("also", {}).get("rec", {}).get("ab", "") == "str" and int(state.send.also.rec.dc) == 13, state.get("send"))
	var had: int = net.combat_log.size()
	await send_it(state, "Send %d to Eri and ask ›" % int(state.send.dmg))
	var asked: Array = net.combat_log.filter(func(e): return e.get("ask", false) == true and str(e.get("with", "")) == str(state.get("sent", "-")))
	ok("…both asked, with the hit", asked.map(func(e): return str(e.save_ab)).has("con") and asked.map(func(e): return str(e.save_ab)).has("str") and asked.size() == 2 and net.combat_log.size() == had + 3, asked)
	await send_it(state, "Undo")
	var back: Array = net._note_wait.get("dev1", []).filter(func(x): return str(x.m.t) == "hit_fix").map(func(x): return str(x.m.id))
	ok("…Undo takes the hit and both back", str(state.sent) in back and asked.all(func(e): return str(e.id) in back), [state.sent, back, asked.size()])
