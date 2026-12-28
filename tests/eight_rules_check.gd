# Eight small rules of 2026-12-28, from "Sometimes" in docs/srd-index.md: the free rules' traps to pick from (core/traps.gd,
# ui/trap_pick.gd) with 2014's DCs and damage by how bad they are; alignment and the rarer languages (core/maker.gd,
# ui/make_quick.gd); a free hand to grapple (core/grapple.gd hands_full); a ritual in a fight (ui/sheet.gd _ritual_now);
# what a magic item is worth (core/srd_items.gd worth); the Carpet of Flying's sizes and the Potion of Animal Friendship
# (core/item_play.gd, core/item_spells.gd).
# With tests/everyday_check.gd's helpers. Through tests/all.sh (eight_rules): its own settings. -- OUT_DIR
extends "res://tests/everyday_check.gd"

const Traps := preload("res://core/traps.gd")
const TrapPick := preload("res://ui/trap_pick.gd")
const SaveCall := preload("res://ui/save_call.gd")
const HurtHeal := preload("res://ui/hurt_heal.gd")
const Grapple := preload("res://core/grapple.gd")
const SRD := preload("res://core/srd_items.gd")
const Make := preload("res://ui/make_quick.gd")
const EIGHT := 81

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_trap_list()
	await _trap_cards()
	_who_they_are()
	await _creator()
	_hands()
	await _grab()
	await _ritual()
	_worth()
	await _worth_card()
	await _carpet()
	await _potion()
	if ran != EIGHT:
		print("FAIL %d checks ran, not %d: one crashed on the way (or EIGHT is old)" % [ran, EIGHT])
		failed += 1
	print("eight_rules: %d failed" % failed)
	quit(1 if failed else 0)

func _texts(n: Node) -> Array:
	return [] if n == null else n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and not l.is_queued_for_deletion()).map(func(l): return str(l.text))

func _find(n: String) -> Node:
	for x in root.find_children(n, "", true, false):
		if not x.is_queued_for_deletion() and x.is_visible_in_tree():
			return x
	return null

func _hit(n: Node) -> void:
	if n != null:
		tap(n)
	await _frames(3)

func _press(words: String) -> void:
	var l := root.find_children("*", "Label", true, false).filter(func(x): return x.text == words and x.is_visible_in_tree() and not x.is_queued_for_deletion())
	ok("there to tap: " + words, l.size() > 0, _texts(root).slice(-14))
	if l.size():
		tap(_up(l[-1]))
	await _frames(4)

# ---------- traps ----------

func _trap_list() -> void:
	for y in ["2014", "2024"]:
		var odd := []
		for at in 4:
			for tr in Traps.list(y, at) + Traps.own(y, at):
				for s in tr.steps:
					var st: Dictionary = Traps.rolled(s)
					var fine: bool = st.card in ["save", "hurt", "fall"] and Traps.words(s) != "" and not Traps.words(s).contains("[")
					if st.card == "fall":
						fine = fine and int(st.ft) >= 10
					elif st.has("dmg"):
						fine = fine and not (SaveCall.parse_dmg(st.dmg) if st.card == "save" else HurtHeal.parse(st.dmg)).is_empty()
					if st.card == "save":
						fine = fine and st.ab in SaveCall.ABS and int(st.dc) >= 10 and U.ag(st, "conds").all(func(c): return c in SaveCall.CONDS)
					if not fine:
						odd.append([tr.name, at, s])
		ok(y + " every trap's numbers can be sent, at every level", odd.is_empty(), odd)
	var one := func(y: String, n: String, at: int) -> Array: return Traps.list(y, at).filter(func(x): return x.name == n)[0].steps.map(Traps.words)
	ok("2014's are the same at any level", one.call("2014", "Collapsing roof", 0) == ["DEX DC 15 · 4d10 bludgeoning, half"] and one.call("2014", "Collapsing roof", 3) == one.call("2014", "Collapsing roof", 0))
	ok("2024's go by the level", one.call("2024", "Collapsing roof", 0) == ["DEX DC 13 · 2d10 bludgeoning, half"] and one.call("2024", "Collapsing roof", 3) == ["DEX DC 19 · 18d10 bludgeoning, half"], one.call("2024", "Collapsing roof", 3))
	ok("…a net's DC, a pit's depth and its spikes", one.call("2024", "Falling net", 2) == ["DEX DC 14 · Restrained"] and one.call("2024", "Spiked pit", 1) == ["Falls 30 ft · 3d6", "3d8 piercing"], one.call("2024", "Spiked pit", 1))
	ok("2014's darts roll to hit, then the poison; its needle Poisons for an hour", one.call("2014", "Poison darts", 0) == ["+8 to hit · 1d4 piercing", "CON DC 15 · 2d10 poison, half"] and one.call("2014", "Poison needle", 0)[1] == "CON DC 15 · Poisoned, 1 hour", one.call("2014", "Poison needle", 0))
	ok("your own, by how bad it is: 2014's table by level, none in 2024's free rules", Traps.own("2014", 0).map(func(x): return x.steps[0].dmg) == ["1d10", "2d10", "4d10"] and Traps.own("2014", 3).map(func(x): return x.steps[0].dmg) == ["10d10", "18d10", "24d10"]
		and Traps.own("2014", 1).map(func(x): return [int(x.steps[0].dc), int(x.steps[1].hit)]) == [[10, 4], [13, 7], [18, 10]] and Traps.own("2024", 0).is_empty())
	ok("the levels: 4 and 5, 10 and 11, 16 and 17", [4, 5, 10, 11, 16, 17].map(Traps.tier) == [0, 1, 1, 2, 2, 3])
	var many := {}
	for i in 60:
		many[Traps.rolled({"card": "save", "die": "2d6", "say": ""}).dmg] = true
	ok("2024's darts: 1d3 of them, counted", many.size() == 3 and many.has("2d6 poison") and many.has("4d6 poison") and many.has("6d6 poison"), many)

func _trap_cards() -> void:
	if is_instance_valid(sh):
		sh.free()
	var net = _host()
	net.peers = {1: {"state": "in", "char": "Eri", "name": "Tab", "device": "dev1"}, 2: {"state": "in", "char": "Holt", "name": "Phone", "device": "dev2"}}
	net.sheets["dev1"] = hero("Wizard", 6, [], "2014")
	net.sheets["dev2"] = hero("Rogue", 6, [], "2014")
	var th := Themes.get_theme("obsidian")
	load("res://core/monsters.gd").dm_year = "2014"
	var call: Control = SaveCall.open(self, th, net)
	await _frames(3)
	call._who["dev2"] = false
	await _hit(call.find_child("Traps", true, false))
	var pick := _find("TrapPick")
	ok("Call a save: A trap › opens the list of the table's year", pick != null and _texts(pick).has("Fire-breathing statue") and _texts(pick).has("YOUR OWN, BY HOW BAD IT IS"), _texts(pick))
	pick._at = 1
	pick._fill()
	await _frames(2)
	await _hit(pick.find_child("Trap_fire-breathing-statue_0", true, false))
	var now := _find("SaveCall")
	ok("…a tap fills in the save", now != null and now != call and [now._what.text, now._ab, now._dc, now._dmg.text, now._half, now._conds] == ["Fire-breathing statue", "DEX", 13, "4d10 fire", true, []] and _find("TrapPick") == null, _texts(now))
	ok("…what comes with it is said, and no monster's concentration holds it", _texts(now).has("A 30-foot cone.") and now._held == "")
	ok("…for who was ticked", now._who.get("dev1") == true and now._who.get("dev2") == false, now._who)
	await _hit(now.find_child("Traps", true, false))
	await _hit(_find("TrapPick").find_child("Trap_poison-darts_0", true, false))
	var hurt := _find("HurtHeal")
	ok("…a dart's roll to hit goes to Hurt, and the save's card is gone", hurt != null and hurt._rolls and hurt._hit == 8 and hurt._amt.text == "1d4 piercing" and hurt._what.text == "Poison darts" and hurt._mode == "damage" and _find("SaveCall") == null, _texts(hurt))
	ok("…with its words", str(hurt._about.text).begins_with("Four darts"), hurt._about.text)
	await _hit(hurt.find_child("Traps", true, false))
	await _hit(_find("TrapPick").find_child("Trap_pit_0", true, false))
	hurt = _find("HurtHeal")
	ok("…a pit is a fall of 10 feet", hurt._mode == "fall" and hurt._amt.text == "10" and not hurt._what_row.visible)
	hurt.free()
	call = SaveCall.open(self, th, net)
	await _frames(2)
	call.fill_trap("Poison needle", Traps.list("2014", 0).filter(func(x): return x.name == "Poison needle")[0].steps[1], {"dev1": true})
	ok("…Poisoned for an hour", call._conds == ["Poisoned"] and call._secs == 3600 and call._dmg.text == "")
	call.free()
	ok("the party's level: the players' own, on average", TrapPick.party_level(Fake.new([5, 6, 9])) == 7 and TrapPick.party_level(Fake.new([])) == 1, TrapPick.party_level(Fake.new([5, 6, 9])))
	net.peers = {}
	net.role = ""

class Fake:
	var lv: Array
	func _init(l: Array) -> void:
		lv = l
	func players() -> Array:
		return [{"id": "dm", "dm": true}] + range(lv.size()).map(func(i): return {"id": str(i)})
	func sheet_for(id: String) -> Dictionary:
		return {"classes": [{"name": "Rogue", "level": 1}, {"name": "Wizard", "level": lv[int(id)] - 1}]} if id != "dm" else {"classes": [{"level": 20}]}

# ---------- who they are ----------

func _who_they_are() -> void:
	for y in ["2014", "2024"]:
		var made := Maker.make({"class": "Wizard", "year": y, "level": 1, "alignment": "Neutral Good"})
		ok(y + " an alignment picked is on the character; none, or one that isn't: none", str(made.identity.alignment) == "Neutral Good" and Maker.make({"class": "Wizard", "year": y}).identity.alignment == null
			and Maker.make({"class": "Wizard", "year": y, "alignment": "Grumpy"}).identity.alignment == null, made.identity)
	ok("nine and Unaligned", Maker.ALIGNMENTS.size() == 10)
	var elf := Maker.make({"class": "Wizard", "year": "2024", "languages": ["celestial", "druidic"]})
	ok("two rarer languages picked are spoken", ["Celestial", "Druidic"].all(func(l): return l in Rules.compute(elf).proficiencies.languages), Rules.compute(elf).proficiencies.languages)
	ok("Spirit Guardians goes by it", load("res://core/srd_spells.gd").aura_type_fixed(Maker.make({"class": "Cleric", "year": "2024", "alignment": "Lawful Evil"}), "Spirit Guardians") == "necrotic")

func _creator() -> void:
	var mq: Control = Make.new().setup(Themes.get_theme("obsidian"), "2024")
	root.add_child(mq)
	mq.c = {"class": "Wizard", "year": "2024", "level": 1}
	mq.page = "meet"
	mq.show_page()
	await _frames(3)
	ok("the creator's last page: Alignment, yours to pick", _texts(mq).has("ALIGNMENT") and _texts(mq).has("Yours to pick, or leave it."), _texts(mq))
	mq._alignment_win()
	await _frames(2)
	await _press("Chaotic Good")
	ok("…picked", str(mq.hero.identity.alignment) == "Chaotic Good" and _texts(mq).has("Chaotic Good"), mq.hero.identity)
	mq._languages_win()
	await _frames(2)
	ok("languages: the rarer ones are folded", _texts(root).has("Rarer ones, if your DM allows it  ▾") and not _texts(root).has("Celestial"), _texts(root).slice(-14))
	await _press("Rarer ones, if your DM allows it  ▾")
	await _press("Celestial")
	await _press("Done")
	ok("…and one of them can be picked", "celestial" in mq.hero.made.languages, mq.hero.made.languages)
	mq.queue_free()
	await _frames(2)
	await at_table("2014", [])
	sh._alignment_pick()
	await _frames(3)
	await _press("Lawful Neutral")
	ok("a character already there: its alignment from the name's card", str(sh.ch.identity.get("alignment")) == "Lawful Neutral")

# ---------- a free hand ----------

const SHIELD := {"id": "sd", "name": "Shield", "quantity": 1, "equipped": true, "armor": {"type": "shield", "ac": 2}}

func _hands() -> void:
	var mace := weapon("Mace", "1d6", "Bludgeoning").merged({"equipped": true}, true)
	var great := weapon("Greatsword", "2d6", "Slashing").merged({"equipped": true}, true)
	great.weapon["properties"] = ["Heavy", "Two-Handed"]
	var c := func(items: Array) -> Dictionary: return hero("Fighter", 5, items, "2024")
	ok("a shield and a weapon: no free hand", Grapple.hands_full(c.call([SHIELD.duplicate(true), mace])) == ["your Shield", "your Mace"], Grapple.hands_full(c.call([SHIELD.duplicate(true), mace])))
	ok("…a weapon, a two-handed one with a shield, or a shield put away: one is free", Grapple.hands_full(c.call([mace])).is_empty() and Grapple.hands_full(c.call([SHIELD.duplicate(true), great])).is_empty()
		and Grapple.hands_full(c.call([SHIELD.merged({"equipped": false}, true), mace])).is_empty())
	ok("one creature a hand", Grapple.hands_full(c.call([mace]), ["Grik"]) == ["Grik", "your Mace"] and Grapple.hands_full(c.call([]), ["Grik"]).is_empty() and Grapple.hands_full(c.call([]), ["Grik", "Goblin"]).size() == 2)
	var fly := {"id": "as", "name": "Animated Shield", "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true, "armor": {"type": "shield", "ac": 2}}
	var me: Dictionary = c.call([fly, mace])
	ok("an Animated Shield takes a hand", Grapple.hands_full(me).size() == 2)
	ItemPlay.set_switch(me, fly, true)
	ok("…not while it hovers", Grapple.hands_full(me).is_empty(), Grapple.hands_full(me))

func _grab() -> void:
	await at_table("2024", [], {"items": [SHIELD.duplicate(true), weapon("Mace", "1d6", "Bludgeoning").merged({"equipped": true}, true)]})
	var net = Net.get_net(self)
	var ui = _turns_ui()
	await _frames(2)
	net.combat_log = []
	var lines := func() -> int: return net.combat_log.filter(func(e): return str(e.k) == "grapple").size()
	ui._grapple("Grapple")
	await _frames(4)
	await _press("Goblin")  # who, of the two beside you
	ok("Grapple with both hands full: asked first, nothing used", _said("It takes a free hand, one for each creature you hold. In yours: your Shield and your Mace.") and lines.call() == 0, _texts(root).slice(-8))
	await _press("Not now")
	ok("…Not now: nothing", lines.call() == 0 and int(net.my_turn().get("attacks", 0)) == 0)
	Play.item(net.ch, "sd")["equipped"] = false  # the shield away: a hand for one
	var grik: Dictionary = net.fight.list.filter(func(e): return e.id == "g2")[0]
	grik["conds"] = [{"n": "Grappled"}]
	grik["src"] = {"Grappled": {"id": net.my_entry().id, "gap": 1}}
	ui._grapple("Grapple")
	await _frames(4)
	await _press("Goblin")
	ok("…holding Grik already, a weapon in the other hand: asked", _said("In yours: Grik and your Mace."), [load("res://core/reminders.gd").holds(net, net.my_entry()), _texts(root).slice(-8)])
	await _press("Not now")
	grik["conds"] = []
	grik.erase("src")
	Play.item(net.ch, "sd")["equipped"] = true
	ui._grapple("Grapple")
	await _frames(4)
	await _press("Goblin")  # who, of the two beside you
	await _press("A hand is free")
	ok("…A hand is free: grappled", lines.call() == 1, net.combat_log)
	ui.queue_free()
	await _frames(2)

# ---------- a ritual in a fight ----------

func _ritual() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, ["Detect Magic"])
		var net = Net.get_net(self)
		var held := func() -> String: return Play.concentration(net.ch)
		sh._cast(at("Detect Magic"), -1, true)
		await _frames(4)
		ok(y + " a ritual in a fight: 100 rounds, asked first", _said("10 minutes longer than the spell: 100 rounds") and held.call() == "", _texts(root).slice(-6))
		await _press("Not now")
		ok("…Not now: not cast", held.call() == "")
		net.fight = {}
		sh._cast(at("Detect Magic"), -1, true)
		await _frames(6)
		ok("…out of a fight: cast at once", held.call() == "Detect Magic", held.call())

# ---------- what it's worth ----------

func _worth() -> void:
	var w := func(n: String, y := "2024") -> int: return SRD.worth(SRD.find(n, y), y)
	ok("2024: an uncommon item 400 gp, a rare one 4,000, a legendary one 200,000", [w.call("Bag of Holding"), w.call("Ring of Free Action"), w.call("Cloak of Invisibility")] == [400, 4000, 200000], [w.call("Bag of Holding"), w.call("Ring of Free Action"), w.call("Cloak of Invisibility")])
	ok("…a potion half: Healing 50, Flying 20,000", [w.call("Potion of Healing"), w.call("Potion of Flying")] == [50, 20000], [w.call("Potion of Healing"), w.call("Potion of Flying")])
	var plate := {"name": "+1 Armor (Plate Armor)", "rarity": "Rare", "armor": {"type": "heavy", "ac": 18}}
	ok("…the book's own example: +1 Plate Armor 5,500", SRD.worth(plate, "2024") == 5500 or SRD.worth(plate.merged({"name": "Plate, +1"}, true), "2024") == 5500, [SRD.worth(plate, "2024"), SRD.worth(plate.merged({"name": "Plate, +1"}, true), "2024")])
	ok("…a scroll of Fireball twice its 150", SRD.worth({"name": "Spell Scroll (Fireball)"}, "2024") == 300, SRD.worth({"name": "Spell Scroll (Fireball)"}, "2024"))
	ok("…a longsword, or anything in 2014: nothing", w.call("Longsword") == 0 and w.call("Bag of Holding", "2014") == 0)
	ok("4,000", [SRD.thousands(50), SRD.thousands(4000), SRD.thousands(200000)] == ["50", "4,000", "200,000"], SRD.thousands(200000))

func _worth_card() -> void:
	await at_table("2024", [], {"items": [{"id": "bh", "name": "Bag of Holding", "quantity": 1, "magic": true, "rarity": "uncommon"}]})
	sh._item_pop("bh")
	await _frames(3)
	ok("…said on the item's card", _said("worth about 400 gp"), _texts(root).slice(-10))

# ---------- the carpet, the potion ----------

func _fly() -> int:
	for sp in Rules.compute(sh.ch).speeds:
		if str(sp.type) == "fly":
			return int(sp.value)
	return 0

func _carpet() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, [], {"items": [{"id": "cf", "name": "Carpet of Flying", "quantity": 1, "magic": true}], "speeds": {"walk": 30}})
		var net = Net.get_net(self)
		net.fight = {}
		ok(y + " a Carpet of Flying, rolled up: no flying", _fly() == 0)
		sh.item_switch("cf", true)
		await _frames(4)
		ok("…flown: which size?", _said("Carpet of Flying · which size?"))
		await _press("3 × 5 ft: 80 ft")
		ok("…the smallest: 80 ft", _fly() == 80, _fly())
		sh.item_switch("cf", false)
		await _frames(4)
		ok("…landed", _fly() == 0, _fly())
		net.fight = fight3()
		net.fight.list[0].dev = net.device_id()
		sh.item_switch("cf", true)
		await _frames(4)
		ok("…in a fight it isn't asked again: still 80 ft", not _said("Carpet of Flying · which size?") and _fly() == 80, _fly())

func _potion() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, [], {"items": [{"id": "af", "name": "Potion of Animal Friendship", "type": "Potion", "quantity": 1, "magic": true}]})
		var net = Net.get_net(self)
		net.fight = {}
		var opts := func() -> Array: return ItemSpells.options(sh.ch).filter(func(o): return str(o.spell) == "Animal Friendship")
		ok(y + " Potion of Animal Friendship: nothing to cast before it's drunk", opts.call().is_empty())
		await sh.drink_item("af")
		var o: Array = opts.call()
		ok("…drunk: Animal Friendship, DC 13%s" % (", as level 3" if y == "2024" else ""), o.size() == 1 and int(o[0].dc) == 13 and ItemSpells.level_for(o[0], 0) == (3 if y == "2024" else 1) and ItemSpells.why_not(sh.ch, o[0]) == "", o)
		ItemSpells.spend(sh.ch, ItemSpells.spell_entry(sh.ch, o[0], 0).item)
		ok("…cast: " + ("once" if y == "2024" else "at will, for the hour"), opts.call().size() == (0 if y == "2024" else 1))
