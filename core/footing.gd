# What the ground costs a creature's walk, and whose squares are closed to it (the user's pick A, 2026-12-25:
# mockups/shots/app/srd-batch2-options-ground.jpg; SRD 5.1 p. 91-92, SRD 5.2 p. 14).
# Difficult terrain, both years: "every foot of movement … costs 1 extra foot", and never twice. It is the DM's
# rough ground (rec.rough, painted beside the no-go squares: core/walls.gd rough_of) and others' spaces:
# 2014: you can go through a creature that isn't hostile, or one at least two sizes larger or smaller; the space
#   of any creature, a friend's too, is difficult terrain.
# 2024: through "an ally, a creature that has the Incapacitated condition, a Tiny creature, or a creature that is
#   two sizes larger or smaller"; difficult terrain, "unless that creature is Tiny or your ally".
# Nobody stops on another's square (core/fight.gd in_the_way). One who flies is over all of it.
# A footing: {rough: {square: true}, shut: {square: true}, a, b}: a, b what a plain and a rough square cost, in squares of
# movement (core/reminders.gd step_cost); {} when the ground is plain and nobody's in the way. core/walls.gd
# reach and walk count by it.
extends RefCounted

const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const Grapple := preload("res://core/grapple.gd")
const Monsters := preload("res://core/monsters.gd")
const U := preload("res://core/util.gd")
const Walls := preload("res://core/walls.gd")

# Traits that go into a hostile creature's space ("The swarm can occupy another creature's space and vice versa";
# "can enter a hostile creature's space and stop there"; "can move through other creatures … as if they were
# difficult terrain").
const THROUGH := ["Swarm", "Incorporeal Movement", "Air Form", "Fire Form", "Water Form"]

# tk: who walks; toks: the tokens on the map with it (not the bench's); hide: {id: true}, those this screen doesn't show
# (a gap in the squares would tell where they are); flies: it flies now. Only who's there and the ground: a and b
# aren't in it yet (priced).
static func of(net, rec: Dictionary, tk: Dictionary, toks: Array, hide := {}, flies := false) -> Dictionary:
	if flies or tk.is_empty() or tk.has("of"):
		return {}
	var easy := eased(net, tk)
	var rough: Dictionary = {} if easy else Walls.rough_of(rec)
	var shut := {}
	var y := year(net, tk)
	for o in toks:
		if not (o is Dictionary) or is_same(o, tk) or not o.has("c") or o.has("of") or _body(o):
			continue
		var id := str(o.get("id", ""))
		if id != "" and (id == str(tk.get("id", "")) or hide.has(id)):
			continue
		var how := passes(net, rec, tk, o, y)
		if how == "free" or (how == "slow" and easy):
			continue
		var n := Monsters.squares(Monsters.token_size(o))
		for dx in n:
			for dy in n:
				(shut if how == "shut" else rough)[Vector2i(int(o.c) + dx, int(o.r) + dy)] = true
	return {} if rough.is_empty() and shut.is_empty() else {"rough": rough, "shut": shut}

# The same with the prices: a a plain square, b a rough one.
static func priced(f: Dictionary, a: int, b: int) -> Dictionary:
	return {"rough": f.get("rough", {}), "shut": f.get("shut", {}), "a": a, "b": b} if f.size() or a != 1 else {}

# Through another's space: "free", "slow" (difficult terrain) or "shut". y: the walker's year.
static func passes(net, rec: Dictionary, tk: Dictionary, o: Dictionary, y: String) -> String:
	var mine := side(rec, tk)
	var its := side(rec, o)
	var ally := mine == its
	if y == "2024" and ally:
		return "free"
	var a := rank(net, tk)
	var b := rank(net, o)
	if y == "2024" and b == 0:
		return "free"
	var by_size := a >= 0 and b >= 0 and (absi(a - b) >= 2 or (b > a and nimble(net, tk)))
	var foe := its != mine and mine != "none" and its != "none"
	if by_size or (y != "2024" and not foe) or _through(tk) or _swarm(o):
		return "slow"
	return "slow" if y == "2024" and _out(net, o) else "shut"

# "party" (the players, and an NPC the DM marked Friendly), "none" (an Indifferent one), "foe".
static func side(rec: Dictionary, tk: Dictionary) -> String:
	if _player(tk) or tk.has("of") or str(tk.get("art", "")) == "":
		return "party"
	if str(tk.get("npc", "")) != "":
		match str(load("res://core/map_prep.gd").npc(rec, str(tk.npc)).get("mood", "indifferent")):
			"friendly":
				return "party"
			"indifferent":
				return "none"
	return "foe"

static func _player(tk: Dictionary) -> bool:
	return tk.get("me", false) == true or str(tk.get("owner", "")) != ""

# The sheet behind a player's token on this device, {} when it isn't here.
static func sheet(net, tk: Dictionary) -> Dictionary:
	if net == null or not _player(tk):
		return {}
	var c = net._rules_sheet(net.my_id() if tk.get("me", false) else str(tk.owner))
	return c if c is Dictionary else {}

static func year(net, tk: Dictionary) -> String:
	var c := sheet(net, tk)
	return Edition.of(c) if not c.is_empty() else str(tk.get("ed", Monsters.table_year()))

# Its size's place (core/grapple.gd SIZES): a player's as their sheet has it, the beast's in Wild Shape.
static func rank(net, tk: Dictionary) -> int:
	var c := sheet(net, tk)
	if c.is_empty() or str(tk.get("size", "")) != "":
		return Grapple.size_rank(Monsters.token_size(tk))
	var P = load("res://core/play.gd")
	var sh: Dictionary = P.shape(c)
	if not sh.is_empty():
		var st: Dictionary = Monsters.stats(str(sh.get("key", "")), "2024" if P.shape_rules(c) == "2024" else "2014")
		if str(st.get("size", "")) != "":
			return Grapple.size_rank(str(st.size))
	if Effects.is_on(c, "Large Form"):
		return 3
	var r := Grapple.size_rank(str(U.dg(c, "identity").get("size", "")))
	return r if r >= 0 else Grapple.size_rank(Monsters.token_size(tk))

# Halfling Nimbleness: "You can move through the space of any creature that is of a size larger than yours" (both years).
static func nimble(net, tk: Dictionary) -> bool:
	return Effects.has_feature(sheet(net, tk), "Halfling Nimbleness")

static func _through(tk: Dictionary) -> bool:
	return not _player(tk) and (_swarm(tk) or THROUGH.any(func(n): return Monsters.has_trait(Monsters.of(tk), n)))

static func _swarm(tk: Dictionary) -> bool:
	return "swarm" in str(tk.get("art", "")).to_lower()

# A monster at 0: its body is in nobody's way.
static func _body(tk: Dictionary) -> bool:
	return not _player(tk) and tk.has("hp") and int(tk.hp) <= 0

static func _entry(net, tk: Dictionary) -> Dictionary:
	return load("res://core/fight.gd").entry(net.fight, str(tk.get("id", "")))

static func _out(net, tk: Dictionary) -> bool:
	if net == null:
		return false
	var P = load("res://core/play.gd")
	var c := sheet(net, tk)
	return (not c.is_empty() and str(P.cant_act(c)) != "") or (net.in_fight() and (_entry(net, tk).get("conds", []) as Array).any(func(x): return str(x.get("n", "")) in P.INCAPACITATING))

# Difficult terrain costs it nothing more: Freedom of Movement (the spell, the Oil of Slipperiness, a kraken's), a Ring
# of Free Action, and 2014's Land's Stride ("moving through nonmagical difficult terrain costs you no extra movement":
# the app can't tell a spell's from the DM's paint, so it counts for all of it).
static func eased(net, tk: Dictionary) -> bool:
	if not _player(tk):
		return Monsters.has_trait(Monsters.of(tk), "Freedom of Movement")
	var c := sheet(net, tk)
	if c.is_empty():
		return false
	if not Edition.is_2024(c) and Effects.has_feature(c, "Land's Stride"):
		return true
	if load("res://core/item_play.gd").records(c).any(func(r): return str(r.get("name", "")) in ["Freedom of Movement", "Oil of Slipperiness"]):
		return true
	return U.ag(c, "items").any(func(it): return it is Dictionary and str(it.get("name", "")) == "Ring of Free Action" and U.truthy(it.get("equipped")) and U.truthy(it.get("attuned")))

# A monster that flies this turn: its flying speed is the better one, and it isn't down.
static func monster_flies(tk: Dictionary, prone: bool) -> bool:
	if prone or _player(tk):
		return false
	var sp := str(Monsters.of(tk).get("speed", ""))
	var walk := RegEx.create_from_string("(\\d+)").search(sp)
	var fly := RegEx.create_from_string("(?i)\\bfly (\\d+)").search(sp)
	return fly != null and int(fly.get_string(1)) >= (int(walk.get_string(1)) if walk != null else 0)
