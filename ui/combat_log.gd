# The combat history: a drawer from the map's right edge, opened by History in the top bar
# (mockups/shots/app/combat-history-options.png, option 1). Everyone at the table sees it (the
# user, 2026-12-07: "good point on everyone seeing the combat history"); only the DM has Undo.
# Newest first. The host keeps the list (core/table_net.gd combat_log) and passes each line on.
extends RefCounted

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const Moments := preload("res://ui/moments.gd")
const Naturals := preload("res://core/naturals.gd")
const Hurt := preload("res://core/hurt.gd")

static func toggle(mv) -> void:
	var have = mv.get_node_or_null("CombatLog")
	if have != null:
		have.name = "CombatLogClosing"  # the bar, rebuilt now, sees it closed
		have.queue_free()
		return
	var net = TableNet.running(mv.get_tree())
	if net == null:
		return
	if mv.get_node_or_null("RewardsLog") != null:
		load("res://ui/rewards_log.gd").toggle(mv)  # one drawer at a time
	if mv.get_node_or_null("LootPage") != null:
		load("res://ui/loot_page.gd").toggle(mv)  # the loot tables too: one page at a time
	if mv.get_node_or_null("DisplayPage") != null:
		load("res://ui/display_page.gd").toggle(mv)  # nor the table display
	if mv.get_node_or_null("NpcPage") != null:
		load("res://ui/npc_page.gd").toggle(mv)  # and the NPCs
	var t: Dictionary = mv.t
	var dim := Control.new()
	dim.name = "CombatLog"
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := minf(380 * K.S, maxf(280 * K.S, mv.size.x * 0.45))
	var top := 52.0 * K.S
	var inner := K.VB(6)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(inner)
	var card := K.P(t.sheet, sc, [14, 10, 10, 10])
	# From the right edge, or the left when the floating sheet is over the right (tablets).
	var at_x := func() -> float:
		var av: Rect2 = mv.avoid
		return 0.0 if av.size.x > 0 and av.get_center().x > mv.size.x / 2 else mv.size.x - w
	var place := func():
		card.position = Vector2(at_x.call(), top)
		card.size = Vector2(w, mv.drawer_foot(card.position.x, card.position.x + w) - top)
	place.call()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.add_child(card)
	mv.add_child(dim)
	var fill := func(): _fill(mv, inner, net)
	fill.call()
	var on_log := func():
		if is_instance_valid(inner):
			fill.call()
	var on_size := func():
		if is_instance_valid(card):
			place.call()
	net.combat_changed.connect(on_log)
	mv.resized.connect(on_size)
	mv.strip_moved.connect(on_size)
	dim.tree_exiting.connect(func():
		if is_instance_valid(net) and net.combat_changed.is_connected(on_log):
			net.combat_changed.disconnect(on_log)
		for sig in [mv.resized, mv.strip_moved]:
			if sig.is_connected(on_size):
				sig.disconnect(on_size))

static func _fill(mv, v: VBoxContainer, net) -> void:
	var t: Dictionary = mv.t
	for c in v.get_children():
		c.queue_free()
	var close := K.L("✕", t.fb, 16, t.text2)
	K.on_tap(close, func():
		toggle(mv)
		mv._rebuild_bar())
	close.mouse_filter = Control.MOUSE_FILTER_STOP
	# The Rolls switch (the user's pick A + C, 2026-12-11, mockups/shots/app/roll-log-options.jpg):
	# on, each line shows the dice behind it; off, History as it was. Kept on this device.
	var on := rolls_on()
	var sw := K.HB(6, [K.center_v(K.L("Rolls", t.fb, 13, t.text if on else t.text2)), K.center_v(_switch(t, on))])
	sw.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(sw, func():
		set_rolls_on(not on)
		_fill(mv, v, net))
	v.add_child(K.HB(12, [K.expand(K.L("Combat history", t.fh, 19, t.accent)), K.center_v(sw), close]))
	var dm: bool = net.is_dm()
	# Something worth remembering with no line of its own, or any of the latest (ui/moments.gd).
	var now := K.P({"fill": Color(Moments.COL, 0.1), "radius": 11, "border": Color(Moments.COL, 0.55), "bw": 1.0},
		K.HB(8, [K.center_v(K.glyph("hp", Moments.COL, 16, 0.86)), K.expand(K.L("Mark this moment", t.fb, 14, t.text))]), [10, 6, 10, 6])
	now.name = "MarkNow"
	K.on_tap(now, func(): Moments.open(mv.get_tree(), t, net))
	now.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(now)
	if net.combat_log.is_empty():
		v.add_child(K.L("Nothing yet. Hits the DM sends, reactions and monsters going down show here.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var list: Array = net.combat_log.duplicate()
	list.reverse()
	var ids := {}
	for e in list:
		if shown(e, dm):
			ids[str(e.get("id", ""))] = true
	for e in list:
		if not shown(e, dm) or (str(e.get("k", "")) == "mark" and ids.has(str(e.get("of", "")))):
			continue  # (a heart is on its line)
		v.add_child(_row(mv, e, net, dm))
	if dm and net.combat_log.size():
		var clear: Control = mv._chip(K.L("Clear the history (a new fight)", t.fb, 12, t.text2), func(): net.clear_log())
		v.add_child(K.gap(6))
		v.add_child(K.HB(0, [clear, K.expand(K.gap(0))]))

# Whether this device's History has a line for it.
static func shown(e: Dictionary, dm: bool) -> bool:
	if str(e.get("k", "")) == "fx":
		return false  # an effect for the map (a teleport's), not a line
	if e.get("dm_only", false) and not dm:
		return false  # a monster's save or check from the DM's card: the DM rolls in secret
	if str(e.get("k", "")) in ["down", "mark"] and e.get("undone", false):
		return false  # an Undo brought it back up; a heart taken off
	# An area spell still burning on their screen: the line comes when they take it.
	return not (str(e.get("k", "")) == "hit" and e.get("area", false) and not e.has("taken"))

const DICE_COL := Color("#8fb0dc")
const ROLLS_KEY := "history_rolls"

# The dice behind a line (e.rolls: [{t, vs, open, dm}], the user, 2026-12-11: "for each roll (init,
# to hit, attacks, etc.. all honestly) we just add it in to that entry"), as lines:
# "to hit d20 (14) + 5 = 19 vs AC 15". vs (what it was against) only on the DM's screen unless open
# (a player's own AC, a save's DC the DM told); a line with dm (a monster's own dice, its bonuses
# are the DM's to tell) only there.
static func roll_lines(e: Dictionary, dm: bool) -> Array:
	var out := []
	var all: Array = (e.get("rolls", []) if e.get("rolls") is Array else []) + ([e.save_roll] if e.get("save_roll") is Dictionary else [])
	for r in all:
		if not (r is Dictionary) or (r.get("dm", false) == true and not dm):
			continue
		var s := str(r.get("t", "")).strip_edges()
		if s != "" and str(r.get("vs", "")) != "" and (dm or r.get("open", false) == true):
			s += " vs " + str(r.vs)
		if s != "":
			out.append(s)
	return out

# A roll line: what it was ("to hit", "damage") and the dice as the sheet said them.
static func roll(what: String, dice: String, vs := "", open := false, dm := false) -> Dictionary:
	var said := dice.strip_edges().trim_prefix("To hit: ").trim_prefix("Hit: ").replace("  ", ", ")
	var r := {"t": ((what + " ") if what != "" else "") + said}
	if vs != "":
		r["vs"] = vs
	if open:
		r["open"] = true
	if dm:
		r["dm"] = true
	return r

# A d20 roll's line: "d20 (14) + 4 = 18".
static func d20(what: String, d: int, total: int, vs := "", open := false, dm := false) -> Dictionary:
	var b := total - d
	return roll(what, "d20 (%d) %s %d = %d" % [d, "+" if b >= 0 else "−", absi(b), total], vs, open, dm)

# Roll lines from another device, kept to what a line needs (at most 10, each short).
static func clean_rolls(a) -> Array:
	var out := []
	for r in a if a is Array else []:
		if r is Dictionary and str(r.get("t", "")).strip_edges() != "" and out.size() < 10:
			out.append(roll("", str(r.t).substr(0, 140), str(r.get("vs", "")).substr(0, 24), r.get("open", false) == true, r.get("dm", false) == true))
			if int(r.get("d", 0)) >= 1 and int(r.d) <= 20:
				out[-1]["d"] = int(r.d)  # the d20 itself (core/naturals.gd)
	return out

# The to-hit line's "vs AC 15" (the DM's device knows the AC).
static func set_vs(rolls: Array, starts: String, vs: String, open := false) -> void:
	for i in range(rolls.size() - 1, -1, -1):
		if str(rolls[i].get("t", "")).begins_with(starts):
			rolls[i]["vs"] = vs
			if open:
				rolls[i]["open"] = true
			return

static func rolls_on() -> bool:
	return load("res://ui/dm_dock.gd").pref(ROLLS_KEY, "1") == "1"

static func set_rolls_on(on: bool) -> void:
	load("res://ui/dm_dock.gd").set_pref(ROLLS_KEY, "1" if on else "0")

static func _switch(t: Dictionary, on: bool) -> Control:
	return K.drawn(Vector2(34, 18), func(c: Control):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(t.accent, 0.85) if on else Color(t.text2, 0.3)
		sb.set_corner_radius_all(int(9 * K.S))
		c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
		c.draw_circle(Vector2(c.size.x - c.size.y / 2 if on else c.size.y / 2, c.size.y / 2), c.size.y / 2 - 3 * K.S, Color.WHITE))

# A line of the history in words: [title, the line under it, its colour]. The DM's wizard reads
# the same words (core/dm_tools.gd table_text).
# dm: the DM's screen (a check's DC shows only there, and a creature's hit points: the user on game
# night, 2026-12-18, "these values should not be player visible").
# hurt: the house rule: Bloodied and Barely standing, for everyone (core/hurt.gd).
static func words(e: Dictionary, t: Dictionary, dm := false, hurt := false) -> Array:
	var title := ""
	var sub := ""
	var col: Color = t.danger
	match str(e.get("k", "")):
		"hit":
			title = "%s → %s" % [str(e.get("from", "?")), str(e.get("to", "?"))]
			if e.get("own", false):
				title = "%s: damage on their sheet" % str(e.get("to", "?"))  # the HP pad (core/table_net.gd hurt_said)
			var n := int(e.get("taken", e.get("dmg", 0)))
			sub = ("%d %s" % [n, str(e.get("type", ""))]).strip_edges()
			if n <= 0 and e.get("dm_away", false):
				sub = "an attack" if str(e.get("note", "")) == "" else "a spell"  # (Hold Person: no damage to tell of)
			if e.get("dies", false) == true and not e.get("undone", false):
				sub = "it dies"  # Power Word Kill, Divine Word (ui/hit_card.gd _by_hp)
			if e.get("save_only", false):
				# The DM's call for a save with nothing to take: made it or failed, and the roll.
				sub = ("made the save" if e.get("saved", false) else "failed the save") if e.has("taken") else ("%s save, DC %d" % [str(e.get("save_ab", "")).to_upper(), int(e.get("dc", 0))] if dm or not e.get("hide_dc", false) else "%s save" % str(e.get("save_ab", "")).to_upper())
				col = t.success if e.get("saved", false) else t.accent
				if str(e.get("note", "")) != "":
					sub += " (%s)" % e.note
				if not e.has("taken"):
					sub += " · as their turn starts" if e.get("at_turn", false) else " · rolling"
				if e.get("undone", false):
					sub = "undone · was " + sub
					col = t.text2
				return [title, sub, col]
			if e.get("miss", false):
				# Its roll vs the target's AC: the DM's (a monster's AC is theirs to tell), and only
				# when the line has no dice of its own (a device with an older app sent it).
				sub = "missed" + ((" · " + sub) if n > 0 else "") + ((" · " + str(e.how)) if str(e.get("how", "")) != "" and dm and not e.has("rolls") else "")
			elif e.get("none", false) and (dm or not e.get("saved", false)):
				# (a player reads a save: "giving no hint that the creature is an invalid target", 2024. Not when a save
				# would leave half the damage: then they see it did nothing.)
				sub = "no effect"
			elif e.get("saved", false):
				sub = ("saved · " + sub) if n > 0 else "saved: no damage"
			if n <= 0 and (e.get("miss", false) or e.get("saved", false) or e.get("none", false)):
				col = t.text2  # no damage: grey, not red
			if str(e.get("note", "")) != "":
				sub += " (%s)" % e.note
			if str(e.get("mast", "")) != "":
				sub += " · " + str(e.mast)  # 2024's Weapon Mastery (ui/hit_card.gd _mast_apply)
			if str(e.get("fort", "")) != "":
				sub += " · " + str(e.fort)  # a zombie's Undead Fortitude (ui/hit_card.gd _fort)
			if e.has("hp") and e.has("hp_max") and (dm or not _creature(e)):
				sub += " · HP %d/%d" % [int(e.hp), int(e.hp_max)]
			if hurt and Hurt.of_line(e) != "":
				sub += " · " + Hurt.of_line(e)
			if e.get("dm_away", false):
				sub += " · not delivered: the DM was away, tell them"
			elif not e.has("taken") and not e.get("miss", false):
				sub += " · sent"
			if e.get("dead", false):
				sub += " · dead"
			elif int(e.get("fails", 0)) > 0:
				sub += " · %s while down" % ("two failed death saves" if int(e.fails) >= 2 else "a failed death save")
			elif e.get("down", false):
				sub += " · down"
			if e.get("undone", false):
				sub = "undone · was " + sub
				col = t.text2
			elif int(e.get("back", 0)) > 0:
				sub += " · %d given back%s" % [int(e.back), (" (%s)" % e.why) if str(e.get("why", "")) != "" else ""]
		"react":
			title = "%s reacts: %s" % [str(e.get("who", "?")), str(e.get("name", ""))]
			sub = str(e.get("result", "")) if str(e.get("result", "")) != "" else " · ".join(e.get("lines", []))
			col = t.accent
		"heal":
			# A heal (core/table_net.gd send_heal, heal_said): Second Wind, Healing Light, a potion.
			var who := str(e.get("who", "?"))
			var to := str(e.get("to", ""))
			title = ("%s: %s" % [who, str(e.get("what", ""))]) if to == "" or to == who else ("%s → %s: %s" % [who, to, str(e.get("what", ""))])
			var n := int(e.get("got", e.get("n", 0)))
			if int(e.get("temp", 0)) > 0:
				# Temporary hit points from the DM (ui/hurt_heal.gd).
				sub = "%d temp HP" % int(e.temp) + (" · they had %d: the higher stays" % int(e.get("temp_was", 0)) if e.get("kept", false) else "")
			elif e.get("dead", false):
				sub = "no effect: %s is dead (healing can't bring them back)" % (to if to != "" else "they")
			elif str(e.get("no", "")) != "":
				sub = "no effect: %s" % str(e.no)
			elif n > 0 or int(e.get("n", 0)) > 0:
				sub = "+%d HP" % n
				if e.get("dm_away", false):
					# For a creature while the DM's device was away (the user, 2026-12-08).
					sub += " · not delivered: the DM was away, tell them"
				elif e.get("told", false):
					# Not connected (or not in the app): said out loud (the user, 2026-12-08).
					sub += " · told out loud" + (" (away from the table)" if to != "someone else" else "")
				elif e.has("hp") and e.has("hp_max"):
					if dm or not _creature(e):
						sub += " · HP %d/%d" % [int(e.hp), int(e.hp_max)]
					if hurt and Hurt.of_line(e) != "":
						sub += " · " + Hurt.of_line(e)
				elif to != "" and to != who:
					sub += " · sent"
				if e.get("up", false):
					sub += " · back up"
				if e.get("late", false):
					sub += " · given later by the DM"
				if e.get("cure") is Array:
					sub += " · " + load("res://core/lay_hands.gd").words(load("res://core/lay_hands.gd").clean(e.cure))
			elif e.get("cure") is Array:
				# Only what it ends (Lay on Hands, core/lay_hands.gd).
				sub = load("res://core/lay_hands.gd").words(load("res://core/lay_hands.gd").clean(e.cure))
				sub += " · not delivered: the DM was away, tell them" if e.get("dm_away", false) else (" · told out loud" if e.get("told", false) else "")
			else:
				sub = str(e.get("text", "")) + (" · told out loud" if e.get("told", false) else "")
			col = t.success
			if e.get("undone", false):
				sub = "undone · was " + sub
				col = t.text2
		"up":
			title = "%s stays up" % str(e.get("who", "?"))
			sub = "1 HP · the DM's call"
			col = t.success
		"fight":
			# The turn order's lines (core/table_net.gd _fight_log): "Round 2", "Sela: 2 attacks, moved 25 ft".
			title = str(e.get("text", ""))
			if dm and e.has("hp") and e.has("hp_max"):
				title += ": HP %d/%d" % [int(e.hp), int(e.hp_max)]
			sub = "the fight · undone by the DM" if e.get("undone", false) else "the fight"
			if e.get("help") is Dictionary:
				sub = "Help · the DM said no" if e.get("undone", false) else "Help, outside a fight"
			col = t.text2
		"later":
			# A spell whose damage isn't rolled at the cast (ui/sheet.gd _cast), or that damage rolled
			# later for someone the app couldn't send it to (roll_later): told to the DM.
			if e.has("rolled"):
				title = "%s · %s damage" % [str(e.get("who", "?")), str(e.get("name", ""))]
				sub = "%d %s · rolled; told to the DM" % [int(e.rolled), str(e.get("type", ""))]
			else:
				title = "%s casts %s" % [str(e.get("who", "?")), str(e.get("name", ""))]
				sub = later_sub(e)
			col = t.accent
		"gear":
			# Gear used in a fight (core/gear_use.gd): what it does, the creature's save the DM's to roll.
			title = "%s · %s%s" % [str(e.get("who", "?")), str(e.get("name", "")), (" → " + str(e.to)) if str(e.get("to", "")) != "" else ""]
			sub = str(e.get("said", ""))
			col = t.accent
		"dsave":
			# A player's death save (core/table_net.gd death_saved).
			title = "%s · death save %d%s" % [str(e.get("who", "?")), int(e.get("d", 0)), " (real dice)" if e.get("real", false) else ""]
			var said := str(e.get("said", ""))
			sub = said
			if str(e.get("state", "")) == "down":
				sub += " · " + load("res://core/play.gd").death_count(int(e.get("success", 0)), int(e.get("fail", 0)))
			col = t.success if said.begins_with("a success") or said.begins_with("up") else t.danger
		"area":
			# A player's area spell (ui/sheet.gd _send_area): who was in it, who was kept safe.
			title = "%s %s %s" % [str(e.get("who", "?")), "uses" if e.get("uses", false) == true else "casts", str(e.get("name", ""))]
			var inn: Array = e.get("in", []) if e.get("in") is Array else []
			sub = ("in it: " + ", ".join(inn)) if inn.size() else "nobody in it"
			if e.get("later", false):
				# Web, Moonbeam: drawn now, rolled when it happens (the user, 2026-12-09: "roll the
				# damage dice and report it to the dm").
				sub = "placed · " + (("in it: %s · " % ", ".join(inn)) if inn.size() else "") + later_sub(e)
			if e.get("put", false) == true:  # a monster's (ui/dm_cast.gd): the turn order asks whoever is in it
				sub = "put on the map"
			if e.get("wall") is Array:  # core/spell_walls.gd
				sub = "off the map again" if load("res://core/veils.gd").over(e) else "%d ft of it, on the map" % int(e.get("feet", 0))
			if e.get("veil") is Dictionary:  # Darkness, Fog Cloud, Silence (core/veils.gd)
				sub = "off the map again" if load("res://core/veils.gd").over(e) else "%d ft round it, on the map" % int(e.get("feet", 0))
			var kept: Array = e.get("safe", []) if e.get("safe") is Array else []
			if kept.size():
				sub += " · kept safe: " + ", ".join(kept)
			col = t.accent
		"grapple":
			# A player's Grapple or Shove (ui/turn_ui.gd _grapple_go): the DM rolls the target's side.
			var gw: Array = load("res://core/grapple.gd").words(e)
			title = gw[0]
			sub = gw[1]
			col = t.accent
			if e.get("undone", false):
				sub = "undone · was " + sub
				col = t.text2
		"feat":
			title = load("res://ui/dice_moment.gd").said(e)  # a dice skin (core/dice_feats.gd)
			sub = str(e.get("how", ""))
			col = t.accent
		"mark":
			# A heart on a moment (ui/moments.gd).
			title = "%s marked %s" % [str(e.get("by", "?")), str(e.get("about", "")) if str(e.get("about", "")) != "" else "a moment"]
			sub = load("res://ui/moment_people.gd").words(e)
			col = t.text2
		"down":
			title = "%s is down" % str(e.get("who", "?"))
			sub = "0 HP"
			col = t.text2
		"check":
			# A skill check or a door act (core/checks.gd; ui/door_card.gd, a monster's bash): who, what,
			# the roll and what came of it. The DC only on the DM's screen; "your call" when the DM
			# picked against the dice (the user, 2026-12-10).
			title = "%s: %s" % [str(e.get("who", "?")), str(e.get("what", ""))]
			if e.get("ask", false) == true:
				# One the DM asked for (core/check_call.gd): who made it is told unless the DC is hidden.
				var tell: bool = dm or e.get("hide_dc", false) != true
				var bits := [str(int(e.total)) if e.has("total") else ("left out" if e.get("undone", false) else "rolling")]
				if e.has("total") and tell:
					bits.append("made it" if e.get("made", false) else "missed")
				bits.append(str(e.get("why", "")))
				if tell:
					bits.append("DC %d" % int(e.get("dc", 0)))
				return [title, " · ".join(bits.filter(func(x): return x != "")), t.accent if e.has("total") and not tell else (t.text2 if not e.has("total") else (t.success if e.get("made", false) else t.danger))]
			if e.get("group_end", false) == true:
				return [title, str(e.get("said", "")), t.success if e.get("made", false) else t.danger]
			if e.has("total"):
				sub = " · ".join([str(int(e.total)), str(e.get("said", ""))].filter(func(x): return x != ""))
				if dm and int(e.get("dc", 0)) > 0:
					sub += " · DC %d" % int(e.dc)
				if e.has("call") and (e.get("call") == true) != (e.get("ok", false) == true):
					sub += " · the DM's call"
				col = (t.success if e.get("call", e.get("ok", false)) == true else t.danger) if e.has("ok") or e.has("call") else t.accent
			else:
				sub = str(e.get("said", ""))
				col = t.accent
			if str(e.get("cost", "")) != "":
				sub += " · " + str(e.cost)
			if e.get("undone", false):
				sub = "undone · was " + sub
				col = t.text2
		_:
			title = str(e.get("k", ""))
	return [title, sub, col]

# Whether a hit or a heal was on one the DM runs (a monster, an NPC, a steed), not a player: a hit on
# a player names their device (to_dev); a creature's heal, its token (tok).
static func _creature(e: Dictionary) -> bool:
	if e.has("tok") or e.get("monster", false):
		return true
	return str(e.get("k", "")) == "hit" and not e.get("own", false) and str(e.get("to_dev", "")) == ""

# A spell's damage not rolled at the cast (k "later", or an area's later): when it comes, and that
# its caster rolls it then and tells the DM.
static func later_sub(e: Dictionary) -> String:
	var who := str(e.get("who", "?"))
	var dice := str(e.get("dice", ""))
	var dm := " (%s)" % dice if dice != "" else ""
	if str(e.get("when", "later")) == "special":
		return "its damage%s only comes in a rare case: if it happens, %s rolls it and reports it to the DM" % [dm, who]
	return "its damage%s comes later: %s rolls it when it's needed and reports it to the DM" % [dm, who]

static func _row(mv, e: Dictionary, net, dm: bool) -> Control:
	var t: Dictionary = mv.t
	var face: Texture2D = mv.monster_pic(str(e.get("art", "")))
	var w := words(e, t, dm, Hurt.on(net))
	var title: String = w[0]
	var sub: String = w[1]
	var col: Color = w[2]
	var wbox := K.VB(0, [K.L(title, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.L(sub, t.fb, 12, col, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	wbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if rolls_on():
		for ln in roll_lines(e, dm):
			var lb := K.L(ln, t.fb, 12, DICE_COL, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
			lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wbox.add_child(K.HB(5, [K.center_v(K.icon("d20", Color(DICE_COL, 0.8), 11)), lb]))
	# A player's natural 20 or 1: a heart by itself, gold or cracked (the user's pick B, 2026-12-28: "the two hearts
	# say what was rolled visually"; mockups/shots/app/auto-heart-options.jpg).
	var nats: Array = Naturals.of(net, e)
	for x in nats:
		var its := K.L("%s: natural %d" % [x.by, x.n], t.fb, 12, Moments.nat_col(t, x.n, true), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		its.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nh := K.HB(5, [K.center_v(K.glyph(Moments.nat_key(x.n), Moments.nat_col(t, x.n), 12, 0.9)), its])
		nh.name = "Natural"
		wbox.add_child(nh)
	# Its hearts, with their words; the heart at its end adds one, or changes this player's own.
	var is_mark := str(e.get("k", "")) == "mark"
	var hearts: Array = [] if is_mark else Moments.marks(net, str(e.get("id", ""))).filter(func(m): return shown(m, dm))
	for m in hearts:
		var hw: String = Moments.People.words(m, Moments.People.doer(title, Moments.People.of(m)))
		var said := K.L("%s%s" % [str(m.get("by", "?")), (": " + hw) if hw != "" else ""], t.fb, 12, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wbox.add_child(K.HB(5, [K.center_v(K.glyph("hp", Moments.COL, 12, 0.9)), said]))
	var row := K.HB(8)
	if is_mark:
		row.add_child(K.center_v(K.glyph("hp", Moments.COL, 20, 0.86)))
	if face != null:
		row.add_child(K.center_v(K.portrait(title, 30, t, face)))
	row.add_child(wbox)
	# Undo: the DM's, on a hit a player took that isn't undone yet.
	if dm and str(e.get("k", "")) == "hit" and str(e.get("to_dev", "")) != "" and e.has("taken") and not e.get("undone", false):
		row.add_child(K.center_v(mv._chip(K.L("Undo", t.fb, 12, t.text), func(): net.fix_hit(str(e.id), -1, "Undo"))))
	# A creature's heal that reached nobody (the DM was away): give it now, or drop it.
	elif dm and str(e.get("k", "")) == "heal" and e.get("dm_away", false) and not e.get("undone", false):
		row.add_child(K.center_v(mv._chip(K.L("Heal it", t.fb, 12, t.text), func(): net.late_heal(str(e.id)))))
		row.add_child(K.center_v(mv._chip(K.L("Undo", t.fb, 12, t.text), func(): net.fix_heal(str(e.id)))))
	# The DM's Undo on a heal (the user, 2026-12-08): once it landed, or one told out loud.
	elif dm and str(e.get("k", "")) == "heal" and (int(e.get("n", 0)) > 0 or (int(e.get("temp", 0)) > 0 and e.has("temp_was"))) and not e.get("undone", false) \
			and (e.get("told", false) or (e.has("got") and (str(e.get("tok", "")) != "" or str(e.get("to_dev", "")) != ""))):
		row.add_child(K.center_v(mv._chip(K.L("Undo", t.fb, 12, t.text), func(): net.fix_heal(str(e.id)))))
	# A player stabilized (core/table_net.gd fix_stable): the DM puts their death saves back; their
	# latest stabilize only.
	elif dm and e.get("stab", false) and str(e.get("to_dev", "")) != "" and not e.get("undone", false) and net.last_stab(str(e.to_dev)) == str(e.id):
		row.add_child(K.center_v(mv._chip(K.L("Undo", t.fb, 12, t.text), func(): net.fix_stable(str(e.id)))))
	# A player brought back from the dead (core/table_net.gd fix_revive): the DM can take it back.
	elif dm and e.get("revive", false) and str(e.get("to_dev", "")) != "" and not e.get("undone", false) and net.last_revive(str(e.to_dev)) == str(e.id):
		row.add_child(K.center_v(mv._chip(K.L("Undo", t.fb, 12, t.text), func(): net.fix_revive(str(e.id)))))
	# Help on a check outside a fight, not used yet: the DM can say no (core/table_net.gd help_out_refuse).
	elif dm and e.get("help") is Dictionary and e.get("help_over", false) != true and Time.get_unix_time_from_system() - float(e.get("at", 0)) < 3600.0:
		var no: Control = mv._chip(K.L("No Help", t.fb, 12, t.text), func(): net.help_out_refuse(str(e.id)))
		no.name = "NoHelp"
		row.add_child(K.center_v(no))
	# A door a check (or a lock) changed: the DM puts it back as it was (their final say).
	elif dm and str(e.get("k", "")) == "check" and e.get("was") is Dictionary and not e.get("undone", false):
		row.add_child(K.center_v(mv._chip(K.L("Undo", t.fb, 12, t.text), func(): undo_door(mv, net, e))))
	# A check still to be rolled: the DM's card again, when it was tapped away.
	elif dm and str(e.get("k", "")) == "check" and e.get("ask", false) == true and load("res://core/check_call.gd").waits(e):
		var up: Control = mv._chip(K.L("Show the card", t.fb, 12, t.text), func(): load("res://ui/check_card.gd").open(mv.get_tree(), t, net, str(e.group)))
		up.name = "ShowCheck"
		row.add_child(K.center_v(up))
	# A Grapple or Shove: the target's side when the DM's card was missed (the user, 2026-12-11: "if
	# the dm missed it, it needs to be a avaliable button vlick roll in the history"), then its
	# result can be overruled from here too.
	elif dm and str(e.get("k", "")) == "grapple" and not e.get("undone", false) and str(e.get("to_id", "")) != "":
		var HitCard = load("res://ui/hit_card.gd")
		var G = load("res://core/grapple.gd")
		if not e.has("them"):
			if not load("res://core/monsters.gd").stats(str(net.table_token(str(e.to_id)).get("art", ""))).is_empty():
				row.add_child(K.center_v(mv._chip(K.L("Roll its side", t.fb, 12, t.text), func(): HitCard.dm_grapple(mv.get_tree(), t, e, net))))
		else:
			var flip: String = "It resists" if e.get("won", false) and str(e.get("ended", "")) == "" else ("It's " + str(G.won_said(e)))
			row.add_child(K.center_v(mv._chip(K.L(flip, t.fb, 12, t.text), func(): HitCard.grapple_flip(net, e))))
	# The player's backup (the user, 2026-12-11: "it's a good back up option incase it's missed for
	# the players"): a save the DM asked of this device that was never rolled (its card closed with
	# the app, the phone asleep): Roll my save, as the card would have.
	if not dm and net.save_missed(e):
		row.add_child(K.center_v(mv._chip(K.L("Roll my save", t.fb, 12, t.text), func(): net.roll_missed(str(e.id)))))
	elif not dm and net.check_missed(e):
		row.add_child(K.center_v(mv._chip(K.L("Roll my check", t.fb, 12, t.text), func(): net.roll_check(str(e.id)))))
	# 2024's Influence, still without the DM's answer: their card again, or the player rolls it plain.
	elif net.influence_waits(e) and (dm or str(e.get("dev", "")) == net.my_id()):
		var inf: Control = mv._chip(K.L("Show the card" if dm else "Roll it now", t.fb, 12, t.text), func():
			if dm:
				load("res://ui/check_card.gd").influence(mv.get_tree(), t, net, str(e.id))
			else:
				load("res://ui/turn_ui.gd").pick_sheet(mv.get_tree(), net.ch).act_roll("Influence", str(e.skill), str(e.id)))
		inf.name = "Influence"
		row.add_child(K.center_v(inf))
	if not is_mark and str(e.get("id", "")) != "" and not (str(e.get("k", "")) == "fight" and str(e.get("text", "")).begins_with("Round ")):
		row.add_child(K.center_v(Moments.heart(t, func(): Moments.open(mv.get_tree(), t, net, str(e.id)), hearts.size() > 0, 17.0, [9, 6, 9, 6],
			int(nats[0].n) if nats.size() else 0)))
	elif is_mark and str(e.get("dev", "")) == net.my_id():
		row.add_child(K.center_v(mv._chip(K.L("Change", t.fb, 12, t.text), func(): Moments.open(mv.get_tree(), t, net, "", str(e.id)))))
	return row

# The DM's Undo on a door's line: the door as it was, on every screen, and the line marked.
static func undo_door(mv, net, e: Dictionary) -> void:
	var Checks = load("res://core/checks.gd")
	var walls: Array = load("res://core/walls.gd").of(mv.current())
	var k: int = Checks.find_door(walls, e.get("a"), e.get("b"))
	if k >= 0:
		Checks.door_back(walls[k], e.was)
		mv.walls_saved()
	net.log_put({"id": str(e.id), "undone": true})
