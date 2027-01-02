# "Who is it for?" for a healing spell cast from the sheet (the user, 2026-12-08: "healing spells
# needs a player or npc selector (or a famaliar, etc)"): you, the other players, and the creatures
# on the table's map within reach (core/heal_to.gd targets), as a card like the attack's "Who are
# you attacking?" (ui/target_pick.gd): nearest first, those in reach outlined, a still picture of
# the map above the list on a phone held upright. "Someone else" heals someone the app doesn't
# know (only the roll). A spell for several ("up to six creatures": Mass Healing Word) ticks rows,
# then heals them all with one roll.
#   var r: Dictionary = await HealPick.ask(get_tree(), t, ch, "Cure Wounds", 5, 1)
#   r = {to: [targets]} | {cancel: true}
extends Control

const K := preload("res://ui/kit.gd")
const HoldTurn := preload("res://ui/hold_turn.gd")
const Themes := preload("res://ui/themes.gd")
const HealTo := preload("res://core/heal_to.gd")
const TargetPick := preload("res://ui/target_pick.gd")

signal done(r: Dictionary)

var t: Dictionary
var _sent := false
var _most := 1
var _reach := 5
var _ticks := []  # tokens ticked from the start (who stands in the wall just drawn)
var _picked := []  # the rows ticked (several at once)
var _targets := []
var _list: VBoxContainer = null
var _btn: Control = null
var _btn_label: Label = null
var _mine := ""  # your initials, as on your token
var _pic = null  # the still picture of the map above the list (a phone held upright)
var _quit_back := true
# Harm (ui/sheet.gd roll_later: Spirit Guardians' damage as creatures come in): the creatures on the
# map only, tick each one it hits, one roll for them all (the review, 2026-12-09). Those farther than
# the spell reaches are greyed, still there to tick (the user, 2026-12-09: "the greyed out list for
# those past your range is a good idea"); "Someone not on the map" is only the roll, told to the DM.
var _harm := false
var _rolls := true  # false: it heals nobody (a Restoration ends something)
var _aside := false  # not from you but round a point you pick (Mass Cure Wounds): a wall between you two may not matter
var _living := false  # 2014's healing spells: nothing for undead and constructs (core/srd_spells.gd not_undead)
# Mass Heal's 700 points, "divided as you choose" (Duet, 2026-12-23: it healed nobody): shared evenly
# among those ticked; − and + on a row set its own share, the rest go round the others. Each goes back
# with its `share`.
var _pool := 0
var _own := {}  # a ticked target's own share, by its place in _targets

# The phone's Back is "not now" (Cancel), not closing the app; a map under it stays.
func _enter_tree() -> void:
	add_to_group("cc_modal")
	HoldTurn.by(self)  # its answer goes back to the sheet: a turned phone waits for it
	_quit_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_back

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and load("res://ui/back_rule.gd").once(self):  # Android 16 sends it twice
		_finish({"cancel": true})

# The spell's reach in feet: Touch 5, Self 0 (you only), else its range (60 when it says none). Mass Cure Wounds: to its
# point, and its sphere's 30 ft from there.
static func reach_of(sp: Dictionary) -> int:
	var c: Dictionary = sp.get("computed", {}) if sp.get("computed") is Dictionary else {}
	var r = c.get("range")
	var origin := str(r.get("origin", "")) if r is Dictionary else ""
	if origin == "Self":
		return 0
	if origin == "Touch":
		return 5
	var past := int(float(r.get("aoeValue", 0))) if r is Dictionary and r.get("aoeValue") != null and sp.get("healing") != null and str(sp.get("description", "")).contains("centered on that point") else 0
	return int(float(r.get("feet", 0))) + past if r is Dictionary and r.get("feet") != null else 60

# How many it heals at once: "up to six creatures" (Mass Cure Wounds, Mass Healing Word, Prayer of
# Healing), else one.
static func most_of(sp: Dictionary) -> int:
	if HealTo.pool_of(sp) > 0:
		return 99  # Mass Heal: "any number of creatures", its points divided (_pool)
	var m := RegEx.create_from_string("(?i)up to (two|three|four|five|six|\\d+) (?:creatures|willing creatures)").search(str(sp.get("description", "")))
	if m == null:
		return 1
	var w := m.get_string(1).to_lower()
	return {"two": 2, "three": 3, "four": 4, "five": 5, "six": 6}.get(w, maxi(1, int(w)))

static func ask(tree: SceneTree, theme: Dictionary, ch: Dictionary, what: String, reach_ft: int, most := 1, harm := false, pool := 0, living := false, rolls := true, aside := false, ticks := []) -> Dictionary:
	var p = load("res://ui/heal_pick.gd").new()
	p._harm = harm
	p._living = living
	p._rolls = rolls
	p._aside = aside
	p._ticks = ticks
	p._pool = pool
	p.setup(tree, theme, ch, what, reach_ft, most)
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

func setup(tree: SceneTree, theme: Dictionary, ch: Dictionary, what: String, reach_ft: int, most := 1) -> void:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	_most = maxi(1, most)
	var words := str(ch.get("identity", {}).get("name", "")).split(" ", false) if ch.get("identity") is Dictionary else PackedStringArray()
	_mine = "".join(Array(words).slice(0, 2).map(func(w): return str(w).left(1).to_upper())) if words.size() else "Y"
	_reach = reach_ft
	var net = load("res://core/table_net.gd").at(tree)
	var list_t: Array = HealTo.targets(net, ch, reach_ft if not _harm else 99999) if reach_ft > 0 else HealTo.targets(null, ch)
	if _harm:
		list_t = list_t.filter(func(x): return str(x.get("kind", "")) == "token")
		list_t.append({"kind": "other", "id": "", "name": "Someone not on the map", "ft": -1, "away": false, "tk": {}})
	else:
		if _living:
			for x in list_t:
				var ty := str(load("res://core/monsters.gd").of(x.get("tk", {})).get("type", "")).to_lower() if str(x.get("kind", "")) == "token" else ""
				if ty.begins_with("undead") or ty.begins_with("construct"):
					x["state"] = "undead"
		list_t.append({"kind": "other", "id": "", "name": "Someone else", "ft": -1, "away": false, "tk": {}})
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.45)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, _finish.bind({"cancel": true}))
	# Its top drags it; kept where the attack's picker is kept (ui/kit.gd drag_keep, "pick").
	var head := K.VB(4, [K.grip(t), K.L(what, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
		K.L("Who takes it? Tick each one" if _harm else (("%d points: who are they for?" % _pool) if _pool > 0 else ("Who is it for?" if _most == 1 else ("Who is it for? Tick each one" if _most >= 99 else "Who is it for? (up to %d)" % _most))), t.fh, 18, t.text)])
	head.name = "Grip"
	var v := K.VB(6, [head])
	# No map on this screen (a phone held upright): the still picture of the table's map, as the attack's.
	if TargetPick.map_on(tree) == null and net != null and str(net.role) != "":
		var pic: Control = load("res://ui/map_still.gd").make(net, net.ch, t, {})
		if pic != null:
			pic.custom_minimum_size = Vector2(0, clampf(tree.root.get_visible_rect().size.y * 0.28, 140 * K.S, 340 * K.S))
			v.add_child(pic)
			_pic = pic
	var list := K.VB(6)
	_list = list
	_targets = list_t
	_picked = list_t.filter(func(x): return _ticks.size() > 0 and str(x.get("tk", {}).get("id", "")) in _ticks)
	_fill()
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	v.add_child(sc)
	var foot := "Greyed: farther than %d ft on the map. Creatures farther away aren't listed." % reach_ft if reach_ft > 0 else "A Self spell: you only."
	if _harm:
		foot = ("Greyed: farther than %d ft from you. " % reach_ft if reach_ft < 9999 else "") + "One roll for all of them; each rolls its own save on the DM's device."
	v.add_child(K.L(foot, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if _pool > 0:
		v.add_child(K.L("Shared evenly; − and + give one more or less. Nobody goes over their maximum, and points left over are lost.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if _most > 1:
		_btn_label = K.L("", t.fb, 15, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER)
		_btn = K.P({"fill": t.accent, "radius": 10}, _btn_label, [12, 8, 12, 8])
		_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(_btn, func():
			if _picked.size():
				_finish({"to": _shared() if _pool > 0 else _picked.duplicate()}))
		v.add_child(_btn)
		_update_btn()
	var card := K.P(t.sheet, v, [16, 12, 16, 10])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var vs := tree.root.get_visible_rect().size
	var w := K.pick_width(vs)
	card.custom_minimum_size.x = w
	add_child(card)
	card.name = "Card"
	K.drag_keep(card, head, "pick")
	var place := func():
		if is_instance_valid(card):
			w = K.pick_width(get_viewport_rect().size)  # the screen it's on
			card.custom_minimum_size.x = w
			K.place_card(self, card, sc, list, w, "pick")
	place.call_deferred()
	tree.process_frame.connect(place, CONNECT_ONE_SHOT)

# One row: the face (the token's, as on the map), the name, what's known (your HP, away), how far.
func _fill() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for tg in _targets:
		_list.add_child(_row(tg, _picked.has(tg)))

func _row(tg: Dictionary, on := false) -> Control:
	var kind := str(tg.kind)
	var ft := int(tg.get("ft", -1))
	# "A clear path to the target" (both years).
	var walled: bool = tg.get("walled", false) == true and not _aside
	var near: bool = kind == "me" or (ft >= 0 and ft <= _reach and not walled)
	var tk0: Dictionary = tg.get("tk", {}) if tg.get("tk") is Dictionary else {}
	var face: Control = TargetPick.token_face(tk0, "?" if kind == "other" else (_mine if kind == "me" else str(tg.name).left(1).to_upper()),
		TargetPick.ring_color(_pic, tk0) if not tk0.is_empty() else Color(1, 1, 1, 0.5))
	var mid := K.VB(2, [K.L(str(tg.name), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	var sub := ""
	match kind:
		"me":
			sub = "%d / %d HP" % [int(tg.hp), int(tg.hp_max)]
		"player":
			sub = "away: you tell them" if tg.get("away", false) else ""
			if not _harm:
				match str(tg.get("state", "")):
					"dead":
						sub = "dead: healing can't bring them back"
					"down", "stable":
						sub = "at 0 HP: any healing brings them back up"
		"token":
			sub = "the DM keeps its HP" if str(tg.get("state", "")) != "undead" else "no effect on undead and constructs"
		"other":
			sub = "only the roll: tell the DM" if _harm else ("only the roll" if _rolls else "only said: nothing changes here")
	if sub != "":
		mid.add_child(K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
	var where := ""
	if kind in ["player", "token"] and ft >= 0:
		where = ("in reach" if _reach <= 5 else "in range") if near else ("behind a wall" if walled else "%d ft" % ft)
	var hb := K.HB(10, [K.center_v(face), K.expand(K.center_v(mid))])
	if where != "" and not (_pool > 0 and on):  # (its share takes the room, so the name stays whole)
		hb.add_child(K.center_v(K.L(where, t.fb, 12, t.accent if near else t.text2, HORIZONTAL_ALIGNMENT_RIGHT)))
	if _pool > 0 and on:
		var n := int(_split()[_picked.find(tg)])
		for x in [["−", -10], [str(n), 0], ["+", 10]]:
			if int(x[1]) == 0:
				hb.add_child(K.center_v(K.L(str(x[0]), t.fb, 16, t.text)))
				continue
			var b := K.P({"fill": Color(t.accent, 0.16), "radius": 8}, K.L(str(x[0]), t.fb, 18, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 4, 12, 4])
			b.name = "Less" if int(x[1]) < 0 else "More"
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			K.on_tap(b, _give.bind(tg, int(x[1])))
			hb.add_child(K.center_v(b))
	if _most > 1:
		hb.add_child(K.center_v(K.L("✓" if on else "○", t.fb, 16, t.accent if on else t.text2)))
	var p := K.P(_look(near, on), hb, [10, 6, 10, 6])
	if (not near and (kind == "player" or walled or (_harm and kind == "token" and ft >= 0))) or (not _harm and str(tg.get("state", "")) in ["dead", "undead"]):
		p.modulate.a = 0.5  # out of reach: still yours to pick (the app counts, it never stops anyone)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	if not _harm and str(tg.get("state", "")) in ["dead", "undead"]:
		p.name = "Dead_" + str(tg.get("id", ""))
		return p  # a heal can't bring them back (core/play.gd heal_blocked): not picked, the slot kept
	K.on_tap(p, _tap.bind(tg))
	return p

func _look(near: bool, on: bool) -> Dictionary:
	return {"fill": Color(t.accent, 0.28 if on else 0.06), "radius": 10, "border": Color(t.accent, 0.9 if near or on else 0.25), "bw": 2.0 if near or on else 1.0}

func _tap(tg: Dictionary) -> void:
	if _most <= 1:
		_finish({"to": [tg]})
		return
	var i := _picked.find(tg)
	if i >= 0:
		_picked.remove_at(i)
		_own.erase(_targets.find(tg))
	elif _picked.size() < _most:
		_picked.append(tg)
	_fill()
	_update_btn()

# What each one ticked gets of the pool, in _picked's order.
func _split() -> Array:
	var own := {}
	for i in _picked.size():
		var k := _targets.find(_picked[i])
		if _own.has(k):
			own[i] = _own[k]
	return HealTo.shares(_pool, _picked.size(), own)

func _shared() -> Array:
	var each := _split()
	return range(_picked.size()).map(func(i): return (_picked[i] as Dictionary).merged({"share": int(each[i])}))

# A tap on − or +: ten points at a time, never more than the others' own shares leave.
func _give(tg: Dictionary, by: int) -> void:
	var i := _picked.find(tg)
	if i < 0:
		return
	var k := _targets.find(tg)
	var others := 0
	for x in _own:
		if int(x) != k:
			others += int(_own[x])
	_own[k] = clampi(snappedi(int(_split()[i]) + by, 10), 0, _pool - others)
	_fill()
	_update_btn()

func _update_btn() -> void:
	if _btn_label != null:
		if _harm:
			_btn_label.text = "Pick who takes it" if _picked.is_empty() else "Roll for %d" % _picked.size()
		else:
			_btn_label.text = "Pick who it heals" if _picked.is_empty() else "Heal %d" % _picked.size()
		_btn.modulate.a = 1.0 if _picked.size() else 0.5

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		_finish({"cancel": true})
		get_viewport().set_input_as_handled()

func _finish(r: Dictionary) -> void:
	if _sent:
		return
	_sent = true
	queue_free()
	done.emit(r)
