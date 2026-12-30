# D&D Beyond character JSON -> our format ("dndv-character" v1).
# Port of viewer/index.html <script id="import-ddb">. D&D Beyond's format is
# unofficial and may change: keep all D&D Beyond knowledge in this file.
extends RefCounted

const U := preload("res://core/util.gd")

const ABIL := ["str", "dex", "con", "int", "wis", "cha"]
const RESET := {1: "short", 2: "long", 3: "dawn", 4: "other"}
const ACTIVATION := {1: "action", 2: "no action", 3: "bonus action", 4: "reaction", 5: "special", 6: "minute", 7: "hour", 8: "special"}
const ARMOR := {1: "light", 2: "medium", 3: "heavy", 4: "shield"}
const SIZE := {2: "Tiny", 3: "Small", 4: "Medium", 5: "Large", 6: "Huge", 7: "Gargantuan"}
const DEDICATED := 48  # characterValues' type for the "Dedicated Weapon" tick on a weapon
const ALIGN := {1: "Lawful Good", 2: "Neutral Good", 3: "Chaotic Good", 4: "Lawful Neutral", 5: "Neutral", 6: "Chaotic Neutral", 7: "Lawful Evil", 8: "Neutral Evil", 9: "Chaotic Evil"}
const COMPONENTS := {1: "V", 2: "S", 3: "M"}
const CONDITIONS := {1: "Blinded", 2: "Charmed", 3: "Deafened", 4: "Exhaustion", 5: "Frightened", 6: "Grappled", 7: "Incapacitated", 8: "Invisible", 9: "Paralyzed", 10: "Petrified", 11: "Poisoned", 12: "Prone", 13: "Restrained", 14: "Stunned", 15: "Unconscious"}
# Assumption (verify with a 2024 character): source ids 145 = 2024 Player's Handbook, 148 = 2024 Free Rules.
const SOURCES_2024 := [145, 148]
# Standard multiclass spell-slot table, rows = caster level 0..20.
const MC_SLOTS := [[], [2], [3], [4, 2], [4, 3], [4, 3, 2], [4, 3, 3], [4, 3, 3, 1], [4, 3, 3, 2], [4, 3, 3, 3, 1], [4, 3, 3, 3, 2],
	[4, 3, 3, 3, 2, 1], [4, 3, 3, 3, 2, 1], [4, 3, 3, 3, 2, 1, 1], [4, 3, 3, 3, 2, 1, 1], [4, 3, 3, 3, 2, 1, 1, 1], [4, 3, 3, 3, 2, 1, 1, 1],
	[4, 3, 3, 3, 2, 1, 1, 1, 1], [4, 3, 3, 3, 3, 1, 1, 1, 1], [4, 3, 3, 3, 3, 2, 1, 1, 1], [4, 3, 3, 3, 3, 2, 2, 1, 1]]

static func _data(obj) -> Dictionary:
	if obj is Dictionary and obj.get("data") is Dictionary:
		return obj.data
	return obj if obj is Dictionary else {}

static func is_ddb(obj) -> bool:
	var d := _data(obj)
	return d.get("stats") is Array and d.get("classes") is Array and U.truthy(d.get("modifiers"))

static func _i(v) -> int:
	return int(U.num(v))

static func _id(v) -> String:
	return U.ns(v) if v != null else "null"

static func _abil(id) -> String:
	var i := _i(id)
	return ABIL[i - 1] if i >= 1 and i <= 6 else ABIL[5]

static func convert(obj) -> Dictionary:
	var d := _data(obj)
	var warnings := []
	var names := {}  # componentId -> readable source name

	# Feature names, so modifiers and spells can say where they came from.
	var race := U.dg(d, "race")
	for t in U.ag(race, "racialTraits"):
		names[_i(t.definition.id)] = t.definition.name
	for c in U.ag(d, "classes"):
		for f in U.ag(c, "classFeatures"):
			names[_i(f.definition.id)] = f.definition.name
	var options := U.dg(d, "options")
	for k in ["race", "class", "background", "item", "feat"]:
		for o in U.ag(options, k):
			names[_i(o.definition.id)] = o.definition.name
	for f in U.ag(d, "feats"):
		names[_i(f.definition.id)] = f.definition.name
	for i in U.ag(d, "inventory"):
		names[_i(i.definition.id)] = i.definition.name

	var mod := func(m: Dictionary, source) -> Dictionary:
		return {
			"source": source, "from": names.get(_i(m.get("componentId"))), "type": m.get("type"), "subType": m.get("subType"),
			"value": m.value if m.get("value") != null else m.get("fixedValue"),
			"ability": _abil(m.statId) if U.truthy(m.get("statId")) else null,
			"dice": m.dice.get("diceString") if m.get("dice") is Dictionary else null,
			"restriction": U.orv(m.get("restriction"), null), "requiresAttunement": U.truthy(m.get("requiresAttunement")),
		}

	# Modifiers (item modifiers are kept on each item, so equipping can change them later)
	var bg_name = "Background"
	var bgd = U.dg(d, "background")
	if bgd.get("definition") is Dictionary:
		bg_name = bgd.definition.name
	elif bgd.get("customBackground") is Dictionary and U.truthy(bgd.customBackground.get("name")):
		bg_name = bgd.customBackground.name
	var src_name := {"race": U.orv(race.get("fullName"), "Species"), "class": "Class", "background": bg_name, "feat": "Feat", "condition": "Condition"}
	var modifiers := []
	var dmods := U.dg(d, "modifiers")
	for k in dmods.keys():
		if k == "item":
			continue
		for m in U.ag(dmods, k):
			modifiers.append(mod.call(m, src_name.get(k, k)))

	# Abilities
	var abilities := {}
	for i in 6:
		var v := func(list):
			for s in (list if list is Array else []):
				if _i(s.get("id")) == i + 1:
					return s.get("value")
			return null
		abilities[ABIL[i]] = {"base": U.orv(v.call(d.get("stats")), 10), "bonus": U.orv(v.call(d.get("bonusStats")), 0), "override": v.call(d.get("overrideStats"))}

	# Classes
	var classes := []
	for c in U.ag(d, "classes"):
		var def := U.dg(c, "definition")
		var sub = c.get("subclassDefinition") if c.get("subclassDefinition") is Dictionary else null
		var caster = def if U.truthy(def.get("canCastSpells")) else (sub if sub != null and U.truthy(sub.get("canCastSpells")) else null)
		var sc = null
		if caster != null:
			var rules := U.dg(caster, "spellRules")
			var rows := U.ag(rules, "levelSpellSlots")
			var lvl := _i(c.get("level"))
			sc = {
				"ability": _abil(U.orv(caster.get("spellCastingAbilityId"), U.orv(def.get("spellCastingAbilityId"), 6))),
				"pact": def.get("name") == "Warlock",
				"slotRow": rows[lvl] if lvl < rows.size() and rows[lvl] is Array else [],
				"multiclassDivisor": U.orv(rules.get("multiClassSpellSlotDivisor"), 1),
				"multiclassRoundUp": _i(rules.get("multiClassSpellSlotRounding")) == 2,
			}
		classes.append({"name": def.get("name"), "subclass": sub.get("name") if sub != null else null, "level": _i(c.get("level")),
			"hitDie": def.get("hitDice"), "hitDiceUsed": U.orv(c.get("hitDiceUsed"), 0), "starting": U.truthy(c.get("isStartingClass")), "spellcasting": sc})

	# Spell slots (maxima from the class tables; `available` in D&D Beyond's data is always 0)
	var spell_slots := {"pact": null, "standard": []}
	for c in classes:
		if c.spellcasting == null or not c.spellcasting.pact:
			continue
		var lvl := 0
		var mx := 0
		var row: Array = c.spellcasting.slotRow
		for i in row.size():
			if U.num(row[i]) > 0:
				lvl = i + 1
				mx = _i(row[i])
		if mx > 0:
			var used := 0
			for p in U.ag(d, "pactMagic"):
				if _i(p.get("level")) == lvl:
					used = _i(p.get("used"))
					break
			spell_slots.pact = {"level": lvl, "max": mx, "used": used}
	# (A 2014 paladin or ranger at 1 has no Spellcasting yet, a row of zeros: "from more than one class" doesn't count it.)
	var std := classes.filter(func(c): return c.spellcasting != null and not c.spellcasting.pact and (c.spellcasting.slotRow.is_empty() or c.spellcasting.slotRow.any(func(n): return U.num(n) > 0)))
	var std_row: Array = []
	if std.size() == 1:
		std_row = std[0].spellcasting.slotRow
	elif std.size() > 1:
		var caster_level := 0
		for c in std:
			var f: float = c.level / U.num(c.spellcasting.multiclassDivisor)
			caster_level += ceili(f) if c.spellcasting.multiclassRoundUp else floori(f)
		std_row = MC_SLOTS[mini(20, caster_level)]
	for i in std_row.size():
		if not U.truthy(std_row[i]):
			continue
		var used := 0
		for s in U.ag(d, "spellSlots"):
			if _i(s.get("level")) == i + 1:
				used = _i(s.get("used"))
				break
		spell_slots.standard.append({"level": i + 1, "max": _i(std_row[i]), "used": used})

	# Spells
	var spells := []
	for cs in U.ag(d, "classSpells"):
		var cls = null
		for c in U.ag(d, "classes"):
			if U.num(c.get("id")) == U.num(cs.get("characterClassId")):
				cls = c
				break
		var c_name = cls.definition.name if cls != null else "Class"
		var c_ab = null
		if cls != null:
			c_ab = _abil(U.orv(cls.definition.get("spellCastingAbilityId"), U.orv(U.dg(cls, "subclassDefinition").get("spellCastingAbilityId"), 6)))
		# A class that prepares (wizard, cleric…) marks "known" for its whole spellbook or list,
		# so only its own prepared flag counts; for the others, known is ready to cast.
		var mode := "prepares" if cls != null and U.truthy(cls.definition.get("spellPrepareType")) else "knows"
		for s in U.ag(cs, "spells"):
			spells.append(_spell(s, c_name, c_ab, mode))
	var dspells := U.dg(d, "spells")
	for k in dspells.keys():
		for s in U.ag(dspells, k):
			var src = names.get(_i(s.get("componentId")), src_name.get(k, k))
			# Species, feat and item spells are always ready.
			spells.append(_spell(s, src, _abil(s.spellCastingAbilityId) if U.truthy(s.get("spellCastingAbilityId")) else null, "always"))
	# D&D Beyond sometimes sends a feat's spell slot with no spell in it (Snag's sheet, 2026-12-07:
	# no name, no school): it broke the Spells page.
	spells = spells.filter(func(x): return x.get("name") != null and str(x.name) != "")

	# Features
	var features := []
	for t in U.ag(race, "racialTraits"):
		var df: Dictionary = t.definition
		if U.truthy(df.get("hideInSheet")):
			continue
		features.append({"name": df.name, "source": U.orv(race.get("fullName"), "Species"), "kind": "species", "description": U.orv(df.get("description"), "")})
	for c in U.ag(d, "classes"):
		for f in U.ag(c, "classFeatures"):
			var df: Dictionary = f.definition
			if U.num(df.get("requiredLevel")) > U.num(c.get("level")) or U.truthy(df.get("hideInSheet")):
				continue
			features.append({"name": df.name, "source": "%s %s" % [c.definition.name, U.ns(df.get("requiredLevel"))], "kind": "class",
				"level": df.get("requiredLevel"), "description": U.orv(df.get("description"), "")})
	for k in ["race", "class", "background", "item", "feat"]:
		for o in U.ag(options, k):
			features.append({"name": o.definition.name, "source": names.get(_i(o.get("componentId")), src_name.get(k, k)), "kind": "option",
				"description": U.orv(o.definition.get("description"), "")})
	var bg = bgd.get("definition")
	if bg is Dictionary and U.truthy(bg.get("featureName")):
		features.append({"name": bg.featureName, "source": bg.name, "kind": "background", "description": U.orv(bg.get("featureDescription"), "")})
	for f in U.ag(d, "feats"):
		features.append({"name": f.definition.name, "source": "Feat", "kind": "feat", "description": U.orv(f.definition.get("description"), "")})

	# Limited-use resources. TODO(tracking): `used` becomes editable; rests reset by `reset`.
	var resources := []
	var dactions := U.dg(d, "actions")
	for k in dactions.keys():
		for a in U.ag(dactions, k):
			var lu = a.get("limitedUse")
			if not (lu is Dictionary) or not U.truthy(lu.get("maxUses")):
				continue
			resources.append({"name": a.name, "max": _i(lu.maxUses), "used": _i(lu.get("numberUsed")), "reset": RESET.get(_i(lu.get("resetType")), "other"),
				"source": names.get(_i(a.get("componentId")), src_name.get(k, k)), "description": U.orv(a.get("description"), U.orv(a.get("snippet"), "")),
				"activation": ACTIVATION.get(_i(U.dg(a, "activation").get("activationType")), "")})

	# The weapons ticked "Dedicated Weapon" on D&D Beyond (a monk's; a tick is kept apart from its item).
	var dedicated := {}
	var other_values := 0
	for cv in U.ag(d, "characterValues"):
		if cv is Dictionary and _i(cv.get("typeId")) == DEDICATED:
			dedicated[_id(cv.get("valueId"))] = str(cv.get("value")).to_lower() in ["true", "1"]
		else:
			other_values += 1

	# Items
	var items := []
	for i in U.ag(d, "inventory"):
		var df := U.dg(i, "definition")
		var lu = i.get("limitedUse")
		var it := {
			"id": _id(i.get("id")), "name": df.get("name"), "quantity": U.orv(i.get("quantity"), 1),
			"weight": U.num(df.get("weight")) / maxf(1.0, U.num(U.orv(df.get("bundleSize"), 1))),
			"equipped": U.truthy(i.get("equipped")), "attuned": U.truthy(i.get("isAttuned")), "requiresAttunement": U.truthy(df.get("canAttune")),
			"magic": U.truthy(df.get("magic")), "rarity": U.orv(df.get("rarity"), null),
			"containerId": null if U.num(i.get("containerEntityId")) == U.num(d.get("id")) else _id(i.get("containerEntityId")),
			"isContainer": U.truthy(df.get("isContainer")), "type": U.orv(df.get("filterType"), U.orv(df.get("type"), null)),
			# A container's weightMultiplier is for what's inside (0 for a Bag of Holding).
			"contentsWeight": U.num(U.orv(df.get("weightMultiplier"), 1)) if U.truthy(df.get("isContainer")) else 1.0,
			"description": U.orv(df.get("description"), ""), "worth": U.num(df.get("cost")),
			"charges": _charges(lu),
			"modifiers": U.ag(df, "grantedModifiers").map(func(m): return mod.call(m, df.get("name"))),
		}
		if str(U.orv(df.get("attunementDescription"), "")).strip_edges() != "":  # "by a wizard" (core/attune.gd)
			it["attuneBy"] = load("res://core/attune.gd").tidy(str(df.attunementDescription))
		if df.get("filterType") == "Weapon" or (U.truthy(df.get("damage")) and U.truthy(df.get("attackType"))):
			var props: Array = U.ag(df, "properties").map(func(p): return p.name)
			var vers = null
			for p in U.ag(df, "properties"):
				if p.name == "Versatile":
					vers = p
					break
			var dmg := ""
			if df.get("damage") is Dictionary:
				dmg = str(U.orv(df.damage.get("diceString"), ""))
			elif df.get("fixedDamage") != null:
				dmg = U.ns(df.fixedDamage)
			it["weapon"] = {"category": "martial" if _i(df.get("categoryId")) == 2 else "simple", "attack": "ranged" if _i(df.get("attackType")) == 2 else "melee",
				"baseType": U.orv(df.get("type"), null), "damage": dmg, "damageType": U.orv(df.get("damageType"), ""), "properties": props,
				"range": U.orv(df.get("range"), null), "longRange": U.orv(df.get("longRange"), null),
				"versatile": vers.notes if vers != null and U.truthy(vers.get("notes")) else null}
			if dedicated.get(str(it.id), false):
				it.weapon["dedicated"] = true
		if U.truthy(df.get("armorTypeId")):
			it["armor"] = {"type": ARMOR.get(_i(df.armorTypeId), "light"), "ac": U.orv(df.get("armorClass"), 0), "strength": U.orv(df.get("strengthRequirement"), 0),
				"stealthDisadvantage": _i(df.get("stealthCheck")) == 2}
		items.append(it)
	for c in U.ag(d, "customItems"):
		items.append({"id": "custom-" + _id(c.get("id")), "name": c.get("name"), "quantity": U.orv(c.get("quantity"), 1), "weight": U.num(c.get("weight")),
			"equipped": false, "attuned": false, "requiresAttunement": false, "magic": false, "rarity": null, "containerId": null, "isContainer": false,
			"type": "Custom", "description": U.orv(c.get("description"), ""), "charges": null, "modifiers": [], "contentsWeight": 1.0})

	# What D&D Beyond said about the things the app can change, so a refresh can tell
	# which side changed them (core/refresh.gd).
	var base_items := {}
	for it in items:
		base_items[it.id] = item_base(it)
	var prefs := U.dg(d, "preferences")

	# Rules edition (per character)
	var rules := "2014"
	for c in U.ag(d, "classes"):
		for s in U.ag(U.dg(c, "definition"), "sources"):
			if _i(s.get("sourceId")) in SOURCES_2024:
				rules = "2024"

	if other_values > 0:
		warnings.append("D&D Beyond custom overrides (characterValues) were not imported; check AC/HP against your sheet.")
	if U.ag(d, "customActions").size() > 0:
		warnings.append("Custom actions were not imported.")
	if U.ag(d, "creatures").size() > 0:
		warnings.append("Companions/creatures were not imported.")

	# Optional class features added to the class (Tasha's): the file gives only their numbers, so for a monk
	# one may be Dedicated Weapon (core/engine.gd arts_block).
	var named := {}
	for c in U.ag(d, "classes"):
		for f in U.ag(c, "classFeatures"):
			named[_i(U.dg(f, "definition").get("id"))] = true
	var unnamed := U.ag(d, "optionalClassFeatures").filter(func(o): return o is Dictionary and o.get("affectedClassFeatureId") == null and not named.has(_i(o.get("classFeatureId")))).size()

	var notes := U.dg(d, "notes")
	var traits := U.dg(d, "traits")
	var ws := U.dg(U.dg(race, "weightSpeeds"), "normal")
	var cur := U.dg(d, "currencies")
	var ds := U.dg(d, "deathSaves")
	return {
		"format": "dndv-character", "version": 1,
		"id": "ddb-" + _id(d.get("id")),
		"meta": {"source": "dndbeyond", "sourceId": _i(d.get("id")), "importedAt": Time.get_datetime_string_from_system(true) + "Z", "rules": rules, "warnings": warnings, "unnamedFeatures": unnamed},
		"identity": {
			"name": d.get("name"), "player": U.orv(d.get("username"), null), "species": U.orv(race.get("fullName"), null), "background": bg_name,
			"alignment": ALIGN.get(_i(d.get("alignmentId"))), "size": SIZE.get(_i(race.get("sizeId"))), "xp": U.orv(d.get("currentXp"), 0),
			"faith": d.get("faith"), "age": d.get("age"), "gender": d.get("gender"), "height": d.get("height"), "weight": d.get("weight"),
			"hair": d.get("hair"), "eyes": d.get("eyes"), "skin": d.get("skin"),
			# The player's portrait on D&D Beyond: a link only; the app downloads it for this device.
			"avatarUrl": U.orv(U.dg(d, "decorations").get("avatarUrl"), null),
		},
		"classes": classes, "abilities": abilities, "modifiers": modifiers,
		"hp": {"base": U.orv(d.get("baseHitPoints"), 0), "bonus": U.orv(d.get("bonusHitPoints"), 0), "override": d.get("overrideHitPoints")},
		"speeds": {"walk": U.orv(ws.get("walk"), 0), "fly": U.orv(ws.get("fly"), 0), "swim": U.orv(ws.get("swim"), 0), "climb": U.orv(ws.get("climb"), 0), "burrow": U.orv(ws.get("burrow"), 0)},
		"items": items,
		"currency": {"cp": U.orv(cur.get("cp"), 0), "sp": U.orv(cur.get("sp"), 0), "ep": U.orv(cur.get("ep"), 0), "gp": U.orv(cur.get("gp"), 0), "pp": U.orv(cur.get("pp"), 0)},
		# D&D Beyond's settings: 1 encumbrance, 2 none, 3 variant (encumbered at 5 x Str, heavily at 10 x).
		"gearRules": {"encumbrance": {2: "none", 3: "variant"}.get(_i(prefs.get("encumbranceType")), "standard"), "coinWeight": not U.truthy(prefs.get("ignoreCoinWeight"))},
		"ddbBase": {"items": base_items, "currency": {"cp": U.orv(cur.get("cp"), 0), "sp": U.orv(cur.get("sp"), 0), "ep": U.orv(cur.get("ep"), 0), "gp": U.orv(cur.get("gp"), 0), "pp": U.orv(cur.get("pp"), 0)}},
		"spells": spells, "spellSlots": spell_slots, "features": features, "resources": resources,
		"text": {
			"personalityTraits": traits.get("personalityTraits"), "ideals": traits.get("ideals"), "bonds": traits.get("bonds"), "flaws": traits.get("flaws"),
			"appearance": traits.get("appearance"), "backstory": notes.get("backstory"), "allies": notes.get("allies"), "enemies": notes.get("enemies"),
			"organizations": notes.get("organizations"), "personalPossessions": notes.get("personalPossessions"), "otherHoldings": notes.get("otherHoldings"),
			"otherNotes": notes.get("otherNotes"),
		},
		# TODO(tracking): everything in `state` is play state and becomes editable in the tracker.
		"state": {
			"damage": U.orv(d.get("removedHitPoints"), 0), "tempHp": U.orv(d.get("temporaryHitPoints"), 0), "inspiration": U.truthy(d.get("inspiration")),
			"deathSaves": {"success": U.orv(ds.get("successCount"), 0), "fail": U.orv(ds.get("failCount"), 0)},
			"conditions": U.ag(d, "conditions").map(func(c): return {"name": CONDITIONS.get(_i(c.get("id")), "Condition " + _id(c.get("id"))), "level": U.orv(c.get("level"), null)}),
		},
	}

# An item's charges, or null. Consumables (a potion's one use) count by quantity instead.
# "dawn" keeps D&D Beyond's description ("regains 1d6 + 1 expended charges daily at dawn").
static func _charges(lu) -> Variant:
	if not (lu is Dictionary) or not U.truthy(lu.get("maxUses")):
		return null
	var rt = lu.get("resetType")
	var reset := "other"
	if rt is String:
		var low: String = rt.to_lower()
		if low.contains("consum"):
			return null
		reset = "short" if low.contains("short") else ("long" if low.contains("long") else ("dawn" if low.contains("dawn") else "other"))
	else:
		reset = RESET.get(_i(rt), "other")
	return {"max": _i(lu.maxUses), "used": _i(lu.get("numberUsed")), "reset": reset, "resetText": str(U.orv(lu.get("resetTypeDescription"), ""))}

# The fields of an item a player can change in the app.
static func item_base(it: Dictionary) -> Dictionary:
	var c = it.get("charges")
	return {"equipped": U.truthy(it.get("equipped")), "attuned": U.truthy(it.get("attuned")), "quantity": U.num(it.get("quantity")),
		"used": int(U.num(c.get("used"))) if c is Dictionary else 0, "containerId": it.get("containerId")}

# mode: "prepares" (only D&D Beyond's prepared flag counts), "knows" (known = ready), "always".
static func _spell(s: Dictionary, source, ability, mode := "knows") -> Dictionary:
	var df := U.dg(s, "definition")
	var r := U.dg(df, "range")
	var dur := U.dg(df, "duration")
	var act := U.dg(df, "activation")
	var dm = null
	var heal = null
	for m in U.ag(df, "modifiers"):
		if dm == null and m.get("type") == "damage" and U.truthy(m.get("die")):
			dm = m
		if heal == null and m.get("type") == "bonus" and m.get("subType") == "hit-points" and U.truthy(m.get("die")):
			heal = m
	var damage = null
	if dm != null:
		var dice = U.orv(dm.die.get("diceString"), U.ns(dm.die.fixedValue) if dm.die.get("fixedValue") != null else "")
		var scale = df.get("scaleType")
		damage = {"dice": dice, "type": dm.get("subType"), "scaling": "character-level" if scale == "characterlevel" else ("slot-level" if scale == "spellscale" else null), "steps": []}
		for h in U.ag(U.dg(dm, "atHigherLevels"), "higherLevelDefinitions"):
			if U.truthy(h.get("dice")):
				damage.steps.append({"level": h.level, "dice": h.dice.get("diceString")})
	var unit := str(U.orv(dur.get("durationUnit"), "")).to_lower()
	var n := U.num(dur.get("durationInterval"))
	var plural := "s" if n > 1 else ""
	var dur_text := ""
	match dur.get("durationType"):
		"Instantaneous":
			dur_text = "Instantaneous"
		"Concentration":
			dur_text = "Concentration, up to %s %s%s" % [U.ns(dur.get("durationInterval")), unit, plural]
		"Time":
			dur_text = "%s %s%s" % [U.ns(dur.get("durationInterval")), unit, plural]
		_:
			dur_text = str(U.orv(dur.get("durationType"), ""))
	var lu = s.get("limitedUse")
	var has_lu := lu is Dictionary
	var comps := ", ".join(U.ag(df, "components").map(func(c): return COMPONENTS.get(_i(c), "")))
	if U.truthy(df.get("componentsDescription")):
		comps += " (" + df.componentsDescription + ")"
	return {
		"name": df.get("name"), "level": _i(df.get("level")), "school": U.orv(df.get("school"), null), "source": source, "ability": ability,
		"prepared": mode == "always" or _i(df.get("level")) == 0 or U.truthy(s.get("prepared")) or U.truthy(s.get("alwaysPrepared")) or (mode == "knows" and U.truthy(s.get("countsAsKnownSpell"))),
		"alwaysPrepared": U.truthy(s.get("alwaysPrepared")),
		"castingTime": "%s %s" % [U.ns(U.orv(act.get("activationTime"), 1)), ACTIVATION.get(_i(act.get("activationType")), "")],
		"range": {"origin": U.orv(r.get("origin"), null), "feet": U.orv(r.get("rangeValue"), 0), "aoeType": U.orv(r.get("aoeType"), null), "aoeValue": U.orv(r.get("aoeValue"), null)},
		"components": comps, "duration": dur_text, "concentration": U.truthy(df.get("concentration")), "ritual": U.truthy(df.get("ritual")),
		"attack": ("melee" if _i(df.get("attackType")) == 1 else "ranged") if U.truthy(df.get("requiresAttackRoll")) else null,
		"save": _abil(df.saveDcAbilityId) if U.truthy(df.get("requiresSavingThrow")) and U.truthy(df.get("saveDcAbilityId")) else null,
		"damage": damage, "healing": heal.die.get("diceString") if heal != null else null,
		"usesSlot": _i(df.get("level")) > 0 and s.get("usesSpellSlot") != false and not has_lu,
		"uses": {"max": _i(lu.maxUses), "used": _i(lu.get("numberUsed")), "reset": RESET.get(_i(lu.get("resetType")), "other")} if has_lu and U.truthy(lu.get("maxUses")) else null,
		"description": U.orv(df.get("description"), ""),
	}
