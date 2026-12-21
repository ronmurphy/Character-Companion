# The door card for a player outside the fight (ui/door_card.gd why_not; the user's test, 2026-12-21:
# Boston, outside Bee's fight, had his move between its rounds, and the door card said "On your turn."
# with Open it greyed). Outside the fight a door goes by the walking rule (act_block "move"): free with
# no Turns, on your move with Turns, not while the fight's round runs, not while the DM has paused. In
# the fight, on your turn as before. And the card on the upright phone (ui/door_host.gd _pop) is no
# taller than what's in it (it reached the bottom of the phone, the same test).
# godot --headless --path . -s res://tests/door_turn_check.gd -- OUT_DIR
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const DoorCard := preload("res://ui/door_card.gd")
const DoorHost := preload("res://ui/door_host.gd")
const Themes := preload("res://ui/themes.gd")
const K := preload("res://ui/kit.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

# What door_card asks of its map, for why_not.
class Mv extends RefCounted:
	var ch := {"name": "Boston"}
	var toks := []
	var tree: SceneTree
	func _my_token() -> int:
		return 0
	func _tokens() -> Array:
		return toks
	func _span(_tk) -> int:
		return 1
	func is_inside_tree() -> bool:
		return true
	func get_tree() -> SceneTree:
		return tree

# The card's "is this player in the fight on now" (before: any fight on counted).
func _fighting(net) -> bool:
	var dc: Script = load("res://ui/door_card.gd")
	if not dc.get_script_method_list().any(func(m): return m.name == "_fighting"):
		return net.in_fight()
	return dc.call("_fighting", net)

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _initialize() -> void:
	await process_frame
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = {"name": "Boston"}
	net.role = "host"
	var me: String = net.device_id()
	net.dm = "devD"  # the DM's on another device; this one is Boston's
	net.peers = {1: _peer("devD", "Beastly"), 2: _peer("devB", "Bee")}
	var mv := Mv.new()
	mv.tree = self
	mv.toks = [{"id": "t1", "name": "Boston", "owner": me, "c": 2, "r": 2}]
	var w := {"k": "door", "a": [3, 2], "b": [3, 3]}  # on Boston's right
	ok("no fight: he may open it", DoorCard.why_not(mv, w, {}) == "", DoorCard.why_not(mv, w, {}))

	# Bee's fight, round 7, the Goblin's turn; Boston isn't in it.
	net.fight = {"on": true, "id": "f1", "round": 7, "cur": "g1", "list": [
		{"id": "g1", "name": "Goblin", "dev": "", "init": 14, "d": 12, "tie": 14, "conds": []},
		{"id": "b1", "name": "Bee", "dev": "devB", "init": 9, "d": 7, "tie": 12, "conds": []}]}
	ok("a fight he isn't in, no Turns: he may open it (it said \"On your turn.\")", DoorCard.why_not(mv, w, {}) == "", DoorCard.why_not(mv, w, {}))
	ok("…and no turn's cost on its rows (bonus action): he isn't fighting", not _fighting(net))

	# Turns on: he waits for the fight's round, then it's his move between the rounds.
	net.walk = {"on": true, "cur": me, "n": 1}
	var why: String = DoorCard.why_not(mv, w, {})
	ok("Turns on, the fight's round running: wait for it", why.begins_with("Waiting: round 7"), why)
	net.walk["btw"] = {"f": "f1", "cur": "g1", "r": 8, "ask": false, "left": [me]}
	ok("round 7 over, his move: he may open it", DoorCard.why_not(mv, w, {}) == "", DoorCard.why_not(mv, w, {}))
	net.frozen = true
	ok("the DM's Pause: not now", DoorCard.why_not(mv, w, {}) == "Paused by the DM.", DoorCard.why_not(mv, w, {}))
	net.frozen = false
	net.walk = {}

	# In the fight: on his turn only, as before.
	net.fight.list.append({"id": "t1", "name": "Boston", "dev": me, "init": 5, "d": 2, "tie": 10, "conds": []})
	ok("in the fight, the Goblin's turn: on your turn", DoorCard.why_not(mv, w, {}) == "On your turn." and _fighting(net), DoorCard.why_not(mv, w, {}))
	net.fight.cur = "t1"
	ok("…his turn: he may", DoorCard.why_not(mv, w, {}) == "", DoorCard.why_not(mv, w, {}))
	net.fight = {}

	# ---- the card on the upright phone: as tall as what's in it ----
	var t: Dictionary = Themes.get_theme("obsidian")
	var s := GDScript.new()
	s.source_code = "extends Control\nfunc pops() -> Control:\n\treturn self\n"
	s.reload()
	var screen := Control.new()
	screen.set_script(s)
	root.add_child(screen)
	K.full(screen)
	var pic := Control.new()
	screen.add_child(pic)
	var host = DoorHost.new()
	host.screen = screen
	host.pic = pic
	host.t = t
	var v := K.VB(4)
	v.add_child(K.L("Door", t.fh, 17, t.text))
	v.add_child(K.L("Waiting: round 7 of the fight (Goblin's turn). Your move comes after the round.", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("Open it", t.fb, 15, t.text))
	host._pop(v, Vector2(20, 40))
	for i in 4:
		await process_frame
	var card: Control = host._pop_node.get_child(0) if is_instance_valid(host._pop_node) else null
	var need: float = v.get_combined_minimum_size().y + 20 * K.S + 2
	ok("the card is no taller than what's in it", card != null and card.size.y <= need, [card.size.y if card != null else -1.0, need])
	ok("…and on the screen", card != null and card.position.y + card.size.y <= screen.size.y, [card.position.y + card.size.y if card != null else -1.0, screen.size.y])
	host._close_pop()
	screen.queue_free()
	net.role = ""
	net.free()
	await process_frame
	print("door_turn_check: %d failed" % failed)
	quit(1 if failed else 0)
