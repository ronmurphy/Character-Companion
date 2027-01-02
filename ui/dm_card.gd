# The DM's card for a monster token (the user's layout, 2026-12-06: option A of
# mockups/shots/app/dm-token-card-options.png). Left: its name, HP with − and +, its stats and its
# attacks, each with Roll (the app rolls) or I rolled (the DM types the dice, the app adds), and
# who it's attacking. Right: colour, frame, Remove, and the last roll. A phone gets one column.
# The DM's rolls stay on the DM's screen (the user: "DMs roll in secret").
extends RefCounted

const CP := preload("res://core/class_play.gd")
const Walls := preload("res://core/walls.gd")

const K := preload("res://ui/kit.gd")
const Monsters := preload("res://core/monsters.gd")
const Play := preload("res://core/play.gd")
const TableNet := preload("res://core/table_net.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Rules := preload("res://core/engine.gd")
const ItemRules := preload("res://core/item_rules.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const DiceHand := preload("res://ui/dice_hand.gd")
const MP := preload("res://core/map_photo.gd")
const AttackMode := preload("res://core/attack_mode.gd")
const Sight := preload("res://core/sight.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const Lasting := preload("res://core/lasting.gd")
const MonsterNames := preload("res://core/monster_names.gd")
const InApp := preload("res://core/in_app.gd")
const Fight := preload("res://core/fight.gd")
const Reminders := preload("res://core/reminders.gd")
const TurnHarm := preload("res://core/turn_harm.gd")
const MapPrep := preload("res://core/map_prep.gd")
const NpcPage := preload("res://ui/npc_page.gd")
const Ammo := preload("res://core/ammo.gd")
const Cover := preload("res://core/cover.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const Checks := preload("res://core/checks.gd")
const Hide := preload("res://core/hide.gd")
const Fits := preload("res://core/fits.gd")
const MoreFold := preload("res://ui/more_fold.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const Charge := preload("res://core/charge.gd")
const Slots := preload("res://core/monster_slots.gd")
const DmCast := preload("res://ui/dm_cast.gd")
const Power := preload("res://ui/dm_power.gd")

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

# The DC line under a roll. On an attack (a hit roll) it isn't a save for half: a grapple's escape
# DC (2024's Grab) or what a hit makes the target save against (a ghoul's paralysis). The monster
# sweep, 2026-12-17: "DC 12 STR saving throw" and "Half on a save" showed on the bugbear's Grab.
# 2014's have theirs in the words only ("the target must make a DC 11 Constitution saving throw, taking 9
# (2d8) poison damage on a failed save, or half as much": 73 attacks had no word of it; the SRD read,
# 2026-12-25). "" when it has none.
static func dc_line(a: Dictionary) -> String:
	if not a.has("hit"):
		return "DC %d %s saving throw" % [int(a.dc.n), str(a.dc.ab)] if a.has("dc") else ""
	var desc := str(a.get("desc", ""))
	var esc := RegEx.create_from_string("(?i)escape dc (\\d+)").search(desc)
	var sv := RegEx.create_from_string("DC (\\d+) (Strength|Dexterity|Constitution|Intelligence|Wisdom|Charisma) saving throw").search(desc)
	if esc != null:
		return "Escape DC %s (grappled)" % esc.get_string(1)
	if sv != null and desc.left(sv.get_start()).contains("creature inside it"):
		sv = null  # the kraken's own save, for who it swallowed
	if sv == null and not a.has("dc"):
		return ""
	var dc := [int(sv.get_string(1)), sv.get_string(2).left(3).to_upper()] if sv != null else [int(a.dc.n), str(a.dc.ab)]
	var hurt := RegEx.create_from_string("(?:taking|or take) (?:\\d+ \\(([^)]+)\\)|(\\d+)) (\\w+) damage").search(desc, sv.get_end()) if sv != null else null
	if hurt == null:
		return "On a hit: DC %d %s save against its effect (see the stat block)" % dc
	return "On a hit: DC %d %s save, or %s %s damage%s (see the stat block)" % (dc + [hurt.get_string(1) if hurt.get_string(1) != "" else hurt.get_string(2),
		hurt.get_string(3), "; half on a success" if saves_half(a) else ""])

# Whether a made save still takes half: only where the words say so ("or half as much damage", "Success: Half
# damage"). Nothing on a success is the rule otherwise: 2014's Wing Attack ("fly up to half its flying speed"
# is no half damage), 2024's Constrict, Life Drain, Sting. One with no words (a DM's own): half, as before.
static func saves_half(a: Dictionary) -> bool:
	var desc := str(a.get("desc", "")).strip_edges()
	# (A DM's own words follow no pattern: "DC 15 Dexterity save for half", "save halves", "halved on a success".)
	return desc == "" or RegEx.create_from_string("(?i)\\bhalf\\b(?! (?:its|their|your)\\b)(?! the \\S+ (?:\\w+ )?speed)|\\bhalves\\b|\\bhalved on\\b").search(desc) != null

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

# The card, one column (the user's pick, 2026-12-09: mockups/shots/app/dm-dock-plan.png): it sits
# in the DM's column, floats where the DM drags it, or floats on a phone. Head: the name (typed
# to rename), "Look ▾" (colour and frame) and ×; then hit points, the numbers, the
# attacks with the roll under them, who it attacks, its traits and the whole stat block.
static func build(mv, tk: Dictionary, field: LineEdit, look: Control, close: Control) -> Control:
	var t: Dictionary = mv.t
	var st := Monsters.of(tk)
	var state := _state(mv, tk)
	var col := K.VB(8)
	# The die in the pencil's box: another name from the list (core/monster_names.gd), while the DM's
	# switch is on; not an NPC's (her name is the DM's). The UI audit #16, the user's pick B,
	# 2026-12-20: it was "New name" under the heading.
	var new_name := Callable()
	if mv.names_on() and str(tk.get("npc", "")) == "":
		new_name = func() -> String:
			return MonsterNames.pick(mv._tokens().map(func(x): return str(x.get("name", ""))), MonsterNames.kind_of(tk))
	col.add_child(head(mv, field, look, close, new_name))
	# "Kenny" as the heading, "Bandit · Medium humanoid · CR 1/8" under it (the user's pick B,
	# 2026-12-12: the whole "Kenny (Bandit)" didn't fit beside the buttons in the DM's column).
	var nm := str(tk.get("name", ""))
	var kind := MonsterNames.kind_of(tk) if MonsterNames.short(nm) != nm or str(tk.get("npc", "")) != "" else ""
	var sub := K.L(("%s · " % kind if kind != "" else "") + "%s %s · CR %s · %s XP" % [str(st.get("size", "")), str(st.get("type", "")), cr_text(st.get("cr", 0)), _thousands(int(st.get("xp", 0)))],
		t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	col.add_child(sub)
	var npc := npc_box(mv, tk)
	if npc != null:
		col.add_child(npc)
	col.add_child(hp_box(mv, tk, int(tk.get("hp_max", st.get("hp", 1)))))
	var down := _down_switch(mv, tk)
	if down != null:
		col.add_child(down)
	col.add_child(_numbers(mv, st, tk))
	var esc := _escape_row(mv, tk)
	if esc != null:
		col.add_child(esc)
	var acts := _acts(st)
	for a in acts:
		if str(a.get("name", "")) == "Multiattack":
			col.add_child(K.L("ACTIONS · " + str(a.get("desc", "")).replace("The %s " % str(st.get("name", "")).to_lower(), "").trim_suffix("."),
				t.fb, 11, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var fr := fight_rows(mv, tk)
	if fr != null:
		col.add_child(fr)
	# On its turn, with the DM's turn order as a list on the map, who it's attacking, its move, its
	# attacks and their answer are in its row there (turn_panel; the user's pick B, 2026-12-19, and the
	# UI audit #1 + #2's pick C, 2026-12-20): not twice.
	var in_turn := turn_shown(mv, tk)
	var sl := surprised_line(mv, tk) if not in_turn else null
	if sl != null:
		col.add_child(sl)
	if in_turn:
		var there := K.L("Its attacks this turn: in the turn order, under its name.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		there.name = "AttacksInTurnOrder"
		col.add_child(there)
		mv.set_meta("target_label", null)  # no target line on the card now (map_view._net_sheets_changed)
	else:
		# The turn order as a bar, or a phone: the card is its one panel, so the list's own picker
		# is here (the UI audit #1 + #2, the user's pick C, 2026-12-20): who it's attacking as name
		# chips (with its count on its turn), then its feet, Move, Dash and Disengage.
		var head_row := K.HB(6, [K.expand(K.center_v(K.L("Attacking", t.fb, 12, t.accent)))])
		if mv.is_turn_of(tk):
			var cnt := attack_count(mv, tk)
			head_row.add_child(attack_counter(t, int(cnt[0]), int(cnt[1])))
		col.add_child(head_row)
		var chips := target_chips(mv, tk, Callable())
		col.add_child(chips)
		# A new sheet changes its HP in place (map_view._net_sheets_changed). has_meta first: a null
		# default to get_meta is no default (an error in the log with nobody picked).
		mv.set_meta("target_label", chips.get_meta("line") if chips.has_meta("line") else null)
		var mvr := move_line(mv, tk)
		if mvr != null:
			col.add_child(mvr)
		var adv := _adv_box(mv, tk, st, acts, state)
		if adv != null:
			col.add_child(adv)
		for i in acts.size():
			if _has_row(acts[i]):
				col.add_child(_attack_row(mv, tk, st, acts[i], i, state))
		var sp := DmCast.box(mv, tk, st, state)
		if sp != null:
			col.add_child(sp)
	var leg := _legendary(mv, tk, st, state)
	if leg != null:
		col.add_child(leg)
	var day := _day_uses(mv, tk, st)
	if day != null:
		col.add_child(day)
	col.add_child(_checks_row(mv, tk, st, state))
	if not in_turn:
		var result := _result(mv, tk, st, acts, state)
		if result != null:
			col.add_child(result)
	var traits: Array = (st.get("traits", []) as Array).map(func(x): return str(x.name))
	var more := K.L(("%s   ›  full stat block" % " · ".join(traits)) if traits.size() else "›  full stat block", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	K.on_tap(more, func(): _block(mv, st))
	more.mouse_filter = Control.MOUSE_FILTER_STOP
	col.add_child(more)
	col.set_meta("counts", counts_key(mv, tk))  # map_view._leg_refresh: built again when the fight changes them
	return col

# Its actions that roll, in order: the stat block's actions, then the 2024 rules' bonus actions that
# roll (a gorgon's Trample, a nalfeshnee's Horror Nimbus). Several breaths in one power (2014's metallic
# dragons), each on its own; damage that's only in its words as dice (core/monster_saves.gd).
static func _acts(st: Dictionary) -> Array:
	var acts := []
	var its := DmCast.rows_here(st)
	for a in st.get("actions", []):
		if a is Dictionary and str(a.get("name", "")) in its:
			continue  # 2024's pit fiend: its Hellfire Spellcasting is among its spells (ui/dm_cast.gd)
		var many: Array = MonsterSaves.modes(a) if a is Dictionary else []
		acts.append_array(many if many.size() else [TurnHarm.now(MonsterSaves.with_dice(a)) if a is Dictionary else a])
	for b in st.get("bonus", []):
		if b is Dictionary and not str(b.get("name", "")) in its and _has_row(TurnHarm.now(b)):
			var c: Dictionary = TurnHarm.now(b).duplicate()
			c["name"] = "%s (bonus action)" % str(b.get("name", ""))
			acts.append(c)
	return acts

# Whether an action has a row: an attack, damage, or a save alone (Frightful Presence; ui/dm_power.gd).
static func _rolls(a: Dictionary) -> bool:
	return a.has("hit") or a.has("dmg") or not MonsterSaves.read(a).is_empty()

# …or it comes back on a d6 (Recharge 5–6) with nothing to roll or save against: a blink dog's Teleport, a frost giant's
# War Cry, a drider's spells. Use spends it and says its words.
static func _has_row(a: Dictionary) -> bool:
	return _rolls(a) or Monsters.recharge_of(a) > 0

# Whether the DM's turn order shows this monster's attacks in its row now (ui/turn_ui.gd shows_attacks).
static func turn_shown(mv, tk: Dictionary) -> bool:
	if not mv.is_inside_tree() or str(tk.get("id", "")) == "":
		return false
	return mv.get_tree().get_nodes_in_group("cc_turn_ui").any(func(tu): return tu.has_method("shows_attacks") and tu.shows_attacks(str(tk.id)))

# Its turn in the DM's turn order (the user's pick B, 2026-12-19: mockups/shots/app/tracker-attacks-
# options.jpg): what it did this turn ("1st · Shortsword → Mira: MISS, 11 vs AC 16"), the advantage
# box, its attacks and their answer, with the card's own state (mv.card_state), so a roll here is the
# card's roll. Who it's attacking is above it, in the turn order's chips.
static func turn_panel(mv, tk: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var st := Monsters.of(tk)
	var state := _state(mv, tk)
	var acts := _acts(st)
	var col := K.VB(6)
	col.name = "TurnAttacks"
	var sl := surprised_line(mv, tk)
	if sl != null:
		col.add_child(sl)
	var done: Array = mv.monster_turn.get("done", []) if mv.is_turn_of(tk) and mv.monster_turn.get("done") is Array else []
	# The last one is the answer under the attacks while it's showing; the ones before, a line each.
	var shown := done.size() - (1 if state.lines.size() and done.size() > maxi(0, int(state.get("done_was", 0))) else 0)
	var nth := 0
	for k in shown:
		var d: Dictionary = done[k]
		if d.has("gone"):  # its cast was taken back
			continue
		nth += 0 if d.has("free") else 1
		var wc: Color = t.danger if str(d.w) == "MISS" else (t.success if str(d.w) == "HIT" else (t.accent if str(d.w) != "" else t.text2))
		# The words wrap whole (a flow), its Send under them: beside them they squeezed to a letter a line.
		var fl := HFlowContainer.new()
		fl.add_theme_constant_override("h_separation", int(5 * K.S))
		fl.add_child(K.L("%s · %s%s:" % [str(d.get("free", _nth_word(nth))), str(d.a), (" → " + str(d.to)) if str(d.to) != "" else ""], t.fb, 11, t.text2))
		fl.add_child(K.L(("%s, %s" % [str(d.w), str(d.after)]) if str(d.w) != "" else str(d.get("did", "rolled")), t.fb, 11, wc))
		var hb := K.VB(2, [fl])
		hb.name = "Done%d" % (k + 1)
		var pk: Dictionary = d.get("send", {})
		if not pk.is_empty():
			if d.has("sent"):
				hb.add_child(K.HB(0, [K.expand(K.gap(0)), K.L("Sent %d to %s" % [int(pk.dmg), str(pk.to)] if int(pk.dmg) > 0 or not pk.get("goes", {}).has("rec") else "%s was asked to save" % str(pk.to), t.fb, 11, t.success)]))
			else:
				var sc: Control = mv._chip(K.L("Send %d to %s ›" % [int(pk.dmg), str(pk.to)] if int(pk.dmg) > 0 or not _asks(mv, pk, str(pk.to_dev)) else "Ask %s to save ›" % str(pk.to), t.fb, 12, t.bg.fill2), send_parked.bind(mv, tk, d), true)
				sc.name = "SendParked"
				sc.tooltip_text = "This hit wasn't sent before the next roll"
				hb.add_child(K.HB(0, [K.expand(K.gap(0)), sc]))
		col.add_child(hb)
	var adv := _adv_box(mv, tk, st, acts, state, true)
	if adv != null:
		col.add_child(adv)
	for i in acts.size():
		if _has_row(acts[i]):
			col.add_child(_attack_row(mv, tk, st, acts[i], i, state, true))
	var sp := DmCast.box(mv, tk, st, state)
	if sp != null:
		col.add_child(sp)
	var result := _result(mv, tk, st, acts, state)
	if result != null:
		col.add_child(result)
	return col

# A player's summoned weapon (Spiritual Weapon, Arcane Sword, Arcane Hand: core/srd_spells.gd
# SUMMONS) on the DM's map: whose it is, who it's going for, and Remove (the review, 2026-12-09: it
# got a plain token's card, "No stat block" and hit points to type). Its player moves it and rolls
# its attack, which comes to the DM as theirs do; its colour and shape stay its caster's.
static func summon(mv, tk: Dictionary, field: LineEdit, close: Control) -> Control:
	var t: Dictionary = mv.t
	var who := str(tk.get("who", ""))
	var whose := (who + "'s") if who != "" else "A player's"
	var col := K.VB(8)
	col.add_child(head(mv, field, null, close))
	col.add_child(K.L("%s spell, not a creature of yours" % whose, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	col.add_child(K.L("On %s turn they pick who it goes for: it moves, attacks, and its hit comes to you like theirs." % ((who + "'s") if who != "" else "their"),
		t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var state := _state(mv, tk)
	col.add_child(K.L(("Attacking: " + str(state.target)) if str(state.target) != "" else "Attacking: nobody yet", t.fb, 13, mv.aim_color(tk)))
	var remove: Control = mv._chip(K.L("Remove", t.fb, 13, t.danger), func(): mv.remove_token(mv._sel))
	remove.tooltip_text = "Off the map; %s next Move and attack puts it back while the spell lasts" % ((who + "'s") if who != "" else "its player's")
	col.add_child(K.HB(8, [K.center_v(remove), K.expand(K.L("It comes back on %s next turn with it if the spell's still on." % ((who + "'s") if who != "" else "their"),
		t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))]))
	return col

# The card's head: the name (any token's: its pencil renames it; a monster's own name without its
# kind, "Kenny" of "Kenny (Bandit)", which the line under it gives), the look button and ×.
# new_name (a monster's, names on): a die in the box, for another name from the list.
static func head(mv, field: LineEdit, look: Control, close: Control, new_name := Callable()) -> Control:
	var t: Dictionary = mv.t
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.x = 0
	field.add_theme_font_override("font", t.fh)
	field.add_theme_font_size_override("font_size", int(18 * K.S))
	# The name as a heading; the pencil turns it into a box to type in (a stray tap on the name
	# brought a tablet's keyboard up: the review, 2026-12-09). Done typing, it's a heading again.
	var name_l := K.L(MonsterNames.short(field.text), t.fh, 18, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.custom_minimum_size.x = 0
	name_l.set_meta("full", field.text)  # the whole name, put back if the box is left empty
	var hold := [null, null]  # the pencil and the die, for `editing` (made before them: a chip takes its one tap handler)
	var editing := func(on: bool):
		if not is_instance_valid(field):
			return
		if not on:
			var x := field.text.strip_edges()
			if x == "":
				field.text = str(name_l.get_meta("full", name_l.text))
			name_l.text = MonsterNames.short(field.text)
			name_l.set_meta("full", field.text)
		field.visible = on
		name_l.visible = not on
		if is_instance_valid(hold[0]):
			hold[0].visible = not on
		if is_instance_valid(hold[1]):
			hold[1].visible = on
		if on:
			field.grab_focus()
			field.select_all()
	var pencil: Control = mv._chip(K.drawn(Vector2(14, 14), func(c: Control):
		var a := Vector2(c.size.x * 0.15, c.size.y * 0.85)
		var b := Vector2(c.size.x * 0.85, c.size.y * 0.15)
		var d := (b - a).normalized()
		var p := Vector2(-d.y, d.x) * 2.4 * K.S
		c.draw_line(a + d * 4.5 * K.S, b, t.text2, 4.0 * K.S)
		c.draw_colored_polygon(PackedVector2Array([a, a + d * 4.5 * K.S + p, a + d * 4.5 * K.S - p]), t.text2)), editing.bind(true))
	pencil.tooltip_text = "Rename"
	hold[0] = pencil
	field.focus_exited.connect(editing.bind(false))
	field.visible = false
	var h := K.HB(6, [name_l, field, K.center_v(pencil)])
	if new_name.is_valid():
		# Not focusable, so a tap on it leaves the box's focus: the name goes in, the box closes.
		var die: Control = mv._chip(K.icon("d20", t.accent, 16), func():
			var given: String = new_name.call()
			if given == "" or not is_instance_valid(field):
				return
			field.text = given
			field.text_submitted.emit(given)
			mv._show_token_bar())
		die.name = "NameDie"
		die.tooltip_text = "Another name from the list"
		die.focus_mode = Control.FOCUS_NONE
		die.visible = false
		hold[1] = die
		h.add_child(K.center_v(die))
	if look != null:
		h.add_child(K.center_v(look))
	if close != null:
		h.add_child(K.center_v(close))
	return h

# An NPC's token (ui/npc_page.gd): their name when the players know them by another, their mood
# (a tap: the next), who they are and the DM's notes, from the map's list; Tell them their name;
# Edit opens the list at them. Only on the DM's device: the list is never sent.
static func npc_box(mv, tk: Dictionary) -> Control:
	var id := str(tk.get("npc", ""))
	if id == "" or not mv._dm_here():
		return null
	var n := MapPrep.npc(mv.current(), id)
	if n.is_empty():
		return null
	var t: Dictionary = mv.t
	var v := K.VB(4)
	var col := NpcPage.mood_color(t, str(n.mood))
	var top := K.HB(8)
	if str(n.name) != "" and str(n.name) != str(tk.get("name", "")):
		var real := K.L(str(n.name), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
		real.name = "NpcRealName"
		real.tooltip_text = "Their name (the players see %s)" % str(tk.get("name", ""))
		top.add_child(K.expand(K.center_v(real)))
	else:
		top.add_child(K.expand(K.gap(0)))
	var mood := K.P({"fill": Color(col, 0.18), "radius": 12, "border": col, "bw": 1.2}, K.L(NpcPage.MOOD_WORDS.get(str(n.mood), "Indifferent"), t.fb, 12, col), [10, 2, 10, 2])
	mood.name = "NpcCardMood"
	mood.tooltip_text = "Their mood: a tap for the next (Friendly, Indifferent, Hostile)"
	mood.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(mood, func():
		var cur := MapPrep.npc(mv.current(), id)
		if cur.is_empty():
			return
		cur.mood = MapPrep.MOODS[(MapPrep.MOODS.find(str(cur.mood)) + 1) % MapPrep.MOODS.size()]
		MapPrep.put_npc(mv.current(), cur)
		mv._changed()
		mv._show_token_bar()
		if NpcPage.is_open(mv):
			NpcPage.fill(mv))
	top.add_child(K.center_v(mood))
	var edit_c: Control = mv._chip(K.L("Edit", t.fb, 12, t.text2), func():
		if NpcPage.is_open(mv):
			NpcPage._commit(mv)
			mv.get_node("NpcPage").set_meta("sel", id)
			NpcPage.fill(mv)
		else:
			NpcPage.toggle(mv, id)
		mv._rebuild_bar())
	edit_c.name = "NpcEdit"
	edit_c.tooltip_text = "Open this map's NPCs at them"
	top.add_child(K.center_v(edit_c))
	v.add_child(top)
	if str(n.who) != "":
		var who := K.L(str(n.who), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		who.name = "NpcCardWho"
		v.add_child(who)
	if str(n.notes).strip_edges() != "":
		var notes := K.L(str(n.notes).strip_edges(), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		notes.name = "NpcCardNotes"
		v.add_child(notes)
	if str(n.name) != "" and str(n.name) != str(tk.get("name", "")):
		var tell: Control = mv._chip(K.L("Tell them: %s" % str(n.name), t.fb, 12, t.accent), func():
			var cur := MapPrep.npc(mv.current(), id)
			if cur.is_empty():
				return
			tk["name"] = str(cur.name)
			cur.shown = ""
			MapPrep.put_npc(mv.current(), cur)
			mv._changed()
			mv._show_token_bar()
			if NpcPage.is_open(mv):
				NpcPage.fill(mv))
		tell.name = "NpcTell"
		tell.tooltip_text = "The players learn their name: the token shows it"
		v.add_child(K.HB(0, [tell, K.expand(K.gap(0))]))
	var p := K.P({"fill": Color(col, 0.07), "radius": 10, "border": Color(col, 0.45), "bw": 1.0}, v, [10, 6, 10, 8])
	p.name = "NpcBox"
	return p

# Hit points: type an amount, then − (damage) or + (healing); empty means 1. = sets them to the
# amount (Gabe at the game, 2026-12-11: "edit on the fly a monsters hp"); more than its most raises
# its most too.
static func hp_box(mv, tk: Dictionary, hp_max: int) -> Control:
	var t: Dictionary = mv.t
	var hp := int(tk.get("hp", hp_max))
	var amt := K.field(LineEdit.new(), t, 15, 6)
	amt.placeholder_text = "0"
	amt.custom_minimum_size.x = 48 * K.S
	amt.alignment = HORIZONTAL_ALIGNMENT_CENTER
	amt.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	amt.add_theme_font_override("font", t.fb)
	amt.add_theme_font_size_override("font_size", int(15 * K.S))
	# Only a whole number counts: junk or "-5" isn't 0 HP (the review, 2026-12-17: "=" with "-5" dropped
	# the monster; "-5" and − took 1). A minus typed in is the amount (5).
	var change := func(sign_: int):
		var tx := amt.text.strip_edges()
		if tx != "" and not tx.is_valid_int():
			amt.text = ""
			amt.placeholder_text = "HP?"
			return
		var n := maxi(1, absi(tx.to_int())) if tx != "" else 1
		tk["hp_max"] = hp_max
		set_hp(mv, tk, hp + sign_ * n)
		mv._changed()
		mv._show_token_bar()
		mv._canvas.queue_redraw()
	var set_to := func():
		var tx := amt.text.strip_edges()
		if tx == "" or not tx.is_valid_int() or tx.to_int() < 0:
			amt.text = ""
			amt.placeholder_text = "HP?"
			return
		var n := tx.to_int()
		tk["hp_max"] = maxi(hp_max, n)
		set_hp(mv, tk, n)
		mv._changed()
		mv._show_token_bar()
		mv._canvas.queue_redraw()
	var top := K.HB(4, [K.L(str(hp), t.fh, 22, t.danger if hp == 0 else t.text), K.center_v(K.L("/ %d" % hp_max, t.fb, 13, t.text2))])
	var eq: Control = _round(mv, "=", t.accent, set_to)
	eq.name = "HpSet"
	eq.tooltip_text = "Set its hit points to this number"
	var row := K.HB(8, [K.expand(K.VB(2, [K.L("HIT POINTS", t.fb, 10, t.text2), top, hp_bar(t, float(hp) / maxf(1.0, hp_max))])),
		K.center_v(amt), K.center_v(_round(mv, "−", t.danger, func(): change.call(-1))), K.center_v(_round(mv, "+", t.success, func(): change.call(1))), K.center_v(eq)])
	return K.P({"fill": Color(t.bg.fill, 0.5), "radius": 10}, row, [10, 4, 8, 6])

static func hp_bar(t: Dictionary, frac: float) -> Control:
	var bar := K.drawn(Vector2(60, 6), func(c: Control):
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(t.text2, 0.22))
		c.draw_rect(Rect2(Vector2.ZERO, Vector2(c.size.x * clampf(frac, 0, 1), c.size.y)), t.danger if frac < 0.5 else t.accent))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return bar

# At 0: down, ticked; the DM may keep it standing at 1 HP (the user, 2026-12-07: "it may be
# plot that an enemy won't fall").
static func _down_switch(mv, tk: Dictionary) -> Control:
	if int(tk.get("hp", 1)) != 0 or not mv._is_monster(tk):
		return null
	var sw := switch(mv.t, [["Down", mv.t.danger, "skull"], ["Stays up at 1", mv.t.success, "Charmed"]], 0, func(_i: int):
		tk["hp"] = 1
		TableNet.restore_aims(mv._tokens(), tk)
		var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
		if net != null and net.role != "":
			net.log_put({"k": "up", "who": str(tk.get("name", "")), "art": str(tk.get("art", "")), "at": Time.get_unix_time_from_system()})
		mv._changed()
		mv._show_token_bar()
		mv._canvas.queue_redraw())
	# Knocked out instead of killed (ui/hit_card.gd knocked_put), by the table's year: here no app knows who hit it.
	var HitCard = load("res://ui/hit_card.gd")
	var kn = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var ko: Control
	if HitCard.knocked(kn, str(tk.get("id", ""))):
		ko = K.L("Knocked out: unconscious and stable.", mv.t.fb, 13, mv.t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	else:
		ko = K.HB(0, [mv._chip(K.L("Knocked out, not dead", mv.t.fb, 13, mv.t.accent), func():
			var y := Monsters.table_year()
			if y == "2024":
				tk["hp"] = 1
			if kn != null:
				HitCard.knocked_put(kn, str(tk.get("id", "")), int(tk.hp))
				if kn.role != "":
					kn.log_put({"k": "fight", "text": "%s is knocked out: %s." % [str(tk.get("name", "")), "1 hit point, unconscious until it regains any, a DC 10 Medicine check or a short rest" if y == "2024" else "unconscious and stable at 0"], "at": Time.get_unix_time_from_system()})
			mv._changed()
			mv._show_token_bar()
			mv._canvas.queue_redraw()), K.expand(K.gap(0))])
	ko.name = "KnockedOut"
	sw = K.VB(6, [sw, ko])
	# Its hit points taken off by hand: the app doesn't know the damage or its type, so the save is the DM's.
	var st := Monsters.of(tk)
	var HB = load("res://core/hit_back.gd")
	if HB.tough(st) > 0 and not HB.tough_used(tk):
		var rl := K.L("Relentless: %d damage or less leaves it at 1 HP instead, once until it rests." % HB.tough(st), mv.t.fb, 13, mv.t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		rl.name = "ToughNote"
		return K.VB(4, [sw, rl])
	if not Monsters.fort_rolls(st, 1, 1, "", false):
		return sw
	var b := Monsters.save_bonus(st, "con")
	var why := K.L("Undead Fortitude: a CON save (%s) against DC 5 + the damage keeps it up at 1 HP, unless the damage was radiant or a critical hit." % load("res://core/util.gd").signed(b), mv.t.fb, 13, mv.t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	why.name = "FortNote"
	return K.VB(4, [sw, why])

# AC, speed, passive Perception, and the abilities that matter most in a fight, as small boxes.
static func _numbers(mv, st: Dictionary, tk := {}) -> Control:
	var ab: Array = st.get("abilities", [10, 10, 10, 10, 10, 10])
	var pp := ""
	var sm := RegEx.create_from_string("passive perception (\\d+)").search(str(st.get("senses", "")))
	if sm != null:
		pp = sm.get_string(1)
	var sp := str(st.get("speed", "")).split(",")[0].replace(" ft.", "")
	var slow: int = mv.slowed_ft(tk, sp.to_int() if sp.is_valid_int() else -1) if not tk.is_empty() else 0
	if slow > 0 and sp.is_valid_int():
		sp = "%d ▾" % maxi(0, sp.to_int() - slow)  # 2024's Slow (its line below says who)
	var off := _slow_ac(mv, tk)
	return boxes(mv.t, [["AC", str(int(st.get("ac", 0)) - off) + (" ▾" if off > 0 else "")], ["SPEED", sp], ["PASSIVE", pp],
		["STR", mod(ab[0])], ["DEX", mod(ab[1])], ["CON", mod(ab[2])]])

# What the Slow spell takes off its AC (core/lasting.gd).
static func _slow_ac(mv, tk: Dictionary) -> int:
	return Lasting.less(_fight_conds(TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null, str(tk.get("id", ""))))

static func boxes(t: Dictionary, pairs: Array) -> Control:
	var row := K.HB(4)
	for pair in pairs:
		var b := K.P({"fill": Color(t.bg.fill, 0.5), "radius": 8}, K.VB(0, [K.L(pair[0], t.fb, 9, t.text2, HORIZONTAL_ALIGNMENT_CENTER), K.L(pair[1], t.fh, 16, t.text, HORIZONTAL_ALIGNMENT_CENTER)]), [3, 2, 3, 3])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	return row

# An attack: its name and numbers, then Roll (the app rolls) or I rolled (the DM types the dice).
# under: its buttons on their own line under it (the turn order's narrow row: its words get the width).
static func _attack_row(mv, tk: Dictionary, st: Dictionary, a: Dictionary, idx: int, state: Dictionary, under := false) -> Control:
	var t: Dictionary = mv.t
	var info := []
	if a.has("hit"):
		info.append("%s to hit" % signed(int(a.hit)))
	if a.has("dc"):
		info.append("DC %d %s" % [int(a.dc.n), str(a.dc.ab)])
	for d in a.get("dmg", []):
		info.append(("%s %s" % [d.dice, d.type]).strip_edges())
	var only: bool = not a.has("hit") and not a.has("dmg")  # a save alone: used, not rolled
	if only:
		var rec := MonsterSaves.read(a)
		if rec.is_empty() and not a.has("dc"):  # nothing to roll or save against (_has_row): what it does
			info.append(leg_short(st, a).get_slice(", requiring", 0).trim_suffix("."))
		elif not a.has("dc"):
			info.append("DC %d %s" % [int(rec.dc), str(rec.ab).to_upper()])
		if MonsterSaves.short(rec) != "":
			info.append(MonsterSaves.short(rec))
	var key := str(a.get("of", a.name))  # two breaths in one power: one Recharge, one count a day
	var rc := Monsters.recharge_of(a)
	var fe := _fight_e(mv, tk)
	var spent: bool = rc > 0 and fe.get("spent") is Dictionary and fe.spent.has(key)
	var day_n: Array = Monsters.day_uses(st).filter(func(x): return x.name == Monsters._title(key.get_slice(" (", 0)))
	if day_n.size():
		info.append("%d of %d left" % [maxi(0, int(day_n[0].n) - _day_used(tk, day_n[0].name)), int(day_n[0].n)] + (" till it rests" if day_n[0].rest else " today"))
	elif a.has("usage") and not spent:  # spent: its "Used · 5–6" chip says it
		info.append(str(a.usage))
	# Its d6 at the start of this turn (core/fight.gd turn_start): "Back · d6: 5" or "d6: 3, not yet",
	# on its own turn only (after it, the row's Used chip, or none, says it).
	var d6 := int(fe.rolled.get(key, 0)) if rc > 0 and fe.get("rolled") is Dictionary and mv.is_turn_of(tk) else 0
	# Lit by a legendary action that makes "one Claw or Tail attack" (leg_use; the user's pick A,
	# 2026-12-12, mockups/shots/app/two-attacks-options.jpg): either roll is that attack, walking
	# first as far as the action lets it ("moves up to half its Speed").
	var lit: Dictionary = state.lit if state.get("lit") is Dictionary and str(a.name) in (state.lit.get("names", []) as Array) else {}
	# Melee and ranged look different (Gabe, game night 2026-12-18: he meant the crossbow, tapped the
	# scimitar, and the bandit walked off): a sword in orange or a bow in blue, the word, the row's edge.
	var kind := attack_kind(a)
	var kcol: Color = KIND_COL.get(kind, t.accent)
	var kline := K.HB(6, [K.expand(K.L(" · ".join(info), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))])
	if kind != "":
		kline.add_child(K.L(KIND_WORD[kind], t.fb, 11, kcol))
		kline.move_child(kline.get_child(-1), 0)
	var names := K.VB(0, [K.L(str(a.name), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), kline])
	# A melee attack at someone out of reach, on its turn: "Move first", not a Roll that walks it off
	# (the user's pick B, 2026-12-19: mockups/shots/app/tracker-attacks-options.jpg).
	var away := {} if not lit.is_empty() else out_of_reach(mv, tk, a)
	if not away.is_empty():
		var al := K.L(("%s is behind a wall: Move first" % away.who) if away.walled else ("%s is %d sq away: Move first" % [away.who, int(away.far)]), t.fb, 11, Color("e0a03c"), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		al.name = "MoveFirst"
		names.add_child(al)
	if not lit.is_empty():
		# Under its name, what lit it (seen: beside a wrapping name it squeezed it to a letter a line).
		var tag := K.P({"fill": Color(t.accent, 0.25), "radius": 8, "border": t.accent, "bw": 1.0}, K.L(str(lit.get("from", "")), t.fb, 10, t.accent), [5, 0, 5, 0])
		tag.name = "LitFor"
		names.add_child(K.HB(0, [tag, K.expand(K.gap(0))]))
		names.move_child(names.get_child(-1), 1)
	if d6 > 0:
		var dl := K.L(("d6: %d, not yet" if spent else "Back · d6: %d") % d6, t.fb, 11, t.text2 if spent else t.success)
		dl.name = "D6"
		names.add_child(dl)
	# Its ammunition, when the DM counts it (core/ammo.gd): "17 arrows" (a tap: change it), the first
	# shot's "how many?", "Out of arrows" (Roll anyway).
	var ak := Ammo.kind_of(a) if Ammo.on() and a.has("hit") else ""
	var ammo_n := Ammo.left(tk, st, ak) if ak != "" else -1
	if ak != "":
		names.add_child(_ammo_line(mv, tk, a, ak, ammo_n, state))
	var am_row := adv_for(mv, tk, st, a, state) if a.has("hit") else {}
	var how := int(am_row.get("mode", 0))
	if how != 0:
		# Why, the rules' (not the DM's own call: the switch says that).
		var r_row: Dictionary = am_row.get("rules", {})
		var why_row: Array = (r_row.get("adv", []) if how == 1 else r_row.get("dis", [])) if not am_row.get("dm", false) and int(r_row.get("mode", 0)) == how else []
		var hl := K.L("Rolls with " + ADV_WORD[how] + ((": " + "; ".join(why_row)) if why_row.size() else ""), t.fb, 11, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		hl.name = "RollsWith"
		names.add_child(hl)
	if (am_row.get("rules", {}) as Dictionary).has("past"):
		var pl := K.L(str(am_row.rules.past), t.fb, 11, Color("e0a03c"), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		pl.name = "PastRange"
		names.add_child(pl)
	var cov_row := cover_said(int(am_row.get("cover", 0)), (am_row.get("rules", {}) as Dictionary).get("cover", {}), am_row.get("cover_dm", false) == true)
	if cov_row != "" and (under or int(am_row.get("cover", 0)) > 0):  # why, in the turn list; on its card the box above says why
		var cvl := K.L(cov_row if under else Cover.chip_words(int(am_row.get("cover", 0))), t.fb, 11, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		cvl.name = "RowCover"
		names.add_child(cvl)
	var row := K.HB(6, [K.expand(names)])
	if kind != "":
		# (Made only when it's used: made for every row, a Multiattack's stayed until the app closed, one more at each
		# redraw of the card: the laptop's console, 2026-12-30, "60 RIDs of type CanvasItem were leaked".)
		var icon := K.P({"fill": Color(kcol, 0.16), "radius": 15, "border": kcol, "bw": 1.5}, K.center(K.glyph("ranged" if kind == "ranged" else "melee", kcol, 18)), [4, 4, 4, 4])
		row.add_child(K.center_v(icon))
		row.move_child(row.get_child(-1), 0)
	var btns: Container = row
	if not away.is_empty() or (under and lit.is_empty()):
		# Its buttons under it: the column is narrow (they wrap rather than widen it). Out of reach,
		# no Move of its own: the one Move is under who it's attacking (move_line; the UI audit #2,
		# the user's pick C, 2026-12-20: Move was there, here and in the bar's Attack ▾).
		var fl := K.flow(6, 4)
		fl.alignment = FlowContainer.ALIGNMENT_END
		btns = fl
	# Roll anyway / I rolled out of reach: it rolls where it stands (_close_in walks nowhere).
	var anyway := func():
		if not away.is_empty():
			state["blocked"] = str(a.name)
	# A breath (Recharge 5–6) used in this fight: "Used · 5–6" till its d6 brings it back at its turn
	# (core/fight.gd turn_start); a tap gives it back by hand.
	if spent:
		var used: Control = mv._chip(K.L("Used · %s" % ("6" if rc >= 6 else "%d–6" % rc), t.fb, 12, t.danger), func():
			var net = TableNet.running(mv.get_tree())
			if net != null:
				net.fight_op({"op": "leg", "id": str(tk.get("id", "")), "k": "back", "name": key}))
		used.name = "Used"
		used.tooltip_text = "Its d6 comes at the start of its turn. Tap: it's back now"
		row.add_child(K.center_v(used))
	var spend := func():
		var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
		if rc > 0 and net != null and not _fight_e(mv, tk).is_empty():
			net.fight_op({"op": "leg", "id": str(tk.get("id", "")), "k": "spend", "name": key, "n": rc})
		if day_n.size() and _day_used(tk, day_n[0].name) < int(day_n[0].n):
			_day_put(mv, tk, day_n[0].name, _day_used(tk, day_n[0].name) + 1)
		if ak != "" and (not Ammo.is_thrown(ak) or _thrown_now(mv, tk, a)):
			Ammo.spend(tk, st, ak)  # one arrow; a javelin only when thrown (out of its reach)
			mv._changed()
	# A lit row's roll is the legendary action's attack: it walks as far as that lets it, then the
	# lights go (after a stop for an opportunity attack they stay, with the feet it has left).
	var walk_lit := func(near: Dictionary) -> void:
		if lit.is_empty():
			return
		if near.ok:
			state.erase("lit")
		elif near.has("left") and state.get("lit") is Dictionary:
			state.lit["move"] = int(near.left)
	var plain_roll: bool = away.is_empty() and ammo_n != 0  # out of reach or out of arrows: "Roll anyway"
	btns.add_child(K.center_v(mv._chip(K.L("Use" if only else "Roll" if plain_roll else "Roll anyway", t.fb, 13, t.bg.fill2 if plain_roll else t.accent), func():
			if no_target(mv, tk, a) or charm_stop(mv, tk, a) or over_stop(mv, tk, st, a):
				return
			anyway.call()
			var near: Dictionary = await _attack_near(mv, tk, a, state, int(lit.get("move", -1)))
			walk_lit.call(near)
			if near.ok:
				spend.call()
			if not near.ok:
				_anew(mv, tk, state)
			state.lines = near.lines + (_roll(st, a, mv, state, tk) if near.ok else [])
			if near.ok:
				_charge_after(mv, tk, st, a, state)
			state.typing = -1
			mv._show_token_bar(), plain_roll)))
	var typed: Control = mv._chip(K.L("I rolled", t.fb, 13, t.accent), func():
			if no_target(mv, tk, a) or charm_stop(mv, tk, a) or over_stop(mv, tk, st, a):
				return
			anyway.call()
			var near: Dictionary = await _attack_near(mv, tk, a, state, int(lit.get("move", -1)))
			walk_lit.call(near)
			_anew(mv, tk, state)
			if not near.ok:
				state.lines = near.lines
				state.typing = -1
			else:
				spend.call()
				state["pre"] = near.lines
				state.typing = idx
				state.lines = []
			mv._show_token_bar())
	if only:
		typed.free()  # no dice of the DM's in it
	else:
		btns.add_child(K.center_v(typed))
	if not lit.is_empty():
		var lp := K.P({"fill": Color(t.accent, 0.12), "radius": 8, "border": t.accent, "bw": 2.0}, row, [10, 4, 6, 4])
		lp.name = "Lit"
		lp.set_meta("lit", true)
		return lp
	if btns != row:
		btns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body: Control = row if btns == row else K.VB(4, [row, btns])
	var p := K.P({"fill": Color(kcol if kind != "" else t.accent, 0.05), "radius": 8, "border": Color(kcol, 0.6) if kind != "" else Color(t.accent, 0.3), "bw": 1.5 if kind != "" else 1.0}, body, [10, 4, 6, 4])
	p.name = "Attack_" + kind if kind != "" else "Attack"
	return p

# Under an attack's name, its ammunition: "17 arrows" (a tap opens the fix: 10 · 20 · 40, −1, +1),
# "arrows: how many? 10 · 20 · 40" the first time, "Out of arrows" at none.
static func _ammo_line(mv, tk: Dictionary, a: Dictionary, ak: String, n: int, state: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var open := n < 0 or str(state.get("ammo_fix", "")) == str(a.name)
	var col: Color = t.danger if n == 0 else t.text2
	var say := K.L(("Out of %s" % ak) if n == 0 else Ammo.words(n, ak), t.fb, 11, col)
	var line := K.flow(4, 3)
	line.name = "Ammo"
	line.set_meta("said", say.text)
	var redo := func():
		mv._changed()
		mv._show_token_bar()
	var small := func(text: String, fn: Callable) -> Control:
		var c := K.P({"fill": Color(t.bg.fill2, 0.95), "radius": 8, "border": Color(t.accent, 0.5), "bw": 1.0}, K.L(text, t.fb, 11, t.accent), [6, 1, 6, 1])
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(c, fn)
		c.name = "Ammo_" + text
		return c
	if open:
		line.add_child(K.center_v(say))
		for k in Ammo.ASK:
			line.add_child(small.call(str(k), func():
				Ammo.set_count(tk, ak, k)
				state.erase("ammo_fix")
				redo.call()))
		if n >= 0:
			line.add_child(small.call("−1", func():
				Ammo.set_count(tk, ak, n - 1)
				redo.call()))
			line.add_child(small.call("+1", func():
				Ammo.unspend(tk, ak)
				redo.call()))
			line.add_child(small.call("Done", func():
				state.erase("ammo_fix")
				mv._show_token_bar()))
		return line
	var chip := K.P({"fill": Color(t.bg.fill2, 0.95), "radius": 8, "border": Color(col, 0.6), "bw": 1.0}, K.L(say.text, t.fb, 11, col), [6, 1, 6, 1])
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.name = "Ammo_count"
	K.on_tap(chip, func():
		state["ammo_fix"] = str(a.name)
		mv._show_token_bar())
	chip.tooltip_text = "Its %s (counted one a shot). Tap: change it" % ak
	line.add_child(chip)
	return line

# A thrown weapon thrown: its target is out of its reach (in reach it's a stab, as _close_in).
# A thrown weapon thrown now: its target out of its reach. With no target picked, counted as thrown
# (the DM rolled it from the card; a stab is usually at someone beside it, picked).
static func _thrown_now(mv, tk: Dictionary, a: Dictionary) -> bool:
	var aim := str(tk.get("target", ""))
	for x in mv._tokens():
		if aim != "" and str(x.get("id", "")) == aim:
			return not mv.reaches(tk, x, attack_reach(mv, a))
	return true

const KIND_COL := {"melee": Color("de924a"), "ranged": Color("70a4f0"), "thrown": Color("de924a")}
const KIND_WORD := {"melee": "melee", "ranged": "ranged", "thrown": "melee or thrown"}

# "melee", "ranged" or "thrown" (a javelin, a dagger: "Melee or Ranged", in reach a stab, past it a
# throw, as _close_in), "" for one that isn't an attack roll (a breath, a gaze).
static func attack_kind(a: Dictionary) -> String:
	var desc := str(a.get("desc", ""))
	if not a.has("hit"):
		return ""
	if desc.begins_with("Melee or Ranged"):
		return "thrown"
	if desc.begins_with("Ranged"):
		return "ranged"
	if desc.begins_with("Melee"):
		return "melee"
	return ""

# A spell attack, not a weapon's: 2014's stat blocks say so ("Ranged Spell Attack"); 2024's only say "Ranged Attack
# Roll", so there it's one whose damage has nothing bludgeoning, piercing or slashing (Hurl Flame, a Priest's Radiant Flame).
static func spell_hit(a: Dictionary, by: Dictionary) -> bool:
	var desc := str(a.get("desc", "")).strip_edges()
	if desc.contains(" Attack Roll:"):
		return desc.begins_with("Ranged") and by.size() > 0 and not by.keys().any(func(x): return str(x).to_lower() in ["bludgeoning", "piercing", "slashing"])
	return desc.contains(" Spell Attack:")

# A melee attack's reach, in squares ("reach 10 ft." on the attack; 5 ft. without).
static func attack_reach(mv, a: Dictionary) -> int:
	var m := RegEx.create_from_string("reach (\\d+) ft").search(str(a.get("desc", "")))
	return maxi(1, (int(m.get_string(1)) if m != null else 5) / maxi(1, MP.feet(mv.current())))

# On its turn, a melee attack whose target isn't in its reach (too far, or across a wall or a shut
# door): {who, far (squares), walled, at (their id)}; {} when it is, or it isn't its turn, or nobody's
# picked.
static func out_of_reach(mv, tk: Dictionary, a: Dictionary) -> Dictionary:
	if attack_kind(a) != "melee" or not mv.is_inside_tree() or not mv.is_turn_of(tk):
		return {}
	var aim := str(tk.get("target", ""))
	if aim == "":
		return {}
	for x in mv._tokens():
		if str(x.get("id", "")) != aim:
			continue
		var reach := attack_reach(mv, a)
		if mv.reaches(tk, x, reach):
			return {}
		var far := gap(tk, x, mv)
		return {"who": str(x.get("name", "them")), "far": far, "walled": far >= 0 and far <= reach, "at": aim}
	return {}

# Move: it walks into its reach of them (map_view walk_into_reach, as a melee attack's walk-in), round
# walls and through doors, as far as its feet go; the map says how far it went. The turn order's
# Move and an attack's "Move first" (both aimed at them first).
static func walk_to(mv, id: String, at: String) -> void:
	if mv == null or not is_instance_valid(mv):
		return
	var toks: Array = mv._tokens()
	var i := -1
	var j := -1
	for k in toks.size():
		if str(toks[k].get("id", "")) == id:
			i = k
		if str(toks[k].get("id", "")) == at:
			j = k
	if i < 0 or j < 0:
		return
	var tk: Dictionary = toks[i]
	var who := str(toks[j].get("name", ""))
	var reach: int = reach_squares(Monsters.of(tk))
	var r: Dictionary = await mv.walk_into_reach(i, j, reach)
	if not is_instance_valid(mv) or not mv.is_inside_tree():
		return
	var ft := MP.feet(mv.current())
	var nm := str(tk.get("name", "It"))
	var said := ""
	var door := (" It opens the door." if int(r.get("doors", 0)) == 1 else " It opens %d doors." % int(r.doors)) if int(r.get("doors", 0)) > 0 else ""
	if r.has("bash"):
		# Its action went on a locked door (ui/door_card.gd): no attack this turn.
		door += " %s Its action is used." % load("res://ui/door_card.gd").bash_said(r.bash)
	if r.has("waiting"):
		mv.map_note("Waiting for %s: an opportunity attack? Then Move again." % str(r.waiting), mv._opp_go_on, 8.0, "Go on")
		mv._show_token_bar()
		return
	if r.has("opp"):
		# It stopped as it left someone's reach (map_view walk_into_reach): its note asks them, with Go on.
		mv._show_token_bar()
		return
	if int(r.moved) == 0 and not r.reached and r.has("bash"):
		said = "%s:%s" % [nm, door]
	elif int(r.moved) > 0 and r.reached:
		said = "%s moved %d ft to %s.%s" % [nm, int(r.moved) * ft, who, door]
	elif int(r.moved) > 0:
		said = "%s moved %d ft toward %s: still %d squares away.%s" % [nm, int(r.moved) * ft, who, int(r.far), door]
	elif r.reached and r.has("bash"):
		said = "%s:%s %s is in reach." % [nm, door, who]
	elif r.reached:
		said = "%s opens the door: %s is in reach." % [nm, who] if door != "" else "%s is already in reach of %s." % [nm, who]
	else:
		said = "%s can't get any closer to %s this turn." % [nm, who]
	mv.map_note(said, Callable(), 7.0 if r.has("bash") else 4.0)
	mv._show_token_bar()

# In a fight, on its card (the UI audit #4, the user's pick B, 2026-12-20: mockups/shots/app/ui-audit-04-
# row-tap.jpg; a row tap in the turn order opens the card, so its pop-up isn't the only place for
# them): its conditions, each with × to take it off, and + Add (the rounds and the list: ui/turn_ui.gd
# cond_pop); its place in the order with Turn order › (Make it their turn, Earlier, Later, Set
# initiative, Take out: turn_ui order_pop). The DM's only; null out of a fight or not in it.
static func fight_rows(mv, tk: Dictionary) -> Control:
	var e := _fight_e(mv, tk)
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if e.is_empty() or net == null or not net.is_dm():
		return null
	var t: Dictionary = mv.t
	var id := str(e.id)
	var tu = null  # the turn order, for its pop-ups
	for x in mv.get_tree().get_nodes_in_group("cc_turn_ui"):
		if x.has_method("cond_pop") and x.active:
			tu = x
	var v := K.VB(6)
	v.name = "FightRows"
	v.set_meta("key", rows_key(mv, tk))  # map_view._leg_refresh: this box again when it changes
	var fl := K.flow(6, 4)
	fl.name = "Conditions"
	fl.add_child(K.center_v(K.L("Conditions", t.fb, 12, t.text2)))
	var conds: Array = e.get("conds", []) if e.get("conds") is Array else []
	for c in conds:
		var n := str(c.get("n", ""))
		var left := int(c.get("left", -1))
		var chip: Control = mv._chip(K.L(n + ((" · %d" % left) if left > 0 else "") + "  ×", t.fb, 12, _amber(t)), func():
			net.fight_op({"op": "cond", "id": id, "n": n, "on": false, "left": -1}))
		chip.name = "Cond_" + n
		chip.tooltip_text = ("Take %s off" % n) + ((" (%d rounds left)" % left) if left > 0 else "") + ("\n" + Lasting.rule(n, load("res://core/turn_due.gd").year(net, e, n, Monsters.table_year()) == "2024", false) if Lasting.is_one(n) else "")
		fl.add_child(chip)
	# 2024's Weapon Mastery on it (core/fight.gd mast_put): what a player's hit left there; a tap takes it off.
	for m in e.get("mast", []) if e.get("mast") is Array else []:
		if Fight.mast_word(m) == "":
			continue
		var mc: Control = mv._chip(K.L(Fight.mast_word(m) + "  ×", t.fb, 12, t.accent), func():
			net.fight_op({"op": "mastery", "id": id, "uid": str(m.get("uid", "")), "on": false}))
		mc.name = "Mast_" + str(m.get("p", ""))
		mc.tooltip_text = Fight.mast_why(m)
		fl.add_child(mc)
	# Burning, swallowed (core/turn_harm.gd): a tap takes it off, and what came with it.
	for w in TurnHarm.chips(e):
		var hc: Control = mv._chip(K.L(str(w.n) + "  ×", t.fb, 12, _amber(t)), func(): net.harm_off(id, w.tie, w.uid))
		hc.name = "Harm_" + str(w.n).validate_node_name()
		hc.tooltip_text = "Take %s off" % str(w.n)
		fl.add_child(hc)
	if str(e.get("surp", "")) != "" and Fight.surprise_open(net.fight, e, str(e.surp)):
		var sc: Control = mv._chip(K.L("Surprised  ×", t.fb, 12, _amber(t)), func(): net.fight_op({"op": "surprise", "id": id, "on": false}))
		sc.name = "Surprised"
		sc.tooltip_text = "Not surprised after all"
		fl.add_child(sc)
	if conds.is_empty() and TurnHarm.words(e).is_empty() and tu == null:
		fl.add_child(K.center_v(K.L("none", t.fb, 12, t.text2)))
	# What it concentrates on: a tap picks it, or takes it off (core/table_net.gd "conc").
	var on_spell := str(e.get("mconc", ""))
	if on_spell != "":
		var cc: Control = mv._chip(K.L("Concentrating: %s  ×" % on_spell, t.fb, 12, t.success), func(): net.conc_put(id, ""))
		cc.name = "Concentrating"
		cc.tooltip_text = "It stops concentrating: what the spell holds ends with it"
		fl.add_child(cc)
	elif tu != null and str(e.get("dev", "")) == "" and Monsters.conc_spells(Monsters.of(tk), str(tk.get("ed", Monsters.table_year()))).size():
		var cp: Control = mv._chip(K.L("Concentrating ›", t.fb, 12, t.success), func(): tu.conc_pop(id))
		cp.name = "ConcPick"
		cp.tooltip_text = "It cast a spell it concentrates on: a hit asks for its CON save"
		fl.add_child(cp)
	if tu != null:
		var add: Control = mv._chip(K.L("+ Add", t.fb, 12, t.accent), func(): tu.cond_pop(id))
		add.name = "CondAdd"
		add.tooltip_text = "Put a condition on it: how many rounds, then which"
		fl.add_child(add)
	v.add_child(fl)
	var place := "waiting for initiative" if e.get("init") == null else "%s · %d" % [_nth_word(Fight.place(net.fight, id)), int(e.init)]
	var row := K.flow(6, 4)
	row.name = "InTheOrder"
	row.add_child(K.center_v(K.L("In the order: " + place, t.fb, 12, t.text2)))
	if e.get("init") != null and str(net.fight.get("cur", "")) != id and int(net.fight.get("round", 0)) > 0:
		# One tap, as the row's pop-up had it (Gabe at the game, 2026-12-11: "click on a enemy and then
		# set it as their turn"); in Turn order › it was a tap more (a downside of the UI audit #4).
		var now: Control = mv._chip(K.L("Their turn now", t.fb, 12, t.accent), func(): net.fight_op({"op": "set_turn", "id": id}))
		now.name = "TheirTurnNow"
		now.tooltip_text = "Make it their turn"
		row.add_child(now)
	var given := more_given(net.fight, e)
	if given >= 0:
		# A player's turn: the DM can give one more attack (Haste, a magic item, a feature the app
		# doesn't know); the turn lock's count goes up (core/table_net.gd "more"). Here, not a row of
		# the turn order on every player's turn (the UI audit's odd controls, 2026-12-20).
		var ma: Control = mv._chip(K.L("+1 attack" + (" (%d given)" % given if given > 0 else ""), t.fb, 12, t.accent), func(): net.fight_op({"op": "more", "id": id}))
		ma.name = "MoreAttack"
		ma.tooltip_text = "One more attack this turn: Haste, a magic item, a feature the app doesn't know"
		row.add_child(ma)
	if tu != null:
		var go: Control = mv._chip(K.L("Turn order ›", t.fb, 12, t.accent), func(): tu.order_pop(id))
		go.name = "TurnOrderGo"
		go.tooltip_text = "Make it their turn, Earlier, Later, Set initiative, Take out of the fight"
		row.add_child(go)
	v.add_child(row)
	return v

# The conditions' colour (as the turn order's): amber, darker on a light theme.
static func _amber(t: Dictionary) -> Color:
	return Color("#e0a050") if t.bg.fill.get_luminance() < 0.5 else Color("#9a5a14")

# The token's entry in the table's fight, or {} (no table, no fight, or not in it).
static func _fight_e(mv, tk: Dictionary) -> Dictionary:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or not net.in_fight() or str(tk.get("id", "")) == "":
		return {}
	return Fight.entry(net.fight, str(tk.id))

# What the card's counts are now, to see when the fight changed them (map_view._leg_refresh).
static func counts_key(mv, tk: Dictionary) -> String:
	var e := _fight_e(mv, tk)
	return JSON.stringify([e.get("leg", 0), e.get("leg_once", []), e.get("spent", {}), e.get("rolled", {}), tk.get("lr", 0), tk.get("day", {}), tk.get("lair", false), mv.is_turn_of(tk), Fight.cant_yet(e), _no_legs(mv, tk)])

# None while it's Incapacitated (both years).
static func _no_legs(mv, tk: Dictionary) -> bool:
	return _fight_conds(TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null, str(tk.get("id", ""))).any(func(n): return n in Play.INCAPACITATING)

# A player on their turn: how many more attacks the DM gave this turn (0 or more; core/table_net.gd
# _turn_key's key); -1 for a monster, or not their turn.
static func more_given(f: Dictionary, e: Dictionary) -> int:
	if e.is_empty() or str(e.get("dev", "")) == "" or int(f.get("round", 0)) <= 0 or str(f.get("cur", "")) != str(e.get("id", "")):
		return -1
	var mo = e.get("more", {})
	return int(mo.get("n", 0)) if mo is Dictionary and str(mo.get("key", "")) == "%s/%s/%s" % [str(f.get("id", "")), str(int(f.get("round", 0))), str(f.get("cur", ""))] else 0

# What its fight rows show now (fight_rows): its conditions and place, as whole numbers (the fight
# back from the host has 15.0 for 15). map_view._leg_refresh makes that box alone again when it
# changes, not the card: initiatives coming in move everyone's place, and a name or hit points
# being typed on the card would go.
static func rows_key(mv, tk: Dictionary) -> String:
	var e := _fight_e(mv, tk)
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() and not e.is_empty() else null
	if net == null:
		return ""
	var conds: Array = (e.get("conds", []) as Array).map(func(c): return "%s:%d" % [str(c.get("n", "")), int(c.get("left", -1))]) if e.get("conds") is Array else []
	return JSON.stringify([conds, -1 if e.get("init") == null else int(e.init), Fight.place(net.fight, str(e.id)),
		str(net.fight.get("cur", "")) == str(e.id), more_given(net.fight, e), str(e.get("surp", "")), Fight.cant_yet(e), e.get("mast", []), e.get("mconc", ""), TurnHarm.chips(e)])

# Surprised by 2014's rule and its first turn isn't over (core/fight.gd cant_yet): said over its
# attacks, here and in the turn order. The DM isn't stopped, only told. Null when it isn't.
static func surprised_line(mv, tk: Dictionary) -> Control:
	if not Fight.cant_yet(_fight_e(mv, tk)):
		return null
	var l := K.L("Surprised: it can't move or act on its first turn, or react until that turn is over." + (" No legendary actions till then." if Monsters.of(tk).has("legendary") else ""),
		mv.t.fb, 13, _amber(mv.t), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	l.name = "SurprisedLine"
	return l

# Legendary actions (the user's pick B, 2026-12-12, mockups/shots/app/legendary-options.jpg): a row
# each with Use (what it costs); in a fight, how many are left till its turn, counted in the fight
# (core/table_net.gd "leg") and back at its turn. "In its lair" when it has more there (4 a round,
# 4 Legendary Resistance a day). Legendary Resistance left today under them, with New day.
static func _legendary(mv, tk: Dictionary, st: Dictionary, state: Dictionary) -> Control:
	var legs: Array = st.get("legendary", []) if st.get("legendary") is Array else []
	var lr_day := Monsters.lr_per_day(st)
	if legs.is_empty() and lr_day.is_empty():
		return null
	var t: Dictionary = mv.t
	var e := _fight_e(mv, tk)
	var lair: bool = tk.get("lair", false) == true
	var v := K.VB(4)
	var head := K.HB(8)
	if legs.size():
		var left := Monsters.leg_left(st, int(e.get("leg", 0)), lair)
		var hl := K.L("LEGENDARY ACTIONS · " + (("%d of %d left" % [left[0], left[1]]) if not e.is_empty() else ("%d a round" % left[1])),
			t.fb, 11, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		hl.name = "LegHead"
		head.add_child(K.expand(hl))
	else:
		head.add_child(K.expand(K.gap(0)))
	if Monsters.leg_uses(st).size() > 1 or lr_day.size() > 1:
		# A tick box (the user, 2026-12-12: "a small tick box … (in lair?) and if enabled then it gets
		# 4 instead of 3"), ticked by the DM; nothing asks at Fight!.
		var uses := Monsters.leg_uses(st)
		var tick := K.P({"fill": t.accent if lair else Color(0, 0, 0, 0), "radius": 3, "border": t.accent if lair else t.text2, "bw": 1.5},
			K.L("✓" if lair else "", t.fb, 11, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [0, 0, 0, 0])
		tick.custom_minimum_size = Vector2(16, 16) * K.S
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var words := "In its lair" + ((" (%d a round)" % int(uses[1])) if legs.size() and uses.size() > 1 else "")
		var lc := K.P({}, K.HB(6, [K.center_v(tick), K.L(words, t.fb, 11, t.accent if lair else t.text2)]), [4, 4, 2, 4])
		lc.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(lc, func():
			tk["lair"] = not lair
			mv._changed()
			mv._show_token_bar())
		lc.name = "Lair"
		lc.tooltip_text = "In its lair it has more: %s" % ", ".join(([Monsters.leg_uses_text(st)] if legs.size() else []) + (["%d Legendary Resistance a day" % int(lr_day[1])] if lr_day.size() > 1 else []))
		head.add_child(K.center_v(lc))
	v.add_child(head)
	var once: Array = e.get("leg_once", []) if e.get("leg_once") is Array else []
	for a in legs:
		var cost := Monsters.leg_cost(a)
		var left := Monsters.leg_left(st, int(e.get("leg", 0)), lair)
		var info := []
		if a.has("hit"):
			info.append("%s to hit" % signed(int(a.hit)))
		if a.has("dc"):
			info.append("DC %d %s" % [int(a.dc.n), str(a.dc.ab)])
		for d in a.get("dmg", []):
			info.append(("%s %s" % [d.dice, d.type]).strip_edges())
		if not a.has("hit") and not a.has("dmg"):
			var rec := MonsterSaves.read(a)
			if rec.is_empty() or MonsterSaves.short(rec) == "":
				info = [leg_short(st, a)]
			else:
				info = ["DC %d %s" % [int(rec.dc), str(rec.ab).to_upper()], MonsterSaves.short(rec)]
		var sp := DmCast.Cast.legend(st, a)  # a spell it casts (2024's dragons, lich, mummy lord and vampire)
		if sp.size():
			var x: Dictionary = sp.spells[0]
			var year := Monsters.cast_year(tk)
			var cast := DmCast.Cast.action(x, year)
			info = [DmCast.Cast.said(x, year)] + DmCast.said_of(cast, x, year).filter(func(w): return w != "legendary action") + ([str(x.words)] if str(x.words) != "" else [])
		var names := K.VB(0, [K.L(str(a.name), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
			K.L(" · ".join(info), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
		var row := K.HB(6, [K.expand(names)])
		var why := ""
		if not e.is_empty():
			if Monsters.leg_once(a) and str(a.name) in once:
				why = "Used this round"
			elif Fight.cant_yet(e):
				why = "Surprised"  # SRD 5.1: "If surprised, it can't use them until after its first turn in the combat"
			elif _no_legs(mv, tk):
				why = "Can't: it's incapacitated"
			elif mv.is_turn_of(tk):
				why = "After another's turn"  # "only at the end of another creature's turn"
			elif int(left[0]) < cost:
				why = "None left" if int(left[0]) == 0 else "%d left" % int(left[0])
		var ray := DmCast.next_ray(mv, tk, st, state, sp) if sp.size() else null
		if ray != null:  # (why it can't be used again goes under it)
			row.add_child(K.center_v(ray if why == "" else K.VB(2, [ray, K.L(why, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_RIGHT)])))
		elif why != "":
			row.add_child(K.center_v(K.L(why, t.fb, 12, t.text2)))
		else:
			var use: Control = mv._chip(K.L("Use (%d)" % cost, t.fb, 13, t.accent), func(): leg_use(mv, tk, st, a, state))
			use.name = "LegUse"
			row.add_child(K.center_v(use))
		v.add_child(K.P({"fill": Color(t.accent, 0.04), "radius": 8, "border": Color(t.accent, 0.3), "bw": 1.0}, row, [10, 4, 6, 4]))
	var back := DmCast.last_row(mv, tk, state, Monsters.cast_year(tk), true)
	if back != null:
		v.add_child(back)
	if lr_day.size():
		var lr := Monsters.lr_left(st, int(tk.get("lr", 0)), lair)
		var ll := K.L("Legendary Resistance: %d of %d left today" % [lr[0], lr[1]], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		ll.name = "LrLeft"
		var lrow := K.HB(8, [K.expand(ll)])
		if int(tk.get("lr", 0)) > 0:
			var nd: Control = mv._chip(K.L("New day", t.fb, 11, t.text2), func():
				Monsters.rested(tk, true)
				mv._changed()
				mv._show_token_bar())
			nd.tooltip_text = "All its Legendary Resistance back (after a long rest, a new day)"
			lrow.add_child(K.center_v(nd))
		v.add_child(lrow)
	return v

# What it can do so many times a day, or once till it rests, a chip each with what's left (Healing Touch 2/3):
# a tap uses one, a tap on a used-up one brings it back (a slip). New day: all of it, Legendary Resistance too.
static func _day_uses(mv, tk: Dictionary, st: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var all := Monsters.day_uses(st)
	if all.is_empty():
		return null
	var counted := DmCast.counted(st)  # its spells have theirs by level (ui/dm_cast.gd)
	var uses := all.filter(func(x): return not counted.has(x.name))
	var fl := K.flow(6, 4)
	fl.name = "DayUses"
	if uses.size():
		fl.add_child(K.center_v(K.L("Uses left today", t.fb, 12, t.text2)))
	for x in uses:
		var used := _day_used(tk, x.name)
		var left := maxi(0, int(x.n) - used)
		var c: Control = mv._chip(K.L("%s %d/%d" % [x.name, left, int(x.n)], t.fb, 12, t.accent if left > 0 else t.text2),
			func():
				_day_put(mv, tk, x.name, used + 1 if left > 0 else 0)
				mv._show_token_bar())
		c.set_meta("use", x.name)
		c.tooltip_text = ("Back after a short or long rest. " if x.rest else "Back after a long rest. ") + ("Tap: it used one" if left > 0 else "Tap: not used after all")
		fl.add_child(c)
	if all.any(func(x): return _day_used(tk, x.name) > 0):
		var nd: Control = mv._chip(K.L("New day", t.fb, 11, t.text2), func():
			Monsters.rested(tk, true)
			mv._changed()
			mv._show_token_bar())
		nd.name = "DayNew"
		nd.tooltip_text = "All of them back (after a long rest, a new day)"
		fl.add_child(nd)
	var em := _eminence_row(mv, tk, st)
	if fl.get_child_count() == 0:
		fl.free()
		return K.VB(4, [em]) if em != null else null
	return fl if em == null else K.VB(4, [fl, em])

# The 2014 priest's Divine Eminence, on its turn: a bonus action and a spell slot, and its melee weapon hits deal 3d6
# radiant more till the turn ends, a die more for each slot level above 1st. A chip a slot it has left; once used,
# what it gives (× takes it back, the slot too). The dice go with the hit by themselves (trait_rider).
static func _eminence_row(mv, tk: Dictionary, st: Dictionary) -> Control:
	if Slots.eminence(st).is_empty() or not mv.is_turn_of(tk):
		return null
	var t: Dictionary = mv.t
	var fl := K.flow(6, 4)
	fl.name = "Eminence"
	var on := int(mv.monster_turn.get("eminence", 0))
	var slots := Slots.of(st).filter(func(s): return s.level == on if on > 0 else Slots.left(s, tk.get("day")) > 0)
	if slots.is_empty():
		return null
	fl.add_child(K.center_v(K.L("Divine Eminence" if on > 0 else "Divine Eminence, a bonus action", t.fb, 12, t.text2)))
	for s in slots:
		var e := Slots.eminence(st, s.level)
		var c: Control = mv._chip(K.L("%s %s on its melee hits this turn  ×" % [e.dice, e.type] if on > 0 else "%s: %s" % [Slots.said(s.level), e.dice], t.fb, 12, t.success if on > 0 else t.accent), func():
			mv.monster_turn["eminence"] = 0 if on > 0 else int(s.level)
			_day_put(mv, tk, s.name, maxi(0, _day_used(tk, s.name) + (-1 if on > 0 else 1)))
			mv._show_token_bar())
		c.set_meta("eminence", s.level)
		c.tooltip_text = "Not used after all: its %s-level slot is back" % Slots.said(s.level) if on > 0 else "Before it attacks: spends a %s-level slot, %s %s more on each melee hit till its turn ends" % [Slots.said(s.level), e.dice, e.type]
		fl.add_child(c)
	return fl

static func _day_used(tk: Dictionary, nm: String) -> int:
	return int(tk.day.get(nm, 0)) if tk.get("day") is Dictionary else 0

static func _day_put(mv, tk: Dictionary, nm: String, n: int) -> void:
	# (A new one, never changed in place: a guest DM sends what differs from the copy it sent last.)
	tk["day"] = (tk.day if tk.get("day") is Dictionary else {}).merged({nm: n}, true)
	mv._changed()

# A legendary action's line on the card: "Moves up to half its Speed, and it makes one Rend attack."
# from "The dragon moves up to half its Speed, …" (its first sentence, the name taken off).
static func leg_short(st: Dictionary, a: Dictionary) -> String:
	var d := str(a.get("desc", "")).strip_edges()
	var nm := str(st.get("name", "")).to_lower()
	for pre in ["the %s " % nm, "the %s " % nm.get_slice(" ", nm.get_slice_count(" ") - 1), "the %s " % nm.get_slice(" ", 0).trim_suffix(",")]:  # (the last: a vampire's forms)
		if d.to_lower().begins_with(pre):
			d = d.substr(pre.length())
			break
	var dot := d.find(". ")
	if dot > 0:
		d = d.substr(0, dot + 1)
	return d.left(1).to_upper() + d.substr(1) if d != "" else ""

# One is spent, counted in the fight; what the answer says of it.
static func leg_spent(mv, tk: Dictionary, st: Dictionary, nm: String, cost: int, once: bool) -> String:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var e := _fight_e(mv, tk)
	var said := "%s: %s, a legendary action" % [str(tk.get("name", "It")), nm]
	if net == null or e.is_empty():
		return said
	var left := Monsters.leg_left(st, int(e.get("leg", 0)), tk.get("lair", false) == true)
	net.fight_op({"op": "leg", "id": str(tk.get("id", "")), "k": "use", "n": cost, "name": nm, "once": once})
	return said + " · %d of %d left till its turn" % [maxi(0, int(left[0]) - cost), int(left[1])]

# A legendary action used (its row's Use on the card):
# counted in the fight; one with dice rolls as an attack row's Roll does.
static func leg_use(mv, tk: Dictionary, st: Dictionary, a: Dictionary, state: Dictionary) -> void:
	var t: Dictionary = mv.t
	var sp := DmCast.Cast.legend(st, a)
	if sp.size():
		await DmCast.cast(mv, tk, st, state, sp, sp.spells[0], Monsters.cast_year(tk), false, false)
		return
	var lines := []
	# Pounce's "makes one Rend attack": its Rend, rolled; "one Claw or Tail attack": the DM picks above.
	var atts := Monsters.leg_attacks(st, a)
	var att: Dictionary = a if _rolls(a) else (atts[0] if atts.size() == 1 else {})
	if not att.is_empty() and (no_target(mv, tk, att) or charm_stop(mv, tk, att)):
		return  # nobody picked: the reminder, and the legendary action isn't spent
	lines.append([leg_spent(mv, tk, st, str(a.name), Monsters.leg_cost(a), Monsters.leg_once(a)), 13, t.text2])
	if not att.is_empty():
		if att != a:
			lines.append([leg_short(st, a), 13, t.text2])
		# "moves up to half its Speed, and it makes one Rend attack": it walks that far first.
		var mm := RegEx.create_from_string("(?i)moves up to (half )?its speed").search(str(a.get("desc", ""))) if att != a else null
		var move: int = (mv.speed_squares(tk, false, true) / (2 if mm.get_string(1) != "" else 1)) if mm != null else -1
		var near: Dictionary = await _attack_near(mv, tk, att, state, move)
		if not near.ok:
			_anew(mv, tk, state)
		state.lines = lines + near.lines + (_roll(st, att, mv, state, tk) if near.ok else [])
		if not near.ok and int(near.get("left", -1)) >= 0:
			# Stopped for an opportunity attack: its Rend row lit with the feet it has left, so a roll
			# there walks the rest as the legendary action's own move (asked again on the way).
			mv._sync_turn()
			state["lit"] = {"names": [str(att.name)], "from": str(a.name), "move": int(near.left)}
	else:
		_anew(mv, tk, state)
		state.lines = lines + [[leg_short(st, a), 15, t.text]]
		if atts.size() > 1:
			# "one Claw or Tail attack": those rows above light up; either roll is it (_attack_row).
			var mm2 := RegEx.create_from_string("(?i)moves up to (half )?its speed").search(str(a.get("desc", "")))
			var move2: int = (mv.speed_squares(tk, false, true) / (2 if mm2.get_string(1) != "" else 1)) if mm2 != null else -1
			mv._sync_turn()  # a turn change not yet seen here would clear the lights just set
			state["lit"] = {"names": atts.map(func(x): return str(x.name)), "from": str(a.name), "move": move2}
			var how_far := (" It walks up to %d ft first." % (move2 * MP.feet(mv.current()))) if move2 > 0 else ""
			state.lines.append(["Roll its %s, lit above.%s" % [" or ".join(atts.map(func(x): return str(x.name))), how_far], 13, t.accent])
	state.typing = -1
	mv._show_token_bar()

# Grappled by a player: who holds it, and Escape (ui/hit_card.gd grapple_escape: its check, rolled).
static func _escape_row(mv, tk: Dictionary) -> Control:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null:
		return null
	var HitCard = load("res://ui/hit_card.gd")
	var e: Dictionary = HitCard.grapple_on(net, str(tk.get("id", "")))
	if e.is_empty():
		return null
	var t: Dictionary = mv.t
	var vs := ("DC %d" % int(e.get("dc", 0))) if str(e.get("rules", "2014")) == "2024" else "%s's Athletics" % str(e.get("who", "their"))
	var line := K.L("Grappled by %s · escape: its Athletics or Acrobatics vs %s" % [str(e.get("who", "?")), vs], t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var go: Control = mv._chip(K.L("Escape ›", t.fb, 13, t.bg.fill2), func():
		var st := _state(mv, tk)
		if st.get("rolling") != null and st.rolling.rolling():
			return  # tapped again while its die rolls: one try
		var cant := Play.cant_act_of(_fight_conds(net, str(tk.get("id", ""))))
		if cant != "":  # escaping is its action
			_anew(mv, tk, st)
			st.typing = -1
			st.lines = [["%s can't try: it's %s." % [str(tk.get("name", "It")), cant.to_lower()], 13, t.text2]]
			mv._show_token_bar()
			return
		var d := randi_range(1, 20)
		var d2 := randi_range(1, 20)
		var hand := DiceHand.new()
		hand.add(20, d)
		if int(load("res://core/grapple.gd").monster_side(Monsters.of(tk), {"rules": "2014"}, _fight_conds(net, str(tk.get("id", ""))), [], HitCard.withered(net, str(tk.get("id", "")))).mode) != 0:
			hand.add(20, d2)  # Poisoned, Frightened: two, and the lower counts
		_dice(mv, st, hand)
		hand.then(func():
			if not is_instance_valid(mv) or not mv.is_inside_tree():
				return
			var x: Dictionary = HitCard.grapple_escape(net, str(tk.get("id", "")), d, d2)
			if x.is_empty():
				return
			_anew(mv, tk, st)
			st.lines = [["%s tries to escape" % str(tk.get("name", "It")), 13, t.text2],
				["%s: d20 (%d%s) %s%s = %d vs %d: %s" % [x.ab, int(x.d), (", not %d: %s" % [int(x.d2), str(x.why)]) if x.has("d2") else "", ("+ %d" % int(x.b)) if int(x.b) >= 0 else ("− %d" % -int(x.b)), SaveEdge.less_said(int(x.get("less", 0)), int(x.get("tired", 0))), int(x.tot), int(x.vs), "free" if x.free else "still grappled"], 16, t.success if x.free else t.text]]
			st.typing = -1
			mv._show_token_bar()), true)
	return K.HB(8, [line, K.center_v(go)])

# Any save or check for the monster (the user, 2026-12-11: "this needs to be done for any monster
# need to roll a save, or a skill check"): "Save or check ›" opens its six saves and the skills (the
# stat block's own bonus, else the ability's; its listed skills first, in the accent colour). A tap
# rolls a plain d20 with its bonus, shows it under the attacks, and puts it in the history for the
# DM only ("DMs roll in secret").
static func _checks_row(mv, tk: Dictionary, st: Dictionary, state: Dictionary) -> Control:
	var t: Dictionary = mv.t
	if not state.get("checks", false):
		var open: Control = mv._chip(K.L("Save or check ›", t.fb, 13, t.accent), func():
			state["checks"] = true
			mv._show_token_bar())
		var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
		if net == null or not net.is_dm() or net.table_token(str(tk.get("id", ""))).is_empty():
			return K.HB(0, [open, K.expand(K.gap(0))])
		var fell: Control = mv._chip(K.L("It fell ›", t.fb, 13, t.accent), func(): load("res://ui/hurt_heal.gd").open(mv.get_tree(), t, net, tk))
		fell.name = "ItFell"
		fell.tooltip_text = "How many feet: the damage and Prone follow"
		return K.HB(6, [open, fell, K.expand(K.gap(0))])
	var v := K.VB(4)
	var hide := K.L("Hide", t.fb, 12, t.text2)
	hide.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(hide, func():
		state.erase("checks")
		mv._show_token_bar())
	v.add_child(K.HB(8, [K.expand(K.L("SAVES", t.fb, 11, t.accent)), hide]))
	var saves := K.flow(5)
	for ab in ["str", "dex", "con", "int", "wis", "cha"]:
		var b: int = Monsters.save_bonus(st, ab)
		var listed := str(st.get("saves", "")).to_lower().contains(ab)
		saves.add_child(_check_chip(mv, tk, state, "%s save" % ab.to_upper(), b, listed))
	v.add_child(saves)
	v.add_child(K.L("CHECKS", t.fb, 11, t.accent))
	var skills := K.flow(5)
	var listed_sk := []
	var rest := []
	for sk in Rules.SKILLS:
		var on := str(st.get("skills", "")).to_lower().contains(str(sk[2]).to_lower())
		(listed_sk if on else rest).append(sk)
	for sk in listed_sk + rest:
		var b: int = Checks.monster_bonus(st, {"skill": str(sk[0]), "ability": str(sk[1])})
		skills.add_child(_check_chip(mv, tk, state, str(sk[2]), b, listed_sk.has(sk)))
	v.add_child(skills)
	return K.P({"fill": Color(t.accent, 0.04), "radius": 8, "border": Color(t.accent, 0.3), "bw": 1.0}, v, [10, 6, 10, 6])

static func _check_chip(mv, tk: Dictionary, state: Dictionary, what: String, b: int, listed: bool) -> Control:
	var t: Dictionary = mv.t
	var col: Color = t.accent if listed else t.text
	var c := K.P({"fill": Color(col, 0.1), "radius": 8, "border": Color(col, 0.5), "bw": 1.0}, K.L("%s %s" % [what, signed(b)], t.fb, 12, col), [7, 3, 7, 3])
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(c, func(): _check_roll(mv, tk, state, what, b))
	return c

# The 3D dice of a monster's roll (ui/dice_hand.gd), over its card, when the DM picked them (the map's
# View menu; else the answer is there at once): on the DM's screen only, never sent. The card says
# "Rolling…" till they lie still (_result), then what they showed.
static func _dice(mv, state: Dictionary, hand) -> void:
	if not DiceHand.monsters() or not mv.is_inside_tree():
		return
	var at: Vector2 = mv.get_viewport_rect().get_center()
	var card = mv.get("_card_node")
	if is_instance_valid(card) and card.is_visible_in_tree():
		at = card.get_global_rect().get_center()
	if hand.throw(mv.get_tree(), {"look": "theme:obsidian", "at": at, "size": 64.0, "hold": 1.0}) == null:
		return
	state["rolling"] = hand
	hand.then(func():
		if state.get("rolling") == hand:
			state.erase("rolling")
		if is_instance_valid(mv) and mv.is_inside_tree():
			mv._show_token_bar())

static func _check_roll(mv, tk: Dictionary, state: Dictionary, what: String, b: int) -> void:
	var t: Dictionary = mv.t
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	# Its conditions count (core/save_edge.gd), and a check is at disadvantage while Poisoned or Frightened (the SRD
	# read, 2026-12-25: this was a plain d20, a restrained goblin's DEX save too).
	var edge := {}
	if what.ends_with(" save"):
		edge = SaveEdge.at(net, tk, what.substr(0, 3))
		SaveEdge.stagger_used(net, str(tk.get("id", "")), edge)
	else:
		var sk: Array = Rules.SKILLS.filter(func(x): return x[2] == what)  # (else "WIS check")
		var bad: Array = Checks.monster_bad(_fight_conds(net, str(tk.get("id", ""))), str(sk[0][1]) if sk.size() else what.left(3).to_lower())
		if what == "Athletics":  # the only skill of STR or CON
			bad = bad + load("res://ui/hit_card.gd").withered(net, str(tk.get("id", ""))).slice(0, 1).map(func(n): return "%s's Staff of Withering" % n)
		var good: Array = Checks.keen(Monsters.of(tk), _fight_conds(net, str(tk.get("id", "")))) if what == "Perception" else []
		edge = {"adv": good, "dis": bad, "mode": signi(good.size()) - signi(bad.size()), "tired": SaveEdge.tired(_fight_conds(net, str(tk.get("id", ""))))}
	var name := str(tk.get("name", "It"))
	_anew(mv, tk, state)
	if int(edge.get("sure", 0)) < 0:
		state.lines = [["%s · %s" % [name, what], 13, t.text2], ["Fails: it's %s" % edge.why, 20, t.text]]
		state["lr_ask"] = state.lines  # (Legendary Resistance still can)
		state.typing = -1
		if net != null:
			net.log_put({"k": "check", "who": name, "what": what, "total": 0, "said": "fails: it's %s" % edge.why, "art": str(tk.get("art", "")), "dm_only": true,
				"at": Time.get_unix_time_from_system()})
		mv._show_token_bar()
		return
	var d1 := randi_range(1, 20)
	var d2 := randi_range(1, 20) if int(edge.mode) != 0 else 0
	var d: int = SaveEdge.best(edge, d1, d2)
	var why: String = SaveEdge.said(edge)
	var hand := DiceHand.new()
	hand.add_d20({"d": d, "dice": [d1, d2] if d2 > 0 else [d1]})
	var bane: int = SaveEdge.less(edge)  # (Bane on saves only: at() alone says it)
	if edge.has("d4"):
		hand.add(4, int(edge.d4))
	_dice(mv, state, hand)
	var said := SaveEdge.sum_said(edge, SaveEdge.dice(d1, d2), b)
	state.lines = [["%s · %s" % [name, what], 13, t.text2], ["%s = %d" % [said, d + b - bane], 20, t.text]]
	if why != "":
		state.lines.append([why.substr(0, 1).to_upper() + why.substr(1), 12, t.text2])
		said += ", " + why
	# In sunlight or not is the DM's to say (sun_word): the number it would be there, ready. Disadvantage and advantage cancel out.
	var sun := sun_check(mv, Monsters.of(tk), what)
	if sun != "" and int(edge.mode) >= 0:
		var in_sun: int = d1 if int(edge.mode) > 0 else mini(d1, randi_range(1, 20))
		var its := edge.merged({"mode": 0}, true)
		state.lines.append(["In sunlight (%s): %s %d" % [sun, "no advantage," if int(edge.mode) > 0 else "disadvantage,", SaveEdge.best(its, in_sun, 0) + b - bane], 13, t.text])
	if what.ends_with(" save"):
		state["lr_ask"] = state.lines  # a failed one may succeed instead (_lr_row), while these lines show
	state.typing = -1
	if net != null:
		net.log_put({"k": "check", "who": name, "what": what, "total": d + b - bane, "said": said, "art": str(tk.get("art", "")), "dm_only": true,
			"at": Time.get_unix_time_from_system()})
	mv._show_token_bar()

# The roll under the attacks: the dice being typed, or the last roll with Send and End turn.
static func _result(mv, tk: Dictionary, st: Dictionary, acts: Array, state: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var result := K.VB(4)
	var border: Color = t.accent
	if state.get("cast_act") is Dictionary:  # a spell's dice the DM types (ui/dm_cast.gd cast)
		acts = acts + [state.cast_act]
	if state.typing >= 0 and state.typing < acts.size():
		result.add_child(_typed(mv, st, acts[state.typing], state, tk))
	elif state.get("rolling") != null and state.rolling.rolling():
		result.add_child(K.L("Rolling…", t.fb, 15, t.text2))
	elif state.lines.size():
		for ln in state.lines:
			if ln.size() > 3 and ln[3] is Dictionary:
				# hit_word: MISS / HIT / CRITICAL HIT big, "11 vs Mira's AC 16" after it; the box takes its colour.
				var big := K.L(str(ln[0]), t.fh, int(ln[1]), Color(ln[2]))
				big.name = "HitWord"
				result.add_child(K.HB(10, [K.center_v(big), K.expand(K.center_v(K.L(str(ln[3].get("after", "")), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))]))
				border = Color(ln[2])
				continue
			result.add_child(K.L(str(ln[0]), t.fb, int(ln[1]), Color(ln[2]), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var lr := _lr_row(mv, tk, st, state)
		if lr != null:
			result.add_child(lr)
		var ch := _charge_rows(mv, state)
		if ch != null:
			result.add_child(ch)
		var sr := _send_row(mv, tk, state)
		if sr != null:
			result.add_child(sr)
		var tr := _turn_row(mv, tk, state)
		if tr != null:
			result.add_child(tr)
	if result.get_child_count() == 0:
		result.queue_free()
		return null
	var box := K.P({"fill": Color(border, 0.1), "radius": 10, "border": border, "bw": 1.5 if border == t.accent else 2.0}, result, [12, 8, 12, 8])
	box.name = "RollResult"
	# A new answer (a roll, the dice being typed): the card scrolls to it (map_view._card_scroll_to;
	# the gauntlet, 2026-12-15: on the big tablet Roll's answer landed below the screen, and a Roll
	# looked like it did nothing).
	# New: lines set again (each answer is a new list, even with the same words: a second Roll out of
	# reach) or typing begun again (after a Cancel); not the same answer drawn again (Antigravity's
	# review, 2026-12-16: a hash of the words missed those).
	if state.get("rolling") != null and state.rolling.rolling():
		box.set_meta("new", true)  # (and again when the answer takes its place)
	elif not is_same(state.get("shown_lines"), state.lines) or int(state.get("shown_typing", -2)) != int(state.typing):
		state["shown_lines"] = state.lines
		state["shown_typing"] = int(state.typing)
		box.set_meta("new", true)
	return box

# A charge (the user's pick C with A, 2026-12-12, mockups/shots/app/charge-options.jpg): an attack
# whose extra damage needs it to have moved N ft straight at the target first (the 2024 boar's Gore:
# 1d6 more and Prone). After a hit the app reads its move this turn (map_view monster_turn's trail
# since its last attack): a charge is added by itself, "It charged: moved 30 ft straight ×" (× takes
# it off); when the move doesn't show one (moved in bits, round a corner, before its turn), "+ Charged:
# 1d6 piercing, Prone" adds it.
const SIZES := ["Tiny", "Small", "Medium", "Large", "Huge", "Gargantuan"]

static func charge_rider(st: Dictionary, a: Dictionary) -> Dictionary:
	for s in InApp.monster_steps(st, a):
		if str(s.get("if", "")) == "charge" and str(s.get("do", "")) in ["extra", "instead"]:
			return s
	return Charge.of(st, a)  # 2014's is a trait

# 2014's Martial Advantage (hobgoblin) and Sneak Attack (spy, assassin), as a charge is: extra dice once a turn, of the
# attack's own kind, when its words hold now. {} when they don't, or this turn's went with an earlier hit.
# And a 2014 priest's Divine Eminence, on every melee hit of the turn it was used (_eminence_row).
static func trait_rider(mv, tk: Dictionary, st: Dictionary, a: Dictionary, state: Dictionary, mode: int) -> Dictionary:
	var em := int(mv.monster_turn.get("eminence", 0)) if mv.is_turn_of(tk) and str(a.get("desc", "")).begins_with("Melee") and str(a.get("desc", "")).contains("Weapon Attack") else 0
	if em > 0 and not Slots.eminence(st).is_empty():
		return {"do": "extra", "name": "Divine Eminence", "why": "a %s-level slot" % Slots.said(em), "tip": "On each melee hit till its turn ends"}.merged(Slots.eminence(st, em))
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or not str(a.get("desc", "")).contains("Weapon Attack") or (a.get("dmg", []) as Array).is_empty() \
			or (net.in_fight() and str(state.get("once", "")) == net._turn_key()):
		return {}
	for n in ["Martial Advantage", "Sneak Attack (1/Turn)"]:
		var m := RegEx.create_from_string("extra \\d+ \\((\\d+d\\d+)\\) damage").search(_trait(st, n))
		if m == null:
			continue
		var i: int = mv._token_index(str(tk.get("target", "")))
		var ally := _ally_by(mv, net, tk, mv._tokens()[i]) if i >= 0 else ""
		var sneak: bool = n.begins_with("Sneak")
		var why := "advantage" if sneak and mode == 1 else ("%s is next to %s" % [ally, str(mv._tokens()[i].get("name", "it"))] if ally != "" and (mode >= 0 or not sneak) else "")
		if why != "":
			return {"do": "extra", "dice": m.get_string(1), "type": str(a.dmg[0].get("type", "")), "name": n.get_slice(" (", 0), "why": why}
	return {}

# An ally of tk within 5 ft of tgt, "that isn't incapacitated": its name, "" for none.
static func _ally_by(mv, net, tk: Dictionary, tgt: Dictionary) -> String:
	var side := _side(mv, tk)
	var bench: Dictionary = mv._bench()
	var toks: Array = mv._tokens()
	for i in toks.size():
		var x: Dictionary = toks[i]
		if side != "none" and not is_same(x, tk) and not is_same(x, tgt) and not bench.has(i) and side == _side(mv, x) and int(x.get("hp", x.get("hp_max", 1))) > 0 and not _down(mv, net, x) and gap(x, tgt, mv) <= 1 \
				and not _fight_conds(net, str(x.get("id", ""))).any(func(n): return n in Play.INCAPACITATING):
			return str(x.get("name", "an ally"))
	return ""

# "moved 30 ft straight" when its trail since its last attack was a charge at its target: at least
# the rider's feet, straight (no more squares walked than the line takes, every square near it),
# ending nearer the target by about as much; the target no bigger than the rider says (a player: their
# size now, a bear's in Wild Shape; Medium when their sheet doesn't say). "" otherwise.
static func charge_read(mv, tk: Dictionary, s: Dictionary) -> String:
	if not mv.is_turn_of(tk) or not (mv.monster_turn.get("trail") is Array):
		return ""
	var trail: Array = mv.monster_turn.trail
	if trail.size() < 2:
		return ""
	var ft := MP.feet(mv.current())
	var a: Vector2i = trail[0]
	var b: Vector2i = trail[-1]
	var line := maxi(absi(b.x - a.x), absi(b.y - a.y))
	var walked := int(mv.monster_turn.get("moved", 0)) - int(mv.monster_turn.get("trail_from", 0))
	var need := int(s.get("ft", 20))
	if line * ft < need or walked > line + 1:
		return ""
	var av := Vector2(a)
	var bv := Vector2(b)
	for p in trail:
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p), av, bv)
		if q.distance_to(Vector2(p)) > 0.8:
			return ""
	var tg: Dictionary = {}
	for x in mv._tokens():
		if str(x.get("id", "")) == str(tk.get("target", "")) and str(tk.get("target", "")) != "":
			tg = x
	if tg.is_empty():
		return ""
	var tv := Vector2(int(tg.get("c", 0)), int(tg.get("r", 0)))
	if av.distance_to(tv) - bv.distance_to(tv) < line * 0.7:
		return ""  # not towards it
	var player: bool = tg.get("me", false) or str(tg.get("owner", "")) != ""
	var size := "Medium" if player else Monsters.token_size(tg)
	if player:
		var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
		var sh: Dictionary = net.sheet_for(str(tg.get("owner", ""))) if net != null else {}
		var now: int = load("res://core/grapple.gd").size_now(sh) if not sh.is_empty() else -1
		if now >= 0:
			size = SIZES[now]
	if s.has("size") and SIZES.find(size) > SIZES.find(str(s.size)):
		return ""
	return "moved %d ft straight" % (line * ft)

# After its attack is rolled (Roll, or the DM's own dice): a charge to offer, or added by itself.
static func _charge_after(mv, tk: Dictionary, st: Dictionary, a: Dictionary, state: Dictionary, die := 0) -> void:
	state.erase("charge")
	var s := charge_rider(st, a)
	var auto := charge_read(mv, tk, s) if not s.is_empty() else ""
	if s.is_empty():
		s = trait_rider(mv, tk, st, a, state, int(state.get("mode", 0)))
		auto = str(s.get("why", ""))
	var send: Dictionary = state.get("send", {})
	if not s.is_empty() and not send.is_empty() and not send.get("miss", false):
		state["charge"] = {"s": s, "on": false, "auto": auto, "die": die, "from_id": str(tk.get("id", ""))}
		if str(state.charge.auto) != "":
			_charge_set(state, true)
			_once_put(mv, state)
	if a.has("hit") or a.has("dmg"):
		mv.trail_reset(tk)

# A trait's once a turn: used while its dice are in a hit, free again when the DM takes them off or calls a miss. And the
# bonus attack 2014's Pounce and Trampling Charge give at a Prone target, for the attacks' count (attack_count).
static func _once_put(mv, state: Dictionary) -> void:
	var c: Dictionary = state.get("charge", {})
	if str(c.get("s", {}).get("then", "")) != "" and str(mv.monster_turn.get("id", "")) == str(c.get("from_id", "-")):
		mv.monster_turn["bonus"] = 1 if state.charge.on and str(state.get("send", {}).get("dm_call", "")) != "miss" else 0
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net != null and net.in_fight() and (state.get("charge", {}) as Dictionary).get("s", {}).has("name"):
		state["once"] = net._turn_key() if state.charge.on and str(state.get("send", {}).get("dm_call", "")) != "miss" else ""

# The charge on or off: its dice rolled (twice as many on a critical hit), the damage to send changed
# by it, its condition sent with the hit.
static func _charge_set(state: Dictionary, on: bool) -> void:
	var c: Dictionary = state.get("charge", {})
	var send: Dictionary = state.get("send", {})
	if c.is_empty() or send.is_empty() or (c.on == true) == on:
		return
	var s: Dictionary = c.s
	if s.has("rec"):  # 2014's: its STR save goes with the hit, beside the attack's own (a wereboar's tusks: the curse)
		if on:
			c["key"] = "also" if send.has("goes") else "goes"
			send[c.key] = {"rec": (s.rec as Dictionary).duplicate(true), "dmg": 0, "type": "", "from_id": str(c.get("from_id", ""))}
		else:
			send.erase(str(c.get("key", "")))
	if str(s.get("dice", "")) == "":
		c["delta"] = 0
	elif on:
		var sp := split(str(s.get("dice", "")))
		var nd: int = sp[0] * (2 if send.get("crit", false) else 1)
		var n := 0
		if int(c.get("die", 0)) > 0 and sp[0] > 0:  # typed in I rolled's box: the DM's own dice
			n = int(c.die) + sp[2]
			c["text"] = "%dd%d (%d, your dice)%s = %d %s" % [nd, sp[1], int(c.die), (" %s %d" % ["+" if sp[2] > 0 else "−", absi(sp[2])]) if sp[2] != 0 else "", n, str(s.get("type", ""))]
		else:
			var r := Play.roll("%dd%d%s" % [nd, sp[1], ("%+d" % sp[2]) if sp[2] != 0 else ""] if sp[0] > 0 else str(sp[2]))
			n = int(r.total)
			c["text"] = "%s = %d %s" % [r.text, n, str(s.get("type", ""))]
		c["delta"] = n if str(s.do) == "extra" else n - int(state.get("first_dmg", 0))
		send.dmg = maxi(0, int(send.dmg) + int(c.delta))
		c["type_was"] = str(send.get("type", ""))
		c["by_was"] = (send.by as Dictionary).duplicate() if send.get("by") is Dictionary else {}
		if send.get("by") is Dictionary and (send.by as Dictionary).size():
			var bt: String = str(s.get("type", "")) if str(s.do) == "extra" else str((send.by as Dictionary).keys()[0])
			send.by[bt] = maxi(0, int(send.by.get(bt, 0)) + int(c.delta))
		if str(s.do) == "extra" and not (str(s.get("type", "")) in str(send.type).split(" and ")):
			send.type = str(send.type) + " and " + str(s.type)
		if send.get("rolls") is Array:
			send.rolls.append(CombatLog.roll(str(s.get("name", "charge")), c.text, "", false, true))
	else:
		send.dmg = maxi(0, int(send.dmg) - int(c.get("delta", 0)))
		send.type = str(c.get("type_was", send.get("type", "")))
		send["by"] = c.get("by_was", {})
		if send.get("rolls") is Array:
			send.rolls = (send.rolls as Array).filter(func(x): return not (x is Dictionary and str(x.get("t", "")).begins_with(str(s.get("name", "charge")) + " ")))
	if on and str(s.get("cond", "")) != "":  # (an elephant's Gore: that and no dice)
		send["cond"] = str(s.cond)
	elif str(s.get("cond", "")) != "":
		send.erase("cond")
	c.on = on

# Under the roll: the charge's dice and the condition, and its chip (× takes it off; + puts it on).
static func _charge_rows(mv, state: Dictionary) -> Control:
	var c: Dictionary = state.get("charge", {})
	var send: Dictionary = state.get("send", {})
	if c.is_empty() or send.is_empty() or str(send.get("dm_call", "")) == "miss":
		return null
	var t: Dictionary = mv.t
	var s: Dictionary = c.s
	var who := str(state.get("target", ""))
	var v := K.VB(4)
	if c.on:
		if str(s.get("dice", "")) != "":
			var said := "%s%s: %s" % [str(s.get("name", "Charge")), " (in place of the first damage)" if str(s.do) == "instead" else "", str(c.get("text", ""))]
			v.add_child(K.L(said, t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
			v.add_child(K.L("Total %d" % int(send.dmg), t.fb, 15, t.text))
		if s.has("rec"):
			v.add_child(K.L("Then a %s save, DC %d, or %s" % [str(s.rec.ab).to_upper(), int(s.rec.dc), MonsterSaves.short(s.rec)], t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		if str(s.get("then", "")) != "":
			v.add_child(K.L(("If %s is Prone: one %s attack at them, as a bonus action" if s.has("rec") else "One %s attack at %s now, with this one") % ([who if who != "" else "the target", str(s.then)] if s.has("rec") else [str(s.then), who if who != "" else "the target"]), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		if str(s.get("cond", "")) != "":
			v.add_child(K.L("%s is %s" % [who if who != "" else "The target", str(s.cond)], t.fb, 15, t.text))
	if state.has("sent"):
		return v if v.get_child_count() else null  # sent: what it was, nothing to change now
	var words := ""
	var col: Color = t.accent
	if s.has("name"):  # a trait's
		words = "%s: %s  ×" % [s.name, s.why] if c.on else "+ %s: %s %s" % [s.name, s.dice, s.type]
		col = t.success if c.on else t.accent
	elif c.on:
		words = ("It charged: %s  ×" % str(c.auto)) if str(c.auto) != "" else "Charged  ×"
		col = t.success
	else:
		words = "+ Charged: " + ", ".join([("%s %s" % [str(s.get("dice", "")), str(s.get("type", ""))]).strip_edges(), str(s.get("cond", "")), Charge.save_words(s)].filter(func(w): return w != ""))
	var chip: Control = mv._chip(K.L(words, t.fb, 12, col), func():
		_charge_set(state, not c.on)
		_once_put(mv, state)
		mv._show_token_bar())
	chip.name = "Charge"
	chip.tooltip_text = str(s.tip) if s.has("tip") else "Once a turn: %s" % s.why if s.has("name") else "Takes the charge off again" if c.on else "It moved %d+ ft straight at %s just before the hit" % [int(s.get("ft", 20)), who if who != "" else "the target"]
	v.add_child(K.HB(0, [chip, K.expand(K.gap(0))]))
	return v

# After its save on the card ("Save or check ›"), a legendary monster may succeed instead (the
# user's pick B, 2026-12-12): "Succeed instead · Legendary Resistance (3 left)", one of today's.
static func _lr_row(mv, tk: Dictionary, st: Dictionary, state: Dictionary) -> Control:
	if not (state.get("lr_ask") is Array) or not is_same(state.lr_ask, state.lines):
		return null
	var lr := Monsters.lr_left(st, int(tk.get("lr", 0)), tk.get("lair", false) == true)
	if lr.is_empty() or int(lr[0]) <= 0:
		return null
	var t: Dictionary = mv.t
	var c: Control = mv._chip(K.L("Succeed instead · Legendary Resistance (%d left)" % int(lr[0]), t.fb, 12, t.accent), func():
		tk["lr"] = int(tk.get("lr", 0)) + 1
		mv._changed()
		var nm := str(tk.get("name", "It"))
		var said := "succeeds instead · %d of %d left today" % [int(lr[0]) - 1, int(lr[1])]
		state.lines = state.lines + [["%s uses Legendary Resistance: %s" % [nm, said], 14, t.accent]]
		state.erase("lr_ask")
		var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
		if net != null:
			net.log_put({"k": "check", "who": nm, "what": "Legendary Resistance", "said": said, "art": str(tk.get("art", "")), "dm_only": true,
				"at": Time.get_unix_time_from_system()})
		mv._show_token_bar())
	c.name = "LegRes"
	return K.HB(0, [c, K.expand(K.gap(0))])

# "● Look ▾" by the name: colour and frame in a drop-down (the user's pick, 2026-12-09; "Token ▾" with
# Raise / Lower / Remove too till the UI audit #7, 2026-12-20: those are the hold menu's now). Its dot
# shows the token's colour. parts_fn() makes what goes in it.
static func look_button(mv, tk: Dictionary, parts_fn: Callable) -> Control:
	var t: Dictionary = mv.t
	var colr := Color(str(tk.get("color", "#888888"))) if str(tk.get("color", "")) != "" else Color(0.55, 0.55, 0.6)
	var dot := K.drawn(Vector2(12, 12), func(c: Control): c.draw_circle(c.size / 2, 5.5 * K.S, colr))
	var hold := [null]  # the button, for where the drop-down opens (made after its tap)
	var b: Control = mv._chip(K.HB(5, [K.center_v(dot), K.L("Look ▾", t.fb, 13, t.text)]), func():
		# Each row's name beside it, as Frame is (the user, 2026-12-09), the same width so they line up.
		var box := K.VB(10)
		var parts: Array = parts_fn.call()  # made fresh each time: the last drop-down freed its own
		if parts.size() and parts[0] != null and parts[0].get_child_count() > 0:
			var lab := K.L("Colour", t.fn, 12, t.text2)
			lab.custom_minimum_size.x = 48 * K.S
			box.add_child(K.HB(6, [K.center_v(lab), parts[0], K.expand(K.gap(0))]))
		for p in parts.slice(1):
			if p != null:
				box.add_child(K.HB(0, [p, K.expand(K.gap(0))]))
		# Where Raise, Lower and Remove went (the UI audit #7): a tablet shows no tooltip to say so.
		var hint := K.L("Raise, Lower, Remove: hold the token on the map (or right-click it).", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		hint.name = "LayerHint"
		hint.custom_minimum_size.x = 260 * K.S
		box.add_child(hint)
		# Beside the card, over the map (towards the middle), level with the button: the card stays
		# in view (2026-12-09, mockups/shots/app/dm-dock-mock-3.png).
		var r: Rect2 = hold[0].get_global_rect()
		var card: Rect2 = mv._card_node.get_global_rect() if is_instance_valid(mv._card_node) else r
		var at: Vector2 = (Vector2(card.end.x + 6 * K.S, r.position.y) - mv.global_position) / K.S
		if card.get_center().x - mv.global_position.x > mv.size.x / 2.0:
			at.x = (card.position.x - 6 * K.S - mv.global_position.x) / K.S - 324
		if mv.phone:
			at = (r.position + Vector2(0, r.size.y + 6 * K.S) - mv.global_position) / K.S
			at.x = minf(at.x, mv.size.x / K.S - 332)
		mv._pop(box, Vector2(maxf(8, at.x), at.y))
		mv._look_open = true)
	hold[0] = b
	b.name = "LookChip"
	b.tooltip_text = "Its colour and frame (Raise, Lower, Remove: hold it on the map)"
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

# Bring back a dead player (my pick D of mockups/shots/app/revive-options.jpg, with A: the casters'
# own Revivify): for what happens away from the app, a scroll, a temple, a caster who's away. Their
# device brings them back (core/table_net.gd send_revive); the history's Undo takes it back.
static func _bring_back(mv, net, dev: String) -> Control:
	var t: Dictionary = mv.t
	var flow := K.flow()
	flow.name = "BringBack"
	for o in [["1 HP", "Revivify"], ["1 HP, −4", "Raise Dead"], ["All HP, −4", "Resurrection"], ["All HP", "True Resurrection"]]:
		var b: Control = mv._chip(K.L(str(o[0]), t.fb, 13, t.text), func():
			if net != null:
				net.send_revive(dev, "The DM", str(o[1])))
		b.name = "Back_" + str(o[1]).replace(" ", "_")
		b.tooltip_text = "%s: back with %s" % [o[1], o[0]]
		flow.add_child(b)
	return K.VB(4, [K.L("Bring back:", t.fb, 12, t.text2), flow,
		K.L("Revivify · Raise Dead · Resurrection · True Resurrection. −4: on attack rolls, saves and checks, one less each long rest.", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])

# A player's card (the user's idea, 2026-12-09: the card follows the turn; mockups/shots/app/
# dm-turn-card.png): what the DM needs on their turn, from their sheet at the table. Their hit
# points are their own sheet's (damage comes by Send on a monster's card, healing by Heal).
static func player(mv, tk: Dictionary, field: LineEdit, look: Control, close: Control) -> Control:
	var t: Dictionary = mv.t
	var col := K.VB(8)
	col.add_child(head(mv, field, look, close))
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var dev := TableNet.device_id() if tk.get("me", false) else str(tk.get("owner", ""))
	var sh: Dictionary = net.sheet_for(dev) if net != null and net.role != "" and dev != "" else {}
	if sh.is_empty():
		col.add_child(K.L("Their sheet isn't at the table yet.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var fr0 := fight_rows(mv, tk)  # their conditions and place still (a row tap opens this card)
		if fr0 != null:
			col.add_child(fr0)
		return col
	var c: Dictionary = Rules.compute(sh)
	var cls := []
	for k in sh.get("classes", []):
		if k is Dictionary:
			cls.append("%s %d" % [str(k.get("name", "")), int(k.get("level", 0))])
	col.add_child(K.L("Player · " + " / ".join(cls), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var hp := int(c.hitPoints.current)
	var hp_max := int(c.hitPoints.max)
	var tmp := int(c.hitPoints.get("temp", 0))
	var top := K.HB(4, [K.L(str(hp), t.fh, 22, t.danger if hp == 0 else t.text), K.center_v(K.L("/ %d" % hp_max + ("  ·  temp %d" % tmp if tmp > 0 else ""), t.fb, 13, t.text2))])
	col.add_child(K.P({"fill": Color(t.bg.fill, 0.5), "radius": 10}, K.VB(2, [K.L("HIT POINTS", t.fb, 10, t.text2), top, hp_bar(t, float(hp) / maxf(1.0, hp_max))]), [10, 4, 10, 6]))
	# Down: their death saves, as they roll them on their own device.
	var e: Dictionary = {}
	if net.in_fight():
		for x in net.fight.get("list", []):
			if str(x.get("id", "")) == str(tk.get("id", "")):
				e = x
	if hp == 0:
		var ds: Dictionary = e.get("ds", {}) if e.get("ds") is Dictionary else {}
		# Out of a fight: from their sheet (down, stable or dead between fights too).
		var state := str(ds.get("state", "down")) if not ds.is_empty() else Play.death_state(sh)
		if ds.is_empty() and state == "down":
			var sv: Dictionary = Play.death_saves(sh)
			ds = {"success": int(sv.success), "fail": int(sv.fail)}
		var line := K.HB(8, [K.center_v(K.L("Stable" if state == "stable" else ("Dead" if state == "dead" else "Down: death saves on their device"), t.fb, 13, t.success if state == "stable" else t.danger))])
		if state == "down":
			line.add_child(K.center_v(load("res://ui/death_saves.gd").pips(t, int(ds.get("success", 0)), int(ds.get("fail", 0)), 13.0)))
		var box := K.VB(6, [line])
		if state == "dead":
			box.add_child(_bring_back(mv, net, dev))
		col.add_child(K.P({"fill": Color(t.danger, 0.1), "radius": 10, "border": Color(t.danger, 0.5), "bw": 1.0}, box, [10, 6, 10, 6]))
	var speed := 30
	for sp in c.get("speeds", []):
		if str(sp.get("type", "")) == "walk":
			speed = int(sp.value)
	var pp := 10
	for p in c.get("passives", []):
		if str(p.get("id", "")) == "perception":
			pp = int(p.total)
	var nums := [["AC", str(int(c.armorClass.total))], ["SPEED", str(speed)], ["PASSIVE", str(pp)], ["INIT", signed(int(c.initiative.total))]]
	for cast in c.get("casting", []):
		nums.append(["SPELL DC", str(int(cast.dc))])
		break
	col.add_child(boxes(t, nums))
	# Saves: for the monsters' spells and the traps.
	var saves := []
	for ab in ["str", "dex", "con", "int", "wis", "cha"]:
		var sv = c.saves.get(ab, {})
		saves.append([ab.to_upper(), signed(int(sv.get("total", 0))) if sv is Dictionary else "?"])
	col.add_child(K.L("SAVES", t.fb, 10, t.text2))
	col.add_child(boxes(t, saves))
	# In the fight: their conditions (× and + Add) and their place in the order (fight_rows, the UI
	# audit #4, 2026-12-20; before, the turn order's pop-up only).
	var fr := fight_rows(mv, tk)
	if fr != null:
		col.add_child(fr)
	# A player's Help on it (core/fight.gd help_add): the next attack on it has advantage.
	var helps := []
	for h in e.get("help", []) if e.get("help") is Array else []:
		helps.append("%s's Help: the next attack on it has advantage" % str(h.get("name", "?")))
	if helps.size():
		col.add_child(K.L("  ·  ".join(helps), t.fb, 13, _amber(t), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	# Who they're aiming at: that monster's AC and hit points, to call a hit; a tap opens its card.
	var aim := str(tk.get("target", ""))
	var toks: Array = mv._tokens()
	for i in toks.size():
		if aim != "" and str(toks[i].get("id", "")) == aim:
			var m: Dictionary = toks[i]
			var ms := Monsters.of(m)
			var txt := "Attacking: %s" % str(m.get("name", "?"))
			if not ms.is_empty():
				txt += " · AC %d · HP %d/%d" % [int(ms.get("ac", 0)) - _slow_ac(mv, m), int(m.get("hp", ms.get("hp", 0))), int(m.get("hp_max", ms.get("hp", 0)))]
			var at := i
			col.add_child(K.HB(0, [mv._chip(K.L(txt + " ›", t.fb, 13, t.accent), func():
				mv.open_card(at)), K.expand(K.gap(0))]))
	return col

# A monster down at 0 HP: nobody attacks it any more, and it attacks nobody
# (players at 0 HP keep theirs: they make death saves and may be healed).
static func set_hp(mv, tk: Dictionary, hp: int) -> void:
	var was := int(tk.get("hp", tk.get("hp_max", 1)))
	tk["hp"] = clampi(hp, 0, int(tk.get("hp_max", hp)))
	if int(tk.hp) < was and mv.is_inside_tree() and TableNet.running(mv.get_tree()) != null:
		TableNet.running(mv.get_tree()).wake(str(tk.get("id", "")), was - int(tk.hp))  # Sleep ends with damage
		TableNet.running(mv.get_tree()).conc_hurt(str(tk.get("id", "")), was - int(tk.hp))
	elif int(tk.hp) > was and mv.is_inside_tree() and TableNet.running(mv.get_tree()) != null:
		TableNet.running(mv.get_tree()).hurt_hand_back(str(tk.get("id", "")), int(tk.hp) - was)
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

# The roll's answer in a word, the result's first line (Gabe, game night 2026-12-18: "it should say
# if there was a miss, not just don't show damage"; the user's pick B, 2026-12-19,
# mockups/shots/app/tracker-attacks-options.jpg): [word, size, colour, {after}], drawn big by
# _result. [] while the target's AC isn't known (the DM's Hit or Miss under it says).
static func hit_word(t: Dictionary, d: int, tot: int, ac, crit: bool, miss: bool, who: String) -> Array:
	var vs := ""
	if ac != null:
		vs = ("%d vs %s's AC %d" % [tot, who, int(ac)]) if who != "" else ("%d vs AC %d" % [tot, int(ac)])
	if d == 1:
		return ["MISS", 22, t.danger, {"after": "natural 1"}]
	if crit:
		return ["CRITICAL HIT", 22, t.accent, {"after": "natural 20" if d == 20 else vs}]
	if ac == null:
		return []
	return ["MISS", 22, t.danger, {"after": vs}] if miss else ["HIT", 22, t.success, {"after": vs}]

# An attack roll on its own turn, counted against its Multiattack (Gabe, game night 2026-12-18: "a
# 'flag' that says 'more than normal attacks'"; allowed, the DM's call). Kept in the map's
# monster_turn, which starts again each turn; an opportunity attack or a legendary action isn't on
# its turn, so it isn't counted. word: hit_word's line ([] unknown). a.free (ui/dm_cast.gd cast): in the list, but none of the
# attacks its stat block gives it: a bonus action's (a Spiritual Weapon) or a spell's next ray. a.cast: the cast it came from.
static func count_attack(mv, tk: Dictionary, a: Dictionary, who: String, word: Array) -> void:
	if tk.is_empty() or not a.has("hit") or not mv.is_inside_tree() or not mv.is_turn_of(tk):
		return
	if not (mv.monster_turn.get("done") is Array):
		mv.monster_turn["done"] = []
	var line := {"a": str(a.get("name", "")), "to": who, "w": str(word[0]) if word.size() else "", "after": str(word[3].get("after", "")) if word.size() > 3 else ""}
	for k in ["free", "cast"]:
		if a.has(k):
			line[k] = str(a[k])
	if not a.has("free") and Monsters.swaps(Monsters.trades(Monsters.of(tk)), a):
		line["swap"] = str(a.get("name", ""))
	mv.monster_turn.done.append(line)

# "It can replace one attack with a use of (A) Repulsion Breath or (B) Spellcasting to cast Shatter" (2024's dragons and their
# like): that breath or spell is one of its attacks this turn. (One with a roll to hit is in the list already: count_attack.)
static func count_trade(mv, tk: Dictionary, st: Dictionary, a: Dictionary, said := "") -> void:
	var tr := Monsters.trades(st)
	if a.has("hit") or a.has("free") or not mv.is_inside_tree() or not mv.is_turn_of(tk) or not Monsters.swaps(tr, a):
		return
	if not (mv.monster_turn.get("done") is Array):
		mv.monster_turn["done"] = []
	mv.monster_turn.done.append({"a": said if said != "" else str(a.name).get_slice(" (", 0), "to": "", "w": "", "after": "", "did": "cast" if a.get("spell", false) else "used", "swap": str(a.name).get_slice(" (", 0), "n": int(tr.costs)}.merged({"cast": a.cast} if a.has("cast") else {}))

# One attack more than its Multiattack has, or a second swap where it may swap one (the user, 2026-12-30: "the dragon actions
# and shatter needs to be updated"): said, not rolled; the same tap again does it (the DM's call). Only for those that may
# swap one; the others keep the amber count alone (Gabe's flag, attack_counter).
static func over_stop(mv, tk: Dictionary, st: Dictionary, a: Dictionary) -> bool:
	var tr := Monsters.trades(st)
	if tr.is_empty() or a.has("free") or not mv.is_inside_tree() or not mv.is_turn_of(tk) or not (a.has("hit") or Monsters.swaps(tr, a)):
		return false
	var c := attack_count(mv, tk)
	var net = TableNet.running(mv.get_tree())
	if int(c[1]) <= 0 or net == null:
		return false
	var done: Array = (mv.monster_turn.done as Array).filter(func(d): return not d.has("gone")) if mv.monster_turn.get("done") is Array else []
	var its := done.filter(func(d): return d.has("swap")).map(func(d): return str(d.swap))
	var swap := Monsters.swaps(tr, a)
	var why := ""
	if int(c[0]) >= int(c[1]):
		why = "has made its %d attacks this turn%s" % [int(c[1]), (", %s among them" % its[0]) if its.size() else ""]
	elif swap and int(tr.most) > 0 and its.size() >= int(tr.most):
		why = "has used %s in place of an attack already: only one a turn" % its[0]
	elif swap and int(c[0]) + int(tr.costs) > int(c[1]):
		why = "has %d of its %d attacks left, and %s takes the place of %d" % [int(c[1]) - int(c[0]), int(c[1]), str(a.name).get_slice(" (", 0), int(tr.costs)]
	var i: int = mv._token_index(str(tk.get("id", "")))
	var state := _state(mv, mv._tokens()[i] if i >= 0 else tk)
	var now := "%s|%d|%s" % [str(mv.monster_turn.get("key", "")), done.size(), str(a.name) if swap else ""]
	if why == "" or str(state.get("over_ok", "")) == now:
		return false
	state["over_ok"] = now
	net.say("turn", "%s %s. Tap again to do it anyway." % [str(tk.get("name", "It")), why], 5.0)
	return true

# How many rolls its turn's list has (count_attack). Before a roll, state.done_was: the answer that follows is the list's
# last one only if the list grew (a save's, a heal's or an opportunity attack's isn't in it).
static func done_n(mv) -> int:
	return (mv.monster_turn.done as Array).size() if mv.monster_turn.get("done") is Array else 0

# Its attacks this turn: [made, allowed by its stat block (0: it doesn't say)].
static func attack_count(mv, tk: Dictionary) -> Array:
	var n := 0
	if mv.is_turn_of(tk) and mv.monster_turn.get("done") is Array:
		for d in mv.monster_turn.done:
			n += int(d.get("n", 1)) if not d.has("free") and not d.has("gone") else 0
	var of := Monsters.attacks_per_turn(Monsters.of(tk))
	return [n, of + (int(mv.monster_turn.get("bonus", 0)) if n > 0 and of > 0 else 0)]

# Before its attacks "Attack 1 of 2", then "Attack 2 of 2", "2 of 2 attacks made"; one more than its
# stat block gives it, the flag (amber): "3rd attack · Multiattack is 2". n: made so far; of: 0 when
# its Multiattack doesn't say a number.
static func attack_counter(t: Dictionary, n: int, of: int) -> Control:
	var over := of > 0 and n > of
	var said := ""
	if over:
		said = "%s attack · %s" % [_nth_word(n), ("Multiattack is %d" % of) if of > 1 else "its stat block has 1"]
	elif of > 0 and n == of:
		said = "%d of %d attacks made" % [n, of]
	elif of > 0:
		said = "Attack %d of %d" % [n + 1, of]
	else:
		said = "Attack %d" % (n + 1)
	var col: Color = Color("e0a03c") if over else t.text
	var hb := K.HB(5, [K.center_v(K.L(said, t.fb, 12, col))])
	if over:
		hb.add_child(K.center_v(K.glyph("flag", col, 14)))
		hb.move_child(hb.get_child(-1), 0)
	var p := K.P({"fill": Color(col, 0.14) if over else Color(t.text, 0.08), "radius": 12, "border": col if over else Color(0, 0, 0, 0), "bw": 1.0}, hb, [10, 3, 10, 3])
	p.name = "AttackCount"
	p.set_meta("said", said)
	p.mouse_filter = Control.MOUSE_FILTER_STOP  # for its tooltip
	p.tooltip_text = "More than its stat block gives it this turn: your call" if over else "Its attacks this turn, from its stat block"
	return p

static func _nth_word(n: int) -> String:
	return "%d%s" % [n, "st" if n % 10 == 1 and n % 100 != 11 else ("nd" if n % 10 == 2 and n % 100 != 12 else ("rd" if n % 10 == 3 and n % 100 != 13 else "th"))]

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
# A monster's (an NPC's) attack on every map (ui/fx/attack_fx.gd): its weapon at whoever it's
# attacking (its token's target), hitting or missing, as the roll against their AC says.
static func monster_fx(mv, tk: Dictionary, a: Dictionary, how: String, crit: bool, nat1 := false, at := "") -> void:
	var to := at if at != "" else str(tk.get("target", ""))  # at: who the roll was at (a Send's to_id)
	if tk.is_empty() or to == "" or not mv.is_inside_tree():
		return
	var net = TableNet.running(mv.get_tree())
	if net == null:
		return
	var dmg: Array = a.get("dmg", []) if a.get("dmg") is Array else []
	net.log_put({"k": "fx", "fx": "attack", "from_id": str(tk.get("id", "")), "to_id": to, "attack": str(a.get("name", "")).substr(0, 40),
		"type": str(dmg[0].get("type", "")).substr(0, 16) if dmg.size() and dmg[0] is Dictionary else "", "how": how, "crit": crit,
		"nat1": nat1, "at": Time.get_unix_time_from_system()})

# The attack's damage now: its own, with the in-app tags whose "if" holds (core/in_app.gd
# monster_steps): the goblin's +1d4 with Advantage, a swarm's half damage once it's Bloodied, the
# mimic's bite on a target it grapples. [{dice, type, why}]. A charge waits for the DM to say.
static func dmg_now(mv, tk: Dictionary, st: Dictionary, a: Dictionary, state: Dictionary, mode := 0) -> Array:
	var out: Array = (a.get("dmg", []) as Array).map(func(d): return {"dice": str(d.get("dice", "")), "type": str(d.get("type", "")), "why": ""}) if a.get("dmg") is Array else []
	for s in InApp.monster_steps(st, a):
		if not _rider_holds(mv, tk, st, s, state, mode):
			continue
		var d := {"dice": str(s.get("dice", "")), "type": str(s.get("type", "")), "why": _RIDER_WHY.get(str(s.get("if", "")), str(s.get("said", "")))}
		if str(s.do) == "instead" and out.size():
			out[0] = d
		elif str(s.do) == "extra":
			out.append(d)
	# 2014's bugbear: "9 (2d6 + 2) piercing damage in melee or 5 (1d6 + 2) piercing damage at range".
	var thrown := RegEx.create_from_string("in melee or \\d+ \\((\\d+d\\d+) \\+ (\\d+)\\) \\w+ damage at range").search(str(a.get("desc", "")))
	if thrown != null and out.size() and str(tk.get("target", "")) != "" and _thrown_now(mv, tk, a):
		out[0].dice = "%s+%s" % [thrown.get_string(1), thrown.get_string(2)]
	# 2014's Surprise Attack (bugbear, doppelganger): "hits it with an attack during the first round of
	# combat, the target takes an extra 7 (2d6) damage from the attack", of the attack's own kind.
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if a.has("hit") and out.size() and net != null and net.in_fight() and Fight.caught(net.fight, Fight.entry(net.fight, str(tk.get("target", "")))):
		for x in st.get("traits", []):
			var m := RegEx.create_from_string("extra \\d+ \\((\\d+d\\d+)\\) damage").search(str(x.get("desc", ""))) if x is Dictionary and str(x.get("name", "")) == "Surprise Attack" else null
			if m != null:
				out.append({"dice": m.get_string(1), "type": str(out[0].type), "why": "Surprise Attack"})
	return out

# What it can't put into a hit (core/lasting.gd): a die off each of its damage rolls (Weakened), half of a Strength
# weapon's (2014's Ray of Enfeeblement). Changes by, the damage of each type; its line, "" for nothing.
static func _less_dmg(mv, tk: Dictionary, st: Dictionary, a: Dictionary, by: Dictionary) -> String:
	var its := _fight_conds(TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null, str(tk.get("id", "")))
	var said := []
	for d in Lasting.dice(its):
		Play.take_dice()
		var n := int(Play.roll(d).total)
		Play.take_dice()
		said.append("− %d (%s), Weakened" % [n, d])
		for k in by:
			var off := mini(n, int(by[k]))
			by[k] = int(by[k]) - off
			n -= off
	if Lasting.FEEBLE in its and Lasting.by_str(st, a):
		said.append("half, Enfeebled")
		for k in by:
			by[k] = int(by[k]) / 2
	return ", ".join(said)

const _RIDER_WHY := {"advantage": "Advantage", "bloodied": "Bloodied", "target_bloodied": "target Bloodied", "target_grappled": "target grappled", "charge": "charged"}

static func _rider_holds(mv, tk: Dictionary, st: Dictionary, s: Dictionary, state: Dictionary, mode: int) -> bool:
	match str(s.get("if", "")):
		"advantage":
			return mode == 1
		"bloodied":
			return _bloodied(tk, st)
		"target_bloodied":
			var hp := _target_hp(mv, tk, state)
			return hp[1] > 0 and hp[0] * 2 <= hp[1]
		"target_grappled":
			var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
			# "if the target is Grappled by the mimic": its own hold; one whose holder nobody noted counts too.
			var e := Fight.entry(net.fight, str(tk.get("target", ""))) if net != null and net.in_fight() and str(tk.get("target", "")) != "" else {}
			return "Grappled" in _fight_conds(net, str(tk.get("target", ""))) and (_holds_it(net, tk, e) or load("res://core/reminders.gd").grip(net, e).is_empty())
	return false

# The target's hit points [now, max]: a monster token's own, a player's from their sheet; [0, 0] unknown.
static func _target_hp(mv, tk: Dictionary, state: Dictionary) -> Array:
	var to := str(tk.get("target", ""))
	if to != "" and mv.is_inside_tree():
		for x in mv._tokens():
			if str(x.get("id", "")) == to and str(x.get("owner", "")) == "" and not x.get("me", false) and int(x.get("hp_max", 0)) > 0:
				return [int(x.get("hp", x.hp_max)), int(x.hp_max)]
	var ti := target_info(mv, state)
	return [int(ti.get("hp", 0)), int(ti.get("hp_max", 0))]

# A roll to hit with nobody picked (the user, 2026-12-20: "it is easy for the DM to have the turn order
# card open, click a enemy combatant ... then roll to attack without choosing a player"; their own
# slip, five times that day): the reminder, and no roll. True when it stops one. A target kept from
# the round before counts, and so does its Nobody face tapped this turn (aim_at); nobody there to pick
# (no player in its fight), a save's area (no roll to hit) or no table: it rolls, as before.
const NO_TARGET_TURN := "Please choose a target from the tokens in the turn order list."
const NO_TARGET_CARD := "Please choose a target from the tokens under Attacking."

static func no_target(mv, tk: Dictionary, a: Dictionary) -> bool:
	if not a.has("hit") or not mv.is_inside_tree():
		return false
	var net = TableNet.running(mv.get_tree())
	var i: int = mv._token_index(str(tk.get("id", "")))
	var live: Dictionary = mv._tokens()[i] if i >= 0 else tk  # the token now (its aim may be newer than this row)
	var st := _state(mv, live)
	if net == null or str(st.target) != "" or st.get("nobody", false) or targets_for(mv, live).is_empty():
		return false
	net.say("turn", NO_TARGET_TURN if turn_shown(mv, live) else NO_TARGET_CARD, 5.0)
	return true

# Charmed by its target (both years): no attack on them, nothing harmful aimed there. Said, not rolled; the
# same tap again rolls it anyway (the DM's call). An area isn't aimed at anyone.
static func charm_stop(mv, tk: Dictionary, a: Dictionary) -> bool:
	if not mv.is_inside_tree() or not (a.has("hit") or str(a.get("desc", "")).contains("target")) or (a.get("spell", false) == true and not _rolls(a)):
		return false
	var net = TableNet.running(mv.get_tree())
	var i: int = mv._token_index(str(tk.get("id", "")))
	var c: Dictionary = Reminders.from_whom(net, Fight.entry(net.fight, str(tk.get("id", ""))), "Charmed") if net != null and i >= 0 else {}
	if c.is_empty() or str(mv._tokens()[i].get("target", "")) != str(c.id):
		return false
	var state := _state(mv, mv._tokens()[i])
	var now := "%s|%s" % [c.id, net.fight.get("round", 0)]
	if str(state.get("charm_ok", "")) == now:
		return false
	state["charm_ok"] = now
	net.say("turn", "%s is Charmed by %s: it can't attack them. Tap again to roll it anyway." % [str(tk.get("name", "It")), str(c.name)], 5.0)
	return true

static func _roll(st: Dictionary, a: Dictionary, mv, state: Dictionary, tk := {}) -> Array:
	var t: Dictionary = mv.t
	var out := []
	var who := str(state.target)
	state["done_was"] = done_n(mv)
	var all_near: bool = not a.has("hit") and str(MonsterSaves.where(a).get("kind", "")) == "near"  # everyone round it: aimed at nobody
	var plain: bool = not _rolls(a)  # (its words don't always aim at somebody: a Teleport, a Fly, an Invisibility on itself)
	out.append(["%s%s" % [str(a.name), (" → " + who) if who != "" and not all_near and not (plain and (a.get("spell", false) == true or not str(a.get("desc", "")).contains("target"))) else ""], 12, t.text2])
	if not a.has("hit"):
		state.erase("sly")
		shown(mv, tk, "act", a)
		if a.get("spell", false) != true:  # (a spell's: ui/dm_cast.gd cast)
			count_trade(mv, tk, st, a)
	if plain:
		if str(a.get("desc", "")).contains("takes the Dash and Disengage actions") and mv.is_turn_of(tk):  # 2024's clay golem, Hasten
			mv.monster_turn.merge({"dash": 1, "disengage": true}, true)
		out.append([" ".join(str(a.get("desc", "")).split("\n", false)).get_slice(" : ", 0), 13, t.text])
	var crit := false
	var ti := target_info(mv, state)
	var tot := 0
	var miss := false
	var rolls := []
	var cov := 0  # the target's cover, in the AC (core/cover.gd)
	var fx_now := Callable()
	var hand := DiceHand.new()  # its 3D dice, thrown at the end
	_park_unsent(mv, tk, state)
	state.erase("log_id")  # a new roll, a new attack: its own History line
	var mode := 0
	if a.has("hit"):
		var am := adv_for(mv, tk, st, a, state) if not tk.is_empty() else {"mode": 0}
		ti = _ac_for(ti, am)
		mode = int(am.mode)
		state["mode"] = mode
		_roll_used(mv, tk, am)
		var d1 := randi_range(1, 20)
		var d2 := randi_range(1, 20)
		var d := d1 if int(am.mode) == 0 else (maxi(d1, d2) if int(am.mode) == 1 else mini(d1, d2))
		var dice := "%d" % d if int(am.mode) == 0 else "%d, %s: %d and %d" % [d, ADV_WORD[int(am.mode)], d1, d2]
		crit = d == 20
		state["nat20"] = crit  # (it hits whatever is taken off it: core/reactions.gd cutting)
		hand.add_d20({"d": d, "dice": [d] if int(am.mode) == 0 else [d1, d2]})
		var bane := SaveEdge.less(am)
		if am.has("d4"):
			hand.add(4, int(am.d4))
		tot = d + int(a.hit) - bane
		miss = d == 1 or (not crit and ti.has("ac") and tot < int(ti.ac))
		if not miss and am.get("crit", false) and not crit:
			crit = true  # paralyzed or unconscious, within 5 ft.: a hit is a critical hit
			am["crit_said"] = true
		if crit and str(am.get("no_crit", "")) != "":
			crit = false  # Adamantine armour: a critical hit becomes a normal hit
			am.erase("crit_said")
			out.append(["%s: a normal hit, not a critical one" % am.no_crit, 12, t.text2])
		var hit_said := "d20 (%s) %s%s = %d" % [dice, signed(int(a.hit)).replace("+", "+ ").replace("−", "− "), SaveEdge.less_said(bane, int(am.get("tired", 0))), tot]
		var word := hit_word(t, d, tot, ti.get("ac"), crit, miss, who)
		if not word.is_empty():
			out.append(word)
			out.append(["Hit: %s" % hit_said, 13, t.text2])
		else:
			out.append(["Hit: %s%s" % [hit_said, versus(d, tot, ti.get("ac")) if not am.get("crit_said", false) else "  critical!"], 15, t.accent if crit else t.text])
		count_attack(mv, tk, a, who, word)
		cov = int(am.get("cover", 0))
		if cov > 0:
			out.append([cover_said(cov, (am.rules as Dictionary).get("cover", {}), am.get("cover_dm", false) == true), 12, t.text2])
		# The roll log (ui/combat_log.gd): a monster's dice are the DM's (its bonus is theirs to tell).
		rolls.append(CombatLog.roll("to hit", hit_said + (", natural 20" if d == 20 else (", natural 1" if d == 1 else "")), _ac_said(ti, cov), false, true))
		# Played now when the roll settles it; with no AC known for the target, a hit can't be told
		# from a miss: it plays at Send instead (the user, 2026-12-10: "make sure that the to hit
		# actually plays the right aimation").
		state["fx_later"] = not (ti.has("ac") or miss or crit)
		if not state.fx_later:
			fx_now = monster_fx.bind(mv, tk, a, "miss" if miss else "hit", crit, d == 1)  # as the dice land
		var why := adv_said(am)
		if why != "":
			out.append([why, 12, t.text2])
	var goes := save_with(mv, state, a) if a.has("hit") else _goes_of(a)  # the save this hit asks for, its own dice rolled with it
	var rec: Dictionary = MonsterSaves.read(a) if not a.has("hit") else {}  # a power's own save: what a failure does
	if not rec.is_empty():
		out.append_array(_power_lines(t, rec))
	elif a.has("dc") and not a.has("hit"):
		out.append([dc_line(a), 15, t.text])
	var grab := _grab_lines(mv, tk, state, goes, miss)
	if a.has("hit") and not miss and goes.is_empty() and grab.is_empty() and dc_line(a) != "":
		out.append([dc_line(a), 13, t.text])
	var total := 0
	var parts := []
	var by := {}  # the damage of each type, the attack's own first (hit_dmg)
	var dl := dmg_now(mv, tk, st, a, state, mode)
	for dmg in dl:
		var sp := split(str(dmg.dice))
		var expr := "%dd%d%s" % [sp[0] * (2 if crit else 1), sp[1], ("%+d" % sp[2]) if sp[2] != 0 else ""] if sp[0] > 0 else str(sp[2])
		Play.take_dice()
		var r := Play.roll(expr)
		hand.add_all(Play.take_dice())
		total += int(r.total)
		by[str(dmg.type)] = int(by.get(str(dmg.type), 0)) + int(r.total)
		if parts.is_empty():
			state["first_dmg"] = int(r.total)  # what an "instead" charge replaces (_charge_set)
		parts.append("%s = %d %s%s" % [r.text, int(r.total), dmg.type, (" (%s)" % dmg.why) if str(dmg.why) != "" else ""])
		rolls.append(CombatLog.roll("damage", parts[-1], "", false, true))
	var low := _less_dmg(mv, tk, st, a, by) if total > 0 else ""
	if low != "":
		total = Play.parts_sum(by.values().map(func(n): return {"n": n}))
		rolls.append(CombatLog.roll("damage", low, "", false, true))
	if parts.size():
		out.append(["Damage: " + "; ".join(parts), 15, t.text])
		if low != "":
			out.append([low, 13, t.text2])
		if parts.size() > 1 or low != "":
			out.append(["Total %d" % total, 15, t.text])
	if not miss:
		out.append_array(save_lines(t, goes, who, rolls))
	out.append_array(grab)
	if parts.size():
		if a.has("dc") and not a.has("hit"):  # an attack's DC is an escape or its rider's, not half its damage
			out.append(["Half on a save: %d" % int(hit_dmg({"dmg": total, "by": by}, true).dmg) if saves_half(a) else "Nothing on a save", 13, t.text2])
		if miss and a.get("splash", false):
			out.append(["A miss splashes for half of it: %d" % int(hit_dmg({"dmg": total, "by": by}, true).dmg), 13, t.text])
	# What Send takes to the player (a known miss sends nothing).
	state.erase("sent")
	state.erase("send")
	state.erase("asked")
	state.erase("goes_sent")
	state.erase("also_sent")
	if total > 0 or not goes.is_empty() or not rec.is_empty():  # (a hit of nothing still puts its Prone on: a weakened wolf's)
		var send := {"attack": str(a.name), "dmg": total, "type": types_said(by), "by": by, "dc": a.has("dc"), "crit": crit, "ac": int(ti.get("ac", 0)),
			"magic": magic_hits(st) or a.get("spell", false) == true, "kind": attack_kind(a), "spell_hit": spell_hit(a, by)}
		if a.has("dc"):
			send["dc_n"] = int(a.dc.n)
			send["dc_ab"] = str(a.dc.ab)
			send["half"] = saves_half(a)
			send["from_it"] = _from_it(a) and not _no_cover(a)
		_spell_put(send, a, goes, tk)
		_power_put(send, a, rec)
		if a.has("hit"):
			send["roll"] = tot
			send["nat20"] = state.nat20
			send["miss"] = miss
			if cov > 0:
				send["cover"] = cov
			if not goes.is_empty():
				send["goes"] = goes.merged({"from_id": str(tk.get("id", ""))})
		send["rolls"] = rolls
		_send_to_now(tk, state, send, mv)
		state["send"] = send
	# A miss the roll settles goes in History too (it sent nothing, so it was never there): the same
	# line a later roll on this card, or the DM's Hit and Send, turns into (miss_line).
	_dice(mv, state, hand)
	if fx_now.is_valid():
		hand.then(fx_now)
	if a.has("hit") and miss:
		miss_line(mv, tk, state, str(a.name), rolls)
	return out

# A spell's own ways: Magic Missile and Power Word Kill make no attack roll, so there's none to turn into a miss
# (core/reactions.gd for_hit); Acid Arrow's miss splashes; Heat Metal's damage asks for a save.
static func _spell_put(send: Dictionary, a: Dictionary, goes: Dictionary, tk: Dictionary) -> void:
	if not a.has("hit") and not a.has("dc"):
		send["no_attack"] = true
	if a.get("splash", false) == true:
		send["splash"] = true
	if not a.has("hit") and not goes.is_empty():
		send["goes"] = goes.merged({"from_id": str(tk.get("id", ""))})

static func _goes_of(a: Dictionary) -> Dictionary:
	return {"rec": (a.goes as Dictionary).duplicate(true), "dmg": 0, "type": ""} if a.get("goes") is Dictionary else {}

# A power's save on the DM's card: the DC, and what a failure does besides its damage.
static func _power_lines(t: Dictionary, rec: Dictionary) -> Array:
	var out := [["DC %d %s saving throw" % [int(rec.dc), str(rec.ab).to_upper() + (" or " + str(rec.alt).to_upper() if rec.has("alt") else "")], 15, t.text]]
	var does := str(MonsterSaves.fail_words(rec)[0])
	if does != "":
		out.append(["On a fail: %s%s." % [does, " with %d HP or fewer, else the damage" % int(rec.upto) if rec.has("upto") else ""], 13, t.text])
	return out

# …and in its Send: whom it asks (ui/dm_power.gd when there's no damage to send).
static func _power_put(send: Dictionary, a: Dictionary, rec: Dictionary) -> void:
	if rec.is_empty():
		return
	if a.get("spell", false) == true:
		send["cast"] = {"year": str(a.get("year", ""))}
	send.merge({"rec": rec, "where": MonsterSaves.where(a), "dc": true, "dc_n": int(rec.dc), "dc_ab": str(rec.ab).to_upper(), "from_it": _from_it(a) and not _no_cover(a)}, true)
	if int(send.dmg) <= 0:
		send["only_save"] = true
		send["half"] = false

# "AC 18 (half cover)", for History.
static func _ac_said(ti: Dictionary, cov: int) -> String:
	return ("AC %d%s" % [int(ti.ac), (" (%s)" % Cover.SHORT[cov]) if cov > 0 else ""]) if ti.has("ac") else ""

# Whether a save's effect comes from the creature itself (a breath, a stomp), so cover is from it; one
# from a point it picks (a mage's Fireball) has no place on the map: the DM's tap.
# ("Hit points" and a "pointing finger" are no such point: Duet's list, 2026-12-29, #6. A wall stands where it's put.)
static func _from_it(a: Dictionary) -> bool:
	return RegEx.create_from_string("(?i)(?<!hit )\\bpoints?\\b").search(str(a.get("desc", ""))) == null and not str(a.get("name", "")).begins_with("Wall of")

# A spell whose save has no help from cover (Sacred Flame, both years), in its own words.
static func _no_cover(a: Dictionary) -> bool:
	return a.get("spell", false) == true and Cover.spell_ignores(load("res://core/srd_spells.gd").find(str(a.get("name", "")), str(a.get("year", "")))) > 0

# A player's cover on the DEX save sent to them: {n, auto, dm}. The DM's tap is for the one it's
# aimed at (cover_chip); the others asked have the map's.
static func save_cover(mv, tk: Dictionary, state: Dictionary, send: Dictionary, to_id: String) -> Dictionary:
	if not str(send.get("dc_ab", "")).to_lower().begins_with("dex") or not mv.is_inside_tree():
		return {"n": 0, "auto": {}, "dm": false}
	var auto: Dictionary = TargetPick.cover_of(mv.get_tree(), str(tk.get("id", "")), to_id, null, true) if send.get("from_it", false) else {}
	var dm := _cover_dm(mv, tk, state) if to_id == str(tk.get("target", "")) else -1
	return {"n": dm if dm >= 0 else int(auto.get("n", 0)), "auto": auto, "dm": dm >= 0}

# A player's token on the table's map: its id, "" when it isn't there.
static func _token_of(mv, dev: String) -> String:
	for x in mv._tokens():
		if x is Dictionary and dev != "" and (str(x.get("owner", "")) == dev or (x.get("me", false) and dev == TableNet.device_id())):
			return str(x.get("id", ""))
	return ""

# A monster's miss in History: "Goblin 2 → Kheldar · missed", its dice the DM's. One line a card's
# attack (state.log_id): a new roll changes it, and a Send of a hit makes it that hit.
static func miss_line(mv, tk: Dictionary, state: Dictionary, attack: String, rolls: Array) -> void:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or not net.is_dm() or str(state.get("target", "")) == "":
		return
	if str(state.get("log_id", "")) == "":
		state["log_id"] = TableNet.new_id()
	net.log_put({"id": str(state.log_id), "k": "hit", "from": str(tk.get("name", "")), "from_id": str(tk.get("id", "")), "art": str(tk.get("art", "")),
		"to": str(state.target), "attack": attack, "miss": true, "undone": false, "rolls": rolls, "at": Time.get_unix_time_from_system()})

# Send: the damage goes onto the player's sheet (the user, 2026-12-07: the DM's word stands, only
# the DM can undo). On a save attack, Failed or Saved (half).
static func _send_row(mv, tk: Dictionary, state: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var send: Dictionary = state.get("send", {})
	if net == null or net.role == "" or send.is_empty():
		return null
	if send.get("only_save", false) == true:
		return Power.panel(mv, tk, state, net)
	if state.has("asked"):
		return _asked_rows(mv, tk, state, net)
	# Who it was rolled at: picking another target after the roll (a Multiattack on two players)
	# doesn't send this one to them (2026-12-19: "Send 5 to Holt" for a hit rolled at Mira).
	var to_name := str(send.get("to", state.target))
	var to_dev := str(send.get("to_dev", state.get("target_dev", "")))
	var to_id := str(send.get("to_id", tk.get("target", "")))
	if state.has("sent"):  # kept after the target clears (a monster down), so Undo stays
		if int(send.dmg) <= 0 and str(state.get("goes_sent", {}).get("id", "")) == str(state.sent):  # nothing but its save was sent
			return _goes_row(mv, state, net, to_name)
		var was_sent := K.HB(6)
		var e: Dictionary = net.log_entry(str(state.sent))
		var undone: bool = e.get("undone", false)
		var said := "Undone" if undone else ("%s took %d%s" % [to_name, int(e.get("taken", send.dmg)), (" (%s)" % e.note) if str(e.get("note", "")) != "" else ""] if e.has("taken") else "Sent %d to %s" % [int(send.dmg), to_name])
		was_sent.add_child(K.center_v(K.L(said, t.fb, 13, t.text2 if undone else t.success, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))
		if not undone:
			was_sent.add_child(K.center_v(mv._chip(K.L("Undo", t.fb, 13, t.text), func():
				net.fix_hit(str(state.sent), -1, "Undo")
				if state.has("goes_sent"):  # its save too: rolled already, or not to roll any more
					net.fix_hit(str(state.goes_sent.id), -1, "Undo")
				if str(state.get("also_sent", "")) != "":
					net.fix_hit(str(state.also_sent), -1, "Undo")
				mv._show_token_bar())))
			var gr := _goes_row(mv, state, net, to_name)
			if gr != null:
				return K.VB(6, [was_sent, gr])
		return was_sent
	if to_dev == "":
		return _grab_row(mv, tk, send, net, to_name, to_id)
	# Hit or miss: the roll against the AC decides, ticked; the DM may overrule it either way (the
	# user, 2026-12-07: "it may be plot"; mockups/shots/app/hit-or-miss-options.png, A).
	var col := K.VB(6)
	if send.has("roll"):
		var rolled_miss: bool = send.get("miss", false)
		var miss: bool = str(send.get("dm_call", "miss" if rolled_miss else "hit")) == "miss"
		col.add_child(switch(t, [["Miss", t.danger, "missed"], ["Hit", t.success, "concentration"]], 0 if miss else 1, func(i: int):
			send["dm_call"] = "miss" if i == 0 else "hit"
			_once_put(mv, state)
			if i == 0:
				miss_line(mv, tk, state, str(send.attack), send.get("rolls", []))
			state.erase("fx_later")
			state.erase("shown_lines")  # its Send comes or goes under it: the card scrolls to it, as to a new roll
			_line_called(mv, tk, send)
			# The DM's call, on every map: the attack again, the way they called it.
			monster_fx(mv, tk, {"name": str(send.attack), "dmg": [{"type": str(send.type).split(" and ")[0]}]}, str(send.dm_call), false, false, to_id)
			mv._show_token_bar()))
		if miss != rolled_miss:
			col.add_child(K.L("Your call: the roll says it %s." % ("missed" if rolled_miss else "hit"), t.fb, 12, t.accent))
		if miss:
			var drops := int(hit_dmg(send, true).dmg) if send.get("splash", false) == true else 0
			if drops > 0:  # Acid Arrow, both years: "On a miss, the arrow splashes the target with acid for half"
				var sp: Control = mv._chip(K.L("Send %d to %s, the splash ›" % [drops, to_name], t.fb, 13, t.bg.fill2), func():
					state["sent"] = net.send_hit(to_dev, _splash_hit(mv, tk, state, send, to_name, to_id))
					state.erase("log_id")
					mv._show_token_bar(), true)
				sp.name = "Splash"
				col.add_child(K.HB(0, [sp, K.expand(K.gap(0))]))
			return col
	var row := K.HB(6)
	col.add_child(row)
	var go := func(d: Dictionary):
		var few: bool = MonsterSaves.few(send.get("rec", {}), net.sheet_for(to_dev))  # 2024's Nightmare: asleep, not hurt
		if few:
			d = d.merged({"dmg": 0, "parts": []}, true)
		var h := {"from": str(tk.get("name", "")), "from_id": str(tk.get("id", "")), "art": str(tk.get("art", "")), "to": to_name,
			"attack": str(send.attack), "dmg": int(d.dmg), "type": str(d.type), "parts": d.parts, "roll": int(send.get("roll", 0)), "ac": int(send.get("ac", 0)), "crit": send.get("crit", false),
			"rolls": send.get("rolls", []), "id": str(state.get("log_id", "")), "magic": send.get("magic", false),  # a miss line becomes this hit
			"kind": str(send.get("kind", "")), "spell_hit": send.get("spell_hit", false) == true, "sees": sees_true(mv, tk), "cover": int(send.get("cover", 0)), "nat20": send.get("nat20", false) == true}.merged(seen_from(mv, tk, to_id)).merged({"no_attack": true} if send.get("no_attack", false) else {})  # for its reactions (core/reactions.gd for_hit)
		if send.get("dc", false) and not send.has("roll"):
			h["is_save"] = true  # the DM's own Failed or Saved: no Shield offered (core/reactions.gd for_hit)
			if int(send.get("rec", {}).get("least", 0)) > 0:  # 2014's Harm: "can't reduce the target's hit points below 1"
				h["rider"] = {"least": int(send.rec.least)}
		_lowers(h, send, d.get("fail", false) == true)
		var asks := _asks(mv, send, to_dev) or _asks(mv, _also(send), to_dev)
		if int(d.dmg) > 0 or not asks:  # (a weakened wolf's bite of 0 knocks down all the same: a line, and its Undo)
			h["then_save"] = asks
			state["sent"] = net.send_hit(to_dev, h)
		if send.has("goes"):
			var gid := _send_goes(mv, tk, send, to_dev, to_id, str(state.get("sent", "")), true)
			if gid != "":
				state["goes_sent"] = {"id": gid, "dev": to_dev, "to": to_name}
				if not state.has("sent"):
					state["sent"] = gid
			if send.has("also"):
				state["also_sent"] = _send_goes(mv, tk, _also(send), to_dev, to_id, str(state.get("sent", "")), false)
		elif d.get("fail", false) == true and send.get("rec") is Dictionary and (few or not send.rec.has("upto")) and _spared_by(net, send.rec, to_dev) == "":
			_put_on(net, tk, MonsterSaves.fit(send.rec, net.sheet_for(to_dev)), to_id, str(state.sent))  # the DM's own "Failed": Wing Attack's Prone too
		if send.has("roll"):
			CP.struck(net._turn_key(), str(tk.get("id", "")), to_dev)
		state.erase("log_id")
		# A charge's Prone (the 2024 boar's Gore): on the target with the hit, in the fight.
		if str(send.get("cond", "")) != "":
			_put_on(net, tk, {"conds": [str(send.cond)]}, to_id, str(state.sent))
		if state.get("fx_later", false):  # no AC known at the roll: the hit plays now
			state.erase("fx_later")
			monster_fx(mv, tk, {"name": str(send.attack), "dmg": [{"type": str(send.type).split(" and ")[0]}]}, "hit", send.get("crit", false) == true, false, to_id)
		mv._show_token_bar()
	if send.get("dc", false) and not send.has("roll"):
		# The save call (the user, 2026-12-09): the player's phone rolls their save; or the DM's
		# own call, Failed or Saved, as before.
		if send.has("dc_n"):
			var ask: Control = mv._chip(K.L("Ask %s to roll ›" % to_name, t.fb, 13, t.bg.fill2), func():
				_ask(mv, tk, state, to_dev), true)
			ask.name = "AskToRoll"
			ask.tooltip_text = "Their phone asks them to roll the %s save; the damage follows" % str(send.dc_ab)
			var ask_row := K.HB(0, [ask, K.expand(K.gap(0))])
			col.add_child(ask_row)
			col.move_child(ask_row, row.get_index())  # the main way first, "or" the DM's own call under it
			if str(send.dc_ab).to_lower().begins_with("dex"):
				# Half or three-quarters cover on their DEX save, before they're asked (core/cover.gd).
				var sc := save_cover(mv, tk, state, send, to_id)
				var said := cover_said(int(sc.n), sc.auto, sc.dm, "on the save")
				var cv := K.VB(2, [K.HB(0, [cover_chip(t, int(sc.n), func(n: int):
					state["cov_dm"] = n
					state["cov_on"] = _cover_key(mv, tk)
					mv._show_token_bar()), K.expand(K.gap(0))])])
				if said != "":
					cv.add_child(K.L(said, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
				cv.name = "SaveCover"
				col.add_child(cv)
				col.move_child(cv, ask_row.get_index())
			row.add_child(K.center_v(K.L("or", t.fb, 12, t.text2)))
		row.add_child(mv._chip(K.L("Failed: send %d ›" % int(send.dmg), t.fb, 13, t.bg.fill2 if not send.has("dc_n") else t.text), go.bind(hit_dmg(send).merged({"fail": true})), not send.has("dc_n")))
		if send.get("half", true):
			row.add_child(mv._chip(K.L("Saved: send %d ›" % int(hit_dmg(send, true).dmg), t.fb, 13, t.accent), go.bind(hit_dmg(send, true))))
		else:
			row.add_child(mv._chip(K.L("Saved: nothing", t.fb, 13, t.accent), func():
				state.erase("send")
				state.lines.append(["%s saved: no damage." % to_name, 13, t.text2])
				net.log_put({"k": "fight", "text": "%s saves against %s's %s: no damage" % [to_name, str(tk.get("name", "it")), str(send.attack)], "at": Time.get_unix_time_from_system()})
				mv._show_token_bar()))
	else:
		var then_save: bool = _asks(mv, send, to_dev) or _asks(mv, _also(send), to_dev)
		var grabs: bool = int(send.dmg) <= 0 and send.get("goes", {}).get("put", {}).get("grab", false) == true  # a roper's tendril: no damage
		row.add_child(mv._chip(K.L(("Send %d to %s%s ›" % [int(send.dmg), to_name, " and ask" if then_save else ""]) if int(send.dmg) > 0 or not (then_save or grabs) else ("Grapple %s ›" if grabs else "Ask %s to save ›") % to_name, t.fb, 13, t.bg.fill2), go.bind(hit_dmg(send)), true))
	return col

# Acid Arrow's miss as it goes to the player: half the damage, and no attack that hit (no Shield, no Uncanny Dodge).
static func _splash_hit(mv, tk: Dictionary, state: Dictionary, send: Dictionary, to_name: String, to_id: String) -> Dictionary:
	return {"from": str(tk.get("name", "")), "from_id": str(tk.get("id", "")), "art": str(tk.get("art", "")), "to": to_name, "attack": "%s (a miss, its splash)" % str(send.attack),
		"dmg": int(hit_dmg(send, true).dmg), "type": str(send.type), "parts": [], "rolls": send.get("rolls", []), "id": str(state.get("log_id", "")),
		"magic": true, "spell_hit": true, "no_attack": true, "sees": sees_true(mv, tk)}.merged(seen_from(mv, tk, to_id))

# A hit that grapples an NPC or a creature, which has no Send (its damage is the DM's to take off): one tap puts it on, one
# takes it back.
static func _grab_row(mv, tk: Dictionary, send: Dictionary, net, to_name: String, to_id: String) -> Control:
	var p: Dictionary = send.get("goes", {}).get("put", {})
	if p.get("grab", false) != true or send.get("miss", false) == true or not net.in_fight() or Fight.entry(net.fight, to_id).is_empty():
		return null
	var t: Dictionary = mv.t
	if not send.has("grabbed"):
		return K.HB(0, [mv._chip(K.L("Grapple %s ›" % to_name, t.fb, 13, t.bg.fill2), func():
			send["grabbed"] = TableNet.new_id()
			_put_on(net, tk, p, to_id, str(send.grabbed))
			mv._show_token_bar(), true), K.expand(K.gap(0))])
	return K.HB(6, [K.center_v(K.L("%s is %s" % [to_name, " and ".join(p.conds)], t.fb, 13, t.success, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.center_v(mv._chip(K.L("Undo", t.fb, 13, t.text), func():
		net._hit_conds_off(str(send.grabbed))
		send.erase("grabbed")
		mv._show_token_bar()))])

# …and the hit point maximum it lowers by it, with no save of the player's own to say so: a vampire's bite, or the DM's
# own Failed (a succubus's kiss: Saved too). core/table_net.gd _lowered does it.
static func _lowers(h: Dictionary, send: Dictionary, failed: bool) -> void:
	var goes: Dictionary = send.get("goes", {})
	if goes.get("put", {}).has("zero"):
		h["zero"] = goes.put.zero  # (a bite with a save: with the save, its damage does it)
	var low: Dictionary = goes.get("put", {}).get("drain", {})
	if low.is_empty() and not goes.has("rec") and not send.has("roll"):
		low = send.get("rec", {}).get("drain", {})
		if not failed and low.get("both", false) != true:
			return
	if low.size():
		h["drain"] = low

# What a hit sends of its damage: {dmg, type, parts}. A second type goes as a part of its own, so a resistance,
# immunity or vulnerability to either counts for that one only (SRD 5.1 and 5.2: "damage of that type is halved";
# the SRD read, 2026-12-25: a raging barbarian took a "piercing and fire" bite in full). half: the DM's Saved, each
# type halved and rounded down on its own, as a player's own save has it (core/table_net.gd take_hit).
# (2024's half-dragon: 2d6 of a type the DM chose, which the app doesn't know: "slashing".)
static func types_said(by: Dictionary) -> String:
	return " and ".join(by.keys().filter(func(k): return str(k) != ""))

static func hit_dmg(send: Dictionary, half := false) -> Dictionary:
	var by: Dictionary = send.by if send.get("by") is Dictionary else {}
	var cut := 2 if half else 1
	if by.size() < 2:
		return {"dmg": int(send.get("dmg", 0)) / cut, "type": str(send.get("type", "")), "parts": []}
	var out := {"dmg": 0, "type": str(send.get("type", "")), "parts": []}
	for ty in by:
		var n := int(by[ty]) / cut
		out.dmg += n
		if ty != by.keys()[0] and n > 0:
			out.parts.append({"n": n, "type": str(ty)})
	return out

# The Send's player: who the roll was at (their name, device and token), kept with it.
static func _send_to_now(tk: Dictionary, state: Dictionary, send: Dictionary, mv = null) -> void:
	send["to"] = str(state.get("target", ""))
	send["to_dev"] = str(state.get("target_dev", ""))
	send["to_id"] = str(tk.get("target", ""))
	if send.get("where", {}).get("held", false) == true and mv != null and mv.is_inside_tree():
		# A 2024 kraken's Swallow, a glabrezu's Pummel: at the one in its grip, whoever it's aimed at (the review, 2026-12-27).
		var prey: String = Power.prey_of(TableNet.running(mv.get_tree()), tk)
		for x in mv._tokens():
			if prey != "" and prey != str(send.to_id) and x is Dictionary and str(x.get("id", "")) == prey:
				send["to"] = str(x.get("name", ""))
				send["to_dev"] = TableNet.device_id() if x.get("me", false) else str(x.get("owner", ""))
				send["to_id"] = prey
	# Its line in the turn's attacks (count_attack), where it waits if another roll comes first.
	if mv != null and mv.is_inside_tree() and mv.is_turn_of(tk) and mv.monster_turn.get("done") is Array and send.has("roll"):
		send["done_at"] = (mv.monster_turn.done as Array).size() - 1

# The DM's own Miss or Hit, on the roll's line in the turn's attacks too: it went on saying "MISS, 13 vs AC 17" of a hit they
# had called and sent (walkthrough, 2027-01-02).
static func _line_called(mv, tk: Dictionary, send: Dictionary) -> void:
	var done: Array = mv.monster_turn.done if mv.is_turn_of(tk) and mv.monster_turn.get("done") is Array else []
	var at := int(send.get("done_at", -1))
	if at < 0 or at >= done.size():
		return
	var d: Dictionary = done[at]
	if not d.has("rolled"):
		d["rolled"] = [str(d.w), str(d.after)]
	var miss: bool = str(send.dm_call) == "miss"
	var as_rolled: bool = str(d.rolled[0]) != "" and miss == (send.get("miss", false) == true)  # ("": its AC isn't known)
	d.w = d.rolled[0] if as_rolled else ("MISS" if miss else "HIT")
	d.after = d.rolled[1] if as_rolled else "your call"

# A new roll while the last one's hit hasn't been sent (Send's on the answer, which the new roll
# replaces): the hit waits on its line in the turn order, with its own Send (2026-12-19: a
# Multiattack rolled twice lost the first hit).
static func _park_unsent(mv, tk: Dictionary, state: Dictionary) -> void:
	var send: Dictionary = state.get("send", {})
	if not mv.is_turn_of(tk):  # (a legendary action in another's turn: that list isn't its own)
		return
	if send.is_empty() or state.has("sent") or state.has("asked") or not send.has("done_at") or (int(send.get("dmg", 0)) <= 0 and not send.has("goes") and str(send.get("cond", "")) == "") or str(send.get("to_dev", "")) == "":
		return
	if str(send.get("dm_call", "miss" if send.get("miss", false) else "hit")) == "miss":
		return
	if not (mv.monster_turn.get("done") is Array) or int(send.done_at) < 0 or int(send.done_at) >= (mv.monster_turn.done as Array).size():
		return
	mv.monster_turn.done[int(send.done_at)]["send"] = send
	send["log_id"] = str(state.get("log_id", ""))

# Another answer takes the last roll's place, and it isn't an attack's (its own save, an escape, a walk that stopped, a spell
# that heals; _roll does its own): a hit not sent yet waits in the turn's list, which has its line again (done_n).
static func _anew(mv, tk: Dictionary, state: Dictionary) -> void:
	_park_unsent(mv, tk, state)
	state["done_was"] = done_n(mv)
	state.erase("send")

# Its Send, from its line in the turn order (_park_unsent).
static func send_parked(mv, tk: Dictionary, d: Dictionary) -> void:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var send: Dictionary = d.get("send", {})
	if net == null or send.is_empty() or d.has("sent"):
		return
	var h := {"from": str(tk.get("name", "")), "from_id": str(tk.get("id", "")), "art": str(tk.get("art", "")), "to": str(send.to),
		"attack": str(send.attack), "dmg": int(send.dmg), "type": str(send.type), "parts": hit_dmg(send).parts, "roll": int(send.get("roll", 0)), "ac": int(send.get("ac", 0)), "crit": send.get("crit", false),
		"rolls": send.get("rolls", []), "id": str(send.get("log_id", "")), "magic": send.get("magic", false),
		"kind": str(send.get("kind", "")), "spell_hit": send.get("spell_hit", false) == true, "cover": int(send.get("cover", 0)), "nat20": send.get("nat20", false) == true}.merged(seen_from(mv, tk, str(send.get("to_id", "")))).merged({"no_attack": true} if send.get("no_attack", false) else {})
	var asks := _asks(mv, send, str(send.to_dev)) or _asks(mv, _also(send), str(send.to_dev))
	h["then_save"] = asks
	_lowers(h, send, false)
	if int(send.dmg) > 0 or not asks:
		d["sent"] = net.send_hit(str(send.to_dev), h)
	if send.has("goes"):
		var gid := _send_goes(mv, tk, send, str(send.to_dev), str(send.get("to_id", "")), str(d.get("sent", "")), false)
		if not d.has("sent"):
			d["sent"] = gid  # 0 damage, and a save all the same
		if send.has("also"):
			_send_goes(mv, tk, _also(send), str(send.to_dev), str(send.get("to_id", "")), str(d.get("sent", "")), false)
	if send.has("roll"):
		CP.struck(net._turn_key(), str(tk.get("id", "")), str(send.to_dev))
	if str(send.get("cond", "")) != "" and net.in_fight() and str(send.get("to_id", "")) != "":
		net.fight_op({"op": "cond", "id": str(send.to_id), "n": str(send.cond), "on": true, "uid": str(d.sent)})
	mv._show_token_bar()

# ---------- a hit that asks for a save too (core/monster_saves.gd) ----------
# The user's pick, 2026-12-25 (A of mockups/shots/app/srd-7-14-options-monster-saves.jpg, "The bite asks by itself"):
# Send takes the damage and the save to the player's phone, one card there; here the save's own row says how it went,
# with Roll it here and Skip the save meanwhile.

# What goes with this hit: {rec: the save (MonsterSaves.read), dmg, type, text: its dice} or {put: what it puts on
# with no save}, {} for neither. The save's own dice are rolled now, once (a critical hit doubles the attack's only).
static func save_with(_mv, _state: Dictionary, a: Dictionary) -> Dictionary:
	if a.get("puts") is Dictionary:  # a spell's (core/monster_cast.gd LEAVES)
		return {"put": (a.puts as Dictionary).duplicate(true)}
	if a.get("goes") is Dictionary:
		return _goes_of(a)
	var rec := MonsterSaves.read(a)
	if rec.is_empty():
		var p := MonsterSaves.put(a)
		if p.get("adv", false) == true and int(_state.get("mode", 0)) <= 0:
			p = {}
		var later := TurnHarm.lasting(a)
		if str(later.get("tie", "")) in ["Burning", "Attached"]:
			p["harm"] = later  # a fire elemental's touch, a stirge
		if MonsterSaves.zero(a).size():
			p["zero"] = MonsterSaves.zero(a)  # 2024's phase spider
		return {} if p.is_empty() else {"put": p}
	var out := {"rec": rec, "dmg": 0, "type": str(rec.get("type", ""))}
	if str(rec.get("dice", "")) != "":
		Play.take_dice()
		var r := Play.roll(str(rec.dice))
		Play.take_dice()
		out.dmg = int(r.total)
		out["text"] = str(r.text)
	for x in [rec, rec.get("five", {})]:
		if str(x.get("mins", "")) != "":  # a homunculus's 1d10 minutes
			x["secs"] = int(Play.roll(str(x.mins)).total) * 60
			Play.take_dice()
	return out

# Its lines on the DM's card: "Then a STR save, DC 11, or Prone", and what its dice rolled.
static func save_lines(t: Dictionary, goes: Dictionary, _who: String, rolls: Array, whose := "") -> Array:
	if goes.has("put") and goes.put.has("drain"):
		return [["Their " + MonsterSaves.drain_words(goes.put.drain).replace("down by", "goes down by"), 13, t.text]]
	if goes.has("put") and goes.put.get("harm", {}).get("once", false) == true:
		return [["Then %s as their next turn ends" % TurnHarm.dice_words(goes.put.harm), 13, t.text]]
	if goes.has("put") and str(goes.put.get("mark", "")) != "":
		return [["Till its next turn ends, %s" % str(goes.put.say), 13, t.text]]
	if goes.get("put", {}).has("zero"):
		return [[_zero_said(goes.put), 13, t.text]]
	if goes.has("put"):
		var on: Array = (goes.put.get("conds", []) as Array) + ([goes.put.harm.tie] if goes.put.has("harm") else [])
		return [["Puts on: %s%s" % [" and ".join(on), _put_time(goes.put) + (", escape DC %d" % int(goes.put.esc) if int(goes.put.get("esc", 0)) > 0 else "")], 13, t.text]]
	if not goes.has("rec"):
		return []
	var r: Dictionary = goes.rec
	var out := [["Then a %s save, DC %d, or %s" % [str(r.ab).to_upper(), int(r.dc), MonsterSaves.short(r)], 14, t.text]]
	if r.has("zero"):
		out.append([_zero_said(r), 13, t.text])
	if int(goes.get("dmg", 0)) > 0:
		var said := "%s = %d %s" % [str(goes.text), int(goes.dmg), str(goes.type)]
		out.append(["The save's damage: %s%s" % [said, " (%s)" % whose if whose != "" else ""], 13, t.text2])
		rolls.append(CombatLog.roll("on a failed save", said, "", false, true))
	return out

static func _zero_said(r: Dictionary) -> String:
	return MonsterSaves.ZERO_SAID % load("res://core/clock.gd").long(int(r.zero.secs))

# A hit that grapples (core/monster_saves.gd grab), at the one it was rolled at: what the DM should know, and out of goes
# what doesn't come of it: too big for it, immune, or its words say no while it holds another ("if the devil isn't
# already grappling a creature"). Any other attack that can't be used on somebody else meanwhile: said, never stopped.
static func _grab_lines(mv, tk: Dictionary, state: Dictionary, goes: Dictionary, miss: bool) -> Array:
	var p: Dictionary = goes.get("put", {})
	if p.get("grab", false) != true or tk.is_empty():
		return []
	var t: Dictionary = mv.t
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if int(p.esc) <= 0:
		p["esc"] = load("res://core/grapple.gd").escape_dc(Monsters.of(tk), str(tk.get("ed", Monsters.table_year())))
	var at := str(tk.get("target", ""))
	var who := str(state.get("target", "")) if str(state.get("target", "")) != "" else "it"
	var held: Array = Reminders.holds(net, Fight.entry(net.fight, str(tk.get("id", "")))) if net != null and net.in_fight() else []
	var full: bool = int(p.most) > 0 and held.size() >= int(p.most) and not held.any(func(h): return str(h.id) == at)
	var no := "it's holding %s already" % Reminders.names(held) if full and p.get("only", false) == true else ""
	var out := []
	if full and no == "":
		out.append(["It's holding %s already: it can't use this on another till it lets go." % Reminders.names(held), 13, t.accent])
	var i: int = mv._token_index(at) if at != "" else -1
	if miss or i < 0:
		return out
	var x: Dictionary = mv._tokens()[i]
	var sh: Dictionary = net.sheet_for(str(state.get("target_dev", ""))) if net != null and str(state.get("target_dev", "")) != "" else {}
	var G = load("res://core/grapple.gd")
	var known: bool = str(x.get("size", "")) != "" or not Monsters.of(x).is_empty()  # (an NPC with no stat block)
	var size: int = G.size_now(sh) if not sh.is_empty() else (G.size_rank(Monsters.token_size(x)) if known else -1)
	if p.has("size") and size > SIZES.find(str(p.size)):
		no = "%s is %s" % [who, SIZES[size]]
	elif p.has("size") and size < 0:
		out.append(["Only on one that's %s or smaller: the app doesn't know %s's size." % [str(p.size), who], 13, t.accent])
	if sh.is_empty() and str(x.get("owner", "")) == "":
		var safe: Array = load("res://ui/hit_card.gd")._immune_to(Monsters.of(x))
		if "Grappled" in safe:
			no = "%s is immune to it" % who
		p["conds"] = p.conds.filter(func(c): return not c in safe)
	elif Play.immune_to(sh, "Grappled") != "":
		no = "%s is immune to it (%s)" % [who, Play.immune_to(sh, "Grappled")]
	if no != "":
		goes.clear()
		out.append(["Doesn't grapple: %s." % no, 13, t.text])
	return out

static func _put_time(p: Dictionary) -> String:
	if str(p.get("till", "")) == "its":
		return " until the target's next turn starts"
	if p.has("free"):
		return ". To get free: an action, a DC %d STR check" % int(p.free)
	if int(p.get("secs", 0)) > 0:
		return " for %s" % load("res://core/clock.gd").long(int(p.secs))
	if str(p.get("till", "")) != "":
		return " until the %s of its next turn" % str(p.till)
	return " until the end of the target's next turn" if int(p.get("left", 0)) == 1 else ""

# Whether this player is asked: not one the words spare (an elf, by a ghoul's claws).
static func _asks(mv, send: Dictionary, dev: String) -> bool:
	return send.get("goes", {}).has("rec") and _spared(mv, send, dev) == ""

# The hit with its second save in the first one's place (a wereboar's charge with its tusks: _charge_set).
static func _also(send: Dictionary) -> Dictionary:
	return send.merged({"goes": send.get("also", {})}, true)

static func _spared(mv, send: Dictionary, dev: String) -> String:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var goes: Dictionary = send.get("goes", {})
	if net == null:
		return ""
	var why := _spared_by(net, goes.get("rec", goes.get("put", {})), dev)
	return why if why != "" or not _wounded(net, goes, dev) else "wounded already, and the wound grows"

# 2014's bearded and horned devils: "Each time the devil hits the wounded target with this attack, the damage dealt by
# the wound increases": by the hit, with no second save (the review, 2026-12-25).
static func _wounded(net, goes: Dictionary, dev: String) -> bool:
	var h: Dictionary = goes.rec.harm if goes.get("rec") is Dictionary and goes.rec.get("harm") is Dictionary else {}
	if h.get("grows", false) != true or dev == "" or not net.in_fight():
		return false
	return (net.fight.list as Array).any(func(e): return str(e.get("dev", "")) == dev and TurnHarm.of(e).any(func(r): return str(r.tie) == str(h.tie) and str(r.get("from_id", "")) == str(goes.get("from_id", "-"))))

static func _spared_by(net, rec: Dictionary, dev: String) -> String:
	return MonsterSaves.spared(rec, net.sheet_for(dev)) if dev != "" else ""

# Asks for it, linked to its hit. on_card: this monster's card shows the answer (else a card of its own does). Its id.
static func _send_goes(mv, tk: Dictionary, send: Dictionary, dev: String, to_id: String, hit_id: String, on_card: bool) -> String:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var goes: Dictionary = send.get("goes", {})
	if net == null or dev == "":
		return ""
	if _spared(mv, send, dev) != "":
		if _wounded(net, goes, dev) and _spared_by(net, goes.rec, dev) == "":
			net.harm_put(to_id, goes.rec.harm, hit_id, tk)
		return ""
	if goes.has("put"):
		_put_on(net, tk, goes.put, to_id, hit_id)
		return ""
	var r: Dictionary = goes.rec
	var said: Array = MonsterSaves.fail_words(r)
	var ids: Array = net.call_save([dev], {"from": str(tk.get("name", "")), "from_id": str(tk.get("id", "")), "art": str(tk.get("art", "")),
		"what": str(send.attack), "ab": str(r.ab), "dc": int(r.dc), "dmg": int(goes.get("dmg", 0)), "type": str(goes.get("type", "")), "half": r.get("half", false) == true,
		"hide_dc": load("res://ui/save_call.gd").hides_dc(), "from_card": on_card, "with": hit_id, "fail": str(said[0])}.merged(seen_from(mv, tk, to_id)).merged(MonsterSaves.wire(r)))
	return str(ids[0]) if ids.size() else ""

# What a hit puts on with no save (2024's wolf: Prone), or the DM's own "Failed", in the fight. Its Undo is
# core/table_net.gd fix_hit's.
static func _put_on(net, tk: Dictionary, p: Dictionary, to_id: String, hit_id: String) -> void:
	if not net.in_fight() or to_id == "" or net.log_entry(hit_id).get("image", false) == true:  # (a Mirror Image's duplicate took it)
		return
	# (A crocodile biting the one in its jaws again: no line for what it has already.)
	var again: bool = p.get("grab", false) == true and _holds_it(net, tk, Fight.entry(net.fight, to_id))
	if str(p.get("mark", "")) != "":  # Guiding Bolt's: the next attack roll on them, anyone's
		net.fight_op({"op": "mastery", "id": to_id, "p": str(p.mark), "by": str(tk.get("id", "")), "name": str(tk.get("name", "?")), "uid": hit_id, "on": true, "till": str(p.get("till", "")), "spell": "", "dev": ""})
	for c in p.get("conds", []) + p.get("marks", []):  # (marks: Vicious Mockery's, Faerie Fire's)
		var op := {"op": "cond", "id": to_id, "n": str(c), "on": true, "uid": hit_id, "who": str(tk.get("id", ""))}
		if again:
			op["quiet"] = true
		if int(p.get("feet", 0)) > 0:  # a druid's beast's: its token has no stat block to say how far it holds
			op["gap"] = maxi(1, int(p.feet) / maxi(1, int(net.grid_feet())))
		if p.has("free"):  # on their phone, in words
			op["why"] = "%s (to get free: an action, a %sSTR check)" % [str(p.web), "" if load("res://ui/save_call.gd").hides_dc() else "DC %d " % int(p.free)]
		if int(p.get("secs", 0)) > 0:
			op["secs"] = int(p.secs)
			if not p.has("ab"):  # (no save of theirs that told them)
				op["why"] = str(tk.get("name", "")).left(40)
		if c != "Prone":
			if int(p.get("left", 0)) > 0:
				op["left"] = int(p.left) + (1 if int(p.left) == 1 and str(net.fight.get("cur", "")) == to_id else 0)  # hit on its own turn: not this one's end
			if str(p.get("till", "")) != "":
				op.merge({"left": 1, "till": str(p.till), "till_by": str(tk.get("id", ""))}, true)
			if p.get("wake", false) == true:
				op["wake"] = true
			if p.get("again", false) == true or p.get("next", false) == true:
				# (Every screen reads a player's reminder: "hide the DC" holds there too, as in core/table_net.gd _rider_op.)
				var hide: bool = str(Fight.entry(net.fight, to_id).get("dev", "")) != "" and load("res://ui/save_call.gd").hides_dc()
				op["again"] = "%s save" % str(p.ab).to_upper() + ("" if hide else ", DC %d" % int(p.dc))
			if p.get("next", false) == true and p.get("then") is Dictionary:
				op["then"] = p.then
		net.fight_op(op)
	if p.get("harm") is Dictionary:
		net.harm_put(to_id, p.harm, hit_id, tk)

# The save's own row, once sent: "Holt is rolling…", then what came of it.
static func _goes_row(mv, state: Dictionary, net, to_name: String) -> Control:
	var t: Dictionary = mv.t
	var send: Dictionary = state.get("send", {})
	if not send.get("goes", {}).has("rec"):
		return null
	var r: Dictionary = send.goes.rec
	var ab := str(r.ab).to_upper()
	if not state.has("goes_sent"):
		var why := _spared(mv, send, str(send.get("to_dev", "")))
		return K.L("No save: %s is %s." % [to_name, why] if not why.begins_with("more") else "No save: %s has %s." % [to_name, why], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}) if why != "" else null
	var id := str(state.goes_sent.id)
	var dev := str(state.goes_sent.dev)
	var e: Dictionary = net.log_entry(id)
	var flow := K.flow()
	flow.name = "GoesRow"
	if e.get("undone", false) == true:
		flow.add_child(K.center_v(K.L(("No %s save: %s" % [ab, str(e.get("why", "skipped")).to_lower()]) if e.get("skipped", false) == true else "The %s save: undone" % ab, t.fb, 13, t.text2)))
		return flow
	if e.has("taken"):
		var made: bool = e.get("saved", false) == true
		var said := str(e.get("note", "")).split(";")[0]
		said = said.substr(said.find(":") + 2) if said.find(":") >= 0 else said
		var took := " · took %d %s" % [int(e.taken), str(send.goes.get("type", ""))] if int(e.taken) > 0 else ""
		if int(e.get("cut", 0)) > 0:
			took += " · maximum down %d" % int(e.cut)
		flow.add_child(K.L("%s save: %s%s" % [ab, said, took], t.fb, 13, t.success if made else t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		flow.add_child(mv._chip(K.L("Undo the save", t.fb, 12, t.text), func():
			net.fix_hit(id, -1, "Undo")
			mv._show_token_bar()))
		return flow
	var col := K.VB(6, [K.L("%s save, DC %d, or %s" % [ab, int(r.dc), MonsterSaves.short(r)], t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.L("%s is rolling…" % to_name if not state.goes_sent.has("typed") else "%d sent to their phone…" % int(state.goes_sent.typed), t.fb, 13, t.accent), flow])
	if state.goes_sent.has("typed"):
		return col
	var put_n := func(n: int):
		if n > 0 and not net.log_entry(id).has("taken"):
			state.goes_sent["typed"] = n
			net.send_save_num(dev, id, n)
			mv._show_token_bar()
	var here: Control = mv._chip(K.L("Roll it here", t.fb, 13, t.text), func(): put_n.call(randi_range(1, 20)))
	here.name = "RollHere"
	here.tooltip_text = "The app rolls the d20 for them, with their own bonus"
	var ty: Control = mv._chip(K.L("Type the number", t.fb, 13, t.text), func():
		var sh: Dictionary = net.sheet_for(dev)
		var ab3 := str(r.ab)
		var b := int(Rules.compute(sh).get("saves", {}).get(ab3, {}).get("total", 0)) if not sh.is_empty() else 0
		var luck: String = Play.lucky(sh) if not sh.is_empty() else ""
		var rr: Dictionary = await RollPad.ask(mv.get_tree(), t, "%s's %s save" % [to_name, ab], "d20", b,
			load("res://ui/hit_card.gd").save_pad_note(int(r.dc), int(send.goes.get("dmg", 0)) <= 0, r.get("half", false) == true, "", luck), to_name)
		rr = await RollPad.lucky_again(mv.get_tree(), t, "%s's %s save" % [to_name, ab], b, rr, luck, "", to_name)
		if rr.has("n"):
			put_n.call(int(rr.n)))
	ty.name = "TypeGoes"
	var skip: Control = mv._chip(K.L("Skip the save", t.fb, 13, t.text), func():
		net.fix_hit(id, -1, "Skipped")
		mv._show_token_bar())
	skip.name = "SkipSave"
	for x in [here, ty, skip]:
		flow.add_child(x)
	return col

# Whether a failure does more than its damage (a dragon's Wing Attack: Prone).
static func goes_too(rec: Dictionary) -> bool:
	return ["conds", "marks", "harm", "drain"].any(func(k): return rec.has(k) and rec[k].size() > 0) or str(rec.get("move", "")) != "" or str(rec.get("say", "")) != "" or int(rec.get("tire", 0)) > 0

# "Ask Eri to roll": their phone asks for the save, the damage rolled here follows it (core/table_net.gd
# call_save). Kept in state.asked, so the card shows each answer and asks the others too.
static func _ask(mv, tk: Dictionary, state: Dictionary, dev: String) -> void:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var send: Dictionary = state.get("send", {})
	if net == null or dev == "" or send.is_empty():
		return
	var cov := int(save_cover(mv, tk, state, send, _token_of(mv, dev)).n)
	var rec: Dictionary = send.get("rec", {})
	var ab: String = MonsterSaves.ab_for(rec, net.sheet_for(dev)) if rec.has("alt") else str(send.dc_ab)
	rec = MonsterSaves.fit(rec, net.sheet_for(dev))
	var few := MonsterSaves.few(rec, net.sheet_for(dev))
	var ids: Array = net.call_save([dev], {"from": str(tk.get("name", "")), "from_id": str(tk.get("id", "")), "art": str(tk.get("art", "")),
		"what": str(send.attack), "ab": ab, "dc": int(send.dc_n), "dmg": int(send.dmg) if not few else 0, "type": str(send.type), "parts": hit_dmg(send).parts if not few else [], "half": send.get("half", true), "cover": cov,
		"hide_dc": load("res://ui/save_call.gd").hides_dc(), "from_card": true}.merged(seen_from(mv, tk, _token_of(mv, dev))).merged(MonsterSaves.wire(rec) if goes_too(rec) and (few or not rec.has("upto")) else {}).merged(DmCast.also(net, send)))
	DmCast.held(net, send, ids, str(tk.get("id", "")))
	if not state.has("asked"):
		state["asked"] = []
	var who := ""
	for pl in net.players():
		if str(pl.get("id", "")) == dev:
			who = str(pl.get("name", ""))
	state.asked.append({"id": str(ids[0]) if ids.size() else "", "dev": dev, "to": who, "cover": cov, "ab": ab.left(3).to_lower()})  # ab: the one they were asked for, of two
	mv._show_token_bar()

# The saves asked for: each player's answer (rolling, or what they took and their roll) with Undo,
# then "Also ask" for the others (a breath's cone, a Fireball's burst).
static func _asked_rows(mv, tk: Dictionary, state: Dictionary, net) -> Control:
	var t: Dictionary = mv.t
	var send: Dictionary = state.get("send", {})
	var col := K.VB(4)
	var done_ := {}
	for x in state.asked:
		done_[str(x.dev)] = true
		var e: Dictionary = net.log_entry(str(x.id))
		var line := ""
		var c: Color = t.accent
		var undone: bool = e.get("undone", false)
		if undone:
			line = "%s: undone" % x.to
			c = t.text2
		elif e.has("taken"):
			var said := str(e.get("note", "")).split(";")[0]  # "DEX save: their d20 (9) + 5 = 14 vs DC 17: failed"
			line = "%s took %d %s · %s" % [x.to, int(e.taken), str(send.get("type", "")), said.substr(said.find(":") + 2) if said.find(":") >= 0 else said]
			c = t.success if e.get("saved", false) else t.danger
		else:
			line = "%s: rolling their %s save…" % [x.to, str(x.ab).to_upper()]
		var r := K.HB(6, [K.expand(K.center_v(K.L(line, t.fb, 13, c, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))])
		if not e.has("taken") and not undone and not x.has("typed"):
			# They say their roll out loud: the DM types it (as the floating card's, ui/hit_card.gd save_wait).
			var xx: Dictionary = x
			var ty: Control = mv._chip(K.L("Type the number", t.fb, 12, t.accent), func():
				var sh: Dictionary = net.sheet_for(str(xx.dev))
				var ab := str(xx.ab)
				var b := int(Rules.compute(sh).get("saves", {}).get(ab, {}).get("total", 0)) if not sh.is_empty() else 0
				b += int(xx.get("cover", 0))
				# Evasion's words on a DEX save, a halfling's 1 (ui/hit_card.gd save_pad_note).
				var half: bool = send.get("half", true)
				var rr: Dictionary = await RollPad.ask(mv.get_tree(), t, "%s's %s save" % [str(xx.to), ab.to_upper()], "d20", b,
					load("res://ui/hit_card.gd").save_pad_note(int(send.get("dc_n", 0)), false, half, Play.evasion(sh, ab, half) if not sh.is_empty() else "",
					Play.lucky(sh) if not sh.is_empty() else ""), str(xx.to))
				if not sh.is_empty():
					rr = await RollPad.lucky_again(mv.get_tree(), t, "%s's %s save" % [str(xx.to), ab.to_upper()], b, rr, Play.lucky(sh), "", str(xx.to))
				if rr.has("n") and not net.log_entry(str(xx.id)).has("taken"):
					xx["typed"] = int(rr.n)
					net.send_save_num(str(xx.dev), str(xx.id), int(rr.n))
					mv._show_token_bar())
			ty.name = "TypeNum_" + str(x.dev).validate_node_name()
			r.add_child(K.center_v(ty))
		if e.has("taken") and not undone:
			var id := str(x.id)
			r.add_child(K.center_v(mv._chip(K.L("Undo", t.fb, 12, t.text), func():
				net.fix_hit(id, -1, "Undo")
				mv._show_token_bar())))
		col.add_child(r)
	var others := []
	for pl in net.players():
		if not pl.get("dm", false) and not done_.has(str(pl.get("id", ""))):
			others.append(pl)
	if others.size():
		var flow := K.flow()
		flow.add_child(K.center_v(K.L("Also ask:", t.fb, 12, t.text2)))
		for pl in others:
			var dev := str(pl.get("id", ""))
			var on_map := _token_of(mv, dev)
			var ocov := int(save_cover(mv, tk, state, send, on_map).n)
			# A breath stops at a wall (core/area.gd walled): greyed, still the DM's to ask.
			var shut_off: bool = send.get("from_it", false) and mv._tokens().any(func(x): return x is Dictionary and on_map != "" and str(x.get("id", "")) == on_map and TargetPick.walled(Walls.sight_walls(mv.current(), "aim"), tk, x, true))
			var chip: Control = mv._chip(K.L(str(pl.get("name", "")) + (" · behind a wall" if shut_off else (" · " + str(Cover.SHORT[ocov])) if ocov > 0 else ""), t.fb, 13, t.accent), func(): _ask(mv, tk, state, dev))
			chip.name = "AlsoAsk_" + dev.validate_node_name()
			if shut_off:
				chip.modulate.a = 0.5
			flow.add_child(chip)
		col.add_child(flow)
	return col

# ---------- advantage and disadvantage (the user's pick, 2026-12-09: A of
# mockups/shots/app/attack-conditions-options.png) ----------
# The card works it out from the conditions and the distance (core/attack_mode.gd), says why and rolls
# two d20s. The DM may set another before rolling (Faerie Fire, a ruling): kept while the target stays.

const ADV_WORD := {1: "advantage", -1: "disadvantage", 0: "no advantage"}
const NO_PICK := 9

# The conditions on a token in the fight (the turn list's; a player's sheet's come in there too).
# Whether its target can't see it, Invisible or in the dark, and how far apart they are: the player's Uncanny Dodge needs
# "an attacker that you can see" (Duet's SRD gaps, 2026-12-20, #19), Hellish Rebuke one within 60 ft too. {unseen, ft}
static func seen_from(mv, tk: Dictionary, to_id: String) -> Dictionary:
	var net = TableNet.running(mv.get_tree()) if mv != null and mv.is_inside_tree() else null
	if net != null and str(_state(mv, tk).get("sly", "")) == to_id and to_id != "":
		return {"unseen": true, "ft": gap(tk, mv._tokens()[mv._token_index(to_id)], mv) * MP.feet(mv.current())} if mv._token_index(to_id) >= 0 else {"unseen": true}  # it struck from hiding
	var out := {"unseen": "Invisible" in _fight_conds(net, str(tk.get("id", "")))}
	var i: int = mv._token_index(to_id) if net != null and to_id != "" else -1
	if i < 0:
		return out
	var tgt: Dictionary = mv._tokens()[i]
	out["ft"] = gap(tk, tgt, mv) * MP.feet(mv.current())
	if out.unseen:
		out.unseen = not Sight.sees_unseen(_eyes(net, tgt), out.ft) and not load("res://core/item_play.gd").sees_invisible(net.sheet_for(str(tgt.get("owner", ""))))
	elif Sight.on(net):
		out.unseen = Sight.between(mv.current(), mv._tokens(), tgt, tk, _eyes(net, tgt), {}, out.ft, net.fight, true).no_see != ""
	return out

# A creature Mirror Image doesn't fool (both years): Blinded, or with blindsight or truesight.
static func sees_true(mv, tk: Dictionary) -> bool:
	var net = TableNet.running(mv.get_tree()) if mv != null and mv.is_inside_tree() else null
	var senses := str(Monsters.of(tk).get("senses", "")).to_lower()
	return senses.contains("blindsight") or senses.contains("truesight") or "Blinded" in _fight_conds(net, str(tk.get("id", "")))

static func _fight_conds(net, id: String) -> Array:
	if net == null or not net.in_fight():
		return []
	for x in net.fight.get("list", []):
		if str(x.get("id", "")) == id:
			return (x.get("conds", []) as Array).map(func(c): return str(c.get("n", ""))).filter(func(n): return n != "Invisible" or not Fight.lit(x))  # (Faerie Fire, Starry Wisp)
	var tk: Dictionary = net.table_token(id)  # a player's steed isn't in the turn order: its Dodge is on its token
	return ["Dodging"] if tk.get("steed", false) == true and str(tk.get("dodge", "")) == str(net.fight.get("id", "-")) else []

# The players' Help that a DM token's attack on aim uses (core/fight.gd help_got's), {} when none.
static func help_on(mv, net, tk: Dictionary, aim: String) -> Dictionary:
	if net == null or not net.in_fight() or aim == "":
		return {}
	var me := str(tk.get("id", ""))
	var npc := MapPrep.npc(mv.current(), str(tk.get("npc", ""))) if str(tk.get("npc", "")) != "" else {}
	var friend: bool = str(npc.get("mood", "")) == "friendly"
	var recs: Array = Fight.help_all(Fight.entry(net.fight, aim), me).filter(func(x): return str(x.get("for", "")) == me or friend)
	return Fight.help_got(recs, aim, "attack")

# An attack of the token's is rolled (the app's dice or the DM's own): what counted for this one roll is
# used up, for everyone: a player's Help on its target, and Sap on it (core/fight.gd mast_put).
static func _roll_used(mv, tk: Dictionary, am: Dictionary) -> void:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null:
		return
	var rules: Dictionary = am.get("rules", {}) if am.get("rules") is Dictionary else {}
	var hlp: Dictionary = rules.get("help", {})
	# On a guest's device it's gone here at once too (Codex's review, 2026-12-15): a Multiattack's next
	# roll before the host's copy comes back doesn't get it again (as ui/sheet.gd _help_spent).
	var here: bool = net.role == "guest" and net.fight is Dictionary
	# An attack gives a hidden creature away, hit or miss, both years. sly: whom this one came at unnoticed (seen_from).
	_state(mv, tk)["sly"] = str(tk.get("target", "")) if rules.get("sly", false) == true else ""
	shown(mv, tk, "attack")
	var hid_n := Hide.creature(_fight_conds(net, str(tk.get("id", ""))))
	if hid_n > 0:
		if here:
			Fight.set_cond(net.fight, str(tk.id), Hide.CREATURE + str(hid_n), false)
		_hidden_op(net, str(tk.id), hid_n, false)
	for by in hlp.get("bys", []):
		if here:
			Fight.help_use(net.fight, str(hlp.id), "help", str(by))
		net.fight_op({"op": "help_used", "id": str(hlp.id), "kind": "attack", "by": str(by)})
	for u in rules.get("next", {}).get("uses", []):
		if here:
			Fight.mast_use(net.fight, str(rules.next.id), str(u.p), str(u.by))
		net.fight_op({"op": "mastery_used", "id": str(rules.next.id), "p": str(u.p), "by": str(u.by)})
	if rules.get("sapped", false):
		if here:
			Fight.mast_use(net.fight, str(tk.get("id", "")), "Sap")
		net.fight_op({"op": "mastery_used", "id": str(tk.get("id", "")), "p": "Sap"})

# The Invisibility it concentrates on is over with this attack, casting or damage (core/monsters.gd shows_itself): the
# condition the DM put on goes too. One it cast on somebody else stays: it isn't Invisible itself. The spell that ended, "".
static func shown(mv, tk: Dictionary, what: String, a := {}) -> String:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var id := str(tk.get("id", ""))
	if net == null or not net.is_dm() or not net.in_fight() or not (Fight.entry(net.fight, id).get("conds", []) as Array).any(func(c): return str(c.get("n", "")) == "Invisible"):
		return ""
	var spell: String = net.conc_of(id)
	if not Monsters.shows_itself(Monsters.of(tk), spell, what, a, str(tk.get("ed", Monsters.table_year()))):
		return ""
	if net.role == "guest":  # (here at once too, as in _roll_used)
		Fight.set_cond(net.fight, id, "Invisible", false)
	net.fight_op({"op": "cond", "id": id, "n": "Invisible", "on": false})
	net.conc_put(id, "")
	net.say("turn", "%s: %s ends. It isn't Invisible any more" % [str(tk.get("name", "It")), spell], 5.0)
	return spell

# How a token on the DM's map sees (core/sight.gd): a player's from their sheet, a creature's from its stat block.
static func _eyes(net, x: Dictionary) -> Dictionary:
	var dev := TableNet.device_id() if x.get("me", false) else str(x.get("owner", ""))
	if dev == "" or x.has("of"):
		return Sight.of_tok(net, x)
	var sh: Dictionary = net.sheet_for(dev)
	return Sight.of_sheet(sh, Rules.compute(sh)) if not sh.is_empty() else {}

# What the rules say for attack a on the token's target: core/attack_mode.gd's answer, {} with no target.
static func adv_rules(mv, tk: Dictionary, st: Dictionary, a: Dictionary) -> Dictionary:
	var aim := str(tk.get("target", ""))
	if aim == "" or not a.has("hit") or not mv.is_inside_tree():
		return {}
	var toks: Array = mv._tokens()
	var tgt: Dictionary = {}
	for x in toks:
		if str(x.get("id", "")) == aim:
			tgt = x
	if tgt.is_empty():
		return {}
	var net = TableNet.running(mv.get_tree())
	var who := str(tgt.get("name", "")) if str(tgt.get("name", "")) != "" else "the target"
	var tc: Array = _fight_conds(net, aim)
	var dev := TableNet.device_id() if tgt.get("me", false) else str(tgt.get("owner", ""))
	var sh: Dictionary = {}  # the target player's sheet: their conditions, their worn items
	if net != null and dev != "":
		sh = net.sheet_for(dev)
		if not sh.is_empty():
			for n in Play.conditions(sh):
				if not n in tc and not (n == "Invisible" and Fight.lit(Fight.entry(net.fight, aim) if net.in_fight() else {})):
					tc.append(n)
			if int(Rules.compute(sh).hitPoints.current) <= 0 and not "Unconscious" in tc:
				tc.append("Unconscious")  # down at 0 HP
	# Hidden (core/hide.gd): one it doesn't notice, it attacks at disadvantage (2024's is Invisible, there already); one
	# its passive Perception reaches it sees.
	var hdn := hidden_from(mv, tk, tgt)
	if hdn.n > 0 and not hdn.lost and Hide.only(sh):
		tc.erase("Invisible")
	var far := gap(tk, tgt, mv)
	var desc := str(a.get("desc", ""))
	var m := RegEx.create_from_string("reach (\\d+) ft").search(desc)
	var reach := maxi(1, (int(m.get_string(1)) if m != null else 5) / MP.feet(mv.current()))
	var ranged := desc.begins_with("Ranged") or (desc.begins_with("Melee or Ranged") and far > reach)
	var at := far
	if not ranged:
		at = mini(far, reach)  # a melee attack walks into reach first (_close_in)
	var ex := {"adv_more": [], "dis_more": [], "foe_near": false}
	if hdn.lost and not "Invisible" in tc:
		ex.dis_more.append("%s is hidden" % who)
	var rng := RegEx.create_from_string("range (\\d+)/(\\d+) ft").search(desc)
	if ranged and rng != null and far * MP.feet(mv.current()) > int(rng.get_string(1)):
		# Past its normal range: disadvantage (and past the long range it can't reach at all).
		var long_ := far * MP.feet(mv.current()) > int(rng.get_string(2))
		ex.dis_more.append("%s is more than %s ft. away%s" % [who, rng.get_string(2) if long_ else rng.get_string(1), ": out of its range" if long_ else " (long range)"])
	# 2014's assassin and doppelganger, and surprise (core/fight.gd caught).
	var fe := Fight.entry(net.fight, aim) if net != null and net.in_fight() else {}
	var has := func(n: String) -> bool: return (st.get("traits", []) as Array).any(func(x): return x is Dictionary and str(x.get("name", "")) == n)
	if has.call("Ambusher") and Fight.caught(net.fight if net != null else {}, fe):
		ex.adv_more.append("Ambusher: it surprised %s" % who)
	if has.call("Assassinate") and not fe.is_empty() and mv.is_turn_of(tk) and int(net.fight.get("round", 0)) == 1 and not Fight.had_turn(net.fight, fe):
		ex.adv_more.append("Assassinate: %s hasn't had a turn yet" % who)
	# 2014's mimic: "advantage on attack rolls against any creature grappled by it".
	# 2024's in the attack itself: "+5 (with Advantage if the target is Grappled by the ankheg)".
	if (has.call("Grappler") or desc.contains("with Advantage if the target is Grappled by")) and _holds_it(net, tk, fe):
		ex.adv_more.append("Grappler: it's holding %s" % who)
	# 2024's boars and berserker: "While Bloodied, the boar has Advantage on attack rolls" (the giant boar's:
	# melee ones only).
	for x in st.get("traits", []):
		if x is Dictionary and str(x.get("name", "")) in ["Bloodied Fury", "Bloodied Frenzy"] and _bloodied(tk, st) and not (ranged and str(x.get("desc", "")).contains("melee")):
			ex.adv_more.append("%s: it's Bloodied" % str(x.name))
	# Blood Frenzy (2014: melee), and 2024's sharks and piranhas in the attack itself: a target that's hurt.
	var hurt := _target_hp(mv, tk, {"target_dev": dev, "target": who})
	if hurt[0] < hurt[1] and ((has.call("Blood Frenzy") and (not ranged or not _trait(st, "Blood Frenzy").contains("melee"))) or desc.replace("’", "'").contains("if the target doesn't have all its Hit Points")):
		ex.adv_more.append("%s is hurt%s" % [who, " (Blood Frenzy)" if has.call("Blood Frenzy") else ""])
	# 2014's Reckless, on this turn (move_line's chip): "advantage on all melee weapon attack rolls during that turn".
	if not ranged and desc.contains("Weapon Attack") and mv.is_turn_of(tk) and "Reckless" in _fight_conds(net, str(tk.get("id", ""))):
		ex.adv_more.append("Reckless")
	var captain: String = SaveEdge.authority_by(net, tk) if net != null else ""
	if captain != "":
		ex.adv_more.append("Aura of Authority (%s)" % captain)
	if Monsters.blurred(tgt, tc):
		ex.dis_more.append("%s is blurred" % who)
	var bench: Dictionary = mv._bench()
	var ally := _ally_by(mv, net, tk, tgt) if has.call("Pack Tactics") and ex.adv_more.is_empty() else ""  # (both years)
	if ally != "":
		ex.adv_more.append("Pack Tactics: %s is next to %s" % [ally, who])
	# "a hostile creature who can see you and who isn't incapacitated" (SRD 5.1 and 5.2): not a stunned or blinded one,
	# not while it's invisible.
	var hid: bool = "Invisible" in _fight_conds(net, str(tk.get("id", "")))
	# In the map's light (core/sight.gd). A melee attack still out of reach walks first: looked at then, as cover is.
	var by_light: bool = Sight.on(net)
	if by_light and (ranged or far <= reach):
		var sees: Dictionary = Sight.between(mv.current(), toks, tk, tgt, Sight.of_tok(net, tk), _eyes(net, tgt), far * MP.feet(mv.current()), net.fight, true)
		if sees.no_see != "":
			ex["no_see"] = "it can't see %s %s" % [who, Sight.Veils.said(sees.no_see)]
		if sees.not_seen != "":
			ex["not_seen"] = "%s can't see it %s" % [who, Sight.Veils.said(sees.not_seen)]
	# Hidden (hide_it): whoever doesn't notice it can't see it.
	var sly: bool = unnoticed(net, tk, tgt)
	if sly and str(ex.get("not_seen", "")) == "":
		ex["not_seen"] = "%s doesn't notice it: it's hidden" % who
	var here: int = Sight.light_at(mv.current(), toks, tk, true) if by_light and ranged else Walls.BRIGHT
	# (Blindsight sees it all the same, Blinded or not.)
	var unseen_by := func(x: Dictionary, c: Array) -> bool: return c.any(func(n): return n in Play.INCAPACITATING) or ((hid or "Blinded" in c) and not Sight.sees_unseen(_eyes(net, x), MP.feet(mv.current()), "Blinded" in c))
	for i in toks.size():
		var x: Dictionary = toks[i]
		if is_same(x, tk) or bench.has(i):
			continue
		# A hostile one: for a friendly NPC that shoots it's the monsters, for the rest the party, its NPCs too.
		var foe: bool = _side(mv, x) == ("foes" if _side(mv, tk) == "party" else "party")
		if foe and ranged and not ex.foe_near and gap(tk, x, mv) <= 1 and not _down(mv, net, x) and int(x.get("hp", 1)) > 0 and not unseen_by.call(x, _fight_conds(net, str(x.get("id", "")))) \
				and not unnoticed(net, tk, x) and not TargetPick.walled(Walls.sight_walls(mv.current(), "aim"), tk, x) and not (by_light and (Sight.unseen(_eyes(net, x), here, MP.feet(mv.current())) != "" or Sight.veiled(mv.current(), toks, x, tk, _eyes(net, x), MP.feet(mv.current())) != "")):
			ex.foe_near = true  # a ranged attack with an enemy next to it (the target too), one who isn't down
	# The target's worn items (core/item_rules.gd against_you): a Cloak of Displacement's
	# disadvantage, an Arrow-Catching Shield's +2 AC against ranged attacks, Adamantine armour.
	var types := {}
	for d in a.get("dmg", []):
		types[str(d.get("type", ""))] = 1
	var sensed: bool = Sight.sees_unseen(Sight.of_tok(net, tk), at * MP.feet(mv.current()), "Blinded" in _fight_conds(net, str(tk.get("id", ""))))  # (Blur)
	var worn: Dictionary = ItemRules.against_you(sh, ranged, tc, who, spell_hit(a, types), str(st.get("type", "")), sensed) if not sh.is_empty() else {"dis": [], "ac": 0, "no_crit": ""}
	ex.dis_more.append_array(worn.dis)
	# Reckless Attack on (core/effects.gd): attacks against them have advantage until their next turn
	# (both years; Duet's SRD check, 2026-12-17: the toggle's "against" was never read).
	if not sh.is_empty() and load("res://core/effects.gd").is_on(sh, "Reckless Attack"):
		ex.adv_more.append("%s attacks recklessly" % who)
	# 2014's Purity of Spirit (Devotion, 15): always Protection from Evil and Good, "creatures of those types have
	# disadvantage on attack rolls against the target" (SRD 5.1).
	if not sh.is_empty() and not load("res://core/edition.gd").is_2024(sh) and load("res://core/effects.gd").has_feature(sh, "Purity of Spirit"):
		for k in ["aberration", "celestial", "elemental", "fey", "fiend", "undead"]:
			if SaveEdge._is(st, k):
				ex.dis_more.append("%s's Purity of Spirit" % who)
				break
	if ItemRules.elemental_ring(sh, st) != "":
		ex.dis_more.append("%s's Ring of Elemental Command" % who)
	# A Hunter's Multiattack Defense, once this creature has hit them this turn (core/class_play.gd).
	if not sh.is_empty() and net != null and CP.multi_defense(sh, net._turn_key(), str(tk.get("id", "")), dev):
		if load("res://core/edition.gd").is_2024(sh):
			ex.dis_more.append("%s's Multiattack Defense" % who)
		else:
			worn.ac = int(worn.ac) + 4
	# Boots of Speed clicked on (core/item_play.gd): an opportunity attack, one made in a fight when
	# it isn't the monster's turn, has disadvantage.
	if not sh.is_empty() and net != null and net.in_fight() and not mv.is_turn_of(tk) and not ranged:
		var boots: String = load("res://core/item_play.gd").opp_dis(sh)
		if boots != "":
			ex.dis_more.append("%s's %s (an opportunity attack)" % [who, boots])
		if (sh.get("features", []) as Array).any(func(f): return f is Dictionary and str(f.get("name", "")).contains("Escape the Horde")):
			ex.dis_more.append("%s's Escape the Horde (an opportunity attack)" % who)  # a Hunter's (7), both years
	# A player's Help on the target (core/fight.gd help_all; Codex's review, 2026-12-15): 2014's for
	# this token (a player picked it as the ally), 2024's for any ally: a Friendly NPC's attack.
	var hlp := help_on(mv, net, tk, aim)
	if not hlp.is_empty():
		ex.adv_more.append(str(hlp.name))
	# A Guiding Bolt or a Faerie Fire on its target, a Stunning Strike it saved against: anyone's attack has it.
	var nx: Dictionary = Fight.next_adv(Fight.entry(net.fight, aim), "", "", not ex.has("no_see") and not "Blinded" in _fight_conds(net, str(tk.get("id", "")))) if net != null and net.in_fight() else {}
	ex.adv_more.append_array(nx.get("why", []))
	# 2024's Sap from a player's hit: disadvantage on this one roll.
	var sap: Array = Fight.mast_by(Fight.entry(net.fight, str(tk.get("id", ""))), "Sap") if net != null and net.in_fight() else []
	if sap.size():
		ex.dis_more.append_array(Fight.sap_why(Fight.entry(net.fight, str(tk.get("id", "")))))
	# 2014's Chill Touch on an undead: "disadvantage on attack rolls against you".
	if net != null and net.in_fight() and Fight.mast_by(Fight.entry(net.fight, str(tk.get("id", ""))), "Grave", aim).size():
		ex.dis_more.append("%s's Chill Touch" % who)
	# 2024's Grappled: disadvantage against anyone but its grappler (the player whose grapple holds it).
	ex["rules"] = Monsters.table_year()
	var held: Dictionary = load("res://ui/hit_card.gd").grapple_on(net, str(tk.get("id", ""))) if net != null and ex.rules == "2024" else {}
	if not held.is_empty():
		ex["grappler"] = str(held.get("who", "someone"))
		ex["by_target"] = dev != "" and str(held.get("dev", "")) == dev
	var its: Array = _fight_conds(net, str(tk.get("id", "")))
	if Lasting.weak(its) != "" and Lasting.by_str(st, a):
		ex.dis_more.append("%s: a Strength attack" % Lasting.weak(its).get_slice(" −", 0))
	ex["exhaustion"] = AttackMode.tired(its)
	# See Invisibility, blindsight and truesight within their range: no advantage from being invisible, and none on it.
	var ft := at * MP.feet(mv.current())
	var seen := []
	if "Invisible" in tc and Sight.sees_unseen(Sight.of_tok(net, tk), ft, "Blinded" in its):
		tc.erase("Invisible")
		seen.append("It sees %s, Invisible or not" % who)
	if "Invisible" in its and ((not sh.is_empty() and load("res://core/item_play.gd").sees_invisible(sh)) or Sight.sees_unseen(_eyes(net, tgt), ft, "Blinded" in tc)):
		seen.append("%s sees it, Invisible or not" % who)
		its = its.filter(func(c): return c != "Invisible")
	if not sly and Hide.creature(its) > 0:
		seen.append("%s notices it, hidden or not" % who)
	var r: Dictionary = AttackMode.mode(its, tc, at, ranged, who, ex)
	r["sly"] = sly
	CP.elusive(sh, r, who)
	r["sees"] = ". ".join(seen)
	r["help"] = hlp
	r["sapped"] = sap.size() > 0
	if not sh.is_empty() and load("res://core/item_play.gd").records(sh).any(func(x): return str(x.get("name", "")) == "Sanctuary"):
		r["ward"] = "%s has Sanctuary: a WIS save against its caster's DC first, or another target" % who
	r["next"] = {"id": aim, "uses": nx.get("uses", [])}
	if has.call("Assassinate") and str(fe.get("surp", "")) != "" and Fight.surprised_now(net.fight, fe):
		r["crit"] = true  # "any hit the assassin scores against a surprised creature is a critical hit"
		r["crit_why"] = "Assassinate: a hit on a surprised creature is a critical hit."
	r["ac_plus"] = int(worn.ac)
	# Its cover from here (core/cover.gd). A melee attack still out of reach walks first: looked at then.
	r["cover"] = TargetPick.cover_of(mv.get_tree(), str(tk.get("id", "")), aim) if (ranged or far <= reach) and a.get("apart", false) != true else {}  # (apart: core/monster_cast.gd, a Spiritual Weapon's)
	r["no_crit"] = str(worn.no_crit)
	r["who"] = who
	r["far"] = far
	r["ranged"] = ranged
	# One range alone ("range 120 ft."): nothing past it can be attacked. A word on the row, the roll is the DM's.
	var one := RegEx.create_from_string("range (\\d+) ft").search(desc)
	if ranged and one != null and far * MP.feet(mv.current()) > int(one.get_string(1)):
		r["past"] = "%s is %d ft away: past its range of %s ft" % [who, far * MP.feet(mv.current()), one.get_string(1)]
	r["conds"] = tc
	return r

# Whose side it fights on: "party" (a player, or an NPC the DM marked Friendly), "none" (an Indifferent NPC)
# or "foes". For Pack Tactics' "one of the wolf's allies": a friendly guard beside Eri is no ally of the wolf.
static func _side(mv, x: Dictionary) -> String:
	if x.get("me", false) or str(x.get("owner", "")) != "":
		return "party"
	if str(x.get("npc", "")) == "":
		return "foes" if mv._is_monster(x) else "none"
	var mood := str(load("res://core/map_prep.gd").npc(mv.current(), str(x.npc)).get("mood", "hostile"))
	return {"friendly": "party", "hostile": "foes"}.get(mood, "none")

# The one it aims at (e: its entry in the fight) is Grappled by this very monster.
static func _holds_it(net, tk: Dictionary, e: Dictionary) -> bool:
	return net != null and not e.is_empty() and Reminders.grips(net, e).any(func(g): return str(g.by_id) == str(tk.get("id", "-")))

# A trait's words, "" without it.
static func _trait(st: Dictionary, n: String) -> String:
	for x in st.get("traits", []):
		if x is Dictionary and str(x.get("name", "")) == n:
			return str(x.get("desc", ""))
	return ""

# Sunlight Sensitivity and its kin: the map doesn't say whether its daylight is the sun's, so it's a word by the DM's
# switch, and none on a map the DM made dim or dark.
static func sun_word(mv, st: Dictionary) -> String:
	if Walls.place(mv.current()) != "day":
		return ""
	for x in st.get("traits", []):
		var d := str(x.get("desc", "")).to_lower() if x is Dictionary else ""
		if d.contains("in sunlight") and d.contains("disadvantage on") and d.contains("attack rolls") or d.contains("in sunlight") and d.contains("d20 tests"):
			return "In sunlight, its attacks have disadvantage (%s): your tap%s." % [str(x.name), "; its checks below say it" if d.contains("checks") or d.contains("d20 tests") else ""]
		if d.contains("while in bright light") and d.contains("disadvantage on attack rolls"):
			return "In bright light, its attacks have disadvantage (%s): your tap." % str(x.name)
	return ""

# The trait that gives this check or save disadvantage in sunlight, "" for none: 2014's "Wisdom (Perception) checks that rely
# on sight", a shadow's "ability checks, and saving throws", 2024's "ability checks", "D20 Tests". The map must be bright.
static func sun_check(mv, st: Dictionary, what: String) -> String:
	if Walls.place(mv.current()) != "day":
		return ""
	for x in st.get("traits", []):
		var d := str(x.get("desc", "")).to_lower() if x is Dictionary else ""
		if d.contains("in sunlight") and (d.contains("d20 tests") or d.contains("saving throws" if what.ends_with(" save") else "ability checks") or (what == "Perception" and d.contains("(perception) checks"))):
			return str(x.name)
	return ""

# At half its hit points or fewer.
static func _bloodied(tk: Dictionary, st: Dictionary) -> bool:
	var mx := int(tk.get("hp_max", st.get("hp", 0)))
	return mx > 0 and int(tk.get("hp", mx)) * 2 <= mx

# A player's token whose sheet says 0 HP (unconscious: no threat to an archer next to it).
static func _down(mv, net, x: Dictionary) -> bool:
	var dev := TableNet.device_id() if x.get("me", false) else str(x.get("owner", ""))
	if net == null or dev == "":
		return false
	var sh: Dictionary = net.sheet_for(dev)
	return not sh.is_empty() and int(Rules.compute(sh).hitPoints.current) <= 0

# The DM's own pick (1, 0 or -1) while the target stays the same, else NO_PICK.
static func _adv_dm(tk: Dictionary, state: Dictionary) -> int:
	if state.has("adv_dm") and str(state.get("adv_on", "")) == str(tk.get("target", "")):
		return int(state.adv_dm)
	return NO_PICK

# How attack a rolls: {mode, rules: adv_rules', dm: the DM picked it, crit}.
static func adv_for(mv, tk: Dictionary, st: Dictionary, a: Dictionary, state: Dictionary) -> Dictionary:
	var r := adv_rules(mv, tk, st, a)
	var dm := _adv_dm(tk, state)
	return {"mode": dm if dm != NO_PICK else int(r.get("mode", 0)), "rules": r, "dm": dm != NO_PICK, "crit": r.get("crit", false),
		"ac_plus": int(r.get("ac_plus", 0)) + cover_n(mv, tk, state, r), "no_crit": str(r.get("no_crit", "")),
		"cover": cover_n(mv, tk, state, r), "cover_dm": _cover_dm(mv, tk, state) >= 0, "bane": _baned(mv, tk),
		"tired": SaveEdge.tired(_fight_conds(TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null, str(tk.get("id", ""))))}

# Bane is on it: 1d4 off this roll (core/save_edge.gd less).
static func _baned(mv, tk: Dictionary) -> bool:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	return net != null and net.in_fight() and Fight.mast_by(Fight.entry(net.fight, str(tk.get("id", ""))), "Baned").size() > 0

# A creature whose weapon attacks are magical (2014's "Magic Weapons" trait: a balor, a golem; a deva's
# Angelic Weapons and an erinyes's Hellish Weapons say it too): its hits get past resistance to nonmagical
# damage (2014's Armor of Invulnerability).
static func magic_hits(st: Dictionary) -> bool:
	return (st.get("traits", []) as Array).any(func(x): return x is Dictionary and (str(x.get("name", "")) == "Magic Weapons" or str(x.get("desc", "")).contains("weapon attacks are magical")))

# ---------- cover (core/cover.gd: half +2, three-quarters +5 to AC and DEX saves) ----------
# The app's own (the table's rule "cover") or the DM's tap, which holds while the target is the same
# and neither has moved; a walk into reach carries it along (_attack_near).
static func _cover_key(mv, tk: Dictionary) -> String:
	var aim := str(tk.get("target", ""))
	var at := func(id: String) -> String:
		var i: int = mv._token_index(id)
		return "%d,%d" % [int(mv._tokens()[i].get("c", 0)), int(mv._tokens()[i].get("r", 0))] if i >= 0 else "-"
	return "%s|%s|%s" % [aim, at.call(str(tk.get("id", ""))), at.call(aim)] if aim != "" else ""

static func _cover_dm(mv, tk: Dictionary, state: Dictionary) -> int:
	return int(state.cov_dm) if state.has("cov_dm") and str(state.get("cov_on", "")) == _cover_key(mv, tk) else -1

static func cover_n(mv, tk: Dictionary, state: Dictionary, r: Dictionary) -> int:
	if r.is_empty():
		return 0
	var dm := _cover_dm(mv, tk, state)
	return dm if dm >= 0 else int((r.get("cover", {}) as Dictionary).get("n", 0))

# Why, in a line: "Half cover (+2 AC): Grik is between them.", or the DM's own call. "" for none.
static func cover_said(n: int, auto: Dictionary, dm: bool, what := "AC") -> String:
	var app := int(auto.get("n", 0))
	if dm and n != app:
		return "Your call: %s%s.%s" % [str(Cover.WORDS[n]).to_lower(), (" (+%d %s)" % [n, what]) if n > 0 else "", (" The map says %s: %s." % [str(Cover.WORDS[app]).to_lower(), auto.get("why", "")]) if app > 0 else ""]
	return "%s (+%d %s)%s." % [Cover.WORDS[n], n, what, (": " + str(auto.why)) if str(auto.get("why", "")) != "" else ""] if n > 0 else ""

# The one button for it, the same on every card: a tap goes none, half, three-quarters, none.
static func cover_chip(t: Dictionary, n: int, fn: Callable, compact := false) -> Control:
	var on := n > 0
	var c := K.P({"fill": Color(t.accent, 0.85) if on else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.5), "bw": 1.0},
		K.L(Cover.chip_words(n), t.fb, 13, t.bg.fill2 if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [8, 4, 8, 4] if compact else [10, 4, 10, 4])
	c.name = "CoverChip"
	c.tooltip_text = "Half cover is +2 to AC and DEX saves, three-quarters +5. Tap to change it"
	c.set_meta("n", n)
	K.on_tap(c, func(): fn.call(Cover.next(n)))
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c

# Its walk into reach (_close_in), the DM's cover call going with it.
static func _attack_near(mv, tk: Dictionary, a: Dictionary, state: Dictionary, move := -1) -> Dictionary:
	var held := _cover_dm(mv, tk, state) >= 0
	var near: Dictionary = await _close_in(mv, tk, a, state, move)
	if held:
		var i: int = mv._token_index(str(tk.get("id", "")))
		state["cov_on"] = _cover_key(mv, mv._tokens()[i] if i >= 0 else tk)
	return near

# The target's AC against this attack (an Arrow-Catching Shield's +2 against ranged ones), in ti.
static func _ac_for(ti: Dictionary, am: Dictionary) -> Dictionary:
	if ti.has("ac") and int(am.get("ac_plus", 0)) != 0:
		ti = ti.duplicate()
		ti["ac"] = int(ti.ac) + int(am.ac_plus)
	return ti

# The line under the roll: why (the rules), or the DM's own call.
static func adv_said(am: Dictionary) -> String:
	var r: Dictionary = am.get("rules", {})
	var said := AttackMode.said(r) if not r.is_empty() else ""
	if str(r.get("elusive", "")) != "":  # a rogue 18's (core/class_play.gd)
		said = (str(r.elusive) + ". " + said).strip_edges()
	if str(r.get("sees", "")) != "":
		said = (str(r.sees) + ". " + said).strip_edges()
	if str(r.get("ward", "")) != "":
		said = (str(r.ward) + ". " + said).strip_edges()
	if am.get("dm", false):
		if int(am.mode) == int(r.get("mode", 0)):
			return said
		var rm := int(r.get("mode", 0))
		var why: Array = r.get("adv", []) if rm == 1 else (r.get("dis", []) if rm == -1 else [])
		return "Your call: %s.%s" % [ADV_WORD[int(am.mode)], (" The rules say %s (%s)." % [ADV_WORD[rm], "; ".join(why)]) if rm != 0 else ""]
	if r.get("crit", false):
		said = (said + " " if said != "" else "") + str(r.get("crit_why", "A hit within 5 ft. is a critical hit."))
	return said

# Above the attacks: what the rules say and Normal / Advantage / Disadvantage, set for the DM.
# compact (the turn order's row, narrow): only the switch (and "Back to the rules"); each attack's row
# says its own way and why ("Rolls with disadvantage: an enemy is within 5 ft. of it").
static func _adv_box(mv, tk: Dictionary, st: Dictionary, acts: Array, state: Dictionary, compact := false) -> Control:
	var t: Dictionary = mv.t
	var rolls := []
	for a in acts:
		if a.has("hit"):
			rolls.append([str(a.name), adv_rules(mv, tk, st, a)])
	if rolls.is_empty() or str(tk.get("target", "")) == "":
		return null
	var modes: Array = rolls.map(func(x): return int(x[1].get("mode", 0)))
	var same: bool = modes.all(func(x): return x == modes[0])
	var dm := _adv_dm(tk, state)
	var v := K.VB(6)
	v.name = "AdvBox"
	var r0: Dictionary = rolls[0][1]
	var any: bool = rolls.any(func(x): return not x[1].get("adv", []).is_empty() or not x[1].get("dis", []).is_empty() or x[1].get("crit", false) or str(x[1].get("sees", "")) != "") and not compact
	# The first attack that has cover speaks for the box (each rolls its own: a scimitar in reach has none).
	var cov_r: Dictionary = r0
	for x in rolls:
		if int((x[1].get("cover", {}) as Dictionary).get("n", 0)) > 0:
			cov_r = x[1]
			break
	var cov := cover_n(mv, tk, state, cov_r)
	var cov_why := cover_said(cov, cov_r.get("cover", {}), _cover_dm(mv, tk, state) >= 0)
	any = any or (cov_why != "" and not compact)
	# What stands: "Eri is prone, 4 squares away", then why, by attack when they differ.
	var tc: Array = (r0.get("conds", []) as Array).filter(func(c): return AttackMode.TGT_ADV.has(str(c)) or str(c) in ["Prone", "Invisible", "Dodging"])  # only what changes an attack
	var facts := str(r0.get("who", ""))
	facts += (" is " + ", ".join(tc.map(func(c): return str(c).to_lower()))) if tc.size() else ""
	facts += ", %d square%s away" % [int(r0.get("far", 0)), "" if int(r0.get("far", 0)) == 1 else "s"]
	if any:
		v.add_child(K.L(facts, t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		if same:
			var why := adv_said({"mode": modes[0], "rules": r0})
			if why != "":
				v.add_child(K.L(why, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		else:
			for x in rolls:
				var w: Dictionary = x[1]
				var reasons: Array = w.adv if int(w.mode) == 1 else (w.dis if int(w.mode) == -1 else [])
				v.add_child(K.L("%s: %s%s" % [x[0], ADV_WORD[int(w.mode)], (" (%s)" % "; ".join(reasons)) if reasons.size() else ""], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		if cov_why != "":
			var cl := K.L(cov_why, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
			cl.name = "CoverWhy"
			v.add_child(cl)
	var picked: int = dm if dm != NO_PICK else (modes[0] if same else NO_PICK)
	# The turn order's row is narrow: it wraps instead of widening the list (2026-12-19: it ran
	# under the card beside it). Made one or the other (a row made and then replaced was left behind).
	var chips: Container = HFlowContainer.new()  # the cover chip wraps under the three on a narrow card
	chips.add_theme_constant_override("h_separation", int(6 * K.S))
	chips.add_theme_constant_override("v_separation", int(4 * K.S))
	# One button that says how it rolls and the cover, till it's tapped: then the three, the cover and Less (the user's
	# pick A, 2026-12-28). Gold for advantage, disadvantage or cover. A pick of the three closes it; the cover's taps go round.
	var open: bool = state.get("adv_open", false) == true
	var fold := func(to: bool):
		state["adv_open"] = to
		mv._show_token_bar()
	if not any:
		chips.add_child(K.center_v(K.L("Roll with", t.fb, 12, t.text2)))
	var lit: bool = picked in [1, -1] or cov > 0  # (By the rules: its attacks differ, each row says its own)
	var one := K.P({"fill": Color(t.accent, 0.85) if lit else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.5), "bw": 1.0},
		K.L("%s · %s ›" % [{0: "Normal", 1: "Advantage", -1: "Disadvantage"}.get(picked, "By the rules"), Cover.chip_words(cov).to_lower()], t.fb, 13, t.bg.fill2 if lit else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [8, 4, 8, 4] if compact else [10, 4, 10, 4])
	one.name = "RollWith"
	one.tooltip_text = "Set advantage, disadvantage or cover yourself"
	one.visible = not open
	K.on_tap(one, fold.bind(true))
	one.mouse_filter = Control.MOUSE_FILTER_STOP
	chips.add_child(one)
	# The list's words are short, so the three fit on one row (the user's pick D, 2026-12-20).
	var words: Array = ["Normal", "Adv.", "Disadv."] if compact else ["Normal", "Advantage", "Disadvantage"]
	for m in [0, 1, -1]:
		var on: bool = m == picked
		var c := K.P({"fill": Color(t.accent, 0.85) if on else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.5), "bw": 1.0},
			K.L(words[[0, 1, -1].find(m)], t.fb, 13, t.bg.fill2 if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [8, 4, 8, 4] if compact else [10, 4, 10, 4])
		c.name = "Adv_%d" % m
		c.tooltip_text = ["Normal", "Advantage", "Disadvantage"][[0, 1, -1].find(m)] if compact else ""
		c.set_meta("on", on)
		var mm: int = m
		K.on_tap(c, func():
			state["adv_dm"] = mm
			state["adv_on"] = str(tk.get("target", ""))
			fold.call(false))
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.visible = open
		chips.add_child(c)
	var cc := cover_chip(t, cov, func(n: int):
		state["cov_dm"] = n
		state["cov_on"] = _cover_key(mv, tk)
		mv._show_token_bar(), compact)
	cc.visible = open
	chips.add_child(cc)
	var less := K.P({"fill": Color(t.text, 0.0), "radius": 12}, K.L(MoreFold.word(true), t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [8, 4, 8, 4])
	less.name = "RollWithLess"
	K.on_tap(less, fold.bind(false))
	less.mouse_filter = Control.MOUSE_FILTER_STOP
	less.visible = open
	chips.add_child(less)
	v.add_child(chips)
	# The DM's own call, when it isn't the rules': "Back to the rules".
	if dm != NO_PICK and not (same and dm == modes[0]):
		var back := K.L("Your call. Back to the rules ›", t.fb, 12, t.accent)
		back.name = "AdvBack"
		K.on_tap(back, func():
			state.erase("adv_dm")
			mv._show_token_bar())
		back.mouse_filter = Control.MOUSE_FILTER_STOP
		v.add_child(back)
	var sun := sun_word(mv, st)
	if sun != "":
		var sl := K.L(sun, t.fb, 12, t.accent if any else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		sl.name = "SunWord"
		v.add_child(sl)
	if not any and dm == NO_PICK:
		if sun != "":
			return v
		v.remove_child(chips)
		v.free()
		return chips  # nothing to say: only the switch, plain
	return K.P({"fill": Color(t.accent, 0.1), "radius": 10, "border": Color(t.accent, 0.7), "bw": 1.5}, v, [12, 8, 12, 8])

# Its melee attack on its turn: it walks into reach first (the user, 2026-12-07; map_view
# walk_into_reach, 5e's rules). {lines: shown before the roll, ok: false when it can't reach (Roll
# again rolls anyway: a reach weapon, or the DM's call)}.
# move: squares it may move off its turn first (a legendary Pounce: half its Speed), -1 none.
static func _close_in(mv, tk: Dictionary, a: Dictionary, state: Dictionary, move := -1) -> Dictionary:
	var out := {"lines": [], "ok": true}
	var t: Dictionary = mv.t
	var aim := str(tk.get("target", ""))
	var desc := str(a.get("desc", ""))
	if not (desc.begins_with("Melee") or desc.begins_with("Ranged")) or aim == "":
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
	var who0 := str(toks[j].get("name", ""))
	# A ranged attack (a bandit's crossbow; "Melee or Ranged" past its reach): it can't target one
	# behind a wall or a shut door, every line from its corners to theirs blocked (5e's total cover;
	# a window lets it through). The user, 2026-12-10.
	if desc.begins_with("Ranged") or (desc.begins_with("Melee or Ranged") and far0 > reach):
		var span := func(x: Dictionary) -> Rect2i: return Rect2i(int(x.get("c", 0)), int(x.get("r", 0)), mv._span(x), mv._span(x))
		if not Walls.sees(Walls.sight_walls(mv.current(), "aim"), span.call(tk), span.call(toks[j]), true):
			out.ok = false
			state["blocked"] = str(a.name)
			out.lines.append(["%s is behind a wall (total cover): it can't be targeted. Roll again to roll anyway." % who0, 13, t.accent])
		return out
	# In reach with nothing between them: no wall, window or shut door (the user, 2026-12-10).
	if mv.reaches(tk, toks[j], reach):
		return out
	var who := str(toks[j].get("name", ""))
	# Not its turn (an opportunity attack, or no fight running): it stays put, and the card says so.
	if not mv.is_turn_of(tk) and move < 0:
		var net = TableNet.running(mv.get_tree())
		var why := "it isn't its turn" if net != null and net.in_fight() else "no fight is running (Fight! starts one)"
		var where := ("%s is behind a wall" % who) if far0 <= reach else ("%s is %d squares away" % [who, far0])
		out.lines.append(["%s: it doesn't move, %s." % [where, why], 13, t.accent])
		return out
	var was := Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
	var r: Dictionary = await mv.walk_into_reach(i, j, reach, move)
	if r.has("waiting"):
		# Stopped as it left someone's reach (below, last time): their answer first. Not "blocked":
		# Roll again walks on once they've answered (or after Go on, on the map's note).
		out.ok = false
		out.lines.append(["Waiting for %s: an opportunity attack? Roll again once they've answered." % str(r.waiting), 13, t.accent])
		return out
	if int(r.get("doors", 0)) > 0:
		out.lines.append(["Opens the door." if int(r.doors) == 1 else "Opens %d doors." % int(r.doors), 13, t.text2])
	if r.has("bash"):
		out.lines.append([load("res://ui/door_card.gd").bash_said(r.bash), 13, t.success if r.bash.get("ok") == true else t.danger])
	if int(r.moved) > 0:
		out.lines.append(["Moves %d ft to %s." % [int(r.moved) * ft, who] if r.reached else "Moves %d ft toward %s." % [int(r.moved) * ft, who], 13, t.text2])
		var netf = TableNet.running(mv.get_tree())
		var fear: String = Reminders.fear_said(netf, netf.table_token(str(tk.get("id", ""))), was, false, Callable()) if netf != null and netf.in_fight() else ""
		if fear != "":
			out.lines.append([fear, 13, t.accent])
	if r.has("opp"):
		# It stopped on the last square in their reach, and they're asked (map_view _opp_send).
		out.ok = false
		if int(r.get("left", -1)) >= 0:
			out["left"] = int(r.left)
		var then := ("Then roll %s again: it walks the rest (up to %d ft more). Or drag it yourself." % [str(a.name), int(r.left) * ft]) if int(r.get("left", -1)) > 0 \
			else ("Then roll %s." % str(a.name)) if int(r.get("left", -1)) == 0 else "Roll again once they've answered: it walks on."
		out.lines.append(["Stops as it leaves %s's reach: an opportunity attack? %s" % [str(r.opp), then], 13, t.accent])
		return out
	if r.has("bash"):
		# The bash was its action (a Strength check): no attack this turn, unless the DM says.
		out.ok = false
		state["blocked"] = str(a.name)
		out.lines.append(["Its action went on the door. Roll again to roll anyway.", 13, t.accent])
		return out
	if not r.reached:
		out.ok = false
		state["blocked"] = str(a.name)
		var far := int(r.far)
		var said := ("%s is behind a wall, with no way round this turn." % who) if far >= 0 and far <= reach else ("%s is out of reach this turn (%d squares away)." % [who, far])
		out.lines.append([said + " Roll again to roll anyway.", 13, t.accent])
	return out

# ---------- who it's attacking, and its move: one picker on every screen ----------
# The UI audit #1 + #2 (the user's pick C, 2026-12-20: mockups/shots/app/ui-audit-01-02-monster-turn.jpg):
# who a monster attacks had three pickers in three looks (the turn list's chips, the bar's Attack ▾
# on a phone, the card's "Target: Mira" and its pop-up), and Move three times (the target line, each
# out-of-reach melee row, the Attack ▾ rows). Now the turn list's chips (the user's pick B,
# 2026-12-19) are the one picker, in the list on its turn and on its card otherwise, and under them
# its one move line (move_line).

# Who it can attack: the players (and a player's steed, or a token with no stat block: a friendly
# NPC), nearest first, not one fighting in another room's fight: [{tk, i, far (squares; -1 not on
# the map), out (on the bench)}].
static func targets_for(mv, me: Dictionary) -> Array:
	var toks: Array = mv._tokens()
	var bench: Dictionary = mv._bench()
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var away: Dictionary = net.elsewhere_ids(str(me.get("id", ""))) if net != null else {}  # in another fight
	# A player in no fight isn't one of its targets either (the user's test, 2026-12-20: "of the 3
	# players, only 1 is in combat, the tracker still lists all players").
	var mates: Dictionary = net.fight_mates(str(me.get("id", ""))) if net != null else {}
	var rows := []
	for i in toks.size():
		var tk: Dictionary = toks[i]
		if is_same(tk, me) or away.has(str(tk.get("id", ""))):
			continue
		if not mates.is_empty() and not mates.has(str(tk.get("id", ""))) and (tk.get("me", false) or str(tk.get("owner", "")) != ""):
			continue
		if not tk.get("me", false) and str(tk.get("owner", "")) == "":
			if tk.has("of") and not tk.get("steed", false):
				continue  # a player's summoned weapon (Spiritual Weapon): not a creature (a steed is)
			if not tk.has("of") and not Monsters.of(tk).is_empty():
				continue  # monsters attack players
		rows.append({"tk": tk, "i": i, "far": -1 if bench.has(i) else gap(me, tk, mv), "out": bench.has(i)})
	rows.sort_custom(func(x, y): return (x.far if x.far >= 0 else 9999) < (y.far if y.far >= 0 else 9999))
	return rows

# Aims monster id at token at ("": at nobody), by id (tokens may have moved since); its card is
# built again when it's the one open, then after() (the turn order: built again).
static func aim_at(mv, id: String, at: String, after := Callable()) -> void:
	if mv == null or not is_instance_valid(mv):
		return
	var i: int = mv._token_index(id)
	if i < 0:
		return
	# Its Nobody face is nobody on purpose (a door, someone with no token): its roll then goes at
	# nobody, with no reminder (no_target), till its next turn (map_view's turn start clears it).
	if not mv.card_state.has(id):
		mv.card_state[id] = {"target": "", "lines": [], "typing": -1}
	mv.card_state[id]["nobody"] = at == ""
	mv.aim(i, mv._token_index(at))
	if mv._sel == i:
		mv._show_token_bar()
	mv._canvas.queue_redraw()
	if after.is_valid():
		after.call()

# Its target in a line: "Holt · AC 16 · HP 20/24 · 5 sq away" (or in reach, behind a wall, not on the
# map); "" with nobody. AC and hit points from the player's sheet, or a steed's own.
static func target_line_text(mv, me: Dictionary) -> String:
	var now := str(me.get("target", ""))
	for r in targets_for(mv, me):
		var tk: Dictionary = r.tk
		if str(tk.get("id", "")) != now or now == "":
			continue
		var reach := reach_squares(Monsters.of(me))
		var near: bool = r.far >= 0 and r.far <= reach and mv.reaches(me, tk, reach)
		var bits := [str(tk.get("name", ""))]
		var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
		var dev: String = (TableNet.device_id() if net != null else "") if tk.get("me", false) else str(tk.get("owner", ""))
		var info: Dictionary = target_info_for(mv, dev)
		if info.is_empty() and tk.has("ac") and tk.has("hp"):
			info = {"ac": int(tk.ac), "hp": int(tk.hp), "hp_max": int(tk.get("hp_max", tk.hp))}
		if not info.is_empty():
			bits.append("AC %d" % int(info.ac))
			bits.append("HP %d/%d" % [int(info.hp), int(info.hp_max)])
		var hid := hidden_from(mv, me, tk)
		if hid.n > 0:
			bits.append(("hidden %d · its Perception %d" if hid.lost else "hidden %d, but its Perception is %d") % [hid.n, hid.pp])
		bits.append("in reach" if near else ("not on the map" if r.out else ("behind a wall" if r.far >= 0 and r.far <= reach else "%d sq away" % int(r.far))))
		return " · ".join(bits)
	return ""

# A player who's hidden (core/hide.gd), for this monster: {n: their total (0: not hidden), pp: its passive Perception,
# lost: it doesn't reach them}.
static func hidden_from(mv, me: Dictionary, tk: Dictionary) -> Dictionary:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var n: int = Hide.on_token(tk, net, mv.ch)
	var conds := _fight_conds(net, str(me.get("id", "")))
	return {"n": n, "pp": Hide.passive(me, conds), "lost": Hide.from(n, me, conds)}

# What finds a hidden creature without looking for it: a player's passive Perception, or another creature's.
static func _pp(net, x: Dictionary) -> int:
	var dev := str(net.my_id()) if x.get("me", false) else str(x.get("owner", ""))
	return Hide.passive_of(net.sheet_for(dev)) if dev != "" and not x.has("of") else Hide.passive(x, _fight_conds(net, str(x.get("id", ""))))

# tk is hidden, and x doesn't notice it.
static func unnoticed(net, tk: Dictionary, x: Dictionary) -> bool:
	var n := Hide.creature(_fight_conds(net, str(tk.get("id", ""))))
	return n > 0 and _pp(net, x) < n

static func _hidden_op(net, id: String, n: int, on: bool) -> void:
	net.fight_op({"op": "cond", "id": id, "n": Hide.CREATURE + str(n), "on": on, "left": -1, "secret": true, "quiet": true})

# "Noticed by Holt", "Nobody notices it": the players on the map, by their passive Perception.
static func noticed_said(mv, net, tk: Dictionary) -> String:
	var all := targets_for(mv, tk).filter(func(r): return not r.out)
	var by := all.filter(func(r): return not unnoticed(net, tk, r.tk)).map(func(r): return str(r.tk.get("name", "?")))
	if all.is_empty():
		return ""
	return "Nobody notices it" if by.is_empty() else ("Noticed by all" if by.size() == all.size() and by.size() > 1 else "Noticed by " + (" and ".join(by) if by.size() < 3 else "%d of %d" % [by.size(), all.size()]))

# The players who seem to see it where it stands, by the map: no wall between, not three-quarters cover, not in the dark
# (as core/hide.gd seen_by, the other way round). Only a word: the DM knows the crates and curtains.
static func _seen_there(mv, tk: Dictionary) -> Array:
	if Hide.in_dark(mv.current(), mv._tokens(), tk):
		return []
	var walls: Array = Walls.sight_walls(mv.current(), "aim")
	return targets_for(mv, tk).filter(func(r): return not r.out and not TargetPick.walled(walls, r.tk, tk, true) \
		and int(TargetPick.cover_of(mv.get_tree(), str(r.tk.get("id", "")), str(tk.get("id", ""))).get("n", 0)) < 5).map(func(r): return str(r.tk.get("name", "?")))

# Hide: its Stealth, rolled and kept (core/hide.gd creature); hidden already, a tap ends it. 2024 asks 15 or more, 2014
# only each one's passive Perception. The players are told nothing: their map shows its token till the DM's eye hides it.
static func hide_it(mv, id: String, after := Callable()) -> void:
	var i: int = mv._token_index(id)
	var net = TableNet.running(mv.get_tree())
	if i < 0 or net == null:
		return
	var me: Dictionary = mv._tokens()[i]
	var conds := _fight_conds(net, id)
	var now := Hide.creature(conds)
	if now > 0:
		_hidden_op(net, id, now, false)
	else:
		var c := Checks.of("hide")
		var r := Checks.roll_monster(me, c, int(c.dc) if str(me.get("ed", Monsters.table_year())) == "2024" else 1, -1, conds)
		var by := MonsterNames.short(str(me.get("name", "It")))
		var n := int(r.total)
		var dc := ", DC %d" % int(r.dc) if int(r.dc) > 1 else ""
		net.log_put({"k": "check", "who": str(me.get("name", "It")), "art": str(me.get("art", "")), "what": "Hide", "total": n, "dc": int(r.dc), "ok": r.ok == true, "call": r.ok == true, "said": str(c.ok if r.ok else c.fail),
			"cost": "bonus" if Hide.bonus_of(Monsters.of(me)) != "" else "action", "dm_only": true, "at": Time.get_unix_time_from_system(), "rolls": [load("res://ui/combat_log.gd").d20("Stealth", int(r.d), n, "DC %d" % int(r.dc) if dc != "" else "", false, true)]})
		if r.ok:
			_hidden_op(net, id, n, true)
		var why := (" " + str(r.why)) if str(r.why) != "" else ""
		var there := _seen_there(mv, me)
		var seen := " By the map, %s can see it there: your call." % (" and ".join(there) if there.size() < 3 else "%d of them" % there.size()) if there.size() else ""
		mv.map_note(("%s hides: Stealth %d%s.%s %s.%s" % [by, n, dc, why, noticed_said(mv, net, me), seen]) if r.ok else "%s isn't hidden: Stealth %d%s.%s" % [by, n, dc, why],
			(func():
				_hidden_op(net, id, n, false)
				if after.is_valid():
					after.call()) if r.ok else Callable(), 8.0)
	if after.is_valid():
		after.call()

# Search, its action: its Perception against the player's Stealth total; the DM picks what comes of it, the dice's
# answer ticked, as for a door it bashes. Found: their device ends the hiding.
static func search_for(mv, id: String, at: String, after := Callable()) -> void:
	var i: int = mv._token_index(id)
	var j: int = mv._token_index(at)
	if i < 0 or j < 0:
		return
	var me: Dictionary = mv._tokens()[i]
	var tk: Dictionary = mv._tokens()[j]
	var net = TableNet.running(mv.get_tree())
	var who := str(tk.get("name", "them"))
	var by := str(me.get("name", "It"))
	var dev := str(net.my_id()) if tk.get("me", false) else str(tk.get("owner", ""))
	var c := Checks.of("search")
	var r := Checks.roll_monster(me, c, Hide.on_token(tk, net, mv.ch), -1, _fight_conds(net, id))
	var ok: bool = await load("res://ui/door_card.gd").dm_search(mv, me, who, r, (mv._token_pos(i, me, {}) + Vector2(24, -30) * K.S) / K.S)
	if not is_instance_valid(mv) or not is_instance_valid(net):
		return
	var said := Checks.on_name(str(c.ok if ok else c.fail), who)
	net.log_put({"k": "check", "who": by, "art": str(me.get("art", "")), "what": "Search for %s" % who, "total": int(r.total), "dc": int(r.dc), "ok": r.ok == true, "call": ok, "said": said,
		"cost": "action", "dm_only": true, "at": Time.get_unix_time_from_system(), "rolls": [load("res://ui/combat_log.gd").d20("Perception", int(r.d), int(r.total), "DC %d" % int(r.dc), false, true)]})
	if ok:
		net.found_hid(dev, by)
	mv.map_note("%s (%d vs %d). Its action is used." % [said.replace("It ", by + " "), int(r.total), int(r.dc)], (func(): net.found_hid(dev, by, true)) if ok else Callable(), 8.0)
	if after.is_valid():
		after.call()

# A hold on a face in who it's attacking says whose it is, for two seconds, above it (its tooltip
# on a laptop; a phone has no hover).
static func face_tip(chip: Control, t: Dictionary) -> void:
	for old in chip.get_children():
		if str(old.name) == "FaceTip":
			old.queue_free()
	var tip := K.P({"fill": t.bg.fill, "radius": 8, "border": Color(t.text2, 0.5), "bw": 1.0}, K.L(chip.tooltip_text, t.fb, 12, t.text), [8, 4, 8, 4])
	tip.name = "FaceTip"
	tip.top_level = true
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(tip)
	var place := func():
		if not is_instance_valid(tip) or not is_instance_valid(chip):
			return
		tip.reset_size()
		var at := chip.global_position + Vector2(chip.size.x / 2.0 - tip.size.x / 2.0, -tip.size.y - 4 * K.S)
		var vr := chip.get_viewport_rect().size
		tip.global_position = Vector2(clampf(at.x, 0, maxf(0, vr.x - tip.size.x)), maxf(0, at.y))
	place.call_deferred()
	chip.get_tree().create_timer(2.0).timeout.connect(func():
		if is_instance_valid(tip):
			tip.queue_free())

# Who it's attacking: the players as their tokens' faces, nearest first (in reach in a thin gold ring,
# the one it's attacking in a gold ring on a glow), then Nobody, then any not on the map (faded); under them, the one picked: AC, hit
# points and how far. Kept from turn to turn (its token's target). after(): once one is picked.
# The box's meta "line": the line's Label (map_view._net_sheets_changed: its HP after a hit).
static func target_chips(mv, me: Dictionary, after: Callable) -> Control:
	var t: Dictionary = mv.t
	var reach := reach_squares(Monsters.of(me))
	var now := str(me.get("target", ""))
	var id := str(me.get("id", ""))
	var rows := targets_for(mv, me)
	var flow := K.flow()
	flow.name = "TargetChips"
	var none_at := -1
	var lost := []  # those it can't find: [id, name, their total]
	for pass_out in [false, true]:
		for r in rows:
			if r.out != pass_out:
				continue
			if pass_out and none_at < 0:
				none_at = flow.get_child_count()
			var tk: Dictionary = r.tk
			var near: bool = r.far >= 0 and r.far <= reach and mv.reaches(me, tk, reach)
			var cur: bool = str(tk.get("id", "")) == now and now != ""
			# Its token's face only (the user, 2026-12-20, pick D of dm-attack-faces-options.jpg: names
			# wrapped to two or three rows): the one picked in a gold ring on a gold glow, one in reach a
			# thin gold ring, one not on the map faded. The line under them names the one picked; a
			# hover (its tooltip) or a hold names any of them.
			var out: bool = r.out
			var hid := hidden_from(mv, me, tk)  # hidden, and its passive Perception doesn't reach them: greyed; a tap is the DM's call
			var dim: bool = out or hid.lost
			if hid.lost and not out:
				lost.append([str(tk.get("id", "")), str(tk.get("name", "them")), hid.n])
			var chip := K.drawn(Vector2(32, 32), func(c: Control):
				var mid := c.size / 2.0
				var rad := 12.0 * K.S
				if cur:
					c.draw_circle(mid, rad + 4 * K.S, Color(t.accent, 0.3))
					c.draw_arc(mid, rad + 3 * K.S, 0, TAU, 40, t.accent, 2.5 * K.S, true)
				else:
					c.draw_arc(mid, rad + 2.5 * K.S, 0, TAU, 40, t.accent if near else Color(t.text2, 0.35), (1.5 if near else 1.0) * K.S, true)
				mv._draw_token(c, tk, mid, rad, false, 0.4 if dim else 1.0))
			chip.name = "Target_" + str(tk.get("name", ""))
			chip.set_meta("near", near)
			chip.set_meta("cur", cur)
			chip.tooltip_text = "%s · %s" % [str(tk.get("name", "")), "in reach" if near else ("not on the map" if out else ("behind a wall" if r.far >= 0 and r.far <= reach else "%d squares away" % r.far))]
			if hid.n > 0:
				chip.tooltip_text += (" · hidden %d: it can't find them (Perception %d)" if hid.lost else " · hidden %d: it notices them (Perception %d)") % [hid.n, hid.pp]
			chip.set_meta("dim", dim)
			var at := str(tk.get("id", ""))
			K.on_tap(chip, func(): aim_at(mv, id, at, after))
			K.on_hold(chip, func(): face_tip(chip, t))
			chip.mouse_filter = Control.MOUSE_FILTER_STOP
			flow.add_child(chip)
	var nobody := K.drawn(Vector2(32, 32), func(c: Control):
		var mid := c.size / 2.0
		var rad := 13.0 * K.S
		if now == "":
			c.draw_circle(mid, rad, Color(t.text2, 0.18))
		c.draw_arc(mid, rad, 0, TAU, 40, Color(t.text2, 0.7 if now == "" else 0.45), (2.0 if now == "" else 1.0) * K.S, true)
		var k := rad * 0.55
		c.draw_line(mid + Vector2(-k, k), mid + Vector2(k, -k), t.text2, 1.5 * K.S, true))
	nobody.name = "Target_Nobody"
	nobody.tooltip_text = "Nobody"
	K.on_tap(nobody, func(): aim_at(mv, id, "", after))
	K.on_hold(nobody, func(): face_tip(nobody, t))
	nobody.mouse_filter = Control.MOUSE_FILTER_STOP
	flow.add_child(nobody)
	if none_at >= 0:
		flow.move_child(nobody, none_at)  # before the ones not on the map
	var v := K.VB(4, [flow])
	if rows.is_empty():
		v.add_child(K.L("No players on the map.", t.fb, 12, t.text2))
	var said := target_line_text(mv, me)
	if said != "":
		var lbl := K.L(said, t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		lbl.set_meta("redo", target_line_text.bind(mv, me))
		var line := K.HB(6, [K.expand(K.center_v(lbl))])
		line.name = "TargetLine"
		v.add_child(line)
		v.set_meta("line", lbl)
	for x in lost:
		var b := Checks.monster_bonus(Monsters.of(me), Checks.of("search"))
		var go := K.P({"fill": Color(t.accent, 0.08), "radius": 8, "border": Color(t.accent, 0.5), "bw": 1.0},
			K.HB(8, [K.expand(K.L("Search for %s" % x[1], t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})), K.center_v(K.L("its action · %s vs %d" % [signed(b), int(x[2])], t.fb, 12, t.text2))]), [10, 6, 10, 6])
		go.name = "Search_" + str(x[1])
		K.on_tap(go, func(): search_for(mv, id, x[0], after))
		go.mouse_filter = Control.MOUSE_FILTER_STOP
		v.add_child(go)
	return v

# A row's line under More, where the chip's own words (its tooltip) are long: the turn order's list is narrow.
const MORE_SAID := {"Disengage": "No opportunity attacks this turn", "Dodge": "Attacks on it have disadvantage", "DropProne": "Free. Getting up takes half its speed"}

# On its turn, under who it's attacking: its feet left; Move while the one it's attacking is out of
# its reach (it walks next to them round the walls, as far as its feet go: the user, 2026-12-10, "a
# single click for the dm to move the bandit to eri"); Dash and Disengage (the DM's drag is held to
# its squares: the user, 2026-12-11, "the dm can't drag past it"; a goblin's Nimble Escape, or its
# Action; a tap again takes it back; Disengage: no opportunity attacks as it leaves a player's
# reach this turn). after(): once one is tapped (the turn order: built again).
# What fits now and what's switched on stays in view, always in the same order; the rest is under More ›, the last one
# (core/fits.gd, ui/more_fold.gd; the user's pick A, 2026-12-28: "only showing what's applicable, the rest on a fold").
static func move_line(mv, tk: Dictionary, after := Callable()) -> Control:
	if not mv.is_turn_of(tk):
		return null
	var t: Dictionary = mv.t
	var ft := MP.feet(mv.current())
	var turn: Dictionary = mv.monster_turn
	var dashed := int(turn.get("dash", 0)) > 0
	var dis: bool = turn.get("disengage", false) == true
	var id := str(tk.get("id", ""))
	var redraw := func():
		if not is_instance_valid(mv):
			return
		mv._show_token_bar()
		mv._canvas.queue_redraw()
		if after.is_valid():
			after.call()
	var fl := K.flow(6, 4)
	var box := K.VB(5, [fl])
	box.name = "MoveLine"
	var more := []  # More's rows
	# One button: a chip in view when it fits or is on, else a row under More, which closes once one is tapped.
	var put := func(fits: bool, on: bool, n: String, text: String, tip: String, fn: Callable) -> void:
		if not fits and not on:
			more.append(MoreFold.row(n, text, MORE_SAID.get(n, tip.get_slice(". ", 0)), func():
				turn.erase("fold")
				fn.call()))
			return
		var c: Control = mv._chip(K.L(text, t.fb, 12, t.bg.fill2 if on else t.accent), fn, on)
		c.name = n
		c.tooltip_text = tip
		fl.add_child(c)
	var held: String = mv.held_by(tk)
	if held != "":
		var no := K.L("%s: it can't move" % held, t.fb, 12, t.accent)
		no.name = "CantMove"
		fl.add_child(K.center_v(no))
		_stance(mv, tk, put, "Reckless", redraw)
		return box
	var left: int = mv.squares_left(tk)
	var spare: int = mv.spare_squares(tk)
	var feet := K.L("%d of %d ft left" % [spare * ft, mv.allowed_squares(tk) * ft], t.fb, 12, t.text2)
	feet.name = "FeetLeft"
	fl.add_child(K.center_v(feet))
	if mv.slowed_ft(tk) > 0:
		fl.add_child(K.center_v(K.L("Slowed: −%d ft%s" % [mv.slowed_ft(tk), ", Spirit Guardians" if mv.in_spirits(tk) else ""], t.fb, 12, t.accent)))
	# Prone: up for half its speed (both years), before it goes anywhere; a tap again takes it back.
	if mv.is_prone(tk) or turn.has("stood"):
		var up: bool = turn.has("stood") and not mv.is_prone(tk)
		var can: bool = up or spare >= mv.stand_squares(tk)
		var su: Control = mv._chip(K.L("Stood up ✓" if up else "Stand up · %d ft" % mv.stand_feet(tk), t.fb, 12, t.bg.fill2 if can and not up else (t.accent if can else t.text2)), func():
			mv.stand_up(tk, up)
			redraw.call(), can and not up)
		su.name = "StandUp"
		su.tooltip_text = "Take it back" if up else ("Standing up takes half its speed; crawling costs double" if can else "Not enough movement left to stand up")
		fl.add_child(su)
	# Whoever it holds comes along, at more feet for each: Let go first, to walk off alone.
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	for h in load("res://core/reminders.gd").holds(net, Fight.entry(net.fight, id)) if net != null and net.in_fight() else []:
		var lg: Control = mv._chip(K.L("Let go of %s" % str(h.name), t.fb, 12, t.accent), func():
			mv.let_go(h)
			redraw.call(), false)
		lg.name = "LetGo"
		lg.tooltip_text = "No action. While it holds %s, walking off drags them along%s" % [str(h.name), "" if h.light else ", and each foot costs more"]
		fl.add_child(lg)
	var at := str(tk.get("target", ""))
	var j: int = mv._token_index(at)
	if j >= 0 and left > 0 and not mv._bench().has(j) and not mv.reaches(tk, mv._tokens()[j], reach_squares(Monsters.of(tk))):
		var who := str(mv._tokens()[j].get("name", "them"))
		var go: Control = mv._chip(K.L("Move", t.fb, 12, t.bg.fill2), func():
			await walk_to(mv, id, at)
			redraw.call(), true)
		go.name = "Move"
		go.tooltip_text = "%s next to %s, round the walls (%d ft left)" % ["Crawl" if mv.is_prone(tk) else "Walk", who, left * ft]
		fl.add_child(go)
	var st := Monsters.of(tk)
	put.call(true, dashed, "Dash", "Dashed ✓" if dashed else "Dash", "Take the Dash back" if dashed else "Its speed again this turn", func():
		turn["dash"] = 0 if dashed else 1
		redraw.call())
	put.call(Fits.near(net, tk, _against(mv, tk), mv.current(), ft, func(x): return not _down(mv, net, x)).reach, dis, "Disengage", "Disengaged ✓" if dis else "Disengage",
		"Take the Disengage back" if dis else "No opportunity attacks against it this turn", func():
		turn["disengage"] = not dis
		redraw.call())
	if net != null:
		var hid := Hide.creature(_fight_conds(net, id))
		var quick := Hide.bonus_of(st)
		put.call(Fits.sneaks(st), hid > 0, "Hide", "Hidden %d ✓" % hid if hid > 0 else "Hide",
			"Not hidden any more" if hid > 0 else "Rolls its Stealth: %s. Its next attack has advantage on whoever doesn't notice it" % ("a bonus action (%s)" % quick if quick != "" else "its action"),
			func(): hide_it(mv, id, redraw))
		var by := noticed_said(mv, net, tk) if hid > 0 else ""
		if by != "":
			var nl := K.L(by, t.fb, 12, t.text2)
			nl.name = "NoticedBy"
			fl.add_child(K.center_v(nl))
	_stance(mv, tk, put, "Dodging", redraw)
	_stance(mv, tk, put, "Reckless", redraw)
	# Down by choice (map_view.gd drop_prone); a tap again, before it moves on, takes it back.
	var fell: bool = mv.is_prone(tk) and int(turn.get("dropped", -1)) == int(turn.get("moved", 0))
	if fell or (not mv.is_prone(tk) and not "Prone" in load("res://ui/hit_card.gd")._immune_to(st) and (mv.allowed_squares(tk) > 0 or str(tk.get("ed", Monsters.table_year())) != "2024")):
		put.call(false, fell, "DropProne", "Dropped prone ✓" if fell else "Drop prone", "Take it back" if fell else "No action and no movement. Getting up again takes half its speed", func():
			mv.drop_prone(tk, fell)
			redraw.call())
	# Climbing or swimming, both years: each foot costs one more, or its own speed for it is what counts.
	var here := Fits.ways(mv.current())
	for w in ["climb", "swim"] if not mv.is_prone(tk) else []:
		var on: bool = mv.way_of(tk) == w
		put.call(here, on, w.capitalize(), w.capitalize() + (" ✓" if on else ""), ("Its %s speed: %d ft" % [w, mv.way_ft(tk, w)]) if mv.way_ft(tk, w) > 0 else "Each foot costs it one more", func():
			turn["way"] = "" if on else w
			redraw.call())
	more.append(MoreFold.row("WaysHere", "Water or climbing here", "Shows Climb and Swim to everyone", func():
		if here:
			mv.current().erase("ways")
		else:
			mv.current()["ways"] = true
		turn.erase("fold")
		mv.walls_saved()  # with the map, and to every screen
		redraw.call(), {"on": here}))
	var open: bool = turn.get("fold", false) == true
	var mc: Control = mv._chip(K.L(MoreFold.word(open), t.fb, 12, t.text2), func():
		turn["fold"] = not open
		redraw.call())
	mc.name = "MoreChip"
	fl.add_child(mc)
	box.add_child(MoreFold.list(t, more, open))
	return box

# Those on the other side of this one's fight, on this map: whose reach it may be leaving.
static func _against(mv, tk: Dictionary) -> Array:
	var bench: Dictionary = mv._bench()
	var them := "foes" if _side(mv, tk) == "party" else "party"
	var out := []
	var toks: Array = mv._tokens()
	for i in toks.size():
		if not is_same(toks[i], tk) and not bench.has(i) and _side(mv, toks[i]) == them:
			out.append(toks[i])
	return out

# A chip that lasts till its next turn starts (core/fight.gd _begins). Dodge: attacks on it have disadvantage and its
# DEX saves advantage (core/attack_mode.gd, core/save_edge.gd). 2014's Reckless, for one with the trait: its melee
# attacks this turn, and every attack on it.
# put: move_line's. Dodge is rare for a monster: under More until it's on.
static func _stance(mv, tk: Dictionary, put: Callable, n: String, redraw: Callable) -> void:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or (n == "Reckless" and not Monsters.has_trait(Monsters.of(tk), "Reckless")):
		return
	var on: bool = n in _fight_conds(net, str(tk.get("id", "")))
	var word := "Dodge" if n == "Dodging" else n
	put.call(n == "Reckless", on, word, (n + " ✓") if on else word,
		"Take it back" if on else ("Attacks on it have disadvantage and its DEX saves advantage, until its next turn" if n == "Dodging" else "Advantage on its melee attacks this turn; attacks on it have advantage until its next turn"), func():
		net.fight_op({"op": "cond", "id": str(tk.get("id", "")), "n": n, "on": not on, "left": -1})
		redraw.call())

# After its roll, on its turn, on its card: "Missed." and Drag it while it has movement left (the
# user, 2026-12-07, "move or end?": the card closes so the DM can drag it; Next › ends the turn).
static func _turn_row(mv, tk: Dictionary, state: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or not mv.is_turn_of(tk) or state.lines.is_empty():
		return null
	var send: Dictionary = state.get("send", {})
	var missed: bool = send.has("roll") and str(send.get("dm_call", "miss" if send.get("miss", false) else "hit")) == "miss"
	var left: int = mv.squares_left(tk) * MP.feet(mv.current())
	# In the turn order's list (turn_shown) the map's beside it, to drag on; End turn › went (the UI
	# audit #2, the user's pick C, 2026-12-20: it sat over Next turn ›, and the bar has Next ›).
	if left <= 0 or turn_shown(mv, tk):
		return null
	var said := "Missed." if missed else ("Sent." if state.has("sent") else "")
	var row := K.HB(6)
	if said != "":
		row.add_child(K.center_v(K.L(said, t.fb, 13, t.text2)))
	# The card covers the map (a phone): it closes, to drag it (not "Move": that walks it).
	var drag: Control = mv._chip(K.L("Drag it (%d ft left)" % left, t.fb, 13, t.accent), func():
		mv._sel = -1
		mv._show_token_bar()
		mv._canvas.queue_redraw())
	drag.name = "DragIt"
	drag.tooltip_text = "Close the card to drag it on the map"
	row.add_child(drag)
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
static func _typed(mv, st: Dictionary, a: Dictionary, state: Dictionary, tk := {}) -> Control:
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
	var d4: LineEdit = null
	var crit_hint := K.L("", t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var am := adv_for(mv, tk, st, a, state) if a.has("hit") and not tk.is_empty() else {"mode": 0}
	ti = _ac_for(ti, am)
	if a.has("hit"):
		d20 = box.call("d20")
		if int(am.mode) != 0:
			v.add_child(K.L("Roll two d20s and type the %s. %s" % ["higher" if int(am.mode) == 1 else "lower", adv_said(am)], t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		v.add_child(K.HB(8, [K.center_v(K.L("d20", t.fb, 14, t.text)), d20, K.center_v(hit_out)]))
		if am.get("bane", false):  # its d4 too; left empty, the app rolls it
			d4 = box.call("d4")
			d4.name = "BaneDie"
			v.add_child(K.HB(8, [K.center_v(K.L("d4 off for Bane", t.fb, 14, t.text)), d4]))
		var upd := func(_x: String):
			var x := d20.text
			var n := x.to_int()
			var tired := int(am.get("tired", 0))  # 2024's Exhaustion
			var off := (clampi(d4.text.to_int(), 0, 4) if d4 != null else 0) + tired
			hit_out.text = ("%s%s = %d%s" % [signed(int(a.hit)).replace("+", "+ ").replace("−", "− "), SaveEdge.less_said(off, tired), n + int(a.hit) - off,
				versus(n, n + int(a.hit) - off, ti.get("ac")) if d4 == null or off > tired or n in [1, 20] else ", less the d4"]) if x.strip_edges() != "" else ""
			var dice := " and ".join(dmg_now(mv, tk, st, a, state, int(am.mode)).map(func(dm): return "%dd%d" % [split(str(dm.dice))[0] * 2, split(str(dm.dice))[1]]))
			var auto_c: bool = am.get("crit", false) and n > 1 and ti.has("ac") and n + int(a.hit) - off >= int(ti.ac)
			crit_hint.text = ("A 20: roll %s for the damage." % dice) if n == 20 else (("A hit within 5 ft. of a paralyzed or unconscious creature is a critical hit: roll %s for the damage." % dice) if auto_c else "")
			if (n == 20 or auto_c) and str(am.get("no_crit", "")) != "":
				crit_hint.text = "%s: a normal hit, not a critical one (the dice once)." % am.no_crit
		d20.text_changed.connect(upd)
		if d4 != null:
			d4.text_changed.connect(upd)
	var dmg_boxes := []
	for dmg in dmg_now(mv, tk, st, a, state, int(am.mode)):
		var sp := split(str(dmg.dice))
		var e: LineEdit = box.call("%dd%d" % [sp[0], sp[1]])
		dmg_boxes.append([e, sp[2], str(dmg.type)])
		var out := K.L("", t.fb, 14, t.text)
		var bonus: int = sp[2]
		e.text_changed.connect(func(x: String):
			out.text = ("%s = %d %s" % [signed(bonus).replace("+", "+ ").replace("−", "− "), x.to_int() + bonus, dmg.type]) if x.strip_edges() != "" else "")
		v.add_child(K.HB(8, [K.center_v(K.L("%dd%d%s" % [sp[0], sp[1], (" (%s)" % dmg.why) if str(dmg.why) != "" else ""], t.fb, 14, t.text)), e, K.center_v(out)]))
	# A charge (the 2024 boar's Gore): a box for its die too, used if it charged (_charge_set); left
	# empty, the app rolls it.
	var ch := charge_rider(st, a)
	if ch.is_empty():
		state["mode"] = int(am.mode)
		ch = trait_rider(mv, tk, st, a, state, int(am.mode))
	var ch_box: LineEdit = null
	if not ch.is_empty() and split(str(ch.get("dice", "")))[0] > 0:
		var csp := split(str(ch.dice))
		ch_box = box.call("%dd%d" % [csp[0], csp[1]])
		ch_box.name = "ChargeDie"
		v.add_child(K.HB(8, [K.center_v(K.L(("%dd%d (" + str(ch.name) + ")" if ch.has("name") else "%dd%d if it charged") % [csp[0], csp[1]], t.fb, 14, t.text)), ch_box]))
	v.add_child(crit_hint)
	# Done: the typed roll becomes the result, with Send for a player (the same as Roll).
	v.add_child(K.HB(0, [mv._chip(K.L("Done ›", t.fb, 13, t.bg.fill2), func():
		_park_unsent(mv, tk, state)
		state["done_was"] = done_n(mv)
		if not a.has("hit"):
			shown(mv, tk, "act", a)
			if a.get("spell", false) != true:
				count_trade(mv, tk, st, a)
		var lines: Array = state.get("pre", []) + [["%s%s (your dice)" % [str(a.name), (" → " + str(state.target)) if str(state.target) != "" else ""], 12, t.text2]]
		state.erase("pre")
		var tot := 0
		var crit := false
		var miss := false
		var rolls := []  # the roll log (ui/combat_log.gd): the DM's own dice, theirs to see
		state.erase("log_id")
		if d20 != null and d20.text.strip_edges() != "":
			var n := d20.text.to_int()
			_roll_used(mv, tk, am)  # (a Help or a Sap: the DM's own dice left them for the next roll too)
			if d4 != null and d4.text.to_int() in [1, 2, 3, 4]:
				am["d4"] = d4.text.to_int()
			var bane := SaveEdge.less(am)
			tot = n + int(a.hit) - bane
			crit = n == 20
			state["nat20"] = crit
			miss = n == 1 or (not crit and ti.has("ac") and tot < int(ti.ac))
			var auto: bool = not miss and not crit and am.get("crit", false)
			crit = crit or auto
			if crit and str(am.get("no_crit", "")) != "":
				crit = false  # Adamantine armour: a critical hit becomes a normal hit
				auto = false
				lines.append(["%s: a normal hit, not a critical one" % am.no_crit, 12, t.text2])
			var word := hit_word(t, n, tot, ti.get("ac"), crit, miss, str(state.target))
			if not word.is_empty():
				lines.append(word)
				lines.append(["Hit: d20 (%d%s) %s = %d" % [n, (", " + ADV_WORD[int(am.mode)]) if int(am.mode) != 0 else "", signed(int(a.hit)).replace("+", "+ ").replace("−", "− ") + SaveEdge.less_said(bane, int(am.get("tired", 0))), tot], 13, t.text2])
			else:
				lines.append(["Hit: d20 (%d%s) %s = %d%s" % [n, (", " + ADV_WORD[int(am.mode)]) if int(am.mode) != 0 else "", signed(int(a.hit)).replace("+", "+ ").replace("−", "− ") + SaveEdge.less_said(bane, int(am.get("tired", 0))), tot,
					"  critical!" if auto else versus(n, tot, ti.get("ac"))], 15, t.accent if crit else t.text])
			count_attack(mv, tk, a, str(state.target), word)
			rolls.append(CombatLog.roll("to hit", "d20 (%d%s, the DM's dice) %s = %d" % [n, (", " + ADV_WORD[int(am.mode)]) if int(am.mode) != 0 else "", signed(int(a.hit)).replace("+", "+ ").replace("−", "− ") + SaveEdge.less_said(bane, int(am.get("tired", 0))), tot],
				_ac_said(ti, int(am.get("cover", 0))), false, true))
			if int(am.get("cover", 0)) > 0:
				lines.append([cover_said(int(am.cover), (am.rules as Dictionary).get("cover", {}), am.get("cover_dm", false) == true), 12, t.text2])
			state["fx_later"] = not (ti.has("ac") or miss or crit)
			if not state.fx_later:
				monster_fx(mv, tk, a, "miss" if miss else "hit", crit, n == 1)
			if adv_said(am) != "":
				lines.append([adv_said(am), 12, t.text2])
		var goes := save_with(mv, state, a) if a.has("hit") and tot > 0 else _goes_of(a)
		var rec: Dictionary = MonsterSaves.read(a) if not a.has("hit") else {}
		if not rec.is_empty():
			lines.append_array(_power_lines(t, rec))
		var grab := _grab_lines(mv, tk, state, goes, miss)
		if a.has("hit") and tot > 0 and not miss and goes.is_empty() and grab.is_empty() and dc_line(a) != "":
			lines.append([dc_line(a), 13, t.text])
		var total := 0
		var by := {}
		for b in dmg_boxes:
			if (b[0] as LineEdit).text.strip_edges() != "":
				var bn: int = (b[0] as LineEdit).text.to_int() + int(b[1])
				total += bn
				by[str(b[2])] = int(by.get(str(b[2]), 0)) + bn
		var low := _less_dmg(mv, tk, st, a, by) if total > 0 else ""
		if low != "":
			total = Play.parts_sum(by.values().map(func(n): return {"n": n}))
			lines.append([low, 13, t.text2])
		var types := types_said(by)
		if total > 0:
			lines.append(["Damage: %d %s" % [total, types], 15, t.text])
			if miss and a.get("splash", false):
				lines.append(["A miss splashes for half of it: %d" % int(hit_dmg({"dmg": total, "by": by}, true).dmg), 13, t.text])
			rolls.append(CombatLog.roll("damage", "%d %s (the DM's dice)" % [total, types], "", false, true))
		if not miss:
			lines.append_array(save_lines(t, goes, str(state.target), rolls, "the app's dice"))
		lines.append_array(grab)
		state.lines = lines
		DmCast.its_answer(state, a)
		state.typing = -1
		state.erase("sent")
		state.erase("send")
		state.erase("goes_sent")
		state.erase("also_sent")
		state.erase("asked")
		if total > 0 or not goes.is_empty():
			state["send"] = {"attack": str(a.name), "dmg": total, "type": types, "by": by, "dc": a.has("dc"), "crit": crit, "ac": int(ti.get("ac", 0)),
				"magic": magic_hits(st) or a.get("spell", false) == true, "kind": attack_kind(a), "spell_hit": spell_hit(a, by)}
			if a.has("dc"):
				state.send["half"] = saves_half(a)
			_spell_put(state.send, a, goes, tk)
			_power_put(state.send, a, rec)
			if tot > 0:
				state.send["roll"] = tot
				state.send["nat20"] = state.nat20
				state.send["miss"] = miss
				if int(am.get("cover", 0)) > 0:
					state.send["cover"] = int(am.cover)
				if not goes.is_empty():
					state.send["goes"] = goes.merged({"from_id": str(tk.get("id", ""))})
			state.send["rolls"] = rolls
			_send_to_now(tk, state, state.send, mv)
		if tot > 0 and miss:
			miss_line(mv, tk, state, str(a.name), rolls)
		if dmg_boxes.size():
			state["first_dmg"] = (dmg_boxes[0][0] as LineEdit).text.to_int() + int(dmg_boxes[0][1])
		_charge_after(mv, tk, st, a, state, ch_box.text.to_int() if ch_box != null and ch_box.text.strip_edges() != "" else 0)
		mv._show_token_bar(), true), K.expand(K.gap(0))]))
	return v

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
	# Whole numbers as such: JSON's numbers come in as floats ("19.0").
	var n := func(x) -> String: return str(int(x)) if (x is float and x == floorf(x)) else str(x)
	line.call("Armor Class", n.call(st.get("ac", "")))
	if st.has("init"):  # 2024's stat blocks give it, with its score: "+12 (22)"
		line.call("Initiative", "%s (%d)" % [signed(int(st.init)), 10 + int(st.init)])
	line.call("Hit Points", "%s (%s)" % [n.call(st.get("hp", "")), st.get("hp_roll", "")])
	line.call("Speed", str(st.get("speed", "")))
	var ab: Array = st.get("abilities", [])
	if ab.size() == 6:
		var names := ["STR", "DEX", "CON", "INT", "WIS", "CHA"]
		line.call("", "   ".join(range(6).map(func(i): return "%s %d (%s)" % [names[i], int(ab[i]), mod(ab[i])])))
	for k in [["Saving Throws", "saves"], ["Skills", "skills"], ["Vulnerable", "vulnerable"], ["Resistant", "resist"], ["Immune", "immune"],
			["Condition immunities", "cond_immune"], ["Gear", "gear"], ["Senses", "senses"], ["Languages", "languages"]]:
		line.call(k[0], str(st.get(k[1], "")))
	line.call("Challenge", "%s (%s XP)" % [cr_text(st.get("cr", 0)), _thousands(int(st.get("xp", 0)))])
	for sec in [["", "traits"], ["ACTIONS", "actions"], ["BONUS ACTIONS", "bonus"], ["REACTIONS", "reactions"], ["LEGENDARY ACTIONS", "legendary"]]:
		var list = st.get(sec[1], [])
		if not (list is Array) or list.is_empty():
			continue
		if sec[0] != "":
			v.add_child(K.L(sec[0] + (" (%s)" % Monsters.leg_uses_text(st) if sec[1] == "legendary" else ""), t.fb, 11, t.accent))
		for a in list:
			v.add_child(K.L("%s. %s" % [a.get("name", ""), a.get("desc", "")], t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("SRD %s, CC-BY-4.0" % ("5.2" if str(st.get("ed", "")) == "2024" else "5.1"), t.fb, 10, t.text2))
	mv._pop(v, Vector2(12, 52))
