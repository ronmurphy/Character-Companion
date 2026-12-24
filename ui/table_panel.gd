# Play together's lists, shared by the map's table menu (ui/map_view.gd, the phone on its side or
# a tablet) and the sheet's Join button (ui/table_phone.gd, the phone held upright): the tables on
# this Wi-Fi to join, and (the host) who asks to come in.
extends RefCounted

const K := preload("res://ui/kit.gd")

# A small button as the map draws them: gold (the main one) or plain.
static func chip(t: Dictionary, text: String, fn: Callable, gold := true) -> Control:
	return chip_of(t, K.L(text, t.fb, 13, t.bg.fill2 if gold else t.text), fn, gold)

# The same with something else in it (the Light button's flame and words, ui/light_pick.gd).
static func chip_of(t: Dictionary, content: Control, fn: Callable, gold := true) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if gold else Color(t.chip.fill, 0.95), "radius": 16,
		"border": Color(t.accent, 0.5), "bw": 1.0}, content, [12, 6, 12, 6])
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# A line in a list: a name, a smaller line under it, and buttons on the right.
static func row(t: Dictionary, name: String, sub: String, btns: Array) -> Control:
	var r := K.HB(8, [K.expand(K.VB(0, [K.L(name, t.fb, 15, t.text), K.L(sub, t.fb, 12, t.text2)]))])
	for b in btns:
		r.add_child(K.center_v(b))
	return K.P({"fill": Color(t.accent, 0.05), "radius": 10, "border": Color(t.accent, 0.25), "bw": 1.0}, r, [10, 6, 8, 6])

# Not at a table: Play together, the tables found on this Wi-Fi, an address to type, Host this table (first
# for the DM, who hosts; last for a player). Opening it starts looking (net.look); `hosted` is called after Host this table.
static func join_list(net, ch: Dictionary, t: Dictionary, save: Callable, hosted: Callable) -> VBoxContainer:
	net.look(ch, save)
	var v := K.VB(8)
	v.add_child(K.L("Play together", t.fh, 19, t.text))
	if net.status != "":
		v.add_child(K.L(str(net.status), t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var dm: bool = net.is_dm_profile(ch)
	var hosts := chip(t, "Host this table", func():
		var err: String = net.host(ch, save)
		if err != "":
			net.status = err
		hosted.call(), dm)
	hosts.name = "HostThis"
	if dm:
		v.add_child(hosts)
	v.add_child(K.L("TABLES ON THIS WI-FI", t.fb, 11, t.accent))
	if net.found.is_empty():
		v.add_child(K.L("Looking… (the DM hosts one, and it shows here)", t.fb, 13, t.text2))
	for k in net.found:
		var tb: Dictionary = net.found[k]
		v.add_child(row(t, str(tb.name), "%s · %d player%s" % [tb.device, tb.players, "" if tb.players == 1 else "s"],
			[chip(t, "Join", func(): net.join(tb.ip, tb.port))]))
	var addr := K.field(LineEdit.new(), t, 13, 8)
	# A name works too: Godot looks it up (a Tailscale name like "boston", the user's way to play
	# from other cities, 2026-12-16; tried on the laptop: "christmas" found its 100.x address).
	addr.placeholder_text = "Or the host's address or name, e.g. boston"
	addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr.text_submitted.connect(func(x: String):
		if x.strip_edges() != "":
			net.join(x.strip_edges()))
	v.add_child(K.HB(6, [addr, K.center_v(chip(t, "Join", func():
		if addr.text.strip_edges() != "":
			net.join(addr.text.strip_edges()), false))]))
	if not dm:
		# Last and plain: first and in gold, players took it for Join (game night, 2026-12-18).
		v.add_child(K.L("NO TABLE YET?", t.fb, 11, t.accent))
		v.add_child(K.HB(8, [hosts, K.expand(K.center_v(K.L("Everyone joins this device.", t.fb, 13, t.text2)))]))
	return v

# The host: each device asking to join, with Let in (as the DM, or as a player) and No.
static func waiting(net, t: Dictionary) -> Array:
	var out := []
	for w in net.waiting():
		var id: int = w.id
		var btns := ([chip(t, "Let in as DM", func(): net.let_in(id, true, true)), chip(t, "as a player", func(): net.let_in(id, true), false)] if w.get("dm", false)
			else [chip(t, "Let in", func(): net.let_in(id, true))]) + [chip(t, "No", func(): net.let_in(id, false), false), K.expand(K.gap(0))]
		out.append(K.P({"fill": Color(t.accent, 0.14), "radius": 10, "border": t.accent, "bw": 1.2},
			K.VB(6, [K.L("%s (%s) wants to join%s" % [w.char, w.device, " as the DM" if w.get("dm", false) else ""], t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
				K.HB(8, btns)]), [10, 8, 10, 8]))
	return out

# Who's at the table, on one line: "Sela · Tamsin (away) · Morrow (DM)".
static func players_line(net) -> String:
	var names := []
	for pl in net.players():
		var tags := []
		if pl.get("dm", false):
			tags.append("DM")
		if pl.get("away", false):
			tags.append("away")
		names.append(str(pl.get("name", "?")) + (" (%s)" % ", ".join(tags) if tags.size() else ""))
	return " · ".join(names)

# A question over `parent` from the bottom, as the sheet's cards: a title, a line, and two buttons
# (the second does it; red when it ends something). A tap outside is the first.
static func ask(parent: Control, t: Dictionary, title: String, sub: String, no_text: String, yes_text: String, fn: Callable, red := false, rows := []) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var col: Color = t.danger if red else t.accent
	var big := func(text: String, main: bool, f: Callable) -> Control:
		var b := K.P({"fill": col if main else Color(0, 0, 0, 0), "radius": 12, "border": col if main else t.text2, "bw": 1.5},
			K.L(text, t.fb, 16, (Color.WHITE if red else Color(t.bg.fill2)) if main else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [12, 10, 12, 10])
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(b, f)
		return K.expand(b)
	var go := func():
		dim.queue_free()
		fn.call()
	var v := K.VB(10, [K.L(title, t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.L(sub, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})] + rows + [
		K.HB(10, [big.call(no_text, false, dim.queue_free), big.call(yes_text, true, go)])])
	var card := K.P(t.sheet, v, [20, 16, 20, 18])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var side := K.sheet_side(parent.size.x)
	holder.add_theme_constant_override("margin_left", side)
	holder.add_theme_constant_override("margin_right", side)
	holder.add_theme_constant_override("margin_bottom", int(8 * K.S))
	holder.add_child(card)
	dim.add_child(holder)
	K.on_tap(dim, dim.queue_free)
	load("res://ui/back_rule.gd").claim(dim, dim.queue_free)  # the phone's Back is the first button, as a tap beside it
	parent.add_child(dim)
	# Above the fight's turn order and strip, which sit over the bottom of every screen (the
	# render, 2026-12-08: the turn order covered "It's not your turn").
	var lift := func():
		if not is_instance_valid(holder) or not parent.is_inside_tree():
			return
		var area := parent.get_global_rect()
		var top := INF
		for tu in parent.get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu.has_method("covered_top") and tu.is_visible_in_tree():
				top = minf(top, tu.covered_top(area))
		if top < area.end.y:
			holder.add_theme_constant_override("margin_bottom", int(area.end.y - top + 8 * K.S))
	lift.call_deferred()
	return dim

