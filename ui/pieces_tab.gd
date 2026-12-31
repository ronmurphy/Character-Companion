# The + Token window's Pieces tab: every piece of furniture (core/things.gd) by its group, with a search. The user's pick,
# 2026-12-31 (C of mockups/shots/app/put-piece-options.jpg): "why don't we just add a new tab to the token / encounter,
# 3d token, and then list there? we can make in the right click "insert here token" and it opens up that window, then it's
# all in 1 place". One tapped goes on the square held (Insert here: ui/map_menu.gd), else in the middle of the view, with its
# card. A wood or a hall in one go is still Tools › Furniture (ui/map_many.gd). The DM's alone.
extends VBoxContainer

const K := preload("res://ui/kit.gd")
const Things := preload("res://core/things.gd")
const Furnish := preload("res://ui/map_furnish.gd")

var mv
var group := ""  # "" all of them
var _find: LineEdit
var _chips: HFlowContainer
var _list: VBoxContainer

static func make(map) -> VBoxContainer:
	var p = load("res://ui/pieces_tab.gd").new()
	p.name = "PiecesTab"
	p.mv = map
	p._build()
	return p

func _build() -> void:
	var t: Dictionary = mv.t
	add_theme_constant_override("separation", int(8 * K.S))
	_find = K.field(LineEdit.new(), t, 14, 8)
	_find.name = "PieceSearch"
	_find.placeholder_text = "Search"
	_find.clear_button_enabled = true
	_find.add_theme_font_override("font", t.fb)
	_find.add_theme_font_size_override("font_size", int(14 * K.S))
	_find.text_changed.connect(func(_q): fill())
	_chips = K.flow()
	_chips.name = "PieceGroups"
	_list = K.VB(6)
	for c in [_find, _chips, _list]:
		add_child(c)

# The groups and the pieces as they're asked for now.
func fill() -> void:
	var t: Dictionary = mv.t
	for c in _chips.get_children() + _list.get_children():
		c.get_parent().remove_child(c)
		c.queue_free()
	for g in [""] + Things.GROUPS.map(func(x): return str(x[0])):
		var chip: Control = mv._pick_chip(g if g != "" else "All", g == group, func():
			group = g
			fill())
		chip.name = "Group_" + (g if g != "" else "All")
		_chips.add_child(chip)
	var q := _find.text.strip_edges().to_lower()
	var wide: float = custom_minimum_size.x if custom_minimum_size.x > 0 else 392.0 * K.S
	for g in Things.GROUPS:
		if group != "" and group != str(g[0]):
			continue
		var its: Array = g[1].filter(func(k): return q == "" or str(Things.ALL[k].name).to_lower().contains(q))
		if its.is_empty():
			continue
		if group == "":
			_list.add_child(K.L(str(g[0]), t.fh, 14, t.accent))
		var gr := GridContainer.new()
		gr.columns = 4 if wide >= 350 * K.S else 3  # (an upright phone: "Suit of armor" needs the room)
		gr.add_theme_constant_override("h_separation", int(6 * K.S))
		gr.add_theme_constant_override("v_separation", int(6 * K.S))
		var w := (wide - (gr.columns - 1) * 6 * K.S) / gr.columns
		for k in its:
			var c: Control = Furnish.cell(mv, k, _pick, true)
			c.custom_minimum_size.x = floorf(w)
			gr.add_child(c)
		_list.add_child(gr)
	if _list.get_child_count() == 0:
		var none := K.L("No piece called \"%s\"%s." % [_find.text.strip_edges(), " in " + group if group != "" else ""], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		none.name = "NoPiece"
		_list.add_child(none)
	if is_inside_tree():
		mv._pop_refit(get_parent())

func _pick(k: String) -> void:
	var at: Vector2 = mv.insert_spot()
	mv._place_at = null
	mv._close_pop()
	Furnish.put(mv, k, at, true)
