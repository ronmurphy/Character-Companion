# Adventuring gear that does something in a fight without being a weapon (the user, 2026-12-11:
# "some items don't count as combat but have use, example, bag of ball bearings or caltrops"; my pick
# A in mockups/shots/app/use-object-options.jpg, which they took): the turn strip's "Use an object ›"
# lists what's in the pack, each with the free rules' effect in short (SRD 5.1 for 2014, SRD 5.2 for
# 2024, CC-BY-4.0; checked against Open5e's srd-2014 and srd-2024 texts).
#   kind area: laid down (no roll; the DM rolls the creature's save when it walks in), not used up.
#   kind throw: thrown at a creature (2014 a ranged attack, improvised; 2024 in place of one attack,
#     a DEX save against 8 + DEX + proficiency), one used up.
#   kind kit: a Healer's Kit use; kind drink: Antitoxin, one used up.
# turn_of (below) says what Gear's Use one takes in a fight, for any item (the user's test, 2026-12-20).
const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const Edition := preload("res://core/edition.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Clock := preload("res://core/clock.gd")

const GEAR := [
	{"key": "ball bearings", "name": "Ball Bearings", "kind": "area", "btn": "Spill",
		"2014": "Spilled on a 10-ft square: a creature moving across it makes a DEX save, DC 10, or falls Prone (none at half speed).",
		"2024": "Spilled on a 10-ft square within 10 ft: a creature entering it the first time on a turn makes a DEX save, DC 10, or falls Prone."},
	{"key": "caltrops", "name": "Caltrops", "kind": "area", "btn": "Scatter",
		"2014": "Scattered on a 5-ft square: a creature entering it makes a DEX save, DC 15, or stops, takes 1 piercing, and walks 10 ft slower until it regains a hit point (none at half speed).",
		"2024": "Scattered on a 5-ft square within 5 ft: a creature entering it the first time on a turn makes a DEX save, DC 15, or takes 1 piercing and its Speed is 0 until the start of its next turn."},
	{"key": "hunting trap", "name": "Hunting Trap", "kind": "area", "btn": "Set",
		"2014": "Set: a creature stepping on it makes a DEX save, DC 13, or takes 1d4 piercing and stops, held by the chain until a DC 13 STR check frees it (1 piercing on each failed try).",
		"2024": "Set: a creature stepping on it makes a DEX save, DC 13, or takes 1d4 piercing and its Speed is 0 until the start of its next turn; then held by the chain until a DC 13 STR (Athletics) check frees it."},
	{"key": "acid", "name": "Acid", "kind": "throw", "btn": "Throw ›", "ft": 20, "dmg": "2d6 Acid",
		"2014": "Thrown 20 ft (or splashed within 5 ft): a ranged attack, as an improvised weapon; on a hit, 2d6 acid.",
		"2024": "In place of one attack, thrown 20 ft: a DEX save, DC %d, or 2d6 acid."},
	{"key": "alchemist's fire", "name": "Alchemist's Fire", "kind": "throw", "btn": "Throw ›", "ft": 20, "dmg": "", "dmg24": "1d4 Fire",
		"2014": "Thrown 20 ft: a ranged attack, as an improvised weapon; on a hit, 1d4 fire at the start of each of its turns until it puts it out (its action, a DC 10 DEX check).",
		"2024": "In place of one attack, thrown 20 ft: a DEX save, DC %d, or 1d4 fire and it starts Burning."},
	{"key": "holy water", "name": "Holy Water", "kind": "throw", "btn": "Throw ›", "ft": 20, "dmg": "2d6 Radiant", "dmg24": "2d8 Radiant",
		"2014": "Thrown 20 ft (or splashed within 5 ft): a ranged attack, as an improvised weapon; a fiend or undead takes 2d6 radiant.",
		"2024": "In place of one attack, thrown 20 ft: a DEX save, DC %d, or 2d8 radiant if it's a fiend or undead."},
	{"key": "oil", "name": "Oil", "kind": "throw", "btn": "Throw ›", "ft": 20, "dmg": "",
		"2014": "Thrown 20 ft (or splashed within 5 ft): a ranged attack, as an improvised weapon; on a hit it's covered in oil, 5 more fire if fire hits it within a minute. Or poured on a 5-ft square and lit: 5 fire to anything entering or ending its turn there, for 2 rounds.",
		"2024": "In place of one attack, thrown 20 ft: a DEX save, DC %d, or covered in oil, 5 more fire if fire hits it within a minute. Or poured on a 5-ft square and lit: 5 fire to anything entering or ending its turn there, for 2 rounds."},
	{"key": "net", "name": "Net", "kind": "throw", "btn": "Throw ›", "ft": 15, "dmg": "",
		"2014": "Thrown 15 ft: a ranged attack; a Large or smaller creature hit is Restrained until a DC 10 STR check frees it (or 5 slashing to the net, AC 10). One attack with it a turn.",
		"2024": "In place of one attack, thrown 15 ft: a DEX save, DC %d, or Restrained (Huge or larger: no effect) until a DC 10 STR (Athletics) check frees it."},
	{"key": "healer's kit", "name": "Healer's Kit", "kind": "kit", "btn": "Stabilize",
		"2014": "One of its 10 uses: stabilize a creature at 0 hit points, no Medicine check.",
		"2024": "One of its 10 uses: stabilize an Unconscious creature at 0 hit points, no Medicine check."},
	{"key": "antitoxin", "name": "Antitoxin", "kind": "drink", "btn": "Drink",
		"2014": "Drunk: advantage on saving throws against poison for 1 hour.",
		"2024": "Drunk (a bonus action): advantage on saving throws to avoid or end Poisoned for 1 hour."},
]

# The gear of this list in the pack: [{gear, id, name (the item's), qty, text, dc}], in GEAR's order.
static func options(ch: Dictionary) -> Array:
	var ed := Edition.of(ch)
	var c: Dictionary = Rules.compute(ch)
	var dc := 8 + int(c.abilities.dex.mod) + int(c.get("profBonus", 2))
	var out := []
	for g in GEAR:
		for it in U.ag(ch, "items"):
			var n := str(it.get("name", "")).strip_edges().to_lower()
			if not n.begins_with(str(g.key)) or n.begins_with("oil of") or int(U.num(it.get("quantity", 1))) <= 0:
				continue
			if str(g.kind) == "kit" and ItemSpells.charges(it)[1] > 0 and ItemSpells.charges(it)[0] <= 0 and int(U.num(it.get("quantity", 1))) < 2:
				continue  # its ten uses are gone, and there's no other in the row
			var text := str(g[ed])
			out.append({"gear": g, "id": str(it.get("id", "")), "name": str(it.get("name", "")), "qty": int(U.num(it.get("quantity", 1))),
				"text": text % dc if text.contains("%d") else text, "dc": dc})
			break
	return out

# What using item `it` from Gear (Use one, Use 1) takes in a fight, by the item's own words, each year
# apart (the user's test, 2026-12-20: Rations used from Gear in a fight left nothing in the combat
# history and the turn as it was; "we need to check the SRD, it may fall under use an item / object").
# SRD 5.1's Use an Object: "When an object requires your action for its use, you take the Use an Object
# action"; SRD 5.2's Utilize the same. Returns:
#   "gear": one of GEAR above, done by the turn's own Use an object row (ui/turn_ui.gd _gear_do).
#   "action", "bonus", "reaction": what its own words give it. A potion: the table's potion rule
#     (core/bonus.gd: 2014 the action; SRD 5.2's Potion of Healing "As a Bonus Action, you can drink
#     it"). A Spell Scroll: "requires the spell's normal casting time", both
#     years (its spell's, when the name says which). Basic Poison: SRD 5.1 "Applying the
#     poison takes an action", SRD 5.2 "As a Bonus Action". Anything else by its text (ACT_WORDS): a
#     wand's "you can use an action to expend 1 of its charges", 2024's "take a Magic action".
#   "ammo": arrows, bolts: no line and free (SRD 5.1 "Drawing the ammunition from a quiver, case, or
#     other container is part of the attack"; SRD 5.2 the same).
#   "": the free object interaction: Rations, a Torch, a Candle (SRD 5.1 "You can also interact with
#     one object or feature of the environment for free, during either your move or your action"; SRD
#     5.2 the same, "If you want to interact with a second object, you need to take the Utilize action").
# potion: the table's rule (core/table_net.gd house_rule "potion"); "srd" is the rules', as "".
# Someone else's action in an item's text isn't the user's (Drow Poison: "another creature takes an
# action to shake it awake"), so the words name "you" or the item's own use.
const ACT_WORDS := "(?i)\\b(?:as an action|you can use an action|you use an action|you can use your action|you use your action|(?:applying|using) [^.]{0,40}takes an action|as a magic action|you can take a magic action|you take a magic action|as a utilize action|(?:when you|you can) take a utilize action)\\b"
const BONUS_WORDS := "(?i)\\b(?:as a bonus action|you can use a bonus action|you can take a bonus action)\\b"
const REACT_WORDS := "(?i)\\b(?:you can use your reaction|as a reaction)\\b"
const AMMO := ["ammunition", "arrow", "crossbow bolt", "sling bullet", "firearm bullet", "blowgun needle"]

static func is_potion(it: Dictionary) -> bool:
	var n := str(it.get("name", "")).strip_edges().to_lower()
	if n.begins_with("oil"):
		return false  # an oil is rubbed on, in minutes (its own text)
	return str(it.get("type", "")).to_lower() == "potion" or n.begins_with("potion") or n.begins_with("philter") or n.begins_with("elixir")

static func turn_of(ch: Dictionary, it: Dictionary, potion := "") -> String:
	if potion == "srd":
		potion = ""
	var ed := Edition.of(ch)
	var id := str(it.get("id", ""))
	for e in options(ch):
		if str(e.id) == id:
			return "gear"
	var n := str(it.get("name", "")).strip_edges().to_lower()
	if str(it.get("type", "")).to_lower() == "ammunition" or AMMO.any(func(a): return n.begins_with(a)):
		return "ammo"
	if is_potion(it):
		return "action" if potion == "action" or (potion == "" and ed != "2024") else "bonus"
	if ItemSpells.is_scroll(it) or str(it.get("type", "")).to_lower() == "scroll":
		var sn := ItemSpells.scroll_spell(str(it.get("name", "")), ed)
		var ct := str(SrdSpells.find(sn, ed).get("castingTime", "")).to_lower() if sn != "" else ""
		if ct.contains("bonus"):
			return "bonus"
		if ct.contains("reaction"):
			return "reaction"
		return "action"
	var pw := ItemSpells.power(ch, it)
	if pw.size():
		return str(pw[2])  # its Use is that power's: its spells are cast from their own rows
	if n.begins_with("poison, basic") or n.begins_with("basic poison") or (ed == "2024" and str(it.get("type", "")) == "Poison" and str(it.get("description", "")).contains("applied as a Bonus Action")):
		return "bonus" if ed == "2024" else "action"
	var txt := RegEx.create_from_string("<[^>]+>").sub(str(it.get("description", "")), " ", true)
	if RegEx.create_from_string(ACT_WORDS).search(txt) != null:
		return "action"
	if RegEx.create_from_string(BONUS_WORDS).search(txt) != null:
		return "bonus"
	if RegEx.create_from_string(REACT_WORDS).search(txt) != null:
		return "reaction"
	return ""

# What a Net, oil or Alchemist's Fire does once it hits (2024: once its save fails), for the DM's device to put on
# (ui/hit_card.gd; Burning's damage comes as each of its turns starts, core/turn_due.gd):
# {} for the rest, whose damage says it all.
static func on_hit(key: String, y24: bool) -> Dictionary:
	if key == "net":
		return {"cond": ["Restrained"], "cond_note": "Free with a DC 10 STR %s (an action, its own or a friend's beside it), or %s" % ["(Athletics) check" if y24 else "check", "when the net is destroyed (AC 10, 5 HP)" if y24 else "5 slashing damage to the net (AC 10)"]}
	if key == "alchemist's fire":
		return {"mastery": {"p": "Burn", "ed": "2024" if y24 else "2014"}}
	return {"mastery": {"p": "Oil"}} if key == "oil" else {}

# ---------- poison on a weapon ----------
# Basic Poison: "coat one slashing or piercing weapon or up to three pieces of ammunition", for 1 minute.
#   2014: "A creature hit by the poisoned weapon or ammunition must make a DC 10 Constitution saving throw or take
#     1d4 poison damage", each hit; 2024: "takes an extra 1d4 Poison damage", no save, "until its damage is dealt".
# An injury poison (core/srd_items.gd POISONS): on a weapon or one piece of ammunition, "potent until delivered
# through a wound", with its own save. Its words are read from the item. {} for anything else.
#   {name, dice, dc (0: no save), half, cond, once (gone when delivered), rounds (0: no end), shots, does}
static func poison_of(ch: Dictionary, it: Dictionary) -> Dictionary:
	var n := str(it.get("name", "")).strip_edges().to_lower()
	if n.begins_with("poison, basic") or n.begins_with("basic poison"):
		if Edition.of(ch) == "2024":
			return {"name": "Basic Poison", "dice": "1d4", "dc": 0, "half": false, "cond": "", "once": true, "rounds": 10, "shots": 3, "does": "1d4 more poison damage, once"}
		return {"name": "Basic Poison", "dice": "1d4", "dc": 10, "half": false, "cond": "", "once": false, "rounds": 10, "shots": 3, "does": "a DC 10 CON save, or 1d4 poison damage"}
	var txt := str(it.get("description", ""))
	var dc := RegEx.create_from_string("DC (\\d+) Constitution").search(txt)
	if dc == null or not txt.contains("Injury poison"):
		return {}
	var dice := RegEx.create_from_string("\\((\\d+d\\d+)\\) [Pp]oison damage").search(txt)
	var cond: String = "Poisoned" if RegEx.create_from_string("(?i)become poisoned|be poisoned|poisoned condition").search(txt) != null else ""
	var half: bool = txt.contains("half as much")
	return {"name": str(it.name), "dice": dice.get_string(1) if dice != null else "", "dc": int(dc.get_string(1)), "half": half, "cond": cond, "once": true, "rounds": 0, "shots": 1,
		"sleep": RegEx.create_from_string("by 5 or more").search(txt) != null,
		"does": "a DC %s CON save, or %s%s" % [dc.get_string(1), " and ".join([(dice.get_string(1) + " poison damage") if dice != null else "", "Poisoned for an hour" if cond != "" else ""].filter(func(x): return x != "")), " (half on a success)" if half else ""]}

# The weapons in hand it can go on, by their attack's name.
static func coatable(ch: Dictionary) -> Array:
	var out := []
	for a in Rules.compute(ch).get("attacks", []):
		if str(a.get("kind", "")) == "weapon" and str(a.get("damage", "")).get_slice(" ", 1).to_lower() in ["piercing", "slashing"] and not (str(a.name) in out):
			out.append(str(a.name))
	return out

# On it now, in play beside the potions (core/item_play.gd, kind "coat", its words its own); one dose a weapon.
static func coat(ch: Dictionary, p: Dictionary, on: String, fight_id := "", round := 0) -> Dictionary:
	var shots := 0
	for a in Rules.compute(ch).get("attacks", []):
		if str(a.get("name", "")) == on and str(a.get("notes", "")).contains("Ammunition"):
			shots = int(p.shots)
	var r := {"key": "coat:" + on, "kind": "coat", "id": "", "name": "%s: %s" % [on, p.name], "fam": "coat", "on": on, "p": p, "shots": shots, "at": int(Time.get_unix_time_from_system()),
		"fight": fight_id if int(p.rounds) > 0 else "", "round": round, "rounds": int(p.rounds), "hours": 0.0,
		"e": {"state": "poisoned", "text": "%s on your %s%s. A hit with it: %s." % [p.name, on, (" (%d shots)" % shots if shots > 1 else " (one shot)") if shots else "", p.does]}}
	ItemPlay._put(ch, ItemPlay.all_on(ch).filter(func(x): return str(x.get("key", "")) != str(r.key)) + [r])
	return r

# The poison on what this attack is made with ("Dagger (off-hand)" is the Dagger), {} for none.
static func coat_on(ch: Dictionary, attack: String) -> Dictionary:
	for r in ItemPlay.records(ch):
		if str(r.get("kind", "")) == "coat" and str(r.get("on", "")) == attack.trim_suffix(" (off-hand)").trim_suffix(" (Cleave)"):
			return r
	return {}

# A coated piece of ammunition is shot, hit or miss.
static func coat_shot(ch: Dictionary, attack: String) -> void:
	var r := coat_on(ch, attack)
	if int(r.get("shots", 0)) <= 0:
		return
	r.shots = int(r.shots) - 1
	if int(r.shots) <= 0:
		ItemPlay.end(ch, str(r.key))

# ---------- a light that burns down ----------
# Both years: a torch and a candle burn for 1 hour, a lamp or lantern 6 hours on a flask of oil (2024: put out and
# lit again "until it has burned for a total of 6 hours"). Only by the DM's game clock (core/clock.gd): what burns is
# in play beside the potions (kind "light"); what's put out keeps its seconds burnt on the item.

const BURNS := {"torch": 3600, "candle": 3600, "lamp": 6 * 3600, "lantern": 6 * 3600, "hood": 6 * 3600, "invocation": 4 * 3600}  # (a Candle of Invocation, both years)

# What light k burns: the torch or candle itself (its name on the sheet), for a lamp a flask of oil, a started one
# first. {} for none.
static func fuel(ch: Dictionary, k: String, name: String) -> Dictionary:
	var out := {}
	for it in U.ag(ch, "items"):
		var n := str(it.get("name", "")).strip_edges()
		var is_it: bool = n.to_lower() == name.to_lower() if k in ["torch", "candle", "invocation"] else (BURNS.has(k) and RegEx.create_from_string("(?i)\\boil\\b(?! of)").search(n) != null)
		if is_it and int(U.num(it.get("quantity", 1))) > 0 and (out.is_empty() or int(U.num(it.get("burnt", 0))) > int(U.num(out.get("burnt", 0)))):
			out = it
	return out

const FLAMES := ["flame", "flame+"]  # a Continual Flame (core/shine.gd): no fuel, no end; covered, not put out

# The Continual Flame on what you hold, uncovered now (its kind), "" for none.
static func flame_of(ch: Dictionary) -> String:
	var fl: Dictionary = U.dg(U.dg(ch, "state"), "flame")
	return str(fl.get("k", "")) if fl.get("on", false) == true and str(fl.get("k", "")) in FLAMES else ""

static func cover(ch: Dictionary) -> void:
	if flame_of(ch) != "":
		ch.state.flame["on"] = false

# The light burning now (its record), {} for none.
static func light_of(ch: Dictionary) -> Dictionary:
	for r in ItemPlay.records(ch):
		if str(r.get("kind", "")) == "light":
			return r
	return {}

static func light_on(ch: Dictionary, k: String, name: String) -> void:
	load("res://core/shine.gd").forget(ch, k)
	light_off(ch)
	if k in FLAMES:
		ItemPlay._st(ch)["flame"] = {"k": k, "on": true}
		return
	if k == "light":  # the cantrip: an hour, by the clock as a torch; cast again, the one elsewhere ends
		load("res://core/shine.gd").end_light(ch)
		ItemPlay._put(ch, ItemPlay.all_on(ch) + [{"key": "light:%x" % randi(), "kind": "light", "id": "", "name": "Light", "fam": "light", "k": k,
			"at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 1, "e": {"text": "It shines from something you hold."}}])
		return
	var it := fuel(ch, k, name)
	if it.is_empty():
		return
	var left := maxi(60, int(BURNS[k]) - int(U.num(it.get("burnt", 0))))
	ItemPlay._put(ch, ItemPlay.all_on(ch) + [{"key": "light:%x" % randi(), "kind": "light", "id": str(it.get("id", "")), "name": name, "fam": "light", "k": k,
		"at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": left / 3600.0, "e": {"text": "Burning."}}])

# Put out: what it burnt stays on its torch or its oil.
static func light_off(ch: Dictionary) -> void:
	var r := light_of(ch)
	if r.is_empty():
		return
	var it = load("res://core/play.gd").item(ch, str(r.id))
	if it is Dictionary and Clock.holds(ch, "item:" + str(r.key)):
		it["burnt"] = int(BURNS[r.k]) - Clock.left_of(ch, "item:" + str(r.key), Clock.item_secs(r))
	ItemPlay.end(ch, str(r.key))

# Its time is up (core/play.gd time_up): that torch, or that flask of oil, is gone. back: the DM took the time back.
static func burnt_out(ch: Dictionary, r: Dictionary, back := false) -> void:
	var it = load("res://core/play.gd").item(ch, str(r.get("id", "")))
	if it is Dictionary:
		it["quantity"] = maxi(0, int(U.num(it.get("quantity", 1))) + (1 if back else -1))
		it["burnt"] = int(BURNS[r.k]) - Clock.item_secs(r) if back else 0

# A 2014 throw as an attack row for the sheet's own attack roll (ui/sheet.gd rail_attack): DEX, no
# proficiency (an improvised weapon), or the sheet's Net row when it has one. Ranged: an enemy beside you
# gives disadvantage, as with a bow; so does a Net past its 5 ft.
static func attack_of(ch: Dictionary, e: Dictionary) -> Dictionary:
	var c: Dictionary = Rules.compute(ch)
	var hit := int(c.abilities.dex.mod)
	for a in c.get("attacks", []):
		if str(e.gear.key) == "net" and str(a.get("name", "")).to_lower() == "net":
			hit = int(a.toHit)
	return {"name": str(e.gear.name), "kind": "weapon", "toHit": hit, "damage": str(e.gear.dmg), "ranged": true, "ab": "dex",
		"notes": "Range (5/15)" if str(e.gear.key) == "net" else "Range (%d)" % int(e.gear.ft)}
