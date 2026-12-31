# The house rule "Worn counts as attuned" (the user, 2026-12-30: "wearing it means it's attuned, or having it
# equipped"): core/play.gd worn_rule, worn_sync, wear_attunes; core/table_net.gd _sync_attune; the Gear tab's words.
# Off as it comes. On: worn is attuned, no limit of three; off again: only what it attuned by itself ends.
# godot --headless --path . -s res://tests/worn_attunes_check.gd -- OUT_DIR
extends SceneTree

const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const SRD := preload("res://core/srd_items.gd")
const Refresh := preload("res://core/refresh.gd")
const Desk := preload("res://core/agent_desk.gd")
const Bonus := preload("res://core/bonus.gd")
const TableNet := preload("res://core/table_net.gd")
const Storage := preload("res://core/storage.gd")

var failed := 0

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

static func hero(year: String, cls := "Fighter") -> Dictionary:
	var ab := {}
	for a in Rules.ABILS:
		ab[a] = {"base": 14, "bonus": 0, "override": null}
	return {"id": "worn-%s" % year, "identity": {"name": "Holt", "species": "Human"}, "meta": {"rules": year}, "classes": [{"name": cls, "level": 5, "hitDie": 10}],
		"abilities": ab, "hp": {"base": 40}, "state": {}, "features": [], "items": [], "modifiers": [], "spells": [], "resources": []}

static func add(ch: Dictionary, name: String, on: bool) -> String:
	var d: Dictionary = SRD.find(name, str(ch.meta.rules))
	d["equipped"] = on
	return Play.add_item(ch, d)

static func att(ch: Dictionary, id: String) -> bool:
	return Play.item(ch, id).get("attuned", false) == true

func _initialize() -> void:
	create_timer(40).timeout.connect(func():
		print("FAIL worn attunes: stopped partway")
		quit(1))
	var out: String = OS.get_cmdline_user_args()[0]
	OS.set_environment("CC_TABLE_CFG", out.path_join("worn_table.cfg"))
	DirAccess.remove_absolute(out.path_join("worn_table.cfg"))
	for y in ["2014", "2024"]:
		_on_the_sheet(y)
	_table(out)
	quit(1 if failed else 0)

func _on_the_sheet(y: String) -> void:
	var c := hero(y)
	var ring := add(c, "Ring of Protection", true)
	var ac: int = Rules.compute(c).armorClass.total
	Play.worn_sync(c)
	ok(y + ": off as it comes: a worn ring isn't attuned by itself", not att(c, ring) and not Play.worn_rule(c))
	var names := Play.set_worn_rule(c, true)
	ok("…on: attuned at once, and it works", att(c, ring) and names == ["Ring of Protection"] and int(Rules.compute(c).armorClass.total) == ac + 1, [names, Rules.compute(c).armorClass.total, ac])
	var more := []
	for n in ["Cloak of Protection", "Amulet of Health", "Gauntlets of Ogre Power", "Bracers of Defense"]:
		more.append(add(c, n, false))
		Play.set_equipped(c, more[-1], true)
	ok("…no limit of three: five worn, five attuned", Play.attuned_count(c) == 5, Play.attuned_count(c))
	Play.set_equipped(c, more[0], false)
	ok("…taken off: not attuned any more", not att(c, more[0]) and Play.attuned_count(c) == 4)
	var two := add(c, "Ring of Protection", false)
	Play.set_equipped(c, two, true)
	ok("…a second copy of one attuned isn't", not att(c, two) and att(c, ring))
	Play.set_equipped(c, ring, false)
	ok("…until the first one comes off", att(c, two) and not att(c, ring))
	var staff := add(c, "Staff of the Magi", false)
	Play.set_equipped(c, staff, true)
	ok("…a staff the rules keep for a wizard: not by itself in a fighter's hand", not att(c, staff))
	ok("…a tap attunes it, over the three too", Play.set_attuned(c, staff, true) and att(c, staff))
	Play.set_equipped(c, staff, false)
	ok("…till it's put down", not att(c, staff))
	# A curse takes hold as it's worn, and stays; lifted, it doesn't come straight back.
	var axe := add(c, str(SRD.all(y).filter(func(e): return str(e.name).begins_with("Berserker"))[0].name), false)
	Play.set_equipped(c, axe, true)
	ok("…a Berserker Axe in hand: attuned, and cursed", att(c, axe) and Play.item(c, axe).get("cursed", false) == true, Play.item(c, axe).name)
	Play.set_equipped(c, axe, false)
	ok("…put down it stays so", att(c, axe))
	Play.set_equipped(c, axe, true)
	Play.lift_curse(c, axe)
	Play.worn_sync(c)
	ok("…its curse lifted: free, though still in hand", not att(c, axe) and not Play.item(c, axe).has("cursed"))
	Play.set_equipped(c, axe, false)
	Play.set_equipped(c, axe, true)
	ok("…picked up once more, it takes hold again", att(c, axe))
	# What was attuned by hand before stays when the rule goes.
	var d := hero(y)
	var by_hand := add(d, "Cloak of Protection", true)
	Play.set_attuned(d, by_hand, true)
	var by_worn := add(d, "Ring of Protection", true)
	Play.set_worn_rule(d, true)
	ok("…on, beside one attuned by hand", att(d, by_hand) and att(d, by_worn))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(d))
	var lost := Play.set_worn_rule(saved, false)
	ok("…off again, after a save: only what it attuned by itself ends", att(saved, by_hand) and not att(saved, by_worn) and lost == ["Ring of Protection"] and not Play.item(saved, by_worn).has("byWear"), lost)
	# A switch item on the fight's Bonus list asks to be taken in hand, not to be attuned.
	var sw := hero(y)
	add(sw, "Flame Tongue (Longsword)" if y == "2014" else "Flame Tongue Longsword", false)
	var btn := func() -> Array:
		return Bonus.options(sw, Rules.compute(sw), "").filter(func(e): return str(e.get("kind", e.get("do", ""))) == "item_ready" or (e.get("btns", []) as Array).any(func(b): return b in ["Attune", "Equip"])).map(func(e): return e.btns[0])
	ok("…a Flame Tongue in the pack, by the free rules: Attune", btn.call() == ["Attune"], btn.call())
	Play.set_worn_rule(sw, true)
	ok("…by the house rule: Equip", btn.call() == ["Equip"], btn.call())
	# The wizard's own change of the sheet.
	ok("…the agent's Attune says to equip it instead", Desk._apply_op(sw, {"op": "attune", "item": str(sw.items[0].name), "on": true}) == "worn_counts", Desk._apply_op(sw, {"op": "attune", "item": str(sw.items[0].name), "on": true}))

func _table(out: String) -> void:
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var saves := [0]
	net.save_cb = func(): saves[0] += 1
	var c := hero("2024")
	var ring := add(c, "Ring of Protection", true)
	net.ch = c
	net.role = "guest"
	net.house = {}
	net._sync_edition()
	ok("a guest who hasn't heard the table's rules: nothing changes", not att(c, ring) and saves[0] == 0)
	net._guest_message({"t": "players", "list": [], "dm": "devG", "house": {"use": "on", "attune": "on"}})
	ok("the table's rules come, with it on: attuned, and saved", att(c, ring) and saves[0] == 1, saves)
	net._guest_message({"t": "players", "list": [], "dm": "devG", "house": {"use": "on", "attune": "on"}})
	ok("…heard again: nothing new to save", saves[0] == 1, saves)
	net.role = ""
	net.house = {}
	net._sync_edition()
	ok("away from the table the sheet stays as it was", att(c, ring) and Play.worn_rule(c))
	net.role = "guest"
	net._sync_edition()
	ok("…and joining again, before its rules are heard", att(c, ring))
	net._guest_message({"t": "players", "list": [], "dm": "devG", "house": {"use": "on"}})
	ok("a table without the rule (an older app's too): its attunement ends", not att(c, ring) and not Play.worn_rule(c))
	# The DM's switch, and the main switch.
	net.role = "host"
	net.house = {}
	net.dm = ""
	ok("off as it comes", net.house_rule("attune") == "off")
	net.set_house("attune", "on")
	ok("the DM's switch: on for the host's own character", net.house_rule("attune") == "on" and att(c, ring))
	net.set_house("use", "off")
	ok("house rules off: the free rules' attunement", net.house_rule("attune") == "off" and not att(c, ring))
	net.set_house("use", "on")
	ok("…on again: as the DM had it", net.house_rule("attune") == "on" and att(c, ring))
	# Saved with something new worn (loot, a refresh, armor put on in a fight): attuned as it's written.
	var st := Storage.new(out.path_join("worn_chars"))
	var cl := add(c, "Cloak of Protection", true)
	ok("loot that comes worn isn't yet…", not att(c, cl))
	st.save(c)
	ok("…and is once the sheet is saved", att(c, cl))
	# A refresh from D&D Beyond, which knows nothing of it.
	var old := hero("2024")
	old["ddbBase"] = {"items": {}}
	var it: Dictionary = SRD.find("Ring of Protection", "2024")
	it.merge({"id": "7", "equipped": true, "attuned": false, "quantity": 1}, true)
	old.items = [it]
	old.ddbBase.items["7"] = load("res://core/import_ddb.gd").item_base(it)
	var new: Dictionary = old.duplicate(true)
	Play.set_worn_rule(old, true)
	var got: Dictionary = Refresh.merge(old, new)
	ok("a refresh keeps it attuned, and its mark", att(got, "7") and Play.item(got, "7").get("byWear", false) == true, Play.item(got, "7"))
	Play.set_worn_rule(got, false)
	ok("…so it still ends with the rule", not att(got, "7"))
