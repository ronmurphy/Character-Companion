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
	ok("off by default (the DM switches it on in Settings)", not Ammo.on())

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
	mv._sel = mv._token_index("s1")
	mv._show_token_bar()
	await _frames(4)
	var bow := _row(mv._card_node, "Longbow")
	ok("off: the Longbow's row says nothing of arrows", bow != null and bow.find_child("Ammo", true, false) == null, _said(bow))

	Ammo.set_on(true)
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
	mv._sel = mv._token_index("bb")
	mv._show_token_bar()
	await _frames(4)
	var jav := _row(mv._card_node, "Javelin")
	ok("a 2024 bugbear: \"6 javelins\" from its gear line, not asked", _said(jav) == "6 javelins", _said(jav))
	var holt: Dictionary = mv._tokens()[mv._token_index("ho")]
	var near := [DmCard._thrown_now(mv, grub, {"name": "Javelin", "desc": "Melee or Ranged Attack Roll: +5, reach 10 ft. or range 30/120 ft."})]
	holt.c = 11
	near.append(DmCard._thrown_now(mv, grub, {"name": "Javelin", "desc": "Melee or Ranged Attack Roll: +5, reach 10 ft. or range 30/120 ft."}))
	ok("a javelin at Holt 2 squares away (in its 10 ft. reach) is a stab, at 5 squares a throw", near == [false, true], near)

	# After the fight: half of what was spent, for the loot.
	var toks := [{"ammo_spent": {"arrows": 5}}, {"ammo_spent": {"arrows": 2, "javelins": 3}}, {"name": "x"}]
	var got := Ammo.pick_up(toks)
	ok("picked up after the fight: half of each monster's, rounded down (2 + 1 arrows, 1 javelin), the counts cleared", got == {"arrows": 3, "javelins": 1} and not toks[0].has("ammo_spent"), [got, toks])
	var rows := Loot.ammo_rows(got)
	ok("…as loot rows of their own (\"Arrows\" 3, \"Javelins\" 1)", rows.size() == 2 and rows.any(func(e): return e.name == "Arrows" and int(e.qty) == 3 and e.kind == "ammo"), rows)
	var rec := {"foes": [], "pool": rows}
	ok("…kept when the DM ticks a creature (the loot rebuilt)", Loot.refresh(rec).filter(func(e): return e.get("kind", "") == "ammo").size() == 2)

	net.peers.clear()
	net.stop()
	print("ammo: %d failed" % fails)
	quit(1 if fails else 0)
