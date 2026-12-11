# The rules edition per character (core/edition.gd; the user's pick A, 2026-12-11, in
# mockups/shots/app/edition-options.jpg): the name menu's Rules row switches it, everything that
# differs follows, a Refresh from D&D Beyond keeps the player's pick, and not while in Wild Shape;
# the DM's table edition: the note once (not again after a Wi-Fi drop), a shape keeps its own rules.
#   godot --headless --path app -s res://tests/edition_check.gd -- ../samples/ddb-100000001.json
extends SceneTree

const Edition := preload("res://core/edition.gd")
const Bonus := preload("res://core/bonus.gd")
const Play := preload("res://core/play.gd")
const Refresh := preload("res://core/refresh.gd")
const ImportDDB := preload("res://core/import_ddb.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func find(n: Node, nm: String) -> Node:
	if n.name == nm:
		return n
	for k in n.get_children():
		var r := find(k, nm)
		if r != null:
			return r
	return null

func has_text(n: Node, part: String) -> bool:
	if n is Label and part in (n as Label).text:
		return true
	for k in n.get_children():
		if has_text(k, part):
			return true
	return false

func tap(c: Control) -> void:
	var d := InputEventMouseButton.new()
	d.button_index = MOUSE_BUTTON_LEFT
	d.pressed = true
	c.gui_input.emit(d)
	var u: InputEventMouseButton = d.duplicate()
	u.pressed = false
	c.gui_input.emit(u)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "../samples/ddb-100000001.json"
	var raw = JSON.parse_string(FileAccess.get_file_as_string(path))
	var ch: Dictionary = ImportDDB.convert(raw)
	eq("the import's guess: 2014", Edition.of(ch), "2014")
	eq("not chosen yet", U_has(ch, "rulesSet"), false)
	# A spell as a PDF gives it (no text): the sheet fills it from the free rules.
	ch.spells.append({"name": "Cure Wounds", "level": 1, "description": ""})

	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	await process_frame
	eq("the header says 2014", has_text(sh, "2014 · "), true)
	eq("a PDF's spell: the 2014 text", ch.spells.back().get("srd"), "5.1")
	sh._menu()
	await process_frame
	var on14 = find(sh, "Rules2014")
	var to24 = find(sh, "Rules2024")
	eq("the name menu has the Rules row", on14 != null and to24 != null, true)
	eq("2014 is the one on", on14 != null and on14.mouse_default_cursor_shape != Control.CURSOR_POINTING_HAND, true)
	tap(to24)
	await process_frame
	await process_frame
	eq("tapped 2024: the sheet's rules", str(ch.meta.get("rules")), "2024")
	eq("marked as the player's pick", ch.meta.get("rulesSet", false), true)
	eq("Bonus actions follow", Bonus.rules(ch), "2024")
	eq("Play follows", Play._rules(ch), "2024")
	eq("the header says 2024", has_text(sh, "2024 · "), true)
	eq("the menu closed", find(sh, "Rules2024") == null, true)
	var cw: Dictionary = ch.spells.back()
	eq("a PDF's spell: the 2024 text now", cw.get("srd"), "5.2")
	eq("with its text", str(cw.get("description", "")).length() > 50, true)
	eq("and its dice: 2d8 (1d8 in 2014)", str(cw.get("healing")), "2d8")

	# A Refresh from D&D Beyond keeps the pick; without one, the new download's guess.
	var fresh: Dictionary = ImportDDB.convert(raw)
	eq("refresh keeps the player's 2024", Edition.of(Refresh.merge(ch, fresh)), "2024")
	var unpicked: Dictionary = ImportDDB.convert(raw)
	unpicked.meta["rules"] = "2024"  # an old guess, never picked
	eq("refresh without a pick: the new guess", Edition.of(Refresh.merge(unpicked, ImportDDB.convert(raw))), "2014")

	# Not while in Wild Shape: the shape's hit points work differently in each edition.
	ch.state["shape"] = {"key": "x", "name": "Wolf", "temp": 11}
	if Play.shape(ch).is_empty():
		eq("(test) in a shape", "no shape", "shape")
	var holder := Control.new()
	sh._set_rules("2014", holder)
	holder.free()
	eq("in Wild Shape: no switch", Edition.of(ch), "2024")
	ch.state.erase("shape")

	# The DM's table plays 2014 for everyone (core/table_net.gd _sync_edition): every sheet here
	# follows it while at the table, the player is told once, and their own comes back after.
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.ch = ch
	net.role = "host"
	net.house = {"potion": "action", "rules": "2014"}
	net._sync_edition()
	eq("at a 2014 table: 2014", Edition.of(ch), "2014")
	eq("its own is still 2024", Edition.own(ch), "2024")
	eq("the player is told", str(net.alert.get("text", "")).begins_with("This table plays 2014 rules"), true)
	await process_frame
	eq("the header follows", has_text(sh, "2014 · "), true)
	eq("a PDF's spell follows the table: 5.1, 1d8", [cw.get("srd"), str(cw.get("healing"))], ["5.1", "1d8"])
	sh._menu()
	await process_frame
	var to24b = find(sh, "Rules2024")
	eq("the Rules row can't switch at the table", to24b != null and to24b.mouse_default_cursor_shape != Control.CURSOR_POINTING_HAND, true)
	eq("and says why", has_text(find(sh, "RulesWords"), "The table plays 2014 rules"), true)
	net.house["rules"] = "own"
	net._sync_edition()
	eq("each sheet's own again: 2024", Edition.of(ch), "2024")
	eq("and the spell its own again: 2d8", str(cw.get("healing")), "2d8")
	eq("said so", str(net.alert.get("text", "")).begins_with("Each sheet plays its own rules again"), true)
	net.house["rules"] = "2024"
	net._sync_edition()
	eq("a 2024 sheet at a 2024 table: nothing to say", str(net.alert.get("text", "")).begins_with("Each sheet plays its own"), true)
	net.house["rules"] = "2014"
	net._sync_edition()
	# The Wi-Fi drops and comes back (TableNet._lost keeps the seat, then "players" again with the
	# same rules): no second note.
	net.role = "guest"
	net._lost()
	net._sync_edition()
	eq("back after a drop: no second note", str(net.alert.get("kind", "")) != "rules", true)
	eq("and still the table's rules", Edition.of(ch), "2014")
	# A shape taken under the table's 2014 keeps its rules when the DM changes it mid-shape: the
	# beast's hit points left go with it on leaving (2024 would keep them).
	Play._state(ch)["tempHp"] = 0
	Play.take_shape(ch, "wolf", "Wolf", 11)
	net.house["rules"] = "2024"
	net._sync_edition()
	eq("still a 2014 beast: a heal goes to its hit points", Play.in_beast(ch), true)
	eq("and its skills by the 2014 rules: the wolf's Perception or Stealth shows", load("res://core/engine.gd").compute(ch).skills.filter(func(x): return x.id in ["perception", "stealth"]).any(func(sk): return sk.parts.any(func(p): return "Wolf" in str(p.get("label", "")))), true)
	eq("the shape's HP go by the rules it was taken under", Play.leave_shape(ch), 11)
	eq("none left over", int(Play._state(ch).get("tempHp", 0)), 0)
	net.stop()
	eq("leaving the table: its own again", Edition.of(ch), "2024")
	Edition.lock = ""

	print("edition_check: %d failed" % fails)
	quit(1 if fails else 0)

func U_has(ch: Dictionary, k: String) -> bool:
	return ch.get("meta") is Dictionary and ch.meta.has(k)
