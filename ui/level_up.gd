# The XP and level window, and the level-up steps (the user's pick 3, 2026-12-12:
# mockups/shots/app/xp-window-options.jpg). A tap on the XP bar opens the window: XP or Milestone
# for this character, XP to add or take away, each class's level (+ levels up, − takes back a level
# made here), and "Level up to N" when it's due. The level-up itself (also by itself when the XP gets
# there: ui/sheet.gd _level_check): the hit points (the user: "roll (the app does the roll + the
# math), i rolled (... the dice entry ... do the math), or max"; and the rules' average), an Ability
# Score Improvement or a feat at those levels, what's new from the free rules, what goes up by itself.
# The rules: core/level_up.gd.
extends RefCounted

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const LevelUp := preload("res://core/level_up.gd")
const Rewards := preload("res://core/rewards.gd")
const Multi := preload("res://core/multiclass.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const XpBar := preload("res://ui/xp_bar.gd")
const FillIn := preload("res://core/fill_in.gd")
const FillCard := preload("res://ui/fill_card.gd")
const AgentLink := preload("res://core/agent_link.gd")
const Maker := preload("res://core/maker.gd")
const Build := preload("res://core/build_plan.gd")
const Swap := preload("res://core/swap_option.gd")

var s  # the sheet (ui/sheet.gd)
var t: Dictionary
var ch: Dictionary
var holder: Control
var v: VBoxContainer
var st := {}
var _go: Control  # the Level up button (dim until the choices are made)
var _sc: ScrollContainer

static func open_xp(sheet) -> void:
	var w = load("res://ui/level_up.gd").new()
	w._start(sheet)
	w.st = {"xp": Rewards.xp_of(w.ch), "mode": LevelUp.mode(w.ch), "amt": "", "why": "", "undo": -1}
	w._fill_xp()

# ci -1: the class to suggest (the only one, else the first; chips to change it).
static func open_level(sheet, ci: int) -> void:
	var w = load("res://ui/level_up.gd").new()
	w._start(sheet)
	w.st = {"ci": maxi(0, ci), "how": "", "die": 0, "text": "", "pick": "", "up": {}, "other": "", "sub": "", "sub_text": "", "wz": "", "wz_ids": [], "wz_off": {}, "wz_note": "",
		"rolls": {}, "other_class": false, "join": "", "skill": "", "tool": "",  # another class: the row open, the one taken, what it lets you pick
		"swap": {"open": false, "gone": "", "new": ""},  # an option given up for another
		"picks": {}, "read": {}, "rest": Build.rest(w.ch), "by_plan": false}  # the choices inside the level; the build's levels to come
	if st_follows(w, ci):
		w._by_plan()
	w._fill_level()

# The plan speaks when nobody asked for a class, or for the one it's at.
static func st_follows(w, ci: int) -> bool:
	return w.st.rest.size() > 0 and (ci < 0 or str(U.ag(w.ch, "classes")[ci].get("name", "")).to_lower() == str(w.st.rest[0]["class"]).to_lower())

func _start(sheet) -> void:
	s = sheet
	t = sheet.t
	ch = sheet.ch
	v = K.VB(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	var clear := MarginContainer.new()  # clear of the scrollbar's strip
	clear.add_theme_constant_override("margin_right", int(8 * K.S))
	clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear.add_child(v)
	sc.add_child(clear)
	_sc = sc
	holder = sheet._sheet(sc)  # the dim, with the card in it
	holder.set_meta("w", self)  # keeps this alive while the window is open
	holder.name = "LevelUpWindow"
	holder.tree_exiting.connect(func():  # closed by a tap outside
		_wizard_stop()
		if _dirty:
			_dirty = false
			s._changed.call_deferred())

# As tall as it needs, up to most of the screen; then it scrolls (as the name menu does).
func _fit() -> void:
	if is_instance_valid(_sc) and is_instance_valid(v):
		_sc.custom_minimum_size.y = minf(v.get_combined_minimum_size().y, s.size.y * 0.8)

# A sheet rebuild frees its overlay, this window with it: changes made while it stays open are saved
# quietly (_save), and the sheet is redrawn when it closes, before any next window opens.
var _dirty := false

func _close() -> void:
	_wizard_stop()
	var d := _dirty
	_dirty = false
	if is_instance_valid(holder):
		holder.queue_free()  # _sheet's dim, the card in it
	if d:
		s._changed()

func _clear() -> void:
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()

func _head(text: String) -> Control:
	return K.L(text, t.fb, 11, t.text2)

func _small(text: String, col = null) -> Control:
	return K.L(text, t.fb, 12, t.text2 if col == null else col, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _line(text: String) -> Control:
	return K.L(text, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _round(sym: String, col: Color, fn: Callable, nm: String) -> Control:
	var b := K.P({"fill": Color(col, 0.14), "radius": 20, "border": Color(col, 0.6), "bw": 1.2}, K.L(sym, t.fn, 20, col, HORIZONTAL_ALIGNMENT_CENTER), 0)
	b.custom_minimum_size = Vector2(40, 40) * K.S
	b.name = nm
	K.on_tap(b, fn)
	return b

func _gold(text: String, fn: Callable, nm: String) -> Control:
	var b := K.P({"fill": t.accent, "radius": 12}, K.L(text, t.fb, 17, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [0, 12, 0, 12])
	b.name = nm
	K.on_tap(b, fn)
	return b

func _ddb_note() -> void:
	if str(U.dg(ch, "meta").get("source", "")) == "dndbeyond-pdf":
		v.add_child(K.P({"fill": Color(t.accent, 0.08), "radius": 10, "border": Color(t.accent, 0.3), "bw": 1.0},
			_small("This character was read from a PDF. The level's features come with their words, but the app doesn't add every number they change (a faster speed, a counter for a new use). For those, level up on D&D Beyond too and open its new PDF.", t.text), [12, 8, 12, 8]))
		return
	if str(U.dg(ch, "meta").get("source", "")) != "dndbeyond":
		return
	v.add_child(K.P({"fill": Color(t.accent, 0.08), "radius": 10, "border": Color(t.accent, 0.3), "bw": 1.0},
		_small("The choices inside a new feature (an invocation, a fighting style) come from D&D Beyond: level up there too, then Refresh (tap your name). New spells: pick them on the Spells tab here, or there. A Refresh keeps what you did here.", t.text), [12, 8, 12, 8]))

# ---------- the XP and level window ----------

func _fill_xp() -> void:
	_clear()
	var lv := Rewards.level_of(ch)
	var sw := K.HB(6, [s._toggle("XP", st.mode == "xp", t.accent, func():
		st.mode = "xp"
		_fill_xp()), s._toggle("Milestone", st.mode == "milestone", t.accent, func():
		st.mode = "milestone"
		_fill_xp())])
	v.add_child(K.HB(8, [K.expand(K.L("Experience and level", t.fh, 20, t.text)), K.center_v(sw)]))
	if st.mode == "xp":
		v.add_child(_head("EXPERIENCE"))
		v.add_child(K.HB(6, [K.L(XpBar.n(int(st.xp)), t.fn, 32, t.text), K.center_v(K.L("XP", t.fb, 15, t.text2))]))
		var bar: Control = XpBar.new().setup(t, ch, 12)
		bar.xp_shown = int(st.xp)
		bar.mode_shown = "xp"
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(bar)
		var more := ""
		if lv >= 20:
			more = "The highest level"
		elif Rewards.level_for(int(st.xp)) > lv:
			more = "Level %d is ready" % (lv + 1)
		else:
			more = "%s more for level %d (%s)" % [XpBar.n(Rewards.next_xp(lv) - int(st.xp)), lv + 1, XpBar.n(Rewards.next_xp(lv))]
		v.add_child(K.HB(8, [_small("Level %d" % lv), K.expand(K.gap(0)), _small(more)]))
		v.add_child(K.L("Add or take away", t.fb, 14, t.text))
		var le := LineEdit.new()
		le.name = "XpAmount"
		le.text = str(st.amt)
		le.placeholder_text = "300"
		le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
		K.field(le, t, 18, 8)
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.text_changed.connect(func(x: String): st.amt = x)
		var add := func(sign: int):
			var n := absi(str(st.amt).to_int())
			if n > 0:
				st.xp = maxi(0, int(st.xp) + sign * n)
				st.amt = ""
				_fill_xp()
		v.add_child(K.HB(8, [_round("−", t.danger, add.bind(-1), "XpMinus"), le, _round("+", t.success, add.bind(1), "XpPlus")]))
	else:
		v.add_child(_small("Milestone levelling: no XP. When your DM says you go up a level, tap Level up.", t.text))
	# The levels
	v.add_child(K.gap(2))
	v.add_child(_head("LEVELS"))
	var cls: Array = U.ag(ch, "classes")
	for ci in cls.size():
		var c: Dictionary = cls[ci]
		var nm := str(c.get("name", "?")) + ((" (%s)" % str(c.subclass)) if U.truthy(c.get("subclass")) else "")
		var row := K.HB(8, [K.expand(K.L(nm, t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})),
			K.center_v(_round("−", t.text2, _undo_ask.bind(ci), "LvMinus%d" % ci)), K.center_v(K.L(str(int(U.num(c.get("level")))), t.fn, 20, t.text, HORIZONTAL_ALIGNMENT_CENTER)),
			K.center_v(_round("+", t.accent, _to_level.bind(ci), "LvPlus%d" % ci))])
		v.add_child(K.P({"fill": t.card.fill, "radius": 12}, row, [12, 6, 8, 6]))
		if int(st.undo) == ci:
			var r := LevelUp.last_of(ch, ci)
			v.add_child(_small("Take back %s %d%s? Its %d hit points, and what it added (scores, a feat, features, slots), go too." % [str(c.get("name", "")), int(r.get("to", 0)),
				", and the class with it" if int(r.get("from", 1)) == 0 else "", int(r.get("hp_add", 0))], t.text))
			var swapped := Swap.said(r)
			if swapped.size():
				v.add_child(_small("%s comes back, and %s goes." % [swapped[1], swapped[0]], t.text))
			v.add_child(K.HB(10, [s._button("Keep it", t.roll_btn, t.text, func():
				st.undo = -1
				_fill_xp()), s._button("Take it back", t.roll_btn, t.danger, func():
				LevelUp.undo(ch, ci)
				st.undo = -1
				_save()
				_fill_xp())]))
	if str(st.why) != "":
		v.add_child(_small(str(st.why), t.text))
	if Build.can_follow(ch):
		var rest := Build.rest(ch)
		var b := U.dg(ch, "build")
		var bl := K.P({"fill": Color(t.accent, 0.08), "radius": 12, "border": Color(t.accent, 0.35), "bw": 1.0}, K.HB(8, [K.expand(K.VB(0, [
			K.L("Follow a build" if b.is_empty() else "Your build: " + Build.title(b), t.fb, 14.5, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
			_small("Plan the levels to come. The app keeps it with you." if b.is_empty() else ("Next: %s %d. %s" % [rest[0]["class"], int(rest[0].to), rest[0].line] if rest.size() else "Done: every level of it is yours."))])),
			K.center_v(K.icon("chevron", t.accent, 13))]), [12, 8, 12, 9])
		bl.name = "BuildRow"
		K.on_tap(bl, _open_plan)
		v.add_child(bl)
	if lv < 20 and (st.mode == "milestone" or Rewards.level_for(int(st.xp)) > lv):
		v.add_child(_gold("Level up to %d  ›" % (lv + 1), func():
			_keep()
			_close()
			open_level(s, -1), "LevelUpGo"))
	_ddb_note()
	v.add_child(K.HB(10, [s._button("Cancel", t.roll_btn, t.text, _close), s._button("Save", t.roll_btn, t.accent, func():
		_keep()
		_close())]))
	_fit()
	_fit.call_deferred()

func _undo_ask(ci: int) -> void:
	var newest := LevelUp.newest(ch)
	var mine := LevelUp.last_of(ch, ci)
	if not mine.is_empty() and str(mine.id) != str(newest.get("id", "")):
		st.why = "Take back %s %d first: it came after." % [str(newest.get("class", "")), int(newest.get("to", 0))]
		st.undo = -1
	elif mine.is_empty():
		var c: Dictionary = U.ag(ch, "classes")[ci]
		var from := "D&D Beyond: change it there, then Refresh" if str(U.dg(ch, "meta").get("source", "")) == "dndbeyond" else ("making the character" if ch.get("made") is Dictionary else "your import")
		st.why = "%s %d came from %s. − takes back only a level-up made here." % [str(c.get("name", "")), int(U.num(c.get("level"))), from]
		st.undo = -1
	else:
		st.why = ""
		st.undo = ci
	_fill_xp()

func _to_level(ci: int) -> void:
	_keep()
	_close()
	open_level(s, ci)

# The XP and the choice of XP or milestone, onto the character.
func _keep() -> void:
	if not (ch.get("identity") is Dictionary):
		ch["identity"] = {}
	var was := Rewards.xp_of(ch)
	ch.identity["xp"] = int(st.get("xp", was))
	LevelUp.set_mode(ch, str(st.get("mode", LevelUp.mode(ch))))
	# Taken below a level the pop-up asked about: it may ask again when the XP is back.
	if int(st.get("xp", was)) < was and LevelUp.asked(ch) > Rewards.level_for(int(st.xp)):
		ch.identity["levelAsked"] = Rewards.level_of(ch)
	_save()

func _save() -> void:
	s._changed_quiet()
	_dirty = true

# ---------- the level-up ----------

func _fill_level() -> void:
	_clear()
	_go = null
	var p := LevelUp.plan(_who(), _ci())
	var to_total := Rewards.level_of(ch) + 1
	v.add_child(K.L("Level %d!" % to_total, t.fh, 26, t.accent))
	if to_total <= 20 and st.rest.size():
		_plan_part()
	if to_total <= 20 and not st.by_plan:
		_class_part()
	if st.other_class and str(st.join) == "":
		_go = s._button("Level up", t.roll_btn, t.accent, func(): pass)
		_go.name = "LevelUpDo"
		_go.modulate.a = 0.45
		v.add_child(K.HB(10, [s._button("Not now", t.roll_btn, t.text, _not_now.bind(to_total)), _go]))
		_fit()
		_fit.call_deferred()
		return
	if not p.ok:
		v.add_child(_line(str(p.why)))
		v.add_child(K.HB(10, [s._button("Close", t.roll_btn, t.text, _close)]))
		_fit()
		return
	if Rewards.xp_of(ch) > 0 and LevelUp.mode(ch) == "xp":
		v.add_child(_small("You have %s XP." % XpBar.n(Rewards.xp_of(ch))))
	_hp_part(p)
	if p.joins:
		_training_part(p)
	_sub_part(p)
	if str(p.asi) != "":
		_asi_part(p)
	for a in _asks(p):
		_ask_part(a)
	_swap_part(p)
	_new_part(p)
	_wizard_part(p)
	_auto_part(p)
	_coming_part(to_total)
	_ddb_note()
	var adding := _ticked().size()
	_go = s._button("Level up" if adding == 0 else "Level up, add %d" % adding, t.roll_btn, t.accent, func():
		if _ready(p):
			_apply(p))
	_go.name = "LevelUpDo"
	v.add_child(K.HB(10, [s._button("Not now", t.roll_btn, t.text, _not_now.bind(to_total)), _go]))
	_dim_go(p)
	_fit()
	_fit.call_deferred()

func _not_now(to_total: int) -> void:
	LevelUp.mark_asked(ch, to_total)
	if s.storage != null:
		s.storage.save(ch)
	_close()

# Who levels up, for core/level_up.gd: the character, with the class being taken now at level 0.
func _who() -> Dictionary:
	return ch if str(st.join) == "" else Multi.joined(ch, str(st.join))

func _ci() -> int:
	return int(st.ci) if str(st.join) == "" else U.ag(ch, "classes").size()

# Which class goes up: one the character has, or another (SRD 5.1 and 5.2, "Multiclassing"): those the
# scores allow first, the others with what they ask for. A DM may allow one anyway: it's said, not blocked.
func _class_part() -> void:
	var cls: Array = U.ag(ch, "classes")
	v.add_child(_head("WHICH CLASS"))
	var chips := []
	for i in cls.size():
		var c: Dictionary = cls[i]
		chips.append(s._toggle("%s %d → %d" % [str(c.get("name", "")), int(U.num(c.get("level"))), int(U.num(c.get("level"))) + 1], not st.other_class and i == int(st.ci), t.accent, _switch.bind(i, false, "")))
	var oth: Control = s._toggle("Another class…", st.other_class, t.accent, _switch.bind(int(st.ci), true, ""))
	oth.name = "OtherClass"
	chips.append(oth)
	v.add_child(s._chip_flow(chips))
	if not st.other_class:
		return
	var why := []
	var more := []
	var allowed := 0
	for o in Multi.offers(ch):
		var can: bool = o.why.is_empty()
		allowed += int(can)
		var chip: Control = s._toggle(str(o.name) if can else "%s · %s" % [o.name, o.needs], st.join == o.name, t.accent if can else t.danger, _switch.bind(int(st.ci), true, "" if st.join == o.name else str(o.name)))
		chip.name = "Join_" + str(o.name)
		if not can and st.join != o.name:
			chip.modulate.a = 0.6
		more.append(chip)
		if st.join == o.name:
			why = o.why
	v.add_child(s._chip_flow(more))
	if why.size():
		_not_allowed(why)
	elif str(st.join) == "":
		v.add_child(_small("Your new level goes to this class, and the ones you have stay as they are. The rules ask for 13 in the main scores of every class you have and the new one." if allowed > 0
			else "The rules ask for 13 in the main scores of every class you have and the new one: your scores don't reach that for any yet."))

func _switch(ci: int, other: bool, join: String) -> void:
	_reset(ci, other, join)
	_fill_level()

func _reset(ci: int, other: bool, join: String) -> void:
	st.ci = ci
	st.other_class = other
	st.join = join
	st.pick = ""
	st.up = {}
	st.sub = ""
	st.skill = ""
	st.tool = ""
	st.sub_text = ""
	st.other = ""
	st.picks = {}
	st.read = {}
	st.swap = {"open": false, "gone": "", "new": ""}
	st.by_plan = false
	st.how = ""  # another class's hit die may be another size; one rolled is remembered by its size (_hp_part)
	st.die = 0

func _not_allowed(why: Array) -> void:
	var w := _small("The rules don't allow this one yet: %s. Take it only if your DM says so." % "; ".join(why), t.danger)
	w.name = "JoinWarning"
	v.add_child(w)

# ---------- by the build (core/build_plan.gd; mockups/shots/app/creator-build-flow.jpg, 4) ----------

# This level as the plan has it: its class, and what it picked for it, each still to change.
func _by_plan() -> void:
	var r: Dictionary = st.rest[0]
	var step: Dictionary = r.step
	var ci := Multi.names(ch).map(func(n): return n.to_lower()).find(str(r["class"]).to_lower())
	_reset(maxi(0, ci), ci < 0, "" if ci >= 0 else str(r["class"]))
	st.by_plan = true
	st.picks = U.dg(step, "picks").duplicate(true)
	st.skill = str(step.get("skill", ""))
	st.tool = str(step.get("tool", ""))
	var p := LevelUp.plan(_who(), _ci())
	if not p.ok:
		return
	if str(step.sub) != "" and p.choose_sub.size():
		var known: bool = p.choose_sub.any(func(o): return str(o.name) == str(step.sub))
		st.sub = str(step.sub) if known else "other"
		st.sub_text = "" if known else str(step.sub)
	var feat := str(step.get("feat", ""))
	if str(p.asi) != "" and (feat != "" or step.has("up")):
		st.pick = "asi" if feat == "" else (feat if not _feat(p, feat).is_empty() else "other")
		st.other = feat if st.pick == "other" else ""
		var own := Rules.own_scores(ch)
		for a in U.dg(step, "up"):
			var n := mini(int(U.num(step.up[a])), LevelUp.feat_cap(ch, feat, str(a)) - int(own[a]))
			if n > 0:
				st.up[Rules.FULL[a]] = n

func _plan_part() -> void:
	var r: Dictionary = st.rest[0]
	var said := func(more: String) -> String:
		var bits := U.ag(ch, "classes").map(func(c): return "%s %d" % [c.name, int(U.num(c.level)) + (1 if str(c.name).to_lower() == more.to_lower() else 0)])
		if more != "" and not Multi.names(ch).any(func(n): return n.to_lower() == more.to_lower()):
			bits.append(more + " 1")
		return " / ".join(bits)
	v.add_child(_line("%s  →  %s" % [said.call(""), said.call(str(r["class"]))] if st.by_plan else said.call("")))
	v.add_child(_head("YOUR BUILD SAYS"))
	var others: Array = U.ag(ch, "classes").filter(func(c): return str(c.name).to_lower() != str(r["class"]).to_lower())
	for x in [["PlanSays", "%s %d" % [r["class"], int(r.to)], str(r.line), st.by_plan, func():
			_by_plan()
			_fill_level()],
			["PlanElse", "Something else", ("%s %d, or another class. " % [others[0].name, int(U.num(others[0].level)) + 1] if others.size() else "Another class. ") + "The plan waits where it is.", not st.by_plan, _switch.bind(0, false, "")]]:
		var on: bool = x[3]
		var card := K.P({"fill": Color(t.accent, 0.14) if on else t.card.fill, "radius": 13, "border": t.accent if on else Color(t.text2, 0.25), "bw": 1.5 if on else 1.0},
			K.HB(10, [K.expand(K.VB(1, [K.L(x[1], t.fh, 17, t.accent if on else t.text), _small(x[2])])), K.center_v(K.icon("check", t.accent, 15) if on else K.gap(15, 15))]), [13, 9, 13, 10])
		card.name = x[0]
		K.on_tap(card, x[4])
		v.add_child(card)
	if st.by_plan and str(st.join) != "":
		var why := Multi.why_not(Multi.scores_of(ch), Multi.names(ch), str(st.join))
		if why.size():
			_not_allowed(why)

# The next few levels of it, and the whole of it.
func _coming_part(to_total: int) -> void:
	if st.rest.is_empty():
		return
	var next: Array = (st.rest.slice(1, 4) if st.by_plan else st.rest.slice(0, 3))
	v.add_child(K.gap(2))
	if next.size():
		v.add_child(_head("COMING UP"))
		for i in next.size():
			v.add_child(K.HB(10, [K.L("Level %d: %s %d" % [to_total + 1 + i, next[i]["class"], int(next[i].to)], t.fb, 14, t.text), K.expand(K.L(str(next[i].line), t.fb, 12.5, t.text2, HORIZONTAL_ALIGNMENT_RIGHT, {"clip": true}))]))
	var all := K.L("See the whole plan ›", t.fb, 14, t.accent)
	all.name = "PlanAll"
	K.on_tap(all, _open_plan)
	v.add_child(K.HB(0, [all, K.expand(Control.new())]))

# The plan's own page, over this window (ui/make_build.gd).
func _open_plan() -> void:
	var mq: Control = load("res://ui/make_quick.gd").new().setup_plan(t, ch)
	mq.kept.connect(func(b: Dictionary):
		if b.is_empty():
			ch.erase("build")
		else:
			ch["build"] = b
		_save()
		mq.queue_free()
		if st.has("xp"):
			_fill_xp()
			return
		st.rest = Build.rest(ch)
		if st.rest.size():
			_by_plan()
		else:
			st.by_plan = false
		_fill_level())
	holder.get_parent().add_child(mq)

# ---------- the choices inside the level ----------

# core/maker.gd asks, for a character made here or a class taken here. D&D Beyond's come with a Refresh.
func _asks(p: Dictionary) -> Array:
	var of_feat := Maker.feat_asks(_who(), str(st.pick) if str(p.asi) != "" else "", {"mods": _trained(p), "picks": st.picks})  # Skilled's three skills
	if not (ch.get("made") is Dictionary or p.joins or U.ag(ch, "classes")[int(st.ci)].get("joined", false)):
		return of_feat
	var now := _who()
	var rec := _so_far(p)
	var swap := _swap(p)  # with one given up for another, the level's own choices are the ones left then
	if swap.size():
		now = Swap.done(Swap.beside(now, rec), _ci(), swap)
		rec["swap"] = swap
	return of_feat + Maker.asks(now, _ci(), int(p.to), "" if str(st.sub) in ["", "other"] else str(st.sub), rec)

func _trained(p: Dictionary) -> Array:
	return Multi.trained(p.gains, str(st.skill), str(st.tool)) if p.joins else []

# This level's record as it stands, with its feat (core/level_up.gd so_far).
func _so_far(p: Dictionary) -> Dictionary:
	return LevelUp.so_far(_who(), p, _trained(p), st.picks, _feat_now(p))

# The feat picked for this level, as LevelUp.apply takes it; {} for none (a score raised instead).
func _feat_now(p: Dictionary) -> Dictionary:
	if str(p.asi) == "" or str(st.pick) in ["", "asi"]:
		return {}
	if st.pick == "other":
		return {"name": str(st.other).strip_edges(), "text": ""}
	var f := _feat(p, str(st.pick))
	return {"name": str(f.get("name", st.pick)), "text": str(f.get("text", ""))}

# ---------- one you know for another (core/swap_option.gd; the user's pick A, 2026-12-26) ----------

# The swap as it stands, {} until both are picked (or when the rules don't allow it any more).
func _swap(p: Dictionary) -> Dictionary:
	if not st.swap.open:
		return {}
	var picks := {}
	for k in st.picks:
		if str(k).begins_with("swap_"):
			picks[str(k).trim_prefix("swap_")] = st.picks[k]
	return Swap.good(Swap.beside(_who(), _so_far(p)), _ci(), int(p.to), {"gone": st.swap.gone, "new": st.swap.new, "picks": picks}, U.ag(st.picks, "pact"))

func _swap_to(gone: String, new_one: String, open := true) -> void:
	st.swap = {"open": open, "gone": gone, "new": new_one}
	for box in [st.picks, st.read]:  # the choices inside the one that was lit
		for k in box.keys():
			if str(k).begins_with("swap_"):
				box.erase(k)
	_refill()

func _swap_part(p: Dictionary) -> void:
	var mine := Swap.mine(_who(), _ci())
	if mine.is_empty():
		return
	var k := Swap.kind(_who(), _ci())
	var one: bool = k.key == "style"
	if not st.swap.open:
		var more: Control = s._toggle(("Swap your fighting style" if one else "Swap one you know") + "  ▾", false, t.accent, _swap_to.bind(str(mine[0].id) if one else "", ""))
		more.name = "SwapOpen"
		v.add_child(s._chip_flow([more]))
		return
	var gone := str(st.swap.gone)
	v.add_child(K.gap(2))
	v.add_child(_head("SWAP YOUR FIGHTING STYLE" if one else "SWAP ONE YOU KNOW: WHICH ONE GOES?"))
	var chips := []
	var kept := []
	for m in mine:
		var chip: Control
		if m.id == gone:
			chip = _gone_chip(str(m.name), _swap_to.bind("", "") if not one else Callable())
		elif m.why != "":
			chip = s._toggle(str(m.name), false, t.accent, func(): pass)
			chip.modulate.a = 0.45
			kept.append("%s stays: %s." % [m.name, m.why])
		else:
			chip = s._toggle(str(m.name), false, t.accent, _swap_to.bind(str(m.id), ""))
		chip.name = "Gone_" + _plain(str(m.id))
		chips.append(chip)
	v.add_child(s._chip_flow(chips))
	for x in kept:
		v.add_child(_small(x))
	if gone != "":
		v.add_child(_head("AND WHAT COMES INSTEAD?"))
		var who := Swap.beside(_who(), _so_far(p))  # not what the level's feat brings already
		var from := Swap.instead(who, _ci(), int(p.to), gone, U.ag(st.picks, "pact"))
		var text := ""
		chips = []
		for e in from:
			var lit: bool = e.id == st.swap.new
			var chip: Control = s._toggle(str(e.name), lit, t.accent, _swap_to.bind(gone, "" if lit else str(e.id)))
			chip.name = "New_" + _plain(str(e.id))
			chips.append(chip)
			if lit:
				text = "%s: %s" % [e.name, e.text]
		v.add_child(s._chip_flow(chips))
		v.add_child(_small(text, t.text) if text != "" else _small("Tap the one you want. Until then, nothing is swapped."))
		var swap := _swap(p)
		if swap.size():
			for a in Swap.inner(who, _ci(), gone, str(swap.new), swap.picks):
				a.key = "swap_" + str(a.key)
				_ask_part(a)
	var keep: Control = s._toggle("Keep it" if one else "Keep them all", false, t.accent, _swap_to.bind("", "", false))
	keep.name = "SwapKeep"
	v.add_child(s._chip_flow([keep]))

static func _plain(id: String) -> String:
	return id.replace(" ", "").replace("'", "").replace(":", "")

# The one that goes: struck through, a tap keeps it after all.
func _gone_chip(text: String, fn: Callable) -> Control:
	var l := K.L(text, t.fb, 14, t.danger)
	var line := ColorRect.new()
	line.color = t.danger
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	line.offset_top = -0.75 * K.S
	line.offset_bottom = 0.75 * K.S
	var c: Control = K.P({"fill": Color(t.danger, 0.10), "radius": 14, "border": t.danger, "bw": 1.4}, l, [12, 6, 12, 6])
	if fn.is_valid():
		K.on_tap(c, fn)
	return c

# One of them: the app's pick lit until the player taps another (as many as the rules give; the oldest lets
# go), and the words of what's lit, or of the last one tapped.
func _ask_part(a: Dictionary) -> void:
	var ids: Array = a.from.map(func(e): return e.id)
	var on: Array = U.ag(st.picks, a.key).filter(func(x): return x in ids).slice(0, int(a.n))
	if not st.picks.has(a.key) or (st.by_plan and not st.read.has(a.key)):
		for x in a.pick:
			if on.size() < int(a.n) and not x in on:
				on.append(x)
	st.picks[a.key] = on
	v.add_child(K.gap(2))
	v.add_child(_head(str(a.title).to_upper() + ("" if int(a.n) == 1 else ": PICK %d" % int(a.n))))
	var chips := []
	var folded := {}  # Skilled's tools: under their kinds, once asked for
	for e in a.from:
		var chip: Control = s._toggle(str(e.name), e.id in on, t.accent, func():
			var now: Array = on.duplicate()
			if e.id in now:
				now.erase(e.id)
			else:
				now.append(e.id)
				if now.size() > int(a.n):
					now.pop_front()
			st.picks[a.key] = now
			st.read[a.key] = e.id
			_refill())
		chip.name = "Pick_" + str(e.id).replace(" ", "").replace("'", "")
		if e.get("tool", false):
			folded[e.id] = chip
		else:
			chips.append(chip)
	v.add_child(s._chip_flow(chips))
	if folded.size() and not st.read.get(str(a.key) + "_tools", false) and not folded.keys().any(func(x): return x in on):
		for x in folded.values():
			x.free()
		var more: Control = s._toggle("Or tools  ▾", false, t.accent, func():
			st.read[str(a.key) + "_tools"] = true
			_refill())
		more.name = "OrTools"
		v.add_child(s._chip_flow([more]))
	elif folded.size():
		for p in load("res://core/maker.gd").tool_parts(folded.keys()):
			v.add_child(_small(str(p[0])))
			v.add_child(s._chip_flow(p[1].map(func(x): return folded[x])))
	var read := str(st.read.get(a.key, on[0] if int(a.n) == 1 and on.size() else ""))
	for e in a.from:
		if e.id == read and str(e.text) != "":
			v.add_child(_small("%s: %s" % [e.name, e.text], t.text))
	if on.size() < int(a.n):
		v.add_child(_small("%d more to pick: left like this, the app picks." % (int(a.n) - on.size())))

# What a class that isn't your first trains you in (core/multiclass.gd gains), and the skill or the
# instrument it lets you pick.
func _training_part(p: Dictionary) -> void:
	var g: Dictionary = p.gains
	v.add_child(K.gap(2))
	v.add_child(_head("TRAINING"))
	v.add_child(_line(", ".join(g.prof.map(func(x): return U.title(x).replace("Thieves Tools", "Thieves' Tools")))) if g.prof.size() else _small("No new weapons or armor.", t.text))
	for pick in [["skill", "skills", "And one skill:"], ["tool", "tools", "And one instrument:"]]:
		if (g[pick[1]] as Array).is_empty():
			continue
		if str(st[pick[0]]) == "":
			st[pick[0]] = str(g[pick[0]])
		v.add_child(_small(pick[2]))
		var chips := []
		for x in g[pick[1]]:
			var chip: Control = s._toggle(U.title(x), st[pick[0]] == x, t.accent, func():
				st[pick[0]] = x
				_refill())
			chip.name = "Train_" + str(x)
			chips.append(chip)
		v.add_child(s._chip_flow(chips))
	v.add_child(_small("A second class trains you in less than a first one does, and in no saving throws."))

# Hit points: the app's roll, the player's own dice, the rules' average, or the most.
func _hp_part(p: Dictionary) -> void:
	var die := int(p.die)
	v.add_child(K.gap(2))
	v.add_child(_head("HIT POINTS · d%d" % die))
	if st.rolls.has(die):  # rolled already, for this class or another with the same die: it stands
		st.merge(st.rolls[die], true)
	var locked: bool = str(st.how) in ["roll", "own"]
	if not locked:
		var roll: Control = s._toggle("Roll", false, t.accent, func():
			_roll_hp(die))
		var own: Control = s._toggle("I rolled", false, t.accent, func():
			var con: int = int(Rules.compute(ch).hitPoints.con)
			var r: Dictionary = await RollPad.ask(s.get_tree(), t, "Hit points · %s %d" % [p["class"], int(p.to)], "1d%d" % die, con)
			if r.has("n"):
				var said := "Your d%d showed %d" % [die, clampi(int(r.n), 1, die)]
				st.rolls[die] = {"how": "own", "die": clampi(int(r.n), 1, die), "text": said}
				_set_hp("own", clampi(int(r.n), 1, die), said)
			elif r.get("app", false):
				_roll_hp(die))
		var avg: Control = s._toggle("Average (%d)" % LevelUp.average(die), st.how == "avg", t.accent, func(): _set_hp("avg", LevelUp.average(die), "The average, %d" % LevelUp.average(die)))
		var mx: Control = s._toggle("Max (%d)" % die, st.how == "max", t.accent, func(): _set_hp("max", die, "The most, %d" % die))
		roll.name = "HpRoll"
		own.name = "HpOwn"
		avg.name = "HpAvg"
		mx.name = "HpMax"
		var chips := [roll, own, avg, mx]
		var most := _max_ok()
		if not most:
			chips.erase(mx)
			mx.free()
		v.add_child(s._chip_flow(chips))
		if str(st.how) == "":
			v.add_child(_small("Roll: the app rolls the d%d. I rolled: your own die. Average: the rules' fixed number.%s Your CON is added either way." % [die, " Max: your table's rule." if most else ""]))
	if str(st.how) != "":
		var hp: Array = LevelUp.max_after(_who(), _ci(), int(st.die), _hp_mods(p))
		var res := K.L("%s: %d more hit points, %d → %d" % [str(st.text), int(hp[2]), int(hp[0]), int(hp[1])], t.fn, 15, t.success, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		res.name = "HpResult"
		v.add_child(res)
		var con: int = int(Rules.compute(ch).hitPoints.con)
		var counts := LevelUp.counted(_who(), int(st.die))
		v.add_child(_small("The d%d's %d, %s CON%s%s." % [die, int(st.die), U.signed(con), ": a level gives 1 at least" if counts != int(st.die) else "",
			" and what adds per level" if int(hp[2]) != counts + con else ""]))

# Whether Max is offered: the table's house rule (core/table_net.gd max_hp) while at one; away from a
# table the player knows their own.
func _max_ok() -> bool:
	var net = load("res://core/table_net.gd").running(s.get_tree())
	return net == null or net.role == "" or net.house_rule("max_hp") == "on"

# What this level itself adds to the hit points (a draconic sorcerer's per level, a level 20 barbarian's CON),
# for the line above.
func _hp_mods(p: Dictionary) -> Array:
	var con: Array = [{"type": "bonus", "subType": "constitution-score", "value": int(st.up["constitution"])}] if int(st.up.get("constitution", 0)) > 0 else []  # picked just now
	if not (ch.get("made") is Dictionary or p.joins):
		return con
	var sub := str(st.sub) if str(st.sub) != "" else str(p.sub)
	return con + (Maker.class_mods(LevelUp.year(ch), str(p["class"]), sub, int(p.to)) + Maker.sub_mods(LevelUp.year(ch), str(p["class"]), sub, int(p.sub_since), int(p.to))).filter(func(m): return m.subType in ["hit-points-per-level", "constitution-score"])

# The app's die, once: it counts as it's rolled, and shows when it lands.
func _roll_hp(die: int) -> void:
	if str(st.how) in ["roll", "own"]:
		return
	Play.take_dice()
	var n := clampi(int(Play.roll("1d%d" % die).get("total", 1)), 1, die)
	st.how = "roll"
	st.die = n
	st.text = "Rolled %d on the d%d" % [n, die]
	st.rolls[die] = {"how": "roll", "die": n, "text": st.text}
	s._show_dice(Play.take_dice(), {}, {"n": n, "what": ": hit points"})
	s._hand.then(_fill_level)

func _set_hp(how: String, die: int, text: String) -> void:
	if str(st.how) == "roll":
		return  # rolled, the die still on its way
	st.how = how
	st.die = die
	st.text = text
	_fill_level()

# An Ability Score Improvement (2014), a feat (2024; the Ability Score Improvement is one), or an
# Epic Boon or any other feat (2024, level 19). The feats they qualify for offered (core/level_up.gd
# feats), and what the others ask for in a line; another one by its name.
func _asi_part(p: Dictionary) -> void:
	var y := LevelUp.year(ch)
	var kind := str(p.asi)
	var feats := LevelUp.feats(ch, kind, int(p.total_to))
	v.add_child(K.gap(2))
	v.add_child(_head("AN EPIC BOON, OR ANOTHER FEAT" if kind == "boon" else ("A FEAT" if y == "2024" else "ABILITY SCORE IMPROVEMENT")))
	if str(st.pick) == "":
		st.pick = "asi" if kind == "asi" else (str(feats[0].name) if feats.size() else "other")
	var chip := func(f: Dictionary) -> Control: return s._toggle(str(f.name), st.pick == str(f.name), t.accent, _pick.bind(str(f.name)))
	if kind == "boon":
		v.add_child(s._chip_flow(feats.filter(func(x): return str(x.get("type", "")) == "epic-boon").map(chip)))
		v.add_child(_small("Or another feat you qualify for:"))
	var chips := []
	chips.append(s._toggle("Ability Score Improvement" if y == "2024" else "+2, or +1 and +1", st.pick == "asi", t.accent, _pick.bind("asi")))
	for f in feats:
		if kind != "boon" or str(f.get("type", "")) != "epic-boon":
			chips.append(chip.call(f))
	chips.append(s._toggle("Another feat…", st.pick == "other", t.accent, _pick.bind("other")))
	v.add_child(s._chip_flow(chips))
	var missed := LevelUp.feats_missed(ch, kind, int(p.total_to))
	if missed.size():
		v.add_child(_small("Not yet: %s." % ", ".join(missed)))
	var feat_name := "" if st.pick == "asi" else (str(st.other) if st.pick == "other" else str(st.pick))
	var cap := LevelUp.feat_cap(ch, feat_name)
	var limit := 2
	var from = "any"
	if st.pick == "asi":
		var hi_cap := Rules.ABILS.any(func(a): return LevelUp.feat_cap(ch, "", a) > cap)
		v.add_child(_small("Tap a score: +2 to one, or +1 to two (%s)." % ("up to each score's maximum" if hi_cap else "%d at most" % cap)))
	elif st.pick == "other":
		var le := LineEdit.new()
		le.name = "FeatName"
		le.text = str(st.other)
		le.placeholder_text = "Its name, from your rulebook"
		K.field(le, t, 15, 8)
		le.text_changed.connect(func(x: String):
			st.other = x
			for k in st.up.keys():  # a boon's 21 isn't another feat's
				if int(Rules.own_scores(ch)[str(k).substr(0, 3)]) + int(st.up[k]) > LevelUp.feat_cap(ch, x, str(k)):
					st.up.erase(k)
			_dim_go(p))
		v.add_child(le)
		v.add_child(_from_book("feats", {"name": str(st.other)}, func(e: Dictionary):
			st.pick = str(e.name)
			st.up = {}))
		v.add_child(_small("Most feats add 1 to a score: tap it if yours does."))
		limit = 1
	else:
		var f := _feat(p, str(st.pick))
		var txt := str(f.get("text", ""))
		var pre := str(f.get("prereq", ""))
		var shown := (("Needs %s. " % pre) if pre != "" else "") + (txt.substr(0, 220) + ("…" if txt.length() > 220 else ""))
		var info := _small(shown, t.text)
		v.add_child(info)
		if txt.length() > 220:
			var more := K.L("Read it all ›", t.fb, 13, t.accent)
			K.on_tap(more, func(): s._info_sheet(str(f.name), t.accent, txt, [["OK", t.text, func(): pass]]))
			v.add_child(more)
		limit = 1 if f.get("asi") is Dictionary else 0
		if f.get("asi") is Dictionary:
			from = f.asi.get("from", "any")
			v.add_child(_small("And +1 to %s (%d at most):" % ["one score" if str(from) == "any" else " or ".join((from as Array).map(func(a): return str(a).capitalize())), cap]))
	if limit > 0:
		# The character's own scores: what's worn (Gauntlets of Ogre Power's 19) or a Wild Shape beast's isn't
		# what a level raises.
		var own := Rules.own_scores(ch)
		var shown: Dictionary = Rules.compute(ch).abilities
		var chips2 := []
		for a in Rules.ABILS:
			var full: String = Rules.FULL[a]
			if from is Array and not (full in from):
				continue
			var score := int(own[a])
			var inc := int(st.up.get(full, 0))
			var label := "%s %d" % [Rules.SHORT[a], score] + ((" → %d" % (score + inc)) if inc > 0 else "")
			var up: Control = s._toggle(label, inc > 0, t.accent, _bump.bind(full, score, LevelUp.feat_cap(ch, feat_name, a), limit, p))
			up.name = "Up_" + a
			chips2.append(up)
		v.add_child(s._chip_flow(chips2))
		if Rules.ABILS.any(func(a): return int(shown[a].score) != int(own[a])):
			v.add_child(_small("These are your own scores: items and Wild Shape don't count here."))

func _feat(p: Dictionary, name: String) -> Dictionary:
	for f in LevelUp.feats(ch, str(p.asi), int(p.total_to)):
		if str(f.name) == name:
			return f
	return {}

func _pick(what: String) -> void:
	st.pick = what
	st.up = {}
	_fill_level()

# A tap on a score: one more (up to the limit and the cap), or back to none.
func _bump(full: String, score: int, cap: int, limit: int, _p: Dictionary) -> void:
	if st.pick == "other":
		cap = LevelUp.feat_cap(ch, str(st.other), full)  # typed since the scores were shown
	var inc := int(st.up.get(full, 0))
	var used := 0
	for k in st.up:
		used += int(st.up[k])
	if used < limit and score + inc + 1 <= cap and inc < limit:
		st.up[full] = inc + 1
	else:
		st.up.erase(full)
	_fill_level()

# What's new at this level from the free rules: the class's features (and the subclass's, when it's
# the free rules' one). A tap on one: its whole text.
func _new_part(p: Dictionary) -> void:
	v.add_child(K.gap(2))
	v.add_child(_head("NEW AT %s %d" % [str(p["class"]).to_upper(), int(p.to)]))
	var any := false
	for pair in [[p.features, str(p["class"])], [p.sub_features, str(p.sub_name)]]:
		for f in pair[0]:
			any = true
			v.add_child(_feature_card(f, "%s %d" % [pair[1], int(p.to)]))
	for n in p.notes:
		any = true
		v.add_child(_small(str(n), t.text))
	if str(p.sub_note) != "":
		v.add_child(_small(str(p.sub_note), t.text))
	if not any and str(p.sub_note) == "":
		v.add_child(_small("No new feature at this level: the numbers below go up."))

# A feature: its name and first line; a tap, its whole text.
func _feature_card(f: Dictionary, src: String) -> Control:
	var txt := str(f.get("text", ""))
	var first := txt.get_slice("\n", 0)
	if first.length() > 140:
		first = first.substr(0, 140) + "…"
	var box := K.VB(2, [K.HB(6, [K.expand(K.L(str(f.name), t.fb, 15, t.text)), K.center_v(K.icon("chevron", t.accent, 12))]), _small(first)])
	var card := K.P({"fill": t.card.fill, "radius": 10}, box, [12, 8, 12, 8])
	K.on_tap(card, func(): s._info_sheet(str(f.name), t.accent, txt + "\n\n(%s, %s)" % [src, "from " + FillIn.said_site(str(f.part.fill.site)) if f.get("part") is Dictionary else "the free rules"], [["OK", t.text, func(): pass]]))
	return card

# The level a subclass is chosen at: the free rules' one (its features shown), or another by name.
func _sub_part(p: Dictionary) -> void:
	if (p.choose_sub as Array).is_empty():
		return
	v.add_child(K.gap(2))
	v.add_child(_head("YOUR SUBCLASS"))
	var chips := []
	for o in p.choose_sub:
		var c: Control = s._toggle(str(o.name), st.sub == str(o.name), t.accent, func():
			st.sub = "" if st.sub == str(o.name) else str(o.name)
			_fill_level())
		c.name = "Sub_" + str(o.name).replace(" ", "")
		chips.append(c)
	var oth: Control = s._toggle("Another…", st.sub == "other", t.accent, func():
		st.sub = "" if st.sub == "other" else "other"
		_fill_level())
	oth.name = "SubOther"
	chips.append(oth)
	v.add_child(s._chip_flow(chips))
	if st.sub == "other":
		var le := LineEdit.new()
		le.name = "SubName"
		le.text = str(st.sub_text)
		le.placeholder_text = "Its name, from your rulebook"
		K.field(le, t, 15, 8)
		le.text_changed.connect(func(x: String): st.sub_text = x)
		v.add_child(le)
		v.add_child(_from_book("subclasses", {"name": str(st.sub_text), "class": LevelUp._srd_name(ch, str(p["class"]))}, func(e: Dictionary): st.sub = str(e.name)))
		v.add_child(_small("Or keep only its name: what it brings is in your rulebook%s." % ("" if ch.get("made") is Dictionary else " or on D&D Beyond")))
	elif st.sub != "":
		for o in p.choose_sub:
			if str(o.name) == st.sub:
				for f in o.features:
					v.add_child(_feature_card(f, "%s %d" % [str(o.name), int(f.get("lv", p.to))]))
	else:
		v.add_child(_small("The free rules have one; yours may be from a rulebook." + (" Not sure yet? The next level asks again." if ch.get("made") is Dictionary else " Or choose later on D&D Beyond, then Refresh.")))

# What the free rules don't have, put in the player's own book on the creator's page (ui/my_book.gd).
func _from_book(kind: String, more: Dictionary, then: Callable) -> Control:
	var x := K.L("Add what it does from a rulebook ›", t.fb, 14, t.accent)
	x.set_meta("say", "Add what it does from a rulebook")
	K.on_tap(x, func():
		more.name = str(st.other if kind == "feats" else st.sub_text)
		holder.get_parent().add_child(load("res://ui/make_quick.gd").new().setup_book(t, LevelUp.year(ch), kind, more, func(e: Dictionary):
			if str(e.year) == LevelUp.year(ch):
				then.call(e)
			_fill_level())))
	return x

func _auto_part(p: Dictionary) -> void:
	var lines := []
	if int(p.prof[1]) != int(p.prof[0]):
		lines.append("Proficiency bonus %s → %s" % [U.signed(int(p.prof[0])), U.signed(int(p.prof[1]))])
	lines.append(str(p.hit_dice))
	if str(p.slots) != "":
		lines.append(str(p.slots))
	lines.append_array(p.extra)
	for x in p.spells:
		lines.append("%s: pick them on the Spells tab (a note waits there)" % x)
	for r in p.res:
		lines.append("Your %s counter: %d → %d uses" % [str(r.name), int(r.from), int(r.to)])
	v.add_child(K.gap(2))
	v.add_child(_head("ALSO GOES UP"))
	for ln in lines:
		v.add_child(_line("•  " + str(ln)))

func _ready(p: Dictionary) -> bool:
	if str(st.how) == "":
		return false
	if str(p.asi) == "":
		return true
	var used := 0
	for k in st.up:
		used += int(st.up[k])
	if st.pick == "asi":
		return used == 2 or (used == 1 and _room() <= 1)
	if st.pick == "other":
		return str(st.other).strip_edges() != ""
	var f := _feat(p, str(st.pick))
	return not (f.get("asi") is Dictionary) or used == 1

# How many more points the scores can take (each up to its cap).
func _room() -> int:
	var own := Rules.own_scores(ch)
	var n := 0
	for a in Rules.ABILS:
		n += maxi(0, LevelUp.feat_cap(ch, "", a) - int(own[a]) - int(st.up.get(Rules.FULL[a], 0)))
	return n

func _dim_go(p: Dictionary) -> void:
	if is_instance_valid(_go):
		_go.modulate.a = 1.0 if _ready(p) else 0.45

func _apply(p: Dictionary) -> void:
	var feat := _feat_now(p)
	var why := "Level %d: Ability Score Improvement" % int(p.total_to)
	if feat.size():
		why = feat.name
	elif str(p.asi) == "boon":
		why = "Level %d: Epic Boon" % int(p.total_to)
	var sub := str(st.sub_text).strip_edges() if st.sub == "other" else str(st.sub)
	var fills := _ticked()
	var learned := []
	var swap := _swap(p)
	var picks: Dictionary = st.picks.duplicate(true)
	for k in st.picks:
		if str(k).begins_with("swap_"):  # the swap has those
			picks.erase(k)
	var rec := LevelUp.apply(ch, int(st.ci), {"die": int(st.die), "how": str(st.how), "text": str(st.text), "up": st.up.duplicate(), "feat": feat, "why": why, "sub": sub,
		"join": str(st.join), "skill": str(st.skill), "tool": str(st.tool), "picks": picks, "swap": swap,
		"fills": fills.map(func(x): return x.built)})
	if not rec.is_empty():
		_wizard_settle(fills, int(rec.to))
		learned = Build.learn(ch, rec)
		_save()
	_close()
	if rec.is_empty():
		return
	var name := str(U.dg(ch, "identity").get("name", ""))
	var swapped := Swap.said(rec)
	s._toast("Level up", [["%s is level %d: %s %d" % [name, int(rec.total), str(rec["class"]), int(rec.to)], t.text], ["+%d hit points" % int(rec.hp_add), t.success]]
		+ ([["%s instead of %s" % swapped, t.text]] if swapped.size() else [])
		+ ([[Maker.moved_text(rec.moved), t.text]] if U.ag(rec, "moved").size() else [])
		+ ([["Your build's spells: " + ", ".join(learned), t.text]] if learned.size() else []), str(int(rec.total)))
	# Enough XP for one more: the next one now. First what a subclass picked late still asks (a Hunter's Prey).
	var more := LevelUp.due(ch) > 0
	if more:
		LevelUp.mark_asked(ch, LevelUp.due(ch))
	var at := -1 if st.by_plan else (U.ag(ch, "classes").size() - 1 if str(st.join) != "" else int(st.ci))
	_then.call_deferred(s, more, at)

static func _then(sheet, more: bool, at: int) -> void:
	if is_instance_valid(sheet) and sheet.has_method("_hunter_ask"):
		await sheet._hunter_ask(true)
	if more and is_instance_valid(sheet) and sheet.is_inside_tree():
		open_level(sheet, at)

# ---------- from the wizard (the user's pick C, 2026-12-12) ----------
# What the free rules don't have at this level (a book subclass, a subclass or feat typed by name):
# one button asks the wizard, who reads the web and answers with fill-ins (core/fill_in.gd), shown
# here ticked; "Level up, add N" puts the ticked ones on with the level. st.wz: "" | "asking" |
# "done"; st.wz_ids: its proposals; st.wz_off: the cards unticked ("id:index").

var _wz_desk = null

# What to ask about at this level: [] when the free rules cover it all.
func _wizard_asks(p: Dictionary) -> Array:
	var out := []
	if str(p.get("sub_note", "")) != "":
		out.append("sub")
	if st.sub == "other" and str(st.sub_text).strip_edges() != "":
		out.append("what the subclass %s gives up to %s level %d (it's chosen now)" % [str(st.sub_text).strip_edges(), p["class"], int(p.to)])
	if st.pick == "other" and str(st.other).strip_edges() != "":
		out.append("the feat %s" % str(st.other).strip_edges())
	return out

func _wizard_part(p: Dictionary) -> void:
	var asks := _wizard_asks(p)
	var has_cards := not (st.get("wz_ids", []) as Array).is_empty()
	if asks.is_empty() and not has_cards and str(st.get("wz", "")) == "":
		return
	v.add_child(K.gap(2))
	v.add_child(_head("FROM THE WIZARD"))
	var d = s.desk()
	var wz := str(st.get("wz", ""))
	if wz == "" and AgentLink.for_desk(d, s.get_tree()) == null:
		v.add_child(_small("A wizard can look this up on the web and fill it in for the app: set one up with the gear on the character list."))
		return
	if wz == "":
		var what := "what's new at %d" % int(p.to) if asks.has("sub") else ("about " + str(st.other).strip_edges() if asks.size() == 1 and st.pick == "other" else "what's new at %d" % int(p.to))
		var b := K.P({"fill": Color(t.accent, 0.16), "radius": 14, "border": Color(t.accent, 0.8), "bw": 1.2},
			K.HB(6, [K.center_v(K.L("✦", t.fb, 14, t.accent)), K.center_v(K.L("Ask the wizard " + what, t.fb, 14, t.accent))]), [12, 7, 12, 7])
		b.name = "WizardAsk"
		K.on_tap(b, func(): _wizard_ask(p, asks))
		v.add_child(K.HB(0, [b, K.expand(Control.new())]))
		v.add_child(_small("It reads a page or two on the web and writes what's new in its own words, with the numbers the app uses. You tick what to add."))
		return
	# The cards: each fill-in the wizard asked for (ticked unless the player unticked it).
	for id in st.get("wz_ids", []):
		var pr = d.proposals.get(id)
		if pr == null:
			continue
		for j in (pr.ops as Array).size():
			var o: Dictionary = pr.ops[j]
			if not (o.get("_built") is Dictionary):
				continue
			var key := "%s:%d" % [id, j]
			if str(pr.status) == "pending":
				var on: bool = not st.wz_off.has(key)
				var c := FillCard.card(t, o._built.view, on, func():
					if st.wz_off.has(key):
						st.wz_off.erase(key)
					else:
						st.wz_off[key] = true
					_refill())
				c.name = "WizardCard_" + str(o._built.name).replace(" ", "")
				v.add_child(c)
			else:
				v.add_child(_small("%s: %s" % [str(o._built.name), "on your sheet" if str(pr.status) == "applied" else "left out"]))
	if wz == "asking":
		v.add_child(_small("%s is reading… (about a minute). You can level up meanwhile: what it finds then waits in the chat." % _wizard_name(), t.text))
	elif str(st.get("wz_note", "")) != "":
		v.add_child(_small(str(st.wz_note), t.text))
	var chat := K.L("Talk it over in the chat ›", t.fb, 13, t.accent)
	chat.name = "WizardChat"
	K.on_tap(chat, func(): s._ask_open())
	v.add_child(K.HB(0, [chat, K.expand(Control.new())]))

func _wizard_name() -> String:
	return str(load("res://core/agent_memory.gd").name_of(ch))

func _wizard_ask(p: Dictionary, asks: Array) -> void:
	var d = s.desk()
	var link = AgentLink.for_desk(d, s.get_tree())
	if link == null:
		st.wz = "done"
		st.wz_note = AgentLink.why_not()
		_refill()
		return
	if d.busy:
		s._toast("Not yet", [["%s is still answering something else. Try again in a moment." % _wizard_name(), t.text]], "")
		return
	st.wz = "asking"
	st.wz_ids = []
	st.wz_off = {}
	st.wz_note = ""
	st["wz_from"] = d._next  # proposals from here on are this question's
	d.levelup_tie = {"from": d._next, "class": str(p["class"]), "to": int(p.to)}  # a Yes in the chat later: with this level
	_wz_desk = d
	d.asking = "levelup"
	if not d.changed.is_connected(_wizard_changed):
		d.changed.connect(_wizard_changed)
	load("res://core/page_reader.gd").wait(d, link, _wizard_done)
	d.say("app", "Asked %s what's new at %s %d" % [_wizard_name(), p["class"], int(p.to)])
	var also := asks.filter(func(a): return a != "sub")
	link.prompt(FillIn.levelup_question(ch, p, also))
	_refill()

# A new proposal from the wizard: its fill-ins become cards.
func _wizard_changed() -> void:
	if _wz_desk == null:
		return
	var added := false
	for id in _wz_desk.proposals:
		var n := int(str(id).substr(1))
		if n >= int(st.get("wz_from", 1 << 30)) and not (id in st.wz_ids) and _wz_desk.only_fills(_wz_desk.proposals[id].ops):
			st.wz_ids.append(id)
			added = true
	if added or str(st.wz) == "done":
		_refill()

# r: core/page_reader.gd wait's.
func _wizard_done(r: Dictionary) -> void:
	if _wz_desk == null:
		return
	_wizard_changed()
	var txt := str(r.get("last", ""))
	if txt.length() > 320:
		txt = txt.substr(0, 320) + "…"
	st.wz = "done"
	st.wz_note = txt if txt != "" else (str(r.why) if (st.wz_ids as Array).is_empty() else "")
	_wizard_stop()
	_refill()

func _wizard_stop() -> void:
	if _wz_desk != null:
		if str(_wz_desk.asking) == "levelup":
			_wz_desk.asking = ""
		if _wz_desk.changed.is_connected(_wizard_changed):
			_wz_desk.changed.disconnect(_wizard_changed)
		if str(st.get("wz", "")) != "asking":
			_wz_desk = null

# The ticked cards: [{id, j, built}].
func _ticked() -> Array:
	var out := []
	var d = s.desk()
	for id in st.get("wz_ids", []):
		var pr = d.proposals.get(id)
		if pr == null or str(pr.status) != "pending":
			continue
		for j in (pr.ops as Array).size():
			var o: Dictionary = pr.ops[j]
			if o.get("_built") is Dictionary and not st.get("wz_off", {}).has("%s:%d" % [id, j]):
				out.append({"id": id, "j": j, "built": o._built})
	return out

# After the level-up: each of the wizard's proposals is answered (added with the level, or left out).
func _wizard_settle(fills: Array, to: int) -> void:
	var d = s.desk()
	for id in st.get("wz_ids", []):
		var names := fills.filter(func(x): return x.id == id).map(func(x): return str(x.built.name))
		if names.is_empty():
			d.settle(id, "rejected")
		else:
			d.settle(id, "applied", ["Add %s with level %d" % [", ".join(names), to]])

# Redraw, keeping the scroll where it was (only while the window is open).
func _refill() -> void:
	if not is_instance_valid(holder) or not is_instance_valid(_sc):
		return
	var at := _sc.scroll_vertical
	_fill_level()
	(func(): if is_instance_valid(_sc): _sc.scroll_vertical = at).call_deferred()
