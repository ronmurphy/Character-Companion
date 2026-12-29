# Channel Divinity's window (core/channel.gd has the rules; the user's picks, 2026-12-24: Turn Undead B, Divine
# Spark A, Preserve Life B in mockups/shots/app/srd-3-options-*.jpg). What it's for on top, then:
#   Turn Undead    the undead in reach, all in it; a tap leaves one out;
#   Divine Spark   who first: an ally lights Heal, a foe Radiant;
#   Preserve Life  shared out already, the worst hurt first; − and + change a row.
# A paladin's (core/oath.gd; the user's pick A, 2026-12-25: mockups/shots/app/srd-4-6-options-paladin-channel.jpg):
#   Sacred Weapon    which weapon;
#   Abjure Foes      the nearest foes in reach picked already, as many as it takes; one more swaps the first out;
#   Turn the Unholy  as Turn Undead, fiends too;
#   Divine Sense     what it does, and Sense.
# A Berserker's Intimidating Presence (core/class_play.gd DREAD) is Abjure Foes' list, with nothing else in the window.
# Opened by ui/turn_ui.gd channel, from the Action list, the Bonus list and the sheet, in a fight or not.
#   var r: Dictionary = await load("res://ui/channel.gd").ask_at(get_tree(), t, ch, "what it opens at, or none")
#   r = {do: "Turn Undead", ids, out} | {do: "Divine Spark", to: a target, as: "heal" | "radiant" | "necrotic"}
#     | {do: "Preserve Life", give: [[a target, points], …]} | {do: "Sacred Weapon", id, name}
#     | {do: "Abjure Foes", foes: [{id, name, ft}]} | {do: "Turn the Unholy", ids, out} | {do: "Divine Sense"}
#     | {do: "Intimidating Presence", foes, more: one that's Frightened already, kept up} | {cancel: true}
extends "res://ui/lay_hands.gd"

const Channel := preload("res://core/channel.gd")
const Oath := preload("res://core/oath.gd")
const DREAD: String = Channel.ClassPlay.DREAD

var _do := ""
var _undead := []  # core/channel.gd undead
var _out := {}  # the ids left out
var _on_map := false  # both this player's token and a map: feet are known
var _as := ""
var _hurt := []  # core/channel.gd wounded
var _give := []  # points for each of _rows()
var _first := ""
var _left_l: Label
var _unholy := []  # core/channel.gd undead, with the fiends
var _foes := []  # core/oath.gd foes
var _picks := []  # the ids Abjure Foes goes to, in the order they were picked
var _weapons := []
var _weapon := 0

# (Not ask: Lay on Hands' takes no fourth.)
static func ask_at(tree: SceneTree, theme: Dictionary, ch: Dictionary, first := "") -> Dictionary:
	var p = load("res://ui/channel.gd").new()
	p.name = "ChannelDivinity"
	p._first = first
	p.setup(tree, theme, ch)
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

static func ask(tree: SceneTree, theme: Dictionary, ch: Dictionary) -> Dictionary:
	return await ask_at(tree, theme, ch)

# What it offers: this character's uses of Channel Divinity; opened at 2014's Divine Sense, only that.
static func offers(ch: Dictionary, first := "") -> Array:
	if first == DREAD:
		return [DREAD]
	if first == Oath.SENSE and not Edition.is_2024(ch):
		return [Oath.SENSE] if not Oath.pool(ch, Oath.SENSE).is_empty() else []
	return Channel.menu(ch)

func setup(tree: SceneTree, theme: Dictionary, ch: Dictionary) -> void:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	_ch = ch
	_net = load("res://core/table_net.gd").at(tree)
	var f: Dictionary = load("res://ui/target_pick.gd").table_toks(tree)
	var mine: Dictionary = f.toks[f.mine] if int(f.mine) >= 0 else {}
	_on_map = not mine.is_empty()
	var feet: int = maxi(1, int(_net.grid_feet())) if _net != null and str(_net.role) != "" else 5
	var hides: Callable = load("res://ui/target_pick.gd").hides_of(f)
	_undead = Channel.undead(f.toks, mine, feet, hides)
	var opts := offers(ch, _first)
	if Oath.UNHOLY in opts:
		_unholy = Channel.undead(f.toks, mine, feet, hides, true)
	if Oath.ABJURE in opts:
		_foes = Oath.foes(f.toks, mine, feet, hides)
		_picks = _foes.filter(func(x): return int(x.ft) <= Oath.FAR and not x.npc).slice(0, Oath.cha(ch)).map(func(x): return x.id)
	if DREAD in opts:
		_foes = _dread_foes(Oath.foes(f.toks, mine, feet, hides))
		_picks = _foes.filter(func(x): return x.more or (int(x.ft) <= Channel.REACH and not x.safe and not x.has and not x.npc)).slice(0, 999 if Edition.is_2024(ch) else 1).map(func(x): return x.id)
	_weapons = Oath.weapons(ch) if Oath.SACRED in opts else []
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
	# What it opens at: what was asked for, else the first that can go now.
	var can := opts.filter(func(o): return _why(o) == "")
	_do = _first if _first in opts else (can[0] if can.size() else opts[0])
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.45)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, _finish.bind({"cancel": true}))
	_left_l = K.L("", t.fn, 13, t.text2)
	var title := K.L("Channel Divinity" if opts == Channel.menu(ch) else str(opts[0]), t.fh, 20, t.accent)
	var head := K.VB(4, [K.grip(t)] + ([title, _left_l] if DREAD in opts else [K.HB(8, [K.expand(title), K.center_v(_left_l)])]))  # (side by side, "takes a Rage: 3 of 4 left" is too wide for a phone)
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
	var from := Channel.pool_of(_ch, _do)
	_left_l.text = "%d of %d left" % [Channel.left_of(_ch, _do), int(from.get("max", 0))]
	if _do == DREAD:  # 2014's has no count; 2024's takes a Rage once its own is used
		_left_l.text = "" if str(from.key) == "" else "Takes a Rage: " + _left_l.text if str(from.get("name", "")) == "Rage" else _left_l.text
		_left_l.visible = _left_l.text != ""
	var opts := offers(_ch, _first)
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
		Oath.SACRED:
			_fill_sacred()
		Oath.UNHOLY:
			_fill_turn(true)
		Oath.ABJURE, DREAD:
			_fill_abjure()
		Oath.SENSE:
			_fill_sense()
	_place.call_deferred()
	if is_inside_tree() and not get_tree().process_frame.is_connected(_place):  # (wrapped words know their height a frame later)
		get_tree().process_frame.connect(_place, CONNECT_ONE_SHOT)

# A name that can't be picked now: greyed, and a tap does nothing.
func _grey(text: String, nm: String) -> Control:
	var p := K.P({"fill": Color(t.bg.fill2, 0.6), "radius": 14, "border": Color(t.accent, 0.2), "bw": 1.0}, K.L(text, t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER), [13, 7, 13, 7])
	p.name = nm
	return p

# Why this one can't go now ("" when it can): its counter's empty, or the turn has no room for it. (A paladin's take
# different parts of the turn, so the window can be open for one of them only.)
func _why(what: String) -> String:
	if Channel.left_of(_ch, what) <= 0:
		return "None left: %s." % ("a long rest brings it back" if what == DREAD else "a long rest brings them back" if what == Oath.SENSE and not Edition.is_2024(_ch) else ("a short rest brings one use back" if Edition.is_2024(_ch) else "a short rest brings it back"))
	return str(_net.act_block(Channel.turn_of(_ch, what))) if _net != null and _net.in_fight() and not _net.my_entry().is_empty() else ""

func _go(word: String, can: bool, r: Dictionary) -> Control:
	var no := _why(str(r.do))
	if no != "":
		_list.add_child(_small(no, t.accent))
		can = false
	var f := _flow()
	var go := _chip(word, can, func():
		if can:
			_finish(r), "Go")
	go.modulate.a = 1.0 if can else 0.5
	f.add_child(go)
	f.add_child(_chip("Cancel", false, _finish.bind({"cancel": true}), "Cancel"))
	return f

# ---------- Turn Undead ----------

# unholy: a paladin's Turn the Unholy, for fiends too.
func _fill_turn(unholy := false) -> void:
	var all := _unholy if unholy else _undead
	var near := all.filter(func(x): return int(x.ft) <= Channel.REACH)
	var far := all.filter(func(x): return int(x.ft) > Channel.REACH)
	if all.size():
		_list.add_child(_head(("FIENDS AND UNDEAD" if unholy else "UNDEAD") + (" WITHIN 30 FT" if _on_map else " ON THE MAP") + " (TAP TO LEAVE ONE OUT)"))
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
		_list.add_child(_small(("No %s that you know of within 30 ft." if at_table and _on_map else "Each %s within 30 ft of you.") % ("fiend or undead" if unholy else "undead")))
	var y24 := Edition.is_2024(_ch)
	var lv := Channel.level(_ch)
	var does := "Each makes a WIS save against your DC %d. " % (Oath.dc(_ch) if unholy else Channel.dc(_ch))
	if unholy:
		does += "Those that fail are turned for 1 minute, or until they take damage."
	elif y24:
		does += "Those that fail are Frightened and Incapacitated for 1 minute, or until they take damage" \
			+ (", and take your Sear Undead: %s radiant." % Channel.sear(_ch) if Channel.sear(_ch) != "" else ".")
	else:
		does += "Those that fail are turned for 1 minute, or until they take damage" \
			+ (". One of CR %s or lower is destroyed." % Channel.cr_word(Channel.destroys(lv)) if Channel.destroys(lv) >= 0 else ".")
	_list.add_child(_small(does))
	if at_table:
		_list.add_child(_small("If there's one you can't see, or don't know is %s, the DM's screen adds it." % ("a fiend or undead" if unholy else "undead")))
	var ids := near.filter(func(x): return not _out.has(x.id)).map(func(x): return x.id)
	_foot.add_child(_go(("Turn %d" % ids.size() if ids.size() else "Turn them") if unholy else ("Turn %d undead" % ids.size() if ids.size() else "Turn undead"), true,
		{"do": Oath.UNHOLY if unholy else Channel.TURN, "ids": ids, "out": _out.keys() + far.map(func(x): return x.id)}))

const Edition := preload("res://core/edition.gd")

# ---------- a paladin's ----------

func _fill_sacred() -> void:
	var y24 := Edition.is_2024(_ch)
	if _weapons.is_empty():
		_list.add_child(_small("No %sweapon equipped: equip one on Gear." % ("melee " if y24 else "")))
		_foot.add_child(_go("Light it", false, {"do": Oath.SACRED}))
		return
	_weapon = mini(_weapon, _weapons.size() - 1)
	_list.add_child(_head("WHICH WEAPON"))
	var which := _flow()
	for i in _weapons.size():
		which.add_child(_chip(str(_weapons[i].name), i == _weapon, func():
			_weapon = i
			_fill(), "Weapon_%d" % i))
	_list.add_child(which)
	var plus := "+%d" % Oath.cha(_ch)
	_list.add_child(_small(("Your Charisma, %s, on its attack rolls for 10 minutes, and its hits can be radiant. It's part of your Attack action." if y24 \
		else "Your Charisma, %s, on its attack rolls for 1 minute, and it counts as magical. It takes your action.") % plus))
	var w: Dictionary = _weapons[_weapon]
	var on := Oath.ItemPlay.records(_ch).filter(func(r): return Oath._is(r, Oath.SACRED) and (y24 or str(r.id) == str(w.id)))
	if on.size():
		_list.add_child(_small("Your %s is lit already: %s." % [str(on[0].weapon), "its time starts over" if str(on[0].id) == str(w.id) else "that one goes out"], t.accent))
	_foot.add_child(_go("Light the %s" % str(w.name), true, {"do": Oath.SACRED, "id": str(w.id), "name": str(w.name)}))

func _fill_abjure() -> void:
	var dread := _do == DREAD
	var y24 := Edition.is_2024(_ch)
	var most := Oath.cha(_ch) if not dread else (999 if y24 else 1)
	var far := Channel.REACH if dread else Oath.FAR
	var near := _foes.filter(func(x): return (int(x.ft) <= far or x.get("more", false)) and not x.get("safe", false))
	if _foes.size():
		_list.add_child(_head(("UP TO %d " % most if not dread else "WHO, " if y24 else "ONE ") + ("WITHIN %d FT" % far if _on_map else "ON THE MAP")))
		var who := _flow()
		for x in near:
			who.add_child(_chip(str(x.name) + (" · frightened" if x.get("more", false) or x.get("has", false) else ""), x.id in _picks, func():
				if x.id in _picks:
					_picks.erase(x.id)
				else:
					_picks.append(x.id)
					if _picks.size() > most:
						_picks.pop_front()
				_fill(), "Foe_" + str(x.id)))
		for x in _foes.filter(func(y): return not y in near).slice(0, 8):
			who.add_child(_grey("%s · %s" % [x.name, "saved" if x.get("safe", false) else "%d ft" % int(x.ft)], "Far_" + str(x.id)))
		_list.add_child(who)
	if near.is_empty():
		_list.add_child(_small("Nobody you can see within %d ft." % far if _foes.size() else "Each creature you choose within 30 ft of you." if dread and y24 else "Up to %d creature%s you can see within %d ft of you." % [most, "" if most == 1 else "s", far]))
	if not dread:
		_list.add_child(_small("Each makes a WIS save against your DC %d, or is Frightened for 1 minute, or until it takes damage. While it is, its turn is only one of these: move, an action, a bonus action." % Oath.dc(_ch)))
	var foes := near.filter(func(x): return x.id in _picks)
	if dread:
		var dc := Channel.ClassPlay.dread_dc(_ch)
		var more: bool = foes.size() == 1 and foes[0].more
		_list.add_child(_small("Each makes a WIS save against your DC %d, or is Frightened for 1 minute; it saves again as each of its turns ends." % dc if y24 \
			else "It stays frightened until the end of your next turn: no save." if more \
			else "It makes a WIS save against your DC %d, or is Frightened until the end of your next turn. An action on that turn keeps it up. One that saves is safe from this for 24 hours." % dc))
		_foot.add_child(_go(("Keep up the fear" if more else "Frighten %s" % (str(foes[0].name) if foes.size() == 1 else "%d foes" % foes.size() if foes.size() else "them")), foes.size() > 0 or _foes.is_empty(), {"do": DREAD, "foes": foes, "more": more}))
		return
	_foot.add_child(_go("Abjure %s" % (str(foes[0].name) if foes.size() == 1 else ("%d foes" % foes.size() if foes.size() else "foes")), foes.size() > 0 or _foes.is_empty(), {"do": Oath.ABJURE, "foes": foes}))

# 2014's: one this Berserker frightened already goes on without a save (more), and one that saved is safe (safe).
# 2024's: one frightened already (has) isn't picked by itself: it would only be a minute anew.
func _dread_foes(l: Array) -> Array:
	var me := str(_net.my_entry().get("id", "")) if _net != null and _net.in_fight() else ""
	for x in l:
		var held: Array = load("res://core/fight.gd").entry(_net.fight, str(x.id)).get("mast", []) if me != "" else []
		x["more"] = not Edition.is_2024(_ch) and held.any(func(m): return str(m.get("p", "")) == "Held" and str(m.get("cond", "")) == "Frightened" and str(m.get("by", "")) == me)
		x["has"] = Edition.is_2024(_ch) and me != "" and load("res://core/fight.gd").holds_of(load("res://core/fight.gd").entry(_net.fight, str(x.id)), "Frightened").any(func(h): return h.get("src") is Dictionary and str(h.src.get("id", "")) == me)
		x["safe"] = not Edition.is_2024(_ch) and _net != null and (_net.combat_log as Array).any(func(e): return e.get("saved", false) == true and e.get("undone", false) != true \
			and str(e.get("to_id", "")) == str(x.id) and str(e.get("by_dev", "")) == _net.my_id() and str(e.get("from", "")).begins_with(DREAD))
	l.sort_custom(func(a, b): return a.more and not b.more)
	return l

func _fill_sense() -> void:
	var y24 := Edition.is_2024(_ch)
	_list.add_child(_small(("For 10 minutes you know where any celestial, fiend or undead within 60 ft is, and which of the three it is. It takes a bonus action." if y24 \
		else "Until the end of your next turn you know where any celestial, fiend or undead within 60 ft is, and which of the three it is, unless it's behind total cover. It takes your action.") \
		+ " Places and objects that are consecrated or desecrated, too."))
	var dm: bool = _net != null and str(_net.role) != "" and not _net.is_dm() and _net.dm_here()
	_list.add_child(_small("Your DM is asked, and answers with a note only you get." if dm else "Your DM says what's there."))
	_foot.add_child(_go("Sense them", true, {"do": Oath.SENSE}))

# ---------- Divine Spark ----------

func _friend(tg: Dictionary) -> bool:
	return str(tg.kind) != "token" or str(tg.tk.get("npc", "")) != ""

# Who it starts on: who you're aiming at when that's in reach, else the first that is.
func _first_spark() -> int:
	var aim := str(_net.my_target().get("id", "")) if _net != null and str(_net.role) != "" else ""
	for i in _targets.size():
		if aim != "" and str(_targets[i].id) == aim and _in_reach(_targets[i]):
			return i
	for i in _targets.size():
		if _in_reach(_targets[i]) and str(_targets[i].get("state", "")) != "dead":
			return i
	return 0

# 30 ft, and no wall or shut door between (core/heal_to.gd targets).
func _in_reach(tg: Dictionary) -> bool:
	return int(tg.ft) <= Channel.REACH and tg.get("walled", false) != true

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
		elif not _in_reach(tg):
			who.add_child(_grey("%s · behind a wall" % tg.name, "Who_%d" % i))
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
	elif not _in_reach(_tg()):
		why = "%s is behind a wall." % str(_tg().name)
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
