# The loot claim's strip (the user's pick, 2026-12-12: D of mockups/shots/app/loot-claim-D.png):
# while others choose and the Spoils card is closed, a strip above the sheet's tabs (or along the
# bottom of the map) says whose turn it is and what's left; a tap opens the card. On your turn the
# card comes up by itself (core/table_net.gd _claim_here). It goes when the claim is over.
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Themes := preload("res://ui/themes.gd")
const Loot := preload("res://core/loot.gd")
const Card := preload("res://ui/reward_card.gd")

var net
var t: Dictionary
var _box: Control
var _sig := ""

# Make sure it's there while this device is in a claim that's on.
static func follow(tree: SceneTree, table) -> void:
	var cl: CanvasLayer = tree.root.get_node_or_null("LootStrip")
	if cl == null:
		cl = CanvasLayer.new()
		cl.name = "LootStrip"
		cl.layer = 71  # under the cards (72), over the sheet and the map
		tree.root.add_child(cl)
	if cl.get_node_or_null("Strip") == null:
		var s = load("res://ui/loot_strip.gd").new()
		s.net = table
		s.name = "Strip"
		cl.add_child(s)

static func showing(tree: SceneTree) -> Control:
	var cl: Node = tree.root.get_node_or_null("LootStrip")
	var s = cl.get_node_or_null("Strip") if cl != null else null
	return s if s != null and s.visible and s._box != null and is_instance_valid(s._box) else null

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _mine() -> bool:
	return net != null and is_instance_valid(net) and net.claim is Dictionary and net.claim.get("on", false) and net.device_id() in net.claim.get("order", [])

func _process(_d: float) -> void:
	if not _mine():
		queue_free()
		return
	var want := Card.showing(get_tree()) == null
	visible = want
	if not want:
		return
	var c: Dictionary = net.claim
	var sig := "%s/%d/%d/%d" % [str(c.get("cid", "")), int(c.get("round", 0)), int(c.get("at", 0)), Loot.left_count(c)]
	if sig != _sig or _box == null or not is_instance_valid(_box):
		_sig = sig
		_build()
	_place()

func _build() -> void:
	if _box != null and is_instance_valid(_box):
		_box.queue_free()
	var ch: Dictionary = net.ch if net.ch is Dictionary else {}
	t = Themes.get_theme(str(U.dg(ch, "display").get("theme", "obsidian")))
	var c: Dictionary = net.claim
	var me: String = net.device_id()
	var mine := Loot.cur(c) == me
	var chest := TextureRect.new()
	chest.texture = load("res://art/items/treasure-chest.png")
	chest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chest.custom_minimum_size = Vector2(44, 44) * K.S
	chest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := Loot.left_count(c)
	var top := ("Loot claim · your turn again" if Loot.again(c) else "Loot claim · your turn") if mine else "Loot claim · %s's turn" % str(c.names.get(Loot.cur(c), "?"))
	var sub := "Tap to choose 1 item, or pass" if mine else ("You're next · " if Loot.next_up(c) == me else "") + "%d left · tap to look" % n
	var words := K.VB(1, [K.L(top, t.fb, 15, t.accent if mine else t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}), K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	var kids: Array = [K.center_v(chest), K.expand(K.center_v(words))]
	for x in Loot.left(c).slice(0, 3):
		var p := Loot.pic(str(x.get("art", "")))
		if p == null:
			continue
		var tr := TextureRect.new()
		tr.texture = p
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(30, 30) * K.S
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		kids.append(K.center_v(tr))
	_box = K.P({"fill": t.bg.fill2, "radius": 16, "border": t.accent, "bw": 2.0 if mine else 1.4, "shadow": true, "shadow_a": 0.5}, K.HB(10, kids), [10, 8, 12, 8])
	_box.name = "LootStripBox"
	_box.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(_box, func():
		if Card.showing(get_tree()) == null and _mine():
			Card.came(get_tree(), {"claim_only": true, "rid": str(net.claim.get("rid", "")), "at": Time.get_unix_time_from_system()}, net))
	add_child(_box)

# Above the sheet's tabs, or along the bottom of the map in view (where the turn strip goes).
func _place() -> void:
	if _box == null or not is_instance_valid(_box):
		return
	var area := Rect2(Vector2.ZERO, Vector2(get_viewport_rect().size.x, get_viewport_rect().size.y - 50 * K.S))
	for m in get_tree().get_nodes_in_group("cc_maps"):
		if m.is_visible_in_tree() and m.size.x > 0 and m.has_method("turn_area"):
			area = m.turn_area()
			break
	var w := minf(area.size.x - 16 * K.S, 440 * K.S)
	_box.size = Vector2(w, 0)
	var h := _box.get_combined_minimum_size().y
	_box.position = Vector2(area.position.x + (area.size.x - w) / 2.0, area.end.y - h - 8 * K.S)
