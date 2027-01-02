# A monster's turn in the DM's turn order (the user's pick B, 2026-12-19: mockups/shots/app/
# tracker-attacks-options.jpg; Gabe, game night 2026-12-18, closed the monster card and couldn't find
# its roll again, tapped the scimitar meaning the crossbow, and wanted a flag past its Multiattack):
# on its turn its row opens by itself, nearest in reach picked already; the players as chips (the
# user's idea, 2026-12-19, for 12 at a table: tracker-targets-options.jpg C), kept from turn to turn;
# its attacks there, a sword or a bow; MISS or HIT said plainly; "Attack 1 of 2" and the flag on a
# 3rd; a melee attack out of reach says Move first and doesn't walk off by itself; the card keeps
# the rest, and Card brings it back. Also Monsters.attacks_per_turn on the SRD's Multiattacks.
# Its own ports and prefs: CC_TABLE_PORTS=-19080 CC_TABLE_CFG=DIR/t.cfg CC_AGENT_FILES=DIR/agent_files godot --headless --path app -s res://tests/tracker_b_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Monsters := preload("res://core/monsters.gd")
const Fight := preload("res://core/fight.gd")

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

func _labels(n: Node) -> Array:
	if n == null or not is_instance_valid(n):
		return []
	return n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _panel_of(root_: Node, text: String) -> Control:
	if root_ == null or not is_instance_valid(root_):
		return null
	for l in root_.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text == text:
			var p: Node = l
			while p != null and not (p is PanelContainer):
				p = p.get_parent()
			return p
	return null

# In the attack row named row_name, the chip saying chip_text.
func _chip_in_row(root_: Node, row_name: String, chip_text: String) -> Control:
	if root_ == null or not is_instance_valid(root_):
		return null
	for l in root_.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text == row_name:
			var p: Node = l
			while p != null and not (p is PanelContainer and str(p.name).begins_with("Attack")):
				p = p.get_parent()
			if p != null:
				return _panel_of(p, chip_text)
	return null

func _row(root_: Node, row_name: String) -> Control:
	for l in root_.find_children("*", "Label", true, false) if root_ != null and is_instance_valid(root_) else []:
		if l.is_visible_in_tree() and l.text == row_name:
			var p: Node = l
			while p != null and not (p is PanelContainer and str(p.name).begins_with("Attack")):
				p = p.get_parent()
			return p
	return null

func _count(tu) -> String:
	var c = tu._turn_box.find_child("AttackCount", true, false) if is_instance_valid(tu._turn_box) else null
	return str(c.get_meta("said", "")) if c != null else ""

# A creature's row in the turn order's list (its name, the row's panel).
func _list_row(tu, nm: String) -> Control:
	for l in tu._tracker.find_children("*", "Label", true, false) if is_instance_valid(tu._tracker) else []:
		if l.is_visible_in_tree() and l.text == nm and not (is_instance_valid(tu._turn_box) and tu._turn_box.is_ancestor_of(l)):
			var p: Node = l
			while p != null and not (p is PanelContainer):
				p = p.get_parent()
			return p
	return null

func _tok(mv, id: String) -> Dictionary:
	var i: int = mv._token_index(id)
	return mv._tokens()[i] if i >= 0 else {}

func _run() -> void:
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		print("FAIL set CC_TABLE_PORTS and CC_AGENT_FILES, so this check meets no real table and keeps out of the app's own chats")
		quit(1)
		return
	# ---- how many attacks a turn, from the SRD's Multiattacks ----
	var per := {}
	for pair in [["scout", "2014"], ["scout", "2024"], ["bandit", "2014"], ["marilith", "2014"], ["tarrasque", "2014"], ["drider", "2014"], ["wight", "2014"],
			["gladiator", "2014"], ["hydra", "2014"], ["violet-fungus", "2014"], ["xorn", "2024"], ["medusa", "2024"], ["warrior-veteran", "2024"],
			["dryad", "2024"], ["mummy-lord", "2024"], ["clay-golem", "2024"], ["oni", "2024"], ["mummy", "2014"]]:
		per["%s %s" % pair] = Monsters.attacks_per_turn(Monsters.stats(pair[0], pair[1]))
	var want := {"scout 2014": 2, "scout 2024": 2, "bandit 2014": 1, "marilith 2014": 7, "tarrasque 2014": 5, "drider 2014": 3, "wight 2014": 2,
		"gladiator 2014": 3, "hydra 2014": 0, "violet-fungus 2014": 0, "xorn 2024": 4, "medusa 2024": 3, "warrior-veteran 2024": 2,
		"dryad 2024": 1, "mummy-lord 2024": 1, "clay-golem 2024": 3, "oni 2024": 2, "mummy 2014": 1}
	# A DM's own stat block, the swap in the same sentence: still two.
	per["own knight"] = Monsters.attacks_per_turn({"actions": [{"name": "Multiattack", "desc": "The knight makes two Longsword attacks and can replace one attack with a Shield Bash."}]})
	want["own knight"] = 2
	ok("attacks a turn from its Multiattack: two or the other way (the most), \"replace one\" adds none, a breakdown isn't counted twice, heads or 1d4: unknown (0), none: 1",
		per == want, per)

	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp/cc-tracker-b"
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
			{"name": "Rusk", "art": "scout", "ed": "2014", "c": 3, "r": 3, "id": "s1", "hp": 16, "hp_max": 16},
			{"name": "Holt", "c": 8, "r": 3, "id": "ho", "owner": "dev-ho", "color": "#5a96f0"},
			{"name": "Mira", "c": 4, "r": 3, "id": "mi", "owner": "dev-mi", "color": "#5aa3a4"},
			{"name": "Brenna", "c": 12, "r": 6, "id": "br", "owner": "dev-br", "color": "#aa78d2"}]}]}))
	f.close()
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	home.size = Vector2(1465, 915)
	root.size = Vector2i(1465, 915)
	root.add_child(home)
	var tu: Control = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character({}, "obsidian")
	tu.active = true
	await _frames()
	var net = load("res://core/table_net.gd").get_net(self)
	home._host()
	await _frames()
	var mv: Control = home.mv
	# The three players' phones at the table (as move_check): not on the bench.
	net.process_mode = Node.PROCESS_MODE_DISABLED  # no real phones to poll (as move_check)
	for k in 3:
		net.peers[90 + k] = {"tcp": null, "state": "in", "device": ["dev-ho", "dev-mi", "dev-br"][k], "name": ["Holt", "Mira", "Brenna"][k], "char": "", "out": []}
	mv._start_fight()
	await _frames()
	ok("a laptop-sized window: the DM's column, the turn order a list in it", mv.dock_ok() and tu.list_mode(), [mv.size, mv.phone])
	net.fight_op({"op": "init", "id": "s1", "total": 18})
	for p in [["ho", 12], ["mi", 10], ["br", 6]]:  # the players' places, from Fight! (their tokens): the DM types their rolls
		net.fight_op({"op": "init", "id": p[0], "total": p[1]})
	net.fight_op({"op": "next"})  # Begin: the scout first (18)
	await _frames(10)
	var rusk := _tok(mv, "s1")
	ok("its turn: its row opened by itself, \"Attacking\" with Attack 1 of 2 (the scout's Multiattack)",
		str(net.fight.get("cur", "")) == "s1" and is_instance_valid(tu._turn_box) and "Attacking" in _labels(tu._turn_box) and _count(tu) == "Attack 1 of 2",
		[net.fight.get("cur"), _labels(tu._turn_box), _count(tu)])
	ok("nobody picked yet: the nearest in reach (Mira, beside it) picked by itself", str(rusk.get("target", "")) == "mi", rusk.get("target"))
	var chips: Array = tu._turn_box.find_child("TargetChips", true, false).get_children().map(func(c): return str(c.name)) if is_instance_valid(tu._turn_box) else []
	ok("the players as chips, nearest first, then Nobody", chips == ["Target_Mira", "Target_Holt", "Target_Brenna", "Target_Nobody"], chips)
	var mira_chip = tu._turn_box.find_child("Target_Mira", true, false)
	ok("Mira's chip: the one picked, in reach", mira_chip != null and mira_chip.get_meta("cur", false) and mira_chip.get_meta("near", false))
	# Faces only, in one row (the user's pick D of dm-attack-faces-options.jpg, 2026-12-20: names
	# wrapped to two or three rows); the line under them names the one picked.
	var tch: Node = tu._turn_box.find_child("TargetChips", true, false)
	var ys: Array = tch.get_children().map(func(c): return int(c.position.y)) if tch != null else []
	ok("pick D: faces only, no names on the chips, all on one row", tch != null and tch.find_children("*", "Label", true, false).is_empty() and ys.min() == ys.max()
		and mira_chip.tooltip_text == "Mira · in reach", [_labels(tch) if tch != null else null, ys, mira_chip.tooltip_text if mira_chip != null else ""])
	ok("pick D: the line under them names Mira", _labels(tu._turn_box.find_child("TargetLine", true, false)).any(func(x): return x.begins_with("Mira")), _labels(tu._turn_box))
	# A hold (a right-click here) names a face above it, and doesn't aim at it.
	var holt_face: Control = tu._turn_box.find_child("Target_Holt", true, false)
	if holt_face != null:
		var rc := InputEventMouseButton.new()
		rc.button_index = MOUSE_BUTTON_RIGHT
		rc.pressed = true
		rc.global_position = holt_face.get_global_rect().get_center()
		holt_face.gui_input.emit(rc)
	await _frames(3)
	var ftip: Control = holt_face.get_node_or_null("FaceTip") if holt_face != null else null
	ok("pick D: a hold on Holt's face shows \"Holt · N squares away\" above it; Mira stays the target", ftip != null and ftip.visible and _labels(ftip).size() == 1
		and str(_labels(ftip)[0]).begins_with("Holt · ") and ftip.get_global_rect().end.y <= holt_face.get_global_rect().position.y + 1 and str(rusk.get("target", "")) == "mi",
		[_labels(ftip) if ftip != null else null, ftip.get_global_rect() if ftip != null else null, rusk.get("target")])
	# Roll with is one button till it's tapped (the user's pick A, 2026-12-28); then one row in the list: Normal · Adv. · Disadv.
	var rw: Control = tu._turn_box.find_child("RollWith", true, false)
	ok("the list's Roll with: one button", rw != null and rw.is_visible_in_tree() and not tu._turn_box.find_child("Adv_0", true, false).is_visible_in_tree(), _labels(tu._turn_box))
	_tap(rw)
	await _frames(6)
	var a0: Control = tu._turn_box.find_child("Adv_0", true, false)
	var a2: Control = tu._turn_box.find_child("Adv_-1", true, false)
	ok("pick D: the list's Roll with on one row: Normal, Adv., Disadv.", a0 != null and a2 != null and absf(a0.global_position.y - a2.global_position.y) < 1
		and _labels(a2) == ["Disadv."] and a2.tooltip_text == "Disadvantage", [a0.global_position if a0 else null, a2.global_position if a2 else null, _labels(a2) if a2 else null])
	# The card waits for its row's Card chip (the user's test, 2026-12-20: "it's a reference, you don't
	# always need that information").
	ok("its token picked, its card not up by itself", mv._sel == mv._token_index("s1") and not mv.card_shown(), [mv._sel, mv.card_shown()])
	var s1_chip: Control = tu._tracker.find_child("CardChip_s1", true, false)
	ok("…a Card chip on its row", s1_chip != null)
	if s1_chip != null:
		_tap(s1_chip)
	await _frames(6)
	ok("its Card chip brings the card, beside the list (the list has the column's whole height)", mv._sel == mv._token_index("s1") and mv.card_shown() and mv._card_node.get_global_rect().position.x >= tu._tracker.get_global_rect().end.x
		and float(tu._dock.get("max_h", 0)) >= mv.column_rect().size.y - 1,
		[mv._sel, mv._card_node.get_global_rect(), tu._tracker.get_global_rect(), mv.column_rect(), tu._dock])
	ok("the card keeps the rest; its attacks are in the turn order, not twice", "Its attacks this turn: in the turn order, under its name." in _labels(mv._card_node)
		and _chip_in_row(mv._card_node, "Shortsword", "Roll") == null, _labels(mv._card_node))
	# The UI audit #1 + #2 (the user's pick C, 2026-12-20): the whole turn in the list. Under who it's
	# attacking, its feet, Move, Dash and Disengage; the card is its stat block (no Dash, no picker).
	var tchips = tu._turn_box.find_child("TargetChips", true, false)
	var mline = tu._turn_box.find_child("MoveLine", true, false)
	ok("UI audit #2: the list's move line under the chips: 30 of 30 ft left, Dash, Disengage, Hide (no Move: Mira's in reach)",
		mline != null and tchips != null and _labels(mline) == ["30 of 30 ft left", "Dash", "Disengage", "Hide", "More ›"] and mline.get_parent() == tchips.get_parent().get_parent(), _labels(mline) if mline != null else null)
	ok("UI audit #1 + #2: the card in the list's time: no move line, no name chips, no Target: chip",
		mv._card_node.find_child("MoveLine", true, false) == null and mv._card_node.find_child("TargetChips", true, false) == null
		and not _labels(mv._card_node).any(func(x): return x.begins_with("Target:") or x.begins_with("Move: ")), _labels(mv._card_node))
	ok("UI audit #1: no Attack menu in the list's bar", not _labels(tu._tracker).any(func(x): return x.begins_with("Attack ▾") or x.begins_with("Attack ▴")), _labels(tu._tracker))
	ok("no bar switch in the DM's list (the list is always the list)", tu.list_mode() and not ("▭" in _labels(tu._tracker)), _labels(tu._tracker))
	var sword := _row(tu._turn_box, "Shortsword")
	var bow := _row(tu._turn_box, "Longbow")
	ok("melee and ranged look different: the Shortsword's row a sword (melee), the Longbow's a bow (ranged)", sword != null and str(sword.name) == "Attack_melee" and bow != null and str(bow.name) == "Attack_ranged"
		and "melee" in _labels(sword) and "ranged" in _labels(bow), [sword.name if sword else null, bow.name if bow else null])

	# The DM's slip (the user, 2026-12-20: "roll to attack without choosing a player ... i have done
	# it at least 5 times today"): never picked (nobody in reach at its turn's start), Roll is the
	# reminder, not a roll.
	rusk["target"] = ""
	tu.mark_dirty()
	mv._show_token_bar()
	await _frames(6)
	var roll0 := _chip_in_row(tu._turn_box, "Shortsword", "Roll")
	var had_roll0: bool = roll0 != null  # (the row is built again after the tap)
	if had_roll0:
		_tap(roll0)
	await _frames(6)
	ok("nobody picked: Roll says \"choose a target from the tokens in the turn order list\", and doesn't roll", had_roll0 and str(rusk.get("target", "")) == ""
		and str(net.alert.get("text", "")) == DmCard.NO_TARGET_TURN and tu._turn_box.find_child("RollResult", true, false) == null and _count(tu) == "Attack 1 of 2",
		[had_roll0, rusk.get("target"), net.alert, _count(tu)])
	net.dismiss()
	# Its Nobody face tapped: nobody on purpose (a door, someone with no token), so a roll goes.
	var sword_a: Dictionary = (Monsters.of(rusk).get("actions", []) as Array).filter(func(x): return str(x.get("name", "")) == "Shortsword")[0]
	var nobody = tu._turn_box.find_child("Target_Nobody", true, false)
	var had_nobody: bool = nobody != null
	if had_nobody:
		_tap(nobody)
	await _frames(6)
	ok("…its Nobody face tapped: nobody on purpose, no reminder", had_nobody and not DmCard.no_target(mv, rusk, sword_a) and net.alert.is_empty(), [had_nobody, net.alert])
	var mira_again = tu._turn_box.find_child("Target_Mira", true, false)
	if mira_again != null:
		_tap(mira_again)
	await _frames(6)
	ok("…Mira picked again", str(rusk.get("target", "")) == "mi" and not mv.card_state.s1.get("nobody", false), [rusk.get("target"), mv.card_state.s1])

	# Roll the Shortsword at Mira: its answer under the attacks; one made.
	var roll := _chip_in_row(tu._turn_box, "Shortsword", "Roll")
	if roll != null:
		_tap(roll)
	await _frames(8)
	var res = tu._turn_box.find_child("RollResult", true, false) if is_instance_valid(tu._turn_box) else null
	ok("Roll: its answer in the turn order, the dice under a MISS / HIT word or the Hit line", res != null and _labels(res).any(func(x): return x.begins_with("Hit: d20")), _labels(tu._turn_box))
	ok("…and Attack 2 of 2", _count(tu) == "Attack 2 of 2", _count(tu))
	ok("…without walking: Rusk still where it stood", int(rusk.c) == 3 and int(rusk.r) == 3, [rusk.c, rusk.r])
	ok("UI audit #2: after the roll, no End turn › over Next turn ›, and no Move (N ft left) or Drag it in the list",
		not _labels(tu._turn_box).any(func(x): return x == "End turn ›" or x.begins_with("Move (") or x.begins_with("Drag it")) and "Next turn ›" in _labels(tu._tracker), _labels(tu._tracker))

	# Holt's chip: he's the target now; the Shortsword can't reach him: Move first, Roll anyway.
	var holt_chip = tu._turn_box.find_child("Target_Holt", true, false)
	if holt_chip != null:
		_tap(holt_chip)
	await _frames(8)
	ok("tapping Holt's chip aims at Holt", str(rusk.get("target", "")) == "ho", rusk.get("target"))
	var tline = tu._turn_box.find_child("TargetLine", true, false)
	ok("under the chips: Holt and how far", tline != null and _labels(tline).any(func(x): return x.begins_with("Holt") and x.ends_with("sq away")) and _panel_of(tline, "Move") == null, _labels(tline))
	mline = tu._turn_box.find_child("MoveLine", true, false)
	ok("UI audit #2: one Move, on the move line: 30 of 30 ft left, Move, Dash, Disengage, Hide, More", mline != null and _labels(mline) == ["30 of 30 ft left", "Move", "Dash", "Disengage", "Hide", "More ›"]
		and tu._turn_box.find_children("Move", "", true, false).size() == 1, _labels(mline) if mline != null else null)
	ok("the Shortsword says Move first (no Roll that walks, no Move of its own), and Roll anyway", _labels(_row(tu._turn_box, "Shortsword")).any(func(x): return x.begins_with("Holt is ") and x.ends_with(" sq away: Move first"))
		and _chip_in_row(tu._turn_box, "Shortsword", "Move") == null and _chip_in_row(tu._turn_box, "Shortsword", "Roll anyway") != null and _chip_in_row(tu._turn_box, "Shortsword", "Roll") == null,
		_labels(_row(tu._turn_box, "Shortsword")))
	# The roll at Mira, still on screen: its Send stays hers (it said "Send 5 to Holt" before).
	var snd: Dictionary = load("res://ui/dm_card.gd")._state(mv, rusk).get("send", {})
	var sends: Array = _labels(tu._turn_box).filter(func(x): return x.begins_with("Send "))
	ok("Holt picked after the roll at Mira: that roll's Send is still Mira's", str(snd.get("to", "")) == "Mira" and str(snd.get("to_dev", "")) == "dev-mi"
		and sends.all(func(x): return x.ends_with(" to Mira ›")), [snd.get("to"), sends])
	# The DM's own call on that roll (Miss / Hit), after picking Holt: its swing goes to Mira, who it was at.
	var res0 = tu._turn_box.find_child("RollResult", true, false)
	var lines_said := []
	for word in ["Miss", "Hit"]:
		var sw := _panel_of(res0, word)
		if sw != null:
			_tap(sw)
			await _frames(4)
			res0 = tu._turn_box.find_child("RollResult", true, false)
			var dl: Dictionary = (mv.monster_turn.done as Array)[-1]
			lines_said.append([str(dl.w), str(dl.after) == "your call", dl.get("rolled", ["", ""]), res0 != null and res0.get_meta("new", false)])
	# Its line in the turn's attacks goes by the DM's word, and back to the roll's own when that's what they say; and the
	# answer counts as new, so its Send, which comes under it, is scrolled to (walkthrough, 2027-01-02).
	ok("the DM's Miss, then Hit: the attack's line says so, the other way from the roll \"your call\"", lines_said.size() == 2
		and lines_said[0][0] == "MISS" and lines_said[1][0] in ["HIT", "CRITICAL HIT"] and lines_said.filter(func(x): return x[1]).size() == (2 if str(lines_said[0][2][0]) == "" else 1), lines_said)
	ok("...and each scrolls to its answer", lines_said.size() == 2 and lines_said.all(func(x): return x[3]), lines_said)
	var fx: Array = net.combat_log.filter(func(x): return str(x.get("k", "")) == "fx")
	ok("…the DM's Miss / Hit on Mira's roll plays at Mira, not Holt", fx.size() > 0 and str(fx[-1].get("to_id", "")) == "mi", fx.map(func(x): return x.get("to_id")))
	# Say the roll at Mira hit, and the DM didn't Send it before rolling again.
	var st0: Dictionary = load("res://ui/dm_card.gd")._state(mv, rusk)
	if st0.get("send") is Dictionary:
		st0.send["miss"] = false
		st0.send.erase("dm_call")
	var anyway := _chip_in_row(tu._turn_box, "Shortsword", "Roll anyway")
	if anyway != null:
		_tap(anyway)
	await _frames(8)
	var parked = tu._turn_box.find_child("SendParked", true, false) if is_instance_valid(tu._turn_box) else null
	ok("the unsent hit at Mira waits on its line, with its own Send to Mira", parked != null and _labels(parked).any(func(x): return x.begins_with("Send ") and x.ends_with(" to Mira ›")), _labels(tu._turn_box))
	var sent_before: int = net.combat_log.size()
	if parked != null:
		_tap(parked)
	await _frames(6)
	var hits: Array = net.combat_log.filter(func(x): return str(x.get("k", "")) == "hit" and str(x.get("to", "")) == "Mira" and not x.get("miss", false) and int(x.get("dmg", 0)) > 0)
	ok("…its Send sends it (History has the hit on Mira), and the line says Sent", (mv.monster_turn.get("done", [{}]) as Array)[0].has("sent") and hits.size() == 1
		and tu._turn_box.find_child("SendParked", true, false) == null, [(mv.monster_turn.get("done", [{}]) as Array)[0].has("sent"), hits.size(), sent_before])
	# What Mira's phone gets says how it attacked: a melee one, seen (Duet's SRD gaps, 2026-12-20, #16
	# and #19: no Deflect Missiles against a sword, no Uncanny Dodge against one it can't see).
	var mira_got: Array = []
	var buf := PackedByteArray()
	for b in net.peers[91].out:
		buf.append_array(b)
	for line in buf.get_string_from_utf8().split("\n", false):
		var mm = JSON.parse_string(line)
		if mm is Dictionary and mm.get("m") is Dictionary and str(mm.m.get("t", "")) == "hit":
			mira_got.append(mm.m.h)
	ok("#16/#19: the hit Mira's phone gets: kind melee, not unseen", mira_got.size() >= 1 and str(mira_got[-1].get("kind", "")) == "melee" and mira_got[-1].get("unseen", true) == false,
		mira_got.map(func(x): return [x.get("attack"), x.get("kind"), x.get("unseen")]))
	ok("Roll anyway: it rolls where it stands, 2 of 2 made", int(rusk.c) == 3 and int(rusk.r) == 3 and _count(tu) == "2 of 2 attacks made", [rusk.c, _count(tu)])
	var d1 = tu._turn_box.find_child("Done1", true, false) if is_instance_valid(tu._turn_box) else null
	ok("the 1st attack's line above them now: 1st · Shortsword → Mira", d1 != null and _labels(d1).has("1st · Shortsword → Mira:"), _labels(tu._turn_box))
	var shoot := _chip_in_row(tu._turn_box, "Longbow", "Roll")
	if shoot != null:
		_tap(shoot)
	await _frames(8)
	ok("a 3rd (the Longbow at Holt): allowed, flagged", _count(tu) == "3rd attack · Multiattack is 2", _count(tu))
	ok("all that in the list: still 330 wide, nothing runs under the card beside it", tu._tracker.get_global_rect().size.x <= DmDock.W + 1
		and (not is_instance_valid(mv._card_node) or not mv._card_node.is_visible_in_tree() or mv._card_node.get_global_rect().position.x >= tu._tracker.get_global_rect().end.x), [tu._tracker.get_global_rect(), mv._card_node.get_global_rect() if is_instance_valid(mv._card_node) else null])

	# A row tap picks that one (the UI audit #4, 2026-12-20, then the user's test the same day: the card
	# by its row's Card chip, "a button at the right end of the tracker"). Holt's: his card, his place
	# in the order and Conditions on it.
	var holt_row := _list_row(tu, "Holt")
	if holt_row != null:
		_tap(holt_row)
	await _frames(6)
	ok("a tap on Holt's row picks him, no card, no pop-up", mv._sel == mv._token_index("ho") and not mv.card_shown() and not is_instance_valid(tu._pop), [mv._sel, mv.card_shown()])
	var ho_card: Control = tu._tracker.find_child("CardChip_ho", true, false)
	if ho_card != null:
		_tap(ho_card)
	await _frames(6)
	var fr = mv._card_node.find_child("FightRows", true, false) if is_instance_valid(mv._card_node) else null
	ok("UI audit #4: a tap on Holt's row: his card, no pop-up, \"In the order: 2nd · 12\" and Conditions + Add on it",
		mv._sel == mv._token_index("ho") and not is_instance_valid(tu._pop) and fr != null and "In the order: 2nd · 12" in _labels(fr) and "+ Add" in _labels(fr)
		and tu._tracker.find_child("CardChip", true, false) == null, [mv._sel, _labels(fr) if fr != null else null])
	ok("UI audit #4: Holt's card (not his turn): Their turn now, one tap", fr != null and fr.find_child("TheirTurnNow", true, false) != null)
	var rusk_row := _list_row(tu, "Rusk")
	if rusk_row != null:
		_tap(rusk_row)
	await _frames(6)
	ok("a tap on Rusk's row picks it: Holt's card closed (its turn box stays)", mv._sel == mv._token_index("s1") and not mv.card_shown() and not is_instance_valid(tu._pop) and is_instance_valid(tu._turn_box), mv._sel)
	var s1_card: Control = tu._tracker.find_child("CardChip_s1", true, false)
	if s1_card != null:
		_tap(s1_card)
	await _frames(6)
	ok("UI audit #4: Rusk's Card chip: its card again", mv._sel == mv._token_index("s1") and mv.card_shown(), mv._sel)
	ok("UI audit #4: Rusk's card on its own turn: no Their turn now", mv._card_node.find_child("TheirTurnNow", true, false) == null and mv._card_node.find_child("TurnOrderGo", true, false) != null)
	# + Add on its card: the rounds and the conditions (the turn order's pop-up's, now cond_pop).
	var rows_before = mv._card_rows
	_tap(_panel_of(mv._card_node, "+ Add"))
	await _frames(4)
	var fright = tu._pop.find_child("Cond_Frightened", true, false) if is_instance_valid(tu._pop) else null
	ok("UI audit #4: + Add opens the conditions to put on", fright != null and _labels(tu._pop).has("Rounds:"), _labels(tu._pop) if is_instance_valid(tu._pop) else null)
	if fright != null:
		_tap(fright)
	await _frames(8)
	var on_card = mv._card_node.find_child("Cond_Frightened", true, false)
	ok("UI audit #4: Frightened put on: on its card with ×, and in the fight", on_card != null and _labels(on_card).any(func(x): return x.begins_with("Frightened") and x.ends_with("×"))
		and Fight.entry(net.fight, "s1").get("conds", []).any(func(c): return str(c.n) == "Frightened"), _labels(mv._card_node))
	ok("UI audit #4: …the card not made again, only its fight rows (a name or hit points being typed stay)", is_same(mv._card_rows, rows_before) and is_instance_valid(rows_before))
	if on_card != null:
		_tap(on_card)
	await _frames(8)
	ok("UI audit #4: its × takes it off", mv._card_node.find_child("Cond_Frightened", true, false) == null and not Fight.entry(net.fight, "s1").get("conds", []).any(func(c): return str(c.n) == "Frightened"))
	# Turn order ›: its place in the order (Earlier, Later, Set initiative, Take out of the fight).
	_tap(_panel_of(mv._card_node, "Turn order ›"))
	await _frames(4)
	var ol: Array = _labels(tu._pop) if is_instance_valid(tu._pop) else []
	ok("UI audit #4: Turn order › on its card: its initiative, Earlier, Later, Set initiative, Take out of the fight",
		ol.has("Earlier") and ol.has("Later") and ol.has("Set initiative") and ol.has("Take out of the fight") and ol.any(func(x): return x.begins_with("Initiative 18")), ol)
	tu._close_pop()
	await _frames(2)

	# Move first: Move walks it next to Holt (its 30 ft), then it can Roll. Disengaged: Mira gets no
	# opportunity attack as it leaves her (that stop has checks of its own, move_check).
	mv.monster_turn["disengage"] = true
	var go = tu._turn_box.find_child("MoveLine", true, false).find_child("Move", true, false) if tu._turn_box.find_child("MoveLine", true, false) != null else null
	if go != null:
		_tap(go)
	await create_timer(1.4).timeout
	await _frames(8)
	ok("Move: next to Holt, and the Shortsword's Roll is back", mv.reaches(rusk, _tok(mv, "ho"), 1) and _chip_in_row(tu._turn_box, "Shortsword", "Roll") != null, [rusk.c, rusk.r, _labels(_row(tu._turn_box, "Shortsword"))])

	# Next round: the target is kept (Holt), and the count starts again.
	mv.card_state.s1["nobody"] = true  # as if its Nobody face was tapped this turn: gone at its next
	for i in 6:
		net.fight_op({"op": "next"})
		await _frames(6)
		if str(net.fight.get("cur", "")) == "s1":
			break
	ok("its next turn: last turn's Nobody on purpose is gone (a roll with nobody picked reminds again)", not mv.card_state.s1.get("nobody", false), mv.card_state.s1)
	ok("its next turn: still aiming at Holt (kept), Attack 1 of 2 again", str(net.fight.get("cur", "")) == "s1" and str(rusk.get("target", "")) == "ho" and _count(tu) == "Attack 1 of 2", [net.fight.get("cur"), rusk.get("target"), _count(tu)])

	# The bar: no row to open; the card has its attacks again.
	tu.force_mode = "bar"
	tu._dirty = true
	mv.open_card(mv._token_index("s1"))
	await _frames(8)
	ok("the turn order as a bar: the card has its attacks back", _chip_in_row(mv._card_node, "Shortsword", "Roll") != null and not ("Its attacks this turn: in the turn order, under its name." in _labels(mv._card_node)), _labels(mv._card_node))
	var cc = mv._card_node.find_child("AttackCount", true, false)
	ok("…and its count: Attack 1 of 2", cc != null and str(cc.get_meta("said", "")) == "Attack 1 of 2", cc.get_meta("said", "") if cc != null else null)
	# The UI audit #1 + #2: the card is the one panel (a bar, a phone): the same name chips as the list,
	# not "Target: Holt" and its pop-up; its move line; no Attack menu on the bar.
	var cchips = mv._card_node.find_child("TargetChips", true, false)
	ok("UI audit #1: the bar's card: the name chips (Holt picked), its target line, no Target: chip",
		cchips != null and cchips.get_node_or_null("Target_Holt") != null and cchips.get_node("Target_Holt").get_meta("cur", false)
		and mv._card_node.find_child("TargetLine", true, false) != null and not _labels(mv._card_node).any(func(x): return x.begins_with("Target:")), _labels(mv._card_node))
	ok("UI audit #1: no Attack menu on the bar", not _labels(tu._tracker).any(func(x): return x.begins_with("Attack ▾") or x.begins_with("Attack ▴")), _labels(tu._tracker))
	var cml = mv._card_node.find_child("MoveLine", true, false)
	ok("UI audit #2: the bar's card: its move line, Dash and Disengage", cml != null and "Dash" in _labels(cml) and "Disengage" in _labels(cml), _labels(cml) if cml != null else null)
	# Nobody picked, on the card: the reminder names where its tokens are there.
	var keep_aim := str(rusk.get("target", ""))
	rusk["target"] = ""
	mv._show_token_bar()
	await _frames(6)
	var croll0 := _chip_in_row(mv._card_node, "Shortsword", "Roll")
	var had_croll0: bool = croll0 != null
	if had_croll0:
		_tap(croll0)
	await _frames(6)
	ok("the bar's card, nobody picked: Roll says \"choose a target from the tokens under Attacking\", and doesn't roll", had_croll0
		and str(net.alert.get("text", "")) == DmCard.NO_TARGET_CARD and mv._card_node.find_child("RollResult", true, false) == null, [had_croll0, net.alert])
	net.dismiss()
	rusk["target"] = keep_aim
	mv._show_token_bar()
	await _frames(6)
	cchips = mv._card_node.find_child("TargetChips", true, false)  # the card was built again
	var mi_chip = cchips.get_node_or_null("Target_Mira") if cchips != null else null
	if mi_chip != null:
		_tap(mi_chip)
	await _frames(6)
	ok("UI audit #1: a tap on Mira's chip on the card aims at her", str(rusk.get("target", "")) == "mi", rusk.get("target"))
	var ho_chip = mv._card_node.find_child("Target_Holt", true, false)  # the card was built again
	if ho_chip != null:
		_tap(ho_chip)  # back to Holt, beside it since its Move
	await _frames(6)
	var croll := _chip_in_row(mv._card_node, "Shortsword", "Roll")
	if croll != null:
		_tap(croll)
	await _frames(8)
	ok("UI audit #2: after a roll on the card: Drag it (N ft left), no End turn ›", _labels(mv._card_node).any(func(x): return x.begins_with("Drag it (") and x.ends_with(" ft left)"))
		and not ("End turn ›" in _labels(mv._card_node)), _labels(mv._card_node))
	# A phone (the card floats): under the turn bar, not under the map's bar only (seen in the UI
	# audit's renders, 2026-12-20: the card's heading was under the turn bar).
	mv.phone = true
	mv._show_token_bar()
	await _frames(8)
	var tb_rect: Rect2 = tu._tracker.get_global_rect() if is_instance_valid(tu._tracker) else Rect2()
	ok("a phone: the floating card starts under the turn bar", mv._card_float and is_instance_valid(mv._card_node) and tb_rect.size.y > 0
		and mv._card_node.get_global_rect().position.y >= tb_rect.end.y - 1, [mv._card_node.get_global_rect() if is_instance_valid(mv._card_node) else null, tb_rect])
	mv.phone = false
	tu.force_mode = ""

	# End (the UI audit #8, the user's pick B, 2026-12-20): the targets go with the fight, Undo on the
	# banner puts them back; a tick clears the history too (off: kept). The table menu's Clear all
	# targets went.
	_tok(mv, "mi")["target"] = "s1"
	await _frames(2)
	var banner = load("res://ui/table_banner.gd").new()
	root.add_child(banner)
	tu._end_fight()
	await _frames(4)
	var ep: Array = _labels(tu._pop) if is_instance_valid(tu._pop) else []
	ok("UI audit #8: End the fight? says the targets go too, with Clear the history too (off)", ep.has("The targets (arrows) go too.") and ep.has("Clear the history too")
		and tu._pop.find_child("ClearHistoryTick", true, false) != null, ep)
	var log_n: int = net.combat_log.size()
	_tap(_panel_of(tu._pop, "End it"))
	await _frames(8)
	ok("UI audit #8: End it: the fight over, every target gone (Rusk's at Holt, Mira's at Rusk), the history kept",
		not net.in_fight() and mv._tokens().all(func(x): return str(x.get("target", "")) == "") and net.combat_log.size() >= log_n and log_n > 0,
		[net.in_fight(), mv._tokens().map(func(x): return x.get("target", "")), log_n, net.combat_log.size()])
	var undo = banner.find_child("FightEndUndo", true, false)
	ok("UI audit #8: the banner: The fight is over. Targets cleared., with Undo", str(net.alert.get("text", "")) == "The fight is over. Targets cleared." and undo != null, net.alert)
	if undo != null:
		for pressed in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = pressed
			undo.gui_input.emit(ev)
	await _frames(4)
	ok("UI audit #8: Undo: the targets back (Rusk at Holt, Mira at Rusk)", str(rusk.get("target", "")) == "ho" and str(_tok(mv, "mi").get("target", "")) == "s1",
		[rusk.get("target"), _tok(mv, "mi").get("target")])
	# A new fight, ended with the tick: the history goes too.
	mv._start_fight()
	await _frames(4)
	net.fight_op({"op": "init", "id": "s1", "total": 18})
	net.fight_op({"op": "next"})
	await _frames(4)
	# The UI audit's odd controls: the DM's +1 attack for a player is on that player's card on their
	# turn, by In the order; no row of the turn order any more.
	net.fight_op({"op": "init", "id": "ho", "total": 12})
	net.fight_op({"op": "set_turn", "id": "ho"})
	await _frames(4)
	ok("+1 attack: not a row of the turn order", str(net.fight.get("cur", "")) == "ho" and tu.find_child("MoreAttack", true, false) == null, net.fight.get("cur"))
	var holt_card2: Control = tu._tracker.find_child("CardChip_ho", true, false)
	if holt_card2 != null:
		_tap(holt_card2)  # his row's Card chip (the user's test, 2026-12-20)
	await _frames(6)
	var ma = mv._card_node.find_child("MoreAttack", true, false) if is_instance_valid(mv._card_node) else null
	ok("+1 attack on Holt's card on his turn, by In the order", ma != null and ma.get_parent().name == "InTheOrder" and _labels(ma).has("+1 attack"), _labels(mv._card_node) if is_instance_valid(mv._card_node) else null)
	if ma != null:
		_tap(ma)
	await _frames(6)
	var ma2 = mv._card_node.find_child("MoreAttack", true, false) if is_instance_valid(mv._card_node) else null
	ok("…a tap gives one more this turn, and the chip says so", int(Fight.entry(net.fight, "ho").get("more", {}).get("n", 0)) == 1 and ma2 != null and _labels(ma2).has("+1 attack (1 given)"),
		[Fight.entry(net.fight, "ho").get("more"), _labels(ma2) if ma2 != null else null])
	var rusk_card2: Control = tu._tracker.find_child("CardChip_s1", true, false)
	if rusk_card2 != null:
		_tap(rusk_card2)
	await _frames(6)
	ok("…not on a monster's card", mv.card_shown() and mv._card_node.find_child("MoreAttack", true, false) == null)
	tu._end_fight()
	await _frames(4)
	_tap(tu._pop.find_child("ClearHistoryTick", true, false))
	await _frames(2)
	_tap(_panel_of(tu._pop, "End it"))
	await _frames(8)
	ok("UI audit #8: ticked: the history cleared too, and said so", not net.in_fight() and net.combat_log.is_empty() and str(net.alert.get("text", "")) == "The fight is over. Targets and history cleared.",
		[net.in_fight(), net.combat_log.size(), net.alert.get("text")])
	# The table menu: no Clear all targets (End does it).
	mv._table_menu()
	await _frames(4)
	var tm: Array = _labels(root)
	ok("UI audit #8: the table menu has no Clear all targets", tm.has("Stop hosting") and not tm.any(func(x): return x.begins_with("Clear all targets")), tm.filter(func(x): return x.length() < 40))
	mv._close_pop()
	banner.queue_free()

	if net.in_fight():
		net.fight_op({"op": "end"})
	await _frames(4)
	net.peers.clear()  # the made-up phones have no connection to close
	net.stop()
	print("tracker b: %d failed" % fails)
	quit(1 if fails else 0)
