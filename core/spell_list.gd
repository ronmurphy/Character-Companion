# Adding spells in the app (the user, 2026-12-13: "yes to the add a spell, the spell casters will
# need this anyway. along with the spells allowed by class, the wizards spell book, spell slots,
# etc."). Which spells each of the character's classes may add (its class list in
# data/srd_spells.json, up to the highest level it has slots for), how many it has room for (the
# class tables in data/srd_classes.json), and the Wizard's spellbook. The free rules only.
#
# Each casting class is one of three kinds:
#   book      the Wizard: a spellbook (6 spells at level 1, 2 more each Wizard level, and any copied
#             from a scroll or another book: 2 hours and 50 gp a spell level), prepared from it.
#   prepares  2014 Cleric, Druid and Paladin; in 2024 every caster but the Wizard. The class list is
#             theirs to choose from; "room" is how many they may have prepared (2014: level (half a
#             paladin's) + modifier; 2024: the class table's Prepared Spells).
#   knows     2014 Bard, Ranger, Sorcerer and Warlock: the class table's Spells Known.
# Spells added here carry `added: {how, on}` so a Refresh from D&D Beyond keeps them (core/refresh.gd).
# The app counts and warns, it never blocks: a DM may allow more.
extends RefCounted

const U := preload("res://core/util.gd")
const LevelUp := preload("res://core/level_up.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Play := preload("res://core/play.gd")
const Edition := preload("res://core/edition.gd")

const ABILITY := {"Bard": "cha", "Cleric": "wis", "Druid": "wis", "Paladin": "cha", "Ranger": "wis", "Sorcerer": "cha", "Warlock": "cha", "Wizard": "int"}
const KNOWS_2014 := ["Bard", "Ranger", "Sorcerer", "Warlock"]
const COPY_GP := 50  # per spell level, and 2 hours (SRD 5.1 and 5.2: "Copying a Spell into the Book")
const COPY_HOURS := 2
# The Fiend's Expanded Spell List (SRD 5.1): "added to the warlock spell list for you", so learned as any other.
# (2024's Fiend Spells are always prepared: core/maker.gd _sub_spells.)
const FIEND_2014 := ["Burning Hands", "Command", "Blindness/Deafness", "Scorching Ray", "Fireball", "Stinking Cloud",
	"Fire Shield", "Wall of Fire", "Flame Strike", "Hallow"]

# The rules in play: the sheet's own, or the DM's table's when it set one (as the sheet's prepare
# limits and spell texts follow it; Antigravity's read, 2026-12-13).
static func rules(ch: Dictionary) -> String:
	return Edition.of(ch)

static func _srd_class(ch: Dictionary, name: String) -> Dictionary:
	var cl: Dictionary = LevelUp.data(rules(ch)).get("classes", {})
	for k in cl:
		if str(k).to_lower() == name.to_lower():
			return cl[k]
	return {}

# A warlock's highest Mystic Arcanum at that warlock level, 0 with none (both years): 6 at 11, 7 at 13, 8 at 15, 9 at 17.
static func arcanum(lv: int) -> int:
	return mini(9, 6 + (lv - 11) / 2) if lv >= 11 else 0

# Is this spell a warlock's Mystic Arcanum of level lv: their own, not a species', a feat's or an item's. D&D Beyond's import
# names it after its feature, "Mystic Arcanum (6th level)" (core/import_ddb.gd).
static func _is_arcanum(sp, lv: int) -> bool:
	if not (sp is Dictionary) or sp.get("item") is Dictionary or int(U.num(sp.get("level"))) != lv:
		return false
	var from := str(sp.get("source", "")).to_lower()
	return from == "warlock" or from.begins_with("mystic arcanum")

static func _arcanum_words(levels: Array) -> String:  # "2 Mystic Arcanum spells (levels 6 and 7)"
	return "%d Mystic Arcanum %s (%s %s)" % [levels.size(), "spell" if levels.size() == 1 else "spells", "level" if levels.size() == 1 else "levels", " and ".join(levels.map(func(l): return str(l)))]

# "1 Mystic Arcanum spell (level 6) to pick": one at each level, "choose one 6th-level spell" (both years). "" when that's what they
# have. More is only said: the DM may have given one.
static func arcana_text(a: Dictionary) -> String:
	var none := a.keys().filter(func(l): return int(a[l]) == 0)
	var bits := [_arcanum_words(none) + " to pick"] if none.size() else []
	for l in a:
		if int(a[l]) > 1:
			bits.append("%d arcana of level %s: the rules give one" % [int(a[l]), l])
	return " · ".join(bits)

static func _cname(name: String) -> String:
	return name.strip_edges().capitalize()

# The character's casting classes: [{name, level, kind, ability, max_level, cantrips: [have, max],
# spells: [have, max], what ("spells known", "in your book", "prepared")}]. A class the free rules
# haven't got, or one without spells yet (a 2014 paladin at level 1), isn't in it.
static func casters(ch: Dictionary, computed := {}) -> Array:
	var out := []
	var y := rules(ch)
	for c in U.ag(ch, "classes"):
		var name := _cname(str(c.get("name", "")))
		var srd := _srd_class(ch, name)
		if srd.is_empty() or str(srd.get("caster", "")) == "":
			continue
		var lv := clampi(int(U.num(c.get("level"))), 1, 20)
		var levels: Array = srd.get("levels", [])
		var row = levels[lv] if lv < levels.size() else null
		if not (row is Dictionary):
			continue
		var top := 0
		var slots: Array = row.get("slots", [])
		for j in slots.size():
			if int(slots[j]) > 0:
				top = j + 1
		var arc := 0  # a warlock's Mystic Arcanum: one spell of level 6 at 11, 7 at 13, 8 at 15, 9 at 17
		if name == "Warlock":
			arc = arcanum(lv)
		var cmax := int(row.get("cantrips", 0)) + (1 if y == "2024" and _extra_cantrip(ch, name) else 0)
		# 2014's Circle of the Land: "you learn one additional druid cantrip of your choice".
		if y == "2014" and name == "Druid" and lv >= 2 and RegEx.create_from_string("(?i)\\bland\\b").search(str(c.get("subclass", ""))) != null:
			cmax += 1
		if top == 0 and cmax == 0:
			continue
		var kind := "prepares"
		if name == "Wizard":
			kind = "book"
		elif y == "2014" and name in KNOWS_2014:
			kind = "knows"
		var sc = c.get("spellcasting")
		var ab := str(sc.get("ability", "")) if sc is Dictionary else ""
		if ab == "":
			ab = str(ABILITY.get(name, "int"))
		var smax := 0
		var savant := 0
		match kind:
			"book":
				smax = 6 + 2 * (lv - 1)
				# 2024's Evocation Savant (3): two evocation spells of level 2 or lower "for free", and one more "whenever
				# you gain access to a new level of spell slots in this class".
				if y == "2024" and lv >= 3 and RegEx.create_from_string("(?i)\\bevo(ker|cation)\\b").search(str(c.get("subclass", ""))) != null:
					savant = 2 + maxi(0, top - 2)
					smax += savant
			"knows":
				smax = int(row.get("known", 0))
			_:
				if y == "2024":
					smax = int(row.get("prepared", 0))
				else:
					var mod := 0
					var abil: Dictionary = computed.get("abilities", {})
					if abil.has(ab):
						mod = int(abil[ab].mod)
					smax = maxi(1, (lv / 2 if name == "Paladin" else lv) + mod)
		# A bard's Magical Secrets: 2014 any class's spells, cantrips too (bard 10, 14, 18; a College
		# of Lore bard's Additional Magical Secrets at 6: two more, not counted as known); 2024 the
		# Cleric, Druid and Wizard lists from bard 10 (no cantrips), and a Lore bard's Magical
		# Discoveries at 6 (two from those lists, cantrips too, always prepared: not counted).
		var secrets := []
		var secret_cantrips := false
		var free_secrets := 0
		if name == "Bard":
			var lore := str(c.get("subclass", "")).to_lower().contains("lore") and lv >= 6
			if y == "2024" and (lv >= 10 or lore):
				secrets = ["Cleric", "Druid", "Wizard"]
				secret_cantrips = lore
			elif y == "2014" and (lv >= 10 or lore):
				secrets = ["*"]
				secret_cantrips = true
			free_secrets = 2 if lore else 0
		var have_c := 0
		var have_s := 0
		var free_left := free_secrets
		for sp in U.ag(ch, "spells"):
			# 2024's are always prepared: D&D Beyond's say so, with no `added` of ours.
			if free_left > 0 and y == "2024" and _discovery(sp, name, y):
				free_left -= 1
				continue
			if not _counts(sp, name, top):
				continue
			if free_left > 0 and U.dg(sp, "added").get("secret", false):
				free_left -= 1  # Additional Magical Secrets / Magical Discoveries: not counted
				continue
			if int(U.num(sp.get("level"))) == 0:
				# 2014's Magical Secrets, a cantrip too: "included in the number in the Spells Known column of the Bard table".
				if y == "2014" and name == "Bard" and U.dg(sp, "added").get("secret", false):
					have_s += 1
				else:
					have_c += 1
			elif kind == "book" and str(U.dg(sp, "added").get("how", "")) in ["copied", "gift"]:
				continue  # copied from a scroll, or the DM's gift: not one of the level-ups' picks
			elif kind != "prepares" or sp.get("prepared", false):
				have_s += 1
		# "From any class": one of the bard's own list, or one an import brought unmarked, takes such a place too.
		if free_left > 0 and top > 0:
			var over := mini(free_left, maxi(0, have_s - smax))
			have_s -= over
			free_left -= over
			over = mini(free_left, maxi(0, have_c - cmax))
			have_c -= over
			free_left -= over
		var arcana := {}  # how many at each of its levels: one is right
		for l in range(6, arc + 1):
			arcana[l] = U.ag(ch, "spells").filter(func(sp): return _is_arcanum(sp, l)).size()
		out.append({"name": name, "level": lv, "kind": kind, "ability": ab, "max_level": top, "arcanum": arc, "arcana": arcana, "secrets": secrets, "secret_cantrips": secret_cantrips,
			"savant": savant,  # of its places, those for evocation spells
			"extra": FIEND_2014 if y == "2014" and name == "Warlock" and str(c.get("subclass", "")).to_lower().contains("fiend") else [],
			"cantrips": [have_c, cmax], "spells": [have_s, smax] if top > 0 else [0, 0], "free": [free_secrets - free_left, free_secrets],
			"what": {"book": "in your book", "knows": "known", "prepares": "prepared"}[kind]})
	return out

# SRD 5.2, Divine Order and Primal Order: a Thaumaturge knows one more Cleric cantrip, a Magician one more
# Druid cantrip (by the feature's name: ours says "Divine Order: Thaumaturge", an import maybe just that).
static func _extra_cantrip(ch: Dictionary, name: String) -> bool:
	var order := str({"Cleric": "Thaumaturge", "Druid": "Magician"}.get(name, ""))
	return order != "" and U.ag(ch, "features").any(func(f): return f is Dictionary and (str(f.get("name", "")) == order or str(f.get("name", "")).ends_with(": " + order)))

# Does this spell take one of class `name`'s places: its own (not a subclass's always-prepared one,
# not one with uses of its own like a warlock's Mystic Arcanum, not an item's).
static func _counts(sp, name: String, top: int) -> bool:
	if not (sp is Dictionary) or sp.get("item") is Dictionary:
		return false
	if str(sp.get("source", "")).to_lower() != name.to_lower():
		return false
	if sp.get("alwaysPrepared", false) or sp.get("uses") is Dictionary:
		return false
	return int(U.num(sp.get("level"))) <= maxi(top, 0)

# One of a Lore bard's Magical Discoveries (2024): always prepared, and a bard's. It may be on the Bard list too
# (Dispel Magic is a wizard's as well): nothing else of theirs is always prepared but level 20's two Power Words.
static func _discovery(sp, name: String, y: String) -> bool:
	if not (sp is Dictionary) or sp.get("item") is Dictionary or sp.get("alwaysPrepared", false) != true or sp.has("readyBy") or str(sp.get("source", "")).to_lower() != name.to_lower():
		return false  # (readyBy: one they had picked, always ready since by their species or a feat)
	if not name in SrdSpells.find(str(sp.get("name", "")), y).get("classes", []):
		return true
	return int(U.num(sp.get("level"))) > 0 and not str(sp.get("name", "")) in ["Power Word Heal", "Power Word Kill"]

static func caster(ch: Dictionary, name: String, computed := {}) -> Dictionary:
	for c in casters(ch, computed):
		if c.name.to_lower() == name.to_lower():
			return c
	return {}

# The names (lower case, as the free rules call them) of the spells the character has from class `name`.
static func have(ch: Dictionary, name: String) -> Dictionary:
	var out := {}
	var y := rules(ch)
	for sp in U.ag(ch, "spells"):
		if not (sp is Dictionary) or str(sp.get("source", "")).to_lower() != name.to_lower() or sp.get("item") is Dictionary:
			continue
		var n := str(sp.get("name", "")).to_lower()
		out[n] = true
		var e := SrdSpells.find(n, y)
		if not e.is_empty():
			out[str(e.name).to_lower()] = true
	return out

# The class list's spells up to `top`, by level then name: [{name, level, entry, have, secret}].
# level -1: all. secrets: a bard's Magical Secrets, the other lists too (secret: true on those).
static func choices(ch: Dictionary, name: String, level := -1, query := "", secrets := false) -> Array:
	var c := caster(ch, name)
	if c.is_empty():
		return []
	var mine := have(ch, name)
	var book: Dictionary = SrdSpells.data().get(rules(ch), {})
	var q := query.strip_edges().to_lower()
	var out := []
	for k in book:
		var e: Dictionary = book[k]
		var lv := int(e.get("level", 0))
		var own: bool = on_list(c, e)
		if not own:
			var sec: Array = c.get("secrets", [])
			if not secrets or sec.is_empty() or (lv == 0 and not c.get("secret_cantrips", false)) or not ("*" in sec or (e.get("classes", []) as Array).any(func(x): return x in sec)):
				continue
		if lv > maxi(int(c.max_level), int(c.get("arcanum", 0))) or (lv == 0 and int(c.cantrips[1]) == 0):
			continue
		if level >= 0 and lv != level:
			continue
		if q != "" and not str(e.name).to_lower().contains(q):
			continue
		out.append({"name": str(e.name), "level": lv, "entry": e, "have": mine.has(str(k)), "secret": not own})
	out.sort_custom(func(a, b): return a.name < b.name if a.level == b.level else a.level < b.level)
	return out

# Is a spell of the free rules on this class's list for them: the class's own, or their patron's beside it.
static func on_list(c: Dictionary, e: Dictionary) -> bool:
	if e.is_empty():
		return false
	return c.name in e.get("classes", []) or str(e.get("name", "")) in c.get("extra", [])

# What copying a spell into a wizard's book costs: {gp, hours}. half: 2014's Evocation Savant (copy_half).
static func copy_cost(level: int, half := false) -> Dictionary:
	return {"gp": COPY_GP * maxi(1, level) / (2 if half else 1), "hours": COPY_HOURS * maxi(1, level) / (2 if half else 1)}

# 2014's Evocation Savant: "the gold and time you must spend to copy an evocation spell into your spellbook is halved".
static func copy_half(ch: Dictionary, spell: String) -> bool:
	return rules(ch) == "2014" and str(SrdSpells.find(spell, "2014").get("school", "")).to_lower() == "evocation" \
		and U.ag(ch, "features").any(func(f): return f is Dictionary and str(f.get("name", "")).begins_with("Evocation Savant"))

# Add spell `spell` to class `name`'s spells. how: "free" (a level-up pick, or a new spell known or
# prepared), "copied" (a wizard's, paid: the gold comes off the coins) or "gift" (the DM's, past the picks). Prepared at once when
# the class has room. Returns {ok, index, error ("unknown", "have", "gold")}.
static func add(ch: Dictionary, name: String, spell: String, how := "free", computed := {}) -> Dictionary:
	var c := caster(ch, name, computed)
	var e := SrdSpells.find(spell, rules(ch))
	if c.is_empty() or e.is_empty():
		return {"ok": false, "error": "unknown"}
	if have(ch, c.name).has(str(e.name).to_lower()):
		return {"ok": false, "error": "have"}
	var lv := int(e.get("level", 0))
	if how == "copied" and lv > 0:
		if not Play.pay(ch, int(copy_cost(lv, copy_half(ch, str(e.name))).gp), "gp"):
			return {"ok": false, "error": "gold"}
	var sp := e.duplicate(true)
	sp.erase("classes")
	sp.erase("edition")
	sp["source"] = c.name
	sp["ability"] = c.ability
	sp["alwaysPrepared"] = false
	sp["usesSlot"] = lv > 0
	sp["uses"] = null
	if lv > int(c.max_level) and int(c.get("arcanum", 0)) >= lv:  # Mystic Arcanum: once a long rest, no slot
		sp["usesSlot"] = false
		sp["uses"] = {"max": 1, "used": 0, "reset": "long"}
	var prep := true
	if lv > 0 and c.kind != "knows":
		prep = c.kind == "prepares" or int(_prep_room(ch, c.name, computed)) > 0
	sp["prepared"] = prep
	sp["added"] = {"how": how, "on": Time.get_date_string_from_system()}
	if not on_list(c, e):
		sp.added["secret"] = true  # Magical Secrets: another class's list
		# A Lore bard's Magical Discoveries (SRD 5.2: "You always have the chosen spells prepared"): asked to
		# unprepare two spells, a player would have lost them (the third review, 2026-12-23).
		if lv > 0 and rules(ch) == "2024" and int(c.free[0]) < int(c.free[1]):
			sp["alwaysPrepared"] = true
	if not (ch.get("spells") is Array):
		ch["spells"] = []
	# Before the spells being cast from items (cast_from_item): those are swept off the end when
	# they're over, and a spell after one would change its place (Antigravity's read: a summon cast
	# right after one was swept read past the end).
	var at: int = ch.spells.size()
	for j in ch.spells.size():
		if ch.spells[j] is Dictionary and ch.spells[j].get("item") is Dictionary:
			at = j
			break
	ch.spells.insert(at, sp)
	return {"ok": true, "index": at}

# How many more class `name` may prepare (a wizard's book spells), or 99 when the app can't tell.
static func _prep_room(ch: Dictionary, name: String, computed: Dictionary) -> int:
	if computed.is_empty():
		return 99
	for lim in Play.prepare_limits(ch, computed):
		if str(lim.className).to_lower() == name.to_lower():
			return int(lim.max) - int(lim.count)
	return 99

# Take spell i off the character (it was learned by mistake, or swapped at a level-up).
static func remove(ch: Dictionary, i: int) -> void:
	var sp: Array = U.ag(ch, "spells")
	if i >= 0 and i < sp.size():
		sp.remove_at(i)

# Can spell i be taken off here: a class's own spell (not a subclass's always-prepared one, an
# item's, or one with uses of its own).
static func removable(ch: Dictionary, i: int) -> bool:
	var sp: Array = U.ag(ch, "spells")
	if i < 0 or i >= sp.size() or not (sp[i] is Dictionary):
		return false
	var x: Dictionary = sp[i]
	# One with uses of its own (a Mystic Arcanum), or a Lore bard's Discovery (always prepared), only when it
	# was added here.
	return (not x.get("alwaysPrepared", false) or U.dg(x, "added").get("secret", false)) and not (x.get("item") is Dictionary) and (not (x.get("uses") is Dictionary) or x.get("added") is Dictionary) and not caster(ch, str(x.get("source", ""))).is_empty()

# The places still open: [{name, cantrips, spells, secret, what}] for each class with any (spells: for a
# preparing class, how many more it may prepare; secret: a Lore bard's two beside those, from `secrets`' lists; arcana: a
# warlock's Mystic Arcanum levels with no spell yet, which the app doesn't fill by itself).
static func open(ch: Dictionary, computed := {}) -> Array:
	var out := []
	for c in casters(ch, computed):
		var nc := maxi(0, int(c.cantrips[1]) - int(c.cantrips[0]))
		var ns := maxi(0, int(c.spells[1]) - int(c.spells[0]))
		var nf := maxi(0, int(c.free[1]) - int(c.free[0]))
		var arcana: Array = c.arcana.keys().filter(func(l): return int(c.arcana[l]) == 0)
		if nc + ns + nf + arcana.size() > 0:
			out.append({"name": c.name, "level": c.level, "cantrips": nc, "spells": ns, "secret": nf, "secrets": c.secrets, "arcana": arcana, "what": c.what, "kind": c.kind})
	return out

# "2 spells for your book and 1 cantrip" (the note on the Spells tab).
static func open_text(o: Dictionary) -> String:
	var bits := []
	var ns := int(o.spells)
	if ns > 0:
		match str(o.kind):
			"book":
				bits.append("%d %s for your book" % [ns, "spell" if ns == 1 else "spells"])
			"knows":
				bits.append("%d new %s to learn" % [ns, "spell" if ns == 1 else "spells"])
			_:
				bits.append("%d more %s to prepare" % [ns, "spell" if ns == 1 else "spells"])
	var nc := int(o.cantrips)
	if nc > 0:
		bits.append("%d %s" % [nc, "cantrip" if nc == 1 else "cantrips"])
	if int(o.get("secret", 0)) > 0:
		bits.append(secret_text(int(o.secret), o.secrets))
	if U.ag(o, "arcana").size():
		bits.append(_arcanum_words(o.arcana))
	return " and ".join(bits)

# "2 spells from any class (Additional Magical Secrets)".
static func secret_text(n: int, lists: Array) -> String:
	return "%d %s from %s" % [n, "spell" if n == 1 else "spells", "any class (Additional Magical Secrets)" if "*" in lists else "the Cleric, Druid or Wizard list (Magical Discoveries)"]

# May spell e be one of those: on one of the lists, of a level it has slots for or a cantrip.
static func secret_ok(e: Dictionary, lists: Array, top: int) -> bool:
	return not e.is_empty() and int(e.get("level", 0)) <= top and ("*" in lists or (e.get("classes", []) as Array).any(func(x): return x in lists))

# The note's key: it stays hidden after "Not now" until the open places change.
static func open_key(ch: Dictionary, computed := {}) -> String:
	return ",".join(open(ch, computed).map(func(o): return "%s:%d:%d" % [o.name, o.cantrips, o.spells] + (":%d" % o.secret if int(o.secret) > 0 else "") + (":a%s" % "-".join(o.arcana.map(func(l): return str(l))) if U.ag(o, "arcana").size() else "")))

# A Refresh from D&D Beyond: the spells added here that the new download hasn't got come along.
# By the free rules' name (D&D Beyond's "Leomund's Tiny Hut" is the SRD's "Tiny Hut").
static func carry(old: Dictionary, out: Dictionary) -> void:
	var y := rules(out)
	var key := func(sp: Dictionary) -> String:
		var n := str(sp.get("name", "")).to_lower()
		var e := SrdSpells.find(n, y)
		return "%s|%s" % [str(e.name).to_lower() if not e.is_empty() else n, str(sp.get("source", "")).to_lower()]
	var have_new := {}
	for sp in U.ag(out, "spells"):
		if sp is Dictionary:
			have_new[key.call(sp)] = true
	for sp in U.ag(old, "spells"):
		if sp is Dictionary and sp.get("added") is Dictionary and not have_new.has(key.call(sp)):
			if not (out.get("spells") is Array):
				out["spells"] = []
			out.spells.append(sp.duplicate(true))
