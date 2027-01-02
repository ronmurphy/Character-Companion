# The DM hurts or heals players for anything that isn't a monster's attack: a fall, a trap, a
# potion, a blessing (the user, 2026-12-09: HP "from the player AND the DM"; the DM's side in
# mockups/shots/app/batch-hp-options.png). Damage, Heal or Temp HP; a number or dice ("4d10 fire"),
# rolled once for everyone picked; each player's device takes it as a DM's hit (resistance, temp HP,
# concentration: core/table_net.gd take_hit) or a heal (_heal_in), and the history keeps it with
# Undo. "Save for half…" hands it to the call for a save (ui/save_call.gd) instead.
# "Rolls to hit" (a trap's darts, SRD 5.1's "+8 to hit"): a d20 for each of them against their AC first.
# "Fall" (SRD 5.1 p. 86, 5.2 p. 182): how many feet, and the app rolls 1d6 for every 10, 20d6 at most, for each of them;
# whoever takes any of it is Prone. A monster's from its card ("It fell ›", ui/dm_card.gd).
# From the turn list (beside "Call a save") and the DM's table menu (outside a fight too).
extends Control

const K := preload("res://ui/kit.gd")
const Play := preload("res://core/play.gd")
const SaveCall := preload("res://ui/save_call.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Monsters := preload("res://core/monsters.gd")

var t: Dictionary
var net
var _mode := "damage"
var _rolls := false  # it rolls to hit, with _hit
var _hit := 5
var _mon := ""  # the monster that fell: its token's id, in _who and _names beside the devices
var _due := ""  # the turn order's line that asked how high it was (core/turn_due.gd _falls)
var _water := false  # 2024: into water, and its check made
var _who := {}  # device → ticked
var _names := {}  # device → name
var _about: Label
var _what: LineEdit
var _what_row: HBoxContainer  # with "A trap ›" beside it (ui/trap_pick.gd)
var _trap := ""  # what comes with the trap that was picked, in words
var _amt: LineEdit
var _modes: HBoxContainer
var _hits: HBoxContainer
var _who_flow: HFlowContainer
var _go: HBoxContainer
var _err: Label

static func open(tree: SceneTree, theme: Dictionary, table, fell := {}) -> Control:
	var old := tree.root.get_node_or_null("HurtHeal")
	if old != null:
		old.name = "HurtHealGone"
		old.queue_free()
	var v = load("res://ui/hurt_heal.gd").new()
	v.t = theme
	v.net = table
	if not fell.is_empty():
		v._mode = "fall"
		v._mon = str(fell.get("id", "")) if str(fell.get("dev", "")) == "" else ""
		v._due = str(fell.get("k", ""))
		v._who[str(fell.get("id", ""))] = true
		v._names[str(fell.get("id", ""))] = str(fell.get("name", "It"))
	v.name = "HurtHeal"
	tree.root.add_child(v)
	return v

# "4d10 fire", "10", "2d4+2" → {n, type, text}; {} when it can't be read or the type isn't one.
static func parse(text: String) -> Dictionary:
	var d: Dictionary = SaveCall.parse_dmg(text)
	if d.is_empty() or (str(d.type) != "" and not str(d.type).capitalize() in Play.DAMAGE_TYPES):
		return {}
	return {"n": int(d.dmg), "type": str(d.type), "text": str(d.text)}.merged({"parts": d.parts} if d.has("parts") else {})

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, close)
	load("res://ui/back_rule.gd").claim(self, close)  # the phone's Back too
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
		_who[dev] = _who.get(dev, false)
	var v := K.VB(10)
	v.add_child(K.L("Hurt / heal" if _mon == "" else "A fall", t.fh, 21, t.accent))
	_about = K.L("", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_about.name = "About"
	v.add_child(_about)
	_what = LineEdit.new()
	_what.name = "What"
	_what.placeholder_text = "What is it? A trap, a potion… (optional)"
	K.field(_what, t, 15)
	_what_row = K.HB(8, [K.expand(_what), K.center_v(_chip("A trap ›", false, func(): load("res://ui/trap_pick.gd").open(get_tree(), t, net, _who, self), "Traps"))])
	v.add_child(_what_row)
	_modes = K.HB(6)
	v.add_child(_modes)
	_amt = LineEdit.new()
	_amt.name = "Amount"
	K.field(_amt, t, 15)
	_amt.text_submitted.connect(func(_s): _send())
	_amt.text_changed.connect(func(_s): _say_about())
	v.add_child(_amt)
	_hits = K.HB(6)
	v.add_child(_hits)
	v.add_child(K.L("WHO", t.fb, 11, t.accent))
	_who_flow = K.flow()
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
	K.full_room(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	add_child(center)

func _chip(text: String, on: bool, fn: Callable, nm := "") -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if on else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.55), "bw": 1.0},
		K.L(text, t.fb, 13, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [10, 5, 10, 5])
	if nm != "":
		p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _picked() -> Array:
	var out := []
	for dev in _who:
		if _who[dev]:
			out.append(dev)
	return out

func _fill() -> void:
	for box in [_modes, _hits, _who_flow, _go]:
		for c in box.get_children():
			c.name = "Gone%d" % c.get_instance_id()
			c.queue_free()
	for m in [["damage", "Damage"], ["heal", "Heal"], ["temp", "Temp HP"], ["fall", "Fall"]] if _mon == "" else []:
		var mm: String = m[0]
		_modes.add_child(_chip(m[1], _mode == mm, func():
			_mode = mm
			_fill(), "Mode_" + mm))
	_amt.placeholder_text = {"damage": "Damage: 4d10 fire, or 10", "heal": "Healing: 2d4+2, or 10", "temp": "Temp HP: 1d8+3, or 9", "fall": "How far, in feet: 30"}[_mode]
	_amt.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER if _mode == "fall" else LineEdit.KEYBOARD_TYPE_DEFAULT
	_what_row.visible = _mode in ["damage", "heal", "temp"]
	_what_row.get_child(1).visible = _mode == "damage"
	_modes.visible = _mon == ""
	_say_about()
	if _mode == "fall" and _picked().any(_by_2024):
		_hits.add_child(_chip("Into water, DC 15 made: half", _water, func():
			_water = not _water
			_fill(), "Water"))
	if _mode == "damage":
		_hits.add_child(_chip("Rolls to hit" if _rolls else "It hits", _rolls, func():
			_rolls = not _rolls
			_fill(), "RollsToHit"))
		if _rolls:
			for x in [["−", -1, "HitDown"], ["+", 1, "HitUp"]]:
				var by: int = x[1]
				_hits.add_child(_chip(x[0], false, func():
					_hit = clampi(_hit + by, 0, 20)
					_fill(), x[2]))
			_hits.add_child(K.center_v(K.L("+%d" % _hit, t.fb, 15, t.text)))
	if _who.is_empty():
		_who_flow.add_child(K.L("Nobody at the table yet.", t.fb, 13, t.text2))
	for dev in _who:
		var d: String = dev
		_who_flow.add_child(_chip(str(_names[d]), _who[d], func():
			_who[d] = not _who[d]
			_fill(), "Who_" + d.validate_node_name()))
	var names := _picked().map(func(d): return str(_names[d]))
	var to := " and ".join(names) if names.size() <= 2 else "%d players" % names.size()
	_go.add_child(_chip((("Roll for %s ›" if _mode == "fall" else "Send to %s ›") % to) if names.size() else "Pick who", names.size() > 0, _send, "SendHurt"))
	if _mode == "damage":
		_go.add_child(_chip("Save for half…", false, _to_save, "SaveHalf"))
	_go.add_child(_chip("Cancel", false, close, "CancelHurt"))

# A step of a trap (core/traps.gd), for who was ticked before.
func fill_trap(what: String, st: Dictionary, ticked: Dictionary) -> void:
	_what.text = what
	_trap = str(st.get("say", ""))
	_mode = "fall" if str(st.card) == "fall" else "damage"
	_amt.text = str(int(st.ft)) if _mode == "fall" else str(st.dmg)
	_rolls = st.has("hit")
	_hit = int(st.get("hit", _hit))
	for dev in _who:
		_who[dev] = ticked.get(dev, false)
	_fill()

func _say_about() -> void:
	var ft := feet(_amt.text)
	_about.text = (_trap if _trap != "" and _mode == "damage" else "A trap, a potion: not a monster's attack.") if _mode != "fall" \
		else ("1d6 for every 10 feet, and Prone." + (" A monster's: on its card." if _mon == "" else "") if ft < 0 else ("Under 10 feet: no damage." if ft < 10 else "%dd6 bludgeoning, and Prone." % fall_dice(ft)))

# "30", "30 ft" → 30; -1 when it isn't a number of feet.
static func feet(text: String) -> int:
	var m := RegEx.create_from_string("^(\\d{1,5})\\s*(?:ft\\.?|feet|')?$").search(text.strip_edges().to_lower())
	return int(m.get_string(1)) if m != null else -1

static func fall_dice(ft: int) -> int:
	return mini(ft / 10, 20)

func _by_2024(who: String) -> bool:
	var sh: Dictionary = net.sheet_for(who) if who != _mon else {}
	return (load("res://core/edition.gd").of(sh) if not sh.is_empty() else Monsters.table_year()) == "2024"

# Each one's own dice: a player's through their device as any hit, a monster's here, through its resistances.
func _fall(who: Array) -> void:
	var ft := feet(_amt.text)
	if ft < 10 or who.is_empty():
		_err.text = "Pick who fell." if ft >= 10 else ("Under 10 feet: no damage." if ft >= 0 else "How far they fell, in feet, like 30.")
		_err.visible = true
		return
	var said := []
	var did := {"hits": [], "toks": [], "fx": []}
	for id in who:
		var r: Dictionary = Play.roll("%dd6" % fall_dice(ft))
		var half: bool = _water and _by_2024(str(id))  # "On a successful check, any damage resulting from the fall is halved."
		var n := int(r.total) / 2 if half else int(r.total)
		var from := "A fall of %d ft%s" % [ft, " into water" if half else ""]
		if str(id) == _mon:
			var tk: Dictionary = net.table_token(_mon)
			var got: Array = Monsters.after_defences(Monsters.now(net, tk), n, "bludgeoning")
			n = int(got[0])
			var hurt: Dictionary = net.hurt_token(_mon, n, from, "bludgeoning", "", load("res://core/turn_due.gd").unseen(net, _mon))
			if int(hurt.get("hp", 0)) > 0 and not "Prone" in load("res://ui/hit_card.gd")._immune_to(Monsters.of(tk)) + load("res://ui/dm_card.gd")._fight_conds(net, _mon):
				net.fight_op({"op": "cond", "id": _mon, "n": "Prone", "on": true, "left": -1, "own": true})
			if hurt.size():
				did.toks.append([_mon, int(hurt.was) - int(hurt.hp)])
				did.fx.append([_mon, str(hurt.fx)])
			said.append("%s %d%s" % [str(_names[id]), n, (" (%s)" % got[1]) if str(got[1]) != "" else ""])
			continue
		if n > 0:
			did.hits.append(net.send_hit(str(id), {"from": from, "to": str(_names[id]), "attack": "", "dmg": n, "type": "bludgeoning", "fall": ft,
				"dice": str(r.text), "rolls": [CombatLog.roll("damage", "%s = %d%s" % [str(r.text), int(r.total), ", half: %d" % n if half else ""], "", false, true)]}))
		said.append("%s %d" % [str(_names[id]), n])
	if _due != "":
		net.due_did(_due, did.merged({"t": "fell %d ft: %s" % [ft, str(said[0]).trim_prefix(str(_names[who[0]]) + " ")]}))
	net.say("info", "Fell %d ft, %dd6: %s" % [ft, fall_dice(ft), ", ".join(said)], 7)
	close()

func _send() -> void:
	var devs := _picked()
	if _mode == "fall":
		_fall(devs)
		return
	var d := parse(_amt.text)
	if d.is_empty() or int(d.n) <= 0:
		_err.text = "A number or dice, like 4d10 fire, 2d4+2 or 10." + (" The type: acid, cold, fire, force, lightning…" if _mode == "damage" else "")
		_err.visible = true
		return
	if devs.is_empty():
		_err.text = "Pick who it's for."
		_err.visible = true
		return
	var what := _what.text.strip_edges()
	if _mode == "damage" and _rolls:
		_attack(devs, what if what != "" else "The DM")
		close()
		return
	var n := int(d.n)
	for dev in devs:
		match _mode:
			"damage":
				net.send_hit(str(dev), {"from": what if what != "" else "The DM", "to": str(_names[dev]), "attack": "", "dmg": n, "type": str(d.type), "dice": str(d.text)}.merged({"parts": d.parts} if d.has("parts") else {}))
			"heal":
				net.send_heal(str(dev), {"from": "The DM", "to": str(_names[dev]), "what": what if what != "" else "healing", "n": n})
			"temp":
				net.send_heal(str(dev), {"from": "The DM", "to": str(_names[dev]), "what": what if what != "" else "temporary hit points", "n": 0, "temp": n})
	var word: String = {"damage": "%d%s damage" % [n, (" " + str(d.type)) if str(d.type) != "" else ""], "heal": "+%d HP" % n, "temp": "%d temp HP" % n}[_mode]
	var rolled := (" (%s)" % str(d.text)) if str(d.text).contains("d") else ""
	net.say("info", "%s%s: %s" % [word, rolled, ", ".join(devs.map(func(x): return str(_names[x])))], 5)
	close()

# A d20 against each one's AC, from their sheet (one that hasn't come: it hits, the DM's Undo is there); a hit's
# damage is rolled for each, its dice twice on a 20.
func _attack(devs: Array, what: String) -> void:
	var said := []
	for dev in devs:
		var sh: Dictionary = net.sheet_for(str(dev))
		var ac := int(load("res://core/engine.gd").compute(sh).armorClass.total) if not sh.is_empty() else 0
		var d20 := randi_range(1, 20)
		var hit: bool = d20 != 1 and (d20 == 20 or d20 + _hit >= ac)
		var crit: bool = d20 == 20 and load("res://core/item_rules.gd").wearing(sh, "Adamantine Armor").is_empty()  # a normal hit on it
		var rolls := [CombatLog.d20("to hit", d20, d20 + _hit, "AC %d" % ac if ac > 0 else "", false, true)]
		said.append("%s: %d%s, %s" % [str(_names[dev]), d20 + _hit, " vs AC %d" % ac if ac > 0 else "", "hit" if hit else "missed"])
		if not hit:
			net.log_put({"id": net.new_id(), "k": "hit", "from": what, "to": str(_names[dev]), "attack": "", "miss": true, "undone": false, "rolls": rolls, "at": Time.get_unix_time_from_system()})
			continue
		var amt := _amt.text.strip_edges().to_lower()
		var d := parse(load("res://ui/sheet.gd").crit_dice(RegEx.create_from_string("(?<!\\d)d(?=\\d)").sub(amt, "1d", true)) if crit else amt)
		net.send_hit(str(dev), {"from": what, "to": str(_names[dev]), "attack": "", "dmg": int(d.n), "type": str(d.type), "dice": str(d.text), "roll": d20 + _hit, "ac": ac, "crit": crit,
			"rolls": rolls + [CombatLog.roll("damage", str(d.text), "", false, true)]}.merged({"parts": d.parts} if d.has("parts") else {}))
	net.say("info", "; ".join(said), 7)

# Damage with a save for half: the call for a save, with this filled in.
func _to_save() -> void:
	var any := _picked().size() > 0
	var sc = SaveCall.open(get_tree(), t, net)  # added to the tree there, so it's ready now
	sc._what.text = _what.text
	sc._dmg.text = _amt.text
	if any:
		for dev in sc._who:
			sc._who[dev] = _who.get(dev, false)
	sc._fill()
	close()

func close() -> void:
	name = "HurtHealGone"
	queue_free()
