# What a character can do with a bonus action, from the sheet, for the turn strip's Bonus action
# list (the user's pick, 2026-12-08: A in mockups/shots/app/bonus-action-options.png; ui/turn_ui.gd
# _bonus_list). Each entry says what it does and how many uses are left, and its button does it:
# Second Wind heals, Rage switches on, Healing Light and potions heal you or another player.
# The app counts, it never stops anyone: an entry with no uses left is greyed but still tappable.
#
# Entry: {id, name, group ("Features" | "Spells" | "Items"), line, note, btns: [labels], kind,
#   uses: {key, max, left} or {}, ok, turn ("bonus", or "action" for a 2014 potion), and by kind:
#   heal (roll: yourself), pool (die, most: dice from a pool, you or another player), rage,
#   move (Dash / Disengage / Hide / Dodge), spell (spell: its index), potion (item: its id, roll),
#   temp (temporary hit points: temp, the dice), aim (Steady Aim),
#   hands (Lay on Hands: its window, ui/lay_hands.gd), sense (a 2024 paladin's Divine Sense: ui/channel.gd),
#   innate (Innate Sorcery on), give (die: Bardic Inspiration to another player), use (spend one use), mark (nothing to spend)}.
#   reach: feet, for one that can go to another player (Healing Light 60, a potion 5).
#   paid: the buttons that spend a use, when others on the row are free (a 2024 monk's: _focus); no
#   paid: every button does. temp: dice of temporary hit points a paid one gives.
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Play := preload("res://core/play.gd")
const Effects := preload("res://core/effects.gd")
const SRDItems := preload("res://core/srd_items.gd")
const HealTo := preload("res://core/heal_to.gd")
const LayHands := preload("res://core/lay_hands.gd")
const ItemPlay := preload("res://core/item_play.gd")

# The bonus actions the app knows how to do, by feature name (SRD 5.1 / 5.2 classes, plus the
# Celestial warlock's Healing Light, the Friday table's).
const KNOWN := ["Second Wind", "Rage", "Cunning Action", "Healing Light", "Bardic Inspiration",
	"Flurry of Blows", "Patient Defense", "Step of the Wind", "Innate Sorcery",
	"Adrenaline Rush", "Large Form", "Draconic Flight", "Dragon Wings", "Holy Nimbus", "Empty Body", "Wholeness of Body", "Steady Aim", "Vanish", "Tireless", "Nature's Veil", "Intimidating Presence"]

# Words in a feature's text that make it a bonus action ("As a bonus action, you can…").
const SNIFF := "(?i)\\b(?:as a|use a|use your|take a|spend a) bonus action\\b"

static func rules(ch: Dictionary) -> String:
	return Edition.of(ch)

# potion: the table's rule (core/table_net.gd house_rule): "bonus" (the first potion a turn is the
# bonus action; the user's table, 2026-12-08), "action", or "" and "srd" for the rules (2014: the action).
static func options(ch: Dictionary, computed: Dictionary, potion := "") -> Array:
	if potion == "srd":
		potion = ""
	var out := []
	var seen := {}
	var feats := {}
	for f in U.ag(ch, "features"):
		feats[str(f.get("name", ""))] = f
	var res := {}  # resource name → tracker
	for tr in Play.trackers(ch):
		if tr.kind == "resource":
			res[str(tr.name)] = tr
	# 2024's Monk has the three under one feature, Monk's Focus (SRD 5.2: "Flurry of Blows. You can
	# expend 1 Focus Point…"): its rows by their names, and no plain row of its own (Duet's SRD gaps,
	# 2026-12-20, #17).
	for mf in ["Monk's Focus", "Monk’s Focus"]:
		if feats.has(mf):
			for k in ["Flurry of Blows", "Patient Defense", "Step of the Wind"]:
				if not feats.has(k):
					feats[k] = {"name": k}
			seen[mf] = true
	# Known features first, in a steady order.
	for n in KNOWN:
		if feats.has(n) or res.has(n):
			var e := _known(ch, computed, n, res)
			if not e.is_empty():
				out.append(e)
				seen[n] = true
	# Lay on Hands (core/lay_hands.gd): a bonus action by the 2024 rules; 2014's is an action, in that
	# list (ui/turn_ui.gd). By its pool, whatever the sheet calls it, and no plain row for its feature.
	var lh := LayHands.pool(ch)
	if not lh.is_empty():
		if LayHands.turn(ch) == "bonus":
			var e := _entry("Lay on Hands", "Features", "Touch: heal up to %d hit points · 5 of them end Poisoned" % LayHands.left(ch), "hands", _uses(lh))
			e.btns = ["Choose ›"]
			out.append(e)
		for n in feats.keys() + res.keys():
			if LayHands.is_name(str(n)):
				seen[n] = true
	# A 2024 paladin's Divine Sense (core/oath.gd): a use of Channel Divinity, in its window (ui/channel.gd).
	var oath = load("res://core/oath.gd")
	if oath.SENSE in oath.options(ch):
		var e := _entry("Divine Sense", "Features", "Channel Divinity: where celestials, fiends and undead are within 60 ft, for 10 minutes", "sense", _uses(oath.pool(ch)))
		e.btns = ["Choose ›"]
		out.append(e)
		for n in feats.keys() + res.keys():
			if str(n).ends_with("Divine Sense") or str(n) == "Channel Divinity" or str(n) == "Channel Divinity (Paladin)":
				seen[n] = true
	# Quickened Spell (Metamagic; Duet's SRD gaps, 2026-12-20, #15; the owner's design): with its feature
	# (any name with "Quickened Spell" in it, as D&D Beyond's Metamagic picks come) and a Sorcery Points
	# counter, a row whose button opens your action spells (ui/turn_ui.gd _spell_list "quick"); the cast
	# takes the bonus action and 2 points (ui/sheet.gd _cast quick).
	var quick := ""
	for n in feats:
		if str(n).contains("Quickened Spell"):
			quick = str(n)
	var sorc := _sorcery(res)
	if quick != "" and not sorc.is_empty():
		var e := _entry("Quickened Spell", "Features", "%d sorcery points: cast an action spell as your bonus action" % QUICK_COST, "quicken", _uses(sorc))
		e.btns = ["Pick a spell"]
		e.ok = int(e.uses.get("left", 0)) >= QUICK_COST
		if not e.ok:
			e.note = "Not enough sorcery points: it takes %d (%d left)" % [QUICK_COST, int(e.uses.get("left", 0))]
		out.append(e)
		seen[quick] = true
		seen["Quickened Spell"] = true
	# Font of Magic (core/slots_back.gd): points into a slot takes the bonus action, and by the 2014 rules a slot into
	# points does too. D&D Beyond's own rows for it ("Flexible Casting: …") only counted.
	var magic: Dictionary = load("res://core/slots_back.gd").magic(ch)
	if not magic.is_empty():
		var e := _entry("Font of Magic", "Features", "Sorcery points into a spell slot, or a slot into points", "magic", _uses(sorc))
		e.btns = ["Choose ›"]
		e.ok = magic.make.any(func(x): return x.ok) or magic.give.any(func(x): return int(x.gain) > 0)
		if magic.free:
			e.note = "A slot into points takes no action"
		out.append(e)
		for n in feats.keys() + res.keys():
			if str(n).begins_with("Font of Magic") or str(n).begins_with("Flexible Casting"):
				seen[n] = true
	# Wild Shape (the user, 2026-12-09: the Friday druid "always uses the shape shift just for the
	# animal temp HP boost"): a bonus action in 2024, and for a Moon druid in 2014 (Combat Wild Shape);
	# otherwise it takes the Action (ui/turn_ui.gd has it there too). Its button opens the beasts
	# (ui/wild_shape.gd). A 2024 sheet at a 2014 table (the first game, 2026-12-11: the druid's Bonus
	# action → Wild Shape opened nothing): D&D Beyond's "Bonus Action" use must not become a plain row
	# that spends a use with no beast, so the row stays, saying it takes the Action (as a potion does).
	if Play.druid_level(ch) >= 2:
		var wk := Play.wild_key(ch)
		var wtr: Dictionary = {}
		for tr in Play.trackers(ch):
			if str(tr.key) == wk:
				wtr = tr
		var sh: Dictionary = Play.shape(ch)
		var e := _entry("Wild Shape", "Features", ("You're a %s: leave the shape, or take another" % str(sh.name)) if not sh.is_empty() else "Become a beast: its temporary hit points, its picture on your token", "shape", _uses(wtr))
		e.btns = ["Choose ›"]
		var wild: Dictionary = load("res://core/slots_back.gd").wild(ch).get("slot", {})  # none left: Wild Resurgence, no action
		if not wild.is_empty():
			e.btns.append(FONT % int(wild.level))
			e.ok = true  # (Choose says there's none)
		if not (rules(ch) == "2024" or Play.moon_druid(ch)):
			e.turn = "action"
			e.note = "2014 rules: Wild Shape takes your Action (a Moon druid's is a bonus action)"
		out.append(e)
		for n in ["Wild Shape", "Combat Wild Shape", "Circle Forms"]:
			seen[n] = true
	# Other uses whose activation is a bonus action (D&D Beyond's, or the PDF's).
	var rlist := U.ag(ch, "resources")
	for i in rlist.size():
		var r: Dictionary = rlist[i]
		var n := str(r.get("name", ""))
		if seen.has(n) or not str(r.get("activation", "")).to_lower().contains("bonus"):
			continue
		seen[n] = true
		out.append(_entry(n, "Features", _first_line(r.get("description", feats.get(n, {}).get("description", ""))), "use", _uses(res.get(n, {}))))
	# Features that say so in their text, or whose activation is one.
	var re := RegEx.create_from_string(SNIFF)
	for f in U.ag(ch, "features"):
		var n := str(f.get("name", ""))
		if seen.has(n) or n == "":
			continue
		var txt := plain(f.get("description", ""))
		if not (str(f.get("activation", "")).to_lower().contains("bonus") or re.search(txt) != null):
			continue
		seen[n] = true
		var tr: Dictionary = res.get(n, {})
		var e := _entry(n, "Features", _first_line(txt), "use" if not tr.is_empty() else "mark", _uses(tr))
		if n.begins_with("Martial Arts") and arts_off(ch) != "":
			e.note = arts_off(ch)
			e.ok = false
		out.append(e)
	# The off-hand attack (two-weapon fighting; the user, 2026-12-11: "build out bonus actions a bit"):
	# with two light weapons (2014: melee), after the Attack action, the other one, its damage without the
	# ability modifier (core/engine.gd "offhand"). Its button picks which (ui/turn_ui.gd).
	var light := []
	var held := 0  # a stack (Dagger × 2) counts as two
	for a in computed.get("attacks", []) if computed.get("attacks") is Array else []:
		if a is Dictionary and a.has("offhand"):
			light.append(a)
			held += int(a.get("qty", 1))
	if held >= 2:
		var e := _entry("Off-hand attack", "Attacks", "After you take the Attack action with a light weapon: one attack with the other (%s)" % (
			"Two-Weapon Fighting: your modifier to damage too" if Effects.has_feature(ch, "Two-Weapon Fighting") else "no ability modifier to its damage"), "offhand", {})
		e.btns = ["Attack ›"]
		e.weapons = light
		if light[0].has("offhandNo"):
			e["hand_no"] = "Your %s is in your other hand: put it away first (Gear)" % str(light[0].offhandNo)
			e.note = e.hand_no
		out.append(e)
	# A weapon that attacks with the bonus action, whatever the action was: "one attack with it as a bonus action on each
	# of your turns" (Scimitar of Speed); a Dancing Sword flies up to 30 ft and attacks something within 5 ft of itself.
	for it in U.ag(ch, "items"):
		var flies: bool = str(it.get("name", "")).begins_with("Dancing ")  # 2024's "Dancing Longsword"
		if not (flies or str(it.get("name", "")) == "Scimitar of Speed") or (U.truthy(it.get("requiresAttunement")) and not U.truthy(it.get("attuned"))):
			continue
		for a in computed.get("attacks", []).filter(func(x): return str(x.get("item", "")) == str(it.get("id", "-"))) if computed.get("attacks") is Array else []:
			var e := _entry(str(a.name), "Attacks", "It flies up to 30 ft and attacks a creature within 5 ft of it" if flies else "One attack with it", "item_atk", {})
			e.btns = ["Attack"]
			e.attack = a.merged({"flies": 35}) if flies else a
			out.append(e)
	# Spells cast with a bonus action: prepared ones, cantrips, and those with their own uses.
	var sp: Array = computed.get("spells", []) if computed.get("spells") is Array else U.ag(ch, "spells")
	for i in sp.size():
		var s: Dictionary = sp[i]
		if not str(s.get("castingTime", "")).to_lower().contains("bonus") or s.get("item") is Dictionary:
			continue  # (one from an item is cast from FROM YOUR ITEMS)
		var own: bool = s.get("uses") is Dictionary and U.num(s.uses.get("max")) > 0
		if int(U.num(s.get("level"))) > 0 and not s.get("prepared", false) and not own:
			continue
		var e := _entry(str(s.get("name", "")), "Spells", _spell_line(ch, i, s), "spell", {})
		e.btns = ["Cast"]
		e.spell = i
		e.spell_src = str(s.get("source", ""))  # with its name: found again at the tap (sheet._spell_again)
		e.ok = Play.can_cast(ch, i) if i < U.ag(ch, "spells").size() else true
		out.append(e)
	# Expeditious Retreat while it lasts, both years: Dash as a bonus action on each of your turns.
	if load("res://core/srd_spells.gd").called(Play.concentration(ch)) == "Expeditious Retreat":
		var e := _entry("Dash (Expeditious Retreat)", "Spells", "Dash", "move", {})
		e.btns = ["Dash"]
		out.append(e)
	# 2024's Conjure Woodland Beings: "you can take the Disengage action as a Bonus Action for the spell's duration".
	if rules(ch) == "2024" and Play.concentration(ch) == "Conjure Woodland Beings":
		var e := _entry("Conjure Woodland Beings", "Spells", "Disengage, while you concentrate on it", "move", {})
		e.btns = ["Disengage"]
		out.append(e)
	# Healing potions (and anything else that "regains XdY hit points").
	var r24 := rules(ch) == "2024"
	for it in U.ag(ch, "items"):
		var u: Dictionary = SRDItems.use_of(it)
		if str(u.get("kind", "")) != "heal" or it.get("charges") is Dictionary:
			continue
		var q := int(U.num(it.get("quantity", 1)))
		var e := _entry("%s%s" % [str(it.get("name", "")), (" ×%d" % q) if q > 1 else ""], "Items",
			"Heal %s · you, or a player next to you" % str(u.roll), "potion", {})
		# A salve isn't drunk, and the table's rule is about potions: it takes the Action (2014's Restorative
		# Ointment: "As an action, one dose of the ointment can be swallowed or applied to the skin"),
		# unless its own words say a bonus action.
		var salve := not SRDItems.is_potion(it)
		e.btns = ["Use" if salve else "Drink"]
		e.salve = salve
		e.item = str(it.get("id", ""))
		e.roll = str(u.roll)
		e.cure = U.ag(u, "cure")
		if e.cure.size():
			e.line = "Heal %s, ends Poisoned · you, or a player next to you%s" % [str(u.roll),
				" · %d dose%s left" % [int(it.doses), "" if int(it.doses) == 1 else "s"] if int(U.num(it.get("doses"))) > 0 else ""]
		e.ally = true
		e.reach = 5
		e.ok = q > 0
		if salve:
			if not str(it.get("description", "")).to_lower().contains("bonus action"):
				e.turn = "action"
				e.note = "It takes your action"
		elif potion == "action" or (potion == "" and not r24):
			e.turn = "action"
			e.note = "2014 rules: drinking takes your action" if potion == "" else "The DM's rule: drinking takes your action"
		out.append(e)
	# Potions that last (core/item_play.gd; the user, 2026-12-13: "status (items in play) and if it
	# applies, listed as a bonus action"): the same turn rule as a healing potion; for you only.
	for it in U.ag(ch, "items"):
		var n := str(it.get("name", ""))
		if not ItemPlay.lasts(it, ItemPlay.year_of(ch)) or n.begins_with("Oil") or n.begins_with("Antitoxin"):
			continue  # an oil takes minutes to put on: not in a fight (Antitoxin: a row in Use an object, core/gear_use.gd)
		var q := int(U.num(it.get("quantity", 1)))
		if q <= 0:
			continue
		var e := _entry("%s%s" % [n, (" ×%d" % q) if q > 1 else ""], "Items", _first_line(ItemPlay.preview(ch, it)), "potion", {})
		e.btns = ["Drink"]
		e.item = str(it.get("id", ""))
		e.lasting = true
		if potion == "action" or (potion == "" and not r24):
			e.turn = "action"
			e.note = "2014 rules: drinking takes your action" if potion == "" else "The DM's rule: drinking takes your action"
		out.append(e)
	# Items switched on or off with a bonus action (the user's pick B, 2026-12-13): Flame Tongue,
	# Boots of Speed, a Sun Blade's blade, an Animated Shield, a ring's visibility.
	for w in ItemPlay.switches(ch):
		var we: Dictionary = w.e
		var turn := str(we.get("off" if w.on else "on", ""))
		if turn != "bonus":
			continue
		var verbs: Array = we.get("verbs", ["Switch on", "Switch off"])
		var e := _entry(str(w.name), "Items", ("On now: %s." % str(we.get("state", "on"))) if w.on else _first_line(str(we.get("text", ""))), "item_on", {})
		e.btns = [str(verbs[1] if w.on else verbs[0])]
		e.item = str(w.id)
		e.on = not w.on  # what the button does
		e.note = ItemPlay.switch_note(ch, str(w.id), we)
		e.ok = w.on or ItemPlay.switch_no(ch, str(w.id), we) == ""
		out.append(e)
	# Not ready yet (not attuned, or not in hand): said, with its card to attune or equip it.
	for w in ItemPlay.switch_waits(ch):
		if str((w.e as Dictionary).get("on", "")) != "bonus":
			continue
		var e := _entry(str(w.name), "Items", ("Not attuned yet: attune to it (it takes a short rest) to use it." if w.why == "attune" else "Not in hand: equip it to use it."), "item_ready", {})
		e.btns = ["Attune" if w.why == "attune" else "Equip"]
		e.item = str(w.id)
		out.append(e)
	return out

# What keeps a monk's Martial Arts away, in words ("" nothing): armor, a shield, or an equipped weapon that
# isn't a monk weapon (core/engine.gd arts_block, which the die and Dexterity go by too).
static func arts_off(ch: Dictionary) -> String:
	var no: Dictionary = load("res://core/engine.gd").arts_block(ch)
	if no.is_empty():
		return ""
	return ("Only with monk weapons: your %s is equipped" if no.weapon else "Only without armor or a shield: you have %s on") % no.name

# How many unarmed strikes Flurry of Blows gives: two; three from level 10 in 2024 (Heightened Focus).
static func flurry(ch: Dictionary) -> int:
	return 3 if rules(ch) == "2024" and Effects.class_level(ch, "Monk") >= 10 else 2

static func _entry(n: String, group: String, line: String, kind: String, uses: Dictionary) -> Dictionary:
	return {"id": group.substr(0, 1).to_lower() + ":" + n, "name": n, "group": group, "line": line, "note": "", "btns": ["Use"],
		"kind": kind, "uses": uses, "ok": uses.is_empty() or int(uses.left) > 0, "turn": "bonus", "ally": false}

static func _uses(tr: Dictionary) -> Dictionary:
	if tr.is_empty() or int(tr.get("max", 0)) <= 0:
		return {}
	return {"key": str(tr.key), "max": int(tr.max), "left": maxi(0, int(tr.max) - int(tr.used)), "reset": str(tr.get("reset", ""))}

# Font of Inspiration's button on Bardic Inspiration's row, with the slot's level (core/class_play.gd font).
const FONT := "+1 for a level %d slot"

# No use left of what sorcery points can pay for (core/effects.gd POINTS): the row says so, and works with enough.
static func _for_points(ch: Dictionary, e: Dictionary, n: String) -> void:
	var pts := Effects.points_for(ch, n)
	if pts.is_empty():
		return
	var left := maxi(0, int(pts.max) - int(pts.used))
	e.ok = left >= int(Effects.POINTS[n])
	e.note = "No uses left: it takes %s (%d left)" % [Effects.points_word(n), left]

# Quickened Spell's cost (SRD 5.1 and 5.2: "you can spend 2 sorcery points to change the casting time
# to 1 bonus action for this casting").
const QUICK_COST := 2

# The Sorcery Points counter (D&D Beyond's names, core/level_up.gd USES: Sorcery Points, Font of Magic).
static func _sorcery(res: Dictionary) -> Dictionary:
	for n in res:
		var l := str(n).to_lower()
		if l.contains("sorcery point") or l.begins_with("font of magic"):
			return res[n]
	return {}

# The Sorcery Points tracker for a sheet ({} without one).
static func sorcery(ch: Dictionary) -> Dictionary:
	var res := {}
	for tr in Play.trackers(ch):
		if tr.kind == "resource":
			res[str(tr.name)] = tr
	return _sorcery(res)

# A spell Quickened Spell can change: a casting time of 1 action (SRD 5.1: "a spell that has a casting
# time of 1 action"; 5.2: "of an action"), not a bonus action, a reaction or longer.
static func quick_ok(sp: Dictionary) -> bool:
	return RegEx.create_from_string("(?i)^\\s*1?\\s*action\\b").search(str(sp.get("castingTime", ""))) != null

static func _ki(res: Dictionary) -> Dictionary:
	for n in res:
		var l := str(n).to_lower()
		if l == "ki" or l.begins_with("ki ") or l.contains("focus point") or l.begins_with("monk's focus") or l.begins_with("monk’s focus"):
			return res[n]
	return {}

static func _known(ch: Dictionary, computed: Dictionary, n: String, res: Dictionary) -> Dictionary:
	var tr: Dictionary = res.get(n, {})
	match n:
		"Second Wind":
			var lv := maxi(1, Effects.class_level(ch, "Fighter"))
			var e := _entry(n, "Features", "Heal yourself 1d10 + %d" % lv, "heal", _uses(tr))
			e.roll = "1d10+%d" % lv
			return e
		# An Open Hand monk's (6). 2014: "As an action, you can regain hit points equal to three times your monk
		# level", once a long rest. 2024: a bonus action, "roll your Martial Arts die. You regain a number of Hit
		# Points equal to the number rolled plus your Wisdom modifier (minimum of 1)".
		"Wholeness of Body":
			var y24 := rules(ch) == "2024"
			var wis := int(computed.get("abilities", {}).get("wis", {}).get("mod", 0)) if computed.get("abilities") is Dictionary else 0
			var roll := ("1d%d%+d" % [load("res://core/engine.gd").martial_arts_die(ch), wis]) if y24 else str(3 * Effects.class_level(ch, "Monk"))
			var e := _entry(n, "Features", "Heal yourself " + roll.replace("+", " + ").replace("-", " − "), "heal", _uses(tr))
			e.roll = roll
			e.least = 1
			if not y24:
				e.turn = "action"
				e.note = "2014 rules: it takes your Action"
			return e
		"Rage":
			var b := Effects.rage_bonus(ch)
			var e := _entry(n, "Features", "+%d melee damage · resist bludgeoning, piercing, slashing" % b, "rage", _uses(tr))
			if Effects.is_on(ch, "Rage") and Edition.is_2024(ch):
				# 2024: a bonus action keeps it going until the end of your next turn (Duet's night list,
				# 2026-12-20); an attack or a Grapple or Shove does too.
				e.line = "Raging now · keep it going until the end of your next turn"
				e.btns = ["Keep raging"]
				e.uses = {}
				e.ok = true
			elif Effects.is_on(ch, "Rage"):
				e.note = "Raging now"
				e.ok = false
			return e
		"Innate Sorcery":
			var e := _entry(n, "Features", "For a minute: +1 to your Sorcerer spells' save DC, advantage on their attack rolls", "innate", _uses(tr))
			e.btns = ["Start"]
			if Effects.is_on(ch, n):
				e.note = "On now"
				e.ok = false
			elif not e.ok:
				_for_points(ch, e, n)  # level 7: 2 sorcery points when no use is left
			return e
		"Dragon Wings":
			var y24: bool = rules(ch) == "2024"
			var e := _entry(n, "Features", "For an hour: a fly speed of 60 ft" if y24 else "A fly speed equal to your speed, until you put them away", "form", _uses(tr) if y24 else {})
			e.btns = ["Start"]
			if Effects.is_on(ch, n):
				e.note = "On now"
				e.ok = false
			elif not e.ok:
				_for_points(ch, e, n)
			return e
		"Holy Nimbus":  # 2014 an action, 2024 a bonus action
			var y24: bool = rules(ch) == "2024"
			var e := _entry(n, "Features", "For %s: radiant damage to each enemy that starts its turn in your %s" % (["10 minutes", "Aura of Protection"] if y24 else ["a minute", "light, 30 ft"]), "form", _uses(tr))
			e.btns = ["Start"]
			if not y24:
				e.turn = "action"
				e.note = "It takes your Action"
			if Effects.is_on(ch, n):
				e.note = "On now"
				e.ok = false
			elif not e.ok:
				_for_points(ch, e, n)
			return e
		"Empty Body":  # a 2014 monk's (18): an action
			var cost: int = Effects.TOGGLES[n].points
			var e := _entry(n, "Features", "%d ki points: a minute Invisible, with resistance to all damage but force" % cost, "form", _uses(_ki(res)))
			e.btns = ["Start"]
			e.turn = "action"
			e.ok = int(e.uses.get("left", 0)) >= cost and not Effects.is_on(ch, n)
			e.note = "On now" if Effects.is_on(ch, n) else ("It takes your Action" if e.ok else "Not enough ki points: it takes %d (%d left)" % [cost, int(e.uses.get("left", 0))])
			return e
		"Intimidating Presence":  # a 2024 Berserker's (14; core/class_play.gd DREAD); 2014's is an action (ui/turn_ui.gd)
			if rules(ch) != "2024":
				return {}
			var e := _entry(n, "Features", "Each creature you choose within 30 ft: a WIS save, or Frightened for a minute", "dread", _uses(tr))
			e.btns = ["Choose ›"]
			if not e.ok and int(res.get("Rage", {}).get("max", 0)) > int(res.get("Rage", {}).get("used", 0)):
				e.ok = true
				e.note = "Used: once more takes a Rage"
			return e
		"Nature's Veil":  # a 2024 ranger's (14)
			var e := _entry(n, "Features", "Invisible until the end of your next turn", "veil", _uses(tr))
			if Play.has_condition(ch, "Invisible"):
				e.note = "You're Invisible now"
			return e
		# 2024's orc, goliath and dragonborn (SRD section 2, 2026-12-24: each was a plain row that spent a use
		# and did nothing).
		"Adrenaline Rush":
			var pb := int(U.num(computed.get("profBonus", 2)))
			var e := _entry(n, "Features", "Dash, and %d temporary HP" % pb, "move", _uses(tr))
			e.btns = ["Dash"]
			e.temp = str(pb)
			return e
		"Large Form", "Draconic Flight":
			var e := _entry(n, "Features", "For 10 minutes: Large, advantage on Strength checks, 10 ft more speed" if n == "Large Form"
				else "For 10 minutes: wings, a fly speed equal to your speed", "form", _uses(tr))
			e.btns = ["Start"]
			if Effects.is_on(ch, n):
				e.note = "On now"
				e.ok = false
			return e
		"Cunning Action":
			var e := _entry(n, "Features", "Dash, Disengage or Hide", "move", {})
			e.btns = ["Dash", "Disengage", "Hide"]
			return e
		# A 2024 rogue's (3; core/class_play.gd aim_no) and a 2014 ranger's (14: "you can use the Hide action as a
		# bonus action on your turn").
		"Steady Aim":
			var e := _entry(n, "Features", "Advantage on your next attack this turn · then no moving", "aim", {})
			e.btns = ["Aim"]
			return e
		"Vanish":
			var e := _entry(n, "Features", "Hide", "move", {})
			e.btns = ["Hide"]
			return e
		# A 2024 ranger's (10): "As a Magic action, you can give yourself a number of Temporary Hit Points equal to
		# 1d8 plus your Wisdom modifier (minimum of 1)", WIS times a long rest.
		"Tireless":
			if tr.is_empty():
				return {}
			var wis := int(computed.get("abilities", {}).get("wis", {}).get("mod", 0)) if computed.get("abilities") is Dictionary else 0
			var e := _entry(n, "Features", "1d8 %s %d temporary HP" % ["+" if wis >= 0 else "−", absi(wis)], "temp", _uses(tr))
			e.temp = "1d8%+d" % wis
			e.turn = "action"
			e.note = "It takes your Action"
			return e
		"Healing Light":
			var cha := int(computed.get("abilities", {}).get("cha", {}).get("mod", 1)) if computed.get("abilities") is Dictionary else 1
			var e := _entry(n, "Features", "Heal someone within 60 ft · your d6 pool", "pool", _uses(tr))
			e.die = 6
			e.most = maxi(1, cha)
			e.ally = true
			e.reach = 60
			return e
		"Bardic Inspiration":
			var bl := Effects.class_level(ch, "Bard")
			var die := 12 if bl >= 15 else (10 if bl >= 10 else (8 if bl >= 5 else 6))
			var e := _entry(n, "Features", "Give another player a d%d to add to a roll" % die, "give", _uses(tr))
			e.die = die
			e.ally = true
			e.only_ally = true
			e.reach = 60
			var font: Dictionary = load("res://core/class_play.gd").font(ch)  # 2024: a slot for one use, no action
			if not font.is_empty():
				e.btns = ["Use", FONT % int(font.level)]
				e.ok = true  # (with none left, Use says so)
			return e
		"Flurry of Blows", "Patient Defense", "Step of the Wind":
			var ki := _ki(res)
			if rules(ch) == "2024":
				return _focus(ch, n, _uses(ki))
			var e := _entry(n, "Features", {"Flurry of Blows": "1 ki: two unarmed strikes after the Attack action",
				"Patient Defense": "1 ki: the Dodge action", "Step of the Wind": "1 ki: Dash or Disengage, jump twice as far"}[n],
				"use" if n == "Flurry of Blows" else "move", _uses(ki))
			e.btns = {"Flurry of Blows": ["Use"], "Patient Defense": ["Dodge"], "Step of the Wind": ["Dash", "Disengage"]}[n]
			return e
	return {}

# A 2024 monk's row (SRD 5.2, Monk's Focus). Patient Defense: "You can take the Disengage action as a
# Bonus Action. Alternatively, you can expend 1 Focus Point to take both the Disengage and the Dodge
# actions as a Bonus Action." Step of the Wind: "You can take the Dash action as a Bonus Action.
# Alternatively, you can expend 1 Focus Point to take both the Disengage and Dash actions as a Bonus
# Action, and your jump distance is doubled for the turn." Heightened Focus (level 10): the paid Patient
# Defense gives "Temporary Hit Points equal to two rolls of your Martial Arts die", the paid Step of the
# Wind takes a willing creature along. Two buttons, the paid one with a dot (the user's pick, 2026-12-22:
# A in mockups/shots/app/monk-focus-options.jpg). The free ones work with no points left, so the row is ok.
static func _focus(ch: Dictionary, n: String, uses: Dictionary) -> Dictionary:
	var e := _entry(n, "Features", "", "use" if n == "Flurry of Blows" else "move", uses)
	var high := Effects.class_level(ch, "Monk") >= 10
	match n:
		"Flurry of Blows":
			e.line = "1 focus point: %s unarmed strikes" % ("three" if flurry(ch) == 3 else "two")
			e.paid = ["Use"]
		"Patient Defense":
			e.line = "Free: Disengage · 1 focus point: Disengage and Dodge"
			e.btns = ["Disengage", "Disengage + Dodge"]
			e.paid = ["Disengage + Dodge"]
			e.ok = true
			if high:
				e.temp = "2d%d" % load("res://core/engine.gd").martial_arts_die(ch)
				e.note = "With the point: %s temporary HP (Heightened Focus)" % e.temp
		"Step of the Wind":
			e.line = "Free: Dash · 1 focus point: Dash and Disengage, jump twice as far"
			e.btns = ["Dash", "Dash + Disengage"]
			e.paid = ["Dash + Disengage"]
			e.ok = true
			if high:
				e.note = "With the point: a willing creature within 5 ft moves with you (Heightened Focus)"
	return e

# Whether a button of this row spends one of its uses.
static func pays(e: Dictionary, b: String) -> bool:
	return not e.has("paid") or b in e.paid

# Whether a turn's list of what was done (core/table_net.gd my_turn did) has this one, alone or with
# another: "Dodge", "Haste: Disengage", "Bonus: Patient Defense: Disengage + Dodge".
static func did(list, what: String) -> bool:
	if not (list is Array):
		return false
	for x in list:
		if what in str(x).get_slice(": ", str(x).get_slice_count(": ") - 1).split(" + "):
			return true
	return false

# A spell's row: what it does, concentration, what it costs.
static func _spell_line(ch: Dictionary, i: int, s: Dictionary) -> String:
	var parts := []
	var c: Dictionary = s.get("computed", {}) if s.get("computed") is Dictionary else {}
	if c.get("damage") is Dictionary:
		parts.append(str(c.damage.get("text", "")))
	elif HealTo.spell_expr(ch, s) != "":
		parts.append("Heals " + (HealTo.spell_expr(ch, s) if HealTo.spell_expr(ch, s) != "all" else "all their hit points"))
	elif str(c.get("rangeText", "")) != "":
		parts.append(str(c.rangeText))
	if s.get("concentration", false):
		parts.append("Concentration")
	var lv := int(U.num(s.get("level")))
	# Its free casts while they last (2024's Favored Enemy counter by its name), then its slots
	# (2024; Duet's SRD gaps, 2026-12-20, #23).
	var fc := Play.free_cast(ch, s)
	var opts: Array = Play.cast_options(ch, i) if lv > 0 and i < U.ag(ch, "spells").size() else []
	if lv == 0:
		parts.append("cantrip")
	elif not fc.is_empty() and (int(fc.left) > 0 or opts.is_empty()):
		parts.append(("%d of %d left" if str(fc.key) == "own" else str(fc.name) + ": %d of %d left") % [int(fc.left), int(fc.max)])
	elif i < U.ag(ch, "spells").size():
		if opts.size():
			var o: Dictionary = opts[0]
			for x in opts:
				if x.left > 0:
					o = x
					break
			parts.append("%s (%d left)" % ["a pact slot" if o.pact else "a level %d slot" % int(o.level), int(o.left)])
	return " · ".join(parts.filter(func(x): return str(x) != ""))

# The sentence that says "bonus action" (else the first), short enough for a row.
static func _first_line(html) -> String:
	var t := plain(html).replace("\n", " ")
	var pick := ""
	for s in t.split(". "):
		if s.to_lower().contains("bonus action"):
			pick = s
			break
	if pick == "":
		pick = t.split(". ")[0] if t != "" else ""
	pick = pick.strip_edges().trim_suffix(".")
	return pick if pick.length() <= 70 else pick.left(67).strip_edges() + "…"

static func plain(html) -> String:
	var t := str(html if html != null else "")
	t = RegEx.create_from_string("(?i)<br\\s*/?>|</p>|</li>").sub(t, "\n", true)
	t = RegEx.create_from_string("<[^>]+>").sub(t, "", true)
	return t.replace("**", "").replace("&nbsp;", " ").replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">").replace("&#39;", "'").replace("&quot;", "\"").replace("&rsquo;", "'").strip_edges()

# ---------- doing it ----------

# Spend n of an entry's uses (none to spend: true).
static func spend(ch: Dictionary, e: Dictionary, n := 1) -> bool:
	var u: Dictionary = e.get("uses", {})
	if u.is_empty():
		return true
	var left := left_of(ch, str(u.key))
	if left <= 0:
		return false
	var mx := int(u.max)
	Play.set_used(ch, str(u.key), mx - left + mini(n, left))
	return true

static func left_of(ch: Dictionary, key: String) -> int:
	for tr in Play.trackers(ch):
		if str(tr.key) == key:
			return maxi(0, int(tr.max) - int(tr.used))
	return 0

# One of an item gone (a potion drunk or given). False when none is left.
static func take_item(ch: Dictionary, id: String) -> bool:
	var it = Play.item(ch, id)
	if not (it is Dictionary) or int(U.num(it.get("quantity", 1))) <= 0:
		return false
	Play.take_one(it)
	return true

# How many dice a pool use may spend now: its most at once, and what's left.
static func pool_most(ch: Dictionary, e: Dictionary) -> int:
	var u: Dictionary = e.get("uses", {})
	var most := int(e.get("most", 1))
	return mini(most, left_of(ch, str(u.key))) if not u.is_empty() else most
