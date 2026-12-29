# Who said or did it, on a heart's card (ui/moments.gd): the user's pick C, 2026-12-28 (mockups/shots/app/heart-who-
# options.jpg, "Faces to tap"), "but we need to make sure that there is enough face token room for all players to be
# listed, and the enemies ... 8 enemies at a party of 5": small faces, their names under them, 7 in a row on a phone.
# A mark keeps them as people: [names] ("DM" for the DM) and way: "did" or "said", for the group's comic.
extends RefCounted

const K := preload("res://ui/kit.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const DM := "DM"
const WIDE := 48.0  # a face's cell, its name under it
const MOST := 12  # names a mark keeps

# Whoever can be picked: [{n, dev, art, color}], the players in the party's order, the DM, then the creatures: a fight's own,
# or with no fight on the map's. A creature the players don't see has no face here, the DM's screen the same: a heart
# goes to every phone. Two creatures of one name have one face (the name is all a heart keeps).
static func everyone(net) -> Array:
	var out := []
	var had := {}
	var add := func(p: Dictionary):
		if str(p.n) != "" and not had.has(str(p.n)):
			had[str(p.n)] = true
			out.append(p)
	var toks: Array = net.table_tokens().filter(func(tk): return tk is Dictionary)
	var names := {}
	for pl in net.players():
		names[str(pl.get("id", ""))] = str(pl.get("name", ""))
	var party: Array = net.party_list(true)
	if net.role != "":
		for d in party:
			var col := ""
			for tk in toks:
				if str(tk.get("name", "")) == str(names.get(d, "")) and str(tk.get("color", "")) != "":
					col = str(tk.color)
			add.call({"n": str(names.get(d, "")), "dev": str(d), "art": "", "color": col})
	add.call({"n": DM, "dev": "", "art": "", "color": "#6b4f9c"})
	var seen := {}  # the tokens a player may see: {id: the token}
	var hid: Dictionary = MapShade.hidden_ids(net.host_rec(), false, 0 if net.is_dm() else MapShade.darkvision(net.ch), {} if net.is_dm() else MapShade.Veils.of_sheet(net.ch))
	for tk in toks:
		if not MapShade.veiled(tk) and not hid.has(str(tk.get("id", ""))):
			seen[str(tk.get("id", ""))] = tk
	var list := []
	if net.in_fight():
		for f in [net.fight] + net.held:
			for e in f.get("list", []):
				var id := str(e.get("id", "")) if e is Dictionary else ""
				if id != "" and str(e.get("dev", "")) == "" and (seen.has(id) or _fell(net, toks, e)) and not _sly(e):
					list.append(e)
	else:
		list = seen.values()
	list.sort_custom(func(a, b): return str(a.get("name", "")).naturalnocasecmp_to(str(b.get("name", ""))) < 0)  # (Goblin 2 before Goblin 10)
	for e in list:
		if str(e.get("dev", "")) == "" and str(e.get("owner", "")) == "" and not (net.role != "" and e.get("me", false)) and str(e.get("name", "")) != "?":
			add.call({"n": str(e.get("name", "")), "dev": "", "art": str(e.get("art", "")), "color": str(e.get("color", ""))})
	return out

# Beaten, and off the map since: everybody read that it went down.
static func _fell(net, toks: Array, e: Dictionary) -> bool:
	return not toks.any(func(tk): return str(tk.get("id", "")) == str(e.id)) and net.combat_log.any(func(l): return l is Dictionary and str(l.get("k", "")) == "down" \
		and str(l.get("who", "")) == str(e.get("name", "")) and not l.get("undone", false) and l.get("dm_only", false) != true)

# One that took the Hide action (core/hide.gd creature): the players may not know where, nor that it's there still.
static func _sly(e: Dictionary) -> bool:
	return (e.get("conds", []) as Array).any(func(c): return c is Dictionary and str(c.get("n", "")).begins_with("Hidden ")) if e.get("conds") is Array else false

# Who did what a History line says, from its words as this player reads them ("Longsword (Eri) → Goblin 2"): one of these
# names, or "". It's never read from the line's own fields: they can name what the words don't.
static func doer(title: String, names: Array) -> String:
	var left := title.split(" → ")[0]
	for n in names:
		if left.ends_with("(%s)" % n):
			return n
	var best := ""
	var at := 1 << 20
	for n in names:
		var i := _word(left, str(n))
		if i >= 0 and (i < at or (i == at and str(n).length() > best.length())):
			at = i
			best = str(n)
	return best

static func _word(s: String, w: String) -> int:
	var i := s.find(w)
	while i >= 0:
		var before := s.substr(i - 1, 1) if i > 0 else " "
		var after := s.substr(i + w.length(), 1)
		if not _letter(before) and not _letter(after):
			return i
		i = s.find(w, i + 1)
	return -1

static func _letter(c: String) -> bool:
	return c != "" and (c.to_upper() != c.to_lower() or c.is_valid_int())

# A mark's names, whatever a device sent.
static func of(m: Dictionary) -> Array:
	return (m.get("people", []) as Array).filter(func(n): return n is String and n.strip_edges() != "").slice(0, MOST) if m.get("people") is Array else []

static func said(m: Dictionary) -> bool:
	return str(m.get("way", "")) == "said"

static func joined(list: Array) -> String:
	return " and ".join([", ".join(list.slice(0, -1)), str(list[-1])]) if list.size() > 1 else (str(list[0]) if list.size() else "")

# A heart's words in the History: "right through the pot", 'Eri said "Hold my ale."', "Eri and Kas did it · at the same
# time". alone: the line's own doer needs no name again.
static func words(m: Dictionary, alone := "") -> String:
	var who := of(m)
	var text := str(m.get("text", ""))
	if who.is_empty() or (not said(m) and who == [alone]):
		return text
	if said(m):
		return "%s said %s" % [joined(who), "“%s”" % text if text != "" else "it"]
	return "%s did it%s" % [joined(who), " · " + text if text != "" else ""]

# A name that fits in w: "Goblin Arch… 2" keeps its number.
static func short(n: String, f: Font, size: int, w: float) -> String:
	if f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= w:
		return n
	var last := n.get_slice(" ", n.get_slice_count(" ") - 1)
	var tail := " " + last if last.is_valid_int() else ""
	var base := n.trim_suffix(tail)
	while base.length() > 1 and f.get_string_size(base + "…" + tail, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > w:
		base = base.left(-1).strip_edges()
	return base + "…" + tail

static func cell(net, t: Dictionary, p: Dictionary, on: bool, lit: Color, fn: Callable) -> Control:
	var tex: Texture2D = null
	if str(p.dev) != "":
		tex = load("res://core/portraits.gd").texture(str(net.ch.get("id", ""))) if str(p.dev) == net.my_id() and not net.ch.is_empty() else null
		if tex == null:
			tex = net.pic_texture(str(p.dev))
	var ini: String = DM if str(p.n) == DM else load("res://ui/map_view.gd")._initials(str(p.n))
	var face: Control = load("res://ui/target_pick.gd").token_face(p if str(p.color) != "" else p.merged({"color": "#5d6472"}, true), ini, lit if on else Color(1, 1, 1, 0.3), tex)
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var l := K.L("", t.fb, 11, t.text if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER)
	l.text = short(str(p.n), t.fb, int(11 * K.S), WIDE * K.S)
	var v := K.VB(1, [face, l])
	v.custom_minimum_size.x = WIDE * K.S
	v.tooltip_text = str(p.n)
	v.set_meta("n", str(p.n))
	v.set_meta("on", on)
	K.on_tap(v, fn)
	return v
