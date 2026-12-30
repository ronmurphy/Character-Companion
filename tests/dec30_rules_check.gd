# Small rules of 2026-12-30: 2014's Harm never brings a player under 1 hit point, Regenerate's hit point a turn, out of a
# grapple with Freedom of Movement, a ghost that ends its turn inside something, 2024's invisible stalker and its
# initiative. With tests/turn_start_check.gd's table and helpers. Through tests/all.sh (dec30_rules). -- OUT_DIR
extends "res://tests/turn_start_check.gd"

const MonsterCast := preload("res://core/monster_cast.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const THESE := 30

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_stalker()
	for y in ["2014", "2024"]:
		await _harm(y)
		await _regrow(y)
		await _slip(y)
		await _ghost(y)
	if ran != THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or THESE is old)" % [ran, THESE])
		failed += 1
	print("dec30_rules: %d failed" % failed)
	quit(1 if failed else 0)

func _pmax() -> int:
	return int(Rules.compute(me).hitPoints.max)

# ---------- 2024: Invisible as initiative is rolled ----------

func _stalker() -> void:
	var tk := {"id": "s", "name": "Stalker", "art": "invisible-stalker", "ed": "2024"}
	var of := func(t: Dictionary, surp: String) -> Array: return range(40).map(func(_i): return Fight.entry_for(t, "dm", surp))
	ok("2024's invisible stalker: the higher of its two d20s", of.call(tk, "").all(func(e): return int(e.d) == maxi(e.two[0], e.two[1]) and int(e.init) == int(e.d) + int(e.mod)))
	ok("…surprised too: they cancel out, one d20", of.call(tk, "2024").all(func(e): return int(e.d) == int(e.two[0])))
	ok("2014's has no such rule", of.call(tk.merged({"ed": "2014"}, true), "").all(func(e): return int(e.d) == int(e.two[0])))
	ok("…nor has a 2024 imp, that can turn invisible", of.call(tk.merged({"art": "imp"}, true), "").all(func(e): return int(e.d) == int(e.two[0])))

# ---------- Harm on a player ----------

func _harm(y: String) -> void:
	await _hero_on(y, ["m1", "Mummy Lord", "mummy-lord"])
	var rider: Dictionary = {"conds": []}.merged(MonsterCast.LEAVES[y]["Harm"].rec, true)
	rider = MonsterSaves.wire(rider).rider
	var full := _pmax()
	var hit := func(id: String, n: int, made: bool): net.take_hit({"id": id, "from": "Mummy Lord", "from_id": "m1", "to": "Eri", "to_dev": net.my_id(), "attack": "Harm", "dmg": n, "type": "necrotic",
		"is_save": true, "save_made": made, "save_said": "CON save", "rider": rider.duplicate(true)})
	hit.call("h1", full + 30, false)
	await _frames()
	if y == "2014":
		ok("2014's Harm, far more than she has: 1 hit point left, and not dead", _php() == 1 and Play.death_state(me) == "", [_php(), _pmax(), Play.death_state(me)])
	else:
		ok("2024's Harm can bring her to 0, and her maximum to 1, not to 0", _php() == 0 and _pmax() == 1 and Play.death_state(me) != "dead", [_php(), _pmax(), Play.death_state(me)])
	await _player_done()
	await _hero_on(y, ["m1", "Mummy Lord", "mummy-lord"])
	hit.call("h2", 5, false)
	ok(y + ": a small one, failed: 5 off, the maximum too", _php() == full - 5 and _pmax() == full - 5, [_php(), _pmax(), full])
	hit.call("h3", full + 30, true)
	ok(y + ": saved: " + ("still not under 1" if y == "2014" else "it can take her down") + ", the maximum as it was", (_php() == (1 if y == "2014" else 0)) and _pmax() == full - 5, [_php(), _pmax()])
	await _player_done()

# ---------- Regenerate ----------

func _regrow(y: String) -> void:
	await _hero_on(y)
	var full := _php()
	Play.damage(me, 6)
	ItemPlay.add_spell(me, {"name": "Regenerate", "mod": 3, "hours": 1.0, "from": "dev2"})
	ok(y + ": Regenerate shows on her Status, for an hour", ItemPlay.text_of(me, ItemPlay.records(me)[0]).contains("1 hit point back"), ItemPlay.records(me))
	ok(y + ": 1 hit point back as her turn starts, once a turn", ItemPlay.turn_heal(me, "a|1") == 1 and ItemPlay.turn_heal(me, "a|1") == 0 and ItemPlay.turn_heal(me, "a|2") == 1 and _php() == full - 4, [_php(), full])
	Play.damage(me, full - 4)
	var down := Play.death_state(me)
	ok(y + ": at 0 too: she's up again", down == "down" and ItemPlay.turn_heal(me, "a|3") == 1 and _php() == 1 and Play.death_state(me) == "", [down, _php(), Play.death_state(me)])
	Play.set_death_saves(me, 0, 3)
	me.state["damage"] = _pmax()
	ok(y + ": not when she's dead", ItemPlay.turn_heal(me, "a|4") == 0 and _php() == 0)
	await _player_done()

# ---------- out of a grapple ----------

func _slip(y: String) -> void:
	await _hero_on(y, ["c1", "Crocodile", "crocodile"])
	_my_turn()
	Play.set_condition(me, "Grappled", true)
	ui.mark_dirty()
	await _frames(3)
	ok(y + ": held, with no such spell: nothing to tap", ui.find_child("SlipFree", true, false) == null)
	ItemPlay.add_spell(me, {"name": "Freedom of Movement", "mod": 3, "hours": 1.0, "from": "dev2"})
	Play.set_condition(me, "Grappled", true)
	ui.mark_dirty()
	await _frames(3)
	var b = ui.find_child("SlipFree", true, false)
	ok(y + ": with Freedom of Movement: Get free", b != null)
	ui._slip_free()
	var line: Array = net.combat_log.filter(func(e): return e.get("free") is Dictionary)
	ok(y + ": 5 ft of her movement, and no action", int(net.my_turn().get("moved", 0)) == 5 and net.my_turn().get("action", false) != true and line.size() == 1 and str(line[0].free.slip) == "Freedom of Movement", [net.my_turn(), line])
	await _player_done()

# ---------- a ghost in a wall ----------

func _ghost(y: String) -> void:
	await _foes([["g1", "Ghost", "ghost", {"ed": y}], ["o1", "Ogre", "ogre", {"ed": y}]])
	var spot := func(id: String) -> Array:
		var tk: Dictionary = net.table_token(id)
		return [int(tk.c), int(tk.r)]
	_to("g1")
	ok(y + ": a ghost in the open: nothing", _rows("harm").is_empty(), _rows())
	net.host_rec()["nogo"] = [spot.call("g1"), spot.call("o1")]
	var r := _rows("harm")
	ok(y + ": on ground the DM painted no-go: 1d10 force as its turn ends", r.size() == 1 and r[0].at == "end" and str(r[0].text).contains("1d10 force") and str(r[0].id) == "g1", _rows())
	_to("o1")
	ok(y + ": an ogre there takes none", _rows("harm").all(func(x): return str(x.id) == "g1"), _rows())
	net.host_rec().erase("nogo")
	await _dm_done()
