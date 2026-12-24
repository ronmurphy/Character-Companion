# Help on a check outside a fight (core/help_out.gd): a row on the Skills tab, at a table with other
# players. "Help someone" asks who, then what with (2024: a skill or tool you're proficient in; 2014:
# the task's check); then it says who you're helping, with Stop. The one helped sees whose Help their
# next check has, here and on the Status row; a tap says what it does. In a fight Help is an action
# (ui/turn_ui.gd _help_list), and the row is gone.
extends VBoxContainer

const K := preload("res://ui/kit.gd")
const Core := preload("res://core/help_out.gd")
const Rules := preload("res://core/engine.gd")
const Checks := preload("res://core/checks.gd")

const BLUE := Color("#6496dc")  # helps you (ui/sheet.gd COND_BLUE)
const LOCK := "Thieves' Tools"

var sh = null  # the sheet it's on
var _was := "-"

func setup(sheet) -> Control:
	sh = sheet
	name = "HelpOut"
	add_theme_constant_override("separation", int(8 * K.S))
	visible = false
	return self

func _ready() -> void:
	var net = sh._table()
	if net != null:
		net.changed.connect(_look)
		net.fight_changed.connect(_look)
	_look()

# Who can be helped: the other players at the table, not the DM, not one in a fight.
static func others(net) -> Array:
	if not Core.at_ease(net):
		return []
	var fights: Array = [net.fight] + net.held if net.in_fight() else []
	return net.players().filter(func(pl):
		var dev := str(pl.get("id", ""))
		return dev != "" and dev != net.my_id() and pl.get("dm", false) != true and not fights.any(func(f): return f is Dictionary and net._dev_in(f, dev)))

# Drawn again only when what it says changes.
func _look() -> void:
	if not is_inside_tree() or not is_instance_valid(sh):
		return
	var net = sh._table()
	var mine: Array = Core.on_me(net, sh.ch)
	var to: Dictionary = Core.helping(net, sh.ch)
	var can: bool = not to.is_empty() or (net != null and not net.is_dm_profile(sh.ch) and others(net).size() > 0)
	# Their device answers within a moment. One that doesn't (asleep, or an older build) hasn't got it.
	var late: bool = not to.is_empty() and to.get("got", false) != true and Time.get_unix_time_from_system() - float(to.get("at", 0)) > 6.0
	var now := JSON.stringify([mine, to, can, late])
	if now == _was:
		return
	_was = now
	for c in get_children():
		remove_child(c)
		c.queue_free()
	visible = can or mine.size() > 0
	var t: Dictionary = sh.t
	for h in mine:
		var p := K.P({"fill": Color(BLUE, 0.14), "radius": 12, "border": Color(BLUE, 0.6), "bw": 1.2}, K.HB(8, [K.center_v(K.glyph("Help", BLUE, 20)),
			K.expand(K.L("%s helps you: advantage on your next %s check." % [str(h.get("name", "An ally")), Core.what(h)], t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))]), [12, 8, 12, 8])
		p.name = "HelpedBy"
		K.on_tap(p, info.bind(sh, h))
		add_child(p)
	if not to.is_empty():
		var stop: Control = sh._small_btn("Stop", func(): sh._table().help_out_stop())
		stop.name = "HelpStop"
		if to.get("got", false) != true and not late:
			get_tree().create_timer(6.5).timeout.connect(_look)
		add_child(K.P(t.chip, K.HB(8, [K.center_v(K.glyph("Help", t.accent, 20)),
			K.expand(K.L("You're helping %s: %s." % [str(to.get("name", "?")), Core.what(to)] + (" Their app hasn't answered: tell them." if late else ""), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.center_v(stop)]), [12, 6, 8, 6]))
	elif can:
		var b: Control = sh._toggle("Help someone ›", false, t.accent, who.bind(sh), "Help")
		b.name = "HelpSomeone"
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add_child(b)

# ---------- who, then what with ----------

static func who(sheet) -> void:
	var net = sheet._table()
	var list := others(net)
	if list.is_empty():
		return
	var t: Dictionary = sheet.t
	var y24: bool = sheet._rules() == "2024"
	var kids := []
	var box := {}
	for pl in list:
		var nm := str(pl.get("name", "?"))
		var b: Control = sheet._toggle(nm + (" · away" if pl.get("away", false) else ""), false, t.accent, func():
			box.dim.queue_free()
			what(sheet, str(pl.id), nm))
		b.name = "Who_" + str(pl.id)
		kids.append(b)
	box["dim"] = sheet._sheet(K.VB(10, [K.L("Help whose check?", t.fh, 20, t.accent),
		K.L(("Near enough to help by word or by hand. " if y24 else "Only with something you could try alone, and where two do better than one. ") + "They get advantage on that one check. The DM has the last word.",
			t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), sheet._chip_flow(kids)]))
	box.dim.name = "HelpWho"

static func what(sheet, dev: String, nm: String) -> void:
	var t: Dictionary = sheet.t
	var y24: bool = sheet._rules() == "2024"
	var box := {}
	var pick := func(text: String, skill: String, ab: String) -> Control:
		var b: Control = sheet._toggle(text, false, t.accent, func():
			box.dim.queue_free()
			sheet._table().help_out(dev, nm, {"skill": skill, "ab": ab}.merged(knows(sheet, not y24))))
		b.name = "What_" + (skill if skill != "" else ab).to_lower().replace(" ", "_").replace("'", "")
		return b
	var body := [K.L("Which of your skills or tools?" if y24 else "Which check is the task?", t.fh, 20, t.accent),
		K.L("%s's next check with it has advantage." % nm if y24 else "%s's next check for it has advantage: the one the DM calls for." % nm, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]
	if y24:
		var kids: Array = sheet.s.get("skills", []).filter(func(sk): return float(sk.get("prof", 0)) >= 1).map(func(sk): return pick.call(str(sk.name), str(sk.name), ""))
		kids.append_array(tools_of(sheet.s).map(func(tl): return pick.call(str(tl), str(tl), "")))
		body.append(sheet._chip_flow(kids) if kids.size() else K.L("Your sheet lists no skill or tool you're proficient in, so there's nothing to help with.", t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		body.append(sheet._chip_flow(Rules.SKILLS.map(func(sk): return pick.call(str(sk[2]), str(sk[2]), ""))))
		body.append(K.L(lock_line(sheet.s), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		body.append(sheet._chip_flow(["str", "dex", "con", "int", "wis", "cha"].map(func(ab): return pick.call(str(Rules.FULL[ab]).capitalize(), "", ab))))
	box["dim"] = sheet._sheet(_tall(sheet, K.VB(10, body)))
	box.dim.name = "HelpWhat"

# As high as its words, or three quarters of the screen and it scrolls (2014's 24 checks on a phone
# held sideways).
static func _tall(sheet, v: VBoxContainer) -> Control:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, sheet.t)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var fit := func():
		if is_instance_valid(sc) and is_instance_valid(sheet):
			sc.custom_minimum_size.y = minf(v.get_combined_minimum_size().y, sheet.get_viewport_rect().size.y * 0.75)
	v.minimum_size_changed.connect(fit)
	v.resized.connect(fit)
	return sc

static func tools_of(s: Dictionary) -> Array:
	var p = s.get("proficiencies")
	return p.get("tools", []) if p is Dictionary and p.get("tools") is Array else []

# 2014's plain ability checks, and the lock: "a character who lacks that proficiency can't help
# another character in that task" (SRD 5.1, Working Together). Also ui/turn_ui.gd _help_task's.
static func lock_line(s: Dictionary) -> String:
	return "Or a plain ability check (a lock is Dexterity):" if Checks.has_tool(s, LOCK) else "Or a plain ability check (not a lock: you don't know thieves' tools):"

# 2014: the helper's tools go with the Help (core/fight.gd help_checks).
static func knows(sheet, y14: bool) -> Dictionary:
	return {"knows": tools_of(sheet.s)} if y14 and sheet != null else {}

# ---------- the one helped ----------

static func info(sheet, h: Dictionary) -> void:
	var net = sheet._table()
	var by := str(h.get("by", ""))
	var w := Core.what(h)
	sheet._info_sheet("%s's Help" % str(h.get("name", "An ally")), BLUE,
		"Advantage on your next %s check: roll it as always and it counts by itself. For a roll the app doesn't know (a tool's), use it on your next roll. A fight or a rest ends it." % w,
		[["Use it on my next roll", sheet.t.text, func():
			net.help_out_done([by])
			sheet._status_set("next", "adv")],
		["Drop it", sheet.t.danger, func(): net.help_out_done([by], false)], ["Keep it", sheet.t.text, func(): pass]])
