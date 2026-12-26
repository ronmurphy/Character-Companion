# Monsters' and players' ammunition, when the DM counts it (Gabe and Ann, 2026-12-19: "tracking ammo is a definite
# option the DM should have"; the user's pick B of mockups/shots/app/tracker-attacks-options.jpg, its
# common pieces). Off by default (Settings → "Count monsters' ammo"). A bow's arrows, a crossbow's
# bolts, a sling's bullets, a blowgun's needles, a pistol's bullets, and a thrown weapon itself (a
# javelin thrown, not stabbed): one a shot, on the monster's token ("ammo": {"arrows": 17}). The first
# shot asks how many (10, 20, 40), unless its 2024 gear line says ("Javelins (6)"). Out: "Out of
# arrows", Roll anyway. After the fight, half of what was spent can be picked up (the rules: "you can
# recover half your expended ammunition"), for the loot.
extends RefCounted

const ASK := [10, 20, 40]

# The ammunition weapons by a word in the attack's name, and what they shoot ("crossbow" before
# "bow": the first word found wins).
const SHOOTS := [["crossbow", "bolts"], ["longbow", "arrows"], ["shortbow", "arrows"], ["bow", "arrows"], ["sling", "sling bullets"],
	["blowgun", "needles"], ["pistol", "bullets"], ["musket", "bullets"]]
# Thrown weapons: the weapon itself goes (counted only when it's thrown, out of reach).
const THROWN := [["javelin", "javelins"], ["light hammer", "light hammers"], ["handaxe", "handaxes"], ["dagger", "daggers"],
	["spear", "spears"], ["dart", "darts"], ["trident", "tridents"]]

# One of the table's rules (core/table_net.gd house "ammo", the DM's table menu), so the players'
# phones hear it too (the user, 2026-12-19: the counter "needs to also count for the players if the
# DM has the option enabled"). Away from a table: this device's own saved rule.
static func on() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var net = tree.root.get_node_or_null("TableNet") if tree != null else null
	if net != null:
		return str(net.house_rule("ammo")) == "on"
	return load("res://core/table_net.gd").saved_house_rule("ammo") == "on"

# What an attack uses up ("arrows", "javelins"), "" for none. thrown: the attack is "melee or
# thrown" (ui/dm_card.gd attack_kind): only its thrown weapons count, and only when thrown.
static func kind_of(a: Dictionary) -> String:
	var n := str(a.get("name", "")).to_lower()
	for p in THROWN:
		if p[0] in n:
			return p[1]
	for p in SHOOTS:
		if p[0] in n:
			return p[1]
	return ""

static func is_thrown(kind: String) -> bool:
	return THROWN.any(func(p): return p[1] == kind)

# How many its gear line gives ("Javelins (6)" → 6 javelins; "Light Crossbow" → none said: -1).
static func gear_count(st: Dictionary, kind: String) -> int:
	var g := str(st.get("gear", "")).to_lower()
	if g == "" or kind == "":
		return -1
	var m := RegEx.create_from_string("%ss?\\s*\\((\\d+)\\)" % kind.trim_suffix("s")).search(g)
	return int(m.get_string(1)) if m != null else -1

# How many it has left, -1 when nobody said yet (its gear line fills it the first time).
static func left(tk: Dictionary, st: Dictionary, kind: String) -> int:
	var have = tk.get("ammo")
	if have is Dictionary and have.has(kind):
		return int(have[kind])
	var g := gear_count(st, kind)
	if g >= 0:
		set_count(tk, kind, g)
	return g

static func set_count(tk: Dictionary, kind: String, n: int) -> void:
	if not (tk.get("ammo") is Dictionary):
		tk["ammo"] = {}
	tk.ammo[kind] = maxi(0, n)

# One shot: one fewer (not below none), and one spent, for picking up after the fight.
static func spend(tk: Dictionary, st: Dictionary, kind: String) -> void:
	var n := left(tk, st, kind)
	if n <= 0:
		return
	set_count(tk, kind, n - 1)
	if not (tk.get("ammo_spent") is Dictionary):
		tk["ammo_spent"] = {}
	tk.ammo_spent[kind] = int(tk.ammo_spent.get(kind, 0)) + 1

# A shot taken back (the DM's − on a re-roll): one more, one fewer spent.
static func unspend(tk: Dictionary, kind: String) -> void:
	if not (tk.get("ammo") is Dictionary) or not tk.ammo.has(kind):
		return
	tk.ammo[kind] = int(tk.ammo[kind]) + 1
	if tk.get("ammo_spent") is Dictionary and int(tk.ammo_spent.get(kind, 0)) > 0:
		tk.ammo_spent[kind] = int(tk.ammo_spent[kind]) - 1

# After the fight: half of every token's spent ammunition, rounded down, by kind ({"arrows": 3}),
# and the spent counts cleared. Its own ammo left stays on the token (with it, for the loot).
static func pick_up(tokens: Array) -> Dictionary:
	var out := {}
	for tk in tokens:
		if not (tk is Dictionary) or not (tk.get("ammo_spent") is Dictionary):
			continue
		for k in tk.ammo_spent:
			var half := int(tk.ammo_spent[k]) / 2
			if half > 0:
				out[k] = int(out.get(k, 0)) + half
		tk.erase("ammo_spent")
	return out

# "17 arrows", "1 javelin", "arrows: how many?".
static func words(n: int, kind: String) -> String:
	if n < 0:
		return "%s: how many?" % kind
	return "%d %s" % [n, kind.trim_suffix("s") if n == 1 else kind]

# ---------- a player's own (their Gear) ----------
# A player's bow takes its arrows from their Gear: an "Arrows" item's quantity, or a bundle's
# ("Arrows (20)" ×2 is 40). Only the plain ones: magic arrows are shot on purpose, so they aren't
# taken by an ordinary shot. A thrown dagger or javelin isn't counted for a player (it would leave
# the sheet's attacks until picked up).
const PLAIN := {"arrows": ["arrows", "arrow"], "bolts": ["crossbow bolts", "crossbow bolt", "bolts", "bolt"],
	"sling bullets": ["sling bullets", "sling bullet", "bullets, sling"], "needles": ["blowgun needles", "blowgun needle", "needles"],
	"bullets": ["firearm bullets", "firearm bullet", "bullets, firearm", "bullets"]}
# What a new stack in Gear is called, and weighs each (the free rules: 20 arrows 1 lb, 20 bolts or
# sling bullets 1.5 lb, 50 needles 1 lb, 10 firearm bullets 2 lb).
const NEW := {"arrows": ["Arrows", 0.05], "bolts": ["Crossbow Bolts", 0.075], "sling bullets": ["Sling Bullets", 0.075],
	"needles": ["Blowgun Needles", 0.02], "bullets": ["Firearm Bullets", 0.2]}

# What a player's attack shoots ("arrows"), "" for one that isn't an Ammunition weapon.
static func player_kind(a: Dictionary) -> String:
	if str(a.get("kind", "")) != "weapon" or not str(a.get("notes", "")).contains("Ammunition"):
		return ""
	return shoots(str(a.get("name", "")))

# By the weapon's name: "Longbow, +1" shoots arrows.
static func shoots(name: String) -> String:
	for p in SHOOTS:
		if p[0] in name.to_lower():
			return p[1]
	return ""

# How many one item holds a piece: "Arrows (20)" 20, "Arrows" 1.
static func bundle(it: Dictionary) -> int:
	var m := RegEx.create_from_string("\\((\\d+)\\)\\s*$").search(str(it.get("name", "")))
	return maxi(1, int(m.get_string(1))) if m != null else 1

static func _plain(it: Dictionary, kind: String) -> bool:
	if it.get("magic", false) == true:
		return false
	var n := RegEx.create_from_string("\\s*\\(\\d+\\)\\s*$").sub(str(it.get("name", "")).to_lower(), "").strip_edges()
	return n in PLAIN.get(kind, [])

static func _stacks(ch: Dictionary, kind: String) -> Array:
	var out := []
	for it in ch.get("items", []) if ch.get("items") is Array else []:
		if it is Dictionary and _plain(it, kind):
			out.append(it)
	return out

# How many the player has in Gear, -1 when Gear has none of that kind at all (asked on the first shot).
static func have(ch: Dictionary, kind: String) -> int:
	var st := _stacks(ch, kind)
	if st.is_empty():
		return -1
	var n := 0
	for it in st:
		n += maxi(0, int(it.get("quantity", 0))) * bundle(it)
	return n

# A new stack in Gear (the first shot's "how many?").
static func add_stack(ch: Dictionary, kind: String, n: int) -> void:
	var nw: Array = NEW.get(kind, [kind.capitalize(), 0.05])
	load("res://core/play.gd").add_item(ch, {"name": nw[0], "quantity": n, "weight": nw[1], "type": "Ammunition"})

# One shot: one fewer in Gear, and one spent (half picked up after the fight). A bundle opened
# ("Arrows (20)" ×1) becomes a loose stack ("Arrows" 19), its own item: a refresh from D&D Beyond
# keeps the bundle's quantity (now one fewer), not a new name.
static func use_one(ch: Dictionary, kind: String) -> int:
	var order := _stacks(ch, kind)
	order.sort_custom(func(x, y): return bundle(x) < bundle(y))  # loose arrows before a bundle is opened
	for it in order:
		var q := int(it.get("quantity", 0))
		if q <= 0:
			continue
		var b := bundle(it)
		if b == 1:
			it["quantity"] = q - 1
		else:
			it["quantity"] = q - 1
			var loose := _stacks(ch, kind).filter(func(x): return bundle(x) == 1)
			if loose.is_empty():
				add_stack(ch, kind, b - 1)
			else:
				loose[0]["quantity"] = int(loose[0].get("quantity", 0)) + b - 1
		var st: Dictionary = load("res://core/play.gd")._state(ch)
		if not (st.get("ammoSpent") is Dictionary):
			st["ammoSpent"] = {}
		st.ammoSpent[kind] = int(st.ammoSpent.get(kind, 0)) + 1
		return have(ch, kind)
	return have(ch, kind)

# After the fight: half of what the player shot, rounded down, back in Gear, and the spent counts
# cleared. {"arrows": [back, shot]}.
static func pick_up_mine(ch: Dictionary) -> Dictionary:
	var st: Dictionary = load("res://core/play.gd")._state(ch)
	var spent = st.get("ammoSpent")
	st.erase("ammoSpent")
	var out := {}
	if not (spent is Dictionary):
		return out
	for k in spent:
		var half := int(spent[k]) / 2
		if half <= 0:
			continue
		var loose := _stacks(ch, k).filter(func(x): return bundle(x) == 1)
		if loose.is_empty():
			add_stack(ch, k, half)
		else:
			loose[0]["quantity"] = int(loose[0].get("quantity", 0)) + half
		out[k] = [half, int(spent[k])]
	return out

# For an attack's row: "19 arrows", "Out of arrows", "no arrows in Gear"; "" when not counted.
static func mine_words(ch: Dictionary, a: Dictionary) -> String:
	var k := player_kind(a) if on() else ""
	if k == "":
		return ""
	if a.has("ammo"):
		return ""  # a magic one: the row under it says how many (ui/sheet.gd _ammo_row)
	var n := have(ch, k)
	return ("no %s in Gear" % k) if n < 0 else (("Out of %s" % k) if n == 0 else words(n, k))

# ---------- magic ammunition, picked before the shot (the user's pick A, 2026-12-25: a row under the bow, and it stays
# picked: mockups/shots/app/srd-7-14-options-spend-on-hit.jpg) ----------
# Both years, "+1" to "+3": "You have a bonus to attack and damage rolls made with this piece of magic ammunition … Once it
# hits a target, the ammunition is no longer magical." It adds to a magic bow's own.
# Slaying (2014's arrow, 2024's ammunition): a creature of its kind that "takes damage from the ammunition" makes a DC 17
# CON save, "taking an extra 6d10" piercing (2014) or Force (2024) "damage on a failed save or half as much" on a made one;
# after that "the ammunition becomes nonmagical".
# Each one shot goes off its count, whether the DM counts ammunition or not. The pick is by what the bow shoots:
# state.ammoPick {"arrows": the item's id}.
const SLAY := {"dc": 17, "dice": "6d10"}
const KINDS := {"arrow": "arrows", "crossbow bolt": "bolts", "bolt": "bolts", "sling bullet": "sling bullets", "blowgun needle": "needles", "needle": "needles", "firearm bullet": "bullets",
	"bullet": "", "ammunition": "", "ammo": ""}
const FOES := ["aberration", "beast", "celestial", "construct", "dragon", "elemental", "fey", "fiend", "giant", "humanoid", "monstrosity", "ooze", "plant", "undead"]

# What makes this item magic ammunition: {} for anything else, or {kind (what it is: "arrows"; "" for any), plus, slay (its
# kind of creature, "?" when its name doesn't say), t (its button), name}.
static func magic_of(it: Dictionary) -> Dictionary:
	var name := str(it.get("name", "")).strip_edges()
	var n := RegEx.create_from_string("\\s*\\(\\d+\\)\\s*$").sub(name.to_lower(), "")
	if it.get("armor") is Dictionary or it.get("weapon") is Dictionary:
		return {}
	var m := RegEx.create_from_string("^(?:\\+(\\d) )?(?:(walloping|unbreakable|magic) )?(arrow|crossbow bolt|bolt|sling bullet|firearm bullet|bullet|blowgun needle|needle|ammunition|ammo)s?(?:$|,| of | \\(|: | \\+)(.*)$").search(n)
	if m == null:
		return {}
	var rest := m.get_string(4)
	var plus := m.get_string(1).to_int()
	if plus == 0:
		var p := RegEx.create_from_string("\\+(\\d)").search(n)
		plus = p.get_string(1).to_int() if p != null else 0
	var slay := ""
	if n.contains("slaying"):
		slay = "?"
		for f in FOES:
			if RegEx.create_from_string("\\b(?:%s|%s)\\b" % [f, f.trim_suffix("y") + "ies" if f == "monstrosity" else f + "s"]).search(n) != null:
				slay = f
	if plus <= 0 and slay == "" and it.get("magic", false) != true:
		return {}
	var kind := str(KINDS[m.get_string(3)])
	if kind == "":  # "Ammunition, +1 (Arrow)"
		for k in KINDS:
			if KINDS[k] != "" and RegEx.create_from_string("\\b%ss?\\b" % k).search(rest) != null:
				kind = KINDS[k]
	var t := "+%d" % plus if plus > 0 else (("Slaying" if slay == "?" else "%s Slaying" % slay.capitalize()) if slay != "" else name)
	return {"kind": kind, "plus": plus, "slay": slay, "t": t, "name": name}

# The magic ones in Gear this can shoot, with some left: [{id, n, and magic_of's}].
static func magics(ch: Dictionary, kind: String) -> Array:
	var out := []
	for it in ch.get("items", []) if kind != "" and ch.get("items") is Array else []:
		if not (it is Dictionary) or int(it.get("quantity", 0) if it.get("quantity", 0) != null else 0) <= 0:
			continue
		var m := magic_of(it)
		if not m.is_empty() and str(m.kind) in ["", kind]:
			out.append(m.merged({"id": str(it.get("id", "")), "n": int(it.quantity) * bundle(it)}))
	return out

# The one picked for this kind of bow, {} for plain ones (it's the last of its stack that was shot, too).
static func picked(ch: Dictionary, kind: String) -> Dictionary:
	var st = ch.get("state")
	var p = (st as Dictionary).get("ammoPick") if st is Dictionary else null
	if not (p is Dictionary) or str(p.get(kind, "")) == "":
		return {}
	for m in magics(ch, kind):
		if str(m.id) == str(p[kind]):
			return m
	return {}

static func pick(ch: Dictionary, kind: String, id: String) -> void:
	var st: Dictionary = load("res://core/play.gd")._state(ch)
	if not (st.get("ammoPick") is Dictionary):
		st["ammoPick"] = {}
	st.ammoPick[kind] = id

# One of these shot: how many are left. Found again after the fight as any other, but plain (_plain): it's spent.
static func use_magic(ch: Dictionary, id: String, kind: String) -> int:
	for it in ch.get("items", []) if ch.get("items") is Array else []:
		if not (it is Dictionary) or str(it.get("id", "")) != id or int(it.get("quantity", 0)) <= 0:
			continue
		var b := bundle(it)
		var left := int(it.quantity) * b - 1
		it["quantity"] = int(it.quantity) - 1
		if b > 1:  # "Arrows, +1 (10)", opened: the rest are a loose stack of their own (as use_one), and the pick goes with them
			var loose := {}
			var nm := RegEx.create_from_string("\\s*\\(\\d+\\)\\s*$").sub(str(it.name), "")
			for x in ch.items:
				if x is Dictionary and str(x.get("name", "")) == nm and int(x.get("quantity", 0)) >= 0:
					loose = x
			if loose.is_empty():
				var Play = load("res://core/play.gd")
				Play.add_item(ch, {"name": nm, "quantity": b - 1, "weight": 0.05, "type": "Ammunition", "magic": true, "rarity": it.get("rarity"), "description": it.get("description", "")})
				loose = ch.items[-1]
			else:
				loose["quantity"] = int(loose.quantity) + b - 1
			pick(ch, kind, str(loose.id))
		if on():
			var st: Dictionary = load("res://core/play.gd")._state(ch)
			if not (st.get("ammoSpent") is Dictionary):
				st["ammoSpent"] = {}
			st.ammoSpent[kind] = int(st.ammoSpent.get(kind, 0)) + 1
		return left
	return 0

# "a dragon", for a slaying one's question and the DM's card.
static func a_foe(slay: String) -> String:
	return "the kind it slays" if not (slay in FOES) else ("an " if slay[0] in "aeou" else "a ") + slay

# "with a +1 arrow", for the bow's line.
static func with_words(m: Dictionary, kind: String) -> String:
	var one := kind.trim_suffix("s")
	return "with a +%d %s" % [int(m.plus), one] if int(m.plus) > 0 else ("with %s" % str(m.name) if str(m.slay) == "" else "with %s %s of %s" % ["an" if one[0] in "aeiou" else "a", one, str(m.t)])
