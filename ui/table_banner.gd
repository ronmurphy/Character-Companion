# What happened at the table, on top of every screen (the user, 2026-12-06: "we need some kind of a
# message on the screen if the host drops"). It shows core/table_net.gd's `alert`:
#   lost   the host went quiet: trying to get back in, with Leave the table
#   ended  the host ended the table, with OK
#   left   (host) a player left or dropped off, for a few seconds
#   back   back at the table / a player is back, for a few seconds
#   hostaway  the host's screen went off or it's in another app: waiting, with Leave the table
#   start_ask  (the DM) players' tokens from another night, and a start area on the map: Start area or Leave them
#   fight_saved  (the DM) a fight saved on this map, everyone in it back: Pick it up or Not now (core/table_net.gd fight_resume)
#   time_up      the game clock ended something on this character: Keep it (core/table_net.gd _clock_tick)
#   rest_ask     (the DM) a player rested: +8 hours (or +1 hour) on the clock, or Not now
#   rest_offer   the DM's time was long enough for a rest: take it, or Not now
#   fight_over   the fight is over: Undo for what ended with it (a player's) or its targets (the DM's)
extends Control

const K := preload("res://ui/kit.gd")
const ICE := Color("#7fb6d8")  # the Freeze's strip
const Themes := preload("res://ui/themes.gd")
const TableNet := preload("res://core/table_net.gd")

var theme_id := "obsidian"
var _shown := -1
var _card: Control

func _ready() -> void:
	add_to_group("cc_banner")
	# Anchors and offsets both: anchors alone kept its size (none), so on the phone its message was
	# centred on the screen's left edge, half off it (the user, 2026-12-09, Gwark's initiative).
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

# The open character's theme (the list and the DM screen: obsidian); a message showing is redrawn.
func apply_theme(id: String) -> void:
	theme_id = id
	_shown = -1

func _process(_d: float) -> void:
	var net = TableNet.running(get_tree())
	var n: int = int(net.alert.get("n", 0)) if net != null and not net.alert.is_empty() else 0
	if n != _shown:
		_shown = n
		_build(net.alert if n else {})

func _build(a: Dictionary) -> void:
	if is_instance_valid(_card):
		_card.queue_free()
	if a.is_empty():
		return
	var t := Themes.get_theme(theme_id)
	var kind := str(a.kind)
	var bad := kind in ["lost", "ended", "hostaway"]
	# The DM's Freeze (core/table_net.gd set_frozen): ice blue, stays until the DM lifts it, and lets
	# touches through, so the sheet under it still scrolls and taps (the user, 2026-12-12).
	var ice := kind == "frozen"
	var col: Color = t.danger if bad else (ICE if ice else t.accent)
	var dot := K.drawn(Vector2(10, 10), func(c: Control):
		c.draw_circle(c.size / 2, c.size.x / 2, col))
	var row := K.HB(10, [K.center_v(dot)])
	var msg := K.L(str(a.text), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	msg.custom_minimum_size.x = 200 * K.S
	row.add_child(msg)
	var net = TableNet.running(get_tree())
	if kind in ["lost", "hostaway"]:
		row.add_child(K.center_v(_button("Leave the table", t, func():
			if net != null:
				net.stop()
				net.dismiss())))
	elif kind == "rewards" and str(a.get("reward", "")) != "":
		# Just given out: Undo for a quick slip (the user's pick, 2026-12-09: D of
		# mockups/shots/app/rewards-undo-options.png); later, Take back in the Rewards list.
		var rid := str(a.reward)
		var u := _button("Undo", t, func():
			if net != null:
				net.take_back_reward(rid))
		u.name = "RewardsUndo"
		row.add_child(K.center_v(u))
	elif kind == "fight_over" and a.get("undo_aims", false):
		# The DM's End took the targets with it (ui/turn_ui.gd _end_now): Undo puts them back.
		var u := _button("Undo", t, func():
			if net != null and net.aims_undo.is_valid():
				net.aims_undo.call()
				net.aims_undo = Callable()
			if net != null:
				net.dismiss())
		u.name = "FightEndUndo"
		row.add_child(K.center_v(u))
	elif kind == "fight_over" and a.get("undo_fx", false):
		# What ended with the fight (core/table_net.gd _my_fight_over): Undo puts it all back.
		var u := _button("Undo", t, func():
			if net != null:
				net.undo_fight_end())
		u.name = "FightEndUndo"
		row.add_child(K.center_v(u))
	elif kind == "rage_over" and a.get("undo_rage", false):
		# Rage ended with the turn (core/table_net.gd _rage_turns): Undo for a hit or an attack the app
		# didn't see.
		var u := _button("Undo", t, func():
			if net != null:
				net.rage_undo())
		u.name = "RageUndo"
		row.add_child(K.center_v(u))
	elif kind == "react":
		# The Reaction tile, tapped with nothing to react to (ui/turn_ui.gd _react_tap): one the app didn't see.
		var u := _button("I used it", t, func():
			if net != null:
				net.use_reaction(true)
				net.dismiss())
		u.name = "ReactUsed"
		row.add_child(K.center_v(u))
	elif kind == "time_up":
		var u := _button("Keep it", t, func():
			if net != null:
				net.clock_keep())
		u.name = "TimeKeep"
		row.add_child(K.center_v(u))
	elif kind in ["rest_ask", "rest_offer"]:
		var long: bool = a.get("long", false) == true
		var yes := _button(("+8 hours" if long else "+1 hour") if kind == "rest_ask" else ("Long rest" if long else "Short rest"), t, func():
			if net != null:
				if kind == "rest_ask":
					net.rest_time(long)
				else:
					net.rest_taken(long))
		yes.name = "RestYes"
		var no := _button("Not now", t, func():
			if net != null:
				net.dismiss(), true)
		no.name = "RestNo"
		row.add_child(K.center_v(K.VB(6, [yes, no])))
	elif kind == "ended":
		row.add_child(K.center_v(_button("OK", t, func():
			if net != null:
				net.dismiss())))
	elif kind == "fight_saved":
		# The DM's saved fight (core/table_net.gd fight_resume): pick it up, or Not now (it stays saved, and
		# Fight! offers it; the user's pick B, 2026-12-21, mockups/shots/app/fight-resume-options.jpg).
		var yes := _button("Pick it up", t, func():
			if net != null:
				net.fight_resume())
		yes.name = "FightBackYes"
		var no := _button("Not now", t, func():
			if net != null:
				net.fight_not_now(), true)
		no.name = "FightBackNo"
		row.add_child(K.center_v(K.VB(6, [yes, no])))
	elif kind == "start_ask":
		# Players' tokens from another night on a map with a start area (core/table_net.gd start_answer).
		var yes := _button("Start area", t, func():
			if net != null:
				net.start_answer("yes"))
		yes.name = "StartYes"
		var no := _button("Leave them", t, func():
			if net != null:
				net.start_answer("no"), true)
		no.name = "StartNo"
		row.add_child(K.center_v(K.VB(6, [yes, no])))
	elif kind == "start_done" and a.get("undo_start", false):
		var u := _button("Undo", t, func():
			if net != null:
				net.start_answer("undo")
				net.dismiss())
		u.name = "StartUndo"
		row.add_child(K.center_v(u))
	_card = K.P({"fill": Color(t.bg.fill2, 0.97), "radius": 14, "border": Color(col, 0.7), "bw": 1.5, "shadow": true},
		row, [14, 10, 12, 10])
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE if ice else Control.MOUSE_FILTER_STOP
	if ice:
		msg.add_theme_color_override("font_color", ICE)
		for n in _card.find_children("*", "Control", true, false):
			n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A tap on a passing message closes it (not a question: its buttons answer it).
	if not bad and not ice and not kind in ["fight_saved", "start_ask", "rest_ask", "rest_offer"]:
		K.on_tap(_card, func():
			if net != null:
				net.dismiss())
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	holder.grow_horizontal = Control.GROW_DIRECTION_BOTH
	# Clear of a status bar or camera hole the app draws under (none on the user's phone: the app
	# starts below its status bar).
	holder.add_theme_constant_override("margin_top", int(10 * K.S + (K.safe_top(get_viewport()) if K.top_bar == 0.0 else 0.0)))
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.custom_minimum_size.x = minf(440 * K.S, (size.x if size.x > 0 else get_viewport_rect().size.x) - 24 * K.S)
	holder.add_child(_card)
	add_child(holder)
	_card = holder

# quiet: the other answer (an outline), so the two don't look the same.
func _button(text: String, t: Dictionary, fn: Callable, quiet := false) -> Control:
	var b := K.P({"fill": Color(t.accent, 0.12), "radius": 14, "border": Color(t.accent, 0.7), "bw": 1.5} if quiet else {"fill": Color(t.accent, 0.9), "radius": 14},
		K.L(text, t.fb, 13, t.accent if quiet else t.bg.fill, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b
