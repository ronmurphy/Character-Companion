# Channel Divinity's window (core/channel.gd has the rules; the user's picks, 2026-12-24: Turn Undead B, Divine
# Spark A, Preserve Life B in mockups/shots/app/srd-3-options-*.jpg). What it's for on top, then:
#   Turn Undead    the undead in reach, all in it; a tap leaves one out;
#   Divine Spark   who first: an ally lights Heal, a foe Radiant;
#   Preserve Life  shared out already, the worst hurt first; − and + change a row.
# Opened by ui/turn_ui.gd channel, from the Action list and the sheet, in a fight or not.
#   var r: Dictionary = await load("res://ui/channel.gd").ask(get_tree(), t, ch)
#   r = {do: "Turn Undead", ids, out} | {do: "Divine Spark", to: a target, as: "heal" | "radiant" | "necrotic"}
#     | {do: "Preserve Life", give: [[a target, points], …]} | {cancel: true}
extends "res://ui/lay_hands.gd"

const Channel := preload("res://core/channel.gd")

var _do := ""
var _undead := []  # core/channel.gd undead
var _out := {}  # the ids left out
var _on_map := false  # both this player's token and a map: feet are known
var _as := ""
var _hurt := []  # core/channel.gd wounded
var _give := []  # points for each of _rows()

static func ask(tree: SceneTree, theme: Dictionary, ch: Dictionary) -> Dictionary:
	var p = load("res://ui/channel.gd").new()
	p.name = "ChannelDivinity"
	p.setup(tree, theme, ch)
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

func setup(tree: SceneTree, theme: Dictionary, ch: Dictionary) -> void:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	_ch = ch
	_net = load("res://core/table_net.gd").at(tree)
	var f: Dictionary = load("res://ui/target_pick.gd").table_toks(tree)
	var mine: Dictionary = f.toks[f.mine] if int(f.mine) >= 0 else {}
	_on_map = not mine.is_empty()
	var feet: int = maxi(1, int(_net.grid_feet())) if _net != null and str(_net.role) != "" else 5
	var hides := Callable(f.map, "fog_hides_id") if f.map != null and f.map.has_method("fog_hides_id") else Callable()
	_undead = Channel.undead(f.toks, mine, feet, hides)
	var all := HealTo.targets(_net, ch, 999999)
	var told := {}
	for pl in _net.players() if _net != null and str(_net.role) != "" else []:
		told[str(pl.get("id", ""))] = pl.get("hurt")
	_hurt = Channel.wounded(ch, all, told)
	# Divine Spark is for "another creature": not yourself; nor one the fog hides, or that's down already.
	_targets = all.filter(func(x): return str(x.kind) == "player" or (str(x.kind) == "token" and int(x.tk.get("hp", 1)) > 0 and not (hides.is_valid() and hides.call(str(x.id)))))
	_targets.append({"kind": "other", "id": "", "name": "Someone else", "ft": -1, "away": false, "tk": {}})
	_pick_spark(_first_spark())
	_give = Channel.share(Channel.points(ch), _rows().map(func(x): return x.need))
	_do = Channel.options(ch)[0]
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.45)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, _finish.bind({"cancel": true}))
	var head := K.VB(4, [K.grip(t), K.HB(8, [K.expand(K.L("Channel Divinity", t.fh, 20, t.accent)),
		K.center_v(K.L("%d of %d left" % [Channel.left(ch), int(Channel.pool(ch).get("max", 0))], t.fn, 13, t.text2))])])
	head.name = "Grip"
	_list = K.VB(9)
	_foot = K.VB(0)
	_fill()
	_sc = ScrollContainer.new()
	_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_sc, t)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sc.add_child(_list)
	_card = K.P(t.sheet, K.VB(8, [head, _sc, _foot]), [16, 12, 16, 14])
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_w = K.pick_width(tree.root.get_visible_rect().size)
	_card.custom_minimum_size.x = _w
	add_child(_card)
	K.drag_keep(_card, head, "channel")
	_place.call_deferred()
	tree.process_frame.connect(_place, CONNECT_ONE_SHOT)

func _place() -> void:
	if is_instance_valid(_card) and is_inside_tree():
		_w = K.pick_width(get_viewport_rect().size)
		_card.custom_minimum_size.x = _w
		K.place_card(self, _card, _sc, _list, _w, "channel")

func _fill() -> void:
	for box in [_list, _foot]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var opts := Channel.options(_ch)
	if opts.size() > 1:
		var what := _flow()
		for o in opts:
			what.add_child(_chip(o, o == _do, func():
				_do = o
				_fill(), "Do_" + str(o).replace(" ", "")))
		_list.add_child(what)
	match _do:
		Channel.TURN:
			_fill_turn()
		Channel.SPARK:
			_fill_spark()
		Channel.LIFE:
			_fill_life()
	_place.call_deferred()
	if is_inside_tree() and not get_tree().process_frame.is_connected(_place):  # (wrapped words know their height a frame later)
		get_tree().process_frame.connect(_place, CONNECT_ONE_SHOT)

# A name that can't be picked now: greyed, and a tap does nothing.
func _grey(text: String, nm: String) -> Control:
	var p := K.P({"fill": Color(t.bg.fill2, 0.6), "radius": 14, "border": Color(t.accent, 0.2), "bw": 1.0}, K.L(text, t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER), [13, 7, 13, 7])
	p.name = nm
	return p

func _go(word: String, can: bool, r: Dictionary) -> Control:
	var f := _flow()
	var go := _chip(word, can, func():
		if can:
			_finish(r), "Go")
	go.modulate.a = 1.0 if can else 0.5
	f.add_child(go)
	f.add_child(_chip("Cancel", false, _finish.bind({"cancel": true}), "Cancel"))
	return f

# ---------- Turn Undead ----------

func _fill_turn() -> void:
	var near := _undead.filter(func(x): return int(x.ft) <= Channel.REACH)
	var far := _undead.filter(func(x): return int(x.ft) > Channel.REACH)
	if _undead.size():
		_list.add_child(_head("UNDEAD WITHIN 30 FT (TAP TO LEAVE ONE OUT)" if _on_map else "UNDEAD ON THE MAP (TAP TO LEAVE ONE OUT)"))
		var who := _flow()
		for x in near:
			who.add_child(_chip(str(x.name), not _out.has(x.id), func():
				if _out.has(x.id):
					_out.erase(x.id)
				else:
					_out[x.id] = true
				_fill(), "Undead_" + str(x.id)))
		for x in far:
			who.add_child(_grey("%s · %d ft" % [x.name, x.ft], "Far_" + str(x.id)))
		_list.add_child(who)
	var at_table: bool = _net != null and str(_net.role) != ""
	if near.is_empty():
		_list.add_child(_small("No undead that you know of within 30 ft." if at_table and _on_map else "Each undead within 30 ft of you."))
	var y24 := Edition.is_2024(_ch)
	var lv := Channel.level(_ch)
	var does := "Each makes a WIS save against your DC %d. " % Channel.dc(_ch)
	if y24:
		does += "Those that fail are Frightened and Incapacitated for 1 minute, or until they take damage" \
			+ (", and take your Sear Undead: %s radiant." % Channel.sear(_ch) if Channel.sear(_ch) != "" else ".")
	else:
		does += "Those that fail are turned for 1 minute, or until they take damage" \
			+ (". One of CR %s or lower is destroyed." % Channel.cr_word(Channel.destroys(lv)) if Channel.destroys(lv) >= 0 else ".")
	_list.add_child(_small(does))
	if at_table:
		_list.add_child(_small("If there's one you can't see, or don't know is undead, the DM's screen adds it."))
	var ids := near.filter(func(x): return not _out.has(x.id)).map(func(x): return x.id)
	_foot.add_child(_go("Turn %d undead" % ids.size() if ids.size() else "Turn undead", true,
		{"do": Channel.TURN, "ids": ids, "out": _out.keys() + far.map(func(x): return x.id)}))

const Edition := preload("res://core/edition.gd")

# ---------- Divine Spark ----------

func _friend(tg: Dictionary) -> bool:
	return str(tg.kind) != "token" or str(tg.tk.get("npc", "")) != ""

# Who it starts on: who you're aiming at when that's in reach, else the first that is.
func _first_spark() -> int:
	var aim := str(_net.my_target().get("id", "")) if _net != null and str(_net.role) != "" else ""
	for i in _targets.size():
		if aim != "" and str(_targets[i].id) == aim and int(_targets[i].ft) <= Channel.REACH:
			return i
	for i in _targets.size():
		if int(_targets[i].ft) <= Channel.REACH and str(_targets[i].get("state", "")) != "dead":
			return i
	return 0

func _pick_spark(i: int) -> void:
	_to = i
	_as = "heal" if _friend(_tg()) else "radiant"

func _fill_spark() -> void:
	_list.add_child(_head("WHO, WITHIN 30 FT"))
	var who := _flow()
	for i in _targets.size():
		var tg: Dictionary = _targets[i]
		var label := str(tg.name)
		var h: Array = _hurt.filter(func(x): return str(x.tg.kind) == str(tg.kind) and str(x.tg.id) == str(tg.id))
		if str(tg.get("state", "")) == "dead":
			label += " (dead)"
		elif h.size() and int(h[0].bad) > 0:
			label += " · " + str(h[0].say)
		elif tg.get("away", false):
			label += " (away)"
		if int(tg.ft) > Channel.REACH:
			who.add_child(_grey("%s · %d ft" % [tg.name, tg.ft], "Who_%d" % i))
		else:
			who.add_child(_chip(label, i == _to, func():
				_pick_spark(i)
				_fill(), "Who_%d" % i))
	_list.add_child(who)
	_list.add_child(_head("WHAT IT DOES"))
	var what := _flow()
	for a in ["heal", "radiant", "necrotic"]:
		if a != "heal" and str(_tg().kind) == "player":
			continue  # (a player's own save isn't asked for here)
		what.add_child(_chip(str(a).capitalize(), a == _as, func():
			_as = a
			_fill(), "As_" + str(a)))
	_list.add_child(what)
	var why := ""
	if int(_tg().ft) > Channel.REACH:  # (they walked off, or you did, with the window open)
		why = "%s is %d ft away: it reaches 30 ft." % [str(_tg().name), int(_tg().ft)]
	elif _as == "heal" and str(_tg().get("state", "")) == "dead":
		why = "%s is dead: healing can't bring them back." % str(_tg().name)
	var top: bool = _as == "heal" and Channel.supreme(_ch)
	_list.add_child(_small(why if why != "" else (("Supreme Healing: the most the dice can give." if top else "They regain that many hit points.") if _as == "heal" else "A CON save against your DC %d: half on a success." % Channel.dc(_ch)), t.accent if why != "" else null))
	_foot.add_child(_go("%s %s" % [str(_as).capitalize(), str(HealTo.highest(Channel.spark(_ch))[1]) if top else Channel.spark(_ch).replace("+", " + ").replace("-", " − ")], why == "", {"do": Channel.SPARK, "to": _tg(), "as": _as}))

# ---------- Preserve Life ----------

func _rows() -> Array:
	return _hurt.filter(func(x): return str(x.why) == "")

func _used() -> int:
	return _give.reduce(func(a, b): return a + int(b), 0)

func _fill_life() -> void:
	var rows := _rows()
	var all := Channel.points(_ch)
	_list.add_child(_head("%d OF %d POINTS SHARED OUT" % [_used(), all]))
	for i in rows.size():
		var x: Dictionary = rows[i]
		var num := K.L(str(_give[i]), t.fn, 20, t.text, HORIZONTAL_ALIGNMENT_CENTER)
		num.name = "Give_%d" % i
		num.custom_minimum_size.x = 38 * K.S
		var words := K.VB(0, [K.L(str(x.name), t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}), K.L(str(x.say), t.fb, 12, t.text2)])
		_list.add_child(K.HB(6, [K.expand(words), _bump(i, -1, int(_give[i]) > 0), K.center_v(num), _bump(i, 1, int(_give[i]) < int(x.need) and _used() < all)]))
	var not_now := _hurt.filter(func(x): return str(x.why) != "")
	if rows.is_empty():
		_list.add_child(_small("Nobody within 30 ft is Bloodied (at half their hit points or fewer)."))
	if not_now.size():
		_list.add_child(_head("NOT NOW"))
		var f := _flow()
		for x in not_now:
			f.add_child(_grey("%s · %s" % [x.name, x.why], "Not"))
		_list.add_child(f)
	_list.add_child(_small("Each up to half their hit points, no higher: the app stops there."))
	var give := []
	for i in rows.size():
		if int(_give[i]) > 0:
			give.append([rows[i].tg, int(_give[i])])
	var b := _go("Heal %d" % give.size() if give.size() != 1 else "Heal %s" % str(give[0][0].name), give.size() > 0, {"do": Channel.LIFE, "give": give})
	if rows.size() > 1:
		var ev := _chip("Share evenly", false, func():
			_give = Channel.even(all, rows.map(func(x): return x.need))
			_fill(), "Even")
		b.add_child(ev)
		b.move_child(ev, 1)
	_foot.add_child(b)

func _bump(i: int, d: int, can: bool) -> Control:
	var c := _chip("+" if d > 0 else "−", false, func():
		if can:
			_give[i] += d
			_fill(), ("More_%d" if d > 0 else "Less_%d") % i)
	c.custom_minimum_size = Vector2(44, 40) * K.S
	c.modulate.a = 1.0 if can else 0.4
	return K.center_v(c)
