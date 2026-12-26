# What an item adds to a hit for its charges (core/item_hit.gd), magic ammunition picked before the shot and a slaying
# arrow (core/ammo.gd), and the d20 of an item's last charge; both years' rules (the user's pick A, 2026-12-25). The
# player's card and sheet, and the DM's device. With tests/after_hit_check.gd's table and helpers. Through tests/all.sh
# (item_hit): it needs its own settings. -- OUT_DIR
extends "res://tests/after_hit_check.gd"

const ItemHit := preload("res://core/item_hit.gd")
const Ammo := preload("res://core/ammo.gd")
const Items := preload("res://core/srd_items.gd")
const Mine := 91

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_staffs()
	_last()
	_arrows()
	await _dm()
	await _charges_asked()
	await _last_undone()
	await _free_cast()
	await _bow()
	if ran != Mine:
		print("FAIL %d checks ran, not %d: one crashed on the way (or Mine is old)" % [ran, Mine])
		failed += 1
	print("item_hit: %d failed" % failed)
	quit(1 if failed else 0)

# A fighter with these of the free rules' items in hand, attuned.
static func armed(names: Array, year := "2014") -> Dictionary:
	var c := hero("Fighter", 8, [], year, {"abilities": {"str": {"base": 16}, "dex": {"base": 16}, "con": {"base": 12}, "wis": {"base": 10}}})
	for n in names:
		var it: Dictionary = Items.find(n, year)
		Play.add_item(c, it if not it.is_empty() else {"name": n, "quantity": 5, "type": "Ammunition", "magic": n.contains("+") or n.contains("Slaying")})
		c.items[-1].merge({"equipped": true, "attuned": Items.find(n, year).get("attune", false) == true or c.items[-1].requiresAttunement}, true)
	return c

static func it_of(c: Dictionary, n: String) -> Dictionary:
	for x in c.items:
		if str(x.name).begins_with(n):
			return x
	return {}

static func ks(g: Array) -> Array:
	return g[0].opts.map(func(o): return str(o.k) + (str(o.n) if int(o.n) > 0 else "")) if g.size() else []

# ---------- the staffs ----------

func _staffs() -> void:
	for y in ["2014", "2024"]:
		var c := armed(["Staff of Striking"], y)
		var it := it_of(c, "Staff of Striking")
		var a := atk(c, "Staff of Striking")
		it.charges["used"] = 3
		var g := ItemHit.groups(c, a)
		ok(y + ": Staff of Striking: 1 to 3 of its 10 charges, 1d6 force each", ks(g) == ["force1", "force2", "force3"] and g[0].head == "Charges on this hit · 7 left" and g[0].opts[1].dice == "2d6" and g[0].opts[1].type == "force", g)
		ok("…in a sentence", ItemHit.does(g[0].opts[1]) == "Adds 2d6 force. 5 charges left.", ItemHit.does(g[0].opts[1]))
		ok("…a critical hit rolls them twice", ItemHit.groups(c, a, {"crit": true})[0].opts[1].dice == "4d6")
		it.charges["used"] = 9
		ok("…with one left, one", ks(ItemHit.groups(c, a)) == ["force1"])
		it.charges["used"] = 10
		ok("…with none, or thrown, or not attuned: nothing", ItemHit.groups(c, a).is_empty() and ItemHit.groups(armed(["Staff of Striking"], y), a, {"far": true}).is_empty())
		it.charges["used"] = 0
		it.attuned = false
		ok("…", ItemHit.groups(c, a).is_empty())
		c = armed(["Staff of Withering"], y)
		g = ItemHit.groups(c, atk(c, "Staff of Withering"))
		ok(y + ": Withering: 1 charge, 2d10 necrotic and a DC 15 CON save", ks(g) == ["wither1"] and g[0].opts[0].dice == "2d10" and ItemHit.save(g[0].opts[0]) == {"p": "Wither", "dc": 15, "y24": y == "2024", "name": "Withering"} and g[0].head == "For 1 charge · 3 left", g)
		c = armed(["Staff of Power"], y)
		ok(y + ": Staff of Power: Power Strike is 2014's", ks(ItemHit.groups(c, atk(c, "Staff of Power"))) == (["force1"] if y == "2014" else []))
		c = armed(["Staff of Thunder and Lightning"], y)
		a = atk(c, "Staff of Thunder and Lightning")
		ok(y + ": Thunder, Lightning; 2024 also both, for the bonus action", ks(ItemHit.groups(c, a, {"bonus": true})) == (["lightning", "thunder"] if y == "2014" else ["lightning", "thunder", "storm"]) and ks(ItemHit.groups(c, a)) == ["lightning", "thunder"], ks(ItemHit.groups(c, a, {"bonus": true})))
		var o: Dictionary = ItemHit.groups(c, a)[0].opts[0]
		ok("…each once a dawn", ItemHit.spend(c, o) and not ItemHit.spend(c, o) and ks(ItemHit.groups(c, a, {"bonus": true})) == (["thunder"] if y == "2014" else ["thunder", "storm"]), c.state)
		ItemHit.unspend(c, o)
		ok("…and given back", ks(ItemHit.groups(c, a)) == ["lightning", "thunder"], c.state)
	var bare := {"id": "s", "name": "Staff of Striking", "quantity": 1, "requiresAttunement": true, "attuned": true}
	ok("one whose entry has no charges gets its ten", ks(ItemHit.groups({"items": [bare], "state": {}}, {"kind": "weapon", "item": "s"})) == ["force1", "force2", "force3"] and int(bare.charges.max) == 10, bare)
	ok("from a message: its own name, and magic", AfterHit.clean({"do": [{"p": "Wither", "dc": 15, "name": "Withering"}]})["do"] == [{"p": "Wither", "dc": 15, "y24": false, "name": "Withering", "magic": true}])

# ---------- the last charge ----------

func _last() -> void:
	var c := armed(["Staff of Striking", "Staff of Power", "Wand of Fireballs"])
	var st := it_of(c, "Staff of Striking")
	ok("charges left: nothing to roll", ItemHit.last(c, str(st.id)).is_empty())
	st.charges["used"] = int(st.charges.max)
	var l := ItemHit.last(c, str(st.id))
	ok("2014's Striking: a 1 leaves a plain quarterstaff", str(l.get("how", "")) == "plain" and str(l.one).contains("quarterstaff"), l)
	ItemHit.spent_out(c, str(st.id), l)
	ok("…it is one now, no bonus and no attunement", str(st.name) == "Quarterstaff" and (st.modifiers as Array).is_empty() and st.attuned == false and st.magic == false and int(atk(c, "Quarterstaff").toHit) == 6, [st, atk(c, "Quarterstaff").get("toHit")])
	var pw := it_of(c, "Staff of Power")
	pw.charges["used"] = int(pw.charges.max)
	l = ItemHit.last(c, str(pw.id))
	ok("2014's Power: a 1 leaves its +2, a 20 gives 1d8 + 2 back", str(l.get("how", "")) == "weak" and l.back == "1d8+2", l)
	ItemHit.some_back(c, str(pw.id), 5)
	ok("…5 back", int(pw.charges.max) - int(pw.charges.used) == 5)
	pw.charges["used"] = int(pw.charges.max)
	ItemHit.spent_out(c, str(pw.id), l)
	ok("…+2 to attacks and damage, and nothing else", str(pw.name) == "Quarterstaff, +2" and int(atk(c, "Quarterstaff, +2").toHit) == 8, pw)
	var w := it_of(c, "Wand of Fireballs")
	w.charges["used"] = int(w.charges.max)
	l = ItemHit.last(c, str(w.id))
	ok("a wand: a 1 and it's gone", str(l.get("how", "")) == "gone" and l.back == "", l)
	ItemHit.spent_out(c, str(w.id), l)
	ok("…", int(w.quantity) == 0 and ItemHit.last(c, str(w.id)).is_empty())
	for y in ["2014", "2024"]:
		var c2 := armed(["Staff of Withering", "Staff of Thunder and Lightning"], y)
		for x in c2.items:
			if x.charges is Dictionary:
				x.charges["used"] = int(x.charges.max)
		ok(y + ": Thunder and Lightning has no charges, so no last one", ItemHit.last(c2, str(it_of(c2, "Staff of Thunder").id)).is_empty())

# ---------- magic ammunition ----------

func _arrows() -> void:
	var m := func(n: String, more := {}) -> Array:
		var x := Ammo.magic_of({"name": n}.merged(more))
		return [x.get("kind"), x.get("plus"), x.get("slay")] if not x.is_empty() else []
	ok("by its name: +1 to +3, whichever way it's written", m.call("Arrows, +1") == ["arrows", 1, ""] and m.call("Arrows, +2 (10)") == ["arrows", 2, ""] and m.call("+3 Crossbow Bolts") == ["bolts", 3, ""] and m.call("Ammunition, +1") == ["", 1, ""] and m.call("Ammunition, +1 (Arrow)") == ["arrows", 1, ""] and m.call("Sling Bullets +1") == ["sling bullets", 1, ""],
		[m.call("Arrows, +1"), m.call("+3 Crossbow Bolts"), m.call("Ammunition, +1 (Arrow)"), m.call("Sling Bullets +1")])
	ok("…a slaying one, and its kind", m.call("Arrow of Slaying") == ["arrows", 0, "?"] and m.call("Arrow of Dragon Slaying") == ["arrows", 0, "dragon"] and m.call("Ammunition of Fey Slaying") == ["", 0, "fey"] and m.call("Ammunition of Monstrosity Slaying") == ["", 0, "monstrosity"] and m.call("Arrow of Slaying (monstrosities)") == ["arrows", 0, "monstrosity"] and m.call("Arrow of Slaying (Giants)") == ["arrows", 0, "giant"],
		[m.call("Arrow of Slaying"), m.call("Arrow of Slaying (monstrosities)")])
	ok("…not plain ones, a shield, or a weapon", m.call("Arrows (20)").is_empty() and m.call("Arrow-Catching Shield", {"magic": true}).is_empty() and m.call("Arrows, +1", {"weapon": {}}).is_empty() and m.call("Quiver of Arrows").is_empty())
	ok("which kind it slays, said", Ammo.a_foe("undead") == "an undead" and Ammo.a_foe("dragon") == "a dragon" and Ammo.a_foe("ooze") == "an ooze" and Ammo.a_foe("?") == "the kind it slays")
	var c := armed(["Longbow"])
	var plain: Dictionary = atk(c, "Longbow").duplicate(true)
	Play.add_item(c, {"name": "Arrows (20)", "quantity": 1, "type": "Ammunition"})
	Play.add_item(c, {"name": "Arrows, +1 (3)", "quantity": 1, "type": "Ammunition", "magic": true})
	var id := str(c.items[-1].id)
	var ms := Ammo.magics(c, "arrows")
	ok("three of them in Gear, and none picked: the bow as ever", ms.size() == 1 and int(ms[0].n) == 3 and ms[0].t == "+1" and Ammo.picked(c, "arrows").is_empty() and atk(c, "Longbow").toHit == plain.toHit and not atk(c, "Longbow").has("ammo"), ms)
	ok("…a crossbow doesn't shoot them", Ammo.magics(c, "bolts").is_empty())
	Ammo.pick(c, "arrows", id)
	var b: Dictionary = atk(c, "Longbow")
	ok("picked: +1 to hit and to damage, and it's a magic weapon's hit", int(b.toHit) == int(plain.toHit) + 1 and str(b.damage) == "1d8+4 Piercing" and str(plain.damage) == "1d8+3 Piercing" and b.stuff == "magic" and str(b.ammo.id) == id, [b, plain.damage])
	ok("…said on its line", Ammo.with_words(b.ammo, "arrows") == "with a +1 arrow")
	ok("one shot: two left, and still picked", Ammo.use_magic(c, id, "arrows") == 2 and int(Ammo.picked(c, "arrows").get("n", 0)) == 2, [c.items, c.state])
	Ammo.use_magic(c, str(Ammo.picked(c, "arrows").id), "arrows")
	ok("…the last one: plain ones again, all twenty there", Ammo.use_magic(c, str(Ammo.picked(c, "arrows").id), "arrows") == 0 and Ammo.picked(c, "arrows").is_empty() and atk(c, "Longbow").toHit == plain.toHit and Ammo.have(c, "arrows") == 20, c.items)

# ---------- the DM's device ----------

func _dm() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var th: Dictionary = Themes.get_theme("obsidian")
	var big := tok("og", "Hill Giant", "hill-giant", 11, 10, {"hp": 90, "hp_max": 90, "ac": 13})
	_dm_table(net, [big])
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var e := func() -> Dictionary: return Fight.entry(net.fight, "og")
	var base := {"who": "Eri", "dev": "dev1", "to_id": "og", "nofx": true, "wm": "magic"}
	var strike := func(dc: int, what := "Staff of Withering, 1 charge", dmg := 11, typ := "necrotic", p := "Wither", name := "Withering") -> Dictionary:
		_cards_gone()
		e.call().erase("mast")
		e.call().conds = []
		big.hp = 90
		_n += 1
		HitCard.player_attack(self, th, base.merged({"attack": what, "dmg": dmg, "type": typ, "log": "it%d" % _n, "after": {"on": "", "do": [{"p": p, "dc": dc, "y24": false, "name": name}]}}), net)
		return _hits()[0]
	var s: Dictionary = strike.call(30)
	ok("Withering: its 2d10 and its save on one card", int(big.hp) == 79 and s.after["do"][0].res == "Withered" and str(s.after["do"][0].line).begins_with("Withering: CON save, "), [big.hp, s.after])
	ok("…on the creature: disadvantage on STR and CON saves, not on the others", SaveEdge.at(net, big, "con", {})["dis"] == ["Eri's Staff of Withering"] and SaveEdge.at(net, big, "str", {}).mode == -1 and SaveEdge.at(net, big, "dex", {}).mode == 0, [e.call(), SaveEdge.at(net, big, "con", {})])
	ok("…a chip on it that says so", Fight.mast_word(e.call().mast[0]) == "Withered by Eri" and Fight.mast_why(e.call().mast[0]).begins_with("Disadvantage on its Strength"), [Fight.mast_word(e.call().mast[0]), Fight.mast_why(e.call().mast[0])])
	var G = load("res://core/grapple.gd")
	for y in ["2014", "2024"]:
		ok("…%s: against a grapple too" % y, "Eri's Staff of Withering" in G.monster_side(Monsters.of(big), {"rules": y}, [], [], ["Eri"]).dis or str(G.monster_side(Monsters.of(big), {"rules": y}, [], [], ["Eri"]).ab) in ["DEX save", "Acrobatics"], G.monster_side(Monsters.of(big), {"rules": y}, [], [], ["Eri"]))
	for i in 6:
		Fight.next(net.fight)
	ok("…turns go by: an hour is longer than the fight", Fight.mast_by(e.call(), "Wither").size() == 1)
	s = strike.call(1)
	ok("…a save made: only the damage", int(big.hp) == 79 and s.after["do"][0].res == "Not withered" and not e.call().has("mast"), s.after)
	s = strike.call(30, "Staff of Thunder and Lightning: Thunder", 0, "", "Stun", "Thunder")
	ok("Thunder: Stunned till the attacker's next turn ends, under its own name", conds(net, "og") == ["Stunned"] and e.call().mast[0].till == "end" and str(s.after["do"][0].line).begins_with("Thunder: CON save, "), [e.call(), s.after])
	# A slaying arrow, at one of its kind and at another.
	var slay := func(kind: String, dc := 30) -> Dictionary:
		_cards_gone()
		big.hp = 90
		HitCard.player_attack(self, th, base.merged({"attack": "Arrow of %s Slaying" % kind.capitalize(), "dmg": 30, "type": "force", "save": true, "save_ab": "con", "dc": dc, "half": true, "magic": true, "slays": kind}), net)
		return _hits()[0]
	s = slay.call("giant")
	ok("Giant Slaying on a giant: all of it on a fail", int(big.hp) == 60, [big.hp, s])
	s = slay.call("giant", 1)
	ok("…half on a save", int(big.hp) == 75, big.hp)
	s = slay.call("dragon")
	ok("Dragon Slaying on a giant: nothing, and it says why", int(big.hp) == 90 and str(s.how) == "it isn't a dragon", [big.hp, s.how])
	s = slay.call("dragon", 1)
	ok("…nor half of it on a save", int(big.hp) == 90, big.hp)
	mv.queue_free()
	_cards_gone()
	await _frames()

# ---------- the player's side ----------

func _line(net, sh, r: Dictionary, name: String, more := {}) -> void:
	net._log_merge({"id": str(r.get("log", "l%d" % _n)), "k": "hit", "from": "%s (Eri)" % name, "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6}.merged(more, true))
	net.combat_changed.emit()
	await _frames(12)

func _shot(net, sh, a: Dictionary, before := Callable()) -> Dictionary:
	var tu: Dictionary = net.my_turn()
	var n0 := int(tu.get("attacks", 0))
	for i in 40:  # (a natural 1 sends nothing)
		sent(net)
		tu["attacks"] = n0
		if before.is_valid():
			before.call()
		await sh.rail_attack(a)
		await _frames(2)
		var got := attacks_in(sent(net))
		if got.size():
			return got[0]
	return {}

func _charges_asked() -> void:
	var net = Net.get_net(self)
	var me := armed(["Staff of Striking", "Staff of Thunder and Lightning"], "2024")
	me.identity["name"] = "Eri"
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var it := it_of(me, "Staff of Striking")
	var top := int(it.charges.max)
	it.charges["used"] = top - 3
	var r: Dictionary = await _shot(net, sh, atk(me, "Staff of Striking"))
	ok("the staff's attack goes with its line's id, nothing asked yet", str(r.get("log", "")) != "" and _name("AfterHit") == null, r)
	await _line(net, sh, r, "Staff of Striking", {"miss": true})
	ok("a miss: nothing asked, nothing spent", _name("AfterHit") == null and int(it.charges.used) == top - 3)
	await _line(net, sh, r, "Staff of Striking")
	ok("a hit: None, 1, 2 and 3, and what's left", _name("DoNone") != null and _name("Item_force1") != null and _name("Item_force3") != null and _label("CHARGES ON THIS HIT · 3 LEFT") != null and _name("Send") == null, _labels(root).map(func(l): return l.text).slice(-14))
	tap(_name("Item_force2"))
	await _frames()
	var two := 4 if r.get("crit", false) or r.get("critical", false) else 2
	ok("2: what it adds and what's left, and what the button rolls", str((_name("Said") as Label).text).begins_with("Adds %dd6 force" % two) and str((_name("Said") as Label).text).ends_with("1 charge left.") and _label("Roll %dd6 and send" % two) != null, (_name("Said") as Label).text)
	tap(_name("Send"))
	await _frames(12)
	var got := attacks_in(sent(net))
	ok("sent as damage of its own, two charges gone", got.size() == 1 and got[0].attack == "Staff of Striking, 2 charges" and got[0].type == "force" and int(got[0].dmg) >= 2 and got[0].wm == "magic" and not got[0].has("after") and int(it.charges.used) == top - 1, [got, it.charges])
	ok("…no last-charge question with one left", _name("LastCharge") == null)
	await _line(net, sh, r, "Staff of Striking", {"miss": true})
	ok("the DM calls that hit a miss: both back, and it says whose the damage is to undo", int(it.charges.used) == top - 3 and _label_with("2 charges back. The %d it did" % int(got[0].dmg)) != null, [it.charges, _labels(root).map(func(l): return l.text).slice(-6)])
	await _line(net, sh, r, "Staff of Striking")
	ok("…a hit again: spent again", int(it.charges.used) == top - 1)
	sh._after_spent.clear()
	# Its last charge.
	r = await _shot(net, sh, atk(me, "Staff of Striking"))
	await _line(net, sh, r, "Staff of Striking")
	ok("one left: only 1", _name("Item_force1") != null and _name("Item_force2") == null)
	tap(_name("Item_force1"))
	await _frames()
	tap(_name("Send"))
	await _frames(20)
	ok("that was the last one: the d20 is asked, with what a 1 does", int(it.charges.used) == top and _name("LastCharge") != null and _label_with("On a 1, ") != null, [it.charges, ItemHit.last(me, str(it.id)), _labels(root).map(func(l): return l.text).slice(-8)])
	tap(_name("Last_app"))
	await _frames(30)
	ok("…rolled: said, and not asked again", _name("LastCharge") == null and sh._last_due.is_empty() and _label_with("d20: ") != null, _labels(root).map(func(l): return l.text).slice(-8))
	sh._last_done({"id": str(it.id), "item": "Staff of Striking", "one": "it's a plain staff", "how": "plain", "back": ""}, 1)
	await _frames()
	ok("a 1: a Quarterstaff on the Attacks card from now on", str(it.name) == "Quarterstaff" and _label("Staff of Striking") == null, it.name)
	# Thunder and Lightning.
	var tu: Dictionary = net.my_turn()
	r = await _shot(net, sh, atk(me, "Staff of Thunder and Lightning"))
	await _line(net, sh, r, "Staff of Thunder and Lightning")
	ok("Thunder, Lightning, or both as the bonus action", _name("Item_lightning") != null and _name("Item_thunder") != null and _name("Item_storm") != null, _labels(root).map(func(l): return l.text).slice(-14))
	tap(_name("Item_lightning"))
	await _frames()
	tap(_name("Item_thunder"))
	await _frames()
	ok("…the two of them together", _label_with("Stunned until your next turn ends") != null and _label_with("d6 lightning") != null, (_name("Said") as Label).text)
	tap(_name("Item_storm"))
	await _frames()
	ok("…or the one that's both, not all three", str((_name("Said") as Label).text).count("lightning") == 1, (_name("Said") as Label).text)
	tap(_name("Send"))
	await _frames(12)
	got = attacks_in(sent(net))
	ok("sent: its damage and its save, the bonus action taken", got.size() == 1 and got[0].type == "lightning" and got[0].after["do"].size() == 1 and got[0].after["do"][0] == {"p": "Stun", "dc": 17.0, "y24": false, "name": "Thunder"} and got[0].after.on == "" and str(got[0].log) != "" and tu.get("bonus", false) == true, [got, tu])
	await _line(net, sh, r, "Staff of Thunder and Lightning", {"miss": true})
	ok("a miss after all: its use and the bonus action are back", tu.get("bonus", false) == false and ks(ItemHit.groups(me, atk(me, "Staff of Thunder and Lightning"), {"bonus": true})).has("storm"), [tu, me.state])
	sh._after_spent.clear()
	# No table: at once, with the damage.
	net.role = ""
	net.fight = {}
	sh.rail_attack.call_deferred(atk(me, "Staff of Thunder and Lightning"))
	for i in 40:
		await _frames(3)
		if _name("AfterHit") != null:
			break
		sh.rail_attack.call_deferred(atk(me, "Staff of Thunder and Lightning"))
	tap(_name("Item_lightning"))
	await _frames()
	tap(_name("Send"))
	await _frames(12)
	ok("no table: asked right after the roll, its damage on the same message", _label_with("Staff of Thunder and Lightning: Lightning: ") != null, _labels(root).map(func(l): return l.text).slice(-12))
	sh.queue_free()
	await _frames()

# The last charge's d20 did something, then the DM calls that hit a miss: no charge was spent, so no d20 either.
func _last_undone() -> void:
	var net = Net.get_net(self)
	var me := armed(["Staff of Striking"], "2014")
	me.identity["name"] = "Eri"
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var it := it_of(me, "Staff of Striking")
	var top := int(it.charges.max)
	for d in [1, 20]:
		it.charges["used"] = top - 1
		var r: Dictionary = await _shot(net, sh, atk(me, "Staff of Striking"))
		await _line(net, sh, r, "Staff of Striking")
		tap(_name("Item_force1"))
		await _frames()
		tap(_name("Send"))
		await _frames(20)
		var l := {"id": str(it.id), "item": "Staff of Striking", "one": "it's a plain staff", "how": "plain", "back": "1d8+2"}
		sh._last_done(l, d)
		sh._last_due.clear()
		var after := it.duplicate(true)
		ok("its last charge's d20: %d" % d, str(it.name) == "Quarterstaff" if d == 1 else int(it.charges.used) < top, it)
		await _line(net, sh, r, "Staff of Striking", {"miss": true})
		ok("…the DM calls the hit a miss: the staff as it was, that charge back", str(it.name) == "Staff of Striking" and it.charges is Dictionary and int(it.charges.used) == top - 1, it)
		await _line(net, sh, r, "Staff of Striking")
		ok("…a hit after all: what the d20 did stands", it == after, [it, after])
		await _line(net, sh, r, "Staff of Striking", {"miss": true})
		sh._after_spent.clear()
	for c in root.get_children():  # (the d20's own card, up since the charge went)
		if c is Control and c.find_child("LastCharge", true, false) != null:
			c.queue_free()
	sh.queue_free()
	await _frames()

# A spell that costs no charge, from a staff with none left: nothing was its last.
func _free_cast() -> void:
	var net = Net.get_net(self)
	var me := armed(["Staff of the Woodlands"], "2014")
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var it := it_of(me, "Staff of the Woodlands")
	it.charges["used"] = int(it.charges.max)
	ok("an empty Staff of the Woodlands has a d20 for its last charge", not ItemHit.last(me, str(it.id)).is_empty(), it)
	var free: Array = load("res://core/item_spells.gd").options(me).filter(func(o): return str(o.spell) == "Pass without Trace")
	ok("…and Pass without Trace for nothing", free.size() == 1 and int(free[0].cost) == 0, free)
	sh.cast_from_item(free[0], 0)
	for i in 60:  # "Who is it for?": you
		await process_frame
		var who := root.get_children().filter(func(c): return c.get_script() == load("res://ui/heal_pick.gd") and not c.is_queued_for_deletion())
		if who.size():
			await _frames(3)
			tap(_up(_label("You")))
			await _frames(3)
			tap(who[0]._btn)
			break
	await _frames(40)
	ok("…cast: no d20 asked, and the staff is whole", Play.concentration(me) == "Pass without Trace" and sh._last_due.is_empty() and _name("LastCharge") == null and str(it.name) == "Staff of the Woodlands", [Play.concentration(me), sh._last_due])
	sh.queue_free()
	await _frames()

func _bow() -> void:
	var net = Net.get_net(self)
	var me := armed(["Longbow"], "2024")
	me.identity["name"] = "Eri"
	Play.add_item(me, {"name": "Arrows", "quantity": 18, "type": "Ammunition"})
	Play.add_item(me, {"name": "Arrows, +1", "quantity": 1, "type": "Ammunition", "magic": true})
	Play.add_item(me, {"name": "Arrow of Dragon Slaying", "quantity": 2, "type": "Ammunition", "magic": true})
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	ok("a row under the bow: which arrow, and how many", _name("AmmoRow") != null and _label("Plain (18)") != null and _label("+1 (1)") != null and _label("Dragon Slaying (2)") != null, _labels(root).map(func(l): return l.text))
	var old: Dictionary = atk(me, "Longbow")
	tap(_name("Ammo_+1"))
	await _frames()
	ok("picked: on the bow's line and in its bonus", _label_with("with a +1 arrow") != null and int(sh.s.attacks.filter(func(x): return x.name == "Longbow")[0].toHit) == int(old.toHit) + 1)
	var one := it_of(me, "Arrows, +1")
	var r: Dictionary = await _shot(net, sh, old, func():  # (a natural 1 takes the arrow too, and sends nothing)
		one.quantity = 1
		Ammo.pick(me, "arrows", str(one.id)))
	ok("a button from before the pick shoots it all the same; it was the last one, and plain ones are next", it_of(me, "Arrows, +1").get("quantity", 1) == 0 and _name("Ammo_+1") == null and _label_with("with a +1 arrow") == null and str(r.get("wm", "")) == "magic" and str(r.rolls).contains("+ %d = %d" % [int(old.toHit) + 1, int(r.roll)]), [r, one])
	tap(_name("Ammo_DragonSlaying"))
	await _frames()
	var slayers := func(n: int):  # before each try: a few natural 1s took them all, and a plain arrow was next (seen 2026-12-26)
		it_of(me, "Arrow of Dragon")["quantity"] = n
	r = await _shot(net, sh, atk(me, "Longbow"), slayers.bind(2))
	_n += 1
	ok("Dragon Slaying: nothing asked before it hits", sh._slay_wait.size() == 1 and int(it_of(me, "Arrow of Dragon").quantity) < 2, sh._slay_wait)
	await _line(net, sh, {}, "Longbow", {"taken": 0})
	ok("it hits and does no damage: nothing", sh._slay_wait.is_empty() and sh._asks.is_empty())
	r = await _shot(net, sh, atk(me, "Longbow"), slayers.bind(3))
	_n += 1
	await _line(net, sh, {}, "Longbow")
	ok("a goblin, by its stat block: nothing, and no question", sh._slay_wait.is_empty() and sh._asks.is_empty() and attacks_in(sent(net)).is_empty(), [sh._asks, _labels(root).map(func(l): return l.text).slice(-6)])
	for x in net.table_tokens():
		if x.id == "g1":
			x.merge({"art": "", "name": "Something"}, true)
	r = await _shot(net, sh, atk(me, "Longbow"), slayers.bind(3))
	_n += 1
	await _line(net, sh, {}, "Longbow")
	ok("one this device knows nothing of: is it a dragon?", _label_with("is Something a dragon?") != null, _labels(root).map(func(l): return l.text).slice(-8))
	var yes: Node = _label("Yes, roll 6d10")
	while yes is Control and (yes as Control).mouse_default_cursor_shape != Control.CURSOR_POINTING_HAND:
		yes = yes.get_parent()
	tap(yes)
	await _frames(12)
	var got := attacks_in(sent(net))
	ok("yes: 6d10 force, a CON save against DC 17 for half", got.size() == 1 and got[0].type == "force" and int(got[0].dmg) >= 6 and got[0].save_ab == "con" and int(got[0].dc) == 17 and got[0].half == true and got[0].slays == "dragon", [got, sh._asks, _labels(root).map(func(l): return l.text).slice(-8)])
	sh.queue_free()
	await _frames()
