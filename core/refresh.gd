# Refresh from D&D Beyond: take the character's build from the new download, keep what was
# tracked in this app during play (hit points, slots and uses spent, hit dice, death saves,
# the art theme), and list what changed for the player.
extends RefCounted

const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const LevelUp := preload("res://core/level_up.gd")
const ItemSpells := preload("res://core/item_spells.gd")

# Can this character be refreshed: it came from D&D Beyond by its id, and isn't the sample.
static func can_refresh(ch: Dictionary) -> bool:
	var meta := U.dg(ch, "meta")
	return meta.get("source") == "dndbeyond" and meta.get("sourceId") != null and not meta.get("sample", false)

# The new character with the old one's play state carried over, clamped to the new maximums.
static func merge(old: Dictionary, new: Dictionary) -> Dictionary:
	var out: Dictionary = new.duplicate(true)
	if old.get("display") is Dictionary:
		out["display"] = old.display.duplicate(true)
	if old.get("state") is Dictionary:
		out["state"] = old.state.duplicate(true)
	# Maps from a photo (core/map_photo.gd) live on the character, not on D&D Beyond (Duet, 2026-12-17).
	# So do the handouts: what the DM showed them, and a DM's own (core/handouts.gd).
	for k in ["maps", "maps_removed", "handouts", "handouts_dm"]:
		if old.get(k) is Array:
			out[k] = (old[k] as Array).duplicate(true)
	if old.get("build") is Dictionary:  # the plan it follows (core/build_plan.gd)
		out["build"] = old.build.duplicate(true)
	if old.get("dice") is Dictionary:  # the dice worn, what they've earned and the counts (core/dice_feats.gd)
		out["dice"] = old.dice.duplicate(true)
	# The rules the player picked in the name menu stay (core/edition.gd); else the new guess.
	if U.dg(old, "meta").get("rulesSet", false) and out.get("meta") is Dictionary:
		out.meta["rules"] = str(U.dg(old, "meta").get("rules", "2014"))
		out.meta["rulesSet"] = true
	# XP: the higher (the DM's rewards come into the app, not to D&D Beyond); XP or milestone, and
	# the level the level-up pop-up last asked about, stay. Level-ups made in the app that D&D
	# Beyond doesn't have yet are done again (core/level_up.gd), before the slots below.
	var oid := U.dg(old, "identity")
	if out.get("identity") is Dictionary:
		out.identity["xp"] = maxi(int(U.num(oid.get("xp", 0))), int(U.num(out.identity.get("xp", 0))))
		for k in ["levelling", "levelAsked"]:
			if oid.has(k):
				out.identity[k] = oid[k]
		# The alignment picked in the app (ui/sheet.gd _alignment_pick) stays, unless D&D Beyond's own has changed since.
		var said := str(U.orv(out.identity.get("alignment"), ""))
		if oid.has("alignWas") and said == str(oid.alignWas):
			out.identity["alignment"] = oid.get("alignment")
			out.identity["alignWas"] = oid.alignWas
	LevelUp.replay(old, out)
	# Manuals and tomes read in the app stay, unless D&D Beyond's own score was raised since.
	var ddb_up := {}
	for a in Rules.ABILS:
		var ob := U.dg(U.dg(old, "abilities"), a)
		var nb := U.dg(U.dg(out, "abilities"), a)
		ddb_up[Rules.FULL[a] + "-score"] = maxi(0, (int(U.num(nb.get("base", 10))) + int(U.num(nb.get("bonus")))) - (int(U.num(ob.get("base", 10))) + int(U.num(ob.get("bonus")))))
	for m in U.ag(old, "modifiers"):
		if m is Dictionary and m.get("book", false) == true:
			var sub := str(m.get("subType", ""))
			var left := int(U.num(m.get("value"))) - int(ddb_up.get(sub, 0))
			ddb_up[sub] = maxi(0, int(ddb_up.get(sub, 0)) - int(U.num(m.get("value"))))
			if left > 0:
				if not (out.get("modifiers") is Array):
					out["modifiers"] = []
				out.modifiers.append(m.duplicate(true).merged({"value": left}, true))
	# The wizard's fill-ins stay, unless D&D Beyond now has that feature or spell's own text.
	load("res://core/fill_in.gd").carry(old, out)
	# Spells added in the app (core/spell_list.gd) stay, unless D&D Beyond now has them too.
	load("res://core/spell_list.gd").carry(old, out)
	# Slots: by level; the pact slots as one.
	var old_slots := U.dg(old, "spellSlots")
	load("res://core/play.gd").keep_spent(out, U.ag(old_slots, "standard"))
	var np = U.dg(out, "spellSlots").get("pact")
	var op = old_slots.get("pact")
	if np is Dictionary and op is Dictionary:
		np["used"] = mini(int(U.num(op.get("used"))), int(U.num(np.get("max"))))
	# Uses of resources and spells: by name (and source for spells).
	for r in U.ag(out, "resources"):
		for o in U.ag(old, "resources"):
			if o.get("name") == r.get("name"):
				r["used"] = mini(int(U.num(o.get("used"))), int(U.num(r.get("max"))))
	for sp in U.ag(out, "spells"):
		if not (sp.get("uses") is Dictionary):
			continue
		for o in U.ag(old, "spells"):
			if o.get("name") == sp.get("name") and o.get("source") == sp.get("source") and o.get("uses") is Dictionary:
				sp.uses["used"] = mini(int(U.num(o.uses.get("used"))), int(U.num(sp.uses.get("max"))))
	for c in U.ag(out, "classes"):
		for o in U.ag(old, "classes"):
			if o.get("name") == c.get("name"):
				c["hitDiceUsed"] = mini(int(U.num(o.get("hitDiceUsed"))), int(U.num(c.get("level"))))
	_merge_gear(old, out)
	var mx: int = Rules.compute(out).hitPoints.max
	var st := U.dg(out, "state")
	if st.has("damage"):
		st["damage"] = mini(int(U.num(st.damage)), mx)
	return out

# Gear changed in the app (equipped, attuned, charges, quantity, container, coins) is kept,
# unless D&D Beyond changed that same thing since the last download: then D&D Beyond's
# newer value wins. Each side is compared with ddbBase, what D&D Beyond said last time.
# The player's own items come along; items removed in the app stay removed.
const ImportDDB := preload("res://core/import_ddb.gd")

static func _merge_gear(old: Dictionary, out: Dictionary) -> void:
	var old_base := U.dg(U.dg(old, "ddbBase"), "items")
	var new_base := U.dg(U.dg(out, "ddbBase"), "items")
	var old_items := {}
	for it in U.ag(old, "items"):
		old_items[str(it.get("id"))] = it
	var gone: Array = U.dg(old, "state").get("gearRemoved", [])
	var keep_gone := []
	var items := []
	for it in U.ag(out, "items"):
		var id := str(it.get("id"))
		if gone.has(id):
			# Still removed, unless D&D Beyond changed the item since.
			if old_base.has(id) and new_base.has(id) and JSON.stringify(old_base[id]) == JSON.stringify(new_base[id]):
				keep_gone.append(id)
				continue
		if old_items.has(id) and old_base.has(id):
			var mine: Dictionary = ImportDDB.item_base(old_items[id])
			var was: Dictionary = old_base[id]
			var now: Dictionary = new_base.get(id, ImportDDB.item_base(it))
			for f in ["equipped", "attuned", "quantity", "used", "containerId"]:
				# U.ns: the saved copy comes back from JSON, so its 0 is 0.0 (Duet, 2026-12-17).
				var app_changed: bool = U.ns(mine.get(f)) != U.ns(was.get(f))
				var ddb_changed: bool = U.ns(now.get(f)) != U.ns(was.get(f))
				if app_changed and not ddb_changed:
					if f == "used":
						if it.get("charges") is Dictionary:
							it.charges["used"] = mini(int(mine.used), int(U.num(it.charges.get("max"))))
					else:
						it[f] = mine[f]
			# What only the app knows of it: a helm's gems left, a curse, an open jar's doses, a carpet's size, what
			# a torch burnt, a Luck Blade's Wishes (charges the app gave it).
			for f in ["gems", "cursed", "doses", "flies", "burnt", "read"]:
				if old_items[id].has(f):
					it[f] = old_items[id][f]
			for f in ["byWear", "lifted"]:  # "Worn counts as attuned" (core/play.gd worn_sync), unless it's attuned on D&D Beyond itself
				if old_items[id].has(f) and not U.truthy(now.get("attuned")):
					it[f] = old_items[id][f]
			if U.truthy(old_items[id].get("read")):
				for f in ["name", "magic", "rarity", "description"]:
					it[f] = old_items[id].get(f)
			var had = old_items[id].get("charges")
			if had is Dictionary and str(had.get("resetText", "")) == ItemSpells.NEVER and not (it.get("charges") is Dictionary):
				it["charges"] = had.duplicate(true)
		items.append(it)
	# The player's own items, and own items' containers that still exist.
	var ids := {}
	for it in items:
		ids[str(it.get("id"))] = true
	for it in U.ag(old, "items"):
		if str(it.get("id")).begins_with("own-"):
			items.append(it.duplicate(true))
			ids[str(it.get("id"))] = true
	for it in items:
		if it.get("containerId") != null and not ids.has(str(it.containerId)):
			it["containerId"] = null
	out["items"] = items
	var st := U.dg(out, "state")
	if keep_gone.size():
		st["gearRemoved"] = keep_gone
	else:
		st.erase("gearRemoved")
	# Coins, each kind on its own.
	var oc := U.dg(U.dg(old, "ddbBase"), "currency")
	if oc.size() and out.get("currency") is Dictionary:
		for k in ["pp", "gp", "ep", "sp", "cp"]:
			var mine := int(U.num(U.dg(old, "currency").get(k)))
			if mine != int(U.num(oc.get(k))) and int(U.num(out.currency.get(k))) == int(U.num(oc.get(k))):
				out.currency[k] = mine

# What changed between two versions of a character: [[label, text], …]; [] when nothing did.
static func changes(old: Dictionary, new: Dictionary) -> Array:
	var out := []
	var a := Rules.compute(old)
	var b := Rules.compute(new)
	var on := str(U.dg(old, "identity").get("name", ""))
	var nn := str(U.dg(new, "identity").get("name", ""))
	if on != nn:
		out.append(["Name", "%s → %s" % [on, nn]])
	var oc := _classes(old)
	var nc := _classes(new)
	if oc != nc:
		out.append(["Level", "%s → %s" % [oc, nc]])
	for pair in [["Max HP", a.hitPoints.max, b.hitPoints.max], ["AC", a.armorClass.total, b.armorClass.total]]:
		if int(pair[1]) != int(pair[2]):
			out.append([pair[0], "%d → %d" % [int(pair[1]), int(pair[2])]])
	var abil := []
	for k in Rules.SHORT:
		if int(a.abilities[k].score) != int(b.abilities[k].score):
			abil.append("%s %d → %d" % [Rules.SHORT[k], int(a.abilities[k].score), int(b.abilities[k].score)])
	if abil.size():
		out.append(["Abilities", ", ".join(abil)])
	_diff_names(out, "spells", _names(old, "spells"), _names(new, "spells"))
	_diff_names(out, "features", _names(old, "features"), _names(new, "features"))
	_diff_names(out, "gear", _names(old, "items"), _names(new, "items"))
	var op := _prepared(old)
	var np := _prepared(new)
	if op != np:
		out.append(["Prepared", "%d → %d spells" % [op.size(), np.size()]])
	return out

static func _classes(ch: Dictionary) -> String:
	return " / ".join(U.ag(ch, "classes").map(func(c): return "%s %d" % [c.get("name"), int(U.num(c.get("level")))]))

static func _names(ch: Dictionary, key: String) -> Array:
	var out := []
	for x in U.ag(ch, key):
		var n := str(x.get("name", ""))
		var q := int(U.num(x.get("quantity"))) if key == "items" else 1
		out.append(n + (" ×%d" % q if q > 1 else ""))
	out.sort()
	return out

static func _prepared(ch: Dictionary) -> Array:
	var out := []
	for x in U.ag(ch, "spells"):
		if x.get("prepared") and int(U.num(x.get("level"))) > 0:
			out.append(str(x.name))
	out.sort()
	return out

# "New spells: Fly, Counterspell" / "Removed spells: …"
static func _diff_names(out: Array, what: String, old: Array, new: Array) -> void:
	var added := new.filter(func(n): return not old.has(n))
	var gone := old.filter(func(n): return not new.has(n))
	if added.size():
		out.append(["New " + what, ", ".join(added)])
	if gone.size():
		out.append(["Removed " + what, ", ".join(gone)])

# "just now", "5 min ago", "3 h ago", "yesterday", "4 days ago" from an ISO time ("…Z").
static func ago(iso: String, now := -1) -> String:
	if iso == "":
		return "never"
	var t := Time.get_unix_time_from_datetime_string(iso.trim_suffix("Z"))
	var n := now if now >= 0 else int(Time.get_unix_time_from_system())
	var d := maxi(0, n - int(t))
	if d < 90:
		return "just now"
	if d < 3600:
		return "%d min ago" % (d / 60)
	if d < 86400:
		return "%d h ago" % (d / 3600)
	if d < 2 * 86400:
		return "yesterday"
	return "%d days ago" % (d / 86400)
