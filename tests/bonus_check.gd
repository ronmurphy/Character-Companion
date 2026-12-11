# The turn strip's Bonus action list (core/bonus.gd; the user's pick, 2026-12-08: A in
# mockups/shots/app/bonus-action-options.png): what each character's sheet gives, and what each
# button spends. Tamsin from the sample, and made-up copies of him as a fighter, a barbarian, a
# rogue, a monk and a bard.
#   godot --headless --path app -s res://tests/bonus_check.gd -- ../samples/ddb-100000001.json
extends SceneTree

const Bonus := preload("res://core/bonus.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Effects := preload("res://core/effects.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func opts(ch: Dictionary) -> Array:
	return Bonus.options(ch, Rules.compute(ch))

func by_name(ch: Dictionary, n: String) -> Dictionary:
	for e in opts(ch):
		if str(e.name) == n:
			return e
	return {}

# Tamsin as another class: his features and uses swapped for these.
func as_class(base: Dictionary, cls: String, lv: int, feats: Array, res: Array) -> Dictionary:
	var ch: Dictionary = base.duplicate(true)
	ch.classes = [{"name": cls, "level": lv, "hitDie": 10, "subclass": null}]
	ch.features = feats.map(func(f): return {"name": f[0], "kind": "class", "source": cls, "description": f[1]})
	ch.resources = res.map(func(r): return {"name": r[0], "max": r[1], "used": 0, "reset": r[2], "activation": r[3] if r.size() > 3 else ""})
	ch.spells = []
	ch.items = ch.items.filter(func(i): return not str(i.get("name", "")).begins_with("Potion"))
	return ch

func _init() -> void:
	var path: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "../samples/ddb-100000001.json"
	var kh: Dictionary = ImportDDB.convert(JSON.parse_string(FileAccess.get_file_as_string(path)))

	# Tamsin: Healing Light (his d6 pool), Misty Step (Fey Step's), two potions.
	eq("Tamsin's list", opts(kh).map(func(e): return "%s/%s/%s" % [e.group, e.name, e.kind]), ["Features/Healing Light/pool", "Spells/Misty Step/spell", "Items/Potion of Healing ×2/potion"])
	eq("the link import keeps a use's activation", kh.resources.map(func(r): return r.get("activation")), ["bonus action"])
	var hl := by_name(kh, "Healing Light")
	eq("Healing Light: 4 of 5 dice left, up to CHA mod at once", [hl.uses.left, hl.uses.max, hl.most, hl.die, hl.ally], [4, 5, int(Rules.compute(kh).abilities.cha.mod), 6, true])
	Bonus.spend(kh, hl, 3)
	eq("spending 3 dice leaves 1", Bonus.left_of(kh, str(hl.uses.key)), 1)
	eq("then at most 1 at once", Bonus.pool_most(kh, by_name(kh, "Healing Light")), 1)
	Bonus.spend(kh, hl, 3)
	eq("never below none", Bonus.left_of(kh, str(hl.uses.key)), 0)
	eq("greyed with none left", by_name(kh, "Healing Light").ok, false)
	var pot := by_name(kh, "Potion of Healing ×2")
	eq("potion: 2d4+2, for you or a player next to you; 2014: the action", [pot.roll, pot.ally, pot.turn, pot.note], ["2d4+2", true, "action", "2014 rules: drinking takes your action"])
	Bonus.take_item(kh, str(pot.item))
	eq("one drunk: one left", by_name(kh, "Potion of Healing").is_empty(), false)
	Bonus.take_item(kh, str(pot.item))
	eq("none left: greyed", by_name(kh, "Potion of Healing").ok, false)
	eq("and no more to take", Bonus.take_item(kh, str(pot.item)), false)
	var k24: Dictionary = kh.duplicate(true)
	k24.meta.rules = "2024"
	eq("2024: a potion is the bonus action", [by_name(k24, "Potion of Healing").turn, by_name(k24, "Potion of Healing").note], ["bonus", ""])

	# A fighter: Second Wind heals 1d10 + fighter level; one use a short rest.
	var fi := as_class(kh, "Fighter", 5, [["Second Wind", "<p>You can use a bonus action to regain hit points equal to 1d10 + your fighter level.</p>"],
		["Action Surge", "<p>You can take one additional action.</p>"], ["Extra Attack", "<p>You can attack twice.</p>"]], [["Second Wind", 1, "short"], ["Action Surge", 1, "short"]])
	eq("fighter: only Second Wind", opts(fi).map(func(e): return e.name), ["Second Wind"])
	var sw := by_name(fi, "Second Wind")
	eq("Second Wind: 1d10+5, heals you, 1 use", [sw.kind, sw.roll, sw.uses.left, sw.ally], ["heal", "1d10+5", 1, false])
	Bonus.spend(fi, sw)
	eq("used: greyed", by_name(fi, "Second Wind").ok, false)
	Play.short_rest(fi)
	eq("a short rest brings it back", by_name(fi, "Second Wind").ok, true)

	# A barbarian: Rage, and its note while raging.
	var ba := as_class(kh, "Barbarian", 5, [["Rage", "<p>On your turn, you can enter a rage as a bonus action.</p>"]], [["Rage", 3, "long"]])
	var rg := by_name(ba, "Rage")
	eq("Rage: +2 damage, 3 uses", [rg.kind, rg.line.begins_with("+2 melee damage"), rg.uses.left], ["rage", true, 3])
	Effects.set_on(ba, "Rage", true)
	eq("raging: a use spent, the row says so", [by_name(ba, "Rage").uses.left, by_name(ba, "Rage").note, by_name(ba, "Rage").ok], [2, "Raging now", false])

	# A rogue: Cunning Action's three buttons, nothing to spend.
	var ro := as_class(kh, "Rogue", 2, [["Cunning Action", "<p>You can take a bonus action on each of your turns to Dash, Disengage or Hide.</p>"]], [])
	eq("Cunning Action: Dash, Disengage, Hide", [by_name(ro, "Cunning Action").btns, by_name(ro, "Cunning Action").uses], [["Dash", "Disengage", "Hide"], {}])

	# A monk: ki pays for Flurry, Patient Defense and Step of the Wind.
	var mo := as_class(kh, "Monk", 2, [["Flurry of Blows", "x"], ["Patient Defense", "x"], ["Step of the Wind", "x"]], [["Ki Points", 2, "short"]])
	eq("monk: three, each from the ki points", opts(mo).map(func(e): return "%s %s %d" % [e.name, e.btns, e.uses.left]), ["Flurry of Blows [\"Use\"] 2", "Patient Defense [\"Dodge\"] 2", "Step of the Wind [\"Dash\", \"Disengage\"] 2"])
	Bonus.spend(mo, by_name(mo, "Flurry of Blows"))
	eq("Flurry spends a ki point for all three", by_name(mo, "Step of the Wind").uses.left, 1)

	# A bard: Bardic Inspiration goes to another player only, its die from the bard's level.
	var bd := as_class(kh, "Bard", 5, [["Bardic Inspiration", "<p>You can inspire others… using a bonus action.</p>"]], [["Bardic Inspiration", 3, "short"]])
	var bi := by_name(bd, "Bardic Inspiration")
	eq("Bardic Inspiration: a d8 at 5th level, to another player", [bi.kind, bi.die, bi.get("only_ally", false)], ["give", 8, true])

	# Anything else: a use whose activation is a bonus action, or a feature whose text says so.
	var ot := as_class(kh, "Ranger", 3, [["Fey Step", "<p>As a bonus action, you can magically teleport up to 30 feet.</p>"],
		["Favored Foe", "<p>When you hit a creature with an attack roll, you can call on your mystical bond.</p>"],
		["Mark", "<p>Mark a foe.</p>"]], [["Fey Step", 2, "long"], ["Mark", 1, "long", "bonus action"]])
	eq("others: Mark (activation), Fey Step (its words), not Favored Foe", opts(ot).map(func(e): return "%s %s %d" % [e.name, e.kind, e.uses.get("left", -1)]), ["Mark use 1", "Fey Step use 2"])
	eq("Fey Step's line: the sentence that says so", by_name(ot, "Fey Step").line, "As a bonus action, you can magically teleport up to 30 feet")
	eq("nothing gives one: an empty list", opts(as_class(kh, "Wizard", 1, [["Arcane Recovery", "<p>Once per day when you finish a short rest.</p>"]], [])), [])
	# A healing spell's roll (core/heal_to.gd spell_expr): the dice, + the spellcasting modifier when
	# its words say so, more dice from a higher slot; from the words alone when the import has no dice
	# (the PDF import); 2024's "plus".
	var HealTo = load("res://core/heal_to.gd")
	var cw: Dictionary = kh.spells.filter(func(x): return str(x.name) == "Cure Wounds")[0]
	var cha := int(Rules.compute(kh).abilities.cha.mod)
	eq("Cure Wounds: 1d8 + CHA, 3d8 + CHA with a 3rd-level slot", [HealTo.spell_expr(kh, cw, 1), HealTo.spell_expr(kh, cw, 3)], ["1d8+%d" % cha, "3d8+%d" % cha])
	var hw := {"name": "Healing Word", "level": 1, "healing": null, "ability": "cha", "description": "<p>A creature of your choice that you can see within range regains hit points equal to 1d4 + your spellcasting ability modifier.</p><p><strong>At Higher Levels.</strong> When you cast this spell using a spell slot of 2nd level or higher, the healing increases by 1d4 for each slot level above 1st.</p>"}
	eq("no dice from the import: from its words", [HealTo.spell_expr(kh, hw, 1), HealTo.spell_expr(kh, hw, 2)], ["1d4+%d" % cha, "2d4+%d" % cha])
	var cw24 := {"name": "Cure Wounds", "level": 1, "ability": "cha", "description": "A creature you touch regains a number of Hit Points equal to 2d8 plus your spellcasting ability modifier. Using a Higher-Level Spell Slot. The healing increases by 2d8 for each spell slot level above 1."}
	eq("2024: plus, 2d8 a level", HealTo.spell_expr(kh, cw24, 2), "4d8+%d" % cha)
	eq("not a healing spell: nothing", HealTo.spell_expr(kh, {"name": "Misty Step", "level": 2, "description": "You teleport up to 30 feet."}), "")
	var HealPick = load("res://ui/heal_pick.gd")
	eq("how many at once: Mass Healing Word six, Cure Wounds one", [HealPick.most_of({"description": "As you call out words of restoration, up to six creatures of your choice that you can see within range regain hit points"}), HealPick.most_of(cw)], [6, 1])
	eq("reach: Touch 5 ft, 60 ft as it says", [HealPick.reach_of(Rules.compute(kh).spells.filter(func(x): return str(x.name) == "Cure Wounds")[0]), HealPick.reach_of({"computed": {"range": {"origin": "Ranged", "feet": 60}}})], [5, 60])

	# The off-hand attack (2026-12-11): two light melee weapons in hand, its damage without the modifier.
	var tw: Dictionary = kh.duplicate(true)
	tw.items = [{"name": "Shortsword", "equipped": true, "quantity": 1, "weapon": {"damage": "1d6", "damageType": "Piercing", "properties": ["Finesse", "Light"], "attack": "melee", "category": "martial"}},
		{"name": "Scimitar", "equipped": true, "quantity": 1, "weapon": {"damage": "1d6", "damageType": "Slashing", "properties": ["Finesse", "Light"], "attack": "melee", "category": "martial"}},
		{"name": "Longsword", "equipped": true, "quantity": 1, "weapon": {"damage": "1d8", "damageType": "Slashing", "properties": ["Versatile"], "attack": "melee", "category": "martial"}}]
	var ab: Dictionary = Rules.compute(tw).abilities
	var fin: int = maxi(int(ab.str.mod), int(ab.dex.mod))
	var oh := by_name(tw, "Off-hand attack")
	eq("off-hand: the two light ones, under Attacks", [oh.get("group"), oh.get("weapons", []).map(func(a): return str(a.name))], ["Attacks", ["Shortsword", "Scimitar"]])
	eq("off-hand damage: no modifier (unless it's negative)", oh.weapons[0].offhand, "1d6%s Piercing" % (U_signed(fin) if fin < 0 else ""))
	tw.features.append({"name": "Two-Weapon Fighting", "source": "Fighting Style", "description": "When you engage in two-weapon fighting, you can add your ability modifier to the damage of the second attack."})
	eq("with the Two-Weapon Fighting style: the modifier too", by_name(tw, "Off-hand attack").weapons[0].offhand, "1d6%s Piercing" % (U_signed(fin) if fin != 0 else ""))
	tw.items.remove_at(1)
	eq("one light weapon: no off-hand attack", by_name(tw, "Off-hand attack").is_empty(), true)
	tw.items[0].quantity = 2
	eq("two of it in one entry (Shortsword × 2): the off-hand attack", by_name(tw, "Off-hand attack").is_empty(), false)
	print("%d failed" % fails)
	quit(1 if fails else 0)

func U_signed(n: int) -> String:
	return ("+%d" % n) if n >= 0 else str(n)
