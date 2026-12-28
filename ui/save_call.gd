# The DM calls for a saving throw from any players, for anything (the user, 2026-12-09: "the DM/
# player suggested save roll system you suggested is good"; mockups/shots/app/batch-turns-options.png,
# "Save call"): what it is, the ability, the DC, the damage if any ("2d6 fire" or "10", rolled
# once for everyone), half on a success, and who. Each phone asks its player to roll (ui/save_ask.gd);
# the DM's screen shows each save as it comes back (ui/hit_card.gd save_wait); the history keeps them.
# From the turn list ("Call a save") and the DM's table menu (outside a fight too).
# Save | Check at the top (the user's pick, 2026-12-25: A in mockups/shots/app/srd-batch2-options-check.jpg): a check
# has the ability's skills, and each for themselves or together, where half of them is enough (core/check_call.gd).
# In a fight the spells its monsters have (Hold Person, Slow…) are a tap, or their name typed: the ability, the DC, what it
# leaves, and when it's saved against again (core/monster_saves.gd spell), each still the DM's to change.
extends Control

const K := preload("res://ui/kit.gd")
const Play := preload("res://core/play.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const Call := preload("res://core/check_call.gd")
const ToolUse := preload("res://core/tool_use.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const Monsters := preload("res://core/monsters.gd")
const Lasting := preload("res://core/lasting.gd")
const U := preload("res://core/util.gd")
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
var _tool := ""  # and a tool ("Thieves' Tools"): 2024 gives advantage to who knows both
var _wide := false  # "More": every skill with this ability ("Strength (Intimidation)"), and the kits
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
var _here := []  # the spells of the monsters in this fight (_spells_here)
var _spell := {}  # the one picked (core/monster_saves.gd spell), {} for none
var _by := ""  # who casts it, "" when nobody's known
var _typed := false  # picked by its name in "What is it?"
var _was := {}  # what the DM had set before the pick, back when it's taken off ("Slow" on the way to "Slow poison")
var _more := {}  # what comes after the first save, as in that record: again, three, unseen or next; hurt; wake
var _foe := false  # advantage on the first save: they're fighting the caster (the Dominate spells)
var _who_set := false  # the DM has said who
var _all := {}  # who's ticked to start with
var _spell_box: Array = []
var _spell_flow: HFlowContainer
var _more_flow: HFlowContainer
var _note: Label
var _traps: Control  # "A trap ›" (ui/trap_pick.gd)
var _trap := ""  # what comes with the trap that was picked, in words
var _scroll: ScrollContainer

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
	_all = _who.duplicate()
	_here = _spells_here()
	var v := K.VB(10)
	_title = K.L("", t.fh, 21, t.accent)
	_kinds = K.HB(6)
	v.add_child(K.HB(8, [K.expand(_title), K.center_v(_kinds)]))
	_what = LineEdit.new()
	_what.name = "What"
	K.field(_what, t, 15)
	_what.text_changed.connect(_named)
	_traps = K.center_v(_chip("A trap ›", false, func(): load("res://ui/trap_pick.gd").open(get_tree(), t, net, _who, self), "Traps"))
	v.add_child(K.HB(8, [K.expand(_what), _traps]))
	_spell_flow = _flow()
	_spell_box = [K.L("SPELLS IN THIS FIGHT", t.fb, 11, t.accent), _spell_flow]
	for x in _spell_box:
		v.add_child(x)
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
	_more_flow = _flow()
	v.add_child(_more_flow)
	_note = K.L("", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_note.name = "SpellNote"
	v.add_child(_note)
	_save_only = [_dmg, also, _cond_flow, _more_flow, _traps]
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
	_fill()
	# With a spell's rows it's taller than a phone: all but the buttons scrolls.
	_scroll = ScrollContainer.new()
	var sc := _scroll
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var fit := func():
		sc.custom_minimum_size.y = minf(v.get_combined_minimum_size().y, size.y - 110 * K.S)
	v.minimum_size_changed.connect(fit)
	resized.connect(fit)
	fit.call_deferred()
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true}, K.VB(10, [sc, _go]), [20, 16, 20, 16])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 24 * K.S, 460 * K.S)
	var center := CenterContainer.new()
	K.full(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	add_child(center)

static func _flow() -> HFlowContainer:
	return K.flow()

func _chip(text: String, on: bool, fn: Callable, nm := "") -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if on else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.55), "bw": 1.0},
		K.L(text, t.fb, 13, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [10, 5, 10, 5])
	if nm != "":
		p.name = nm
	K.on_tap(p, fn)  # (a drag on it scrolls the card)
	return p

func _step(sign_: String, d: int) -> Control:
	return _chip(sign_, false, func():
		_dc = clampi(_dc + d, 1, 30)
		_fill(), "Dc" + ("Up" if d > 0 else "Down"))

# The chips and the button, as picked so far (the typed fields stay as they are).
func _fill() -> void:
	for box in [_kinds, _abs_row, _skills, _half_box, _cond_flow, _make_flow, _who_flow, _go, _spell_flow, _more_flow]:
		for c in box.get_children():
			c.name = "Gone%d" % c.get_instance_id()  # the new ones take the names (Godot renames a clash)
			c.queue_free()
	_title.text = "Call a check" if _check else "Call a save"
	_what.placeholder_text = "What for? Sneak past the guards…" if _check else "What is it? A pit trap, a falling rock…"
	for x in _save_only:
		x.visible = not _check
	for x in _check_only:
		x.visible = _check
	for x in _spell_box:
		x.visible = not _check and _here.size() > 0
	for x in _here:
		var s: Dictionary = x
		var lit: bool = str(_spell.get("name", "")) == s.name and _by == s.by
		_spell_flow.add_child(_chip("%s · %s" % [s.name, s.who], lit, func():
			_unpick()
			if not lit:
				_pick(s)
			_fill(), "Spell_" + (str(s.name) + "_" + str(s.by)).validate_node_name()))
	for k in [false, true]:
		_kinds.add_child(_chip("Check" if k else "Save", k == _check, func():
			_check = k
			if not k:
				_named(_what.text)  # (given another name as a check: that spell no more)
			_fill(), "Kind_" + ("Check" if k else "Save")))
	for a in ABS:
		var ab: String = a
		_abs_row.add_child(_chip(ab, ab == _ab, func():
			if _ab != ab and not (_wide and not Call.skills(ab.to_lower()).any(func(s): return s[0] == _skill)):
				_skill = ""
			if _ab != ab and not _wide:
				_tool = ""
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
	# (Deafened, Slowed, Confused: only with a spell that leaves them.)
	for cn in [""] + CONDS + (U.ag(_spell, "conds") + U.ag(_spell, "choose") + U.ag(_spell, "marks") + _conds).filter(func(c): return not c in CONDS).reduce(func(l, c): return l if c in l else l + [c], []):
		var c: String = cn
		_cond_flow.add_child(_chip(c if c != "" else "Nothing", _conds.is_empty() if c == "" else c in _conds, func():
			if c == "":
				_conds.clear()
			elif c in _conds:
				_conds.erase(c)
			else:
				if c in U.ag(_spell, "choose"):  # Blindness/Deafness: one or the other
					_conds = _conds.filter(func(x): return not x in _spell.choose)
				_conds.append(c)
			_fill(), "Cond_" + (c.validate_node_name() if c != "" else "None")))
	if _lasts():
		_cond_flow.add_child(_chip("For " + load("res://core/clock.gd").long(_secs) if _secs > 0 else "Till it's ended", _secs > 0, func():
			var l := [0, 60, 3600] if _spell_secs() in [0, 60, 3600] else [0, _spell_secs(), 60, 3600]
			_secs = l[(l.find(_secs) + 1) % l.size()]
			_fill(), "Secs"))
	if _lasts() and net.in_fight() and not _check:
		_fill_more()
	_note.text = ("" if _spell.is_empty() else str(_spell.note) + (" Its concentration on %s ends." % net.conc_of(_by) if _casts() and not net.conc_of(_by) in ["", str(_spell.name)] else "")).strip_edges()
	if _spell.is_empty() and _trap != "":
		_note.text = _trap
	_note.visible = _note.text != "" and not _check
	# A monster's spell holds it: it goes when that one stops concentrating (core/table_net.gd conc_asked).
	for x in net.fight.get("list", []) if net.in_fight() and _conds.size() else []:
		var sp: String = str(_spell.name) if _spell.get("conc", false) == true and str(x.id) == _by else str(x.get("mconc", ""))  # (what it casts now)
		if sp != "" and (str(x.id) != _by or _spell.is_empty() or _spell.conc):
			var hid := str(x.id)
			var lit := _held_by() == hid
			_cond_flow.add_child(_chip("Held by %s's %s" % [str(x.name).get_slice(" (", 0), sp], lit, func():
				_held = "" if lit else hid
				_fill(), "Held_" + hid.validate_node_name()))
	if _who.is_empty():
		_who_flow.add_child(K.L("Nobody at the table yet.", t.fb, 13, t.text2))
	for dev in _who:
		var d: String = dev
		_who_flow.add_child(_chip(str(_names[d]), _who[d], func():
			_who[d] = not _who[d]
			_who_set = true
			_fill(), "Who_" + d.validate_node_name()))
	var asked := _who.keys().filter(func(d): return _who[d])
	# (By name for a spell: who's ticked may be below the edge of a phone. Nobody yet: a tap goes down to them.)
	var send := _chip("Who rolls? ›" if asked.is_empty() and _spell.size() else "Ask %s to roll ›" % (str(asked.size()) if asked.size() != 1 or _spell.is_empty() else str(_names[asked[0]]).left(24)), asked.size() > 0, _send, "SendCall")
	_go.add_child(send)
	_go.add_child(_chip("Cancel", false, close, "CancelCall"))

# The spells the monsters here can call a save for, whose turn it is first: [{name, by, who, dc, lv, year}]. One of a kind
# speaks for the others.
func _spells_here() -> Array:
	var out := []
	var list: Array = net.fight.get("list", []) if net.in_fight() else []
	var at := maxi(0, list.find_custom(func(e): return str(e.id) == str(net.fight.get("cur", ""))))
	for e in list.slice(at) + list.slice(0, at):
		var tk: Dictionary = net.table_token(str(e.id))
		if str(e.get("dev", "")) != "" or tk.is_empty() or int(tk.get("hp", 1)) <= 0 or net._friend(tk):
			continue
		var y := _year_of(tk)
		var who := RegEx.create_from_string(" \\d+$").sub(str(e.name).get_slice(" (", 0), "")
		for s in load("res://core/in_app.gd").save_spells_in(Monsters.of(tk), y):
			if not out.any(func(x): return x.name == s.name and x.who == who):
				out.append(s.merged({"by": str(e.id), "who": who, "year": y}))
	return out

func _year_of(tk: Dictionary) -> String:
	return str(tk.ed) if str(tk.get("ed", "")) != "" else Monsters.table_year()

func _pick(s: Dictionary) -> void:
	var r := MonsterSaves.spell(str(s.name), str(s.year), int(s.get("lv", 0)))
	if r.is_empty():
		return
	_was = {"ab": _ab, "dc": _dc, "dmg": _dmg.text, "half": _half, "cover": _cover, "conds": _conds, "secs": _secs, "held": _held, "more": _more}
	_spell = r
	_by = str(s.by)
	_more = {}
	if _what.text.strip_edges().to_lower() != str(r.name).to_lower():
		_what.text = str(r.name)
	_ab = str(r.ab).to_upper()
	if int(s.get("dc", 0)) > 0:
		_dc = int(s.dc)
	_dmg.text = str(r.get("dmg", ""))
	_half = r.half
	_cover = 0
	_conds = r.conds + r.marks
	_secs = _spell_secs()
	_held = _by if r.conc else ""
	_foe = r.foe and net.in_fight()
	for k in ["again", "three", "unseen", "next", "then", "hurt", "wake"]:
		if r.has(k):
			_more[k] = r[k]
	if r.many or _who_set:
		return
	# One creature's: the one its caster is after, else for the DM to say.
	var aim := str(net.table_token(_by).get("target", ""))
	var to: Array = net.fight.get("list", []).filter(func(e): return aim != "" and str(e.id) == aim).map(func(e): return str(e.get("dev", "")))
	for d in _who if _who.size() > 1 else {}:
		_who[d] = d in to

# A step of a trap (core/traps.gd), for who was ticked before: no monster's concentration holds what it does.
func fill_trap(what: String, st: Dictionary, ticked: Dictionary) -> void:
	_what.text = what
	_trap = str(st.get("say", ""))
	_ab = str(st.ab)
	_dc = int(st.dc)
	_dmg.text = str(st.get("dmg", ""))
	_half = st.get("half", false)
	_cover = 0
	_conds = (st.get("conds", []) as Array).duplicate()
	_secs = int(st.get("secs", 0))
	_held = ""
	if ticked.values().any(func(x): return x):
		_who_set = true
		for dev in _who:
			_who[dev] = ticked.get(dev, false)
	_fill()

func _unpick() -> void:
	if _spell.is_empty():
		return
	if _what.text == str(_spell.name):
		_what.text = ""
	_spell = {}
	_by = ""
	_typed = false
	_ab = _was.ab
	_dc = _was.dc
	_dmg.text = _was.dmg
	_half = _was.half
	_cover = _was.cover
	_conds = _was.conds
	_secs = _was.secs
	_held = _was.held
	_more = _was.more
	_foe = false
	if not _who_set:
		_who = _all.duplicate()

# "Hold Person" typed: the same as its chip; no monster here has it, so it's the one's whose turn it is, or nobody's.
func _named(s: String) -> void:
	if _check:
		return
	s = s.strip_edges()
	if not _spell.is_empty():
		if s.to_lower() == str(_spell.name).to_lower() or (not _typed and s.containsn(str(_spell.name))):
			return
		_unpick()
		_fill()
	var l := _here.filter(func(x): return str(x.name).to_lower() == s.to_lower())
	var cur: Dictionary = net.table_token(str(net.fight.get("cur", ""))) if net.in_fight() else {}
	if not cur.is_empty() and (str(cur.get("owner", "")) != "" or cur.get("me", false) == true):
		cur = {}
	_pick(l[0] if l.size() else {"name": s, "by": str(cur.get("id", "")), "year": _year_of(cur)})
	if _spell.size():
		_typed = true
		_fill()

func _spell_secs() -> int:
	return int(_spell.get("secs", int(_spell.get("left", 0)) * 6))

func _lasts() -> bool:
	return _conds.any(func(c): return not c in ["Prone", "Exhaustion"])

# Whether that one casts it now, and holds it by concentrating.
func _casts() -> bool:
	return _spell.get("conc", false) == true and _by != "" and _held_by() == _by

# After the first save: again as each turn ends (or as the spell has it), when they're hurt, what damage does.
func _fill_more() -> void:
	var ways := [{}, {"again": true}, {"three": {"then": []}}]
	var own := {}
	for k in ["three", "unseen", "next", "then"]:
		if _spell.has(k):
			own[k] = _spell[k]
	if own.size():
		ways = [{}, own, {"again": true}]
	var at := 0
	for i in ways.size():
		if ways[i].size() and _more.has(ways[i].keys()[0]):
			at = i
	var now: Dictionary = ways[at]
	_more_flow.add_child(_chip("Again each turn: 3 made or 3 failed" if now.has("three") else "Again when out of its sight" if now.has("unseen") else "Again as the next turn ends" if now.has("next") else "Again as each turn ends" if now.has("again") else "No save again", at > 0, func():
		for k in ["again", "three", "unseen", "next", "then"]:
			_more.erase(k)
		_more.merge(ways[(at + 1) % ways.size()])
		_fill(), "Again"))
	var hurts := ["", "plain", "adv"] + (["ours"] if str(_spell.get("hurt", "")) == "ours" else [])
	var hn := hurts.find(str(_more.get("hurt", "")))
	_more_flow.add_child(_chip(["Not when they're hurt", "Again when they're hurt", "Again when hurt, with advantage", "Again when hurt (advantage: its side)"][hn], hn > 0, func():
		_more.erase("hurt")
		if hn + 1 < hurts.size():
			_more["hurt"] = hurts[hn + 1]
		_fill(), "Hurt"))
	if _spell.has("wake"):
		_more_flow.add_child(_chip("Damage ends it" if _more.has("wake") else "Damage doesn't end it", _more.has("wake"), func():
			if not _more.erase("wake"):
				_more["wake"] = true
			_fill(), "Wake"))
	if _spell.get("foe", false) == true:
		_more_flow.add_child(_chip("First save with advantage" if _foe else "First save without advantage", _foe, func():
			_foe = not _foe
			_fill(), "Foe"))

# What a failure does, as picked, for their phone (core/monster_saves.gd wire). {} for a plain call: nothing to go on with.
func _rec() -> Dictionary:
	if _conds.is_empty() or (_spell.is_empty() and _more.is_empty()):
		return {}
	var r := {"conds": CONDS.filter(func(c): return c in _conds and c != "Exhaustion") + (["Deafened"] if "Deafened" in _conds else []), "marks": Lasting.of(_conds), "year": str(_spell.get("year", Monsters.table_year())), "you": str(_spell.get("you", ""))}
	if _secs == 60 or (_secs > 0 and _secs == int(_spell.get("left", 0)) * 6):
		r["left"] = _secs / 6
	elif _secs > 0:
		r["secs"] = _secs
	if net.in_fight() and _lasts():
		r.merge(_more)
	if _spell.has("with") and _lasts():
		r["with"] = _spell.with.filter(func(c): return c in _conds)
	if "Exhaustion" in _conds:
		r["tire"] = 1
	return r.merged({"say": MonsterSaves.say(r)})

# A check's own rows: the ability's skills, a tool, and who has to make it.
func _fill_check() -> void:
	var list: Array = Call.skills(_ab.to_lower())
	if _wide:
		list = list + ToolUse.Rules.SKILLS.filter(func(s): return s[1] != _ab.to_lower()).map(func(s): return [s[0], s[2]])
	for s in [["", "Just " + _ab]] + list:
		var id: String = s[0]
		_skills.add_child(_chip(str(s[1]), _skill == id and (id != "" or _tool == ""), func():
			_skill = id
			if id == "":
				_tool = ""
			_fill(), "Skill_" + (id if id != "" else "none")))
	# A tool beside the skill, or alone: a trap's wires are thieves' tools (SRD 5.1 p. 195, 5.2 p. 94).
	for x in ToolUse.Maker.OTHER_TOOLS if _wide else (["thieves-tools"] if _ab == "DEX" else []):
		var nm: String = ToolUse.Rules.tool_name(x)
		_skills.add_child(_chip(nm, _tool == nm, func():
			_tool = "" if _tool == nm else nm
			_fill(), "Tool_" + x))
	_skills.add_child(_chip("Fewer" if _wide else "More ›", false, func():
		_wide = not _wide
		if not _wide:
			if not Call.skills(_ab.to_lower()).any(func(s): return s[0] == _skill):
				_skill = ""
			if _ab != "DEX" or _tool != "Thieves' Tools":
				_tool = ""
		_fill(), "SkillsMore"))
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
			var group: String = net.call_check(asked, {"ab": _ab.to_lower(), "skill": _skill, "tool": _tool, "why": _what.text.strip_edges(), "dc": _dc, "hide_dc": _hide, "together": _together})
			load("res://ui/check_card.gd").open(get_tree(), t, net, group)
			close()
		return
	var d := parse_dmg(_dmg.text)
	if d.is_empty():
		_err.text = "The damage: dice and a type, like 2d6 fire, or a number. Two kinds: 1d6 bludgeoning plus 2d8 piercing."
		_err.visible = true
		await get_tree().process_frame
		_scroll.ensure_control_visible(_err)
		return
	var devs := []
	for dev in _who:
		if _who[dev]:
			devs.append(dev)
	if devs.is_empty():
		_scroll.ensure_control_visible(_who_flow)
		return
	var what := _what.text.strip_edges()
	var c := {"what": what if what != "" else "The DM", "ab": _ab, "dc": _dc, "dmg": int(d.dmg), "type": str(d.type), "half": _half,
		"parts": d.get("parts", []), "hide_dc": _hide, "cond": ", ".join(CONDS.filter(func(c): return c in _conds and c != "Exhaustion")),
		"cond_secs": _secs, "tire": 1 if "Exhaustion" in _conds else 0, "cover": _cover if _ab == "DEX" else 0}
	var rec := _rec()
	if rec.size():
		c.merge(MonsterSaves.wire(rec), true)
		c["fail"] = str(MonsterSaves.fail_words(rec)[0])
	if _spell.size():
		c.merge({"ed": str(_spell.year), "magic": true})
		if _foe:
			c["adv"] = "You're fighting its caster"
		var tk: Dictionary = net.table_token(_by)
		if not tk.is_empty():
			c["from_id"] = _by
		if not tk.is_empty() and tk.get("hide", false) != true:  # (one the DM hid isn't named)
			c.merge({"from": str(tk.get("name", "")), "art": str(tk.get("art", ""))})
	if _casts():
		net.conc_cast(_by, str(_spell.name))
	var hits: Array = net.call_save(devs, c)
	if _held_by() != "" and _conds.size():
		net.conc_asked(hits, _held_by(), _conds)
	if str(d.text) != "":
		net.say("info", "%s save, DC %d: %s damage (%s) on a fail" % [_ab, _dc, str(d.dmg), str(d.text)], 5)
	close()

func close() -> void:
	name = "SaveCallGone"
	queue_free()
