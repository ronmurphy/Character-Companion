# A wizard's fill-in as a card (core/fill_in.gd; the user's pick C + D, 2026-12-12, from
# mockups/shots/app/wizard-lookup-options.jpg): its name and place, the wizard's own words, what the
# app will use (chips), and the line the app writes itself: "This information came from <site>".
# The same card in the level-up window (with a tick), the chat's change card and the Features tab.
extends RefCounted

const K := preload("res://ui/kit.gd")

# view: {name, group, text, chips, site} (FillIn.build's view, or FillIn.view_of plus name, group, text).
# tick: null for none, else ticked or not; on_tick: a tap on the card.
static func card(t: Dictionary, view: Dictionary, tick = null, on_tick := Callable()) -> Control:
	var head := K.HB(8)
	if tick != null:
		var box := K.P({"fill": t.accent if tick else t.chip.fill, "radius": 5, "border": t.accent, "bw": 1.2},
			K.L("✓" if tick else " ", t.fb, 13, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [5, 0, 5, 0])
		box.custom_minimum_size = Vector2(22, 22) * K.S
		head.add_child(K.center_v(box))
	head.add_child(K.expand(K.L(str(view.get("name", "")), t.fb, 15, t.text)))
	if str(view.get("group", "")) != "":
		head.add_child(K.center_v(K.L(str(view.group), t.fb, 11, t.text2)))
	var v := K.VB(6, [head])
	if str(view.get("text", "")) != "":
		v.add_child(K.L(str(view.text), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(uses(t, view.get("chips", []), str(view.get("site", "")), view.get("read", true) != false))
	var p := K.P({"fill": t.card.fill, "radius": 10, "border": Color(t.accent, 0.55 if tick != false else 0.25), "bw": 1.0}, v, [12, 10, 12, 10])
	if tick == false:
		p.modulate.a = 0.6
	if on_tick.is_valid():
		K.on_tap(p, on_tick)
	return p

# "THE APP WILL USE" with its chips (or "Words only"), then the source line.
static func uses(t: Dictionary, chips: Array, site: String, read := true) -> Control:
	var v := K.VB(6)
	if chips.is_empty():
		v.add_child(K.L("Words only: nothing here the app can run by itself.", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		v.add_child(K.L("THE APP WILL USE", t.fb, 10, t.text2))
		var f := HFlowContainer.new()
		f.add_theme_constant_override("h_separation", int(6 * K.S))
		f.add_theme_constant_override("v_separation", int(6 * K.S))
		for c in chips:
			f.add_child(chip(t, str(c)))
		v.add_child(f)
	if site != "":
		v.add_child(source_line(t, site, read))
	return v

const CHIP_W := 220.0

static func chip(t: Dictionary, text: String) -> Control:
	# A long one wraps: a chip doesn't, and ran off a small phone's card (the review, 2026-12-26: 40 letters of on_fail.words).
	var wide: float = (t.fb as Font).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * K.S)).x
	var l := K.L(text, t.fb, 12, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true} if wide > CHIP_W * K.S else {})
	if wide > CHIP_W * K.S:
		l.custom_minimum_size.x = CHIP_W * K.S
	var row := K.HB(5, [K.center_v(K.icon("check", t.success, 10)), K.center_v(l)])
	return K.P({"fill": t.chip.fill, "radius": 12, "border": Color(t.success, 0.5), "bw": 1.0}, row, [9, 4, 10, 4])

# The user, 2026-12-12: "have the agents say expressly 'This information came from (site name)'".
# read false: a wizard with its own web (through the owner's computer) named the page; the app
# didn't see it, so the line says so.
static func source_line(t: Dictionary, site: String, read := true) -> Control:
	if site == "your book":  # typed in by the player (core/fill_in.gd YOURS)
		return K.L("From your rulebook", t.fb, 11, t.accent)
	var tail := "in the wizard's words" if read else "as the wizard said (the app didn't see the page)"
	return K.L("This information came from %s · %s" % [site, tail], t.fb, 11, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
