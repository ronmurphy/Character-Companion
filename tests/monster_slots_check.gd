# A 2014 monster's spell slots on the DM's card (core/monster_slots.gd, core/monsters.gd day_uses, ui/dm_card.gd
# _day_uses), and the priest's Divine Eminence that spends one (_eminence_row, trait_rider).
# With tests/monster_magic_check.gd's table and helpers. Through tests/all.sh (monster_slots): its own settings. -- OUT_DIR
extends "res://tests/monster_magic_check.gd"

const Slots := preload("res://core/monster_slots.gd")
const DmCast := preload("res://ui/dm_cast.gd")
const SLOTS := 42

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_words()
	await _table()
	_card()
	_eminence()
	mv.queue_free()
	await _frames()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != SLOTS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or SLOTS is old)" % [ran, SLOTS])
		failed += 1
	print("monster_slots: %d failed" % failed)
	quit(1 if failed else 0)

# Every 2014 caster's slots, level 1 up, from its stat block.
func _words() -> void:
	var all := {"acolyte": [3], "androsphinx": [4, 3, 3, 3, 2, 1], "archmage": [4, 3, 3, 3, 3, 1, 1, 1, 1], "cult-fanatic": [4, 3], "druid": [4, 3],
		"guardian-naga": [4, 3, 3, 3, 2, 1], "gynosphinx": [4, 3, 3, 3, 1], "lich": [4, 3, 3, 3, 3, 1, 1, 1, 1], "mage": [4, 3, 3, 3, 1],
		"mummy-lord": [4, 3, 3, 3, 2, 1], "priest": [4, 3, 2], "spirit-naga": [4, 3, 3, 3, 2]}
	for k in all:
		var s: Array = Slots.of(Monsters.stats(k, "2014"))
		ok("%s: %s" % [k, all[k]], s.map(func(x): return x.n) == all[k] and s.map(func(x): return x.level) == range(1, all[k].size() + 1), s)
	ok("a mage's 3rd: its spells", Slots.of(Monsters.stats("mage", "2014"))[2].spells == "counterspell, fireball, fly", Slots.of(Monsters.stats("mage", "2014"))[2])
	ok("an archmage's 1st, without the block's star", Slots.of(Monsters.stats("archmage", "2014"))[0].spells == "detect magic, identify, mage armor, magic missile")
	ok("none for a drow (uses a day), a goblin, 2024's mage", Slots.of(Monsters.stats("drow", "2014")).is_empty() and Slots.of(Monsters.stats("goblin", "2014")).is_empty() and Slots.of(Monsters.stats("mage", "2024")).is_empty())
	ok("a DM's own caster, \"1st-level (2 slots)\"", Slots.of({"traits": [{"name": "Spellcasting", "desc": "It knows:\n2nd-level (1 slot): web.\n1st-level (2 slots): shield, sleep"}]}).map(func(x): return [x.level, x.n, x.spells]) == [[1, 2, "shield, sleep"], [2, 1, "web"]])
	ok("…its other uses a day first, then the slots", Monsters.day_uses({"traits": [{"name": "Spellcasting", "desc": "- 1st level (2 slots): shield"}], "actions": [{"name": "Roar (2/Day)"}]}).map(func(x): return x.name) == ["Roar", "1st level"])
	ok("2024's Divine Aid: 3 a day for a priest", Monsters.day_uses(Monsters.stats("priest", "2024")).any(func(x): return x.name == "Divine Aid" and x.n == 3), Monsters.day_uses(Monsters.stats("priest", "2024")))

func cast_box() -> Control:
	return DmCast.box(mv, gob, Monsters.of(gob), DmCard._state(mv, gob))

# (Its levels, each with its slots: since 2026-12-28 a tap opens the level's spells, ui/dm_cast.gd.)
func slot_chips() -> Array:
	var row := cast_box()
	var got := row.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("level") and words(c)[0].contains("/") and not words(c)[0].contains("day")).map(func(c): return words(c)[0])
	row.free()
	return got

# The level opened, and its count put right by hand: − (one less left) or + (one back).
func count_tap(lv: String, which: String) -> void:
	DmCard._state(mv, gob)["cast_open"] = lv
	var row := cast_box()
	tap(row.find_child(which, true, false))
	row.free()
	DmCard._state(mv, gob).erase("cast_open")

# ---------- the count on the card ----------

func _card() -> void:
	be("mage")
	ok("a mage's card: its slots by level", slot_chips() == ["1st 4/4", "2nd 3/3", "3rd 3/3", "4th 3/3", "5th 1/1"], slot_chips())
	var row := cast_box()
	ok("…under their own name", has_word(words(row), "Spells") and DmCard._day_uses(mv, gob, Monsters.of(gob)) == null, words(row))
	var third: Control = row.find_children("*", "Control", true, false).filter(func(c): return str(c.get_meta("level", "")) == "3rd level")[0]
	ok("…the spells of a level on its chip", str(third.tooltip_text) == "Counterspell, Fireball, Fly", third.tooltip_text)
	row.free()
	count_tap("3rd level", "SlotLess")
	count_tap("3rd level", "SlotLess")
	ok("a Fireball and a Counterspell: 1 of 3 left", slot_chips()[2] == "3rd 1/3", slot_chips())
	count_tap("5th level", "SlotLess")
	ok("its Cone of Cold: none left", slot_chips()[4] == "5th 0/1", slot_chips())
	count_tap("5th level", "SlotMore")
	ok("…a tap again: not cast after all", slot_chips()[4] == "5th 1/1", slot_chips())
	Monsters.rested(gob, false)
	ok("a short rest brings none back", slot_chips()[2] == "3rd 1/3", slot_chips())
	row = DmCard._day_uses(mv, gob, Monsters.of(gob))
	tap(row.find_child("DayNew", true, false))
	row.free()
	ok("New day: all of them", slot_chips() == ["1st 4/4", "2nd 3/3", "3rd 3/3", "4th 3/3", "5th 1/1"], slot_chips())
	be("lich")
	row = cast_box()
	ok("a lich's nine wrap: no wider than a phone's card", slot_chips().size() == 9 and row.get_combined_minimum_size().x <= 300 * K.S, row.get_combined_minimum_size().x / K.S)
	ok("…no Divine Eminence", row.find_child("Eminence", true, false) == null)
	row.free()

# ---------- Divine Eminence ----------

func em_chips() -> Array:
	var row: Control = DmCard._day_uses(mv, gob, Monsters.of(gob))
	var box := row.find_child("Eminence", true, false)
	var got := box.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("eminence")).map(func(c): return words(c)[0]) if box != null else []
	row.free()
	return got

func em_tap(lv: int) -> void:
	var row: Control = DmCard._day_uses(mv, gob, Monsters.of(gob))
	for c in row.find_children("*", "Control", true, false):
		if int(c.get_meta("eminence", 0)) == lv:
			tap(c)
			break
	row.free()

func _eminence() -> void:
	mv.card_state.clear()
	be("priest")
	gob.erase("day")
	var mace := act("priest", "2014", "Mace")
	ok("a priest on its turn: a slot of each level", em_chips() == ["1st: 3d6", "2nd: 4d6", "3rd: 5d6"], em_chips())
	ok("…its mace alone, till it uses it", not hits(mace).has("charge"))
	em_tap(2)
	ok("the 2nd: that slot is spent", slot_chips() == ["1st 4/4", "2nd 2/3", "3rd 2/2"], slot_chips())
	ok("…and the card says what it gives", em_chips() == ["4d6 radiant on its melee hits this turn  ×"], em_chips())
	for n in ["its hit", "another the same turn"]:
		var state := hits(mace)
		var send: Dictionary = state.send
		var by: Dictionary = send.by
		ok("%s: 4d6 radiant beside the mace's own" % n, state.get("charge", {}).get("on", false) and by.keys() == ["bludgeoning", "radiant"] and int(by.radiant) >= 4 and int(by.radiant) <= (48 if send.crit else 24) \
			and int(send.dmg) == int(by.bludgeoning) + int(by.radiant) and str(send.type) == "bludgeoning and radiant", send)
	var state := hits(mace)
	var row := charge_row(state)
	ok("…said under the roll", has_word(words(row), "Divine Eminence: a 2nd-level slot  ×"), words(row))
	tap(row.find_child("Charge", true, false))
	ok("…× takes the dice off that hit", int(state.send.dmg) == int(state.first_dmg) and str(state.send.type) == "bludgeoning", state.send)
	row.free()
	var typed: Control = DmCard._typed(mv, Monsters.of(gob), mace, DmCard._state(mv, gob), gob)
	ok("the DM's own dice: a box for them", has_word(words(typed), "4d6 (Divine Eminence)"), words(typed))
	typed.free()
	ok("not on a ranged attack", DmCard.trait_rider(mv, gob, Monsters.of(gob), {"name": "Bow", "desc": "Ranged Weapon Attack: +2 to hit", "hit": 2, "dmg": [{"dice": "1d6", "type": "piercing"}]}, {}, 0).is_empty())
	em_tap(2)
	ok("a slip: × gives the slot back", slot_chips() == ["1st 4/4", "2nd 3/3", "3rd 2/2"] and em_chips().size() == 3 and not hits(mace).has("charge"), [slot_chips(), em_chips()])
	gob["day"] = {"1st level": 4}
	ok("no 1st-level slot left: the others", em_chips() == ["2nd: 4d6", "3rd: 5d6"], em_chips())
	em_tap(3)
	net.fight.round = int(net.fight.round) + 1
	ok("its next turn: over, the slot spent", em_chips() == ["2nd: 4d6", "3rd: 5d6"] and slot_chips()[2] == "3rd 1/2" and not hits(mace).has("charge"), [slot_chips(), em_chips()])
	net.fight.cur = "eri"
	ok("not on someone else's turn", em_chips().is_empty(), em_chips())
	net.fight.cur = "g1"
