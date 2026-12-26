# The DM calls for a saving throw from any players, for anything (the user, 2026-12-09: "the DM/
# player suggested save roll system you suggested is good"; mockups/shots/app/batch-turns-options.png,
# "Save call"): what it is, the ability, the DC, the damage if any ("2d6 fire" or "10", rolled
# once for everyone), half on a success, and who. Each phone asks its player to roll (ui/save_ask.gd);
# the DM's screen shows each save as it comes back (ui/hit_card.gd save_wait); the history keeps them.
# From the turn list ("Call a save") and the DM's table menu (outside a fight too).
# Save | Check at the top (the user's pick, 2026-12-25: A in mockups/shots/app/srd-batch2-options-check.jpg): a check
# has the ability's skills, and each for themselves or together, where half of them is enough (core/check_call.gd).
extends Control

const K := preload("res://ui/kit.gd")
const Play := preload("res://core/play.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const Call := preload("res://core/check_call.gd")
const ABS := ["STR", "DEX", "CON", "INT", "WIS", "CHA"]
# What a failed save can put on them (the call's "On a fail"), the common ones from traps and spells.
# (SRD 5.1 pages 195-205, 5.2.1 pages 192-203: poisons that put to sleep, cold and heat that tire), one or more
# (a crawler's mucus: Poisoned and Paralyzed). Exhaustion is a level more (core/table_net.gd take_hit).
const CONDS := ["Prone", "Poisoned", "Restrained", "Frightened", "Blinded", "Charmed", "Stunned", "Paralyzed", "Incapacitated", "Unconscious", "Exhaustion"]

var t: Dictionary
var net
var _ab := "DEX"
var _dc := 15
var _half := true
var _hide := false  # the DC kept from the players (remembered: DmDock pref "save_hide_dc")
var _cover := 0  # half (2) or three-quarters (5) cover, on a DEX save (core/cover.gd): theirs, all of them
var _conds := []  # put on with a failed save
var _secs := 0  # how long they last, in seconds (0: till someone ends them)
var _who := {}  # device → ticked
var _names := {}  # device → name
var _check := false  # a check, not a save
var _skill := ""  # its skill's id, "" for the ability alone
var _together := false  # a group's check: half of them is enough
var _title: Label
var _kinds: HBoxContainer
var _skills: HFlowContainer
var _make_flow: HFlowContainer
var _save_only: Array = []  # what only a save has: its damage, what a fail puts on them
var _check_only: Array = []
var _what: LineEdit
var _dmg: LineEdit
var _abs_row: HBoxContainer
var _dc_num: Label
var _half_box: HFlowContainer
var _who_flow: HFlowContainer
var _cond_flow: HFlowContainer
var _go: Control
var _held := "?"  # the monster whose concentration holds the condition, "" nobody's; "?": the one whose turn it is
var _err: Label

static func open(tree: SceneTree, theme: Dictionary, table) -> Control:
	var old := tree.root.get_node_or_null("SaveCall")
	if old != null:
		old.name = "SaveCallGone"
		old.queue_free()
	var v = load("res://ui/save_call.gd").new()
	v.t = theme
	v.net = table
	v.name = "SaveCall"
	tree.root.add_child(v)
	return v

# Whether the DM keeps the DC from the players (the call's switch; the monster card's ask too).
static func hides_dc() -> bool:
	return DmDock.pref("save_hide_dc", "0") == "1"

# "2d6 fire", "d8 + 2 cold", "10", "" → {dmg, type, text}; {} when it can't be read, or its type isn't a kind
# of damage ("10 fier": no resistance would count). Two kinds, "1d6 bludgeoning plus 2d8 piercing" (a spiked
# pit): dmg is both together, and parts has the second, [{n, type}] (core/play.gd hit_parts).
static func parse_dmg(text: String) -> Dictionary:
	var s := text.strip_edges().to_lower()
	if s == "":
		return {"dmg": 0, "type": "", "text": ""}
	var two := RegEx.create_from_string("^(.*[a-z])\\s*(?:\\bplus\\b|\\band\\b|\\+|,)\\s*(.+)$").search(s)
	if two != null and RegEx.create_from_string("\\d").search(two.get_string(1)) != null:
		var a := parse_dmg(two.get_string(1))
		var b := parse_dmg(two.get_string(2))
		if a.is_empty() or b.is_empty() or a.has("parts") or b.has("parts") or str(a.type) == "" or str(b.type) == "":
			return {}
		var both := {"dmg": int(a.dmg) + int(b.dmg), "type": str(a.type), "text": "%s %s, %s %s" % [a.text, a.type, b.text, b.type]}
		if str(a.type) != str(b.type) and int(b.dmg) > 0:
			both["parts"] = [{"n": int(b.dmg), "type": str(b.type)}]
		return both
	var m := RegEx.create_from_string("^(\\d*d\\d+(?:\\s*[+-]\\s*\\d+)?|\\d+)\\s*([a-z]*)(?:\\s+damage)?$").search(s)
	if m == null or (m.get_string(2) != "" and not m.get_string(2).capitalize() in Play.DAMAGE_TYPES):
		return {}
	var expr := m.get_string(1).replace(" ", "")
	if expr.begins_with("d"):
		expr = "1" + expr
	if expr.contains("d"):
		var r: Dictionary = Play.roll(expr)
		return {"dmg": int(r.total), "type": m.get_string(2), "text": "%s = %d" % [str(r.text), int(r.total)]}
	return {"dmg": int(expr), "type": m.get_string(2), "text": expr}

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_hide = hides_dc()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, close)
	load("res://ui/back_rule.gd").claim(self, close)  # the phone's Back too
	# Who: the players (not the DM); in a fight, those in it; away ones unticked.
	var fighting := {}
	if net.in_fight():
		for e in net.fight.get("list", []):
			if str(e.get("dev", "")) != "":
				fighting[str(e.dev)] = true
	for pl in net.players():
		if pl.get("dm", false):
			continue
		var dev := str(pl.get("id", ""))
		_names[dev] = str(pl.get("name", ""))
		_who[dev] = not pl.get("away", false) and (fighting.is_empty() or fighting.has(dev))
	var v := K.VB(10)
	_title = K.L("", t.fh, 21, t.accent)
	_kinds = K.HB(6)
	v.add_child(K.HB(8, [K.expand(_title), K.center_v(_kinds)]))
	_what = LineEdit.new()
	_what.name = "What"
	K.field(_what, t, 15)
	v.add_child(_what)
	_abs_row = K.HB(4)
	v.add_child(_abs_row)
	_skills = _flow()
	v.add_child(_skills)
	_dc_num = K.L("", t.fn, 24, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	_dc_num.name = "DcN"
	_dc_num.custom_minimum_size.x = 44 * K.S
	v.add_child(K.HB(8, [K.center_v(K.L("DC", t.fb, 15, t.text2)), K.center_v(_step("−", -1)), K.center_v(_dc_num), K.center_v(_step("+", 1)),
		K.expand(K.gap(0)), K.center_v(K.L("10 easy · 15 medium · 20 hard", t.fb, 11, t.text2))]))
	_dmg = LineEdit.new()
	_dmg.name = "Dmg"
	_dmg.placeholder_text = "Damage on a fail, if any: 2d6 fire, or 10"
	K.field(_dmg, t, 15)
	_dmg.text_changed.connect(func(_s): _half_shown())
	v.add_child(_dmg)
	_half_box = _flow()  # the cover chip wraps under them on a narrow phone
	v.add_child(_half_box)
	var also := K.L("ON A FAIL, ALSO", t.fb, 11, t.accent)
	v.add_child(also)
	_cond_flow = _flow()
	v.add_child(_cond_flow)
	_save_only = [_dmg, also, _cond_flow]
	var must := K.L("WHO HAS TO MAKE IT", t.fb, 11, t.accent)
	v.add_child(must)
	_make_flow = _flow()
	v.add_child(_make_flow)
	_check_only = [_skills, must, _make_flow]
	v.add_child(K.L("WHO ROLLS", t.fb, 11, t.accent))
	_who_flow = _flow()
	v.add_child(_who_flow)
	_err = K.L("", t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_err.visible = false
	v.add_child(_err)
	_go = K.HB(8)
	v.add_child(_go)
	_fill()
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true}, v, [20, 16, 20, 16])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 24 * K.S, 460 * K.S)
	var center := CenterContainer.new()
	K.full(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	add_child(center)

static func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", int(6 * K.S))
	f.add_theme_constant_override("v_separation", int(6 * K.S))
	return f

func _chip(text: String, on: bool, fn: Callable, nm := "") -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if on else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.55), "bw": 1.0},
		K.L(text, t.fb, 13, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [10, 5, 10, 5])
	if nm != "":
		p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _step(sign_: String, d: int) -> Control:
	return _chip(sign_, false, func():
		_dc = clampi(_dc + d, 1, 30)
		_fill(), "Dc" + ("Up" if d > 0 else "Down"))

# The chips and the button, as picked so far (the typed fields stay as they are).
func _fill() -> void:
	for box in [_kinds, _abs_row, _skills, _half_box, _cond_flow, _make_flow, _who_flow, _go]:
		for c in box.get_children():
			c.name = "Gone%d" % c.get_instance_id()  # the new ones take the names (Godot renames a clash)
			c.queue_free()
	_title.text = "Call a check" if _check else "Call a save"
	_what.placeholder_text = "What for? Sneak past the guards…" if _check else "What is it? A pit trap, a falling rock…"
	for x in _save_only:
		x.visible = not _check
	for x in _check_only:
		x.visible = _check
	for k in [false, true]:
		_kinds.add_child(_chip("Check" if k else "Save", k == _check, func():
			_check = k
			_fill(), "Kind_" + ("Check" if k else "Save")))
	for a in ABS:
		var ab: String = a
		_abs_row.add_child(_chip(ab, ab == _ab, func():
			if _ab != ab:
				_skill = ""
			_ab = ab
			_fill(), "Ab_" + ab))
	if _check:
		_fill_check()
	_dc_num.text = str(_dc)
	if not _check:
		_half_box.add_child(_chip("Half on a success" if _half else "Nothing on a success", _half, func():
			_half = not _half
			_fill(), "Half"))
		_half_shown()
	_half_box.add_child(_chip("DC hidden from them" if _hide else "They see the DC", _hide, func():
		_hide = not _hide
		DmDock.set_pref("save_hide_dc", "1" if _hide else "0")
		_fill(), "HideDc"))
	if _ab == "DEX" and not _check:
		_half_box.add_child(load("res://ui/dm_card.gd").cover_chip(t, _cover, func(n: int):
			_cover = n
			_fill()))
	for cn in [""] + CONDS:
		var c: String = cn
		_cond_flow.add_child(_chip(c if c != "" else "Nothing", _conds.is_empty() if c == "" else c in _conds, func():
			if c == "":
				_conds.clear()
			elif c in _conds:
				_conds.erase(c)
			else:
				_conds.append(c)
			_fill(), "Cond_" + (c if c != "" else "None")))
	if _conds.any(func(c): return not c in ["Prone", "Exhaustion"]):
		_cond_flow.add_child(_chip({0: "Till it's ended", 60: "For 1 minute", 3600: "For 1 hour"}[_secs], _secs > 0, func():
			_secs = {0: 60, 60: 3600, 3600: 0}[_secs]
			_fill(), "Secs"))
	# A monster's spell holds it: it goes when that one stops concentrating (core/table_net.gd conc_asked).
	for x in net.fight.get("list", []) if net.in_fight() and _conds.size() else []:
		if str(x.get("mconc", "")) != "":
			var hid := str(x.id)
			var lit := _held_by() == hid
			_cond_flow.add_child(_chip("Held by %s's %s" % [str(x.name).get_slice(" (", 0), str(x.mconc)], lit, func():
				_held = "" if lit else hid
				_fill(), "Held_" + hid.validate_node_name()))
	if _who.is_empty():
		_who_flow.add_child(K.L("Nobody at the table yet.", t.fb, 13, t.text2))
	for dev in _who:
		var d: String = dev
		_who_flow.add_child(_chip(str(_names[d]), _who[d], func():
			_who[d] = not _who[d]
			_fill(), "Who_" + d.validate_node_name()))
	var n := 0
	for dev in _who:
		n += int(_who[dev])
	var send := _chip("Ask %d to roll ›" % n, n > 0, _send, "SendCall")
	_go.add_child(send)
	_go.add_child(_chip("Cancel", false, close, "CancelCall"))

# A check's own rows: the ability's skills, and who has to make it.
func _fill_check() -> void:
	var list: Array = Call.skills(_ab.to_lower())
	_skills.visible = list.size() > 0  # Constitution has none
	for s in ([["", "Just " + _ab]] + list) if list.size() else []:
		var id: String = s[0]
		_skills.add_child(_chip(str(s[1]), _skill == id, func():
			_skill = id
			_fill(), "Skill_" + (id if id != "" else "none")))
	for k in [false, true]:
		_make_flow.add_child(_chip("Together: half of them" if k else "Each for themselves", _together == k, func():
			_together = k
			_fill(), "Make_" + ("Together" if k else "Each")))

func _held_by() -> String:
	var cur := str(net.fight.get("cur", "")) if net.in_fight() else ""
	return _held if _held != "?" else (cur if net.conc_of(cur) != "" else "")

# "Half on a success" only once there's damage to halve (found 2026-12-09: it showed for a poison cloud).
func _half_shown() -> void:
	var h := _half_box.get_node_or_null("Half")
	if h != null:
		h.visible = _dmg.text.strip_edges() != ""

func _send() -> void:
	if _check:
		var asked := _who.keys().filter(func(dev): return _who[dev])
		if asked.size():
			var group: String = net.call_check(asked, {"ab": _ab.to_lower(), "skill": _skill, "why": _what.text.strip_edges(), "dc": _dc, "hide_dc": _hide, "together": _together})
			load("res://ui/check_card.gd").open(get_tree(), t, net, group)
			close()
		return
	var d := parse_dmg(_dmg.text)
	if d.is_empty():
		_err.text = "The damage: dice and a type, like 2d6 fire, or a number. Two kinds: 1d6 bludgeoning plus 2d8 piercing."
		_err.visible = true
		return
	var devs := []
	for dev in _who:
		if _who[dev]:
			devs.append(dev)
	if devs.is_empty():
		return
	var what := _what.text.strip_edges()
	var hits: Array = net.call_save(devs, {"what": what if what != "" else "The DM", "ab": _ab, "dc": _dc, "dmg": int(d.dmg), "type": str(d.type), "half": _half,
		"parts": d.get("parts", []), "hide_dc": _hide, "cond": ", ".join(CONDS.filter(func(c): return c in _conds and c != "Exhaustion")),
		"cond_secs": _secs, "tire": 1 if "Exhaustion" in _conds else 0, "cover": _cover if _ab == "DEX" else 0})
	if _held_by() != "" and _conds.size():
		net.conc_asked(hits, _held_by(), _conds)
	if str(d.text) != "":
		net.say("info", "%s save, DC %d: %s damage (%s) on a fail" % [_ab, _dc, str(d.dmg), str(d.text)], 5)
	close()

func close() -> void:
	name = "SaveCallGone"
	queue_free()
