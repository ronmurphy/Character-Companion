# How hurt somebody is, in words (the user, 2026-12-24): "Bloodied" at half their hit points or fewer (the
# 2024 rules' word, SRD 5.2.1; the 2014 rules have none) and the group's own "Barely standing" at a tenth
# or fewer, or with one left (a goblin's tenth is less than 1); and how hard a hit was, for their size. For the History (house rule "hurt": everyone sees the
# words, never a creature's numbers) and the night's file (core/play_history.gd), which the weekly comic
# takes its poses from.
extends RefCounted

const BLOODIED := "Bloodied"
const BARELY := "Barely standing"

static func word(hp: int, hp_max: int) -> String:
	if hp <= 0 or hp_max <= 0:
		return ""  # down: the line says so itself
	if hp * 10 <= hp_max or (hp == 1 and hp_max > 1):
		return BARELY
	return BLOODIED if hp * 2 <= hp_max else ""

# A hit for its target's size: under a tenth of their hit points, under a quarter, under half, or more.
static func hard(taken: int, hp_max: int) -> String:
	if taken <= 0 or hp_max <= 0:
		return ""
	return "light" if taken * 10 < hp_max else ("solid" if taken * 4 < hp_max else ("heavy" if taken * 2 < hp_max else "huge"))

# After a line of the History (a hit that did damage, a heal): the word, or "".
static func of_line(e: Dictionary) -> String:
	if not e.has("hp") or not e.has("hp_max") or e.get("undone", false) == true or e.get("dead", false) == true or not str(e.get("k", "")) in ["hit", "heal"]:
		return ""
	if int(e.get("taken", e.get("got", 0))) <= 0:
		return ""  # a miss, or no healing: as they were
	return word(int(e.hp), int(e.hp_max))

static func hard_of(e: Dictionary) -> String:
	return hard(int(e.get("taken", 0)), int(e.get("hp_max", 0))) if str(e.get("k", "")) == "hit" and e.get("undone", false) != true else ""

# Whether the History says this creature is hurt: a hit on it that did damage and stands. (Healed in full since, a
# rare thing for a monster, it still says so: the players' lines have no hit points.) For Colossus Slayer.
static func seen(log: Array, tk: Dictionary) -> bool:
	return log.any(func(e): return e is Dictionary and str(e.get("k", "")) == "hit" and e.get("undone", false) != true and int(e.get("taken", 0)) > 0 \
		and (str(e.to_id) == str(tk.get("id", "")) if str(e.get("to_id", "")) != "" else str(e.get("to", "")) == str(tk.get("name", "-"))))

# The table's house rule: the players hear it too.
static func on(net) -> bool:
	return net != null and net.house_rule("hurt") == "on"
