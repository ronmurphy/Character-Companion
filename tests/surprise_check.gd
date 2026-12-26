# Surprise (core/fight.gd; SRD 5.1 and 5.2 "Surprise") and the monsters' initiative: each 2024
# creature's own bonus (SRD 5.2's stat blocks), one roll for a group of identical ones (both years).
# godot --headless --path . -s res://tests/surprise_check.gd -- OUT_DIR
extends SceneTree

const Fight := preload("res://core/fight.gd")
const Monsters := preload("res://core/monsters.gd")
const Effects := preload("res://core/effects.gd")
const Play := preload("res://core/play.gd")
const Reactions := preload("res://core/reactions.gd")
const TableNet := preload("res://core/table_net.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")

var failed := 0
var net

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

static func named(n: Node, nm: String) -> Node:
	for c in n.find_children(nm, "", true, false):
		if not c.is_queued_for_deletion():
			return c
	return null

static func pc(year: String, cls := "Fighter", level := 5) -> Dictionary:
	return {"id": "pc", "identity": {"name": "Holt"}, "meta": {"rules": year}, "classes": [{"name": cls, "level": level}],
		"abilities": {"dex": {"base": 14}, "con": {"base": 14}}, "hp": {"base": 40}, "state": {}, "features": [], "items": []}

func names() -> Array:
	return net.fight.list.map(func(e): return str(e.id))

func e(id: String) -> Dictionary:
	return Fight.entry(net.fight, id)

func said(words: String) -> bool:
	return net.combat_log.any(func(x): return str(x.get("text", "")).contains(words))

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED  # no real devices to listen to
	net.save_cb = func(): pass
	await process_frame
	var me: String = net.device_id()
	# ---------- the monsters' own initiative ----------
	var y24: Dictionary = Monsters.all("2024")
	ok("2024: every creature has its Initiative", y24.values().all(func(x): return x.has("init")), y24.keys().filter(func(k): return not y24[k].has("init")))
	ok("SRD 5.2: Adult Red Dragon +12, Goblin Warrior +2, Aboleth +7, Gray Ooze −2, a werewolf's forms +4", [y24["adult-red-dragon"].init, y24["goblin-warrior"].init, y24.aboleth.init,
		y24["gray-ooze"].init, y24["werewolf-wolf"].init].map(func(x): return int(x)) == [12, 2, 7, -2, 4])
	var drag := {"id": "d", "name": "Drake", "art": "adult-red-dragon", "ed": "2024"}
	ok("the 2024 Octopus is there, and the Mule has its own Hooves (it had the Octopus's tentacles)", y24.has("octopus") and int(y24.octopus.init) == 2 and y24.octopus.actions[0].name == "Tentacles"
		and y24.mule.actions[0].name == "Hooves" and not y24.mule.has("reactions"), y24.mule)
	ok("rolled with it", range(20).all(func(_i):
		var x := Fight.entry_for(drag, me)
		return int(x.init) == int(x.d) + 12))
	ok("2014's: its Dexterity (+0)", Fight.monster_init(drag.merged({"ed": "2014"}, true)) == 0)
	# ---------- one roll for a kind ----------
	var gobs := range(6).map(func(i): return {"id": "g%d" % i, "name": "Goblin %d" % i, "art": "goblin"})
	var pack: Array = gobs + [{"id": "o", "name": "Orc", "art": "orc"}, {"id": "n", "name": "Mags", "art": "goblin", "npc": "n1"}]
	var one := true
	var apart := false
	for i in 30:
		var f := Fight.start(pack, me, [], {}, [], Callable(), {}, "group")
		one = one and range(6).all(func(k): return int(Fight.entry(f, "g%d" % k).init) == int(Fight.entry(f, "g0").init))
		apart = apart or int(Fight.entry(f, "n").d) != int(Fight.entry(f, "g0").d)
	ok("six goblins: one roll; an NPC with a goblin's stat block: their own", one and apart)
	ok("the table's rule: one a kind at first", net.house_rule("mon_init") == "group" and "each" in TableNet.HOUSE_CHOICES.mon_init)
	var mixed := false
	for i in 20:
		var f := Fight.start(gobs, me)
		mixed = mixed or range(6).any(func(k): return int(Fight.entry(f, "g%d" % k).init) != int(Fight.entry(f, "g0").init))
	ok("each its own, when the table says so", mixed)
	# ---------- 2014: the first turn only passes ----------
	var holt := {"id": "h", "name": "Holt", "me": true, "c": 1, "r": 1}
	var g := {"id": "g", "name": "Grik", "art": "goblin", "hp": 7, "hp_max": 7, "c": 3, "r": 1}
	var other := {"id": "j", "name": "Jenna", "owner": "devJ", "c": 5, "r": 5}
	var toks := [holt, g, other]
	var img := Image.create(400, 400, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("s.png"))
	# Someone else is the DM; this device hosts and plays Holt, as at the group's table.
	net.role = "host"
	net.dm = "devDM"
	net.ch = pc("2014")
	net.ch["maps"] = [{"map": out.path_join("s.png"), "table": true, "grid": {"across": 20, "down": 20}, "tokens": toks}]
	net.shared_file = "s.png"
	net.peers = {1: {"tcp": null, "out": [], "device": "devJ", "name": "Jenna's phone", "char": "Jenna", "state": "in"}}
	net.sheets["devJ"] = pc("2014", "Cleric")
	net._fight_apply("devDM", {"op": "start", "surp": ["h", "j"]})
	ok("the DM's start: Holt and Jenna surprised, the goblin not", net.in_fight() and str(e("h").get("surp", "")) == "2014" and e("j").has("surp") and not e("g").has("surp"), net.fight)
	ok("said for everyone, by name", said("Surprised: Holt, Jenna."), net.combat_log)
	net._fight_apply("devDM", {"op": "init", "id": "g", "total": 20})
	net._fight_apply("devDM", {"op": "init", "id": "h", "total": 10})
	net._fight_apply("devDM", {"op": "init", "id": "j", "total": 5})
	net._fight_apply("devDM", {"op": "next"})
	ok("the goblin's turn: Holt has no reaction yet", net.cur_name() == "Grik" and net.act_block("reaction").begins_with("Surprised") and net.surprised())
	net.ch["spells"] = [{"name": "Shield", "level": 1, "prepared": true, "castingTime": "1 reaction", "description": "which you take when you are hit by an attack"}]
	net.ch["spellSlots"] = {"standard": [{"level": 1, "max": 2, "used": 0}]}
	load("res://ui/hit_card.gd").hit(self, net.ch, {"id": "sh1", "from": "Grik", "attack": "Scimitar", "dmg": 5, "type": "slashing", "roll": 16, "ac": 15, "hp_was": 40, "hp": 35})
	var card: Array = root.get_node("HitCards/Box").find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("(test) Holt could cast Shield against it", not Reactions.for_hit(net.ch, "slashing", {"attack": "Scimitar", "roll": 16, "ac": 15, "hp_was": 40}).is_empty())
	ok("hit before his first turn: no Shield offered, and why", not card.any(func(x): return x.begins_with("Shield")) and card.any(func(x): return x.contains("surprised: no reaction yet")), card)
	for x in root.get_node("HitCards/Box").get_children():
		x.queue_free()
	net._fight_apply("devDM", {"op": "next"})
	ok("his first turn: no move, attack, spell, action or bonus action", net.is_my_turn() and ["move", "attack", "cast", "action", "bonus"].all(func(k): return net.act_block(k).begins_with("Surprised")),
		["move", "attack", "cast", "action", "bonus"].map(func(k): return net.act_block(k)))
	var pm = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(pm)
	await process_frame
	ok("…and the map lights no squares to walk to", pm.my_feet_left() == 0, pm.my_feet_left())
	net.ch.classes = [{"name": "Barbarian", "level": 7}]
	net.ch.features = [{"name": "Rage"}, {"name": "Feral Instinct"}]
	ok("Feral Instinct (barbarian 7): rage first", net.act_block("bonus") == "" and net.act_block("attack").contains("rage first"), net.act_block("attack"))
	Effects.set_on(net.ch, "Rage", true)
	ok("…raging: it's a turn like any other", net.act_block("attack") == "" and net.act_block("move") == "" and pm.my_feet_left() == 30, [net.act_block("attack"), pm.my_feet_left()])
	pm.queue_free()
	net.ch.merge(pc("2014"), true)
	net._fight_apply("devDM", {"op": "next"})
	ok("that turn over: reactions are back, while Jenna's still surprised", not net.surprised() and net.act_block("reaction") == "" and Fight.cant_yet(e("j")))
	ok("…it was still the first round's surprise (a bugbear's Surprise Attack)", Fight.caught(net.fight, e("h")))
	net._fight_apply("devDM", {"op": "undo_next"})
	ok("the DM's Undo: surprised again", net.surprised())
	net._fight_apply("devDM", {"op": "next"})
	net._fight_apply("devDM", {"op": "next"})
	ok("round 2: nobody's surprised any more", int(net.fight.round) == 2 and not net.fight.list.any(func(x): return x.has("surp") or x.has("surp_over")), net.fight.list)
	net._fight_apply("devDM", {"op": "surprise", "id": "g"})
	ok("…and too late to say so", not e("g").has("surp"))
	net._fight_apply("devJ", {"op": "surprise", "id": "g"})
	net._fight_apply("devDM", {"op": "end"})
	# ---------- 2024: disadvantage on initiative ----------
	net.ch.meta.rules = "2024"
	net._fight_apply("devDM", {"op": "start", "surp": ["h"]})
	ok("a 2024 sheet: 2024's rule", str(e("h").get("surp", "")) == "2024" and not net.surprised() and net.act_block("reaction") == "", e("h"))
	ok("the roll: disadvantage", Play.d20_effects(net.ch, "init", "dex", "", {"dis": ["Surprised"]}).dis == ["Surprised"])
	net._fight_apply(me, {"op": "init", "id": "h", "total": 18, "d": 16})
	# ---------- a tie: the higher Dexterity goes first, a player's own (it counted as 10) ----------
	net._fight_apply("devDM", {"op": "init", "id": "g", "total": 18})
	net._fight_apply("devJ", {"op": "init", "id": "j", "total": 18, "d": 16, "dex": 16})
	net.fight_op({"op": "init", "id": "h", "total": 18, "d": 16})
	ok("a tie at 18: Jenna's DEX 16, then Holt's 14, from his own sheet", names().filter(func(x): return x in ["h", "j"]) == ["j", "h"] and int(e("h").tie) == 14 and int(e("j").tie) == 16, net.fight.list)
	net._fight_apply("devJ", {"op": "init", "id": "j", "total": 18, "d": 16, "dex": 9})
	ok("…with DEX 9 she's after him and the goblin", names().find("j") > names().find("h") and names().find("j") > names().find("g"), names())
	net._fight_apply("devJ", {"op": "init", "id": "j", "total": 18, "d": 16, "dex": 900})
	ok("…a number no creature has is cut to 30", int(e("j").tie) == 30, e("j"))
	net._fight_apply("devDM", {"op": "surprise", "id": "h", "on": false})
	ok("not surprised after all: Holt is asked to roll again", e("h").get("init") == null and not e("h").has("surp"), e("h"))
	net._fight_apply("devJ", {"op": "surprise", "id": "h"})
	ok("a player can't say it", not e("h").has("surp"))
	net._fight_apply("devDM", {"op": "init", "id": "h", "total": 18})
	net._fight_apply("devDM", {"op": "next"})
	net._fight_apply("devDM", {"op": "surprise", "id": "h"})
	ok("once round 1 has begun, 2024's changes nothing: not taken", not e("h").has("surp") and e("h").init == 18)
	net._fight_apply("devDM", {"op": "end"})
	var lower := true
	var moved := false
	for i in 40:
		var f := Fight.start([drag], me, [], {}, [], Callable(), {"d": "2024"})
		var x: Dictionary = f.list[0]
		lower = lower and int(x.d) == mini(int(x.two[0]), int(x.two[1])) and int(x.init) == int(x.d) + 12
		Fight.set_surprise(f, "d", "")
		lower = lower and int(f.list[0].d) == int(x.two[0]) and int(f.list[0].init) == int(x.two[0]) + 12
		moved = moved or int(x.two[0]) != int(x.two[1])
	ok("a monster surprised in 2024: the lower of two d20s; not after all: its first", lower and moved)
	# ---------- who can't be surprised ----------
	var al := pc("2014")
	al.features = [{"name": "Ever Watchful", "description": "You always sense danger. You can’t be surprised while you are conscious."}]
	ok("a feature's own words", Effects.no_surprise(al) == "Ever Watchful")
	al.features = []
	al.items = [{"name": "Ioun Stone (Awareness)", "description": "…", "equipped": true, "requiresAttunement": true, "attuned": true},
		{"name": "Ioun Stone (Agility)", "description": "Awareness (Rare). You can't be surprised while this orbits your head.", "equipped": true}]
	ok("an Ioun Stone of Awareness", Effects.no_surprise(al) == "Ioun Stone (Awareness)", Effects.no_surprise(al))
	al.items[0].attuned = false
	ok("…not attuned, and another Ioun Stone: they can be", Effects.no_surprise(al) == "", Effects.no_surprise(al))
	# ---------- the DM's side ----------
	net.fight = {}
	net.held = []
	net.peers = {}
	net.dm = ""
	var bug := {"id": "b", "name": "Bruk", "art": "bugbear", "ed": "2014", "hp": 27, "hp_max": 27, "c": 2, "r": 1, "target": "j"}
	var asn := {"id": "a", "name": "Vex", "art": "assassin", "ed": "2014", "hp": 78, "hp_max": 78, "c": 6, "r": 5, "target": "j"}
	net.sheets["devJ"] = pc("2014", "Cleric")
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [{"map": out.path_join("s.png"), "table": true, "grid": {"across": 20, "down": 20}, "tokens": [bug, asn, other]}]}
	net.role = "guest"
	net._dm = me
	var mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await process_frame
	await process_frame
	var picks: Array = mv._tokens().map(func(tk): return str(tk.id))
	var pick = load("res://ui/fight_pick.gd").open(mv)
	await process_frame
	ok("the picker: a chip, nobody surprised at first", named(pick, "SurpriseChip") != null and pick.surprised_ids().is_empty() and named(pick, "SurpriseWords") == null)
	pick.surprised = "party"
	pick._build_bar()
	ok("…the party: Jenna, and what it does by her year", pick.surprised_ids() == ["j"] and named(pick, "SurpriseWords").text == "Surprised: no move, action or reaction until their first turn is over.",
		[pick.surprised_ids(), named(pick, "SurpriseWords")])
	pick.surprised = "monsters"
	ok("…the monsters: the other two", pick.surprised_ids().size() == 2 and not ("j" in pick.surprised_ids()), [pick.surprised_ids(), picks])
	pick._finish()
	net.fight = Fight.start([bug, asn, other], me, [], {}, [], Callable(), {"j": "2014"})
	for id in [["a", 20], ["b", 15], ["j", 5]]:
		Fight.set_init(net.fight, id[0], id[1])
	Fight.next(net.fight)
	var DmCard = load("res://ui/dm_card.gd")
	var st := {"target": "Jenna", "target_dev": "devJ", "lines": [], "typing": -1}
	var ast: Dictionary = Monsters.of(asn)
	var sword: Dictionary = ast.actions.filter(func(x): return x.has("hit"))[0]
	var am: Dictionary = DmCard.adv_for(mv, asn, ast, sword, st)
	ok("an assassin on its first turn, Jenna surprised: advantage, and a hit is a critical hit", int(am.mode) == 1 and am.crit == true and DmCard.adv_said(am).contains("Assassinate"), DmCard.adv_said(am))
	Fight.next(net.fight)
	var bst: Dictionary = Monsters.of(bug)
	var mace: Dictionary = bst.actions.filter(func(x): return x.has("hit"))[0]
	var dl: Array = DmCard.dmg_now(mv, bug, bst, mace, st)
	ok("a bugbear's Surprise Attack: 2d6 more", dl.any(func(x): return x.dice == "2d6" and x.why == "Surprise Attack"), dl)
	Fight.entry(net.fight, "j").erase("surp")
	ok("…not on one who saw it coming", not DmCard.dmg_now(mv, bug, bst, mace, st).any(func(x): return x.why == "Surprise Attack") and DmCard.adv_for(mv, asn, ast, sword, st).crit != true)
	Fight.entry(net.fight, "b")["surp"] = "2014"
	ok("a surprised monster: its card says so, and no opportunity attack", DmCard.surprised_line(mv, bug) != null and mv._opp_reacted(net, bug) and not mv._opp_reacted(net, asn))
	print("surprise: %d failed" % failed if failed else "surprise: all passed")
	quit(1 if failed else 0)
