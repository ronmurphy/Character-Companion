# Monsters' ammunition (core/ammo.gd; Gabe and Ann, 2026-12-19: "tracking ammo is a definite option
# the DM should have"): off by default; on, a bow's arrows go down one a shot, the first shot asks
# how many (10, 20, 40) unless the 2024 gear line says ("Javelins (6)"), "Out of arrows" with Roll
# anyway at none, a javelin counts only when thrown, and half of what was spent is picked up after
# the fight, into its loot.
# Its own ports and prefs: CC_TABLE_PORTS=-19220 CC_TABLE_CFG=DIR/t.cfg CC_AGENT_FILES=DIR/agent_files godot --headless --path app -s res://tests/ammo_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Monsters := preload("res://core/monsters.gd")
const Ammo := preload("res://core/ammo.gd")
const Loot := preload("res://core/loot.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _tap(c: Control) -> void:
	if c == null:
		return  # not there: the check after it fails (instead of stopping the script)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

# The attack row named row_name in the card.
func _row(root_: Node, row_name: String) -> Control:
	for l in root_.find_children("*", "Label", true, false) if root_ != null and is_instance_valid(root_) else []:
		if l.is_visible_in_tree() and l.text == row_name:
			var p: Node = l
			while p != null and not (p is PanelContainer and str(p.name).begins_with("Attack")):
				p = p.get_parent()
			return p
	return null

func _chip(row: Node, text: String) -> Control:
	if row == null:
		return null
	for l in row.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text == text:
			var p: Node = l
			while p != null and not (p is PanelContainer):
				p = p.get_parent()
			return p
	return null

# The sheet's question (ui/sheet.gd _ask_type) whose title is this: its box.
func _asked(title: String) -> Node:
	for l in root.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and str(l.text) == title:
			return l.get_parent()
	return null

func _said(row: Node) -> String:
	var a = row.find_child("Ammo", true, false) if row != null else null
	return str(a.get_meta("said", "")) if a != null else ""

func _run() -> void:
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		print("FAIL set CC_TABLE_PORTS and CC_AGENT_FILES, so this check meets no real table and keeps out of the app's own chats")
		quit(1)
		return
	# ---- what an attack uses up ----
	var kinds := {}
	for n in ["Longbow", "Shortbow", "Light Crossbow", "Heavy Crossbow", "Sling", "Javelin", "Light Hammer", "Dagger", "Shortsword", "Pistol", "Bite"]:
		kinds[n] = Ammo.kind_of({"name": n})
	ok("what each attack uses: arrows, bolts (a crossbow isn't a bow), sling bullets, the thrown weapon itself, nothing for a sword or a bite",
		kinds == {"Longbow": "arrows", "Shortbow": "arrows", "Light Crossbow": "bolts", "Heavy Crossbow": "bolts", "Sling": "sling bullets", "Javelin": "javelins",
			"Light Hammer": "light hammers", "Dagger": "daggers", "Shortsword": "", "Pistol": "bullets", "Bite": ""}, kinds)
	var gc := [Ammo.gear_count(Monsters.stats("bugbear-stalker", "2024"), "javelins"), Ammo.gear_count(Monsters.stats("bugbear-warrior", "2024"), "light hammers"),
		Ammo.gear_count(Monsters.stats("bandit", "2024"), "bolts"), Ammo.gear_count(Monsters.stats("scout", "2014"), "arrows")]
	ok("the 2024 gear line says how many: 6 javelins, 3 light hammers; a crossbow alone or a 2014 stat block says none (-1: asked)", gc == [6, 3, -1, -1], gc)
	ok("off by default (the DM switches it on in the table's rules)", not Ammo.on())

	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp/cc-ammo"
	DirAccess.make_dir_recursive_absolute(dir)
	DmDock.PREFS = dir.path_join("app.cfg")
	DmHome.PATH = dir.path_join("dm.json")
	Monsters.dir = dir.path_join("mon")
	DirAccess.make_dir_recursive_absolute(dir.path_join("mon"))
	var img := Image.create(240, 160, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.35, 0.3))
	img.save_jpg(dir.path_join("m.jpg"))
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"},
		"maps": [{"map": dir.path_join("m.jpg"), "at": "2026-12-19 10:00:00", "grid": {"across": 14, "down": 8}, "tokens": [
			{"name": "Rusk", "art": "scout", "ed": "2014", "c": 1, "r": 1, "id": "s1", "hp": 16, "hp_max": 16, "target": "ho"},
			{"name": "Grub", "art": "bugbear-stalker", "ed": "2024", "c": 6, "r": 5, "id": "bb", "hp": 65, "hp_max": 65, "target": "ho"},
			{"name": "Holt", "c": 8, "r": 5, "id": "ho", "owner": "dev-ho", "color": "#5a96f0"}]}]}))
	f.close()
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	home.size = Vector2(1465, 915)
	root.size = Vector2i(1465, 915)
	root.add_child(home)
	await _frames()
	var net = load("res://core/table_net.gd").get_net(self)
	home._host()  # the DM's map open (as tracker_b_check)
	await _frames()
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var mv: Control = home.mv
	var rusk: Dictionary = mv._tokens()[mv._token_index("s1")]
	mv.open_card(mv._token_index("s1"))
	await _frames(4)
	var bow := _row(mv._card_node, "Longbow")
	ok("off: the Longbow's row says nothing of arrows", bow != null and bow.find_child("Ammo", true, false) == null, _said(bow))

	# The switch: one of the house rules (so the players' phones hear it), not in Settings any more.
	mv._table_menu()
	await _frames(4)
	_tap(mv.find_child("HouseRulesRow", true, false))
	await _frames(4)
	var hr: Node = root.get_node_or_null("HouseRules")
	var rule: Node = hr.find_child("Rule_ammo", true, false) if hr != null else null
	ok("the DM's table menu opens House rules, with Endless ammunition on", rule != null and rule.get_meta("on") == true, hr)
	_tap(rule)
	await _frames(4)
	ok("…switched off, it's counted: the table's rule is on (sent to the players with the others)", net.house_rule("ammo") == "on" and Ammo.on(), net.house)
	hr.close()
	await _frames(2)
	mv._show_token_bar()
	await _frames(4)
	bow = _row(mv._card_node, "Longbow")
	ok("on: the first time it asks how many arrows, 10 · 20 · 40", _said(bow) == "arrows: how many?" and _chip(bow, "20") != null, _said(bow))
	ok("…a Shortsword's row says nothing", _row(mv._card_node, "Shortsword").find_child("Ammo", true, false) == null)
	_tap(_chip(bow, "20"))
	await _frames(4)
	bow = _row(mv._card_node, "Longbow")
	ok("20 picked: \"20 arrows\" on the row", _said(bow) == "20 arrows" and int(rusk.get("ammo", {}).get("arrows", -1)) == 20, [_said(bow), rusk.get("ammo")])
	var roll := _chip(bow, "Roll")
	if roll != null:
		_tap(roll)
	await _frames(8)
	bow = _row(mv._card_node, "Longbow")
	ok("a shot: 19 arrows, one spent", _said(bow) == "19 arrows" and int(rusk.ammo.arrows) == 19 and int(rusk.get("ammo_spent", {}).get("arrows", 0)) == 1, [_said(bow), rusk.get("ammo"), rusk.get("ammo_spent")])
	var sword := _chip(_row(mv._card_node, "Shortsword"), "Roll")
	if sword != null:
		_tap(sword)
	await _frames(8)
	ok("a Shortsword roll spends no arrows", int(rusk.ammo.arrows) == 19, rusk.get("ammo"))
	# The count fixed by hand: a tap on it, then −1 and +1.
	_tap(_chip(_row(mv._card_node, "Longbow"), "19 arrows"))
	await _frames(4)
	bow = _row(mv._card_node, "Longbow")
	ok("a tap on \"19 arrows\": the fix, 10 · 20 · 40, −1, +1", _chip(bow, "−1") != null and _chip(bow, "+1") != null and _chip(bow, "40") != null)
	_tap(_chip(bow, "+1"))
	await _frames(4)
	ok("+1 (a re-roll taken back): 20 arrows, none spent", int(rusk.get("ammo", {}).get("arrows", -1)) == 20 and int(rusk.get("ammo_spent", {}).get("arrows", -1)) == 0, [rusk.get("ammo"), rusk.get("ammo_spent")])
	# Out of arrows.
	Ammo.set_count(rusk, "arrows", 0)
	mv.card_state.get("s1", {}).erase("ammo_fix")
	mv._show_token_bar()
	await _frames(4)
	bow = _row(mv._card_node, "Longbow")
	ok("none left: \"Out of arrows\", and Roll anyway", _said(bow) == "Out of arrows" and _chip(bow, "Roll anyway") != null and _chip(bow, "Roll") == null, [_said(bow)])
	_tap(_chip(bow, "Roll anyway"))
	await _frames(8)
	ok("…Roll anyway rolls and stays at none", int(rusk.ammo.arrows) == 0, rusk.get("ammo"))

	# A javelin: its gear line says 6; counted only when thrown (out of its 10 ft. reach).
	var grub: Dictionary = mv._tokens()[mv._token_index("bb")]
	mv.open_card(mv._token_index("bb"))
	await _frames(4)
	var jav := _row(mv._card_node, "Javelin")
	ok("a 2024 bugbear: \"6 javelins\" from its gear line, not asked", _said(jav) == "6 javelins", _said(jav))
	var holt: Dictionary = mv._tokens()[mv._token_index("ho")]
	var near := [DmCard._thrown_now(mv, grub, {"name": "Javelin", "desc": "Melee or Ranged Attack Roll: +5, reach 10 ft. or range 30/120 ft."})]
	holt.c = 11
	near.append(DmCard._thrown_now(mv, grub, {"name": "Javelin", "desc": "Melee or Ranged Attack Roll: +5, reach 10 ft. or range 30/120 ft."}))
	ok("a javelin at Holt 2 squares away (in its 10 ft. reach) is a stab, at 5 squares a throw", near == [false, true], near)
	var aimed := str(grub.target)
	grub["target"] = ""
	ok("…with nobody picked, a throw (counted)", DmCard._thrown_now(mv, grub, {"name": "Javelin", "desc": "Melee or Ranged Attack Roll: +5, reach 10 ft. or range 30/120 ft."}))
	grub["target"] = aimed

	# After the fight: half of what was spent, for the loot.
	var toks := [{"ammo_spent": {"arrows": 5}}, {"ammo_spent": {"arrows": 2, "javelins": 3}}, {"name": "x"}]
	var got := Ammo.pick_up(toks)
	ok("picked up after the fight: half of each monster's, rounded down (2 + 1 arrows, 1 javelin), the counts cleared", got == {"arrows": 3, "javelins": 1} and not toks[0].has("ammo_spent"), [got, toks])
	var rows := Loot.ammo_rows(got)
	ok("…as loot rows of their own (\"Arrows\" 3, \"Javelins\" 1)", rows.size() == 2 and rows.any(func(e): return e.name == "Arrows" and int(e.qty) == 3 and e.kind == "ammo"), rows)
	var rec := {"foes": [], "pool": rows}
	ok("…kept when the DM ticks a creature (the loot rebuilt)", Loot.refresh(rec).filter(func(e): return e.get("kind", "") == "ammo").size() == 2)

	# The whole way, a fight's end into the Rewards: Rusk down, 6 arrows shot, Holt in the fight.
	rusk["hp"] = 0
	rusk["ammo_spent"] = {"arrows": 6}
	net.rewards().clear()
	net._fight_over({"id": "f1", "at": 0.0, "list": [{"id": "ho", "dev": "dev-ho", "name": "Holt"}, {"id": "s1", "name": "Rusk", "art": "scout"},
		{"id": "bb", "name": "Grub", "art": "bugbear-stalker"}]})
	var fr: Array = net.rewards()
	var arows: Array = fr[-1].pool.filter(func(e): return e.get("kind", "") == "ammo") if fr.size() else []
	ok("the fight over: its Rewards claim has \"Arrows\" 3 picked up (half of Rusk's 6), and Rusk's count cleared",
		arows.size() == 1 and arows[0].name == "Arrows" and int(arows[0].qty) == 3 and not rusk.has("ammo_spent"), fr)
	net.rewards().clear()

	# ---- a player's own arrows, from their Gear (the user, 2026-12-19: "needs to also count for the
	# players if the DM has the option enabled") ----
	var ann := {"id": "rg", "meta": {"rules": "2014"}, "identity": {"name": "Ann"}, "classes": [{"name": "Ranger", "level": 3, "hitDie": 10}],
		"abilities": {"dex": {"base": 16}}, "hp": {"base": 24}, "spells": [], "features": [], "state": {}, "items": [
			{"id": "lb", "name": "Longbow", "quantity": 1, "equipped": true, "weight": 2, "weapon": {"category": "martial", "attack": "ranged", "baseType": "Longbow",
				"damage": "1d8", "damageType": "Piercing", "properties": ["Ammunition", "Heavy", "Two-Handed"], "range": 150, "longRange": 600}},
			{"id": "ar", "name": "Arrows (20)", "quantity": 1, "weight": 1, "type": "Ammunition"},
			{"id": "ma", "name": "Arrows", "quantity": 5, "weight": 0.05, "magic": true}]}
	var sh = load("res://ui/sheet.gd").new().setup(ann)
	root.add_child(sh)
	await _frames(4)
	var bows: Array = sh.s.attacks.filter(func(x): return str(x.name) == "Longbow")
	var lbow: Dictionary = bows[0] if bows.size() else {}
	ok("a player's longbow shoots arrows; their Gear holds 20 (a bundle of 20; magic arrows not counted)", Ammo.player_kind(lbow) == "arrows" and Ammo.have(ann, "arrows") == 20, Ammo.have(ann, "arrows"))
	ok("…the Attacks card says \"20 arrows\" under the Longbow", sh.find_children("*", "Label", true, false).any(func(l): return l.is_visible_in_tree() and str(l.text).contains("20 arrows")))
	sh._roll_attack(lbow)
	await _frames(8)
	var loose: Array = ann.items.filter(func(x): return str(x.name) == "Arrows" and not x.get("magic", false))
	ok("a shot: 19 left (the bundle opened: Arrows (20) ×0, Arrows 19), one spent, said under the roll",
		Ammo.have(ann, "arrows") == 19 and int(ann.items[1].quantity) == 0 and loose.size() == 1 and int(loose[0].quantity) == 19 and int(ann.state.get("ammoSpent", {}).get("arrows", 0)) == 1
		and int(ann.items[2].quantity) == 5 and root.find_children("*", "Label", true, false).any(func(l): return str(l.text) == "19 arrows left"), [ann.items, ann.state])
	var arl: Array = root.find_children("*", "Label", true, false).filter(func(l): return str(l.text) == "19 arrows left")
	var hitl: Array = arl[0].get_parent().get_children().filter(func(l): return l is Label and str(l.text).begins_with("To hit")) if arl.size() else []
	ok("…\"19 arrows left\" under the to-hit line (the number keeps its place), not in the History", hitl.size() == 1 and hitl[0].get_index() < arl[0].get_index()
		and sh._last_hit.get("rolls", []).size() > 0 and not sh._last_hit.get("rolls", []).any(func(r): return str(r).contains("arrows left")), [hitl.size(), arl.size()])
	# Out of arrows: asked, Roll anyway rolls without counting.
	loose[0]["quantity"] = 0
	sh._last_hit = {}
	sh._roll_attack(lbow)
	await _frames(4)
	var anyway := _chip(_asked("Longbow · out of arrows"), "Roll anyway")
	ok("none left: \"Longbow · out of arrows\", Roll anyway", anyway != null)
	_tap(anyway)
	await _frames(8)
	ok("…Roll anyway: rolled, still none, nothing more spent", str(sh._last_hit.get("name", "")) == "Longbow" and Ammo.have(ann, "arrows") == 0 and int(ann.state.ammoSpent.arrows) == 1, [sh._last_hit, ann.state])
	# None in Gear at all: the first shot asks how many, and they go in Gear.
	ann.items = ann.items.filter(func(x): return not Ammo._plain(x, "arrows"))
	sh._roll_attack(lbow)
	await _frames(4)
	var c20 := _chip(_asked("Longbow · how many arrows?"), "20")
	ok("no arrows in Gear: \"Longbow · how many arrows?\" 10 · 20 · 40", c20 != null and _chip(_asked("Longbow · how many arrows?"), "40") != null)
	_tap(c20)
	await _frames(8)
	ok("…20: \"Arrows\" 20 in Gear, then the shot: 19", Ammo.have(ann, "arrows") == 19 and int(ann.state.ammoSpent.arrows) == 2, [ann.items, ann.state])
	# The one-tap attack (the turn strip's Attack ›, the rail) counts too.
	sh.rail_attack(lbow)
	await _frames(10)
	ok("the one-tap attack: 18", Ammo.have(ann, "arrows") == 18 and int(ann.state.ammoSpent.arrows) == 3, ann.state)
	# Loose arrows go before a bundle is opened.
	var mix := {"items": [{"id": "b", "name": "Arrows (20)", "quantity": 1}, {"id": "l", "name": "Arrows", "quantity": 3}], "state": {}}
	Ammo.use_one(mix, "arrows")
	ok("loose arrows are shot before a bundle is opened (Arrows (20) ×1 kept, Arrows 2)", int(mix.items[0].quantity) == 1 and int(mix.items[1].quantity) == 2, mix.items)
	# A sword takes none.
	ok("a sword isn't an ammunition weapon", Ammo.player_kind({"name": "Longsword", "kind": "weapon", "notes": "Martial, Versatile"}) == "")
	# Off: nothing counted.
	net.set_house("ammo", "off")
	sh.rail_attack(lbow)
	await _frames(10)
	ok("the DM's rule off: a shot takes none", Ammo.have(ann, "arrows") == 18, ann.items)
	net.set_house("ammo", "on")
	# The fight's end on Ann's phone: half of her 3 back (1), said; the spent count gone.
	var dm_ch: Dictionary = net.ch
	# On a player's phone the rule comes from the host, with the others (a "players" message's house),
	# whatever that phone's own saved rules say.
	net.set_house("ammo", "off")
	net.role = "guest"
	net.house = {"potion": "bonus", "rules": "own", "ammo": "on"}
	ok("a player's phone: the DM's rule from the host counts, not its own saved one", Ammo.on())
	net.ch = ann
	net._my_fight_over({"id": "f2", "list": [{"id": "me", "dev": net.device_id(), "name": "Ann"}]})
	ok("the fight over, on her phone: 1 of her 3 arrows back in Gear (19), said, the count cleared",
		Ammo.have(ann, "arrows") == 19 and not ann.state.has("ammoSpent") and str(net.alert.get("text", "")).contains("You pick up 1 of the 3 arrows you shot"), [net.alert, ann.state])
	net.ch = dm_ch
	net.role = "host"
	sh.queue_free()
	await _frames(2)

	net.peers.clear()
	net.stop()
	print("ammo: %d failed" % fails)
	quit(1 if fails else 0)
