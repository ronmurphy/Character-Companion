# A paladin's Divine Sense on the DM's device (core/oath.gd): their note asks which celestials, fiends and undead are
# within 60 ft, and the map knows, so the card has the answer ready: a chip each, a tap leaves one out (a Mask, a
# secret), and "Tell …" sends it back as a note only that player gets. By the 2014 rules, those behind a wall or a shut
# door start left out ("not behind total cover"). It stays until the DM taps: nothing is told by itself.
# Not for a player with no token on the map: their note comes as any other (core/table_net.gd _note_in).
extends RefCounted

const K := preload("res://ui/kit.gd")
const Oath := preload("res://core/oath.gd")
const HitCard := preload("res://ui/hit_card.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const Walls := preload("res://core/walls.gd")

static func came(tree: SceneTree, n: Dictionary, net) -> bool:
	var dev := str(n.get("from_dev", ""))
	var mine: Dictionary = net.table_token(HitCard._from_id(net, {"dev": dev}))
	if mine.is_empty():
		return false
	var rec: Dictionary = net.host_rec()
	var found := Oath.sensed(net.table_tokens(), mine, maxi(1, int(net.grid_feet())), Walls.sight_walls(rec))
	var out := {}  # the ids left out
	if str(n.get("text", "")).contains(Oath.COVER):
		for x in found:
			if x.wall:
				out[x.id] = true
	var box := HitCard._layer(tree)
	for c in box.get_children():
		if str(c.get_meta("kind", "")) == "sense" and str(c.get_meta("dev", "")) == dev:
			c.queue_free()  # asked again: the map as it is now
	var holder := K.VB(0)
	holder.name = "SenseCard"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("kind", "sense")
	holder.set_meta("dev", dev)
	box.add_child(holder)
	_fill(holder, HitCard._theme(net.ch), net, str(n.get("from", "?")), dev, found, out, unseen(net, mine, dev))
	return true

# The ids this player's own map doesn't show: under the fog, in the dark, hidden by the DM. mine: their token, or their
# entry in the fight. (core/turn_due.gd asks it for each of them, on the host's device too.)
static func unseen(net, mine: Dictionary, dev: String) -> Dictionary:
	var rec: Dictionary = (net.host_rec() as Dictionary).duplicate()
	rec["tokens"] = net.table_tokens().map(func(tk): return (tk as Dictionary).merged({"me": str(tk.get("id", "")) == str(mine.id)}, true) if tk is Dictionary else tk)
	return MapShade.hidden_ids(rec, false, MapShade.darkvision(net._rules_sheet(dev)))

static func _fill(holder: Control, t: Dictionary, net, who: String, dev: String, found: Array, out: Dictionary, hid: Dictionary) -> void:
	var at := 0  # how far a long list was scrolled
	for sc in holder.find_children("Found", "ScrollContainer", true, false):
		at = sc.scroll_vertical
	for c in holder.get_children():
		holder.remove_child(c)
		c.queue_free()
	var v := K.VB(8, [K.HB(12, [K.center_v(HitCard._player_face(net, who, t, 46)), K.expand(K.center_v(K.VB(0, [
		K.L("%s · Divine Sense" % who, t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.L("Celestials, fiends and undead within 60 ft" + (": tap to leave one out" if found.size() else ""), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])))])])
	var flow := _flow()
	for x in found:
		var on: bool = not out.has(x.id)
		var words := "%s · %s · %d ft" % [x.name, x.kind, int(x.ft)] + (" · behind a wall" if x.wall else "") + (" · they can't see it" if hid.has(x.id) else "")
		flow.add_child(_chip(t, words, on, func():
			if on:
				out[x.id] = true
			else:
				out.erase(x.id)
			_fill(holder, t, net, who, dev, found, out, hid), "Sensed_" + str(x.id)))
	if found.size() > 6:  # a horde: its list scrolls, so Tell stays on the screen
		var sc := ScrollContainer.new()
		sc.name = "Found"
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size.y = minf(200 * K.S, holder.get_viewport_rect().size.y * 0.38)
		K.slim_scrollbar(sc, t)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(flow)
		v.add_child(sc)
		if at > 0:
			holder.get_tree().process_frame.connect(func():
				if is_instance_valid(sc):
					sc.scroll_vertical = at, CONNECT_ONE_SHOT)
	elif found.size():
		v.add_child(flow)
	else:
		v.add_child(K.L("None on the map.", t.fb, 15, t.text))
	v.add_child(K.L("A consecrated or desecrated place or object is yours to tell. One they can't see goes without its name.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var told := found.filter(func(x): return not out.has(x.id))
	var go := _flow()
	go.add_child(_chip(t, "Tell %s" % who if told.size() else "Tell %s: none" % who, true, func():
		net.send_note(dev, Oath.told(told, hid))
		holder.queue_free(), "Tell"))
	go.add_child(_chip(t, "I'll say it myself", false, holder.queue_free, "NotNow"))
	v.add_child(go)
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": t.accent, "bw": 2.0, "shadow": true}, v, [14, 12, 14, 12])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)

static func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", int(7 * K.S))
	f.add_theme_constant_override("v_separation", int(7 * K.S))
	return f

static func _chip(t: Dictionary, text: String, on: bool, fn: Callable, nm: String) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.92) if on else Color(t.bg.fill2, 0.95), "radius": 14, "border": Color(t.accent, 0.9 if on else 0.4), "bw": 1.0},
		K.L(text, t.fb, 14, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 7, 12, 7])
	p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP  # after on_tap
	return p
