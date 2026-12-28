# A paladin's Channel Divinity (SRD section 5; the user's pick A, 2026-12-25: mockups/shots/app/srd-4-6-options-
# paladin-channel.jpg): the cleric's window (ui/channel.gd, core/channel.gd menu) with a paladin's uses in it.
#   Sacred Weapon    Devotion's: CHA (at least +1) on one weapon's attack rolls. 2014: an action, 1 minute, any
#     weapon you hold, which counts as magical; over if you fall unconscious. 2024: "when you take the Attack
#     action", 10 minutes "or until you use this feature again", a melee weapon, and "each time you hit with it,
#     you cause it to deal its normal damage type or Radiant damage". Both: over once you don't carry it.
#   Turn the Unholy  2014's Devotion: a cleric's Turn Undead for fiends too, with nothing destroyed.
#   Abjure Foes      2024, level 9: up to CHA (at least one) creatures you can see within 60 ft: a WIS save, or
#     Frightened for a minute or until they take damage; meanwhile "only one of the following on its turns: move,
#     take an action, or take a Bonus Action".
#   Divine Sense     where the celestials, fiends and undead within 60 ft are, and which they are. 2024: a use of
#     Channel Divinity and a bonus action, for 10 minutes or until you're Incapacitated. 2014: an action, 1 + CHA
#     times a long rest (a counter of its own), until the end of your next turn, not behind total cover.
#     Only the DM knows all of that: the player's device asks by a note (core/table_net.gd send_note), whose
#     words any version of the DM's app shows; this one's puts the answer on a card (ui/sense_card.gd).
# Sacred Weapon and 2024's Divine Sense are kept with the items in play, kind "feature" (core/item_play.gd), so
# Status, the clock, a rest and the end of a fight know them.
extends RefCounted

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const ItemPlay := preload("res://core/item_play.gd")
const ItemRules := preload("res://core/item_rules.gd")
const Monsters := preload("res://core/monsters.gd")
const TargetPick := preload("res://ui/target_pick.gd")

const SACRED := "Sacred Weapon"
const UNHOLY := "Turn the Unholy"
const ABJURE := "Abjure Foes"
const SENSE := "Divine Sense"
const ALL := [SACRED, UNHOLY, ABJURE, SENSE]
const FAR := 60  # Abjure Foes and Divine Sense

static func level(ch: Dictionary) -> int:
	return Effects.class_level(ch, "Paladin")

static func _has(ch: Dictionary, what: String) -> bool:
	return U.ag(ch, "features").any(func(f): return f is Dictionary and str(f.get("name", "")).strip_edges().trim_suffix(".").ends_with(what))

# The counter a use comes from ({} without one): the paladin's own "Channel Divinity (Paladin)" (2024, beside a
# cleric's), else the one there is; 2014's Divine Sense has its own.
static func pool(ch: Dictionary, what := "") -> Dictionary:
	var own: bool = what == SENSE and not Edition.is_2024(ch)
	if level(ch) < (1 if own else 3):
		return {}
	var got := {}
	for tr in Play.trackers(ch):
		var n := str(tr.name).strip_edges()
		if str(tr.kind) != "resource" or int(tr.max) <= 0 or not n.begins_with(SENSE if own else "Channel Divinity"):
			continue
		if own or n.contains("(Paladin)"):
			return tr
		if got.is_empty():
			got = tr
	return got

# What this paladin can do with a use of Channel Divinity, in the window's order.
static func options(ch: Dictionary) -> Array:
	if pool(ch).is_empty():
		return []
	var y24 := Edition.is_2024(ch)
	var out := []
	if _has(ch, SACRED):
		out.append(SACRED)
	if y24 and (level(ch) >= 9 or _has(ch, ABJURE)):
		out.append(ABJURE)
	if not y24 and _has(ch, UNHOLY):
		out.append(UNHOLY)
	if y24:
		out.append(SENSE)
	return out

# What of the turn it takes, as core/table_net.gd act_block names it. "attack": part of the Attack action.
static func turn_of(ch: Dictionary, what: String) -> String:
	if Edition.is_2024(ch):
		return {SACRED: "attack", SENSE: "bonus"}.get(what, "action")
	return "action"

static func dc(ch: Dictionary) -> int:
	var c := Rules.compute(ch)
	for x in c.get("casting", []):
		if x is Dictionary and str(x.get("className", "")).begins_with("Paladin"):
			return int(x.dc)
	return 8 + int(c.get("profBonus", 2)) + int(c.abilities.cha.mod)

# The Charisma modifier, at least 1: Sacred Weapon's bonus, and how many Abjure Foes reaches.
static func cha(ch: Dictionary) -> int:
	return maxi(1, int(Rules.compute(ch).abilities.cha.mod))

# ---------- Sacred Weapon ----------

# The weapons it can go on: [{id, name}]. Those equipped; 2024 a melee one.
static func weapons(ch: Dictionary) -> Array:
	var out := []
	for it in U.ag(ch, "items"):
		if not (it is Dictionary and U.truthy(it.get("equipped")) and it.get("weapon") is Dictionary) or str(it.get("id", "")) == "":
			continue
		if Edition.is_2024(ch) and str(ItemRules.weapon_of(it).get("attack", "")) == "ranged":
			continue
		out.append({"id": str(it.id), "name": str(it.get("name", "Weapon"))})
	return out

# It's on this weapon now; its record's key. The one it was on goes out (2024: "until you use this feature again").
static func light(ch: Dictionary, id: String, fight_id := "", round := 0) -> String:
	var it = Play.item(ch, id)
	if not (it is Dictionary):
		return ""
	var y24 := Edition.is_2024(ch)
	var r := _record(SACRED, {"id": id, "weapon": str(it.get("name", "Weapon"))})
	if y24:
		r["hours"] = 0.17
	else:
		r.merge({"rounds": 10, "fight": fight_id, "round": maxi(0, round)})
	ItemPlay._put(ch, ItemPlay.all_on(ch).filter(func(x): return not (_is(x, SACRED) and (y24 or str(x.get("id", "")) == id))) + [r])
	return str(r.key)

static func _record(what: String, more := {}) -> Dictionary:
	return {"key": "cd:%s:%d" % [what, Time.get_ticks_usec()], "kind": "feature", "name": what, "fam": what, "at": int(Time.get_unix_time_from_system())}.merged(more)

static func _is(r: Dictionary, what: String) -> bool:
	return str(r.get("kind", "")) == "feature" and str(r.get("name", "")) == what

# What a record is (core/item_play.gd entry_of). out: the condition that ends it, "Incapacitated" by any that has it.
# (Nothing worked out from the sheet here: the sheet asks this while it's worked out itself. The words are text's.)
static func entry(ch: Dictionary, r: Dictionary) -> Dictionary:
	return {"out": "" if Edition.is_2024(ch) else "Unconscious"} if _is(r, SACRED) else {"out": "Incapacitated"}

static func text(ch: Dictionary, r: Dictionary) -> String:
	if not _is(r, SACRED):
		return "You know where any celestial, fiend or undead within 60 ft of you is, and which of the three it is; and any place or object consecrated or desecrated. It ends if you're Incapacitated."
	return "Your %s: %s on its attack rolls (your Charisma), and it sheds bright light 20 ft, dim light 20 ft more. %s" % [str(r.get("weapon", "weapon")), U.signed(cha(ch)),
		"Each hit with it can deal radiant damage in place of its own: the app asks. It ends if you light another, or don't carry it any more." if Edition.is_2024(ch) \
		else "It counts as magical. It ends if you fall unconscious, or don't carry it any more."]

# ---------- Abjure Foes ----------

# Those this player may pick: [{id, name, ft}], nearest first (ft -1: not both on the map). Creatures they can see,
# so none the fog, the dark or the DM hides (hides: ui/target_pick.gd hides_of). An NPC too, whatever its mood: both years
# say "creature", and only the DM knows the mood. npc: one that isn't going for the party, so it isn't picked by itself.
static func foes(toks: Array, mine: Dictionary, feet: int, hides := Callable()) -> Array:
	var out := []
	for tk in toks:
		if tk is Dictionary and TargetPick._monster(tk) and str(tk.get("id", "")) != "" and int(tk.get("hp", 1)) > 0 \
				and not (hides.is_valid() and hides.call(str(tk.id))):
			out.append({"id": str(tk.id), "name": str(tk.get("name", "?")), "ft": TargetPick.gap(mine, tk) * feet if not mine.is_empty() else -1, "npc": TargetPick.bystander(toks, tk)})
	out.sort_custom(func(a, b): return a.ft < b.ft)
	return out

# What goes to the DM's device for each: a spell's save with a condition, so an older one knows it too. (cond_only,
# "one of the three", is this version's: core/reminders.gd.)
static func abjure_message(ch: Dictionary, who: String, foe: Dictionary) -> Dictionary:
	return {"who": who, "attack": ABJURE, "to": str(foe.name), "to_id": str(foe.id), "dmg": 0, "type": "", "crit": false, "magic": true, "nofx": true, "ed": Edition.of(ch), "rolls": [],
		"save": true, "save_ab": "wis", "dc": dc(ch), "half": false, "cond": ["Frightened"], "cond_left": 10, "cond_wake": true, "cond_only": true,
		"cond_note": "Frightened, its turn is one of: move, an action, a bonus action"}

# ---------- Divine Sense ----------

const ASKS := "Divine Sense: which celestials, fiends and undead are within 60 ft of me"
const COVER := " (not behind total cover)"

# 2024's lasts: its record's key. ("" by the 2014 rules: until the end of your next turn, told once.)
static func sense(ch: Dictionary) -> String:
	if not Edition.is_2024(ch):
		return ""
	var r := _record(SENSE, {"hours": 0.17})
	ItemPlay._put(ch, ItemPlay.all_on(ch).filter(func(x): return not _is(x, SENSE)) + [r])
	return str(r.key)

static func question(ch: Dictionary) -> String:
	return ASKS + ("" if Edition.is_2024(ch) else COVER) + "?"

# Whether a note is that question.
static func asked(text: String) -> bool:
	return text.begins_with(ASKS)

const KINDS := ["celestial", "fiend", "undead"]

static func kind_of(tk: Dictionary) -> String:
	var ty := str(Monsters.of(tk).get("type", "")).to_lower()
	for k in KINDS:
		if ty.contains(k):
			return k
	return ""

# The DM's device: what's there, nearest first: [{id, name, kind, ft, way ("north-east", "" beside them), wall}].
# wall: a wall or a shut door is between (2014's total cover).
static func sensed(toks: Array, mine: Dictionary, feet: int, walls := []) -> Array:
	var out := []
	for tk in toks:
		if not (tk is Dictionary) or mine.is_empty() or not TargetPick._monster(tk) or int(tk.get("hp", 1)) <= 0:
			continue
		var k := kind_of(tk)
		var ft: int = TargetPick.gap(mine, tk) * feet
		if k != "" and ft <= FAR:
			out.append({"id": str(tk.get("id", "")), "name": str(tk.get("name", "?")), "kind": k, "ft": ft, "way": way(mine, tk), "wall": TargetPick.walled(walls, mine, tk, true)})
	out.sort_custom(func(a, b): return a.ft < b.ft)
	return out

const WAYS := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]

# Which way one token is from another, the map's top being north.
static func way(a: Dictionary, b: Dictionary) -> String:
	var mid := func(x: Dictionary) -> Vector2: return Vector2(float(x.get("c", 0)), float(x.get("r", 0))) + Vector2.ONE * TargetPick._span(x) / 2.0
	var d: Vector2 = mid.call(b) - mid.call(a)
	return "" if d.length() < 0.01 else WAYS[posmod(roundi(d.angle() / (PI / 4.0)), 8)]

# What the DM's device tells them. unseen: the ids this player can't see, so only what they are and where ("you know
# its creature type", not who it is).
static func told(found: Array, unseen := {}) -> String:
	if found.is_empty():
		return "Divine Sense: no celestial, fiend or undead within 60 ft."
	return "Divine Sense, within 60 ft:\n" + "\n".join(found.map(func(x):
		var who: String = ("%s %s you can't see" % ["An" if str(x.kind) == "undead" else "A", x.kind]) if unseen.has(str(x.id)) else "%s: %s" % [x.name, x.kind]
		return "%s, %s" % [who, "beside you" if int(x.ft) <= 5 else "%d ft %s" % [int(x.ft), x.way]]))
