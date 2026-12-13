# How an item shows in the Gear tab (the user's idea, 2026-12-13: mockups/shots/app/gear-idea-list-
# user.jpg, "currently just ideas"; my call to build its list while the user was away): its picture
# (art/items, the user's item sheet), a line of what it is ("Martial Ranged · 1d6 piercing", "Wand ·
# 5/7 charges"), and tags of what it does in play, from the same rules the sheet counts (core/
# item_rules.gd, item_play.gd, item_spells.gd): "Stealth advantage", "+2d6 fire when lit", "Casts
# Fireball", "Heals 2d4+2". By the character's rules year.
extends RefCounted

const U := preload("res://core/util.gd")
const Loot := preload("res://core/loot.gd")
const ItemRules := preload("res://core/item_rules.gd")
const ItemPlay := preload("res://core/item_play.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const SRD := preload("res://core/srd_items.gd")

static var _keys: Array = []  # the pictures' keys, longest first
static var _art := {}  # an item's name → its key ("" none)

static func keys() -> Array:
	if _keys.is_empty():
		for f in DirAccess.get_files_at("res://art/items"):
			var n := str(f).trim_suffix(".remap").trim_suffix(".import")  # an exported build lists its imports
			if n.ends_with(".png") and not (n.trim_suffix(".png") in _keys):
				_keys.append(n.trim_suffix(".png"))
		_keys.sort_custom(func(a, b): return str(a).length() > str(b).length())
	return _keys

# The kinds' own pictures when the item has none of its own.
const BY_TYPE := {"wand": "wand", "scroll": "spell-scroll", "rod": "immovable-rod", "staff": "quarterstaff", "ammunition": "arrows",
	"potion": "potion-of-healing", "ring": "ring-of-jumping"}
const BY_ARMOR := {"light": "leather-armor", "medium": "breastplate", "heavy": "plate-armor", "shield": "shield"}

# Its picture's key in art/items, or "" (then a letter tile).
static func art(it: Dictionary) -> String:
	var name := str(it.get("name", ""))
	if _art.has(name):
		return _art[name]
	var k := Loot.art_of(name)
	if k == "":
		var plain := RegEx.create_from_string(",?\\s*\\+\\d\\b").sub(name, "", true)
		k = Loot.art_of(plain)
		if k == "" and Loot.art_of(plain + " armor") != "":
			k = Loot.art_of(plain + " armor")
		if k == "":
			# The longest picture whose words are in its name: Flame Tongue Longsword → longsword,
			# Potion of Healing (Superior) → potion-of-healing, Vicious Shortbow → shortbow.
			var sl := "-" + Loot.slug(RegEx.create_from_string("[()]").sub(name, " ", true)) + "-"
			for key in keys():
				if sl.contains("-" + str(key) + "-"):
					k = str(key)
					break
		if k == "":
			var w = it.get("weapon")
			if w is Dictionary and str(w.get("baseType", "")) != "":
				k = Loot.art_of(str(w.baseType))
		if k == "":
			var a = it.get("armor")
			if a is Dictionary:
				k = str(BY_ARMOR.get(str(a.get("type", "")), ""))
		if k == "":
			k = str(BY_TYPE.get(str(it.get("type", "")).to_lower(), ""))
	_art[name] = k
	return k

static func texture(it: Dictionary) -> Texture2D:
	return Loot.pic(art(it))

# What it is, in short: "Martial Ranged · 1d6 piercing", "Medium Armor · AC 14 + Dex (max 2)",
# "Wand · 5/7 charges", "Potion · heals 2d4+2", "Wondrous Item · rare".
static func line(it: Dictionary) -> String:
	var bits := []
	var w = ItemRules.weapon_of(it) if it.get("weapon") is Dictionary else null
	var a = it.get("armor")
	var c = it.get("charges")
	if w is Dictionary and not w.is_empty():
		bits.append("%s %s" % [str(w.get("category", "")).capitalize(), "Ranged" if str(w.get("attack", "")) == "ranged" else "Melee"])
		var dmg := "%s %s" % [str(U.orv(w.get("damage"), "")), str(U.orv(w.get("damageType"), "")).to_lower()]
		if dmg.strip_edges() != "":
			bits.append(dmg.strip_edges())
	elif a is Dictionary and not a.is_empty():
		var ty := str(a.get("type", ""))
		if ty == "shield":
			bits.append("Shield · +%d AC" % int(U.num(a.get("ac", 2))))
		else:
			bits.append("%s Armor" % ty.capitalize())
			bits.append("AC %d%s" % [int(U.num(a.get("ac", 10))), {"light": " + Dex", "medium": " + Dex (max 2)"}.get(ty, "")])
	else:
		var ty := str(U.orv(it.get("type"), "")).strip_edges()
		if ty != "":
			bits.append(ty.capitalize() if ty == ty.to_lower() else ty)
	if c is Dictionary and U.num(c.get("max")) > 0:
		bits.append("%d/%d charges" % [int(U.num(c.max)) - int(U.num(c.get("used"))), int(U.num(c.max))])
	else:
		var use: Dictionary = SRD.use_of(it)
		if str(use.get("kind", "")) == "heal":
			bits.append("heals " + str(use.roll))
		elif bits.size() < 2 and str(it.get("rarity", "")) != "" and str(it.get("rarity", "")).to_lower() != "common":
			bits.append(str(it.rarity).to_lower())
	return " · ".join(bits)

# What it does in play, as short tags (at most `most`), for a character playing by `year`.
static func tags(it: Dictionary, year: String, most := 3) -> Array:
	var out := []
	# Its spells (wands, staffs, rings), first: what it's for.
	var se := ItemSpells.entry(ItemSpells.family(str(it.get("name", ""))), year)
	var sp: Array = se.get("spells", [])
	if sp.size():
		out.append("Casts %s%s" % [str(sp[0][0]), (" +%d" % (sp.size() - 1)) if sp.size() > 1 else ""])
	elif ItemSpells.is_scroll(it):
		var sn := ItemSpells.scroll_spell(str(it.get("name", "")), year)
		out.append(("Casts " + sn) if sn != "" else "Its spell: name it")
	# A switch (Flame Tongue, Boots of Speed): what turns it on.
	var sw := ItemPlay.switch_fam(str(it.get("name", "")))
	if sw != "":
		var e := ItemPlay.switch_entry(sw, year)
		var verbs: Array = e.get("verbs", ["Switch on"])
		out.append("%s: %s" % [{"bonus": "Bonus action", "action": "Action"}.get(str(e.get("on", "")), "Free"), str(verbs[0])])
	# A potion that lasts: what it does, in short.
	if ItemPlay.lasts(it):
		out.append(_short(ItemPlay.preview({"meta": {"rules": year}}, it)))
	# Its extra damage on a hit (riders).
	var att := it.duplicate()
	att["attuned"] = true  # what it does once attuned (the diamond says whether it is)
	for r in ItemRules.riders(att, year):
		if str(r.get("dice", "")) == "":
			continue
		var t := "+%s %s" % [str(r.dice), str(r.get("type", ""))]
		if r.get("crit", false):
			t += " on a 20"
		elif (r.get("vs", []) as Array).size():
			t += " vs " + str(r.vs[0])
		elif str(r.get("if", "")).contains("ablaze"):
			t += " when lit"
		out.append(t.replace("  ", " ").strip_edges())
	# What it gives while worn: its modifiers.
	for m in ItemRules.mods_of(it, year):
		var t := _mod_tag(m)
		if t != "" and not (t in out):
			out.append(t)
	if out.is_empty():
		var w = it.get("weapon")
		var props: Array = (ItemRules.weapon_of(it).get("properties", []) as Array) if w is Dictionary else []
		var keep := props.filter(func(p): return str(p) in ["Finesse", "Light", "Heavy", "Reach", "Thrown", "Two-Handed", "Versatile", "Loading"])
		if keep.size():
			out.append(", ".join(keep.slice(0, 2)))
	return out.slice(0, most)

static func _short(s: String) -> String:
	var t := s.split(". ")[0].split(" (")[0]
	return t if t.length() <= 30 else t.substr(0, 28) + "…"

const NICE := {"armor-class": "AC", "saving-throws": "saves", "ability-checks": "checks", "spell-attacks": "spell attacks", "spell-save-dc": "spell DC",
	"weapon-damage": "bow damage", "unarmored-armor-class": "AC (no armor)"}

static func _mod_tag(m: Dictionary) -> String:
	var ty := str(m.get("type", ""))
	var sub := str(m.get("subType", ""))
	var v = m.get("value")
	match ty:
		"advantage":
			return ("%s advantage" % U.title(sub)) if not str(m.get("restriction", "")).contains("spell") else "Advantage vs spells"
		"bonus":
			if sub == "magic" or sub == "hit-points-per-level":
				return ""
			if sub.ends_with("-score"):
				return "+%d %s" % [int(U.num(v)), sub.trim_suffix("-score").substr(0, 3).to_upper()]
			return "+%d %s" % [int(U.num(v)), str(NICE.get(sub, U.title(sub)))]
		"set":
			if sub.begins_with("innate-speed-"):
				return "%s speed" % sub.trim_prefix("innate-speed-").trim_suffix("ing").capitalize().replace("Fly", "Fly").replace("Climb", "Climb").replace("Swimm", "Swim").replace("Walk", "Walk")
			if sub.ends_with("-score"):
				return "%s %d" % [sub.trim_suffix("-score").substr(0, 3).to_upper(), int(U.num(v))]
			return ""
		"sense":
			return "%s %d ft" % [U.title(sub), int(U.num(v))]
		"resistance":
			return "Resists %s" % sub.replace("nonmagical-damage", "nonmagical").replace("-", " ")
		"immunity":
			return "Immune: %s" % sub.replace("-", " ")
		"reduce":
			return "%s less %s" % [str(m.get("dice", "")), sub]
	return ""
