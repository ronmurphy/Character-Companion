# The DM's rail (option C, the user's pick, 2026-12-14: mockups/shots/app/dm-rail-how-it-works.jpg):
# the bar's buttons for this part of the night, one under the other down the left, under the map's
# bar. Prep | Play on the bar picks them (Prep: setting up; Play: exploring); a fight picks the
# fight's by itself, and gives the switch back when it ends. What isn't on the rail now is in •••,
# so nothing is lost; today's turn order stays as it is, in the DM's column beside the rail. On a
# tablet or a computer; a phone keeps its bar.
extends RefCounted

const K := preload("res://ui/kit.gd")
const DmDock := preload("res://ui/dm_dock.gd")

# The bar's buttons each part of the night puts on the rail, by their names (ui/map_view.gd _item;
# "Moves" is the Free | Speed switch, "All targets" everyone's arrows). + Token and Tools in each:
# monsters come in mid-fight, and the fog (in Tools) lifts room by room while the party explores.
# "Pin": the tools the DM pinned, "Pin:light" (ui/dm_strip.gd pins), in the order they were pinned.
# "Moves" holds Turns and Free | Speed; Notes has the envelope (its drawer writes one; the DM has no
# Send a note of its own since the UI audit #18). Call a save and Hurt / heal in Play and the fight (the UI audit #6,
# the user's pick B, 2026-12-20: before, in the table menu under other names).
const ON := {
	"prep": ["+ Token", "Tools", "Pin", "Loot", "NPCs", "Notes", "Display", "Ask"],  # Fit: round, under + and − (the UI audit #14)
	"play": ["+ Token", "Tools", "Moves", "Fight!", "Pin", "Call a save", "Hurt / heal", "All targets", "History", "Notes", "Display", "Rewards", "Ask"],
	"fight": ["+ Token", "Tools", "All targets", "Fight!", "Pin", "Call a save", "Hurt / heal", "History", "Rewards", "Notes", "Display", "Ask"],
}
# What stays on the bar whatever the part (unnamed ones, the way back, the map and the table's
# button, always do): Freeze one tap away, stopping the ruler, and a DM's own token's buttons.
const BAR := ["Clock", "Freeze", "Ruler", "Show to the table", "Get maps", "Back to my token", "My target", "Light", "View", "Test party"]
const MIN_H := 560.0  # the map's height (units) the rail needs: under it, the bar as before
const MIN_W := 700.0  # and its width (a phone upright, a narrow window: the bar as before)

# "prep", "play" or "fight" (a fight on: whatever the switch says).
static func mode(net) -> String:
	if net != null and net.in_fight():
		return "fight"
	return "prep" if DmDock.pref("dm_rail_mode", "play") == "prep" else "play"

static func set_mode(m: String) -> void:
	DmDock.set_pref("dm_rail_mode", "prep" if m == "prep" else "play")

# Where a bar button goes now: "rail", "bar" or "more" (•••).
static func place(name: String, m: String) -> String:
	if name == "":
		return "bar"
	var base := name.split(":")[0]  # "Moves: speed"
	if base in ON.get(m, []):
		return "rail"
	if base in BAR:
		return "bar"
	return "more"

# Where a rail button stands in its part's list (the rail goes in this order).
static func order(name: String, m: String) -> int:
	return (ON.get(m, []) as Array).find(name.split(":")[0])

# The bar's items for the rail in the list's order; the pinned tools there's no room for, the last ones first, in out: a
# short screen has fewer. tall: the room down the left, in pixels.
static func fit(items: Array, m: String, tall: float) -> Dictionary:
	var had := {}
	for i in items.size():
		had[items[i]] = i
	var on := items.duplicate()
	on.sort_custom(func(a, b): return [order(str(a.name), m), had[a]] < [order(str(b.name), m), had[b]])
	var out := []
	# (A chip's padding isn't in its least size till a frame after it's on the screen: ui/map_view.gd _min_w.)
	var chip := func(n: Control) -> float:
		var pad: Control = n.get_meta("inner")
		return pad.get_child(0).get_combined_minimum_size().y + pad.get_theme_constant("margin_top") + pad.get_theme_constant("margin_bottom")
	var high := func() -> float: return on.reduce(func(h, it): return h + chip.call(it.node) + 8 * K.S, 8 * K.S)
	while high.call() > tall:
		var pins := on.filter(func(it): return str(it.name).begins_with("Pin:"))
		if pins.is_empty():
			break
		on.erase(pins[-1])
		out.push_front(pins[-1])
	return {"on": on, "out": out}

# The rail: the same chips, one under the other, as wide as the widest, their words centred.
static func build(t: Dictionary, chips: Array) -> Control:
	var v := K.VB(8)
	for c in chips:
		c.size_flags_horizontal = Control.SIZE_FILL
		for l in c.find_children("*", "Label", true, false):
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for b in c.find_children("*", "HBoxContainer", true, false):
			b.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(c)
	var p := K.P({"fill": Color(t.bg.fill, 0.94), "radius": 14, "border": Color(t.accent, 0.35), "bw": 1.0}, v, [8, 8, 8, 8])
	p.name = "DmRail"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p
