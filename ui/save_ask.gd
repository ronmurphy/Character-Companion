# The DM asks this player for a saving throw (the user, 2026-12-09: "the DM/player suggested save
# roll system you suggested is good"; mockups/shots/app/batch-turns-options.png, "Save call"):
# "The DM asks for a save", the save, its DC and what it's for, your bonus; Roll (the app's d20) or
# I rolled (your own, typed on the roll pad). Advantage or disadvantage rolls two. The DM may type
# the number the player says out loud instead (core/table_net.gd "save_num" calls _finish). What can
# still help a failed one (Indomitable, a bard's die…) is offered on the card first (_again).
#   r = {n, app?: true, how?: "advantage: 9 and 15", dm?: true, b4?: Bless's d4, insp?: a bard's die, plus?: [[n, name]…]}
extends Control

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const DiceHand := preload("res://ui/dice_hand.gd")
const Rules := preload("res://core/engine.gd")
const Again := preload("res://core/again.gd")
const AgainUi := preload("res://ui/again.gd")

signal done(r: Dictionary)

const FULL := {"str": "strength", "dex": "dexterity", "con": "constitution", "int": "intelligence", "wis": "wisdom", "cha": "charisma"}
const MODES := ["Normal", "Advantage", "Disadvantage"]

var t: Dictionary
var _sent := false
var _hand := DiceHand.new()  # the 3D dice (ui/dice_hand.gd)
var _rolling := false
var _mode := 0  # 0 normal, 1 advantage, 2 disadvantage
var _ab := ""
var _bonus := 0
var _dc := 0
var _hide := false  # the DM keeps the DC to themselves
var _what := ""
var _modes: HBoxContainer = null
var _pad: Control = null  # the roll pad while I rolled is open
var _lift: MarginContainer
var _ch := {}
var _charm := Callable()  # the bard whose Countercharm can still help (core/table_net.gd charmer)
var _v: VBoxContainer  # the card's words and buttons (what can still help takes their place: _again)

func setup(theme: Dictionary, ch: Dictionary, h: Dictionary, ab: String, bonus: int, tree: SceneTree = null) -> Control:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	_ch = ch
	_ab = ab
	_bonus = bonus
	_dc = int(h.get("dc", 0))
	_hide = h.get("hide_dc", false) == true
	_what = str(h.get("attack", "")) if str(h.get("attack", "")) != "" else str(h.get("from", ""))
	name = "SaveAsk"
	var v := _begin()
	# The DM's call, or a save against another player's spell (core/table_net.gd _hit_in: every save
	# asks): "Sela's Fireball".
	var by := str(h.get("who", ""))
	# With a monster's hit (core/table_net.gd _with_hit): "Wolf's Bite hits you", its damage, which is taken already, and
	# the save, on this one card. As a turn ends, against what holds them already (_again_turns).
	var told: Dictionary = h.told if h.get("told") is Dictionary else {}
	var mon := str(h.get("from", ""))
	var with: bool = str(h.get("with", "")) != "" and mon != "" and _what != ""
	var old: Dictionary = {}
	if str(h.get("again_of", "")) != "" and tree != null:
		var n0 = load("res://core/table_net.gd").running(tree)
		old = n0._again_of(str(h.again_of)) if n0 != null else {}
	v.add_child(K.L(("%s's %s hits you" % [mon, _what]) if with else ("Save again: %s" % (" and ".join(old.conds).to_lower() if not old.has("does") else _what)) if not old.is_empty() else "The DM asks for a save" if h.get("ask", false) == true else ("Roll a save: %s's %s" % [by, _what] if by != "" and _what != "" else "Roll a save"),
		t.fh, 22, t.accent, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	var line := "%s save" % ab.to_upper() + ("" if _hide else " · DC %d" % _dc)
	if with and not told.is_empty():
		var tp: Array = load("res://core/play.gd").hit_parts(told)
		var tk: Array = [load("res://core/play.gd").own_type(told, tp)] + tp.map(func(p): return str(p.type))
		var hl := K.L(("%d %s" % [int(told.get("taken", 0)), " and ".join(tk.filter(func(x): return x != ""))]).strip_edges() + " · HP %d → %d" % [int(told.get("hp_was", 0)), int(told.get("hp", 0))], t.fh, 20, t.danger, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
		hl.name = "SaveHit"
		v.add_child(hl)
		if str(told.get("note", "")) != "":
			v.add_child(K.L("%d sent · %s" % [int(told.get("dmg", 0)), str(told.note)], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	elif not with and _what != "":
		line += " · " + (("%s's %s" % [mon, _what]) if not old.is_empty() and mon != "" else _what)
	v.add_child(K.L(line, t.fb, 18, t.text, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	v.add_child(K.L("Your %s save: %s" % [ab.to_upper(), ("+%d" % bonus) if bonus >= 0 else ("−%d" % -bonus)], t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER))
	# core/table_net.gd _hit_in took 2024's Exhaustion or Raise Dead's −4 off already: say so.
	var fx0: Dictionary = load("res://core/play.gd").d20_effects(ch, "save", ab) if not ch.is_empty() else {}
	if int(fx0.get("minus", 0)) > 0:
		var ml := K.L("−%d for %s, taken off already." % [int(fx0.minus), str(fx0.minus_why)], t.fb, 14, t.danger, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
		ml.name = "SaveMinus"
		v.add_child(ml)
	# Half or three-quarters cover on a DEX save (core/cover.gd), in the bonus above.
	var cov: int = load("res://core/table_net.gd").save_cover(h)
	if cov > 0:
		var cl := K.L("%s: +%d, added already." % [load("res://core/cover.gd").WORDS[cov], cov], t.fb, 14, t.success, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
		cl.name = "SaveCover"
		v.add_child(cl)
	# Bless: core/table_net.gd take_hit adds its d4 (roll only the d20).
	if not ch.is_empty() and load("res://core/item_play.gd").bless(ch) != "":
		var bl := K.L("Blessed: the app adds a d4.", t.fb, 14, t.success, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
		bl.name = "SaveBless"
		v.add_child(bl)
	var dmg := int(h.get("dmg", 0))
	var cf := str(h.get("cond_fail", ""))
	var fail := []
	# Evasion (core/play.gd evasion; core/table_net.gd take_hit does it): half on a fail, none on a success.
	var ev: String = load("res://core/play.gd").evasion(ch, ab, h.get("half", true) == true) if not ch.is_empty() and dmg > 0 else ""
	if dmg > 0:
		var pts: Array = load("res://core/play.gd").hit_parts(h)
		var kinds: Array = [load("res://core/play.gd").own_type(h, pts)] + pts.map(func(p): return str(p.type))
		fail.append(("%s%d %s" % ["half of " if ev != "" else "", dmg, " and ".join(kinds)]).strip_edges())
	# What a monster's failed save does, and for how long, in words (core/monster_saves.gd).
	var rw: Array = load("res://core/monster_saves.gd").fail_words(h.rider) if h.get("rider") is Dictionary else []
	if rw.size():
		if str(rw[0]) != "":
			fail.append(str(rw[0]))
	elif cf != "":
		fail.append(cf.to_lower().replace(", ", " and ") + (" for " + load("res://core/clock.gd").long(int(h.cond_secs)) if int(h.get("cond_secs", 0)) > 0 and cf != "Prone" else ""))
	elif str(h.get("fail", "")) != "":  # Slow, Faerie Fire: what it does, in words
		fail.append(str(h.fail).substr(0, 60))
	if int(h.get("tire", 0)) > 0 and rw.is_empty():
		fail.append("a level of Exhaustion")
	if not old.is_empty():
		var th: Array = old.then.get("conds", []) if old.get("then") is Dictionary else []
		var next: String = load("res://core/monster_saves.gd").next_words(old)
		next = ", and %ssave again %s" % ["you " if old.has("does") else "", next] if next != "" else ""
		var on := ("it goes on" if old.has("does") else "you stay %s" % " and ".join(old.conds).to_lower()) + next
		var win := "On a success it's over."
		if old.has("three"):  # Flesh to Stone, Contagion: till three of a kind
			var l3: Array = old.count.values() if old.get("count") is Dictionary else []
			th = old.three.get("then", []) if l3.count(false) == 2 else []
			on = "it stays, and you don't save again" if l3.count(false) == 2 else on
			win = "%d made, %d failed so far: three made and it's over, three failed and %s.%s" % [l3.count(true), l3.count(false),
				"you're " + " and ".join(old.three.then).to_lower() if old.three.get("then", []).size() else "it stays", "" if l3.count(true) == 2 else " On a success you save again."]
		v.add_child(K.L(win + (" On a fail: %s." % (" and ".join(th).to_lower() if th.size() else on)),
			t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	if fail.size():
		var win := ("nothing (%s)" % ev) if ev != "" else ("half" if h.get("half", true) else "nothing")
		v.add_child(K.L("On a fail: %s.%s" % [" and ".join(fail), (" On a success: %s." % win) if dmg > 0 else ""],
			t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	if rw.size() and str(rw[1]) != "":
		var ml2 := K.L(str(rw[1]), t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
		ml2.name = "SaveMore"
		v.add_child(ml2)
	# The sheet's own advantage on this save (Danger Sense, Gnome Cunning…): a reminder, not picked,
	# since most of them only count sometimes ("against effects you can see").
	var c: Dictionary = Rules.compute(ch) if not ch.is_empty() else {}
	var defs: Dictionary = c.get("defenses", {}) if c.get("defenses") is Dictionary else {}
	for a in defs.get("advantages", []):
		var s := str(a).to_lower()
		if fx0.get("adv", []).any(func(w): return s.contains(str(w).to_lower())):
			continue  # it always counts (2024's Danger Sense): on already, and said below
		if (s.contains(str(FULL.get(ab, ab)) + " saving") or s.begins_with("advantage on saving throws")) and _fits(s, h):
			v.add_child(K.L(str(a), t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	# What the conditions give this save (Restrained: a DEX save at disadvantage), picked to start.
	if not ch.is_empty():
		var net = load("res://core/table_net.gd").running(tree) if tree != null else null
		if net != null:
			_charm = net.charmer.bind(h, 24)
		var fx: Dictionary = load("res://core/play.gd").d20_effects(ch, "save", ab, "", net.save_more(ab, h) if net != null else {})
		if (fx.adv.size() > 0) != (fx.dis.size() > 0):
			_mode = 1 if fx.adv.size() > 0 else 2
			var why := ", ".join(fx.adv if _mode == 1 else fx.dis)
			var wl := K.L("%s: %s" % [why, MODES[_mode].to_lower()], t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
			wl.name = "SaveWhy"
			v.add_child(wl)
	_buttons(v)
	# 2024: "you can choose to fail the save without rolling" (SRD 5.2). 2014 doesn't say so.
	if not ch.is_empty() and load("res://core/edition.gd").of(ch) == "2024":
		var give := K.L("Fail it by choice", t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_CENTER)
		give.name = "SaveGive"
		give.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(give, func():
			if not _rolling:
				_finish({"fail": true}))
		v.add_child(give)
	return _end(v)

# An elf's "advantage on saving throws against being charmed", on the card of a save that frightens: left out when the card
# knows what a fail does and the line is about another condition (walkthrough, 2027-01-02: there in gold, it looked meant).
static func _fits(line: String, h: Dictionary) -> bool:
	var conds: Array = Array(str(h.get("cond_fail", "")).split(", ", false))
	for r in [h.get("rider"), h.get("rider", {}).get("then") if h.get("rider") is Dictionary else null, h.get("rider", {}).get("three") if h.get("rider") is Dictionary else null]:
		if r is Dictionary:
			conds += (r.get("conds", []) as Array) + (r.get("then", []) if r.get("then") is Array else [])
	var about: Array = load("res://core/play.gd").CONDITIONS.filter(func(c): return line.contains(str(c).to_lower()))
	return conds.is_empty() or about.is_empty() or about.any(func(c): return str(c) in conds)

# It comes by itself, so for a moment a tap meant for what was on the screen before does nothing: the player's own "Roll"
# landed on "I rolled" (walkthrough, 2027-01-02).
const SETTLE := 0.4

func _ready() -> void:
	var guard := Control.new()
	guard.name = "Settle"
	K.full(guard)
	guard.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(guard)
	get_tree().create_timer(SETTLE).timeout.connect(guard.queue_free)

# The dim screen under the card, and the card's column to fill.
func _begin() -> VBoxContainer:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	load("res://ui/back_rule.gd").hold(self)  # Back leaves it up: the save has to be rolled, and the map under it stays
	_v = K.VB(10)
	return _v

# Normal, Advantage or Disadvantage; Roll and I rolled.
func _buttons(v: VBoxContainer) -> void:
	_modes = K.HB(6)
	_modes.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_modes)
	_fill_modes()
	var roll := _big("Roll", true, _roll)
	roll.name = "SaveRoll"
	var own := _big("I rolled", false, _own)
	own.name = "SaveOwn"
	var row := K.HB(12, [roll, own])
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)

# The card around the column, at the bottom of the screen.
func _end(v: VBoxContainer) -> Control:
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 2.0, "shadow": true}, v, [20, 16, 20, 16])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_lift = MarginContainer.new()
	_lift.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_lift.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lift.add_theme_constant_override("margin_bottom", int(8 * K.S))
	_lift.add_child(card)
	add_child(_lift)
	resized.connect(func():
		var side := maxf(K.sheet_side(size.x), (size.x - 520 * K.S) / 2.0)
		for s in ["left", "right"]:
			_lift.add_theme_constant_override("margin_" + s, int(side)))
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)
	return self

# What a check asked for on the same card changes (ui/check_ask.gd): its kind, its name ("Stealth"), what a d20 comes
# to, and a d20 that counts as another (Reliable Talent).
func _kind() -> String:
	return "save"

func _title() -> String:
	return "%s save" % _ab.to_upper()

func _sum(n: int) -> int:
	return n + _bonus

func _counts(_r: Dictionary) -> void:
	pass

func _big(text: String, main: bool, fn: Callable) -> Control:
	var p := K.P({"fill": t.accent if main else Color(0, 0, 0, 0), "radius": 22, "border": t.accent, "bw": 1.5},
		K.L(text, t.fb, 17, t.bg.fill2 if main else t.accent, HORIZONTAL_ALIGNMENT_CENTER), [28, 10, 28, 10])
	p.custom_minimum_size.x = 140 * K.S
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _fill_modes() -> void:
	for c in _modes.get_children():
		c.name = "Gone%d" % c.get_instance_id()  # the new ones take the names
		c.queue_free()
	for i in MODES.size():
		var on := i == _mode
		var p := K.P({"fill": Color(t.accent, 0.85) if on else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.5), "bw": 1.0},
			K.L(MODES[i], t.fb, 14, t.bg.fill2 if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [12, 6, 12, 6])
		p.name = "Mode_" + MODES[i]
		K.on_tap(p, func():
			_mode = i
			_fill_modes())
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		_modes.add_child(p)

# The app rolls: one d20, or two kept higher (advantage) or lower (disadvantage).
func _roll() -> void:
	if _rolling:
		return
	var a := randi_range(1, 20)
	var b := randi_range(1, 20)
	var n := a if _mode == 0 else (maxi(a, b) if _mode == 1 else mini(a, b))
	# A halfling's 1 rolled again (core/play.gd luck_dice), one die of the two.
	var lk: Dictionary = load("res://core/play.gd").luck_dice(_ch, _kind(), [a] if _mode == 0 else [a, b], ["", "adv", "dis"][_mode]) if not _ch.is_empty() else {}
	if not lk.is_empty():
		n = int(lk.d)
		a = int(lk.dice[0])
		if _mode > 0:
			b = int(lk.dice[1])
	var r := {"n": n, "app": true}
	if _mode > 0:
		r["how"] = "%s: %d and %d" % ["advantage" if _mode == 1 else "disadvantage", a, b]
		r["dice"] = [a, b]  # (one of them may be rolled again: _question)
	if not lk.is_empty():
		r["how"] = ", ".join([str(r.get("how", "")), str(lk.said)].filter(func(x): return x != ""))
	_counts(r)
	# The 3D dice over the card, which goes on when they lie still. The card stays till then, so the DM
	# can still type a number said out loud.
	if DiceHand.on() and is_inside_tree():
		_rolling = true
		_hand.add_d20({"d": n, "dice": [a] if _mode == 0 else [a, b]})
		_hand.fly(get_tree(), _ch, {"n": _sum(int(r.n)), "what": ": " + _title()})
		await _hand.wait()
		_rolling = false
	_finish(r)

# Their own dice: the roll pad for the number (the one kept, with two).
func _own() -> void:
	visible = false
	var note := "" if _hide else "DC %d." % _dc
	if _mode == 1:
		note = ("Roll two d20s and keep the higher. " + note).strip_edges()
	elif _mode == 2:
		note = ("Roll two d20s and keep the lower. " + note).strip_edges()
	_pad = RollPad.new()
	_pad.setup(t, _title() + (" · " + _what if _what != "" else ""), "d20", _bonus, note)
	get_tree().root.add_child(_pad)
	var r: Dictionary = await _pad.done
	_pad = null
	if _sent:
		return  # the DM typed it meanwhile
	# A halfling's 1 (core/play.gd lucky): the pad asks again, and the new roll counts.
	var luck: String = load("res://core/play.gd").lucky(_ch) if not _ch.is_empty() else ""
	if luck != "" and r.has("n") and int(r.n) == 1:
		_pad = RollPad.new()
		_pad.setup(t, _title() + (" · " + _what if _what != "" else ""), "d20", _bonus, RollPad.luck_note(luck, ["", "adv", "dis"][_mode]))
		get_tree().root.add_child(_pad)
		r = await _pad.done
		_pad = null
		if _sent:
			return
		if r.has("n"):
			r["luck"] = RollPad.luck_said(luck, int(r.n), ["", "adv", "dis"][_mode])
	if r.has("n"):
		var mine := {"n": int(r.n), "how": ", ".join([MODES[_mode].to_lower() if _mode > 0 else "", str(r.get("luck", ""))].filter(func(x): return x != ""))}
		_counts(mine)
		_finish(mine)
	elif r.get("app", false):
		_roll()
	else:
		visible = true  # closed: back to the question

func _finish(r: Dictionary) -> void:
	if _sent:
		return
	_sent = true
	if _pad != null and is_instance_valid(_pad):
		_pad._finish({"cancel": true})
	# What can still help a failed save: asked on this roll before it goes on. Not on a number the DM typed
	# for them (said out loud: the DM's card is waiting on it).
	if r.has("n") and not r.get("dm", false):
		load("res://ui/dice_moment.gd").d20(get_tree() if is_inside_tree() else null, _ch, null, int(r.get("nat", r.n)), _kind())
		await _again(r)
	queue_free()
	done.emit(r)

# What can still help this save (core/again.gd: Indomitable, a monk's point, a bard's die, Stroke of Luck, Dark
# One's Own Luck), asked on this card before it goes on (core/table_net.gd take_hit): when it failed and can still
# be turned; with the DC hidden, every time, "Did it fail?" (the question would tell it). Bless's d4 is rolled here
# to know (r.b4, which take_hit keeps). Its dice are the app's when the app rolled the d20, else the player's own
# on the roll pad. Keep, or the pad closed: the save goes on as it is, nothing spent.
#   r.n the d20 that counts now, r.how what happened to it, r.insp the bard's die, r.plus [[n, name]…] the rest.
func _again(r: Dictionary) -> void:
	if _ch.is_empty() or not is_instance_valid(_v) or (Again.has(_ch, _kind()).is_empty() and Again.heroic(_ch).is_empty() and Again.lore(_ch, _title()).is_empty() and (not _charm.is_valid() or _charm.call().is_empty())):
		return
	var app: bool = r.get("app", false) == true
	var q := _question(r)
	q["real"] = not app
	if _charm.is_valid():
		q["charm"] = _charm
	var was: int = q.plus.size()
	await AgainUi.offer(get_tree(), t, _ch, q, func(box: Control):
		for c in _v.get_children():
			c.queue_free()
		_v.add_child(box)
		visible = true  # (hidden while I rolled's pad was up)
		pass, func():
		for c in _v.get_children():
			c.queue_free(), _hand if app else null, func():
		if DiceHand.on() and _hand.due.size():
			_hand.fly(get_tree(), _ch, {"n": Again.total(q), "what": ": " + _title()})
			await _hand.wait())
	r["n"] = int(q.d)
	if q.get("made", false):
		r["made"] = true  # a Ring of Evasion, a Scarab of Protection
	for p in (q.plus as Array).slice(was):
		if str(p[1]) == "Bardic Inspiration":
			r["insp"] = int(p[0])
		else:
			r["plus"] = (r.get("plus", []) as Array) + [p]
	if (q.notes as Array).size():
		r["how"] = "; ".join(([str(r.get("how", ""))] if str(r.get("how", "")) != "" else []) + q.notes)

# The roll as core/again.gd reads it. Bless's d4 is rolled here (r.b4).
func _question(r: Dictionary) -> Dictionary:
	var plus := []
	if load("res://core/item_play.gd").bless(_ch) != "":
		r["b4"] = randi_range(1, 4)
		plus.append([int(r.b4), "Bless"])
	return {"kind": "save", "ab": _ab.substr(0, 3).to_lower(), "title": _title(), "what": _what, "d": int(r.n), "dice": r.get("dice", []), "bonus": _bonus, "plus": plus,
		"might": load("res://core/class_play.gd").might(_ch, "save", _ab), "dc": 0 if _hide else _dc, "hidden": _hide, "called": true, "mode": ["", "adv", "dis"][_mode],
		"fail": str(load("res://core/play.gd").d20_effects(_ch, "save", _ab).fail)}
