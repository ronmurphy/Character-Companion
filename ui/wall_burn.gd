# Somebody went into a wall that hurts (core/spell_walls.gd): its damage, there and then, for whoever moved them (the user,
# 2026-12-30: "the button to either roll the dice if the app doing the rolling is enabled, or the dice pad button if player
# rolling is enabled"). In a fight it's the turn order's own line (core/turn_due.gd), so it's done once, whichever is tapped.
#   WallBurn.go(tree, theme, net, the wall's line id, the token's id)
extends Control

const K := preload("res://ui/kit.gd")
const Fight := preload("res://core/fight.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
const TurnDue := preload("res://core/turn_due.gd")
const TurnDueUi := preload("res://ui/turn_due.gd")

var net
var t: Dictionary
var ch: Dictionary
var r := {}  # the line
var _due_ticks := {}

func mark_dirty() -> void:
	if is_instance_valid(net):
		net.turn_changed.emit()

# The line there is to do, {} for none.
static func row(n, wall: String, id: String) -> Dictionary:
	var zs: Array = SpellWalls.zones(n, n.host_rec()).filter(func(z): return z.id == wall)
	var tk: Dictionary = n.table_token(id)
	if zs.is_empty() or tk.is_empty():
		return {}
	var z: Dictionary = zs[0]
	var me: bool = tk.get("me", false) == true or (id != "" and id == str(n.my_entry().get("id", "")))
	if n.in_fight() and int(n.fight.get("round", 0)) > 0 and Fight.entry(n.fight, id).size():
		TurnDue.came_in(n, id, z)
		var due: Array = TurnDue.rows(n).filter(func(x): return str(x.k) == TurnDue.zone_key(n._turn_key(), id, z) and not x.has("did"))
		return due[0] if due.size() else {}
	var h := {"name": z.n, "desc": "", "dice": z.h.dice, "type": z.h.type, "plus": [], "whose": "wall", "tie": "", "from": z.who, "from_id": "" if str(z.by).begins_with("wall:") else z.by, "ab": z.h.ab, "dc": z.h.dc, "half": z.h.half, "ed": z.h.y, "magic": true, "rec": {},
		"hide_dc": z.get("hide_dc", false)}
	var out := {"k": "bare", "bare": true, "zone": true, "at": "start", "id": str(z.by), "h": h, "burns": false, "lead": z.n, "by_name": z.who, "text": "%s: %s." % [str(tk.get("name", "It")), TurnDue.wall_said(z.h, h.hide_dc and not n.is_dm())]}
	if me and not n.is_dm():
		return out.merged({"kind": "harm", "me": true, "dev": n.my_id()})
	if not n.is_dm() or (tk.has("hp") and int(tk.hp) <= 0):
		return {}
	var dev := str(tk.get("owner", ""))
	return out.merged({"kind": "ask" if h.ab != "" else "area", "list": [{"id": id, "dev": dev, "name": str(tk.get("name", "It")), "far": 0, "on": true}]})

static func go(tree: SceneTree, theme: Dictionary, n, wall: String, id: String) -> void:
	for c in tree.get_nodes_in_group("cc_wall_burn"):
		c.queue_free()
	var x := row(n, wall, id) if n != null and n.role != "" else {}
	if x.is_empty():
		return
	var p = load("res://ui/wall_burn.gd").new()
	p.net = n
	p.t = theme
	p.ch = n.ch
	p.r = x
	tree.root.add_child(p)

func _ready() -> void:
	name = "WallBurn"
	add_to_group("cc_wall_burn")
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 60
	var mid := CenterContainer.new()
	K.full_room(mid)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mid)
	var fl := K.flow(8, 8)
	fl.add_child(_btn("Roll %s" % str(r.h.dice), true, func(): _do(false), "BurnRoll"))
	fl.add_child(_btn("I rolled", false, func(): _do(true), "BurnTyped"))
	fl.add_child(_btn("Not this time", false, func():
		if r.get("bare", false) != true:
			TurnDueUi.skip(self, r)
		queue_free(), "BurnSkip"))
	var v := K.VB(10, [K.HB(8, [K.center_v(K.glyph("rage" if str(r.h.type) == "fire" else "effect", load("res://ui/turn_ui.gd").tone_col(t, "warn"), 20, 0.85)), K.expand(K.L(str(r.lead), t.fh, 18, t.text))]),
		K.L(str(r.text).left(1).to_upper() + str(r.text).substr(1), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), fl])
	v.custom_minimum_size.x = minf(340 * K.S, get_viewport_rect().size.x - 60 * K.S)
	var box := K.P({"fill": t.bg.fill2 if t.bg.get("fill2") is Color else Color(0.1, 0.1, 0.12), "radius": 14, "border": t.accent, "bw": 1.5}, v, [16, 14, 16, 14])
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	mid.add_child(box)

func _do(typed: bool) -> void:
	hide()
	var x := r
	if x.kind == "harm":
		if not await TurnDueUi.mine(self, x, typed):
			show()  # the pad was tapped away
			return
	elif x.kind == "area":
		await TurnDueUi.area(self, x, typed)
	else:
		await TurnDueUi.burst(self, x, typed)
	queue_free()

func _btn(text: String, main: bool, fn: Callable, nm: String) -> Control:
	var b := K.P({"fill": t.accent if main else Color(0, 0, 0, 0), "radius": 10, "border": t.accent if main else t.text2, "bw": 1.5},
		K.L(text, t.fb, 15, t.bg.fill2 if main else t.text, HORIZONTAL_ALIGNMENT_CENTER), [14, 8, 14, 8])
	b.name = nm
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b
