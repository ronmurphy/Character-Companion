# The player sheet's part of the UI audit (2026-12-19; the owner's picks, 2026-12-20: mockups/shots/
# app/ui-audit-*.jpg). #22, pick B: one shape per kind, everywhere: diamonds for spells (slots, a
# spell's own uses), circles for a feature's uses (the Sheet tab drew slots as circles, the Features
# tab drew a feature's uses as diamonds).
#   godot --headless --path . -s res://tests/sheet_audit_check.gd -- <D&D Beyond JSON>
extends SceneTree

const Play := preload("res://core/play.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))
	if not cond:
		fails += 1

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _label(n: Node, text: String) -> Label:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text) == text and l.is_visible_in_tree():
			return l
	return null

# The shape of the pips under `n` (K.pips' "pips" meta), or "none".
func _shape(n: Node) -> String:
	if n == null:
		return "none"
	for c in n.find_children("*", "Control", true, false):
		if c.has_meta("pips"):
			return str(c.get_meta("pips"))
	return "none"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var ch: Dictionary = load("res://tests/test_char.gd").read(OS.get_cmdline_user_args()[0])
	# One of each kind: a level 1 slot, a feature's uses (Channel Divinity) and a spell's own uses.
	ch["spellSlots"] = {"standard": [{"level": 1, "max": 4, "used": 1}]}
	ch["resources"] = [{"name": "Channel Divinity", "max": 2, "used": 1, "reset": "short"}]
	ch["features"] = U_features(ch) + [{"name": "Channel Divinity", "source": "Cleric 2", "kind": "class", "description": "Two uses."}]
	if ch.get("spells") is Array and not ch.spells.is_empty():
		ch.spells[0]["uses"] = {"max": 1, "used": 0, "reset": "long"}
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	sh.size = Vector2(412, 915)
	root.add_child(sh)
	await _frames()

	# ---- #22: the Sheet tab ----
	var slot := _label(sh, "LEVEL 1 SLOTS")
	ok("#22 Sheet tab: the slots are diamonds", _shape(slot.get_parent() if slot else null) == "diamond", _shape(slot.get_parent() if slot else null))
	var cd := _label(sh, "CHANNEL DIVINITY")
	ok("#22 Sheet tab: a feature's uses are circles", _shape(cd.get_parent() if cd else null) == "circle", _shape(cd.get_parent() if cd else null))
	if ch.spells.size():
		var su := _label(sh, str(ch.spells[0].name).to_upper())
		ok("#22 Sheet tab: a spell's own uses are diamonds", _shape(su.get_parent() if su else null) == "diamond", _shape(su.get_parent() if su else null))

	# ---- #22: the Features tab ----
	sh.tab = "Features"
	sh.rebuild()
	await _frames()
	var fl := _label(sh, "Channel Divinity")
	var row: Node = fl.get_parent().get_parent() if fl else null
	ok("#22 Features tab: a feature's uses are circles, as on the Sheet tab", _shape(row) == "circle", _shape(row))

	sh.queue_free()
	await _frames(2)
	print("sheet_audit: %d failed" % fails)
	quit(1 if fails else 0)

func U_features(ch: Dictionary) -> Array:
	return (ch.get("features", []) as Array).filter(func(f): return str(f.get("name", "")) != "Channel Divinity")
