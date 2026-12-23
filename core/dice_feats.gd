# The feats that earn dice skins (the user's picks, 2026-12-21: mockups/shots/app/
# dice-rewards-options.jpg, and "any char can use the dice, it's it person who unlocked it"). Counted
# in the character (ch.dice: n the counts, earned the skins), so they go where it goes; what's earned
# on a device may be worn by every character there (user://app.cfg, dice_earned). Only the numbers
# here: ui/dice_moment.gd says when a roll counts (a player's, at a table) and shows what was won.
extends RefCounted

const Looks := preload("res://core/dice_looks.gd")
const PREFS := "user://app.cfg"
const COIN_CP := {"pp": 1000, "gp": 100, "ep": 50, "sp": 10, "cp": 1}

# how: the feat; won: on the card the moment it's earned; n and need: the count it waits for (none: it
# happens in one go). per: how many of the count make one of what's said (100 cp to a gold piece).
# The first two are the user's own dice (2026-12-23: "something like \"collected 100 gp\" gives the gold
# dice, maybe something else like that can reward the gemstone set"): treasure, from the DM's rewards.
const FEATS := {
	"engraved": {"how": "100 gold pieces collected", "won": "100 gold pieces collected", "n": "cp", "need": 100, "per": 100},
	"gems": {"how": "10 treasures from the party's loot", "won": "Your 10th treasure", "n": "treasures", "need": 10},
	"dragon": {"how": "20 natural 20s", "won": "Your 20th natural 20", "n": "nat20", "need": 20},
	"steel": {"how": "Top damage on a weapon's die", "won": "Top damage on your weapon's die"},
	"cracked": {"how": "10 natural 1s", "won": "Your 10th natural 1", "n": "nat1", "need": 10},
	"phoenix": {"how": "A natural 20 on a death save", "won": "A natural 20 on a death save"},
	"goldleaf": {"how": "Two natural 20s in a row", "won": "Two natural 20s in a row"},
	"molten": {"how": "Every damage die at its top on one hit, two dice or more", "won": "Every damage die at its top"},
	"runes": {"how": "A natural 20 on a spell attack", "won": "A natural 20 on a spell attack"},
	"stone": {"how": "25 saving throws", "won": "Your 25th saving throw", "n": "saves", "need": 25},
	"stars": {"how": "500 rolls", "won": "Your 500th roll", "n": "rolls", "need": 500},
	"wood": {"how": "Your first game at a table", "won": "Your first game at a table", "n": "rolls", "need": 1},
	"bloodmoon": {"how": "The last blow on 25 monsters", "won": "Your 25th last blow", "n": "kills", "need": 25},
	"marble": {"how": "A natural 20 and a natural 1 in one fight", "won": "A natural 20 and a natural 1 in one fight"},
}

# ---------- what happened: each gives the skins it earned this character just now ----------

# The d20 that counts (with advantage, the one kept). kind: attack, check, save, init, death. fight:
# the fight's id, "" outside one.
static func d20(ch: Dictionary, d: int, kind: String, spell := false, fight := "") -> Array:
	var x := _of(ch)
	var won := []
	_add(x, "rolls")
	if kind in ["save", "death"]:
		_add(x, "saves")
	if d == 20:
		_add(x, "nat20")
		if x.get("last20") is bool and x.last20:
			won.append("goldleaf")
		if kind == "death":
			won.append("phoenix")
		if kind == "attack" and spell:
			won.append("runes")
	elif d == 1:
		_add(x, "nat1")
	x["last20"] = d == 20
	if fight != "" and (d == 20 or d == 1):
		var f: Dictionary = x.fight if x.get("fight") is Dictionary and str(x.fight.get("id", "")) == fight else {"id": fight}
		f["hi" if d == 20 else "lo"] = true
		x["fight"] = f
		if f.has("hi") and f.has("lo"):
			won.append("marble")
	return _earn(x, won)

# Damage dice, [[sides, what it showed], …]: all that one hit rolled. weapon: the first of them are
# the weapon's own (that many; 0: a spell's).
static func damage(ch: Dictionary, dice: Array, weapon := 0) -> Array:
	var x := _of(ch)
	var won := []
	if dice.is_empty():
		return won
	_add(x, "rolls")
	var top := func(d) -> bool: return int(d[0]) > 1 and int(d[1]) >= int(d[0])
	if dice.slice(0, weapon).any(top):
		won.append("steel")
	if dice.size() >= 2 and dice.all(top):
		won.append("molten")
	return _earn(x, won)

# The last blow on a monster (by -1: the DM took it back).
static func kill(ch: Dictionary, by := 1) -> Array:
	var x := _of(ch)
	_add(x, "kills", by)
	return _earn(x, [])

# Treasure that came to them at a table: coins {pp, gp, ep, sp, cp} (each counts for its worth), things
# how many (a stack is one). by -1: the DM took it back.
static func loot(ch: Dictionary, coins: Dictionary, things := 0, by := 1) -> Array:
	var x := _of(ch)
	var cp := 0
	for k in COIN_CP:
		var n = coins.get(k, 0)
		cp += maxi(0, int(n)) * int(COIN_CP[k]) if n is int or n is float else 0
	_add(x, "cp", cp * by)
	_add(x, "treasures", things * by)
	return _earn(x, [])

# ---------- who has what ----------

static func earned(ch: Dictionary) -> Array:
	var d = ch.get("dice")
	var l = d.get("earned") if d is Dictionary else null
	return (l as Array).map(func(i): return str(i)).filter(func(i): return FEATS.has(i)) if l is Array else []

# Earned on this device, by any character that was here.
static func here() -> Array:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return Array(str(cf.get_value("app", "dice_earned", "")).split(",", false)).filter(func(i): return FEATS.has(i))

static func share(ids: Array) -> void:
	var all := here()
	var fresh := ids.filter(func(i): return not (i in all))
	if fresh.is_empty():
		return
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "dice_earned", ",".join(all + fresh))
	cf.save(PREFS)

# What this character may wear here, in the list's order.
static func open_to(ch: Dictionary) -> Array:
	var have := earned(ch) + here()
	return FEATS.keys().filter(func(i): return i in have)

# [how far this character is, how many it takes].
static func progress(ch: Dictionary, id: String) -> Array:
	var f: Dictionary = FEATS[id]
	var need := int(f.get("need", 1))
	if id in earned(ch):
		return [need, need]
	return [clampi(_count(ch.dice if ch.get("dice") is Dictionary else {}, str(f.get("n", ""))) / int(f.get("per", 1)), 0, need), need]

# "10 natural 1s · 7 so far"
static func said(ch: Dictionary, id: String) -> String:
	var p := progress(ch, id)
	return str(FEATS[id].how) + (" · %d so far" % p[0] if int(p[1]) > 1 and int(p[0]) < int(p[1]) else "")

# ---------- the counts ----------

static func _of(ch: Dictionary) -> Dictionary:
	if not (ch.get("dice") is Dictionary):
		ch["dice"] = {}
	return ch.dice

static func _count(x: Dictionary, key: String) -> int:
	var n = x.get("n")
	var v = n.get(key, 0) if n is Dictionary else 0
	return maxi(0, int(v)) if v is int or v is float else 0

static func _add(x: Dictionary, key: String, by := 1) -> void:
	var to := maxi(0, _count(x, key) + by)
	if not (x.get("n") is Dictionary):
		x["n"] = {}
	x.n[key] = to

static func _earn(x: Dictionary, won: Array) -> Array:
	var had := earned({"dice": x})
	var out := []
	for id in FEATS:
		var f: Dictionary = FEATS[id]
		if not (id in had) and (id in won or (f.has("need") and _count(x, str(f.n)) >= int(f.need) * int(f.get("per", 1)))):
			out.append(id)
	if out.size():
		x["earned"] = had + out
	return out
