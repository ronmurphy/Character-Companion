# An opportunity attack (the user's pick A, 2026-12-11, mockups/shots/app/opp-attack-options.jpg; the
# user: "when a oppurtunity attack is able to happen, stop the drag for whoever is doing it, and then
# show the option to use it, if they click yes, rolls happen, if they click no, then let them continue
# dragging and moving"). Asked of the attacker's device (core/table_net.gd "opp_ask"):
#   a player's: "Bandit 3 is leaving your reach", their melee weapons (a tap: the sheet on screen
#     rolls it at the bandit, to hit and damage to the DM as any attack, with their reaction);
#   the DM's: "Eri is leaving Goblin 2's reach", its melee attacks (a tap: its card opens aimed at
#     her with that attack rolled: Hit + Send as always). A monster's attack is rolled on the map, and a DM
#     whose device is upright has none: they're asked all the same (until 2026-12-26 it answered "no" for them),
#     and the attack they pick waits on the card till the map is up (_wait_map), the mover's move with it.
# Let it go, or an attack: the answer goes back to the mover's device, whose move waits (ui/map_view.gd).
#   q = {id, mover, mover_id, foe, foe_id, foe_art, from_dev, quiet}
# quiet: a foe the mover doesn't see (the fog, the dark, hidden by the DM's hand): only the DM is asked, the move goes on,
# and what History says of it is the DM's alone.
extends Control

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const Monsters := preload("res://core/monsters.gd")
const Fight := preload("res://core/fight.gd")
const Reminders := preload("res://core/reminders.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Opp := preload("res://core/opp.gd")
const Steed := preload("res://core/steed.gd")
const U := preload("res://core/util.gd")
const HoldTurn := preload("res://ui/hold_turn.gd")

const MAP_MS := 300  # the map up this long, before the attack's dice go on it

var t: Dictionary
var net
var q: Dictionary
var _sent := false
var later := []  # questions that came while this one was up: shown next, one at a time
var _list: Control
var _sc: ScrollContainer
var _card: Control
var _picked := ""  # the DM's attack that waits for the map ("" none)
var _map_since := 0  # since when a map that can roll it is up
var _hint: Label
var _dim: Control
var _lift: Control
var _strip: Control  # the card out of the way, while the screen under it has a question of its own (_aside)
var _asked_at := ""  # the turn it was asked on
var _asks := ""  # who leaves whose reach, as it was asked (_about): a tap on the steed changes q's mover
var _two: Control  # 2014, on a steed: the rider or it (_whom), null when there's nothing to pick
var _pick := Callable()  # …0 the rider, 1 the steed

static func _about(qq: Dictionary) -> String:
	return "%s|%s" % [str(qq.get("mover_id", "")), str(qq.get("foe_id", ""))]

static func open(tree: SceneTree, n, qq: Dictionary) -> Control:
	var old = tree.root.get_node_or_null("OppCard")
	if old != null and not old._sent:
		if old._asks != _about(qq):
			old.later.append(qq)  # one at a time: this one comes next (two goblins' reach left at once)
			return old
	var keep := []
	if old != null and not old._sent:
		keep = old.later.duplicate()
		old.later.clear()
		old._answer(false, false)  # the same one asked again (its wait ran out): the older one goes
	var c = load("res://ui/opp_card.gd").new()
	if not c.setup(tree, n, qq):
		c.free()
		n.opp_answer(qq, false)  # nothing to attack with (no melee weapon, the reaction used)
		_next(tree, n, keep)
		return null
	c.later = keep
	tree.root.add_child(c)
	return c

# The next question waiting (later), once this one's answered.
static func _next(tree: SceneTree, n, list: Array) -> void:
	while list.size():
		var c = open(tree, n, list.pop_front())
		if c != null:
			c.later.append_array(list)
			return

# The attacks it could make: [[name, line, Callable]]. The Callable says whether it rolled (false: it waits for the map).
func _rows(tree: SceneTree) -> Array:
	var out := []
	if net.is_dm():
		var mv = _dm_map(tree)
		var toks: Array = mv._tokens() if _rolls_on(mv) else net.table_tokens()
		var tk := _tok(toks, "foe_id")
		if tk.is_empty() or _tok(toks, "mover_id").is_empty():
			return out
		if Opp.reacted(net, tk, mv._opp_used if mv != null else {}):
			return out  # its reaction went on someone already
		if load("res://core/play.gd").cant_act_of(DmCard._fight_conds(net, str(tk.get("id", "")))) != "":
			return out  # Stunned, Paralyzed, Unconscious…: no reactions
		if _charmed_by() == str(q.get("mover_id", "-")):
			return out  # Charmed by the one leaving: it can't attack them
		var who := _tok(toks, "mover_id")
		var at: Array = U.ag(q, "at") if U.ag(q, "at").size() == 2 else [who.get("c", 0), who.get("r", 0)]  # (an older app doesn't say from where)
		if Opp.in_dark(net, mv.current() if _rolls_on(mv) else net.host_rec(), tk, who, Vector2i(int(U.num(at[0])), int(U.num(at[1])))):
			return out  # it doesn't see them leave
		for a in Monsters.of(tk).get("actions", []):
			if not str(a.get("desc", "")).begins_with("Melee") or not (a.has("hit") or a.has("dmg")) or not _gets_there(Opp.arm(a), toks):
				continue
			var dmg: Array = (a.get("dmg", []) as Array).map(func(d): return "%s %s" % [str(d.get("dice", "")), str(d.get("type", ""))]) if a.get("dmg") is Array else []
			out.append([str(a.name), " · ".join(["%+d to hit" % int(a.get("hit", 0))] + dmg), _dm_roll.bind(a, tree)])
		return out
	if _its_steed():  # its own reaction, not mine: whatever I'm able to do myself
		var its = load("res://ui/turn_ui.gd").pick_sheet(tree, net.ch)
		if its == null or Steed.reacted(net) or Steed.riding(net.ch) or net.surprised():
			return out
		for a in Steed.attacks(net.ch, its.s.get("casting", [])):
			if str(a.get("at", "")) == "" or "Prone" in DmCard._fight_conds(net, str(q.get("mover_id", ""))):  # (an elk's Hooves)
				out.append([str(a.name), Steed.attack_line(a).get_slice(": ", 1).get_slice(". ", 0), func():
					_aim_at_mover()
					Steed.react(net, true)
					its.steed_attack(a, true)
					return true])
		return out
	if net.reaction_spent() or net.surprised() or load("res://core/play.gd").cant_act(net.ch) != "" or load("res://core/item_play.gd").cloud(net.ch) or load("res://core/lasting.gd").no_react(load("res://core/play.gd").conditions(net.ch)) != "":
		return out  # spent, or Stunned, Paralyzed, Unconscious…: no reactions
	var sh = load("res://ui/turn_ui.gd").pick_sheet(tree, net.ch)
	if sh == null:
		return out
	for a in sh.s.get("attacks", []):
		if not _up_close(a) or not _gets_there(TargetPick.arm(a), net.table_tokens()):
			continue  # a bow or a spell: not an opportunity attack; nor a dagger, when it's the glaive's reach they leave
		var line := ("+%d to hit" % int(a.toHit)) if int(a.toHit) >= 0 else ("%d to hit" % int(a.toHit))
		if str(a.get("damage", "")).strip_edges() != "":
			line += " · " + str(a.damage).strip_edges().to_lower()  # as the DM's rows: "+2 to hit · 1d6 bludgeoning"
		out.append([str(a.name), line, func():
			_aim_at_mover()
			net.turn_use("reaction")
			sh.rail_attack(a, "", true)
			return true])
	return out

# "Right before the creature leaves your reach" (both years): whether an attack of that many feet gets to where it stood then
# (q.at; an older app doesn't say: yes). Each attack has its own: a dragon's Tail, not its Claw, 15 ft off (Duet, 2027-01-02,
# M1). A rider goes by the steed under them, as core/opp.gd leaving measured it.
func _gets_there(ft: int, toks: Array) -> bool:
	var who := _tok(toks, "steed_id")
	if who.is_empty():
		who = _tok(toks, "mover_id")
	var foe := _tok(toks, "foe_id")
	if U.ag(q, "at").size() != 2 or who.is_empty() or foe.is_empty():
		return true
	return TargetPick.gap(foe, who.merged({"c": int(U.num(q.at[0])), "r": int(U.num(q.at[1]))}, true)) <= maxi(1, ft / maxi(1, int(net.grid_feet())))

# "One melee attack": a melee weapon, one you could throw too (a handaxe's "Range (20/60)" had left it out; Duet's list,
# 2027-01-01, M1), a fist, a beast's bite. A beast's rows don't say which are ranged: one with a range and no reach is.
static func _up_close(a: Dictionary) -> bool:
	if str(a.get("kind", "")) in ["spell", "power"] or a.get("ranged", false) == true or a.has("flies"):
		return false
	return not a.has("beast") or TargetPick.attack_reach(a) <= TargetPick.arm(a)

# Asked about my steed's reach, not mine (Find Steed, nobody on it: core/opp.gd loose).
func _its_steed() -> bool:
	return not net.is_dm() and str(q.get("foe_id", "")) == str(Steed.of(net.ch).get("id", "-"))

# The token the question names (key: "foe_id" or "mover_id") among these, {} when it's gone.
func _tok(toks: Array, key: String) -> Dictionary:
	var id := str(q.get(key, ""))
	for x in toks:
		if id != "" and x is Dictionary and str(x.get("id", "")) == id:
			return x
	return {}

# Whether that map has both of them on it (not another map the DM looks at meanwhile; null: none is up).
func _rolls_on(mv) -> bool:
	return mv != null and not _tok(mv._tokens(), "foe_id").is_empty() and not _tok(mv._tokens(), "mover_id").is_empty()

# The DM's pick: its card on the map, aimed at the mover, with this attack rolled (the DM sends it as any hit).
func _dm_roll(a: Dictionary, tree: SceneTree) -> bool:
	var mv = _dm_map(tree)
	if not _rolls_on(mv):
		return false
	var i: int = mv._token_index(str(q.get("foe_id", "")))
	var tk: Dictionary = mv._tokens()[i]
	# Its own turn has started since it was asked: its reaction is back already, this one was the last round's.
	if str(net.fight.get("cur", "")) != str(tk.get("id", "")) or net._turn_key() == _asked_at:
		mv._opp_used[str(tk.get("id", ""))] = str(net.fight.get("round", ""))
		net.fight_op({"op": "reacted", "id": str(tk.get("id", ""))})  # for every device, till its turn
	mv.aim(i, mv._token_index(str(q.get("mover_id", ""))))
	var state: Dictionary = DmCard._state(mv, tk)
	state.lines = DmCard._roll(Monsters.of(tk), a, mv, state, tk)  # (tk: the one attacking; the mover is its target)
	mv.open_card(i)  # asked for: with the turn order as a list, a token only picked shows no card (walkthrough, 2027-01-02)
	return true

# No map to roll it on: the DM's own screen opens theirs, another map goes back to the table's, and an upright device
# is turned by hand. The card stays, with Let it go, and the attack rolls as the map is up (_process).
func _wait_map(what: String) -> void:
	_picked = what
	_map_since = 0
	var mv = _dm_map(get_tree())
	var turn: bool = mv == null and get_tree().get_nodes_in_group("cc_dm_home").is_empty()
	if mv != null:
		mv.to_table_map()
	else:
		get_tree().call_group("cc_dm_home", "to_map")
	if _hint == null:
		_hint = K.L("", t.fb, 15, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		_hint.name = "OppTurn"
		_sc.add_sibling(_hint)
		_hint.minimum_size_changed.connect(func(): _fit.call_deferred())  # (as tall as a word a line, till it has its width)
	_hint.text = "%s rolls on the map." % what
	if turn:
		_hint.text = ("Turn your %s on its side: " % ("tablet" if U.is_tablet() else "phone") if OS.has_feature("mobile") else "Make the window wider: ") + _hint.text
	_fit.call_deferred()

func _process(_d: float) -> void:
	_steed_went()
	if _picked == "" or _sent:
		return
	if not net.in_fight() or not net.is_dm() or not _has_map(get_tree()):
		_answer(false)  # the fight's over, someone else is the DM now, or their screen was closed
		return
	_aside(HoldTurn.on(get_tree()))
	var mv = _dm_map(get_tree())
	if not _rolls_on(mv) or not mv.is_visible_in_tree() or mv.size.x <= 0:
		_map_since = 0
		return
	if _map_since == 0:
		_map_since = Time.get_ticks_msec()
	if Time.get_ticks_msec() - _map_since < MAP_MS:
		return
	# Read again: it may have been stunned, or its reaction spent, while the device was turned.
	var row: Array = _rows(get_tree()).filter(func(r): return str(r[0]) == _picked)
	_picked = ""
	_answer(row.size() > 0 and row[0][2].call())

# The screen under the card has a question or a roll of its own open (ui/hold_turn.gd), which keeps it upright till it's
# answered, and the card was over it: neither could go on (the review, 2026-12-26). The card steps out of the way
# meanwhile, a line at the top says so, and it's back for the turning.
func _aside(on: bool) -> void:
	if on == is_instance_valid(_strip):
		return
	_dim.visible = not on
	_lift.visible = not on
	mouse_filter = Control.MOUSE_FILTER_IGNORE if on else Control.MOUSE_FILTER_STOP
	if not on:
		_strip.free()
		load("res://ui/back_rule.gd").hold(self)
		return
	remove_from_group("cc_back")  # Back is for what's open under it
	var line := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 12, "border": t.accent, "bw": 1.5},
		K.L("%s waits. Finish this first, then it rolls on the map." % _picked, t.fb, 15, t.accent, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}), [14, 8, 14, 8])
	line.name = "OppWaits"
	line.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_strip = MarginContainer.new()  # (a container: the line's height follows its words as they wrap)
	for m in ["left", "right", "top"]:
		_strip.add_theme_constant_override("margin_" + m, int(12 * K.S + (K.top_room(get_viewport()) if m == "top" else 0.0)))
	_strip.add_child(line)
	for c in [_strip] + _strip.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_strip)
	K.full(_strip)

# Whether the DM's screen has a map to turn to or open: their own screen, or a sheet. The list of characters has neither,
# and stays upright on a phone.
func _has_map(tree: SceneTree) -> bool:
	return _dm_map(tree) != null or tree.get_nodes_in_group("cc_dm_home").any(func(h): return not h.is_queued_for_deletion()) \
		or load("res://ui/turn_ui.gd").pick_sheet(tree, net.ch) != null

static func _dm_map(tree: SceneTree):
	for m in tree.get_nodes_in_group("cc_maps"):
		if m.is_inside_tree() and m.is_visible_in_tree():
			return m
	var all := tree.get_nodes_in_group("cc_maps")
	return all[0] if all.size() else null

# My token's target: the one leaving my reach, q.mover_id (q.foe_id is me, whose reach it is:
# aimed there, the 2026-12-11 test's opportunity attack went at Kheldar himself and nowhere).
func _aim_at_mover() -> void:
	net.aim_my_token(str(q.get("mover_id", "")))

func setup(tree: SceneTree, n, qq: Dictionary) -> bool:
	net = n
	q = qq
	var ch: Dictionary = net.ch if net.ch is Dictionary else {}
	t = Themes.get_theme(str(ch.get("display", {}).get("theme", "obsidian")) if ch.get("display") is Dictionary else "obsidian")
	_asks = _about(q)
	var pick := _two_there()
	if pick and _charmed_by() == str(q.mover_id):  # it can't attack its charmer; the steed under them, it can
		q["mover"] = str(q.get("steed", "The steed"))
		q["mover_id"] = str(q.steed_id)
		pick = false
	var rows := _rows(tree)
	if rows.is_empty() or (net.is_dm() and not _has_map(tree)):
		return false
	_asked_at = net._turn_key()
	name = "OppCard"
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	_dim = dim
	load("res://ui/back_rule.gd").hold(self)  # Back leaves it up (Attack or No), and the map under it stays
	var v := K.VB(10)
	var dm: bool = net.is_dm()
	var mover := str(q.get("mover", "?"))
	var foe := str(q.get("foe", "?"))
	var face: Control = TargetPick.token_face({"art": str(q.get("foe_art", "")), "name": foe} if dm else {"art": str(q.get("mover_art", "")), "name": mover},
		(foe if dm else mover).left(1).to_upper(), Color(0.85, 0.35, 0.3))
	v.add_child(K.HB(12, [K.center_v(face), K.expand(K.VB(2, [K.L("Opportunity attack?", t.fh, 22, t.accent),
		K.L(("%s is leaving %s's reach" % [mover, foe]) if dm else ("%s is leaving your %sreach" % [mover, "steed's " if _its_steed() else ""]), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))]))
	if dm and q.get("quiet", false) == true:
		v.add_child(K.L("They can't see it, so they weren't told, and their move went on.", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if pick:
		_two = _whom(mover)
		v.add_child(_two)
	v.add_child(K.L("Its reaction. Attack with:" if pick else ("Its reaction. Attack %s with:" % mover) if dm else "%s reaction. Attack with:" % ("Its" if _its_steed() else "Uses your"), t.fb, 14, t.text2))
	# The attacks scroll when there are more than the screen has room for (a phone on its side
	# fits two or three): Let it go stays in sight (_fit).
	_list = K.VB(10)
	_sc = ScrollContainer.new()
	_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_sc, t)
	_sc.add_child(_list)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_sc)
	for k in rows.size():
		var r: Array = rows[k]
		var row := K.P({"fill": Color(t.accent, 0.12), "radius": 12, "border": t.accent, "bw": 1.5},
			K.HB(10, [K.center_v(K.L(str(r[0]), t.fb, 16, t.accent)), K.center_v(K.L(str(r[1]), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_RIGHT, {"wrap": true}))]), [16, 10, 16, 10])  # (wraps: a mummy's was wider than an upright phone)
		row.name = "OppAttack%d" % k
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var go: Callable = r[2]
		K.on_tap(row, func():
			if _sent:
				return
			if go.call():  # its roll first, then the answer (and any next question over it)
				_answer(true)
			else:
				_wait_map(str(r[0])))
		_list.add_child(row)
	var no := K.P({"fill": Color(t.text, 0.06), "radius": 12}, K.L("Let it go", t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_CENTER), [16, 10, 16, 10])
	no.name = "OppNo"
	no.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(no, func(): _answer(false))
	v.add_child(no)
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 2.0, "shadow": true}, v, [20, 16, 20, 16])
	_card = card
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var lift := MarginContainer.new()
	lift.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	lift.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lift.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.custom_minimum_size.x = 440 * K.S  # (or the screen's width: _wide)
	lift.add_child(card)
	add_child(lift)
	_lift = lift
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)
	return true

# Who has the one asked about Charmed, "" for nobody.
func _charmed_by() -> String:
	return str(Reminders.from_whom(net, Fight.entry(net.fight, str(q.get("foe_id", ""))), "Charmed").get("id", ""))

# Whether the DM has two to pick from: the steed is still there (another's attack may have ended it while this one waited).
func _two_there() -> bool:
	return net.is_dm() and str(q.get("steed_id", "")) != "" and not net.table_token(str(q.steed_id)).is_empty()

# The steed went with the card still up: the rider is who's left. An attack picked for it, waiting for the map, is let go
# of, not turned on them.
func _steed_went() -> void:
	if _two == null or not _two.visible or _two_there():
		return
	var at_it: bool = str(q.mover_id) == str(q.steed_id)
	var waited := _picked != ""
	_picked = "" if at_it else _picked
	_pick.call(0)
	_two.hide()
	if at_it and waited and _hint != null:
		_hint.text = "The steed is gone, so this is at %s now: pick again, or let it go." % str(q.get("mover", "?"))
	_fit.call_deferred()

# 2014, on a steed: "the attacker can target you or the mount" (core/steed.gd opp_who). A tap picks who the attack goes at.
func _whom(rider: String) -> Control:
	var row := K.HB(8)
	var chips := []
	var two := [[rider, str(q.get("mover_id", ""))], [str(q.get("steed", "The steed")), str(q.steed_id)]]
	for k in 2:
		var l := K.L(two[k][0], t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
		var p := K.P({"fill": Color(t.text, 0.06), "radius": 12, "border": t.accent, "bw": 1.5}, l, [12, 9, 12, 9])
		p.name = "OppWhom%d" % k
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		chips.append([p, l])
		row.add_child(K.expand(p))
	var show_it := func():
		for k in 2:
			var on: bool = str(q.mover_id) == two[k][1]
			var m: ShaderMaterial = chips[k][0].get_child(0).material
			m.set_shader_parameter("fill", Color(t.accent, 0.16) if on else Color(t.text, 0.04))
			m.set_shader_parameter("fill2", Color(t.accent, 0.16) if on else Color(t.text, 0.04))
			m.set_shader_parameter("border", t.accent if on else Color(t.text2, 0.4))
			chips[k][1].label_settings.font_color = t.accent if on else t.text2
			chips[k][1].text = ("✓ " if on else "") + two[k][0]
	_pick = func(k: int):
		if not _sent and _picked == "":
			q["mover"] = two[k][0]
			q["mover_id"] = two[k][1]
			show_it.call()
	for k in 2:
		K.on_tap(chips[k][0], func(): _pick.call(k))
		chips[k][0].mouse_filter = Control.MOUSE_FILTER_STOP
	show_it.call()
	return K.VB(6, [K.L("On a steed: who does it go at?", t.fb, 14, t.text2), row])

func _ready() -> void:
	_wide()
	_fit.call_deferred()
	get_viewport().size_changed.connect(_fit)
	_list.minimum_size_changed.connect(func(): _fit.call_deferred())  # a line that wrapped

# An upright phone is narrower than the card: its sides were cut off there (until 2026-12-26).
func _wide() -> void:
	_card.custom_minimum_size.x = minf(440 * K.S, get_viewport_rect().size.x - 24 * K.S)

# The attacks' height: all of them, or what the screen has room for beside the rest of the card.
func _fit() -> void:
	if not is_inside_tree() or _sc == null:
		return
	_wide()
	var want := _list.get_combined_minimum_size().y
	_sc.custom_minimum_size.y = 0
	var room := get_viewport_rect().size.y - 24 * K.S - _card.get_combined_minimum_size().y
	_sc.custom_minimum_size.y = minf(want, maxf(room, 56 * K.S))

# Answered (once): back to the mover's device, a line in History, and the card goes (the next
# question waiting comes up). told: false for one let go unseen (asked again), no History line.
func _answer(yes: bool, told := true) -> void:
	if _sent:
		return
	_sent = true
	name = "OppCardGone"
	if net != null and is_instance_valid(net):
		net.opp_answer(q, yes)
		if told:
			net.log_put({"k": "fight", "text": ("%s makes an opportunity attack on %s." if yes else "%s lets %s go: no opportunity attack.") % [str(q.get("foe", "?")), str(q.get("mover", "?"))],
				"at": Time.get_unix_time_from_system()}.merged({"dm_only": true} if q.get("quiet", false) == true else {}))
		if later.size() and is_inside_tree():
			_next(get_tree(), net, later)
	queue_free()
