# The Help action gives an ally advantage (both years' free rules; my pick A of
# mockups/shots/app/help-action-options.jpg, 2026-12-15): kept in the fight on the foe ("help") or
# the ally ("help_check") until the helper's next turn starts; used up by the roll it counts for.
# core/fight.gd help_*, core/table_net.gd ops help / help_used / help_off.
#   godot --headless --path . -s res://tests/help_check.gd
extends SceneTree

const Fight := preload("res://core/fight.gd")
const Net := preload("res://core/table_net.gd")
const Play := preload("res://core/play.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _e(id: String, name: String, dev: String, init: int) -> Dictionary:
	return {"id": id, "name": name, "dev": dev, "art": "", "color": "", "init": init, "d": 10, "tie": 10, "conds": []}

func _fight(me: String) -> Dictionary:
	return {"on": true, "id": "f1", "round": 1, "cur": "holt",
		"list": [_e("holt", "Holt", me, 20), _e("gob", "Goblin 1", "", 15), _e("eri", "Eri", "dev-eri", 12), _e("kas", "Kas", "dev-kas", 8)]}

func _initialize() -> void:
	# ---- 1. the fight's record ----
	var f := _fight("dev-holt")
	ok("1. 2014: Holt helps Eri's attack on the goblin", Fight.help_add(f, "gob", "help", {"by": "holt", "name": "Holt", "for": "eri"}))
	ok("1. …it counts for Eri", Fight.help_for(Fight.entry(f, "gob"), "eri").get("by", "") == "holt")
	ok("1. …not for Kas", Fight.help_for(Fight.entry(f, "gob"), "kas").is_empty())
	ok("1. …nor for Holt himself", Fight.help_for(Fight.entry(f, "gob"), "holt").is_empty())
	ok("1. Eri's attack uses it up", Fight.help_use(f, "gob", "help", "holt") and Fight.help_for(Fight.entry(f, "gob"), "eri").is_empty() and not Fight.entry(f, "gob").has("help"))
	Fight.help_add(f, "gob", "help", {"by": "holt", "name": "Holt", "for": ""})
	ok("1. 2024: any ally's next attack", Fight.help_for(Fight.entry(f, "gob"), "kas").get("name", "") == "Holt" and Fight.help_for(Fight.entry(f, "gob"), "eri").get("name", "") == "Holt")
	Fight.help_add(f, "gob", "help", {"by": "holt", "name": "Holt", "for": ""})
	ok("1. Help again on the same foe: still one", (Fight.entry(f, "gob").help as Array).size() == 1)
	Fight.help_add(f, "eri", "help_check", {"by": "holt", "name": "Holt", "skill": "Athletics"})
	ok("1. 2024 check Help: Athletics counts", Fight.help_check_for(Fight.entry(f, "eri"), "Athletics").get("by", "") == "holt")
	ok("1. …Stealth doesn't, nor an ability check", Fight.help_check_for(Fight.entry(f, "eri"), "Stealth").is_empty() and Fight.help_check_for(Fight.entry(f, "eri"), "").is_empty())
	Fight.help_add(f, "kas", "help_check", {"by": "holt", "name": "Holt", "skill": ""})
	ok("1. 2014 check Help: any check", not Fight.help_check_for(Fight.entry(f, "kas"), "Stealth").is_empty() and not Fight.help_check_for(Fight.entry(f, "kas"), "").is_empty())
	# Turns go round: still there on the others' turns, gone when Holt's next turn starts.
	Fight.next(f)
	Fight.next(f)
	Fight.next(f)
	ok("1. still there on Kas's turn", str(f.cur) == "kas" and Fight.entry(f, "gob").has("help") and Fight.entry(f, "eri").has("help_check"), f)
	Fight.next(f)
	ok("1. Holt's next turn: all his Help is over", str(f.cur) == "holt" and not Fight.entry(f, "gob").has("help") and not Fight.entry(f, "eri").has("help_check") and not Fight.entry(f, "kas").has("help_check"), f)
	Fight.help_add(f, "gob", "help", {"by": "holt", "name": "Holt", "for": ""})
	Fight.remove(f, "holt")
	ok("1. Holt leaves the fight: his Help goes with him", not Fight.entry(f, "gob").has("help"), Fight.entry(f, "gob"))

	# ---- 2. the advantage on the roll ----
	var ch := {"id": "eri", "identity": {"name": "Eri"}, "state": {}}
	var fx := Play.d20_effects(ch, "attack", "", "", {"adv": ["Holt's Help"]})
	ok("2. the roll's advantage says whose", fx.adv == ["Holt's Help"], fx)

	# ---- 3. the ops on the host: who may, and what each does ----
	var net = Net.new()
	net.role = "host"
	var me: String = Net.device_id()
	net.fight = _fight(me)
	ok("3. Holt's turn on this device", net.is_my_turn())
	net._fight_apply_one("dev-kas", {"op": "help", "kind": "attack", "id": "gob", "by": "holt", "for": ""})
	ok("3. Kas's device can't Help in Holt's name", not Fight.entry(net.fight, "gob").has("help"))
	net._fight_apply_one(me, {"op": "help", "kind": "attack", "id": "holt", "by": "holt", "for": ""})
	ok("3. nor can Holt help himself", not Fight.entry(net.fight, "holt").has("help"))
	net.fight_op({"op": "help", "kind": "attack", "id": "gob", "by": "holt", "for": "eri"})
	ok("3. Holt's own device: on the goblin, for Eri", Fight.help_for(Fight.entry(net.fight, "gob"), "eri").get("name", "") == "Holt", Fight.entry(net.fight, "gob"))
	ok("3. …in the history", net.combat_log.any(func(x): return str(x.get("text", "")).contains("Holt distracts Goblin 1: Eri's first attack")), net.combat_log)
	net._fight_apply_one("dev-x", {"op": "help_used", "id": "gob", "kind": "attack", "by": "holt"})
	ok("3. a device not in the fight can't use it up", Fight.entry(net.fight, "gob").has("help"))
	net._fight_apply_one("dev-eri", {"op": "help_used", "id": "gob", "kind": "attack", "by": "holt"})
	ok("3. Eri's attack used it", not Fight.entry(net.fight, "gob").has("help"))
	net.fight_op({"op": "help", "kind": "check", "id": "eri", "by": "holt", "skill": "Athletics"})
	ok("3. a check Help on Eri", Fight.help_check_for(Fight.entry(net.fight, "eri"), "Athletics").get("name", "") == "Holt")
	net._fight_apply_one("dev-kas", {"op": "help_off", "by": "holt"})
	ok("3. Kas's device can't take Holt's Help back", Fight.entry(net.fight, "eri").has("help_check"))
	net.fight_op({"op": "help_off", "by": "holt"})
	ok("3. Holt's Not used after all: gone", not Fight.entry(net.fight, "eri").has("help_check"))
	net.fight_op({"op": "help", "kind": "attack", "id": "gob", "by": "holt", "for": ""})
	net.fight_op({"op": "set_turn", "id": "eri"})
	net.fight_op({"op": "set_turn", "id": "holt"})
	ok("3. the DM makes it Holt's turn again: his Help is over", not Fight.entry(net.fight, "gob").has("help"), Fight.entry(net.fight, "gob"))
	print("help: %d failed" % failed)
	quit(1 if failed else 0)
