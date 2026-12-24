# A dead enemy's card on the DM's screen, once its token is a loot bag or off the map (core/bodies.gd;
# the user's pick D, 2026-12-24): who it was, its XP, what it carried, Put back. The XP and the loot
# are given out in Rewards, as for any other beaten enemy: nothing is handed out here.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Bodies := preload("res://core/bodies.gd")
const Loot := preload("res://core/loot.gd")
const Monsters := preload("res://core/monsters.gd")
const RewardsLog := preload("res://ui/rewards_log.gd")
const TableNet := preload("res://core/table_net.gd")

static func build(mv, tk: Dictionary, close: Control) -> Control:
	var t: Dictionary = mv.t
	var st := Monsters.of(tk)
	var v := K.VB(8)
	v.name = "BagCard"
	var pic: Texture2D = mv.monster_pic(str(tk.get("art", "")))
	var face: Control = K.framed(pic, 36, "circle", t) if pic != null else K.center_v(K.glyph("skull", t.text, 28))
	var gone := Bodies.look(tk, true) == "gone"
	v.add_child(K.HB(10, [K.center_v(face), K.expand(K.VB(0, [K.L(str(tk.get("name", "")), t.fh, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
		K.L("Dead · %d XP%s" % [int(st.get("xp", 0)), " · off the map" if gone else ""], t.fb, 12, t.text2)])), K.center_v(close)]))
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var put := func(body: String):
		if net != null and net.role != "":
			net.bodies_put({str(tk.get("id", "")): body})
		else:
			tk["body"] = body
			mv._changed()
		mv.card_for = ""
		mv._sel = -1
		mv._show_token_bar()
		mv._canvas.queue_redraw()
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", int(6 * K.S))
	flow.add_theme_constant_override("v_separation", int(6 * K.S))
	var back: Control = mv._chip(K.L("Put back", t.fb, 13, t.text), put.bind("stay"))
	back.name = "PutBack"
	back.tooltip_text = "Its token again, with the skull, where it fell"
	flow.add_child(back)
	var other: Control = mv._chip(K.L("Show the bag" if gone else "Take it off", t.fb, 13, t.text), put.bind("bag" if gone else "off"))
	other.name = "BagOff"
	other.tooltip_text = "A loot bag where it fell" if gone else "No bag on the map; its XP and loot still count"
	# With the setting on Gone, or its loot given out, a bag would go again by itself: not offered then.
	if not gone or (Bodies.way() == "bag" and (net == null or net._loot_state(str(tk.get("id", ""))) != "done")):
		flow.add_child(other)
	var full: Control = mv._chip(K.L("Full card", t.fb, 13, t.text), func():
		mv.bag_full = str(tk.get("id", ""))
		mv.card_for = mv.bag_full
		mv._show_token_bar())
	full.name = "FullCard"
	full.tooltip_text = "Its hit points and stat block (healed above 0, it's back on its feet)"
	flow.add_child(full)
	v.add_child(flow)  # over the list: a phone on its side is short
	var gear := Loot.gear_of(st)
	var size := str(st.get("size", ""))
	if gear.is_empty():
		v.add_child(K.L("Carried nothing the rules name.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	for g in gear:
		var n := int(g.qty)
		var words := ("%d × %s" % [n, str(g.name)]) if n > 1 else str(g.name)
		v.add_child(K.HB(8, [K.center_v(RewardsLog._item_pic(t, Loot.art_of(str(g.name)), 26, false, str(g.name))), K.expand(K.center_v(K.L(words, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})))]))
	if size in ["Large", "Huge", "Gargantuan"] and not gear.is_empty():
		v.add_child(K.L("Made for a %s creature." % size, t.fb, 11, t.text2))
	v.add_child(K.L("The XP and loot wait in Rewards when the fight ends." if net != null and net.in_fight() else "The XP and loot are in Rewards.", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	return v
