# What the player walkthrough found (2027-01-02: a player who had never seen the app, on an upright phone), the cards that
# come up by themselves: a save the DM asks for lands under a finger, a roll box left open behind it, and a line about being
# charmed on the card of a fright.
#   godot --headless --path . -s res://tests/walk_check.gd
extends SceneTree

const SaveAsk := preload("res://ui/save_ask.gd")
const RollBox := preload("res://ui/roll_box.gd")

var fails := 0

func ok(what: String, good: bool, got = null) -> void:
	if not good:
		fails += 1
	print(("PASS " if good else "FAIL ") + what + ("" if good or got == null else "  got: " + str(got)))

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _boxes() -> Array:
	return root.get_children().filter(func(c): return c.get_script() == RollBox and not c.is_queued_for_deletion())

# A finger on the screen at p, whatever is there.
func _touch(p: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		root.push_input(ev, true)
	await _frames(1)

func _run() -> void:
	root.size = Vector2i(720, 1560)
	# ---- whose advantage it is ----
	var charmed := "advantage on saving throws against being charmed"
	var fright := {"rider": {"conds": ["Frightened"]}}
	ok("a fright: the line about being charmed stays off", not SaveAsk._fits(charmed, fright) and not SaveAsk._fits(charmed, {"cond_fail": "Frightened"}))
	ok("a charm: it's there, also when it's one of two", SaveAsk._fits(charmed, {"cond_fail": "Charmed"}) and SaveAsk._fits(charmed, {"cond_fail": "Charmed, Incapacitated"}) and SaveAsk._fits(charmed, {"rider": {"conds": ["Charmed"]}}))
	ok("the same when it only comes later (a second fail)", SaveAsk._fits("advantage on saving throws against being petrified", {"rider": {"conds": ["Restrained"], "then": {"conds": ["Petrified"]}}}))
	ok("a save the card knows nothing of: every line stays", SaveAsk._fits(charmed, {}) and SaveAsk._fits(charmed, {"dc": 13}))
	ok("a line about no condition: always there", SaveAsk._fits("advantage on saving throws against spells", fright))

	# ---- the player's own box, and the DM's ask ----
	var out := []
	var go := func(): out.append(await RollBox.ask(self, {}, {"title": "Wisdom saving throw", "save": "wis", "cancel": true}))
	go.call()
	await _frames()
	RollBox.drop_save(self, "dex")
	await _frames()
	ok("the DM asks for a DEX save: a box for a WIS save stays", _boxes().size() == 1 and out.is_empty(), [_boxes().size(), out])
	RollBox.drop_save(self, "wis")
	await _frames()
	ok("...for the WIS save: the box goes, and nothing was rolled", _boxes().is_empty() and out == [false], [_boxes().size(), out])
	var out2 := []
	var go2 := func(): out2.append(await RollBox.ask(self, {}, {"title": "Longsword, to hit"}))
	go2.call()
	await _frames()
	RollBox.drop_save(self, "wis")
	await _frames()
	ok("an attack's box isn't touched", _boxes().size() == 1 and out2.is_empty())
	for b in _boxes():
		b._answer(false)
	await _frames()

	# ---- a tap meant for what was there before ----
	var ask = SaveAsk.new().setup({}, {}, {"dc": 13, "attack": "Horrific Visage"}, "wis", 3)
	root.add_child(ask)
	await _frames()
	var roll: Control = null
	for l in ask.find_children("*", "Label", true, false):
		if l.text == "Roll":
			roll = l
	ok("the save card is up, with Roll", roll != null)
	if roll != null:
		await _touch(roll.get_global_rect().get_center())
		ok("a tap as it comes up does nothing", is_instance_valid(ask) and not ask._sent and not ask._rolling)
		await create_timer(SaveAsk.SETTLE + 0.1).timeout
		if is_instance_valid(ask):
			await _touch(roll.get_global_rect().get_center())
		# Rolled, the card may be gone already.
		ok("...a moment later Roll rolls", not is_instance_valid(ask) or ask._sent or ask._rolling)
	if is_instance_valid(ask):
		ask.queue_free()
	await _frames()
	print("walk: %d failed" % fails)
	quit(1 if fails else 0)
