extends SceneTree
# Who rolls, the app or the player's own dice, in the character's pencil menu (the user, 2027-01-01: "the dice > app
# rolls / i roll button, let's copy that over to the player's token's pencil / customize menu"): the gear's own
# setting, so one place changes the other, and the menu stays open.
#   godot --headless --path . -s res://tests/own_dice_check.gd

const K := preload("res://ui/kit.gd")
const Sheet := preload("res://ui/sheet.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const Check := preload("res://tests/turn_start_check.gd")

var fails := 0
var dirty := 0

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func _initialize() -> void:
	_run.call_deferred()

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

# The menu's switch as it is now (the one closing is still in the tree for a frame).
func _row(sh: Node) -> Control:
	var all := sh.find_children("OwnDiceRow", "", true, false).filter(func(n): return not n.is_queued_for_deletion())
	return all[-1] if all.size() else null

class Turn extends "res://ui/turn_ui.gd":  # the real one, counting
	var n := 0
	func mark_dirty() -> void:
		n += 1
		super()

func _run() -> void:
	K.S = 1.0
	root.size = Vector2i(412, 915)
	RollPad.set_real_dice(false)
	var me: Dictionary = Check.hero("Fighter", 5, [], "2024", {"display": {"theme": "obsidian"}, "speeds": {"walk": 30}, "identity": {"name": "Holt", "species": "Human"}})
	var sh: Control = Sheet.new().setup(me)
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	var turn := Turn.new()
	root.add_child(turn)
	for i in 4:
		await process_frame
	sh._menu()
	for i in 4:
		await process_frame
	var row := _row(sh)
	eq("the pencil's menu has who rolls the dice", row != null, true)
	if row == null:
		quit(1)
		return
	var near: Control = sh.find_child("PortraitRow", true, false)
	eq("just under Portrait, near the top", row.get_index() - near.get_index(), 1)
	eq("both words fit an upright phone", row.size.x <= 412 and row.get_combined_minimum_size().x <= 340, true)
	_tap(row.find_child("DiceApp", true, false))
	eq("a tap on the one that's on changes nothing", RollPad.real_dice(), false)
	turn.n = 0
	_tap(row.find_child("DiceOwn", true, false))
	eq("I roll my own: the same setting as the gear's", [RollPad.real_dice(), RollPad.chosen()], [true, true])
	eq("the turn bar is told (its buttons say who rolls)", turn.n > 0, true)
	for i in 6:
		await process_frame
	row = _row(sh)
	eq("the menu is still open", row != null, true)
	if row != null:
		eq("and says what happens now", row.find_child("OwnDiceWords", true, false).get_child(1).text, "A number pad asks what your dice showed, for every roll.")
		_tap(row.find_child("DiceApp", true, false))
	eq("and back", RollPad.real_dice(), false)
	sh.queue_free()
	turn.queue_free()
	for i in 4:
		await process_frame
	print("own_dice: %d failed" % fails)
	quit(1 if fails else 0)
