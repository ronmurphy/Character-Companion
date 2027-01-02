# Two rules the owner settled on 2027-01-02 (docs/srd-rulings.md, "Changed at the owner's word"): 2024's Call Lightning by
# the cloud's own place, at both pickers (ui/map_still.gd, ui/area_place.gd), and 2014's Lore bard, whose Expertise at
# level 3 may go on one of the college's three skills: the level-up page, a build's page, the plan, a level down and up.
# With tests/srd_area_check.gd's table and helpers. Through tests/all.sh (duet02_rules): its own settings.
extends "res://tests/srd_area_check.gd"

const Maker := preload("res://core/maker.gd")
const Build := preload("res://core/build_plan.gd")
const LevelUp := preload("res://core/level_up.gd")
const Rules := preload("res://core/engine.gd")
const U := preload("res://core/util.gd")
const DUETS := 53

var ran := 0
var ss: Node = null

func ok(what: String, good: bool, got = "") -> void:
	ran += 1
	super(what, good, got)

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(960, 320, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	for f in ["t", "u"]:
		im.save_jpg("user://%s.jpg" % f)
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nfunc _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"\", hint := \"\") -> String:\n\treturn str(picks[0])\n"
	if Sub.reload() != OK:
		ok("the sheet stand-in reads", false)
	_words()
	await _upright()
	await _sideways()
	await _old_year()
	_asked()
	_levelled()
	await _page()
	await _plan()
	if ran != DUETS:
		ok("%d checks ran, not %d: one crashed on the way (or DUETS is old)" % [ran, DUETS], false)
	print("duet02_rules: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(0 if fails == 0 else 1)

# ---------- J1: 2024's Call Lightning goes by its cloud ----------

const OUT70 := "Outside your storm cloud: 70 ft from where you cast it (60 ft)"
const OUT68 := "Outside your storm cloud: 68 ft from where you cast it (60 ft)"

# Wren at (10, 10) on a map of 60 by 20 squares; Sorrel, the one aimed at, 70 ft off; Kenny and Holt 20 ft off.
func _druid(y: String, c := 10, file := "t", was := {}) -> Dictionary:
	var ch := was if was.size() else _pc(y, ["Call Lightning"], {"classes": [{"name": "Druid", "level": 9, "hitDie": 8, "hitDiceUsed": 0}]})
	if ss != null:
		ss.queue_free()
		await _frames(2)
	ss = await _sheet(ch)
	ch["maps"] = [{"map": "user://%s.jpg" % file, "table": true, "cols": 60, "rows": 20, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 60, "h": 1.0 / 20}, "tokens": [
		{"id": "me1", "name": "Wren", "me": true, "c": c, "r": 10, "target": "b1"}, {"id": "b1", "name": "Sorrel", "art": "bandit", "c": 24, "r": 10, "hp": 30},
		{"id": "b2", "name": "Kenny", "art": "bandit", "c": 14, "r": 10, "hp": 30}, {"id": "p1", "name": "Holt", "c": 14, "r": 11, "owner": "holtdev"}]}]
	net.shared_file = file + ".jpg"
	return ch

func _walk(ch: Dictionary, c: int) -> void:
	ch.maps[0].tokens[0].c = c

func _words() -> void:
	var at := func(x: float, y: float) -> String: return Area.cloud_words({"cloud": {"x": 10.5, "y": 10.5}}, {"shape": "sphere", "size": 5, "at": Vector2(x, y)}, 5)
	ok("under the cloud: no words, to its very edge", at.call(14.5, 10.5) == "" and at.call(22.5, 10.5) == "" and at.call(19, 18) == "", [at.call(22.5, 10.5), at.call(19, 18)])
	ok("…past it: how far, and the 60", at.call(25.5, 10.5) == "Outside your storm cloud: 75 ft from where you cast it (60 ft)", at.call(25.5, 10.5))
	ok("…counted as the ring is drawn, slantwise too", at.call(19, 19) == "Outside your storm cloud: 61 ft from where you cast it (60 ft)", at.call(19, 19))
	ok("…no cloud, no words", Area.cloud_words({}, {"shape": "sphere", "size": 5, "at": Vector2(50, 50)}, 5) == "")

# The card of a phone held upright, once it's there.
func _card() -> Control:
	for k in 60:
		await process_frame
		if _still() != null and _still()._cast != null:
			await _frames(3)
			return _still()
	return null

func _ticks() -> Control:
	for x in root.get_children():
		if x.get_script() == load("res://ui/heal_pick.gd") and not x.is_queued_for_deletion():
			return x
	return null

func _tap_at(p: Control, c: int, r: int) -> void:
	p._pic.tapped.emit(Vector2i(c, r), {})
	await _frames(3)

func _upright() -> void:
	var ch: Dictionary = await _druid("2024")
	net._out.clear()
	ss._cast(0, 4)
	var p := await _card()
	ok("upright, the first bolt at one 70 ft off: said, in words that wrap", p._far_l.visible and p._far_l.text == OUT70 and p._far_l.autowrap_mode != TextServer.AUTOWRAP_OFF, [p._far_l.visible, p._far_l.text])
	ok("…no refusal: Cast is lit, the area isn't grey", p._cast_l.text == "Cast on 1" and p._cast.modulate.a == 1.0 and not p._pic.area_far() and p._far_l.label_settings.font_color == p.t.accent, [p._cast_l.text, p._cast.modulate.a])
	await shot("upright_first")
	await _tap_at(p, 14, 10)
	ok("…under it: nothing said", not p._far_l.visible, p._far_l.text)
	await _tap_at(p, 40, 10)
	ok("…past the spell's own 120 ft: out of range, as ever", p._pic.area_far() and p._far_l.text.begins_with("Out of range: 150 ft") and not p._far_l.text.contains("cloud") and p._cast.modulate.a < 1.0 and p._far_l.label_settings.font_color == p.t.danger, p._far_l.text)
	await _tap_at(p, 24, 10)
	_press(p._cast)
	await _frames(20)
	ok("…cast there all the same, on Sorrel", _names(_sent(net, "attack")) == ["Sorrel"] and int(ch.spellSlots.standard[3].used) == 1, _sent(net, "attack"))
	ok("…where they stood is kept, with its map", ch.spells[0].get("cloud") == {"x": 10.5, "y": 10.5, "map": "t.jpg"}, ch.spells[0].get("cloud"))
	# Later, 155 ft on, the app closed in between.
	ch = await _druid("2024", 41, "t", JSON.parse_string(JSON.stringify(ch)))
	net._out.clear()
	net.combat_log.clear()
	ss.said = ""
	ss.roll_later(0)
	p = await _card()
	ok("a later bolt is placed the same way, its own dice said", p != null and _text(p).contains("4d10 lightning") and _text(p).contains("half on a save"), _text(p) if p != null else "")
	if p == null:
		return
	ok("…70 ft from where it was cast, though they stand elsewhere now", p._far_l.visible and p._far_l.text == OUT70 and p._cast.modulate.a == 1.0, p._far_l.text)
	await shot("upright_later")
	await _tap_at(p, 14, 10)
	ok("…135 ft from them and under the cloud: nothing said, nothing refused", not p._far_l.visible and p._cast.modulate.a == 1.0, p._far_l.text)
	_press(p._cast)
	await _frames(20)
	var sent := _sent(net, "attack")
	var hits := _sent(net, "hit")
	ok("…Kenny's DEX save goes to the DM's card, half on a save", _names(sent) == ["Kenny"] and sent[0].save_ab == "dex" and sent[0].half == true and int(sent[0].dc) > 0 and int(sent[0].dmg) >= 4 and sent[0].type == "lightning" and int(sent[0].lv) == 4, sent)
	ok("…Holt, in it too, saves on their own device", hits.map(func(x): return x.to) == ["holtdev"] and int(hits[0].h.dmg) == int(sent[0].dmg), hits)
	var log: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "area")
	ok("…one line in the history, no slot, nothing to report by hand", log.size() == 1 and "Holt" in log[0]["in"] and U.ag(log[0], "rolls").size() == 1 and str(log[0].rolls[0].t).begins_with("damage 4d10") and int(ch.spellSlots.standard[3].used) == 1 and not ss.said.contains("Report") and ss.said.contains("Kenny"), [log, ss.said])
	# Cancel spends nothing.
	net._out.clear()
	ss.roll_later(0)
	p = await _card()
	p._finish({"cancel": true})
	await _frames(10)
	ok("…Cancel: no bolt, and no list after it", _sent(net, "attack").is_empty() and _ticks() == null, _sent(net, "attack"))
	# Another map: nothing to measure by.
	ch = await _druid("2024", 41, "u", ch)
	ss.roll_later(0)
	p = await _card()
	ok("…on another map: no cloud, no words", p != null and not p._far_l.visible and not p._pic.area_spec.has("cloud") and not p._pic.area_far(), p._pic.area_spec if p != null else {})
	p._finish({"cancel": true})
	await _frames(10)
	# Cast again there: the cloud is there now.
	ss._cast(0, 3)
	p = await _card()
	_press(p._cast)
	await _frames(20)
	ok("…cast again: the new place", ch.spells[0].get("cloud") == {"x": 41.5, "y": 10.5, "map": "u.jpg"}, ch.spells[0].get("cloud"))

# The map's own bar, on a wide screen.
func _sideways() -> void:
	var ch: Dictionary = await _druid("2024")
	var mv = load("res://ui/map_view.gd").new().setup(ch, load("res://ui/themes.gd").get_theme("obsidian"))
	mv.size = Vector2(1100, 800)
	root.add_child(mv)
	await _frames(10)
	net._out.clear()
	ss._cast(0, 3)
	await _frames(12)
	var pl = mv.area_place
	ok("on the map, the bar and no card", pl != null and _still() == null)
	pl.origin = Vector2(24, 10)
	pl._build_bar()
	await _frames(3)
	ok("…the first bolt past the cloud: said, not out of range", _text(pl).contains(OUT68) and not _text(pl).contains("Out of range") and not pl._far(), _text(pl))
	await shot("sideways")
	var l: Label = pl.find_children("*", "Label", true, false).filter(func(x): return x.text == OUT68)[0]
	ok("…in words that wrap", l.autowrap_mode != TextServer.AUTOWRAP_OFF)
	pl.origin = Vector2(35, 10)
	pl._build_bar()
	await _frames(3)
	ok("…past the spell's own 120 ft: out of range, as ever", _text(pl).contains("Out of range: 123 ft away (120 ft)") and not _text(pl).contains("cloud"), _text(pl))
	pl.origin = Vector2(24, 10)
	pl._build_bar()
	await _frames(3)
	_press(_with_text(pl, "Cast here"))
	await _frames(20)
	ok("…Cast here works there", _names(_sent(net, "attack")) == ["Sorrel"] and ch.spells[0].get("cloud") == {"x": 10.5, "y": 10.5, "map": "t.jpg"}, [_sent(net, "attack"), ch.spells[0].get("cloud")])
	_walk(ch, 41)
	net._out.clear()
	ss.roll_later(0)
	await _frames(12)
	pl = mv.area_place
	ok("…a later bolt: placed on the map", pl != null and _ticks() == null)
	if pl != null:
		pl.origin = Vector2(24, 10)
		pl._build_bar()
		await _frames(3)
		ok("…by the cloud, not by where they are now", _text(pl).contains(OUT68), _text(pl))
		pl.origin = Vector2(14, 11)
		pl._build_bar()
		await _frames(3)
		ok("…135 ft from them and under it: nothing said, nothing refused", not _text(pl).contains("cloud") and not _text(pl).contains("Out of range"), _text(pl))
		_press(_with_text(pl, "Cast here"))
		await _frames(20)
		ok("…and it strikes there", _names(_sent(net, "attack")) == ["Kenny"] and _sent(net, "hit").size() == 1, _sent(net, "attack"))
	net._out.clear()
	ss.said = ""
	ss.roll_later(0)
	await _frames(12)
	pl = mv.area_place
	if pl != null:
		pl.origin = Vector2(18, 5)
		pl._build_bar()
		await _frames(3)
		_press(_with_text(pl, "Cast here"))
		await _frames(20)
	ok("…on empty ground: rolled, nobody hit, nothing to report by hand", _sent(net, "attack").is_empty() and ss.said.contains("Damage: 3d10") and not ss.said.contains("Report"), ss.said)
	mv.queue_free()
	await _frames()

func _old_year() -> void:
	var ch: Dictionary = await _druid("2014")
	net._out.clear()
	ss._cast(0, 3)
	var p := await _card()
	ok("2014: \"a point you can see within range\": 70 ft off, nothing said", not p._far_l.visible and not p._pic.area_spec.has("cloud") and int(p._pic.area_spec.range) == 120, p._far_l.text)
	_press(p._cast)
	await _frames(20)
	ok("…cast, no cloud kept", _names(_sent(net, "attack")) == ["Sorrel"] and not ch.spells[0].has("cloud"), ch.spells[0].keys())
	_walk(ch, 41)
	net._out.clear()
	ss.roll_later(0)
	await _frames(10)
	var q := _ticks()
	ok("…a later bolt: ticked in the list, as it was", q != null and _still() == null and _text(q).contains("Greyed: farther than 120 ft from you."), _text(q) if q != null else "")
	if q != null:
		q._finish({"to": [{"kind": "token", "id": "b2", "name": "Kenny"}]})
	await _frames(20)
	ok("…and sent", _names(_sent(net, "attack")) == ["Kenny"], _sent(net, "attack"))
	ss.queue_free()
	await _frames()

# ---------- J2: 2014's Lore bard, Expertise on one of the college's three ----------

func _bard(y := "2014", lv := 2) -> Dictionary:
	return JSON.parse_string(JSON.stringify(Maker.make({"year": y, "class": "Bard", "level": lv, "id": "lore", "species": "Elf", "background": "Acolyte", "skills": ["performance", "deception", "persuasion"]})))

static func _rows(ch: Dictionary, type: String) -> Array:
	return ch.modifiers.filter(func(m): return m.type == type).map(func(m): return str(m.subType))

static func _ids(a: Dictionary) -> Array:
	return a.from.map(func(e): return e.id)

# Every doubled skill is one they're trained in.
static func _sound(ch: Dictionary) -> bool:
	var prof := _rows(ch, "proficiency")
	return _rows(ch, "expertise").all(func(s): return s in prof)

static func _prof(ch: Dictionary, id: String) -> float:
	return U.num(Rules.compute(ch).skills.filter(func(s): return s.id == id)[0].prof)

func _asked() -> void:
	var ch := _bard()
	var had := _rows(ch, "proficiency")
	var at := func(picks: Dictionary) -> Array: return Maker.asks(ch, 0, 3, "Lore", {"mods": [], "picks": picks})
	var a: Array = at.call({})
	ok("2014 Lore bard 3: the three skills first, then Expertise", a.slice(0, 2).map(func(x): return x.key) == ["skills", "expertise"] and int(a[1].n) == 2, a.map(func(x): return x.key))
	ok("…which may go on the app's own three", a[0].pick.size() == 3 and a[0].pick.all(func(s): return s in _ids(a[1]) and not s in had), [a[0].pick, _ids(a[1])])
	ok("…its own pick for it stays on two they had", a[1].pick.size() == 2 and a[1].pick.all(func(s): return s in had), a[1].pick)
	a = at.call({"skills": ["stealth", "arcana", "athletics"]})
	ok("…on the player's three, and on no skill let go", ["stealth", "arcana", "athletics"].all(func(s): return s in _ids(a[1])) and _ids(a[1]).all(func(s): return s in had + ["stealth", "arcana", "athletics"]), _ids(a[1]))
	ok("…nothing of it without the college", Maker.asks(ch, 0, 3, "other", {"mods": [], "picks": {"skills": ["stealth"]}}).map(func(x): return [x.key, "stealth" in _ids(x)]) == [["expertise", false]])
	var l24 := _bard("2024")
	var b: Array = Maker.asks(l24, 0, 3, "College of Lore", {"mods": [], "picks": {}})
	ok("2024: Expertise came at 2, only the three are asked", b.map(func(x): return x.key) == ["skills"] and _rows(l24, "expertise").size() == 2, b.map(func(x): return x.key))

func _levelled() -> void:
	var ch := _bard()
	var was := [_rows(ch, "proficiency"), _rows(ch, "expertise")]
	Maker.level(ch, {"class": "Bard", "sub": "Lore", "picks": {"skills": ["stealth", "arcana", "athletics"], "expertise": ["stealth", "persuasion"]}})
	ok("taken: Stealth new and doubled", _rows(ch, "expertise") == ["stealth", "persuasion"] and _prof(ch, "stealth") == 2.0 and _prof(ch, "arcana") == 1.0 and _sound(ch), _rows(ch, "expertise"))
	LevelUp.undo(ch, 0)
	ok("…taken back: neither stays", [_rows(ch, "proficiency"), _rows(ch, "expertise")] == was, _rows(ch, "expertise"))
	Maker.level(ch, {"class": "Bard", "sub": "Lore", "picks": {"skills": ["nature", "arcana", "athletics"], "expertise": ["stealth", "persuasion"]}})
	ok("…up again without Stealth: two doubled, both trained", not "stealth" in _rows(ch, "proficiency") + _rows(ch, "expertise") and _rows(ch, "expertise").size() == 2 and _sound(ch), _rows(ch, "expertise"))

func _win() -> Node:
	return root.find_child("LevelUpWindow", true, false)

# A chip of the level-up page: under "three more skills", or under Expertise.
func _chip(id: String, last: bool) -> Control:
	var l := _win().find_children("Pick_" + id, "", true, false).filter(func(c): return not c.is_queued_for_deletion())
	return null if l.is_empty() else l[-1 if last else 0]

func _tap_chip(id: String, last: bool) -> void:
	var c := _chip(id, last)
	ok("there's %s to tap" % id, c != null)
	if c != null:
		_press(c)
	await _frames(4)

func _page() -> void:
	var ch := _bard()
	ch.identity["levelling"] = "milestone"
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	await _frames()
	load("res://ui/level_up.gd").open_level(sh, 0)
	await _frames(4)
	var w = _win().get_meta("w")
	w.st.sub = "Lore"
	w.st.picks = {"skills": ["stealth", "arcana", "athletics"], "expertise": ["performance", "persuasion"]}
	w._refill()
	await _frames(4)
	await _tap_chip("stealth", true)
	ok("the page: Expertise on the new Stealth", w.st.picks.expertise == ["persuasion", "stealth"], w.st.picks)
	await _tap_chip("stealth", false)
	ok("…let go with no other picked: the app would take Stealth itself, so it may stay doubled", w.st.picks == {"skills": ["arcana", "athletics"], "expertise": ["persuasion", "stealth"]}, w.st.picks)
	await _tap_chip("nature", false)
	ok("…Nature instead: Stealth's Expertise goes, and isn't offered", w.st.picks.expertise == ["persuasion"] and w.st.picks.skills == ["arcana", "athletics", "nature"] and _win().find_children("Pick_stealth", "", true, false).size() == 1, w.st.picks)
	w.st.merge({"how": "avg", "die": 5}, true)
	w._refill()
	await _frames(4)
	_press(_win().find_child("LevelUpDo", true, false))
	await _frames(6)
	ok("…levelled: two doubled, both trained, not Stealth", int(ch.classes[0].level) == 3 and "nature" in _rows(ch, "proficiency") and _rows(ch, "expertise").size() == 2 and not "stealth" in _rows(ch, "expertise") and _sound(ch), [ch.classes[0], _rows(ch, "expertise")])
	sh.queue_free()
	await _frames()

func _plan() -> void:
	var b: Dictionary = Build.clean({"year": "2014", "name": "P", "species": "Elf", "background": "Acolyte", "skills": ["performance", "deception", "persuasion"], "subs": {"Bard": "Lore"},
		"levels": ["Bard", "Bard", {"class": "Bard", "sub": "Lore", "picks": {"skills": ["Stealth", "Arcana", "Athletics"], "expertise": ["Stealth", "Persuasion"]}}]}).build
	var cache := []
	var row: Dictionary = Build.walk(b, cache)[2]
	ok("a plan: Expertise on the new Stealth, nothing left open", row.open.is_empty() and _prof(cache[2].ch, "stealth") == 2.0, [row.open, _rows(cache[2].ch, "expertise")])
	var mq = load("res://ui/make_quick.gd").new().setup(load("res://ui/themes.gd").get_theme("obsidian"), "2014")
	root.add_child(mq)
	await _frames()
	var mb = load("res://ui/make_build.gd").new(mq)
	mq.plan = mb
	mb.b = b
	mb._level_win(2)
	await _frames()
	var tap := func(name: String) -> void:  # the first of that name is the three skills'
		_press(_with_text(mq._win, name))
		await _frames()
	await tap.call("Nature")
	ok("…Nature for Stealth on its page: its Expertise goes", b.levels[2].picks.skills == ["arcana", "athletics", "nature"] and b.levels[2].picks.expertise == ["persuasion"], b.levels[2].picks)
	await tap.call("Stealth")
	ok("…and doesn't come back with it", b.levels[2].picks.skills == ["athletics", "nature", "stealth"] and b.levels[2].picks.expertise == ["persuasion"], b.levels[2].picks)
	cache = []
	Build.walk(b, cache)
	ok("…two doubled all the same, both trained", _rows(cache[2].ch, "expertise").size() == 2 and _sound(cache[2].ch), _rows(cache[2].ch, "expertise"))
	mq.queue_free()
	await _frames()
