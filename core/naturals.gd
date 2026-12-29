# A player's own d20 that came up 20 or 1, read from a line of the History (core/table_net.gd log_put): the heart it
# gets by itself (ui/combat_log.gd; the user, 2026-12-28: "a heart with a discription of who and what is auto applied
# as a moment in the history"), the same in the night's file (core/play_history.gd), and the 20 on the table's display
# (core/table_display.gd). Every device works it out from the line, so no line of its own is sent.
#   nat: the d20, 1 or 20 (0: neither), on a line whose own number isn't the d20 (a check's total, initiative)
#   roller, who: whose roll it was, their device and name, where neither by_dev nor dev says so
# An attack's d20 is in its rolls ({d}, or an older app's words), a save against a hit in save_roll ({d}).
# Never the DM's dice, nor a line taken back.
extends RefCounted

static var _said_so: RegEx

# [{dev, by: the player's name, n: 20 or 1}], none for most lines; two when an attack and the save against it both were.
static func of(net, e: Dictionary) -> Array:
	var out := []
	var k := str(e.get("k", "hit"))
	if k in ["mark", "fx"] or e.get("undone", false) == true:
		return out
	var dm := str(net.dm_device())
	var dev := roller(e)
	if dev != "" and dev != dm:
		var n := _of_roll(e, k)
		if n > 0:
			out.append({"dev": dev, "by": name_of(net, dev, str(e.get("from", e.get("who", "?")))), "n": n})
	var to := str(e.get("to_dev", ""))
	if k == "hit" and to != "" and to != dm and e.get("save_roll") is Dictionary:
		var s := int(e.save_roll.get("d", 0))
		if s in [1, 20]:
			out.append({"dev": to, "by": name_of(net, to, str(e.get("to", "?"))), "n": s})
	return out

# Whose roll a line is: an attack's says by_dev (ui/hit_card.gd _dm_log), a check's or a save's dev.
static func roller(e: Dictionary) -> String:
	for k in ["roller", "by_dev", "dev"]:
		if str(e.get(k, "")) != "":
			return str(e[k])
	return ""

static func _of_roll(e: Dictionary, k: String) -> int:
	if e.has("nat") or (k in ["check", "dsave"] and e.has("d")):
		var n := int(e.get("nat", e.get("d", 0)))
		return n if n in [1, 20] else 0
	var got := 0
	for r in e.get("rolls", []) if e.get("rolls") is Array else []:
		if not (r is Dictionary) or r.get("dm", false) == true:
			continue
		var d := int(r.d) if r.has("d") else _in_words(str(r.get("t", "")))
		if d == 20 or (d == 1 and got == 0):
			got = d
	return got

# "to hit d20 (20) + 5 = 25, natural 20!": the roll's own end, not a rule that talks of a natural 1.
static func _in_words(t: String) -> int:
	if _said_so == null:
		_said_so = RegEx.create_from_string("= [-−]?\\d+,? +natural (20|1)\\b")
	var m := _said_so.search(t)
	return int(m.get_string(1)) if m != null else 0

# A player's name: an attack's line says "Scimitar (Eri)".
static func name_of(net, dev: String, said: String) -> String:
	for p in net.players():
		if dev != "" and str(p.get("id", "")) == dev:
			return str(p.get("name", said))
	return said.get_slice(" (", said.get_slice_count(" (") - 1).trim_suffix(")") if said.ends_with(")") else said
