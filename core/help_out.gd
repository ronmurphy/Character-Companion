# Help on a check outside a fight, until it's used (the user, 2026-12-15: "yes, the help check is a
# good idea"). SRD 5.1, Working Together: the one leading the effort "can make an ability check with
# advantage", and a helper must be able to try the task alone. SRD 5.2, Help: one of your skill or tool
# proficiencies, and an ally near enough. In a fight it takes the Help action and is kept in the fight
# (core/fight.gd help_add); out of one there are no turns to count, so it's kept on the characters:
#   the one helped: state.helped = [{by (the helper's device), name, skill, ab, knows, at}]
#   the helper: state.helping = {dev, name, skill, ab, at}, one at a time
# Gone when a check uses it, when either says so, and when a fight starts, a rest is taken
# (core/play.gd) or an hour has passed (a Help forgotten since last week isn't on tonight's check).
# core/table_net.gd help_out sends it; ui/help_out.gd is its screen.
extends RefCounted

const Fight := preload("res://core/fight.gd")
const U := preload("res://core/util.gd")

const LASTS := 3600  # seconds, by this device's own clock

# Whether this device's player is at a table and in no fight, running or waiting.
static func at_ease(net) -> bool:
	return net != null and str(net.role) != "" and (net.my_fight() as Dictionary).is_empty()

static func _st(ch: Dictionary) -> Dictionary:
	return ch.state if ch.get("state") is Dictionary else {}

static func _fresh(x) -> bool:
	return x is Dictionary and Time.get_unix_time_from_system() - U.num(x.get("at", 0)) < LASTS

# The Help on this character's next check, oldest first; [] in a fight or at no table.
static func on_me(net, ch: Dictionary) -> Array:
	var l = _st(ch).get("helped")
	return (l as Array).filter(_fresh) if l is Array and at_ease(net) else []

# Who this character is helping, {} when nobody.
static func helping(net, ch: Dictionary) -> Dictionary:
	var x = _st(ch).get("helping")
	return x if _fresh(x) and at_ease(net) else {}

# One helper's Help put on this character; the same helper's earlier one goes.
static func add(ch: Dictionary, rec: Dictionary) -> void:
	off(ch, str(rec.get("by", "")))
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	var l: Array = ch.state.get("helped", []) if ch.state.get("helped") is Array else []
	rec["at"] = Time.get_unix_time_from_system()
	l.append(rec)
	ch.state["helped"] = l

static func off(ch: Dictionary, by: String) -> bool:
	var l = _st(ch).get("helped")
	if not (l is Array):
		return false
	var left: Array = (l as Array).filter(func(x): return x is Dictionary and str(x.get("by", "")) != by)
	if left.is_empty():
		ch.state.erase("helped")
	else:
		ch.state["helped"] = left
	return left.size() != (l as Array).size()

static func set_helping(ch: Dictionary, dev: String, name: String, skill: String, ab: String) -> void:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	ch.state["helping"] = {"dev": dev, "name": name, "skill": skill, "ab": ab, "at": Time.get_unix_time_from_system()}

static func stop(ch: Dictionary) -> void:
	_st(ch).erase("helping")

# A fight starts, or a rest: nothing of it is left. True when there was something.
static func clear(ch: Dictionary) -> bool:
	var st := _st(ch)
	var had := st.has("helped") or st.has("helping")
	st.erase("helped")
	st.erase("helping")
	return had

# The Help this check gets, in a fight or out of one: core/fight.gd help_got's {bys, name, id, kind},
# with out: true when it's this kind; {} when none. skill, ab, tool, task: as Fight.help_checks.
static func got(net, ch: Dictionary, skill: String, ab := "", tool := "", task := false) -> Dictionary:
	if net == null:
		return {}
	var me: Dictionary = net.my_entry() if net.in_fight() else {}
	if not me.is_empty():
		return Fight.help_got(Fight.help_checks(me, skill, ab, tool, task), str(me.get("id", "")), "check")
	var out: Dictionary = Fight.help_got(Fight.help_checks({"help_check": on_me(net, ch)}, skill, ab, tool, task), "", "check")
	if not out.is_empty():
		out["out"] = true
	return out

# "Athletics", "Strength" or "Thieves' Tools": what the Help is for.
static func what(rec: Dictionary) -> String:
	if str(rec.get("skill", "")) != "":
		return str(rec.skill)
	return str({"str": "Strength", "dex": "Dexterity", "con": "Constitution", "int": "Intelligence", "wis": "Wisdom", "cha": "Charisma"}.get(str(rec.get("ab", "")), ""))
