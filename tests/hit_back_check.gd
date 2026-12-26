# What a monster does as it's hit, or drops (core/hit_back.gd, ui/hit_back.gd, core/turn_due.gd bursts; the user's pick,
# 2026-12-25: "Parry on the DM's hit card, only when it would make it miss"): Parry and Riposte, a boar's Relentless, a
# Heated Body, a Death Burst, both years. The words read; the DM's card and lines; the player's own card and note.
# With tests/turn_start_check.gd's table and helpers. Through tests/all.sh (hit_back): its own settings. -- OUT_DIR
extends "res://tests/turn_start_check.gd"

const HitBack := preload("res://core/hit_back.gd")
const HitBackUi := preload("res://ui/hit_back.gd")
const COUNT := 120

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_read()
	await _parry()
	await _tough()
	await _heat()
	await _burst()
	await _burst_more()
	await _my_card()
	await _melee()
	await _taken_back()
	await _whose_eyes()
	await _turned()
	await _riding()
	await _her_phone()
	if ran != COUNT:
		print("FAIL %d checks ran, not %d: one crashed on the way (or COUNT is old)" % [ran, COUNT])
		failed += 1
	print("hit_back: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- the words ----------

static func _all(y: String, f: Callable) -> Dictionary:
	var out_ := {}
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/srd_monsters%s.json" % ("" if y == "2014" else "_2024")))
	for m in (d.monsters.values() if d.monsters is Dictionary else d.monsters):
		var got = f.call(m)
		if (got is Dictionary and got.size()) or (got is int and got > 0):
			out_[str(m.name)] = got
	return out_

func _read() -> void:
	var p4 := _all("2014", HitBack.parry)
	var p24 := _all("2024", HitBack.parry)
	ok("Parry: six creatures in 2014, seven in 2024 with the veteran, and the pirate's Riposte", p4.size() == 6 and p24.size() == 8 and p24.has("Warrior Veteran"), [p4.keys(), p24.keys()])
	ok("…2 for a bandit captain, 5 for a marilith, both years", [p4, p24].all(func(p): return int(p["Bandit Captain"].n) == 2 and int(p["Marilith"].n) == 5))
	ok("…a Riposte adds 3, then one Rapier attack", p24.get("Pirate Captain") == {"name": "Riposte", "n": 3, "then": "one Rapier attack"}, p24.get("Pirate Captain"))
	var h4 := _all("2014", HitBack.heat)
	var h24 := _all("2024", HitBack.heat)
	ok("hot to hit, 2014: azer, balor, pudding, fire elemental, remorhaz, salamander", h4.size() == 6 and str(h4["Azer"].dice) == "1d10" and str(h4["Black Pudding"].type) == "acid" and int(h4["Azer"].feet) == 5, h4)
	ok("…2024: only the black pudding, from any distance", h24.keys() == ["Black Pudding"] and int(h24["Black Pudding"].feet) == 0 and str(h24["Black Pudding"].dice) == "1d8", h24)
	var b4 := _all("2014", HitBack.burst)
	var b24 := _all("2024", HitBack.burst)
	ok("they burst: four mephits, the magmin and the balor, both years", b4.size() == 6 and b24.size() == 6 and b4.keys().all(func(k): return b24.has(k)), [b4.keys(), b24.keys()])
	ok("…a magma mephit: DEX, DC 11, 2d6 fire within 5 ft, half on a success, both years", [b4, b24].all(func(b): return b["Magma Mephit"].ab == "dex" and int(b["Magma Mephit"].dc) == 11 and HitBack.dice_words(b["Magma Mephit"]) == "2d6 fire" and int(b["Magma Mephit"].feet) == 5 and b["Magma Mephit"].half))
	ok("…a magmin within 10 ft; a balor within 30, in 2024 fire and force", int(b4["Magmin"].feet) == 10 and int(b24["Balor"].feet) == 30 and HitBack.dice_words(b24["Balor"]) == "9d6 fire and 9d6 force" and HitBack.dice_words(b4["Balor"]) == "20d6 fire", b24["Balor"])
	ok("…2014's dust mephit only blinds; its steam one takes nothing off on a success", str(b4["Dust Mephit"].dice) == "" and MS.read({"name": "x", "desc": b4["Dust Mephit"].desc}).conds == ["Blinded"] and not b4["Steam Mephit"].half and b24["Steam Mephit"].half, b4["Dust Mephit"])
	var r4 := _all("2014", HitBack.tough)
	ok("Relentless: 2014's boars (7, 10) and wereboars (14), nobody in 2024", int(r4["Boar"]) == 7 and int(r4["Giant Boar"]) == 10 and r4.values().count(14) == 3 and _all("2024", HitBack.tough).is_empty(), r4)

# ---------- Parry ----------

func _card(n: String) -> Node:
	return root.get_node("HitCards/Box").get_child(-1).find_child(n, true, false)

func _words_up() -> String:
	return " / ".join(root.get_node("HitCards/Box").get_child(-1).find_children("*", "Label", true, false).map(func(l): return l.text))

func _clear_cards() -> void:
	for c in HitCard._layer(self).get_children():
		c.free()

func _swing_at(id: String, more := {}) -> Dictionary:
	_clear_cards()
	return _hit(net, {"attack": "Longsword", "dmg": 9, "type": "slashing", "to_id": id, "roll": 16, "melee": true}.merged(more, true))

func _parry() -> void:
	HitCard._layer(self)
	for y in ["2014", "2024"]:
		await _foes([["bc", "Bandit Captain", "bandit-captain", {"ed": y}], ["g1", "Goblin", "goblin"]])
		var s := _swing_at("bc")
		ok("%s: a 16 on a bandit captain's AC 15: \"Parry: AC 17, it misses\", and it's hit till then" % y, _card("ParryCall") != null and _words_up().contains("Parry: AC 17, it misses") and _words_up().contains("ITS REACTION") and int(_tok("bc").hp) == 51, [_words_up(), _tok("bc").hp])
		tap(_up(_card("ParryCall")))
		await _frames(2)
		var e: Dictionary = net.log_entry(str(s.log_id))
		ok("…tapped: no damage, its reaction spent, a miss in the history with the AC", int(_tok("bc").hp) == 60 and Fight.entry(net.fight, "bc").get("reacted", false) == true and e.miss and str(e.how).contains("16 vs AC 17 (Parry)"), [_tok("bc").hp, Fight.entry(net.fight, "bc"), e])
		ok("…the card says why, and has no second Parry", _words_up().contains("Parry: AC 17 for this hit, so it misses. Its reaction is used.") and _card("ParryCall") == null, _words_up())
		ok("…her phone is told", str(e.get("parry", "")) == "Bandit Captain turns your Longsword aside. No damage.", e.get("parry"))
		_pick(net, s, true)
		ok("…\"It hits\" after all: 9 off, its reaction back, nothing said of a Parry", int(_tok("bc").hp) == 51 and Fight.entry(net.fight, "bc").get("reacted", false) != true and str(net.log_entry(str(s.log_id)).parry) == "" and str(net.log_entry(str(s.log_id)).how).contains("vs AC 15"), [_tok("bc").hp, net.log_entry(str(s.log_id))])
		ok("…and Parry is there again", HitBackUi.word(net, s) == "Parry: AC 17, it misses", HitBackUi.word(net, s))
		if y == "2014":
			ok("a 17 hits AC 17 too: not offered", HitBackUi.offer(net, _swing_at("bc", {"roll": 17})).is_empty())
			ok("a natural 20: not offered", HitBackUi.offer(net, _swing_at("bc", {"crit": true})).is_empty())
			ok("an arrow, or an app that doesn't say melee: not offered", HitBackUi.offer(net, _swing_at("bc", {"melee": false})).is_empty())
			ok("a miss: not offered", HitBackUi.offer(net, _swing_at("bc", {"roll": 12})).is_empty())
			ok("a goblin has no Parry", HitBackUi.offer(net, _swing_at("g1")).is_empty())
			var c := _swing_at("bc", {"roll": 18})
			HitCard._dm_cover(self, Themes.get_theme("obsidian"), net, c, root.get_node("HitCards/Box").get_child(-1), 2)
			ok("…with half cover an 18 hits AC 17, and Parry would make it 19", str(HitBackUi.word(net, c)) == "Parry: AC 19, it misses", HitBackUi.word(net, c))
			HitBackUi.parry(self, Themes.get_theme("obsidian"), net, c, root.get_node("HitCards/Box").get_child(-1))
			ok("…parried, both in the words", str(c.how).contains("18 vs AC 19 (") and str(c.how).contains("Parry)"), c.how)
			HitCard._dm_cover(self, Themes.get_theme("obsidian"), net, c, root.get_node("HitCards/Box").get_child(-1), 0)
			ok("…the cover off again: 18 beats 17, so it hits and wasn't parried", c.options[c.pick].on and not c.has("parry") and Fight.entry(net.fight, "bc").get("reacted", false) != true, c)
			var s2 := _swing_at("bc")
			_hit(net, {"attack": "Longsword", "dmg": 4, "type": "slashing", "to_id": "bc", "roll": 15, "melee": true})
			await _frames(2)
			ok("two swings on one card: a short button on each row", root.get_node("HitCards/Box").get_child(-1).find_children("ParryCall*", "", true, false).size() == 2 and _words_up().contains("Parry: AC 17 /"), _words_up())
			tap(_up(_card("ParryCall")))
			await _frames(2)
			ok("…one parried: the other can't be", s2.has("parry") and root.get_node("HitCards/Box").get_child(-1).find_children("ParryCall*", "", true, false).is_empty(), _words_up())
			net.fight_op({"op": "reacted", "id": "bc", "on": false})
			_tok("bc")["hp"] = 60
			var s3 := _swing_at("bc")
			_hit(net, {"attack": "Sneak Attack", "dmg": 11, "type": "slashing", "to_id": "bc"})
			await _frames(2)
			var sneaky := int(_tok("bc").hp)
			tap(_up(_card("ParryCall")))
			await _frames(2)
			var kept := int(_tok("bc").hp)
			HitCard._dm_apply(self, Themes.get_theme("obsidian"), net, s3, root.get_node("HitCards/Box").get_child(-1), 0)
			ok("a rogue's: the Parry takes Sneak Attack's dice off too, and \"It hits\" puts both back", sneaky == 40 and kept == 60 and int(_tok("bc").hp) == 40, [sneaky, kept, _tok("bc").hp])
			net.fight_op({"op": "cond", "id": "bc", "n": "Stunned", "on": true, "left": -1})
			ok("stunned: no reaction, no Parry", HitBackUi.offer(net, _swing_at("bc")).is_empty())
		await _dm_done()
	await _foes([["pc", "Pirate Captain", "pirate-captain", {"ac": 17}]])
	var r := _swing_at("pc", {"roll": 19})
	HitBackUi.parry(self, Themes.get_theme("obsidian"), net, r, root.get_node("HitCards/Box").get_child(-1))
	ok("2024's pirate captain: Riposte, AC 20, and then its own attack is said", HitBackUi.parry_line(r) == "Riposte: AC 20 for this hit, so it misses. Its reaction is used. Now one Rapier attack at Eri, if it's in reach.", HitBackUi.parry_line(r))
	await _dm_done()

# ---------- Relentless ----------

func _tough() -> void:
	await _foes([["bo", "Boar", "boar", {"ed": "2014", "hp": 5, "hp_max": 11, "ac": 11}], ["g1", "Goblin", "goblin"]])
	var s := _swing_at("bo", {"dmg": 6})
	ok("a boar at 5 takes 6: it stays up at 1, and the card says why", int(_tok("bo").hp) == 1 and _words_up().contains("Relentless: a hit of 7 or less leaves it at 1 HP. Once, until it rests.") and _words_up().contains("It goes down"), [_tok("bo"), _words_up()])
	ok("…used now, and everyone reads it stays up", HitBack.tough_used(_tok("bo")) and str(net.log_entry(str(s.log_id)).fort) == "Relentless: it stays up", [_tok("bo"), net.log_entry(str(s.log_id))])
	tap(_up(_card("FortCall")))
	await _frames(2)
	ok("…\"It goes down\": at 0, not used", int(_tok("bo").hp) == 0 and not HitBack.tough_used(_tok("bo")), _tok("bo"))
	tap(_up(_card("FortCall")))
	await _frames(2)
	ok("…and \"It stays up at 1\" again", int(_tok("bo").hp) == 1 and HitBack.tough_used(_tok("bo")), _tok("bo"))
	_pick(net, s, false)
	ok("…a miss after all: 5 again, not used", int(_tok("bo").hp) == 5 and not HitBack.tough_used(_tok("bo")), _tok("bo"))
	_pick(net, s, true)
	_swing_at("bo", {"dmg": 3})
	ok("…the next hit drops it: only once", int(_tok("bo").hp) == 0, _tok("bo"))
	net.hurt_token("bo", -5, "a spell")
	ok("…a short rest brings it back", Monsters.rested(_tok("bo"), false) and not HitBack.tough_used(_tok("bo")), _tok("bo"))
	_swing_at("bo", {"dmg": 8})
	ok("8 at once: too much for it", int(_tok("bo").hp) == 0, _tok("bo"))
	net.hurt_token("bo", -5, "a spell")
	net.hurt_token("bo", 6, "Goblin", "slashing")
	ok("another monster's hit: at 1 too", int(_tok("bo").hp) == 1 and HitBack.tough_used(_tok("bo")), _tok("bo"))
	_swing_at("g1", {"dmg": 70})
	ok("a goblin just drops", int(_tok("g1").hp) == 0)
	await _dm_done()

# ---------- hot to hit ----------

func _hot() -> Array:
	return _rows("harm").filter(func(r): return r.at == "now")

func _heat() -> void:
	await _foes([["az", "Azer", "azer", {"ed": "2014", "c": 11, "r": 10}], ["far", "Azer 2", "azer", {"ed": "2014", "c": 12, "r": 10}], ["new", "Azer 3", "azer-sentinel", {"ed": "2024", "c": 9, "r": 10}], ["bp", "Pudding", "black-pudding", {"ed": "2024", "c": 12, "r": 9}]])
	var s := _swing_at("az")
	var r := _hot()
	ok("2014's azer hit up close: 1d10 fire waits for Eri, a line for the DM", r.size() == 1 and _said(r[0]).begins_with("Eri hit Azer up close: 1d10 fire damage (Heated Body).") and _said(r[0]).contains("Not this time"), r.map(_said))
	ok("…the hit's card says so", _words_up().contains("Heated Body: 1d10 fire to Eri"), _words_up())
	_pick(net, s, false)
	ok("…the DM says it missed: nothing to roll", _hot().is_empty())
	_pick(net, s, true)
	_swing_at("az")
	ok("…two hits: two of them", _hot().size() == 2, _hot())
	await _tap(_hot()[1], "DueSkip")
	ok("…\"Not this time\" takes one off", _hot().size() == 1 and str(_hot()[0].h.uid) == str(s.log_id), _hot())
	await _tap(_hot()[0], "DueRoll")
	var hits: Array = net.combat_log.filter(func(e): return str(e.get("attack", "")) == "Heated Body")
	ok("…rolled by the DM: 1 to 10 fire goes to her, and the line's gone", _hot().is_empty() and hits.size() == 1 and int(hits[0].dmg) >= 1 and int(hits[0].dmg) <= 10 and str(hits[0].type) == "fire" and str(hits[0].from) == "Azer", [_hot(), hits])
	_pick(net, s, false)
	ok("…a miss after all: that burn is undone too", net.combat_log.any(func(e): return str(e.get("attack", "")) == "Heated Body" and e.get("undone", false) == true) or not net.fight.did.has("hot|eri|" + str(s.log_id)), net.combat_log)
	_swing_at("az", {"melee": false})
	ok("an arrow: nothing", _hot().is_empty())
	_swing_at("far")
	ok("a reach weapon from 10 ft: nothing", _hot().is_empty())
	_swing_at("new")
	ok("2024's azer: its heat is at its turn's end instead", _hot().is_empty())
	_swing_at("bp")
	ok("2024's black pudding: 1d8 acid, from 10 ft too", _hot().size() == 1 and _said(_hot()[0]).contains("1d8 acid damage (Corrosive Form)"), _hot().map(_said))
	await _dm_done()

# ---------- Death Burst ----------

func _burst() -> void:
	await _foes([["mm", "Magma Mephit", "magma-mephit", {"ed": "2014", "hp": 5, "ac": 11, "c": 11, "r": 10}], ["g1", "Goblin", "goblin", {"ed": "2014", "c": 12, "r": 10}], ["im", "Azer", "azer", {"ed": "2014", "c": 11, "r": 11}], ["far", "Grik", "goblin", {"c": 20, "r": 20}]])
	ok("a mephit that's up: nothing", _rows("burst").is_empty())
	var s := _swing_at("mm")
	var r: Array = _rows("burst")
	ok("it drops: a line at once, on anyone's turn", r.size() == 1 and _said(r[0]).begins_with("Magma Mephit bursts: DEX save, DC 11, for everyone within 5 ft: 2d6 fire, half on a success."), r.map(_said))
	ok("…who's near ticked: Eri and the goblin, not who fire can't hurt nor the far one", r.size() == 1 and r[0].list.filter(func(x): return x.on).map(func(x): return x.id) == ["eri", "g1"], r[0].list if r.size() else [])
	ok("…\"Ask Eri, roll for Goblin\" and \"No burst\"", _said(r[0]).contains("Ask Eri, roll for Goblin") and _said(r[0]).contains("No burst"), _said(r[0]))
	ok("…her hit's card says where to look", _words_up().contains("It bursts: the turn order asks who saves."), _words_up())
	_pick(net, s, false)
	ok("…the DM says it missed: no burst", _rows("burst").is_empty())
	_pick(net, s, true)
	_tok("far").merge({"c": 12, "r": 11}, true)
	r = _rows("burst")
	ok("…who walks up after isn't caught", r.size() == 1 and not r[0].list.any(func(x): return x.id == "far"), r)
	net.fight_op({"op": "next"})
	ok("…still asked on the next turn", _rows("burst").size() == 1 and not _rows("burst")[0].has("did"))
	await _tap(_rows("burst")[0], "DueRoll")
	var asked: Array = net.combat_log.filter(func(e): return str(e.get("attack", "")) == "Death Burst")
	var took := 60 - int(_tok("g1").hp)
	ok("…asked: Eri has the save on her phone, half on a success", asked.size() == 1 and int(asked[0].dc) == 11 and str(asked[0].save_ab) == "dex" and int(asked[0].dmg) >= 2 and int(asked[0].dmg) <= 12, asked)
	ok("…the goblin's was rolled here: all of it or half", asked.size() == 1 and took in [int(asked[0].dmg), int(asked[0].dmg) / 2], [took, asked])
	ok("…the line says what came of it", _said(_rows("burst")[0]).contains("Eri asked, ") and _said(_rows("burst")[0]).contains("; Goblin ") and _said(_rows("burst")[0]).contains("Undo"), _rows("burst").map(_said))
	await _tap(_rows("burst")[0], "DueUndo")
	ok("…Undo: the goblin's hit points back, her save called off, and it's asked again", int(_tok("g1").hp) == 60 and _rows("burst").size() == 1 and not _rows("burst")[0].has("did"), [_tok("g1").hp, _rows("burst")])
	await _tap(_rows("burst")[0], "DueSkip")
	net.fight_op({"op": "next"})
	ok("…No burst: gone with the next turn", _rows("burst").is_empty(), _rows("burst"))
	net.hurt_token("mm", -5, "a spell")
	net._harm_tidy()
	net.hurt_token("mm", 5, "Goblin", "slashing")
	ok("up again and down again: it bursts again", _rows("burst").size() == 1, [_rows("burst"), net.fight.get("did")])
	net.role = "guest"  # the DM at a player's table: their own mark holds till the host has it, though this line had one before
	net.due_did("burst|mm", {"t": "no burst"})
	ok("…a guest DM's tap counts at once", str(net.dids().get("burst|mm", {}).get("t", "")) == "no burst" and not net.dids()["burst|mm"].has("up"), net.dids())
	net.fight.did["burst|mm"] = {"t": "no burst", "on": "later"}
	ok("…and the host's own word after it", str(net.dids()["burst|mm"].get("on", "")) == "later" and net._did_here.is_empty(), [net.dids(), net._did_here])
	net.role = "host"
	# Another map on the DM's screen: a creature with no token there is no less dead.
	Fight.entry(net.fight, "mm")["slain"] = true
	var toks: Array = net.host_rec().tokens
	net.host_rec()["tokens"] = toks.filter(func(x): return x.id != "mm")
	net._harm_tidy()
	ok("no token on the map shown: still dead, its burst still done", Fight.entry(net.fight, "mm").get("slain") == true and not net.fight.did["burst|mm"].has("up"), [Fight.entry(net.fight, "mm"), net.fight.did])
	net.host_rec()["tokens"] = toks
	await _dm_done()

func _burst_more() -> void:
	# The last one down: the burst comes before "Every monster is down".
	await _foes([["ma", "Magmin", "magmin", {"hp": 5, "ac": 11, "c": 12, "r": 10}]])
	net.hurt_token("ma", 5, "Eri", "slashing")
	ok("the last monster: it bursts first, then the fight can end", _rows("burst").size() == 1 and ui._all_down_key(net.fight) == "", ui._all_down_key(net.fight))
	await _tap(_rows("burst")[0], "DueSkip")
	ok("…answered: \"Every monster is down\"", ui._all_down_key(net.fight) != "")
	await _dm_done()
	# 2014's dust mephit: only a condition, for a minute.
	await _foes([["dm", "Dust Mephit", "dust-mephit", {"ed": "2014", "hp": 5, "c": 20, "r": 20}], ["g1", "Goblin", "goblin", {"ed": "2014", "c": 21, "r": 20}], ["g2", "Grik", "goblin", {"ed": "2014", "c": 30, "r": 30}]])
	var blind := false
	var said := ""
	for i in 40:
		net.hurt_token("dm", 5, "Eri", "slashing")
		await _tap(_rows("burst")[0], "DueRoll")
		blind = Fight.entry(net.fight, "g1").conds.any(func(c): return str(c.n) == "Blinded")
		said = _said(_rows("burst")[0])
		if blind:
			break
		net.hurt_token("dm", -5, "a spell")
		net._harm_tidy()
	ok("2014's dust mephit: a failed CON save blinds the goblin for a minute, no damage", blind and int(_tok("g1").hp) == 60 and said.contains("Goblin fails, blinded") and int(Fight.entry(net.fight, "g1").conds[0].left) == 10, [said, Fight.entry(net.fight, "g1")])
	await _tap(_rows("burst")[0], "DueUndo")
	ok("…Undo: it sees again", Fight.entry(net.fight, "g1").conds.is_empty(), Fight.entry(net.fight, "g1"))
	await _dm_done()
	await _foes([["mm", "Magma Mephit", "magma-mephit", {"hp": 5, "c": 20, "r": 20}], ["g1", "Goblin", "goblin", {"c": 30, "r": 30}]])
	net.hurt_token("mm", 5, "Eri", "slashing")
	ok("nobody near it: nothing asked", _rows("burst").is_empty() and TurnDue.bursts(net, true).is_empty())
	await _dm_done()
	await _foes([["mm", "Magma Mephit", "magma-mephit", {"ed": "2014", "hp": 5, "ac": 11, "c": 11, "r": 10}]])
	net.fight = {}
	_swing_at("mm")
	ok("no fight: the card has its words", _words_up().contains("Death Burst: DEX save, DC 11, within 5 ft: 2d6 fire, half on a success."), _words_up())
	await _dm_done()

# ---------- the player's own device ----------

func _hot_card() -> Node:
	var box = root.get_node_or_null("HitCards/Box")
	for c in box.get_children() if box != null else []:
		if str(c.get_meta("kind", "")) == "hot" and not c.is_queued_for_deletion():
			return c
	return null

func _my_card() -> void:
	await _hero_on("2014", ["az", "Azer", "azer"])
	var full := _php()
	net.harm_put("eri", {"name": "Heated Body", "dice": "1d10", "type": "fire", "at": "now", "whose": "own", "tie": ""}, "u1", _tok("az"))
	HitBackUi.watch(ui)
	var c := _hot_card()
	var words: String = " / ".join(c.find_children("*", "Label", true, false).map(func(l): return l.text)) if c != null else ""
	ok("her phone, on the azer's turn too: \"Azer burns you\", 1d10 fire, Roll and I rolled", words.contains("Azer burns you / 1d10 fire / You hit it up close (Heated Body).") and words.contains("Roll 1d10") and words.contains("I rolled"), words)
	HitBackUi.watch(ui)
	ok("…one card, however often it's looked at", root.get_node("HitCards/Box").get_children().filter(func(x): return str(x.get_meta("kind", "")) == "hot" and not x.is_queued_for_deletion()).size() == 1)
	ok("…not a line on her turn's strip as well", ui._due_rows().is_empty(), ui._due_rows())
	if c != null:
		tap(_up(c.find_child("HotRoll", true, false)))
	for i in 200:
		await process_frame
		if _php() < full:
			break
	ok("…rolled: 1 to 10 off her, and the card's gone", full - _php() >= 1 and full - _php() <= 10 and _hot_card() == null and not net.my_entry().has("harm"), [full, _php(), net.my_entry()])
	await _frames(3)
	HitBackUi.watch(ui)
	ok("…and it doesn't come back", _hot_card() == null)
	net.harm_put("eri", {"name": "Heated Body", "dice": "1d10", "type": "fire", "at": "now", "whose": "own", "tie": ""}, "u2", _tok("az"))
	HitBackUi.watch(ui)
	var up: bool = _hot_card() != null
	net.harm_off("eri", "", "u2")
	HitBackUi.watch(ui)
	ok("…the DM cancels one: its card goes", up and _hot_card() == null)
	# Parried.
	net._log_merge({"id": "p1", "k": "hit", "by_dev": net.my_id(), "miss": true, "parry": "Bandit Captain turns your Longsword aside. No damage.", "at": Time.get_unix_time_from_system()})
	await _frames(2)
	var note: String = " / ".join(root.get_node("HitCards/Box").find_children("*", "Label", true, false).map(func(l): return l.text))
	ok("a Parry: her phone says \"Parried!\"", note.contains("Bandit Captain turns your Longsword aside. No damage.") and note.contains("Parried!"), note)
	_clear_cards()
	net._log_merge({"id": "p2", "k": "hit", "by_dev": "somebody", "miss": true, "parry": "Bandit Captain turns your Mace aside.", "at": Time.get_unix_time_from_system()})
	await _frames(2)
	ok("…somebody else's: nothing here", root.get_node("HitCards/Box").get_child_count() == 0)
	await _player_done()

func _sent() -> String:
	return " ".join(net._out.map(func(b): return b.get_string_from_utf8() if b is PackedByteArray else JSON.stringify(b)))

func _melee() -> void:
	var c := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing", ["Versatile"]), weapon("Dagger", "1d4", "Piercing", ["Finesse", "Light", "Thrown"])], "2024")
	c.spells = [{"name": "Shocking Grasp", "level": 0, "attack": "melee"}, {"name": "Fire Bolt", "level": 0, "attack": "ranged"}]
	table_of(net, c)
	var sh := _sheet_for(c)
	await _frames(4)
	ok("her sword, and Shocking Grasp, are melee attacks", sh._melee_now("Longsword") and sh._melee_now("Longsword (off-hand)") and sh._melee_now("Shocking Grasp"))
	ok("…Fire Bolt isn't, nor a name it doesn't know", not sh._melee_now("Fire Bolt") and not sh._melee_now("Something"))
	net._out.clear()
	sh._send_attack("Longsword", 16, false, 7, "slashing", false)
	await _frames(4)
	for i in 100:
		if _sent().contains("Longsword"):
			break
		await process_frame
	ok("…and her hit says so to the DM", _sent().contains("\"melee\":true"), _sent())
	sh.queue_free()
	net.fight = {}
	net.role = ""
	await _frames()

# ---------- the review, 2026-12-25 ----------

func _box() -> Control:
	return root.get_node("HitCards/Box").get_child(-1)

# A burst that's answered goes back with the hit that dropped it; so does a boar's Relentless.
func _taken_back() -> void:
	await _foes([["mm", "Magma Mephit", "magma-mephit", {"ed": "2014", "hp": 5, "ac": 11, "c": 11, "r": 10}], ["g1", "Goblin", "goblin", {"ed": "2014", "c": 12, "r": 10}]])
	var s := _swing_at("mm")
	await _tap(_rows("burst")[0], "DueRoll")
	var asked: Array = net.combat_log.filter(func(e): return str(e.get("attack", "")) == "Death Burst")
	var hurt: bool = int(_tok("g1").hp) < 60 or _said(_rows("burst")[0]).contains("Goblin saves")
	_pick(net, s, false)
	ok("a burst that's answered, and the hit was a miss: the goblin's hit points back, no line left", hurt and int(_tok("mm").hp) == 5 and int(_tok("g1").hp) == 60 and _rows("burst").is_empty() and not net.dids().has("burst|mm"), [_tok("g1").hp, _rows("burst"), net.dids()])
	ok("…and Eri's save is called off", asked.size() == 1 and net.log_entry(str(asked[0].id)).get("undone", false) == true, asked)
	_pick(net, s, true)
	ok("…it hits after all: asked again, once", _rows("burst").size() == 1 and not _rows("burst")[0].has("did"), _rows("burst"))
	await _tap(_rows("burst")[0], "DueRoll")
	HitCard._dm_ko(self, Themes.get_theme("obsidian"), net, s, _box())
	ok("…only knocked out: nothing burst", int(_tok("g1").hp) == 60 and _rows("burst").is_empty() and not net.dids().has("burst|mm"), [_tok("g1").hp, net.dids()])
	HitCard._dm_ko(self, Themes.get_theme("obsidian"), net, s, _box())
	await _tap(_rows("burst")[0], "DueRoll")
	_tok("mm")["hp"] = 4
	net._harm_tidy()
	var r: Array = _rows("burst")
	ok("its hit points put back by hand: the line stays for its Undo", r.size() == 1 and r[0].has("did") and _said(r[0]).begins_with("Magma Mephit is up again. Its burst: Eri asked, ") and _said(r[0]).contains("Undo"), r.map(_said))
	await _tap(r[0], "DueUndo")
	ok("…which takes it back", int(_tok("g1").hp) == 60 and _rows("burst").is_empty(), [_tok("g1").hp, _rows("burst")])
	net.hurt_token("mm", 4, "Goblin", "slashing")
	await _tap(_rows("burst")[0], "DueRoll")
	_tok("mm")["hp"] = 4
	net._harm_tidy()
	_next()
	ok("…or goes with the turn", _rows("burst").is_empty(), _rows("burst"))
	await _dm_done()
	# Relentless.
	await _foes([["bo", "Boar", "boar", {"ed": "2014", "hp": 3, "hp_max": 11}]])
	var did := {"t": "", "hits": [], "toks": []}
	TurnDueUi._token(net, "bo", "Fire Aura", {"type": "fire"}, {"total": 4, "parts": []}, did)
	ok("a boar at 3 takes 4 fire: at 1, its Relentless used, and 2 written down for the Undo", int(_tok("bo").hp) == 1 and HitBack.tough_used(_tok("bo")) and did.toks == [["bo", 2]], [_tok("bo"), did])
	net.due_did("x", did)
	TurnDueUi.toks_back(net, net.dids()["x"], "x")
	ok("…undone: 3 again, and Relentless with it", int(_tok("bo").hp) == 3 and not HitBack.tough_used(_tok("bo")), _tok("bo"))
	var got: Dictionary = load("res://core/dm_do.gd")._monster_hp({"m": mv, "net": net, "rec": net.host_rec()}, _tok("bo"), 5, "A trap", "piercing")
	var at := [int(_tok("bo").hp), HitBack.tough_used(_tok("bo"))]
	got.back.call()
	ok("…the DM's own \"it takes 5\", undone: the same", at == [1, true] and int(_tok("bo").hp) == 3 and not HitBack.tough_used(_tok("bo")), [at, _tok("bo")])
	await _dm_done()

# Whether the players see it is asked of each of them, from where they stand; and a burst's two types.
func _whose_eyes() -> void:
	await _foes([["g1", "Goblin", "goblin", {"c": 13, "r": 10}], ["g2", "Grik", "goblin", {"c": 30, "r": 30}], ["ba", "Balor", "balor", {"ed": "2024", "hp": 5, "c": 20, "r": 20}], ["hh", "Hell Hound", "hell-hound", {"ed": "2024", "c": 22, "r": 20}], ["fe", "Flame", "fire-elemental", {"ed": "2024", "c": 18, "r": 20}]])
	var rec: Dictionary = net.host_rec()
	rec["light"] = "dark"
	_tok("eri").merge({"me": false, "owner": "eridev"}, true)
	net.fight.list[0].dev = "eridev"
	net.sheets["eridev"] = hero("Fighter", 5, [])
	ok("in the dark, no darkvision: 15 ft off, she doesn't see it", TurnDue.unseen(net, "g1"))
	net.sheets["eridev"] = hero("Fighter", 5, []).merged({"modifiers": [{"type": "sense", "subType": "darkvision", "value": 60}]}, true)
	ok("…with darkvision 60 she does, on the DM's device too; not the one far off", not TurnDue.unseen(net, "g1") and TurnDue.unseen(net, "g2"), Rules.compute(net.sheets["eridev"]).senses)
	rec["lights"] = [{"at": [15.5, 10.5], "k": "torch"}]
	rec["walls"] = [{"a": [12, 0], "b": [12, 40], "k": "wall"}]
	var behind: bool = TurnDue.unseen(net, "g1")
	rec["walls"] = []
	var seen: bool = not TurnDue.unseen(net, "g1")
	rec["lights"] = []
	ok("by a torch, behind a wall: hidden; seen without the wall", behind and seen, [behind, seen])
	net.sheets.erase("eridev")
	rec["light"] = "day"
	net.hurt_token("ba", 5, "Eri", "slashing")
	var r: Array = _rows("burst")
	ok("2024's balor, fire and force: a hell hound and a fire elemental beside it are ticked, immune to only one", r.size() == 1 and r[0].list.filter(func(x): return x.on).map(func(x): return x.id) == ["hh", "fe"], r[0].list if r.size() else [])
	await _dm_done()

# Peerless Skill (2024) after a Parry; a turn set back to a troll in the same round.
func _turned() -> void:
	await _foes([["tr", "Troll", "troll", {"ed": "2024", "hp": 20, "hp_max": 94, "c": 20, "r": 20}], ["bc", "Bandit Captain", "bandit-captain", {"ed": "2024", "c": 11, "r": 11}]])
	var s := _swing_at("bc", {"log": "peer1"})
	HitBackUi.parry(self, Themes.get_theme("obsidian"), net, s, _box())
	s = _hit(net, {"attack": "Longsword", "dmg": 9, "type": "slashing", "to_id": "bc", "roll": 16, "melee": true, "log": "peer1", "again": true})
	ok("a miss by a Parry, rolled up to the same 16: still a miss against AC 17", int(_tok("bc").hp) == 60 and str(s.how).contains("16 vs AC 17 (Parry)") and HitBackUi.parry_line(s).contains("so it misses"), [s.how, _tok("bc").hp])
	s = _hit(net, {"attack": "Longsword", "dmg": 9, "type": "slashing", "to_id": "bc", "roll": 18, "melee": true, "log": "peer1", "again": true})
	ok("…up to 18: it hits AC 17, and the captain's reaction stays spent", int(_tok("bc").hp) == 51 and str(s.how).contains("18 vs AC 17 (Parry)") and Fight.entry(net.fight, "bc").get("reacted", false) == true, [s.how, _tok("bc").hp, Fight.entry(net.fight, "bc")])
	ok("…the card says so, and her phone isn't told it was turned aside", HitBackUi.parry_line(s) == "Parry: AC 17 for this hit, and it hits all the same. Its reaction is used." and str(net.log_entry("peer1").parry) == "", [HitBackUi.parry_line(s), net.log_entry("peer1")])
	_to("tr")
	var e: Dictionary = Fight.entry(net.fight, "tr")
	net.fight_op({"op": "next"})
	net.hurt_token("tr", 20, "Eri", "fire")
	net.fight_op({"op": "set_turn", "id": "tr"})
	e = Fight.entry(net.fight, "tr")
	ok("a troll burned down to 0, then its turn again in the same round: it starts it at 0, and dies", str(net.fight.cur) == "tr" and e.get("began", {}).get("zero", false) == true and TurnDue.dies(net, e), e)
	await _dm_done()

# Dice of their own that came with a hit go with it when it's turned aside, whichever they are and whenever they come.
func _riding() -> void:
	await _foes([["bc", "Bandit Captain", "bandit-captain", {"ed": "2024"}]])
	var th := Themes.get_theme("obsidian")
	var s := _swing_at("bc")
	var id := str(s.log_id)
	_hit(net, {"attack": "Longsword", "dmg": 5, "type": "slashing", "to_id": "bc", "roll": 20, "melee": true})
	_hit(net, {"attack": "Divine Strike", "dmg": 7, "type": "radiant", "to_id": "bc", "rides": id})
	_hit(net, {"attack": "Staff of Striking, 2 charges", "dmg": 6, "type": "force", "to_id": "bc", "rides": id})
	var sv := _hit(net, {"attack": "Arrow of Slaying", "dmg": 10, "type": "piercing", "to_id": "bc", "rides": id, "save": true, "save_ab": "con", "dc": 30, "half": false})
	var before := int(_tok("bc").hp)
	HitBackUi.parry(self, th, net, s, _box())
	ok("a cleric's strike, a staff's charges and an arrow's save, after a second swing: the Parry takes all three off, the other swing stays", before == 60 - 9 - 5 - 7 - 6 - 10 and int(_tok("bc").hp) == 55, [before, _tok("bc").hp])
	var late := _hit(net, {"attack": "Lifedrinker", "dmg": 4, "type": "necrotic", "to_id": "bc", "rides": id})
	ok("…one that comes after it: nothing", int(_tok("bc").hp) == 55 and late.options[late.pick].get("undo", false) == true, [_tok("bc").hp, late])
	HitCard._dm_apply(self, th, net, s, _box(), 0)
	ok("…\"It hits\" after all: all of it back on", int(_tok("bc").hp) == before - 4 and sv.options[sv.pick].on, [_tok("bc").hp, sv.pick])
	HitCard._dm_apply(self, th, net, sv, _box(), 1)
	HitBackUi.parry(self, th, net, s, _box())
	HitCard._dm_apply(self, th, net, s, _box(), 0)
	ok("…a save the DM had called made stays made", int(_tok("bc").hp) == before - 4 + 10 and not sv.options[sv.pick].on, [_tok("bc").hp, sv.pick])
	await _dm_done()
	# What her device sends with them.
	ok("the dice say which hit they ride on", load("res://ui/sheet.gd")._rides({"line": "h1", "log": "x"}) == {"rides": "h1"} and load("res://ui/sheet.gd")._rides({"log": "h2"}) == {"rides": "h2"} and load("res://ui/sheet.gd")._rides({}).is_empty())
	var SrdSpells = load("res://core/srd_spells.gd")
	for y in ["2014", "2024"]:
		var c := hero("Druid", 5, [], y)
		c.spells = [SrdSpells.find("Produce Flame", y).duplicate(true), SrdSpells.find("Vampiric Touch", y).duplicate(true)]
		table_of(net, c)
		var sh := _sheet_for(c)
		await _frames(4)
		ok("%s: Produce Flame is hurled, though its range is Self; Vampiric Touch touches" % y, not sh._melee_now("Produce Flame") and sh._melee_now("Vampiric Touch"), sh.s.spells.map(func(x): return [x.name, x.get("attack")]))
		sh.queue_free()
		await _frames(2)

# Her own phone: turned while the pad is up, and a fight that ends with a card still there; the DM's "Not this time".
func _her_phone() -> void:
	await _hero_on("2014", ["az", "Azer", "azer"])
	var full := _php()
	net.harm_put("eri", {"name": "Heated Body", "dice": "1d10", "type": "fire", "at": "now", "whose": "own", "tie": ""}, "u5", _tok("az"))
	HitBackUi.watch(ui)
	tap(_up(_hot_card().find_child("HotTyped", true, false)))
	await _frames(2)
	var pad: Node = root.get_children().filter(func(c): return c.get_script() == load("res://ui/roll_pad.gd"))[-1]
	ui.free()
	ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(me, "obsidian")
	ui.active = true
	ui.net = net
	HitBackUi.watch(ui)
	ok("her phone's turned while she types her roll: not asked a second time", _hot_card() == null)
	pad.done.emit({"n": 6})
	pad.queue_free()
	await _frames(3)
	ok("…and the 6 she types still counts, once", full - _php() == 6 and not net.my_entry().has("harm") and _hot_card() == null, [full, _php(), net.my_entry()])
	net.harm_put("eri", {"name": "Heated Body", "dice": "1d10", "type": "fire", "at": "now", "whose": "own", "tie": ""}, "u6", _tok("az"))
	await _frames(3)
	HitBackUi.watch(ui)
	var up: bool = _hot_card() != null
	net.fight = {}
	await _frames(3)
	ok("the fight ends with a card still up: it goes too", up and _hot_card() == null, up)
	await _player_done()
	await _foes([["az", "Azer", "azer", {"ed": "2014", "c": 11, "r": 10}]])
	var s := _swing_at("az")
	await _tap(_hot()[0], "DueSkip")
	ok("the DM's \"Not this time\": the hit's card says so too", HitBackUi.heat_line(net, s) == "Heated Body: not this time" and _hot().is_empty() and not Fight.entry(net.fight, "eri").has("harm"), HitBackUi.heat_line(net, s))
	_pick(net, s, false)
	_pick(net, s, true)
	ok("…a miss, then a hit again: it's asked again", _hot().size() == 1, _hot())
	await _dm_done()
