# An opportunity attack (the user's pick A, 2026-12-11, mockups/shots/app/opp-attack-options.jpg; the
# user: "when a oppurtunity attack is able to happen, stop the drag for whoever is doing it, and then
# show the option to use it, if they click yes, rolls happen, if they click no, then let them continue
# dragging and moving"). Asked of the attacker's device (core/table_net.gd "opp_ask"):
#   a player's: "Bandit 3 is leaving your reach", their melee weapons (a tap: the sheet on screen
#     rolls it at the bandit, to hit and damage to the DM as any attack, with their reaction);
#   the DM's: "Eri is leaving Goblin 2's reach", its melee attacks (a tap: its card opens aimed at
#     her with that attack rolled: Hit + Send as always).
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

var t: Dictionary
var net
var q: Dictionary
var _sent := false
var later := []  # questions that came while this one was up: shown next, one at a time
var _list: Control
var _sc: ScrollContainer
var _card: Control

static func open(tree: SceneTree, n, qq: Dictionary) -> Control:
	var old = tree.root.get_node_or_null("OppCard")
	if old != null and not old._sent:
		if str(old.q.get("mover_id", "")) != str(qq.get("mover_id", "")) or str(old.q.get("foe_id", "")) != str(qq.get("foe_id", "")):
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

# The attacks it could make: [[name, line, Callable]].
func _rows(tree: SceneTree) -> Array:
	var out := []
	if net.is_dm():
		var mv = _dm_map(tree)
		if mv == null:
			return out
		var i: int = mv._token_index(str(q.get("foe_id", "")))
		var j: int = mv._token_index(str(q.get("mover_id", "")))
		if i < 0 or j < 0:
			return out
		var tk: Dictionary = mv._tokens()[i]
		var round_ := str(net.fight.get("round", ""))
		if mv._opp_reacted(net, tk):
			return out  # its reaction went on someone already
		if load("res://core/play.gd").cant_act_of(DmCard._fight_conds(net, str(tk.get("id", "")))) != "":
			return out  # Stunned, Paralyzed, Unconscious…: no reactions
		if str(Reminders.from_whom(net, Fight.entry(net.fight, str(tk.get("id", ""))), "Charmed").get("id", "")) == str(q.get("mover_id", "-")):
			return out  # Charmed by the one leaving: it can't attack them
		var st := Monsters.of(tk)
		for a in st.get("actions", []):
			if not str(a.get("desc", "")).begins_with("Melee") or not (a.has("hit") or a.has("dmg")):
				continue
			var dmg: Array = (a.get("dmg", []) as Array).map(func(d): return "%s %s" % [str(d.get("dice", "")), str(d.get("type", ""))]) if a.get("dmg") is Array else []
			out.append([str(a.name), " · ".join(["%+d to hit" % int(a.get("hit", 0))] + dmg), func():
				# Its card, aimed at the mover, with this attack rolled (the DM sends it as any hit).
				mv._opp_used[str(tk.get("id", ""))] = round_
				net.fight_op({"op": "reacted", "id": str(tk.get("id", ""))})  # for every device, till its turn
				mv.aim(i, j)
				var state: Dictionary = DmCard._state(mv, tk)
				state.lines = DmCard._roll(st, a, mv, state, tk)  # (tk: the one attacking; the mover is its target)
				mv._sel = i
				mv._show_token_bar()])
		return out
	if net.reaction_used or net.surprised() or load("res://core/play.gd").cant_act(net.ch) != "" or load("res://core/lasting.gd").no_react(load("res://core/play.gd").conditions(net.ch)) != "":
		return out  # spent, or Stunned, Paralyzed, Unconscious…: no reactions
	var sh = load("res://ui/turn_ui.gd").pick_sheet(tree, net.ch)
	if sh == null:
		return out
	for a in sh.s.get("attacks", []):
		if str(a.get("kind", "")) == "spell" or TargetPick.attack_reach(a) > 10:
			continue  # a bow or a spell: not an opportunity attack
		var line := ("+%d to hit" % int(a.toHit)) if int(a.toHit) >= 0 else ("%d to hit" % int(a.toHit))
		if str(a.get("damage", "")).strip_edges() != "":
			line += " · " + str(a.damage).strip_edges().to_lower()  # as the DM's rows: "+2 to hit · 1d6 bludgeoning"
		out.append([str(a.name), line, func():
			_aim_at_mover()
			net.turn_use("reaction")
			sh.rail_attack(a, "", true)])
	return out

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
	var rows := _rows(tree)
	if rows.is_empty():
		return false
	name = "OppCard"
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	load("res://ui/back_rule.gd").hold(self)  # Back leaves it up (Attack or No), and the map under it stays
	var v := K.VB(10)
	var dm: bool = net.is_dm()
	var mover := str(q.get("mover", "?"))
	var foe := str(q.get("foe", "?"))
	var face: Control = TargetPick.token_face({"art": str(q.get("foe_art", "")), "name": foe} if dm else {"art": str(q.get("mover_art", "")), "name": mover},
		(foe if dm else mover).left(1).to_upper(), Color(0.85, 0.35, 0.3))
	v.add_child(K.HB(12, [K.center_v(face), K.expand(K.VB(2, [K.L("Opportunity attack?", t.fh, 22, t.accent),
		K.L(("%s is leaving %s's reach" % [mover, foe]) if dm else ("%s is leaving your reach" % mover), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))]))
	if dm and q.get("quiet", false) == true:
		v.add_child(K.L("They can't see it, so they weren't told, and their move went on.", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L(("Its reaction. Attack %s with:" % mover) if dm else "Uses your reaction. Attack with:", t.fb, 14, t.text2))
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
			K.HB(10, [K.expand(K.L(str(r[0]), t.fb, 16, t.accent)), K.center_v(K.L(str(r[1]), t.fb, 14, t.text))]), [16, 10, 16, 10])
		row.name = "OppAttack%d" % k
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var go: Callable = r[2]
		K.on_tap(row, func():
			if _sent:
				return
			go.call()  # its roll first, then the answer (and any next question over it)
			_answer(true))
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
	card.custom_minimum_size.x = 440 * K.S
	lift.add_child(card)
	add_child(lift)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)
	return true

func _ready() -> void:
	_fit.call_deferred()
	get_viewport().size_changed.connect(_fit)

# The attacks' height: all of them, or what the screen has room for beside the rest of the card.
func _fit() -> void:
	if not is_inside_tree() or _sc == null:
		return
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
