# The DM's card for a monster token (the user's layout, 2026-12-06: option A of
# mockups/shots/app/dm-token-card-options.png). Left: its name, HP with − and +, its stats and its
# attacks, each with Roll (the app rolls) or I rolled (the DM types the dice, the app adds), and
# who it's attacking. Right: colour, frame, Remove, and the last roll. A phone gets one column.
# The DM's rolls stay on the DM's screen (the user: "DMs roll in secret").
extends RefCounted

const K := preload("res://ui/kit.gd")
const Monsters := preload("res://core/monsters.gd")
const Play := preload("res://core/play.gd")
const TableNet := preload("res://core/table_net.gd")
const Rules := preload("res://core/engine.gd")
const MP := preload("res://core/map_photo.gd")

static func mod(score) -> String:
	var m := floori((int(score) - 10) / 2.0)
	return ("+%d" if m >= 0 else "−%d") % absi(m)

static func signed(n: int) -> String:
	return ("+%d" if n >= 0 else "−%d") % absi(n)

# "2d8+5" → [2, 8, 5]; a flat number → [0, 0, n].
static func split(dice: String) -> Array:
	var m := RegEx.create_from_string("(\\d+)d(\\d+)\\s*([+-]\\s*\\d+)?").search(dice)
	if m == null:
		return [0, 0, dice.to_int()]
	return [int(m.get_string(1)), int(m.get_string(2)), int(m.get_string(3).replace(" ", "")) if m.get_string(3) != "" else 0]

static func cr_text(cr) -> String:
	var f := float(cr)
	return {0.125: "1/8", 0.25: "1/4", 0.5: "1/2"}.get(f, str(int(f)))

# The monster's state on this card: who it targets and the last roll (kept while the card is
# rebuilt, as HP changes rebuild it). mv.card_state[token id].
static func _state(mv, tk: Dictionary) -> Dictionary:
	var id := str(tk.get("id", tk.get("name", "")))
	if not mv.card_state.has(id):
		mv.card_state[id] = {"target": "", "lines": [], "typing": -1}
	var state: Dictionary = mv.card_state[id]
	# The token's own target is the truth (it travels to everyone; another DM may have set it).
	state.target = ""
	state.target_dev = ""
	var aim := str(tk.get("target", ""))
	if aim != "" and mv.is_inside_tree():
		for x in mv._tokens():
			if str(x.get("id", "")) == aim:
				state.target = str(x.get("name", ""))
				state.target_dev = TableNet.device_id() if x.get("me", false) else str(x.get("owner", ""))
	return state

static func build(mv, tk: Dictionary, field: LineEdit, swatches: Control, frames: Control, remove: Control, phone: bool) -> Control:
	var t: Dictionary = mv.t
	var st := Monsters.stats(str(tk.get("art", "")))
	var state := _state(mv, tk)
	var hp_max := int(tk.get("hp_max", st.get("hp", 1)))
	var hp := int(tk.get("hp", hp_max))
	var left := K.VB(8)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if phone:
		var close := K.L("×", t.fb, 24, t.text2, HORIZONTAL_ALIGNMENT_CENTER)
		close.custom_minimum_size = Vector2(36, 36) * K.S
		close.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(close, func():
			mv._sel = -1
			mv._show_token_bar()
			mv._canvas.queue_redraw())
		left.add_child(K.HB(6, [field, K.center_v(close)]))
	else:
		left.add_child(field)
	left.add_child(K.L("%s %s · CR %s · %s XP" % [str(st.get("size", "")), str(st.get("type", "")), cr_text(st.get("cr", 0)), _thousands(int(st.get("xp", 0)))],
		t.fb, 12, t.text2))
	# Hit points: type an amount, then − (damage) or + (healing); empty means 1.
	var amt := K.field(LineEdit.new(), t, 15, 6)
	amt.placeholder_text = "0"
	amt.custom_minimum_size.x = 56 * K.S
	amt.alignment = HORIZONTAL_ALIGNMENT_CENTER
	amt.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	amt.add_theme_font_override("font", t.fb)
	amt.add_theme_font_size_override("font_size", int(15 * K.S))
	var change := func(sign_: int):
		var n := maxi(1, amt.text.to_int()) if amt.text.strip_edges() != "" else 1
		tk["hp_max"] = hp_max
		set_hp(mv, tk, hp + sign_ * n)
		mv._changed()
		mv._show_token_bar()
		mv._canvas.queue_redraw()
	var frac := float(hp) / maxf(1.0, hp_max)
	var bar := K.drawn(Vector2(60, 8), func(c: Control):
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(t.text2, 0.22))
		c.draw_rect(Rect2(Vector2.ZERO, Vector2(c.size.x * frac, c.size.y)), t.danger if frac < 0.5 else t.accent))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hp_row := K.HB(8, [K.VB(0, [K.L("HIT POINTS", t.fb, 10, t.text2), K.HB(4, [K.L(str(hp), t.fh, 22, t.danger if hp == 0 else t.text),
		K.center_v(K.L("/ %d" % hp_max, t.fb, 13, t.text2))])]), K.center_v(bar), K.center_v(amt),
		K.center_v(_round(mv, "−", t.danger, func(): change.call(-1))), K.center_v(_round(mv, "+", t.success, func(): change.call(1)))])
	left.add_child(K.P({"fill": Color(t.bg.fill, 0.5), "radius": 10}, hp_row, [10, 4, 8, 4]))
	# At 0: down, ticked; the DM may keep it standing at 1 HP (the user, 2026-12-07: "it may be
	# plot that an enemy won't fall").
	if hp == 0 and mv._is_monster(tk):
		left.add_child(switch(t, [["Down", t.danger, "skull"], ["Stays up at 1", t.success, "Charmed"]], 0, func(_i: int):
			tk["hp"] = 1
			TableNet.restore_aims(mv._tokens(), tk)
			var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
			if net != null and net.role != "":
				net.log_put({"k": "up", "who": str(tk.get("name", "")), "art": str(tk.get("art", "")), "at": Time.get_unix_time_from_system()})
			mv._changed()
			mv._show_token_bar()
			mv._canvas.queue_redraw()))
	# AC, speed, passive Perception, and the abilities that matter most in a fight.
	var ab: Array = st.get("abilities", [10, 10, 10, 10, 10, 10])
	var pp := ""
	var sm := RegEx.create_from_string("passive perception (\\d+)").search(str(st.get("senses", "")))
	if sm != null:
		pp = sm.get_string(1)
	if phone:
		left.add_child(K.L("AC %d  ·  Speed %s  ·  Passive %s  ·  STR %s  DEX %s  CON %s" % [int(st.get("ac", 0)), str(st.get("speed", "")).split(",")[0].replace(" ft.", ""), pp,
			mod(ab[0]), mod(ab[1]), mod(ab[2])], t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var stats := K.HB(6)
	for pair in [["AC", str(int(st.get("ac", 0)))], ["SPEED", str(st.get("speed", "")).split(",")[0].replace(" ft.", "")], ["PASSIVE", pp],
			["STR", mod(ab[0])], ["DEX", mod(ab[1])], ["CON", mod(ab[2])]]:
		var b := K.P({"fill": Color(t.bg.fill, 0.5), "radius": 8}, K.VB(0, [K.L(pair[0], t.fb, 10, t.text2), K.L(pair[1], t.fh, 17, t.text)]), [8, 3, 8, 3])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stats.add_child(b)
	if not phone:
		left.add_child(stats)
	# Attacks: those with a to-hit or damage. Multiattack, as a line above them.
	var acts: Array = st.get("actions", [])
	for a in acts:
		if str(a.get("name", "")) == "Multiattack":
			left.add_child(K.L("ACTIONS · " + str(a.get("desc", "")).replace("The %s " % str(st.get("name", "")).to_lower(), "").trim_suffix("."),
				t.fb, 11, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var result := K.VB(4)
	for i in acts.size():
		var a: Dictionary = acts[i]
		if not (a.has("hit") or a.has("dmg")):
			continue
		var info := []
		if a.has("hit"):
			info.append("%s to hit" % signed(int(a.hit)))
		if a.has("dc"):
			info.append("DC %d %s" % [int(a.dc.n), str(a.dc.ab)])
		for d in a.get("dmg", []):
			info.append("%s %s" % [d.dice, d.type])
		if a.has("usage"):
			info.append(str(a.usage))
		var idx := i
		var row := K.HB(6, [K.expand(K.VB(0, [K.L(str(a.name), t.fb, 14, t.text), K.L(" · ".join(info), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])),
			K.center_v(mv._chip(K.L("Roll", t.fb, 13, t.bg.fill2), func():
				var near: Dictionary = await _close_in(mv, tk, a, state)
				state.lines = near.lines + (_roll(st, a, mv, state) if near.ok else [])
				if not near.ok:
					state.erase("send")
				state.typing = -1
				mv._show_token_bar(), true)),
			K.center_v(mv._chip(K.L("I rolled", t.fb, 13, t.accent), func():
				var near: Dictionary = await _close_in(mv, tk, a, state)
				if not near.ok:
					state.lines = near.lines
					state.erase("send")
					state.typing = -1
				else:
					state["pre"] = near.lines
					state.typing = idx
					state.lines = []
				mv._show_token_bar()))])
		left.add_child(K.P({"fill": Color(t.accent, 0.04), "radius": 8, "border": Color(t.accent, 0.3), "bw": 1.0}, row, [10, 4, 6, 4]))
	# Traits by name, and the whole stat block.
	var traits: Array = (st.get("traits", []) as Array).map(func(x): return str(x.name))
	var more := K.L(("%s   ›  full stat block" % " · ".join(traits)) if traits.size() else "›  full stat block", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	K.on_tap(more, func(): _block(mv, st))
	more.mouse_filter = Control.MOUSE_FILTER_STOP
	if not phone:
		left.add_child(more)
	# Who it's attacking: a player's token (or any token not a monster).
	var tl := K.L(target_text(mv, state), t.fb, 13, t.accent)
	mv.set_meta("target_label", tl)  # a new sheet changes its HP in place (map_view._net_sheets_changed)
	var tchip: Control = mv._chip(tl, func(): _pick_target(mv, state))
	if not phone:
		left.add_child(K.HB(0, [tchip, K.expand(K.gap(0))]))
	# The right: look, then the roll.
	var right := K.VB(10, [K.L("Colour", t.fb, 12, t.text2), swatches])
	if frames != null:
		right.add_child(frames)
	right.add_child(K.HB(0, [remove, K.expand(K.gap(0))]))
	if state.typing >= 0 and state.typing < acts.size():
		result.add_child(_typed(mv, st, acts[state.typing], state))
	elif state.lines.size():
		for ln in state.lines:
			result.add_child(K.L(str(ln[0]), t.fb, int(ln[1]), Color(ln[2]), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var sr := _send_row(mv, tk, state)
		if sr != null:
			result.add_child(sr)
		var tr := _turn_row(mv, tk, state)
		if tr != null:
			result.add_child(tr)
	if result.get_child_count():
		right.add_child(K.P({"fill": Color(t.accent, 0.1), "radius": 10, "border": t.accent, "bw": 1.5}, result, [12, 8, 12, 8]))
	if phone:
		# One column: the fight first; the roll under the attacks; the look folded away.
		left.add_child(K.HB(0, [tchip, K.expand(K.gap(0))]))
		if result.get_child_count():
			if result.get_parent() != null:
				result.get_parent().remove_child(result)
			left.add_child(K.P({"fill": Color(t.accent, 0.1), "radius": 10, "border": t.accent, "bw": 1.5}, result, [12, 8, 12, 8]))
		left.add_child(more)
		var look := K.L(("‹  Hide the look" if state.get("look", false) else "›  Look: colour, frame, remove"), t.fb, 13, t.accent)
		look.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(look, func():
			state["look"] = not state.get("look", false)
			mv._show_token_bar())
		left.add_child(look)
		if state.get("look", false):
			for c in [swatches, frames, remove]:
				if c != null:
					if c.get_parent() != null:
						c.get_parent().remove_child(c)
					left.add_child(K.HB(0, [c, K.expand(K.gap(0))]))
		var col := left
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		K.slim_scrollbar(sc, t)
		sc.add_child(col)
		right.queue_free()
		return sc
	left.custom_minimum_size.x = 440 * K.S
	right.custom_minimum_size.x = 290 * K.S
	return K.HB(18, [left, right])

# A monster down at 0 HP: nobody attacks it any more, and it attacks nobody
# (players at 0 HP keep theirs: they make death saves and may be healed).
static func set_hp(mv, tk: Dictionary, hp: int) -> void:
	var was := int(tk.get("hp", tk.get("hp_max", 1)))
	tk["hp"] = clampi(hp, 0, int(tk.get("hp_max", hp)))
	if was <= 0 and int(tk.hp) > 0 and mv._is_monster(tk):
		TableNet.restore_aims(mv._tokens(), tk)  # healed (or a mistake fixed): its arrows come back
	if was > 0 and int(tk.hp) == 0 and mv._is_monster(tk):
		TableNet.drop_aims(mv._tokens(), tk)
		var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
		if net != null and net.role != "":
			net.log_put({"k": "down", "who": str(tk.get("name", "")), "art": str(tk.get("art", "")), "at": Time.get_unix_time_from_system()})

static func _round(mv, sign_: String, col: Color, fn: Callable) -> Control:
	var b := K.P({"radius": 16, "border": col, "bw": 1.5, "fill": Color(0, 0, 0, 0)}, K.L(sign_, mv.t.fb, 17, col, HORIZONTAL_ALIGNMENT_CENTER), [10, 1, 10, 1])
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

static func _thousands(n: int) -> String:
	var s := str(n)
	return s.substr(0, s.length() - 3) + "," + s.substr(s.length() - 3) if n >= 1000 else s

# The target's AC and hit points, from their sheet (sent to the DM at a table), or {}.
# "Target: Sela · AC 15 · HP 20/31", from the target's sheet when the DM has it.
static func target_text(mv, state: Dictionary) -> String:
	var tname := str(state.target)
	var ti := target_info(mv, state)
	var tlabel := tname if tname != "" else "pick a player"
	if not ti.is_empty():
		tlabel += " · AC %d · HP %d/%d" % [ti.ac, ti.hp, ti.hp_max]
	return "Target: " + tlabel

static func target_info(mv, state: Dictionary) -> Dictionary:
	return target_info_for(mv, str(state.get("target_dev", "")))

static func target_info_for(mv, dev: String) -> Dictionary:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if dev == "" or net == null or net.role == "":
		return {}
	var sh: Dictionary = net.sheet_for(dev)
	if sh.is_empty():
		return {}
	var c: Dictionary = Rules.compute(sh)
	return {"ac": int(c.armorClass.total), "hp": int(c.hitPoints.current), "hp_max": int(c.hitPoints.max)}

# "hits" or "misses" against the target's AC (a 20 always hits, a 1 always misses), or "".
static func versus(d: int, tot: int, ac) -> String:
	if d == 20:
		return "  critical!"
	if d == 1:
		return "  natural 1: misses"
	if ac == null:
		return ""
	return "  hits AC %d" % ac if tot >= int(ac) else "  misses AC %d" % ac

# The app rolls: the d20 and the damage (doubled dice on a 20). Lines: [text, size, colour].
static func _roll(st: Dictionary, a: Dictionary, mv, state: Dictionary) -> Array:
	var t: Dictionary = mv.t
	var out := []
	var who := str(state.target)
	out.append(["%s%s" % [str(a.name), (" → " + who) if who != "" else ""], 12, t.text2])
	var crit := false
	var ti := target_info(mv, state)
	var tot := 0
	var miss := false
	if a.has("hit"):
		var d := randi_range(1, 20)
		crit = d == 20
		tot = d + int(a.hit)
		miss = d == 1 or (not crit and ti.has("ac") and tot < int(ti.ac))
		out.append(["Hit: d20 (%d) %s = %d%s" % [d, signed(int(a.hit)).replace("+", "+ ").replace("−", "− "), tot, versus(d, tot, ti.get("ac"))], 15, t.accent if crit else t.text])
	if a.has("dc"):
		out.append(["DC %d %s saving throw" % [int(a.dc.n), str(a.dc.ab)], 15, t.text])
	var total := 0
	var parts := []
	for dmg in a.get("dmg", []):
		var sp := split(str(dmg.dice))
		var expr := "%dd%d%s" % [sp[0] * (2 if crit else 1), sp[1], ("%+d" % sp[2]) if sp[2] != 0 else ""] if sp[0] > 0 else str(sp[2])
		var r := Play.roll(expr)
		total += int(r.total)
		parts.append("%s = %d %s" % [r.text, int(r.total), dmg.type])
	if parts.size():
		out.append(["Damage: " + "; ".join(parts), 15, t.text])
		if parts.size() > 1:
			out.append(["Total %d" % total, 15, t.text])
		if a.has("dc"):
			out.append(["Half on a save: %d" % (total / 2), 13, t.text2])
	# What Send takes to the player (a known miss sends nothing).
	state.erase("sent")
	state.erase("send")
	if total > 0:
		var types: Array = (a.get("dmg", []) as Array).map(func(dm): return str(dm.type))
		var send := {"attack": str(a.name), "dmg": total, "type": types[0] if types.size() == 1 else " and ".join(types), "dc": a.has("dc"), "crit": crit, "ac": int(ti.get("ac", 0))}
		if a.has("hit"):
			send["roll"] = tot
			send["miss"] = miss
		state["send"] = send
	return out

# Send: the damage goes onto the player's sheet (the user, 2026-12-07: the DM's word stands, only
# the DM can undo). On a save attack, Failed or Saved (half).
static func _send_row(mv, tk: Dictionary, state: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var send: Dictionary = state.get("send", {})
	if net == null or net.role == "" or send.is_empty():
		return null
	var row := K.HB(6)
	if state.has("sent"):  # kept after the target clears (a monster down), so Undo stays
		var e: Dictionary = net.log_entry(str(state.sent))
		var undone: bool = e.get("undone", false)
		var said := "Undone" if undone else ("%s took %d%s" % [state.target, int(e.get("taken", send.dmg)), (" (%s)" % e.note) if str(e.get("note", "")) != "" else ""] if e.has("taken") else "Sent %d to %s" % [int(send.dmg), state.target])
		row.add_child(K.center_v(K.L(said, t.fb, 13, t.text2 if undone else t.success, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))
		if not undone:
			row.add_child(K.center_v(mv._chip(K.L("Undo", t.fb, 13, t.text), func():
				net.fix_hit(str(state.sent), -1, "Undo")
				mv._show_token_bar())))
		return row
	if str(state.get("target_dev", "")) == "":
		return null
	# Hit or miss: the roll against the AC decides, ticked; the DM may overrule it either way (the
	# user, 2026-12-07: "it may be plot"; mockups/shots/app/hit-or-miss-options.png, A).
	var col := K.VB(6)
	if send.has("roll"):
		var rolled_miss: bool = send.get("miss", false)
		var miss: bool = str(send.get("dm_call", "miss" if rolled_miss else "hit")) == "miss"
		col.add_child(switch(t, [["Miss", t.danger, "missed"], ["Hit", t.success, "concentration"]], 0 if miss else 1, func(i: int):
			send["dm_call"] = "miss" if i == 0 else "hit"
			mv._show_token_bar()))
		if miss != rolled_miss:
			col.add_child(K.L("Your call: the roll says it %s." % ("missed" if rolled_miss else "hit"), t.fb, 12, t.accent))
		if miss:
			return col
	col.add_child(row)
	var go := func(n: int):
		var h := {"from": str(tk.get("name", "")), "from_id": str(tk.get("id", "")), "art": str(tk.get("art", "")), "to": str(state.target),
			"attack": str(send.attack), "dmg": n, "type": str(send.type), "roll": int(send.get("roll", 0)), "ac": int(send.get("ac", 0)), "crit": send.get("crit", false)}
		state["sent"] = net.send_hit(str(state.target_dev), h)
		mv._show_token_bar()
	if send.get("dc", false) and not send.has("roll"):
		row.add_child(mv._chip(K.L("Failed: send %d ›" % int(send.dmg), t.fb, 13, t.bg.fill2), go.bind(int(send.dmg)), true))
		row.add_child(mv._chip(K.L("Saved: send %d ›" % (int(send.dmg) / 2), t.fb, 13, t.accent), go.bind(int(send.dmg) / 2)))
	else:
		row.add_child(mv._chip(K.L("Send %d to %s ›" % [int(send.dmg), state.target], t.fb, 13, t.bg.fill2), go.bind(int(send.dmg)), true))
	return col

# Its melee attack on its turn: it walks into reach first (the user, 2026-12-07; map_view
# walk_into_reach, 5e's rules). {lines: shown before the roll, ok: false when it can't reach (Roll
# again rolls anyway: a reach weapon, or the DM's call)}.
static func _close_in(mv, tk: Dictionary, a: Dictionary, state: Dictionary) -> Dictionary:
	var out := {"lines": [], "ok": true}
	var t: Dictionary = mv.t
	var aim := str(tk.get("target", ""))
	if not str(a.get("desc", "")).begins_with("Melee") or aim == "":
		return out
	if str(state.get("blocked", "")) == str(a.name):
		state.erase("blocked")
		return out
	var toks: Array = mv._tokens()
	var i := toks.find(tk)
	var j := -1
	for k in toks.size():
		if str(toks[k].get("id", "")) == aim:
			j = k
	if i < 0 or j < 0:
		return out
	var ft := MP.feet(mv.current())
	var m := RegEx.create_from_string("reach (\\d+) ft").search(str(a.get("desc", "")))
	var reach := maxi(1, (int(m.get_string(1)) if m != null else 5) / ft)
	var far0 := gap(tk, toks[j], mv)
	if far0 <= reach:
		return out
	var who := str(toks[j].get("name", ""))
	# Not its turn (an opportunity attack, or no fight running): it stays put, and the card says so.
	if not mv.is_turn_of(tk):
		var net = TableNet.running(mv.get_tree())
		var why := "it isn't its turn" if net != null and net.in_fight() else "no fight is running (Fight! starts one)"
		out.lines.append(["%s is %d squares away: it doesn't move, %s." % [who, far0, why], 13, t.accent])
		return out
	var r: Dictionary = await mv.walk_into_reach(i, j, reach)
	if int(r.moved) > 0:
		out.lines.append(["Moves %d ft to %s." % [int(r.moved) * ft, who] if r.reached else "Moves %d ft toward %s." % [int(r.moved) * ft, who], 13, t.text2])
	if not r.reached:
		out.ok = false
		state["blocked"] = str(a.name)
		out.lines.append(["%s is out of reach this turn (%d squares away). Roll again to roll anyway." % [who, int(r.far)], 13, t.accent])
	return out

# After its roll, on its turn: "Missed: move or end?" (the user, 2026-12-07): Move while it has
# movement left (the card closes so the DM can drag it), End turn passes the turn on.
static func _turn_row(mv, tk: Dictionary, state: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or not mv.is_turn_of(tk) or state.lines.is_empty():
		return null
	var send: Dictionary = state.get("send", {})
	var missed: bool = send.has("roll") and str(send.get("dm_call", "miss" if send.get("miss", false) else "hit")) == "miss"
	var left: int = mv.squares_left(tk) * MP.feet(mv.current())
	var said := "Missed." if missed else ("Sent." if state.has("sent") else "")
	var row := K.HB(6)
	if said != "":
		row.add_child(K.center_v(K.L(said, t.fb, 13, t.text2)))
	if left > 0:
		row.add_child(mv._chip(K.L("Move (%d ft left)" % left, t.fb, 13, t.accent), func():
			mv._sel = -1
			mv._show_token_bar()
			mv._canvas.queue_redraw()))
	row.add_child(mv._chip(K.L("End turn ›", t.fb, 13, t.bg.fill2), func():
		state.lines = []
		state.erase("send")
		state.erase("sent")
		mv._sel = -1
		mv._show_token_bar()
		net.fight_op({"op": "next"}), true))
	return row

# Two choices side by side, one picked: the picked one filled in its colour with a tick (the app's
# icon font, so it reads at a glance), the other only outlined. opts: [[label, colour, glyph]].
static func switch(t: Dictionary, opts: Array, picked: int, on_pick: Callable) -> Control:
	var row := K.HB(8)
	for i in opts.size():
		var o: Array = opts[i]
		var on := i == picked
		var col: Color = o[1]
		var inner := K.HB(6, [K.center_v(K.glyph("check" if on else str(o[2]), t.bg.fill2 if on else Color(col, 0.75), 18)),
			K.center_v(K.L(str(o[0]), t.fh if on else t.fb, 16, t.bg.fill2 if on else t.text2))])
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		var b := K.P({"fill": col if on else Color(col, 0.06), "radius": 12, "border": col if on else Color(col, 0.45), "bw": 2.0 if on else 1.0}, inner, [14, 8, 14, 8])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not on:
			K.on_tap(b, on_pick.bind(i))
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		row.add_child(b)
	return row

# I rolled: boxes for the d20 and each damage roll; the app adds the bonuses as they're typed.
static func _typed(mv, st: Dictionary, a: Dictionary, state: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var v := K.VB(6, [K.L("%s%s: type what you rolled" % [str(a.name), (" → " + str(state.target)) if str(state.target) != "" else ""], t.fb, 12, t.text2)])
	var box := func(hint: String) -> LineEdit:
		var e := K.field(LineEdit.new(), t, 15, 6)
		e.placeholder_text = hint
		e.custom_minimum_size.x = 64 * K.S
		e.alignment = HORIZONTAL_ALIGNMENT_CENTER
		e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
		e.add_theme_font_override("font", t.fb)
		e.add_theme_font_size_override("font_size", int(16 * K.S))
		return e
	var hit_out := K.L("", t.fb, 14, t.text)
	var ti := target_info(mv, state)
	var d20: LineEdit = null
	var crit_hint := K.L("", t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	if a.has("hit"):
		d20 = box.call("d20")
		v.add_child(K.HB(8, [K.center_v(K.L("d20", t.fb, 14, t.text)), d20, K.center_v(hit_out)]))
		var upd := func(x: String):
			var n := x.to_int()
			hit_out.text = ("%s = %d%s" % [signed(int(a.hit)).replace("+", "+ ").replace("−", "− "), n + int(a.hit), versus(n, n + int(a.hit), ti.get("ac"))]) if x.strip_edges() != "" else ""
			var dice := " and ".join((a.get("dmg", []) as Array).map(func(dm): return "%dd%d" % [split(str(dm.dice))[0] * 2, split(str(dm.dice))[1]]))
			crit_hint.text = ("A 20: roll %s for the damage." % dice) if n == 20 else ""
		d20.text_changed.connect(upd)
	var dmg_boxes := []
	for dmg in a.get("dmg", []):
		var sp := split(str(dmg.dice))
		var e: LineEdit = box.call("%dd%d" % [sp[0], sp[1]])
		dmg_boxes.append([e, sp[2], str(dmg.type)])
		var out := K.L("", t.fb, 14, t.text)
		var bonus: int = sp[2]
		e.text_changed.connect(func(x: String):
			out.text = ("%s = %d %s" % [signed(bonus).replace("+", "+ ").replace("−", "− "), x.to_int() + bonus, dmg.type]) if x.strip_edges() != "" else "")
		v.add_child(K.HB(8, [K.center_v(K.L("%dd%d" % [sp[0], sp[1]], t.fb, 14, t.text)), e, K.center_v(out)]))
	v.add_child(crit_hint)
	# Done: the typed roll becomes the result, with Send for a player (the same as Roll).
	v.add_child(K.HB(0, [mv._chip(K.L("Done ›", t.fb, 13, t.bg.fill2), func():
		var lines: Array = state.get("pre", []) + [["%s%s (your dice)" % [str(a.name), (" → " + str(state.target)) if str(state.target) != "" else ""], 12, t.text2]]
		state.erase("pre")
		var tot := 0
		var crit := false
		var miss := false
		if d20 != null and d20.text.strip_edges() != "":
			var n := d20.text.to_int()
			tot = n + int(a.hit)
			crit = n == 20
			miss = n == 1 or (not crit and ti.has("ac") and tot < int(ti.ac))
			lines.append(["Hit: d20 (%d) %s = %d%s" % [n, signed(int(a.hit)).replace("+", "+ ").replace("−", "− "), tot, versus(n, tot, ti.get("ac"))], 15, t.accent if crit else t.text])
		var total := 0
		var types := []
		for b in dmg_boxes:
			if (b[0] as LineEdit).text.strip_edges() != "":
				total += (b[0] as LineEdit).text.to_int() + int(b[1])
				types.append(b[2])
		if total > 0:
			lines.append(["Damage: %d %s" % [total, " and ".join(types)], 15, t.text])
		state.lines = lines
		state.typing = -1
		state.erase("sent")
		state.erase("send")
		if total > 0:
			state["send"] = {"attack": str(a.name), "dmg": total, "type": " and ".join(types), "dc": a.has("dc"), "crit": crit, "ac": int(ti.get("ac", 0))}
			if tot > 0:
				state.send["roll"] = tot
				state.send["miss"] = miss
		mv._show_token_bar(), true), K.expand(K.gap(0))]))
	return v

static func _pick_target(mv, state: Dictionary) -> void:
	var t: Dictionary = mv.t
	var toks: Array = mv._tokens()
	var me: Dictionary = toks[mv._sel] if mv._sel >= 0 and mv._sel < toks.size() else {}
	var reach := reach_squares(Monsters.stats(str(me.get("art", ""))))
	var bench: Dictionary = mv._bench()
	var net = TableNet.running(mv.get_tree())
	# The players nearest first (the user's pick, 2026-12-07: option D), "in reach" outlined.
	var rows := []
	for i in toks.size():
		var tk: Dictionary = toks[i]
		if str(tk.get("art", "")) != "" and not Monsters.stats(str(tk.art)).is_empty():
			continue  # monsters attack players
		var dev := str(tk.get("owner", ""))
		if tk.get("me", false):
			dev = TableNet.device_id() if net != null else ""
		var far := -1 if bench.has(i) or me.is_empty() else gap(me, tk, mv)
		rows.append({"tk": tk, "dev": dev, "far": far, "i": i})
	rows.sort_custom(func(x, y): return (x.far if x.far >= 0 else 9999) < (y.far if y.far >= 0 else 9999))
	var v := K.VB(6, [K.L("Who is it attacking?", t.fh, 18, t.text)])
	for row in rows:
		v.add_child(_target_row(mv, state, row, reach))
	if rows.is_empty():
		v.add_child(K.L("No players' tokens on this map.", t.fb, 13, t.text2))
	var none := K.L("Nobody", t.fb, 13, t.text2)
	K.on_tap(none, func():
		mv.aim(mv._sel, -1)
		mv._close_pop()
		mv._show_token_bar())
	v.add_child(none)
	mv._pop(v, Vector2(12, 52))

# One player in the list: their token, name, HP bar and AC from their sheet, how far away.
static func _target_row(mv, state: Dictionary, row: Dictionary, reach: int) -> Control:
	var t: Dictionary = mv.t
	var tk: Dictionary = row.tk
	var nm := str(tk.get("name", ""))
	var near: bool = row.far >= 0 and row.far <= reach
	var face := K.drawn(Vector2(40, 40), func(c: Control):
		mv._draw_token(c, tk, c.size / 2.0, c.size.x / 2.0 - 2 * K.S, false))
	var info := target_info_for(mv, str(row.dev))
	var mid := K.VB(4, [K.L(nm, t.fb, 15, t.text)])
	var right := K.VB(4, [])
	var where := "in reach" if near else ("away" if row.far < 0 else ("%d square%s" % [row.far, "" if row.far == 1 else "s"]))
	right.add_child(K.L(where, t.fb, 12, t.accent if near else t.text2, HORIZONTAL_ALIGNMENT_RIGHT))
	if not info.is_empty():
		var hp: int = info.hp
		var mx: int = maxi(1, info.hp_max)
		var fr := float(hp) / mx
		var col: Color = t.danger if hp <= 0 or fr <= 0.25 else (t.accent if fr <= 0.5 else t.success)
		var bar := K.drawn(Vector2(110, 8), func(c: Control):
			c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(t.text2, 0.22))
			if hp > 0:
				c.draw_rect(Rect2(Vector2.ZERO, Vector2(c.size.x * clampf(fr, 0, 1), c.size.y)), col))
		mid.add_child(K.HB(8, [K.center_v(bar), K.L("%d/%d" % [hp, info.hp_max], t.fb, 12, t.danger if hp <= 0 else t.text)]))
		right.add_child(K.L("AC %d" % info.ac, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_RIGHT))
	var hb := K.HB(10, [K.center_v(face), K.expand(mid), right])
	var p := K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.9 if near else 0.25), "bw": 2.0 if near else 1.0}, hb, [10, 6, 10, 6])
	p.custom_minimum_size.x = 300 * K.S
	K.on_tap(p, func():
		mv.aim(mv._sel, row.i)
		mv._close_pop()
		mv._show_token_bar())
	return p

# Squares between two tokens' edges (side by side is 1, diagonal too: 5e's 5 ft. a square),
# 0 when they overlap.
static func gap(a: Dictionary, b: Dictionary, mv) -> int:
	var na: int = mv._span(a)
	var nb: int = mv._span(b)
	var ac := int(a.get("c", 0))
	var ar := int(a.get("r", 0))
	var bc := int(b.get("c", 0))
	var br := int(b.get("r", 0))
	var dx := maxi(0, maxi(bc - (ac + na - 1), ac - (bc + nb - 1)))
	var dy := maxi(0, maxi(br - (ar + na - 1), ar - (br + nb - 1)))
	return maxi(dx, dy)

# How far its melee attacks reach, in squares (a hill giant's greatclub 10 ft. = 2); 1 by default.
static func reach_squares(st: Dictionary) -> int:
	var best := 5
	var re := RegEx.create_from_string("reach (\\d+) ft")
	for a in st.get("actions", []):
		for m in re.search_all(str(a.get("desc", "")) if a is Dictionary else ""):
			best = maxi(best, int(m.get_string(1)))
	return maxi(1, best / 5)

# The whole stat block, to read.
static func _block(mv, st: Dictionary) -> void:
	var t: Dictionary = mv.t
	var v := K.VB(6, [K.L(str(st.get("name", "")), t.fh, 20, t.text),
		K.L("%s %s, %s" % [st.get("size", ""), st.get("type", ""), st.get("alignment", "")], t.fb, 12, t.text2)])
	var line := func(label: String, text: String):
		if text != "":
			v.add_child(K.L("%s  %s" % [label, text], t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	line.call("Armor Class", str(st.get("ac", "")))
	line.call("Hit Points", "%s (%s)" % [st.get("hp", ""), st.get("hp_roll", "")])
	line.call("Speed", str(st.get("speed", "")))
	var ab: Array = st.get("abilities", [])
	if ab.size() == 6:
		var names := ["STR", "DEX", "CON", "INT", "WIS", "CHA"]
		line.call("", "   ".join(range(6).map(func(i): return "%s %d (%s)" % [names[i], int(ab[i]), mod(ab[i])])))
	for k in [["Saving Throws", "saves"], ["Skills", "skills"], ["Vulnerable", "vulnerable"], ["Resistant", "resist"], ["Immune", "immune"],
			["Condition immunities", "cond_immune"], ["Senses", "senses"], ["Languages", "languages"]]:
		line.call(k[0], str(st.get(k[1], "")))
	line.call("Challenge", "%s (%s XP)" % [cr_text(st.get("cr", 0)), _thousands(int(st.get("xp", 0)))])
	for sec in [["", "traits"], ["ACTIONS", "actions"], ["REACTIONS", "reactions"], ["LEGENDARY ACTIONS", "legendary"]]:
		var list = st.get(sec[1], [])
		if not (list is Array) or list.is_empty():
			continue
		if sec[0] != "":
			v.add_child(K.L(sec[0], t.fb, 11, t.accent))
		for a in list:
			v.add_child(K.L("%s. %s" % [a.get("name", ""), a.get("desc", "")], t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("SRD 5.1, CC-BY-4.0", t.fb, 10, t.text2))
	mv._pop(v, Vector2(12, 52))
