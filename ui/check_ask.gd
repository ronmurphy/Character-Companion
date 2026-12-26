# The DM asks this player for an ability check (core/check_call.gd; the user's pick, 2026-12-25: A in
# mockups/shots/app/srd-batch2-options-check.jpg): the save's card (ui/save_ask.gd) with the check's words: "The DM
# asks for a check", "Stealth (DEX) · DC 13 · Sneak past the guards", "Your Stealth: +5", and for a group's
# "Together: at least half of you have to make it." The same Roll and I rolled, and what can still help a failed one.
#   done: save_ask's r, with nat: the d20 as it fell, when it counts as another (Reliable Talent)
extends "res://ui/save_ask.gd"

const Call := preload("res://core/check_call.gd")
const PlayRules := preload("res://core/play.gd")

var _q := {}
var _w := {}  # what they roll it with (core/check_call.gd rolls_with)

func setup_check(theme: Dictionary, ch: Dictionary, q: Dictionary, w: Dictionary) -> Control:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	_ch = ch
	_q = q
	_w = w
	_ab = str(w.ab)
	_bonus = int(w.bonus) - int(w.minus)
	_dc = int(q.get("dc", 0))
	_hide = q.get("hide_dc", false) == true
	_what = str(q.get("why", ""))
	_mode = maxi(0, ["", "adv", "dis"].find(str(w.mode)))
	name = "CheckAsk"
	var v := _begin()
	v.add_child(K.L("The DM asks for a check", t.fh, 22, t.accent, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	v.add_child(K.L(" · ".join([Call.said(q), "" if _hide else "DC %d" % _dc, _what].filter(func(x): return x != "")), t.fb, 18, t.text, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	v.add_child(K.L("Your %s: %s" % [_title(), ("+%d" % _bonus) if _bonus >= 0 else ("−%d" % -_bonus)], t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER))
	if int(w.minus) > 0:
		_line(v, "−%d for %s, taken off already." % [int(w.minus), str(w.minus_why)], t.danger, "SaveMinus")
	if Call.guided(ch, q):
		_line(v, "Guidance: the app adds a d4.", t.success, "CheckGuided")
	if str(w.why) != "":
		_line(v, str(w.why) if _mode == 0 else "%s: %s" % [str(w.why), MODES[_mode].to_lower()], t.accent, "SaveWhy")
	if q.get("together", false) == true:
		_line(v, "Together: at least half of you have to make it.", t.accent, "CheckTogether")
	_buttons(v)
	return _end(v)

func _line(v: VBoxContainer, text: String, col: Color, nm: String) -> void:
	var l := K.L(text, t.fb, 14, col, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
	l.name = nm
	v.add_child(l)

func _kind() -> String:
	return "check"

func _title() -> String:
	return Call.title(_q)

func _sum(n: int) -> int:
	return maxi(n + _bonus, int(_w.might))

# A 9 or lower with Reliable Talent is a 10: said with the roll, and counted before "it failed" is asked.
func _counts(r: Dictionary) -> void:
	var c := Call.counts(_ch, _w, int(r.n))
	if int(c.d) == int(r.n):
		return
	r["nat"] = int(r.n)
	r["n"] = int(c.d)
	r["how"] = "; ".join([str(r.get("how", "")), str(c.line)].filter(func(x): return x != ""))

func _question(r: Dictionary) -> Dictionary:
	var plus := []
	if Call.guided(_ch, _q):
		r["b4"] = randi_range(1, 4)
		plus.append([int(r.b4), "Guidance"])
	return {"kind": "check", "ab": _ab, "title": _title(), "what": _what, "d": int(r.n), "dice": [], "bonus": int(_w.bonus), "minus": int(_w.minus),
		"minus_why": str(_w.minus_why), "plus": plus, "might": int(_w.might), "dc": 0 if _hide else _dc, "hidden": _hide, "mode": str(["", "adv", "dis"][_mode])}
