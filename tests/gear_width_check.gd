# Gear → List with a long tag ("Bonus action: Bring out the blade"), the sheet made narrower (the
# table's panel dragged smaller; Antigravity's review, 2026-12-13): every row shrinks with it, its
# equip box still on the sheet, not off its right edge.
# Run: godot --headless -s res://tests/gear_width_check.gd -- <D&D Beyond JSON>
extends SceneTree

const Play := preload("res://core/play.gd")
const SRD := preload("res://core/srd_items.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))
	if not cond:
		fails += 1

func _srd(name: String) -> Dictionary:
	for e in SRD.all():
		if e.name == name:
			return e.duplicate(true)
	return {"name": name}

# How far the furthest equip box reaches past the sheet's right edge (0: none does).
func _over(sh: Control) -> float:
	var most := 0.0
	for b in sh.find_children("EquipBox", "", true, false):
		if b.is_visible_in_tree():
			most = maxf(most, b.get_global_rect().end.x - sh.get_global_rect().end.x)
	return most

func _init() -> void:
	var ch: Dictionary = load("res://tests/test_char.gd").read(OS.get_cmdline_user_args()[0])
	ch.items = []
	for n in ["Sun Blade", "Boots of Speed", "Flame Tongue"]:
		var it := _srd(n)
		it["equipped"] = true
		Play.add_item(ch, it)
	if not (ch.get("display") is Dictionary):
		ch["display"] = {}
	ch.display["gearView"] = "list"
	var sh = load("res://ui/sheet.gd").new()
	sh.tab = "Gear"
	sh.setup(ch)
	root.add_child(sh)
	sh.size = Vector2(620, 900)
	for i in 6:
		await process_frame
	var boxes: Array = sh.find_children("EquipBox", "", true, false).filter(func(b): return b.is_visible_in_tree())
	ok("wide: the three rows, each with its equip box on the sheet", boxes.size() == 3 and _over(sh) <= 1.0, [boxes.size(), _over(sh)])
	var tag_w := func() -> Array:
		return sh.find_children("", "Label", true, false).filter(func(l): return str(l.text).begins_with("Bonus action") and l.is_visible_in_tree()).map(func(l): return roundi(l.size.x))
	var wide: Array = tag_w.call()
	sh.size = Vector2(360, 900)
	for i in 6:
		await process_frame
	ok("made narrower: every equip box still on the sheet", _over(sh) <= 1.0, _over(sh))
	ok("and its long tags narrower, cut short", tag_w.call().size() == wide.size() and tag_w.call().max() < wide.max(), [wide, tag_w.call()])
	sh.size = Vector2(620, 900)
	for i in 6:
		await process_frame
	ok("wide again: the long tags as wide as before", wide.size() > 0 and tag_w.call() == wide, [wide, tag_w.call()])
	sh.free()
	quit(1 if fails else 0)
